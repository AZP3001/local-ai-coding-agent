#!/bin/bash
# Qwen Code hook: "exit" closes Qwen Code and agent.sh shuts the AI down.
# "new" / "new chat" / "cd <folder>" close only Qwen Code; agent.sh reopens the session menu
# (in <folder>) with the model still loaded.
raw=$(jq -r '.submitted_prompt // empty')
p=$(tr -d '[:space:]' <<<"$raw" | tr '[:upper:]' '[:lower:]')
[[ -z "$MYCODER_AGENT_PID" ]] && exit 0
switch="${XDG_RUNTIME_DIR:-/tmp}/mycoder-switch-$MYCODER_AGENT_PID"
if [[ "$p" == exit || "$p" == quit ]]; then
    pkill -TERM -P "$MYCODER_AGENT_PID"
elif [[ "$p" =~ ^/?(new|newchat|chatnew)$ ]]; then
    echo . >"$switch"; pkill -TERM -P "$MYCODER_AGENT_PID"
elif [[ "$raw" =~ ^[[:space:]]*cd[[:space:]]+(.*[^[:space:]])[[:space:]]*$ ]]; then
    echo "${BASH_REMATCH[1]}" >"$switch"; pkill -TERM -P "$MYCODER_AGENT_PID"
fi
exit 0
