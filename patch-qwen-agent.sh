#!/bin/bash
# Three fixes for Qwen Code with small local context windows. Run again after every Qwen Code update:
#   sudo ~/mycoder/patch-qwen-agent.sh
# 1. Ctrl+Enter sends the prompt (Shift+Enter / Ctrl+J stay newline). Plain Enter while the agent is
#    running queues the prompt for the next tool call.
# 2. Compression keeps 8K tokens free for its summary instead of 20K. With 20K, a 40K window
#    only allowed ~18K of prompt and agentcode stopped with "Context is too large to send safely".
# 3. After each answer, a "● Done in 12s" line shows how long the whole turn took (wall time,
#    including tool calls and time spent waiting for your approval).
# 4. Ctrl+Enter while the agent is running skips the queue, like Claude Code: it stops the current
#    answer and sends the queued prompts plus what you typed right away.
set -e
dir="${1:-/usr/lib/node_modules/@qwen-code/qwen-code}/dist/chunks"
ui=$(grep -l 'const workflowBellEnabled = settings.merged.general?.terminalBell' "$dir"/*.js)
keys=$(grep -l '\["queueMessage" /\* QUEUE_MESSAGE \*/\]: \[' "$dir"/*.js)
compact=$(grep -l 'var COMPACT_MAX_OUTPUT_TOKENS = ' "$dir"/*.js)
[[ -n "$keys" && -n "$compact" && -n "$ui" ]] || { echo "Qwen Code layout changed, nothing patched."; exit 1; }

if grep -q '__qcCtrlEnter' "$keys"; then
    echo "Ctrl+Enter: already patched."
else
    perl -0pi -e 's/(\["submit" \/\* SUBMIT \*\/\]: \[\n)/$1    { key: "return", ctrl: true, paste: false }, \/\/ __qcCtrlEnter\n/' "$keys"
    perl -ni -e 'print unless /^    \{ key: "return", ctrl: true \},$/' "$keys"
    grep -q '__qcCtrlEnter' "$keys" && echo "Ctrl+Enter: now sends."
fi

sed -i 's/var COMPACT_MAX_OUTPUT_TOKENS = 2e4;/var COMPACT_MAX_OUTPUT_TOKENS = 8e3;/' "$compact"
grep -q 'var COMPACT_MAX_OUTPUT_TOKENS = 8e3;' "$compact" && echo "Compression reserve: 8K (q4 prompt limit 18K -> 30K)."

if grep -q '__qcTurnStart' "$ui"; then
    echo "Answer time: already patched."
else
    python3 - "$ui" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = "  const workflowBellEnabled = settings.merged.general?.terminalBell ?? true;"
timer = """  const __qcTurnStart = (0, import_react163.useRef)(null);
  (0, import_react163.useEffect)(() => {
    if (streamingState !== "idle") {
      if (__qcTurnStart.current === null) __qcTurnStart.current = Date.now();
      return;
    }
    if (__qcTurnStart.current === null) return;
    const secs = Math.round((Date.now() - __qcTurnStart.current) / 1e3);
    __qcTurnStart.current = null;
    if (secs < 1) return;
    historyManager.addItem({ type: "info", text: `Done in ${secs < 60 ? secs + "s" : Math.floor(secs / 60) + "m " + secs % 60 + "s"}` }, Date.now());
  }, [streamingState, historyManager]);
"""
assert s.count(anchor) == 1
open(p, "w").write(s.replace(anchor, timer + anchor))
EOF
    grep -q '__qcTurnStart' "$ui" && echo "Answer time: shown after each answer."
fi

if grep -q '__qcSendNow' "$ui"; then
    echo "Ctrl+Enter skip queue: already patched."
else
    python3 - "$ui" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
key_anchor = "  const handleGlobalKeypress = (0, import_react163.useCallback)(\n    (key) => {\n"
# setTimeout: the input box handles the same key first and queues what was typed, then cancel
# moves the whole queue back into the input box.
key_code = """      if (key.name === "return" && key.ctrl && globalThis.__qcStreaming === "responding") {
        setTimeout(() => {
          globalThis.__qcSendNow = true;
          cancelOngoingRequestRef.current();
        }, 0);
      }
"""
effect_anchor = "  const workflowBellEnabled = settings.merged.general?.terminalBell ?? true;"
effect_code = """  (0, import_react163.useEffect)(() => {
    globalThis.__qcStreaming = streamingState;
    if (streamingState !== "idle" || !globalThis.__qcSendNow) return;
    globalThis.__qcSendNow = false;
    const text = buffer.text;
    if (!text.trim()) return;
    buffer.setText("");
    handleFinalSubmit(text, {});
  }, [streamingState]);
"""
assert s.count(key_anchor) == 1 and s.count(effect_anchor) == 1
s = s.replace(key_anchor, key_anchor + key_code).replace(effect_anchor, effect_code + effect_anchor)
open(p, "w").write(s)
EOF
    grep -q '__qcSendNow' "$ui" && echo "Ctrl+Enter skip queue: stops the answer and sends now."
fi
