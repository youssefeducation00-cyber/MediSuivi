package com.example.medsuiviv1

import android.content.Context
import com.arm.aichat.AiChat
import com.arm.aichat.InferenceEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.buffer
import android.os.SystemClock
import android.util.Log
import java.io.File

/** One owner for JNI's process-wide state. All entry points run on the main thread. */
internal object LocalMedGemma {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var engine: InferenceEngine? = null
    private var loaded = false
    private var busy = false
    private var generation: Job? = null
    private val prompt = """
        Tu aides le patient à préparer sa consultation. Réponds dans la langue demandée, en français ou en arabe.
        Propose jusqu’à quatre points courts et concrets adaptés au motif du rendez-vous.
        Aide le patient à noter le début et l’évolution des symptômes, à rassembler les traitements,
        allergies, mesures ou comptes rendus pertinents et à préparer ses questions au médecin.
        Si le patient fournit des informations, résume-les fidèlement et indique ce qui reste à préciser.
        Pour une demande de brouillon à envoyer au médecin, rédige le message du patient à la première personne en ne gardant que le contexte pertinent.
        N’invente aucun fait. Ne pose pas de diagnostic, ne prescris rien et ne modifie aucun traitement.
        Si le message décrit un danger immédiat, conseille de contacter les services d’urgence locaux sans attendre la consultation.
        Donne uniquement la réponse finale.
    """.trimIndent()

    private fun modelFile(context: Context) = File(context.noBackupFilesDir, "local_ai/model.gguf")

    private suspend fun getEngine(context: Context): InferenceEngine {
        val e = engine ?: AiChat.getInferenceEngine(context.applicationContext).also { engine = it }
        val state = withTimeout(30_000) {
            e.state.first { it !is InferenceEngine.State.Uninitialized && it !is InferenceEngine.State.Initializing }
        }
        if (state is InferenceEngine.State.Error && !loaded) throw state.exception
        return e
    }

    private suspend fun load(context: Context) {
        val e = getEngine(context)
        try {
            e.loadModel(modelFile(context).absolutePath)
            loaded = true
            e.setSystemPrompt(prompt)
        } catch (failure: Throwable) {
            withContext(NonCancellable + Dispatchers.IO) {
                runCatching { e.cleanUp() }
            }
            loaded = false
            throw failure
        }
    }

    fun cancel(result: MethodChannel.Result) {
        generation?.cancel()
        result.success(null)
    }

    fun run(
        context: Context, method: String, message: String?, responseLanguage: String?,
        result: MethodChannel.Result, partial: (String) -> Unit
    ) {
        if (busy) { result.error("BUSY", "Une opération est déjà en cours.", null); return }
        busy = true
        val task = scope.launch {
            try {
                when (method) {
                    "initialize" -> {
                        if (loaded) getEngine(context).resetConversation(prompt)
                        else {
                            withContext(Dispatchers.IO) { BundledModel.prepare(context) }
                            load(context)
                        }
                        result.success(loaded)
                    }
                    "reset" -> {
                        check(loaded) { "Le modèle n'est pas encore prêt." }
                        getEngine(context).resetConversation(prompt)
                        result.success(null)
                    }
                    "generate" -> {
                        check(loaded) { "Le modèle n'est pas encore prêt." }
                        require(!message.isNullOrBlank() && message.length <= 4000)
                        val request = when (responseLanguage) {
                            "ar" -> "$message\n\nأجب باللغة العربية الفصحى."
                            "fr" -> "$message\n\nRéponds en français."
                            else -> message
                        }
                        val raw = StringBuilder()
                        var interrupted = false
                        var timedOut = false
                        var pieces = 0
                        var lastVisible = ""
                        val started = SystemClock.elapsedRealtime()
                        try {
                            withTimeout(240_000) {
                                getEngine(context).sendUserPrompt(request, 192).buffer(0).collect { token ->
                                    raw.append(token)
                                    pieces++
                                    val visible = AssistantOutput.visible(raw.toString())
                                    if (visible != lastVisible) {
                                        lastVisible = visible
                                        partial(visible)
                                    }
                                }
                            }
                        } catch (e: TimeoutCancellationException) {
                            interrupted = true
                            timedOut = true
                        } catch (e: CancellationException) {
                            interrupted = true
                        }
                        val answer = AssistantOutput.visible(raw.toString())
                        val elapsed = SystemClock.elapsedRealtime() - started
                        Log.i("MediSuiviAI", "generation pieces=$pieces visibleChars=${answer.length} elapsedMs=$elapsed timeout=$timedOut")
                        if (answer.isBlank()) {
                            val reason = when {
                                interrupted && !timedOut -> "Génération arrêtée."
                                raw.isNotBlank() -> "Le modèle a produit uniquement un bloc masqué, sans réponse finale."
                                timedOut -> "Le moteur n’a émis aucun texte avant la limite de temps."
                                else -> "Le modèle a terminé sans produire de texte."
                            }
                            result.error(if (timedOut) "GENERATION_TIMEOUT" else "NO_FINAL", reason, null)
                        } else {
                            partial(answer)
                            result.success(mapOf("text" to answer, "interrupted" to interrupted))
                        }
                    }
                    "release" -> {
                        if (loaded) withContext(Dispatchers.IO) { engine!!.cleanUp() }
                        loaded = false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Throwable) {
                result.error("MODEL_ERROR", e.message ?: "Erreur du moteur local. Relance l'application.", null)
            } finally {
                busy = false
                generation = null
            }
        }
        if (method == "generate" && task.isActive) generation = task
    }
}
