import Flutter
import Foundation
import llama

final class LocalMedGemma {
  private static let backend: Void = llama_backend_init()
  private static let contextSize: UInt32 = 2048
  private static let answerLimit = 192
  private static let instruction = """
    Tu aides le patient à préparer sa consultation. Réponds dans la langue demandée, en français ou en arabe.
    Propose jusqu’à quatre points courts et concrets adaptés au motif du rendez-vous.
    Aide le patient à noter le début et l’évolution des symptômes, à rassembler les traitements,
    allergies, mesures ou comptes rendus pertinents et à préparer ses questions au médecin.
    Si le patient fournit des informations, résume-les fidèlement et indique ce qui reste à préciser.
    Pour une demande de brouillon à envoyer au médecin, rédige le message du patient à la première personne en ne gardant que le contexte pertinent.
    N’invente aucun fait. Ne pose pas de diagnostic, ne prescris rien et ne modifie aucun traitement.
    Si le message décrit un danger immédiat, conseille de contacter les services d’urgence locaux sans attendre la consultation.
    Donne uniquement la réponse finale.
    """

  private let channel: FlutterMethodChannel
  private let worker = DispatchQueue(label: "medisuivi.medgemma", qos: .userInitiated)
  // Channel handlers and results run on the main queue. Only the worker accesses model state.
  private var busy = false
  private var activeGeneration: Generation?
  private var model: OpaquePointer?
  private var context: OpaquePointer?
  private var history: [(user: String, answer: String)] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "medisuivi/local_ai", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(FlutterMethodNotImplemented); return }
      self.handle(call, result: result)
    }
  }

  deinit {
    releaseModel()
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "cancel" {
      activeGeneration?.cancel()
      result(nil)
      return
    }
    guard ["initialize", "generate", "reset", "release"].contains(call.method) else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard !busy else {
      result(FlutterError(code: "BUSY", message: "Une opération est déjà en cours.", details: nil))
      return
    }
    let arguments = call.arguments as? [String: Any]
    let message = arguments?["message"] as? String ?? ""
    let responseLanguage = arguments?["responseLanguage"] as? String
    let generation = call.method == "generate" ? Generation() : nil
    let method = call.method
    activeGeneration = generation
    busy = true
    worker.async {
      let response: Any?
      do {
        switch method {
        case "initialize":
          try self.loadModel()
          self.history.removeAll()
          response = true
        case "release":
          self.releaseModel()
          response = nil
        case "reset":
          self.history.removeAll()
          response = nil
        default:
          if let generation {
            response = try self.generate(message, responseLanguage: responseLanguage, generation: generation)
          } else {
            response = nil
          }
        }
      } catch {
        response = FlutterError(code: "LOCAL_AI", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async {
        self.activeGeneration = nil
        self.busy = false
        result(response)
      }
    }
  }

  private func loadModel() throws {
    guard model == nil else { return }
    guard let url = Bundle.main.url(forResource: "medgemma", withExtension: "gguf") else {
      throw Failure("Le modèle MedGemma est absent de cette version.")
    }
    _ = Self.backend
    var modelParameters = llama_model_default_params()
    modelParameters.n_gpu_layers = 99
    guard let loaded = url.path.withCString({ llama_model_load_from_file($0, modelParameters) }) else {
      throw Failure("Impossible de charger le modèle MedGemma.")
    }
    var parameters = llama_context_default_params()
    parameters.n_ctx = Self.contextSize
    parameters.n_batch = Self.contextSize
    parameters.n_ubatch = 128
    parameters.n_threads = Int32(min(4, ProcessInfo.processInfo.activeProcessorCount))
    parameters.n_threads_batch = parameters.n_threads
    guard let created = llama_init_from_model(loaded, parameters) else {
      llama_model_free(loaded)
      throw Failure("Impossible de préparer le moteur MedGemma.")
    }
    model = loaded
    context = created
  }

  private func releaseModel() {
    history.removeAll()
    if let context { llama_free(context) }
    if let model { llama_model_free(model) }
    context = nil
    model = nil
  }

  private func generate(
    _ message: String, responseLanguage: String?, generation: Generation
  ) throws -> [String: Any] {
    guard let context, let model, let vocab = llama_model_get_vocab(model) else {
      throw Failure("Le modèle n’est pas encore prêt.")
    }
    let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !message.isEmpty, message.utf16.count <= 4000, !message.utf8.contains(0) else {
      throw Failure("Saisissez un message de 4 000 caractères maximum.")
    }
    var turns = history.suffix(4)
    let request: String
    switch responseLanguage {
    case "ar": request = message + "\n\nأجب باللغة العربية الفصحى."
    case "fr": request = message + "\n\nRéponds en français."
    default: request = message
    }
    var tokens = try tokenize(prompt(turns, message: request), vocab: vocab)
    let budget = Int(Self.contextSize) - Self.answerLimit
    while tokens.count > budget && !turns.isEmpty {
      turns = turns.dropFirst()
      tokens = try tokenize(prompt(turns, message: request), vocab: vocab)
    }
    guard tokens.count <= budget else {
      throw Failure("Le message dépasse la capacité du modèle. Essayez un message plus court.")
    }
    guard let sampler = llama_sampler_init_greedy() else {
      throw Failure("Impossible de préparer la génération.")
    }
    defer { llama_sampler_free(sampler) }
    llama_memory_clear(llama_get_memory(context), false)
    let state = Unmanaged.passUnretained(generation).toOpaque()
    llama_set_abort_callback(context, { data in
      guard let data else { return false }
      return Unmanaged<Generation>.fromOpaque(data).takeUnretainedValue().interrupted
    }, state)
    defer { llama_set_abort_callback(context, nil, nil) }

    var raw = Data()
    var visible = ""
    for step in 0..<Self.answerLimit {
      if generation.interrupted { break }
      let status = tokens.withUnsafeMutableBufferPointer {
        llama_decode(context, llama_batch_get_one($0.baseAddress, Int32($0.count)))
      }
      if generation.interrupted { break }
      guard status == 0 else {
        throw Failure("Une erreur s’est produite pendant la génération.")
      }
      let token = llama_sampler_sample(sampler, context, -1)
      if llama_vocab_is_eog(vocab, token) { break }
      raw.append(try piece(token, vocab: vocab))
      // Some tokens end in the middle of a UTF-8 character.
      if let decoded = String(data: raw, encoding: .utf8) {
        let output = Self.visibleAnswer(decoded)
        if output != visible {
          visible = output
          DispatchQueue.main.async { self.channel.invokeMethod("partial", arguments: output) }
        }
      }
      if step + 1 < Self.answerLimit { tokens = [token] }
    }
    let interrupted = generation.interrupted
    if !interrupted && !visible.isEmpty {
      history = Array(turns.suffix(3)) + [(message, visible)]
    }
    return ["text": visible, "interrupted": interrupted]
  }

  private func prompt(_ turns: ArraySlice<(user: String, answer: String)>, message: String) -> String {
    var prompt = ""
    var instruction = Self.instruction + "\n\n"
    for turn in turns {
      prompt += "<start_of_turn>user\n\(instruction)\(Self.plainText(turn.user))<end_of_turn>\n"
      prompt += "<start_of_turn>model\n<unused94>thought\n<unused95>\(Self.plainText(turn.answer))<end_of_turn>\n"
      instruction = ""
    }
    return prompt + "<start_of_turn>user\n\(instruction)\(Self.plainText(message))<end_of_turn>\n"
      + "<start_of_turn>model\n<unused94>thought\n<unused95>"
  }

  private func tokenize(_ text: String, vocab: OpaquePointer) throws -> [llama_token] {
    try text.withCString { input in
      let length = Int32(text.utf8.count)
      let required = llama_tokenize(vocab, input, length, nil, 0, true, true)
      guard required < 0, required != Int32.min else { throw Failure("Impossible de lire le message.") }
      var buffer = [llama_token](repeating: 0, count: Int(-required))
      let count = buffer.withUnsafeMutableBufferPointer {
        llama_tokenize(vocab, input, length, $0.baseAddress, Int32($0.count), true, true)
      }
      guard count > 0 else { throw Failure("Impossible de lire le message.") }
      return Array(buffer.prefix(Int(count)))
    }
  }

  private func piece(_ token: llama_token, vocab: OpaquePointer) throws -> Data {
    var buffer = [CChar](repeating: 0, count: 32)
    var count = buffer.withUnsafeMutableBufferPointer {
      llama_token_to_piece(vocab, token, $0.baseAddress, Int32($0.count), 0, true)
    }
    if count < 0 {
      guard count != Int32.min else { throw Failure("Impossible de lire la réponse.") }
      buffer = [CChar](repeating: 0, count: Int(-count))
      count = buffer.withUnsafeMutableBufferPointer {
        llama_token_to_piece(vocab, token, $0.baseAddress, Int32($0.count), 0, true)
      }
    }
    guard count >= 0 else { throw Failure("Impossible de lire la réponse.") }
    return Data(buffer.prefix(Int(count)).map { UInt8(bitPattern: $0) })
  }

  private static func plainText(_ text: String) -> String {
    // The full prompt is tokenized with special markers enabled.
    text.replacingOccurrences(of: "<", with: "‹")
  }

  private static func visibleAnswer(_ raw: String) -> String {
    let tags = ["<unused94>", "<unused95>", "<think>", "</think>", "<start_of_turn>", "<end_of_turn>", "<eos>"]
    var rest = raw[...]
    var output = ""
    var hidden = false
    scan: while let first = rest.first {
      guard first == "<" else {
        if !hidden { output.append(first) }
        rest = rest.dropFirst()
        continue
      }
      if let tag = tags.first(where: { rest.hasPrefix($0) }) {
        rest = rest.dropFirst(tag.count)
        switch tag {
        case "<unused94>":
          guard let line = rest.firstIndex(of: "\n") else { break scan }
          let name = rest[..<line].trimmingCharacters(in: .whitespaces)
          hidden = name != "final" && name != "answer"
          rest = rest[rest.index(after: line)...]
        case "<think>": hidden = true
        case "<unused95>", "</think>": hidden = false
        default: break scan
        }
      } else {
        if tags.contains(where: { $0.hasPrefix(rest) }) { break }
        if !hidden { output.append(first) }
        rest = rest.dropFirst()
      }
    }
    return output.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  private final class Generation {
    private let lock = NSLock()
    private let deadline = ProcessInfo.processInfo.systemUptime + 120
    private var cancelled = false

    var interrupted: Bool {
      lock.lock()
      defer { lock.unlock() }
      return cancelled || ProcessInfo.processInfo.systemUptime >= deadline
    }

    func cancel() {
      lock.lock()
      cancelled = true
      lock.unlock()
    }
  }
}
