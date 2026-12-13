#!/usr/bin/env python3
"""Chat with a local Ollama model. Saves after every message, shuts Ollama down on exit."""
import json, os, readline, signal, subprocess, sys, time, urllib.request  # readline: arrow keys + history in input()

from rich.box import ROUNDED
from rich.console import Console, Group
from rich.markdown import Markdown
from rich.panel import Panel
from rich.live import Live
from rich.spinner import Spinner
from rich.table import Table
from rich.text import Text

CHATS = os.path.expanduser("~/mycoder/chats")
API = "http://127.0.0.1:11434/api/chat"
LOAD_API = "http://127.0.0.1:11434/api/generate"
MODELS = "/var/lib/ollama"  # OLLAMA_MODELS lives here; its disk is the one we watch
ACCENT = "#D77757"
console = Console(highlight=False)


def save(path, chat):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(chat, f, indent=1)
    os.replace(tmp, path)  # atomic: a crash mid-write never corrupts the old file


def bullet(md, style="white"):
    grid = Table.grid(padding=(0, 1))
    grid.add_column(width=1)
    grid.add_column()
    grid.add_row(Text("●", style=style), Markdown(md, code_theme="monokai"))
    return grid


def show_user(text):
    console.print(Text("> " + text, style="grey62"), "")


def welcome(model, title):
    body = Text.assemble((" ✻ ", ACCENT), ("Welcome to ", ""), ("mycoder", "bold"), "!\n\n",
                         (f"   model: {model}\n   cwd:   {os.getcwd()}", "grey62"))
    if title:
        body.append(f"\n   chat:  {title[:60]}", "grey62")
    console.print(Panel(body, box=ROUNDED, border_style=ACCENT, expand=False, padding=(0, 2, 0, 0)), "")


def pick_chat():
    os.makedirs(CHATS, exist_ok=True)
    files = sorted((f for f in os.listdir(CHATS) if f.endswith(".json")),
                   key=lambda f: os.path.getmtime(os.path.join(CHATS, f)), reverse=True)
    console.print(Text.assemble(("\n ✻ ", ACCENT), ("Conversations", "bold")))
    console.print(Text.assemble(("   0  ", ACCENT), "New conversation"))
    for i, f in enumerate(files, 1):
        c = json.load(open(os.path.join(CHATS, f)))
        when = time.strftime("%d.%m. %H:%M", time.localtime(os.path.getmtime(os.path.join(CHATS, f))))
        console.print(Text.assemble((f"  {i:>2}  ", ACCENT), (when + "  ", "grey62"), c["title"][:60],
                                    (f"  · {len(c['messages']) // 2} msgs", "grey50")))
    choice = input("\n   Choose [0]: ").strip() or "0"
    print()
    if choice.isdigit() and 1 <= int(choice) <= len(files):
        path = os.path.join(CHATS, files[int(choice) - 1])
        return path, json.load(open(path))
    return os.path.join(CHATS, time.strftime("%Y%m%d-%H%M%S") + ".json"), {"title": "", "messages": []}


def replay(chat):
    for m in chat["messages"][-6:]:  # recap of where you left off
        if m["role"] == "user":
            show_user(m["content"])
        else:
            console.print(bullet(m["content"]), "")


def read_input():
    w = console.width
    dim, off = "\033[38;5;245m", "\033[0m"
    # Draw the empty box + hint, then jump back up into it and let readline take over.
    print(f"{dim}╭{'─' * (w - 2)}╮\n│ {off}>{' ' * (w - 4)}{dim}│\n╰{'─' * (w - 2)}╯{off}")
    print(f'{dim}  "exit" to quit · """ to paste multiple lines · ctrl+c quits{off}', end="\033[2A\r", flush=True)
    line = input(f"\001{dim}\002│\001{off}\002 > ")
    print(f"\033[{2 + (3 + len(line)) // w}A\r\033[J", end="")  # erase the box, re-show as a plain message
    if line.strip() == '"""':
        lines = []  # multi-line mode for pasting code, same as `ollama run`
        while (l := input("... ")).strip() != '"""':
            lines.append(l)
        line = "\n".join(lines)
    if line.strip():
        show_user(line)
    return line


def _stats():
    """Raw counters in bytes: VRAM used, RAM used, SSD read/written so far, VRAM busy %."""
    d = "/sys/class/drm/card1/device/"
    mem = dict(l.split(":") for l in open("/proc/meminfo"))
    kb = lambda k: int(mem[k].split()[0]) * 1024
    st = os.stat(MODELS).st_dev
    disk = open(f"/sys/dev/block/{os.major(st)}:{os.minor(st)}/stat").read().split()
    return {"vram": int(open(d + "mem_info_vram_used").read()), "vram_total": int(open(d + "mem_info_vram_total").read()),
            "busy": int(open(d + "mem_busy_percent").read()), "ram": kb("MemTotal") - kb("MemAvailable"),
            "ram_total": kb("MemTotal"), "ssd_r": int(disk[2]) * 512, "ssd_w": int(disk[6]) * 512}


class Loading:
    def __init__(self, model):
        self.model, self.start, self.spin = model, time.time(), Spinner("dots", style=ACCENT)
        self.last, self.t_last, self.table = None, 0.0, None

    def _table(self):
        now = time.time()
        try:
            s = _stats()
        except (OSError, KeyError, ValueError):
            return None
        if not self.last:
            self.last, self.t_last = s, now
        dt = now - self.t_last
        if dt < 0.5:  # rates over at least half a second, or they jump around
            return self.table
        rate = lambda k: max(0, s[k] - self.last[k]) / dt
        gb, mbs = lambda b: f"{b / 1e9:.1f}", lambda b: f"{b / 1e6:,.0f} MB/s"
        bar = lambda u, t: f"{gb(u)} / {gb(t)} GB ({100 * u / t:.0f}%)"
        # No kernel counter for raw memory bandwidth, so: VRAM write = fill rate, RAM read = what's copied to VRAM.
        t = Table(box=ROUNDED, border_style="grey50", header_style=ACCENT)
        for c in ("", "Used", "Read", "Write"):
            t.add_column(c, justify="right")
        t.add_row("VRAM", bar(s["vram"], s["vram_total"]), f"busy {s['busy']}%", mbs(rate("vram")))
        t.add_row("RAM", bar(s["ram"], s["ram_total"]), "~" + mbs(rate("vram")), "~" + mbs(rate("ram")))
        t.add_row("SSD", "", mbs(rate("ssd_r")), mbs(rate("ssd_w")))
        self.last, self.t_last, self.table = s, now, t
        return t

    def __rich__(self):
        self.spin.update(text=Text(f"Loading {self.model} into memory… ({int(time.time() - self.start)}s)"
                                   " · you can type once it's loaded · ctrl+c to quit", style=ACCENT))
        t = self._table()
        return Group(self.spin, t) if t else self.spin


def load(model, server="ollama"):
    t = Loading(model)
    with Live(t, console=console, transient=True, refresh_per_second=4):
        if server == "llama":  # serve.sh starts llama-server and returns once it answers
            if subprocess.run([os.path.expanduser("~/mycoder/serve.sh"), model]).returncode:
                raise SystemExit(1)
        else:
            # Empty request = just load the model; keep_alive -1 keeps it loaded until shutdown() stops it.
            body = json.dumps({"model": model, "keep_alive": -1}).encode()
            urllib.request.urlopen(urllib.request.Request(LOAD_API, body), timeout=1800).read()
    console.print(Text(f" ✻ Model loaded in {time.time() - t.start:.0f}s", style=ACCENT), "")


class Thinking:
    def __init__(self):
        self.start, self.reply, self.spin = time.time(), "", Spinner("dots", style=ACCENT)
        self.first, self.chunks, self.stats = 0.0, 0, None

    def __rich__(self):
        secs = int(time.time() - self.start)
        if self.chunks > 1:
            dt = time.time() - self.first
            label = (f"Writing… {(self.chunks - 1) / dt:.1f} tok/s · {len(self.reply.split()) / dt:.1f} words/s"
                     f" ({secs}s · ctrl+c to quit)")
        else:
            label = f"Thinking… ({secs}s · ctrl+c to quit)"
        self.spin.update(text=Text(label, style=ACCENT))
        if not self.reply:
            return self.spin
        # Only the tail fits on screen while streaming; reopen a code block if its start scrolled off.
        lines = self.reply.splitlines()
        cut = max(0, len(lines) - (console.height - 4))
        tail = "\n".join(lines[cut:])
        if sum(l.lstrip().startswith("```") for l in lines[:cut]) % 2:
            tail = "```\n" + tail
        return Group(bullet(tail), self.spin)


def ask(model, messages):
    body = json.dumps({"model": model, "messages": messages, "stream": True, "keep_alive": -1}).encode()
    t = Thinking()
    try:
        with Live(t, console=console, transient=True, refresh_per_second=10), \
                urllib.request.urlopen(urllib.request.Request(API, body), timeout=1800) as r:
            for line in r:
                d = json.loads(line)
                chunk = d.get("message", {}).get("content", "")
                if chunk:  # Ollama streams about one token per chunk
                    t.first = t.first or time.time()
                    t.chunks += 1
                    t.reply += chunk
                if d.get("done"):
                    t.stats = d
    finally:
        if t.reply:  # keep a partial answer if you interrupt mid-reply
            messages.append({"role": "assistant", "content": t.reply})
            try:
                console.print(bullet(t.reply))
                if t.stats and t.stats.get("eval_duration"):
                    secs = t.stats["eval_duration"] / 1e9
                    console.print(Text(f"  {t.stats['eval_count'] / secs:.1f} tok/s · "
                                       f"{len(t.reply.split()) / secs:.1f} words/s · "
                                       f"{t.stats['eval_count']} tokens in {secs:.1f}s", style="grey50"))
                console.print("")
            except OSError:
                pass  # terminal already gone


def shutdown(model):
    subprocess.run(["ollama", "stop", model], capture_output=True)
    subprocess.run(["sudo", "-n", "/usr/bin/systemctl", "stop", "ollama.service"], capture_output=True)


def main():
    model = sys.argv[1]
    # Closing the terminal sends SIGHUP; turn it into a normal exit so `finally` still runs.
    for s in (signal.SIGHUP, signal.SIGTERM):
        signal.signal(s, lambda *_: sys.exit(0))
    try:
        path, chat = pick_chat()
        welcome(model, chat["title"])
        replay(chat)
        load(model)
        while True:
            text = read_input()
            if text.strip().lower() in ("exit", "/bye", "quit"):
                break
            if not text.strip():
                continue
            chat["messages"].append({"role": "user", "content": text})
            chat["title"] = chat["title"] or text.strip().splitlines()[0]
            save(path, chat)
            try:
                ask(model, chat["messages"])
            finally:
                save(path, chat)
    except (KeyboardInterrupt, EOFError):
        pass
    finally:
        try:
            console.print(Text("\n ✻ Conversation saved. Shutting down the AI…", style=ACCENT))
        except OSError:
            pass  # terminal already gone
        shutdown(model)


if __name__ == "__main__":
    main()
