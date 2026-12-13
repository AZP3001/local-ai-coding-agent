#!/bin/bash
# Makes Qwen Code's text cursor hollow (▯) while the terminal window is not focused, like Claude Code.
# Qwen Code draws its own cursor, so this patches its files. Run again after every Qwen Code update:
#   sudo ~/mycoder/patch-qwen-cursor.sh
set -e
dir="${1:-/usr/lib/node_modules/@qwen-code/qwen-code}/dist/chunks"
mapfile -t focus < <(grep -l 'var useFocus = ' "$dir"/*.js)
cursor=$(grep -l 'function renderSoftwareCursor(text) {' "$dir"/*.js)
grep -q __qcFocused "$cursor" && { echo "Already patched."; exit 0; }
ui=$(grep -l 'showCursorOpt ? renderSoftwareCursor(' "$dir"/*.js)
# Remember focus globally whenever Qwen Code's own focus hook sees a change.
sed -i 's/setIsFocused(\(true\|false\));/(globalThis.__qcFocused = \1, setIsFocused(\1));/' "${focus[@]}"
# Unfocused Qwen Code hides its cursor; draw it hollow instead.
sed -i 's/showCursorOpt ? renderSoftwareCursor(/showCursorOpt || globalThis.__qcFocused === false ? renderSoftwareCursor(/g' "$ui"
# Hollow box on empty space, underline on a letter (a terminal can't outline one letter).
sed -i 's/function renderSoftwareCursor(text) {/&\n  if (globalThis.__qcFocused === false) return text \&\& text !== " " ? import_chalk.default.underline(text) : "\\u25AF";/' "$cursor"
# Remember focus globally whenever Qwen Code's own focus hook sees a change.
sed -i 's/setIsFocused(\(true\|false\));/(globalThis.__qcFocused = \1, setIsFocused(\1));/' "${focus[@]}"
# Unfocused: hollow box on empty space, underline on a letter (a terminal can't outline one letter).
sed -i 's/function renderSoftwareCursor(text) {/&\n  if (globalThis.__qcFocused === false) return text \&\& text !== " " ? import_chalk.default.underline(text) : "\\u25AF";/' "$cursor"
grep -q __qcFocused "${focus[@]}" && grep -q __qcFocused "$cursor" "$ui" && echo "Patched: cursor turns hollow when the window loses focus."
