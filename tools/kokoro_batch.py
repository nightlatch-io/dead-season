"""Batch text-to-speech with Kokoro (Apache-2.0 model, MIT kokoro-onnx).

Reads a JSON list of [text, wav_path] pairs on stdin and writes each WAV.
Run with tools/.venv/bin/python. Model files live in tools/voices/kokoro/.
"""
import json, os, sys
import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

HERE = os.path.dirname(os.path.abspath(__file__))
voice = sys.argv[1] if len(sys.argv) > 1 else "am_michael"
speed = float(sys.argv[2]) if len(sys.argv) > 2 else 0.94
k = Kokoro(os.path.join(HERE, "voices", "kokoro", "kokoro-v1.0.onnx"),
           os.path.join(HERE, "voices", "kokoro", "voices-v1.0.bin"))
lang = "en-gb" if voice.startswith("b") else "en-us"
import re


def speakable(t):
    # shouted notes ("MILL ST IS LOST") read as words, not letters
    t = re.sub(r"\bST\b", "Street", t)
    t = re.sub(r"\b[A-Z]{2,}\b", lambda m: m.group(0).capitalize(), t)
    return t.replace(" - ", ", ")


for text, wav in json.load(sys.stdin):
    # speak sentence by sentence with a natural breath between them
    parts, buf = [], ""
    for ch in speakable(text):
        buf += ch
        if ch in ".!?" and len(buf.strip()) > 1:
            parts.append(buf.strip()); buf = ""
    if buf.strip():
        parts.append(buf.strip())
    # stray closing quotes and the like belong to the sentence before
    merged = []
    for p in parts:
        if merged and not re.search(r"[A-Za-z0-9]", p):
            merged[-1] += p
        else:
            merged.append(p)
    parts = merged
    audio, sr = [], 24000
    try:
        for i, p in enumerate(parts):
            s, sr = k.create(p, voice=voice, speed=speed, lang=lang)
            audio.append(s)
            if i < len(parts) - 1:
                audio.append(np.zeros(int(sr * 0.32), dtype=s.dtype))
        sf.write(wav, np.concatenate(audio), sr)
        print("ok", flush=True)
    except Exception as e:  # keep going; the line falls back to subtitles only
        print("FAILED", repr(text), e, file=sys.stderr, flush=True)
