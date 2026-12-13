#!/bin/bash
# Coding agent: pick a saved session for this folder (or a new one), run Qwen Code,
# and shut the AI down however it ends (exit, Ctrl+C, closing the window).
model="$1"
export MYCODER_AGENT_PID=$$  # lets the "exit" hook find and close Qwen Code

stop() {
    stty sane 2>/dev/null; printf '\e[?25h\e[?1049l'  # restore the terminal if Qwen Code was killed
    ~/mycoder/serve.sh stop
    echo " ✻ Session saved. AI shut down."
}
trap stop EXIT
trap exit HUP TERM

source ~/mycoder/menu.sh
switch="${XDG_RUNTIME_DIR:-/tmp}/mycoder-switch-$$"  # written by the hook on "new" / "cd <folder>"
while true; do
    mapfile -t sessions < <(qwen sessions list --json --limit 20 2>/dev/null)
    mapfile -t labels < <(printf '%s\n' "${sessions[@]}" | jq -r '"\(.mtime / 1000 | strflocaltime("%d.%m. %H:%M"))  \((.customTitle // .prompt // "")[:60])"')
    echo
    choice=$(menu " ✻ Agent sessions in $PWD" 0 "New session" "${labels[@]}") || exit 0
    echo

    cat ~/mycoder/modes.txt; echo
    echo " ✻ Type new for a fresh chat, cd <folder> to switch project, exit to quit."; echo
    # Loading screen while serve.sh starts llama-server; instant when the model is already loaded.
    python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import chat; chat.load(sys.argv[2], "llama")' \
        ~/mycoder "$model" 2>/dev/null || exit 1

    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#sessions[@]} )); then
        qwen --experimental-lsp -m "$model" -r "$(jq -r .sessionId <<<"${sessions[$((choice - 1))]}")"
    else
        qwen --experimental-lsp -m "$model"
    fi

    [[ -f "$switch" ]] || break  # plain exit / Ctrl+C: shut down as before
    dir=$(<"$switch"); rm -f "$switch"
    stty sane 2>/dev/null; printf '\e[?25h\e[?1049l'  # Qwen Code was killed, restore the terminal
    [[ "$dir" == . ]] || cd "${dir/#\~/$HOME}" || echo " ✻ No such folder: $dir"
done
