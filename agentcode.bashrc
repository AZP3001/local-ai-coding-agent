# >>> local coding AI (llama-server + mycoder) >>>
# Models run on llama.cpp (ROCm) via ~/mycoder/serve.sh, one at a time, no sudo. Ollama only stores the downloads.
# Pick a model: argument 1-6 (its place in the menu), otherwise ask with a menu (default 1).
# Score = official DeepSWE v1.1 (real coding-agent tasks, from Qwen's Qwen4 card); - = no published DeepSWE score. Speed = writing speed, ~/mycoder/bench-results.md.
# To add a model: add a menu line + case line here, a case in ~/mycoder/serve.sh AND an entry in ~/.qwen/settings.json.
_pick_model() {
    local choice="$1" i
    if [ -z "$choice" ]; then
        source ~/mycoder/menu.sh
        i=$(menu "Which model?  (smartest at top; score = DeepSWE, real coding-agent tasks, - = not published; ctx = how much project it can see at once)" 1 \
            "#Claude Opus 5.5 (cloud)      74.2   83 tok/s    1M ctx  for comparison only, not selectable" \
            "Qwen4-35B-A3B GSQ-RCO IQ3_XXS 61.8   78 tok/s  320K ctx  smartest, fastest, biggest context" \
            "Qwen4-35B-A3B GSQ-RCO IQ3_XXS 61.8   78 tok/s  150K ctx  same model, VRAM left for other apps" \
            "Qwen3.8-27B UD-Q5_K_M         42.2   30 tok/s   24K ctx  thinks long, smartest but small context" \
            "Qwen3.8-27B UD-Q4_K_M         42.2   50 tok/s   96K ctx  thinks long, best for big projects" \
            "Qwen3.6-27B Q4_K_M            -      57 tok/s   96K ctx  thinks less, quickest answers" \
            "Qwen3-Coder-Next UD-IQ4_XS    -      44 tok/s  128K ctx  no thinking, biggest context (half on CPU)") || return 1
        choice=$i  # item 0 is the greyed-out Claude line, so i = menu number
    fi
    case "$choice" in
        ""|1) echo mycoder-qwen4 ;;
        2)    echo mycoder-qwen4s ;;
        3)    echo mycoder-q5 ;;
        4)    echo mycoder-q4m ;;
        5)    echo mycoder-small ;;
        6)    echo mycoder-fast ;;
        *) echo "Unknown choice: $choice" >&2; return 1 ;;
    esac
}

startcode() {
    local model
    model=$(_pick_model "$1") || return 1
    ~/mycoder/serve.sh "$model" && echo "$model is running on http://127.0.0.1:8080/v1"
}

stopcode() {
    if ~/mycoder/serve.sh status >/dev/null; then
        ~/mycoder/serve.sh stop && echo "Model unloaded. GPU memory is free again."
    else
        echo "No model is running."
    fi
}

# One AI for both: it chats normally and writes files / runs commands when you ask.
agentcode() {
    local model
    model=$(_pick_model "$1") || return 1
    ~/mycoder/agent.sh "$model"
}

statuscode() {
    local m
    if m=$(~/mycoder/serve.sh status); then echo "Running: $m"; else echo "No model running."; fi
}

code() {
    cat <<'SHEET'
  Local coding AI - cheat sheet
  -----------------------------
  agentcode    Your AI (chatcode does the same). Just chat with it, or tell
               it to make/fix/run something: it then writes files and runs
               commands in the folder you are in. cd into your project first.
               Asks: model, then new session or continue an old one
               (sessions are saved per project folder, automatically).
               It asks before changing anything. Type exit (or Ctrl+C
               twice, or close the window) to leave; the AI shuts down.
               Inside the chat: new = fresh chat, cd ~/Project1 = switch
               folder. Both reopen the session menu, model stays loaded.
               Skip the question: agentcode 1 ... agentcode 6 (menu order;
               1 = Qwen4-35B-A3B, the default: smartest, fastest, 320K context).
  startcode    Load a model in the background (no chat), same choices.
  stopcode     Unload the AI from memory (frees GPU + RAM).
  statuscode   Show which model is loaded.
  code         Show this cheat sheet.
SHEET
    echo; cat ~/mycoder/modes.txt
}
alias chatcode=agentcode
# <<< local coding AI <<<
