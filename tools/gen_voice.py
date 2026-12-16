#!/usr/bin/env python3
"""Record every narrated line of Dead Season with Piper TTS.

Collects lines from data/**/*.json (descriptions, notes, bios, quest titles and
objectives, names) and from string literals in scripts passed to
Narrator.say / Narrator.say_all / hud.banner / banner, then writes
assets/voice/<key>.ogg where key = first 16 hex digits of md5(cleaned text),
matching Narrator.key_for() in scripts/autoload/narrator.gd.

Usage:  python3 -I tools/gen_voice.py [--voice norman] [--force] [--list]
Needs tools/.venv (piper-tts) and tools/voices/<voice>.onnx, plus ffmpeg.
Existing files are kept unless --force. Stale recordings are removed.
"""
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "voice")
PIPER = os.path.join(ROOT, "tools", ".venv", "bin", "piper")
FFMPEG = shutil.which("ffmpeg") or "/usr/lib/jellyfin-ffmpeg/ffmpeg"

DATA_KEYS = {"desc", "text", "bio", "title", "narration", "intro", "line"}
NAME_KEYS = {"name"}  # survivor / area / season names, read on their own


def clean(t: str) -> str:
    t = re.sub(r"\[[^\]]*\]", "", t)
    t = t.replace("\n\n", " ").replace("\n", " ").strip()
    while "  " in t:
        t = t.replace("  ", " ")
    return t


def key_for(t: str) -> str:
    return hashlib.md5(clean(t).encode("utf-8")).hexdigest()[:16]


def data_lines():
    lines = []

    def walk(o, parent_key=""):
        if isinstance(o, dict):
            for k, v in o.items():
                if isinstance(v, str) and (k in DATA_KEYS or k in NAME_KEYS):
                    lines.append(v)
                else:
                    walk(v, k)
        elif isinstance(o, list):
            for v in o:
                walk(v, parent_key)

    for f in sorted(glob.glob(os.path.join(ROOT, "data", "**", "*.json"), recursive=True)):
        with open(f, encoding="utf-8") as fh:
            walk(json.load(fh))
    return lines


STR = r'"((?:[^"\\]|\\.)*)"'
CALLS = [
    re.compile(r"Narrator\.say\(\s*" + STR),
    re.compile(r"\bbanner\(\s*" + STR + r"\s*,\s*" + STR),
    re.compile(r"\bnarrate\(\s*" + STR),
    re.compile(r"Narrator\.line\(\s*" + STR),
    re.compile(r"Narrator\.focus_text\(\s*" + STR),
]
TPL_CALL = re.compile(r"Narrator\.say_tpl\(\s*" + STR + r"\s*,[^\n]*?,\s*" + STR + r"\s*[,)]")
LIST_CALL = re.compile(r"Narrator\.say_all\(\s*\[([^\]]*)\]")


def category_names(cat):
    """Names or titles of every entry in data/<cat>.json or data/<cat>/*.json."""
    files = glob.glob(os.path.join(ROOT, "data", cat + ".json")) + glob.glob(os.path.join(ROOT, "data", cat, "*.json"))
    out = []
    for f in files:
        d = json.load(open(f, encoding="utf-8"))
        entries = d.get(cat, []) if isinstance(d, dict) else d
        if isinstance(entries, dict):
            entries = list(entries.values())
        for e in entries:
            if isinstance(e, dict):
                n = e.get("name") or e.get("title")
                if n:
                    out.append(n)
    return out


def code_lines():
    lines = []
    for f in glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True):
        src = open(f, encoding="utf-8").read()
        for rx in CALLS:
            for m in rx.finditer(src):
                for g in m.groups():
                    if g and "%" not in g:
                        lines.append(bytes(g, "utf-8").decode("unicode_escape"))
        # const FOO_DESC := {"key": "spoken text", ...} dictionaries are spoken too
        for m in re.finditer(r"const \w+_DESC\s*:?=\s*\{(.*?)\}", src, re.S):
            for k, v in re.findall(STR + r"\s*:\s*" + STR, m.group(1)):
                lines.append(v)
        for m in TPL_CALL.finditer(src):
            for name in category_names(m.group(2)):
                lines.append(m.group(1).replace("%s", name))
        for m in LIST_CALL.finditer(src):
            for s in re.findall(STR, m.group(1)):
                if "%" not in s:
                    lines.append(bytes(s, "utf-8").decode("unicode_escape"))
    return lines


def main():
    voice = "norman"
    if "--voice" in sys.argv:
        voice = sys.argv[sys.argv.index("--voice") + 1]
    force = "--force" in sys.argv
    model = os.path.join(ROOT, "tools", "voices", f"en_US-{voice}-medium.onnx")
    lines = {}
    for t in data_lines() + code_lines():
        c = clean(t)
        if len(c) < 2 or not re.search(r"[A-Za-z]", c):
            continue
        lines[key_for(c)] = c
    if "--list" in sys.argv:
        for k, v in sorted(lines.items(), key=lambda kv: kv[1]):
            print(k, v)
        print(len(lines), "lines")
        return
    os.makedirs(OUT, exist_ok=True)
    made = 0
    with tempfile.TemporaryDirectory() as tmp:
        for k, text in lines.items():
            dst = os.path.join(OUT, k + ".ogg")
            if os.path.exists(dst) and not force:
                continue
            wav = os.path.join(tmp, k + ".wav")
            subprocess.run([PIPER, "-m", model, "-f", wav, "--length-scale", "1.08", "--sentence-silence", "0.25"],
                           input=text.encode("utf-8"), check=True, capture_output=True)
            # gentle warmth: low shelf, light compression, short tail of room
            subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", wav, "-af",
                            "highpass=f=70,lowshelf=g=2:f=180,acompressor=threshold=-18dB:ratio=2.5,aecho=0.8:0.5:28:0.12,"
                            "adelay=120:all=1,apad=pad_dur=0.25,loudnorm=I=-17:TP=-2",
                            "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
            made += 1
            print("rec", k, text[:70])
    keep = set(k + ".ogg" for k in lines)
    for f in os.listdir(OUT):
        if f.endswith(".ogg") and f not in keep:
            os.remove(os.path.join(OUT, f))
            imp = os.path.join(OUT, f + ".import")
            if os.path.exists(imp):
                os.remove(imp)
    with open(os.path.join(OUT, "lines.json"), "w", encoding="utf-8") as fh:
        json.dump(lines, fh, indent=1, ensure_ascii=False, sort_keys=True)
    print(f"{made} recorded, {len(lines)} total")


if __name__ == "__main__":
    main()
