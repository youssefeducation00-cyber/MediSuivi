#pragma once
#include <string>

// This is a generation prefill, not generated text and not a model-level switch.
// Keep the same prefix in assistant history so subsequent template deltas agree.
inline std::string medgemma_direct_answer(std::string & prompt) {
    const std::string turn = "<start_of_turn>model\n";
    const auto at = prompt.rfind(turn);
    if (at == std::string::npos) return {};
    const auto end = at + turn.size();
    const auto tail = prompt.substr(end);
    const std::string prefix = "<unused94>thought\n<unused95>";
    if (tail.empty() || tail == "<unused94>thought\n" || tail == prefix ||
        tail == "<unused94>thought\n<unused95>\n") {
        prompt.resize(end);
        prompt += prefix;
        return prefix;
    }
    // Unknown template prefill: do not destroy or reinterpret its content.
    return {};
}
