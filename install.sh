#!/usr/bin/env bash
# Installs agentcode into ~/mycoder, adds the shell commands to ~/.bashrc and the model list to Qwen Code.
# Safe to run again: existing files are backed up with a .bak-agentcode suffix first.
set -euo pipefail
src=$(dirname "$(realpath "$0")")
dest=$HOME/mycoder

for cmd in qwen jq curl python3; do
    command -v "$cmd" >/dev/null || { echo "Missing: $cmd (see README.md, Requirements)"; exit 1; }
done
python3 -c 'import rich' 2>/dev/null || { echo "Missing: python rich (sudo pacman -S python-rich)"; exit 1; }

mkdir -p "$dest/qwen-lsp" "$HOME/.qwen"
install -m 755 "$src"/{agent.sh,serve.sh,agent-exit-hook.sh,agent-statusline.sh,patch-qwen-agent.sh,patch-qwen-cursor.sh} "$dest/"
install -m 644 "$src"/{menu.sh,modes.txt,chat.py} "$dest/"
install -m 644 "$src/qwen-lsp/qwen-extension.json" "$dest/qwen-lsp/"

# Qwen Code settings: merge ours over yours (our keys win, yours stay)
settings=$HOME/.qwen/settings.json
ours=$(sed "s#__HOME__#$HOME#g" "$src/qwen-settings.json")
if [[ -f $settings ]]; then
    cp "$settings" "$settings.bak-agentcode"
    jq -s '.[0] * .[1]' "$settings.bak-agentcode" <(printf '%s' "$ours") >"$settings"
else
    printf '%s\n' "$ours" >"$settings"
fi

# Shell commands (agentcode, startcode, stopcode, statuscode, code)
if grep -q '^# >>> local coding AI' "$HOME/.bashrc" 2>/dev/null; then
    echo "$HOME/.bashrc already has the agentcode block, left as is."
else
    { echo; cat "$src/agentcode.bashrc"; } >>"$HOME/.bashrc"
fi

grep -q claude-lsp <<<"$(qwen extensions list 2>/dev/null)" || qwen extensions link "$dest/qwen-lsp" || echo "LSP extension not linked (optional)."

echo "Installed to $dest. Next: build llama.cpp and get the models (README.md), then open a new terminal and run: agentcode"
