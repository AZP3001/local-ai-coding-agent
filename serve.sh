#!/bin/bash
# Start one model on llama-server (http://127.0.0.1:8080/v1), user process, no sudo.
# usage: serve.sh MODEL        start (stops whatever runs first), waits until ready
#        serve.sh stop         stop it, frees VRAM + RAM
#        serve.sh status       print the running model name (exit 1 if none)
# Settings per model: tested on a 20 GB AMD graphics card, see README.md.
# The GGUF files are Ollama's downloads in /var/lib/ollama: deleting a model in Ollama breaks it here.
PORT=8080
RUN="${XDG_RUNTIME_DIR:-/tmp}/mycoder-server"
BLOBS=/var/lib/ollama/.ollama/models/blobs
UP=~/mycoder/llama-bin                  # upstream llama.cpp ac8e169, Vulkan + ROCm
OLL=/usr/lib/ollama                    # Ollama's own llama-server build (ROCm)
NEW=~/mycoder/llama-bin3                # upstream llama.cpp 2ce91a9 ROCm, needed for Qwen4
Q4D=~/mycoder/models/qwen4

stop() {
    [[ -f $RUN.pid ]] || return 0
    local pid; pid=$(<"$RUN.pid")
    kill "$pid" 2>/dev/null && for _ in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
    kill -9 "$pid" 2>/dev/null
    rm -f "$RUN.pid" "$RUN.model"
}

case "$1" in
    stop) stop; exit 0 ;;
    status) [[ -f $RUN.pid ]] && kill -0 "$(<"$RUN.pid")" 2>/dev/null && cat "$RUN.model" && exit 0; exit 1 ;;
esac

# Sampling = model makers' recommendation (Qwen Code sends the same values per request too).
QWEN38="--temp 1.0 --top-p 0.95 --top-k 20 --min-p 0 --presence-penalty 0 --repeat-penalty 1"
QWEN36="--temp 0.6 --top-p 0.95 --top-k 20 --min-p 0 --presence-penalty 0 --repeat-penalty 1"
MTP="--spec-type draft-mtp --spec-draft-n-max 3 -ctkd q8_0 -ctvd q8_0"
model="$1"
case "$model" in
    mycoder-q4m)   bin=rocm; args="-m $BLOBS/sha256-322e194ff79741c7baa497c240f677f54b201b0efab44ca8e50f122b39123482 -c 98304 -ctk q4_0 -ctv q4_0 -b 256 -ub 256 $MTP $QWEN38" ;;
    mycoder-q5)    bin=rocm; args="-m $BLOBS/sha256-2de73110cb254cbf09b54b717578dadff12ef1194e7271527e68202f39ba4bfd -c 24576 -ctk q8_0 -ctv q8_0 $QWEN38" ;;
    mycoder-small) bin=rocm; args="-m $BLOBS/sha256-415aad607fc297a2ad84cda238febbde295f49f17c17ad7784e2246060fb06d0 -c 98304 -ctk q4_0 -ctv q4_0 -b 256 -ub 256 $MTP $QWEN36 --chat-template-kwargs {\"preserve_thinking\":true}" ;;
    mycoder-fast)  bin=rocm; args="-m $BLOBS/sha256-abf56d7fe8a0a99c15d220c13de4aa57b69cfba6ef4c2a007b56e34d7b40cd11 -c 131072 -ctk q8_0 -ctv q8_0 -lm none -ncmoe 28 -b 2048 -ub 2048 -cram 2048 --temp 1.0 --top-p 0.95 --top-k 40 --min-p 0.01" ;;
    mycoder-qwen4) bin=new; args="-m $Q4D/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf -c 327680 -ctk q8_0 -ctv q8_0 $QWEN38" ;;  # 320K = max with ~0.65 GB VRAM spare; MTP off (halves prompt reading)
    mycoder-qwen4s) bin=new; args="-m $Q4D/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf -c 153600 -ctk q8_0 -ctv q8_0 $QWEN38" ;;  # same as qwen4, 150K: ~2.5 GB VRAM left for other apps
    *) echo "Unknown model: $model" >&2; exit 1 ;;
esac
[[ -n $BIN_OVERRIDE ]] && bin=$BIN_OVERRIDE      # bench: BIN_OVERRIDE=rocm|ollama
[[ -n $ARGS_EXTRA ]] && args="$args $ARGS_EXTRA"  # bench: later flags win

case "$bin" in
    vk)     exe=$UP/llama-server; dev="-dev Vulkan0"; lib=$UP ;;
    rocm)   exe=$UP/llama-server; dev="-dev ROCm0"; lib=$UP ;;
    new)    exe=$NEW/llama-server; dev="-dev ROCm0"; lib=$NEW ;;
    ollama) exe=$OLL/llama-server; dev=""; lib=$OLL/rocm_v7_2:$OLL; export GGML_BACKEND_PATH=$OLL/rocm_v7_2/libggml-hip.so ;;
esac

[[ -f $RUN.model && $(<"$RUN.model") == "$model" ]] && kill -0 "$(<"$RUN.pid")" 2>/dev/null && exit 0  # already up
stop
systemctl is-active --quiet ollama.service && sudo -n /usr/bin/systemctl stop ollama.service  # never two models in VRAM
# -fit off: our -c is tested to fit; --fit would silently shrink it.
# shellcheck disable=SC2086
LD_LIBRARY_PATH=$lib setsid "$exe" $dev -ngl 999 -fit off -fa on -np 1 --cache-reuse 256 --jinja $args --alias "$model" \
    --host 127.0.0.1 --port $PORT >"$RUN.log" 2>&1 &
echo $! >"$RUN.pid"; echo "$model" >"$RUN.model"
for _ in $(seq 600); do
    curl -sf http://127.0.0.1:$PORT/health >/dev/null && exit 0
    kill -0 "$(<"$RUN.pid")" 2>/dev/null || break
    sleep 0.2
done
echo "llama-server failed to start $model, last log lines:" >&2; tail -5 "$RUN.log" >&2
stop; exit 1
