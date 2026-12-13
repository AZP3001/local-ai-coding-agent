# Local AI Coding Agent

**Your own AI coding assistant that runs 100% on your PC. No cloud, no account, no cost per use.**

Type `agentcode` in any project folder and chat with it. It can read your code, write files and run commands (it asks first).
Uses [Qwen Code](https://github.com/QwenLM/qwen-code) as the assistant and [llama.cpp](https://github.com/ggml-org/llama.cpp) to run the AI on your AMD graphics card.

---

## How to use (once installed)

```bash
cd ~/my-project
agentcode
```
1. Pick a model (arrow keys + Enter)
2. Pick **New session** or continue an old one
3. Type what you want: *"fix the error in main.py"*, *"explain this project"*, *"make a backup script"*

| Type in the chat | What happens |
|---|---|
| `exit` | Quit; the AI is unloaded and your graphics card is free again |
| `new` | Start a fresh chat (model stays loaded, instant) |
| `cd ~/other-project` | Switch to another project |
| **Shift+Tab** | Switch mode: plan only / ask before everything / auto / no questions |

| Command | What it does |
|---|---|
| `agentcode` | Start the assistant |
| `agentcode qwen4` | Start with a model, no menu |
| `startcode` / `stopcode` | Load / unload a model in the background |
| `statuscode` | Which model is loaded |
| `code` | Cheat sheet |

`startcode` also gives you an OpenAI-compatible API on `http://127.0.0.1:8080/v1` for other apps.

---

## Models

Tested on a 20 GB AMD graphics card. You only need the ones you want.

| Menu | Model | Remembers | Speed | Best for |
|---|---|---|---|---|
| `qwen4` | Qwen4-35B-A3B (3-bit) | 320K tokens | ~78 tok/s | Default: smartest, fastest, huge projects |
| `qwen4s` | same | 150K tokens | ~78 tok/s | Same, leaves room for browser/Discord |
| `q5` | Qwen3.8 27B Q5 | 24K | ~30 tok/s | Small, hard problems |
| `q4m` | Qwen3.8 27B Q4 | 96K | ~50 tok/s | Bigger projects |
| `small` | Qwen3.6 27B | 96K | ~57 tok/s | Quick answers |
| `medium` | Qwen3-Coder-Next | 128K | ~44 tok/s | No thinking, big context |

**Getting the models:**
- `qwen4` / `qwen4s`: download the *Qwen4-35B-A3B GSQ-RCO IQ3_XXS* GGUF (2 files) from Hugging Face into `~/mycoder/models/qwen4/`
- the others with Ollama (it's only used to download them):
  ```bash
  ollama pull hf.co/unsloth/Qwen3.8-27B-GGUF:UD-Q5_K_M      # q5
  ollama pull hf.co/unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M      # q4m
  ollama pull qwen3.6:27b                                    # small
  ollama pull hf.co/unsloth/Qwen3-Coder-Next-GGUF:UD-IQ4_XS  # medium
  ```
  `serve.sh` opens these files by their checksum. If yours differs, `ollama show --modelfile <name>` shows the
  file path to put in `serve.sh`.

Smaller graphics card? Lower `-c` (how much it remembers) in `~/mycoder/serve.sh`.

---

## Install

**1. Install the basics** (Arch example):
```bash
sudo pacman -S jq curl python-rich cmake rocm-hip-sdk ollama npm
sudo npm install -g @qwen-code/qwen-code
```

**2. Build llama.cpp for your AMD card** (`gfx1100` = RX 7900 series; other cards: look up your gfx number):
```bash
git clone https://github.com/ggml-org/llama.cpp && cd llama.cpp
cmake -B build -DGGML_HIP=ON -DAMDGPU_TARGETS=gfx1100 -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=OFF
cmake --build build -j
mkdir -p ~/mycoder/llama-bin3 && cp build/bin/* ~/mycoder/llama-bin3/
cp -r ~/mycoder/llama-bin3 ~/mycoder/llama-bin
cd ..
```

**3. Install the agent:**
```bash
git clone https://github.com/AZP3001/local-ai-coding-agent
./local-ai-coding-agent/install.sh
```
It copies everything to `~/mycoder`, adds the commands to `~/.bashrc` and adds the models to Qwen Code
(your old Qwen Code settings are backed up first).

**4. Optional extras** for Qwen Code (run again after every Qwen Code update):
```bash
sudo ~/mycoder/patch-qwen-agent.sh    # Ctrl+Enter sends, "Done in 12s" after answers, better for small contexts
sudo ~/mycoder/patch-qwen-cursor.sh   # cursor turns hollow when the window isn't focused
```

**5.** Open a new terminal and type `agentcode`.

---

## Good to know
- Only one model is in your graphics card at a time; it's unloaded whenever you leave.
- Chats are saved per project folder automatically.
- The bottom bar shows the model, how full its memory is and the speed.
- Python and Bash code checking (LSP) is included; install `pyright` and `bash-language-server` to use it.
- NVIDIA or Vulkan? Build llama.cpp for that instead and change `-dev ROCm0` in `serve.sh`.

## Files
| File | What it does |
|---|---|
| `agentcode.bashrc` | The commands and the model menu |
| `serve.sh` | Starts / stops the AI with the best settings per model |
| `agent.sh` | Session picker; unloads the AI when you leave |
| `agent-exit-hook.sh` | Makes `exit`, `new` and `cd` work in the chat |
| `agent-statusline.sh` | The bottom bar |
| `menu.sh` | Arrow-key menu |
| `chat.py` | Loading screen |
| `qwen-settings.json` | Model list and theme for Qwen Code |
| `qwen-lsp/` | Code checking for Python and Bash |

## License
MIT: free to use, change and share; keep the license file. The AI models are not included and have their own licenses.
