package com.example.medsuiviv1;

/** Removes explicitly marked reasoning, including incomplete streamed markers. */
public final class AssistantOutput {
    private AssistantOutput() {}

    public static String visible(String raw) {
        StringBuilder out = new StringBuilder();
        boolean hidden = false;
        String[] tags = {"<unused94>", "<unused95>", "<think>", "</think>",
                "<start_of_turn>", "<end_of_turn>", "<eos>"};
        for (int i = 0; i < raw.length();) {
            String tail = raw.substring(i);
            String tag = null;
            for (String candidate : tags) {
                if (tail.startsWith(candidate)) { tag = candidate; break; }
                if (candidate.startsWith(tail)) { return out.toString().trim(); }
            }
            if (tag == null) {
                if (!hidden) { out.append(raw.charAt(i)); }
                i++;
                continue;
            }
            i += tag.length();
            if (tag.equals("<unused94>")) {
                int newline = raw.indexOf('\n', i);
                if (newline < 0) { return out.toString().trim(); }
                String channel = raw.substring(i, newline).trim();
                hidden = !(channel.equals("final") || channel.equals("answer"));
                i = newline + 1;
            } else if (tag.equals("<think>")) {
                hidden = true;
            } else if (tag.equals("<unused95>") || tag.equals("</think>")) {
                hidden = false;
            } else {
                break;
            }
        }
        return out.toString().trim();
    }
}
