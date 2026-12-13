#!/bin/bash
# Qwen Code footer: session-average speed. Qwen Code only reports total tokens and total
# request time (which includes reading your prompt), so this runs a bit below the live tok/s.
# GPU/CPU split comes from Ollama's /api/ps (share of the loaded model held in VRAM).
ps=$(curl -s -m 0.5 http://127.0.0.1:11434/api/ps || true)
in=$(cat)
# /effort saves to the project's .qwen/settings.json or the user one; the project one wins.
effort=$(jq -r '.model.reasoningEffort // empty' "$(jq -r .workspace.current_dir <<<"$in")/.qwen/settings.json" \
    ~/.qwen/settings.json 2>/dev/null | head -1)
jq -r --argjson ps "${ps:-{\}}" --arg effort "$effort" '
  [.metrics.models[]?] as $m
  | ([$m[].tokens.completion] | add // 0) as $tok
  | ([$m[].api.total_latency_ms] | add // 0) as $ms
  | .model.display_name as $name
  | ([$ps.models[]?] | (map(select(.name | startswith($name))) + .)[0]) as $l
  | "\($name)" + (if $effort != "" then " | effort \($effort)" else "" end) + " | ctx \(.context_window.used_percentage // 0 | round)%"
    + (if $l and $l.size > 0
       then ($l.size_vram * 100 / $l.size | round) as $g | " | GPU \($g)% · CPU \(100 - $g)%"
       else "" end)
    + (if $ms > 0 and $tok > 0
       then " | avg \($tok / $ms * 10000 | round / 10) tok/s · ~\($tok * 0.75 / $ms * 10000 | round / 10) words/s"
       else "" end)' <<<"$in"
