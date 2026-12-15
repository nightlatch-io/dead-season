#!/usr/bin/env python3
"""Dead Season - procedural placeholder score and sound effects.

Everything here is synthesized from scratch with numpy (no samples), so the
output is original and free to use. Re-run to regenerate:

    python3 tools/gen_audio.py            # writes assets/audio/*.wav

Swap any file in assets/audio/ (or drop a replacement into a mod folder, see
MODDING.md) for real recorded music later; file names are the contract.
"""
import os
import sys
import wave
import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
rng = np.random.default_rng(1347)

# ----------------------------------------------------------------- helpers

def note_hz(name):
    names = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6,
             "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
    if name[1:2] in ("#", "b"):
        p, o = name[:2], int(name[2:])
    else:
        p, o = name[:1], int(name[1:])
    midi = 12 * (o + 1) + names[p]
    return 440.0 * 2 ** ((midi - 69) / 12.0)


def t_axis(dur, sr=SR):
    return np.arange(int(dur * sr)) / sr


def adsr(n, a, d, s, r, sr=SR):
    env = np.ones(n) * s
    a_n, d_n, r_n = int(a * sr), int(d * sr), int(r * sr)
    a_n = max(1, min(a_n, n))
    env[:a_n] = np.linspace(0, 1, a_n)
    d_end = min(n, a_n + d_n)
    if d_end > a_n:
        env[a_n:d_end] = np.linspace(1, s, d_end - a_n)
    if r_n > 0 and n > r_n:
        env[n - r_n:] *= np.linspace(1, 0, r_n)
    return env


def fft_filter(x, lo=None, hi=None, order=2, sr=SR):
    n = len(x)
    if n == 0:
        return x
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / sr)
    H = np.ones_like(f)
    if hi:
        H *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    if lo:
        fr = np.maximum(f, 1e-3)
        H *= 1 / np.sqrt(1 + (lo / fr) ** (2 * order))
    return np.fft.irfft(X * H, n)


def eq_peak(x, freq, gain_db, q=1.0, sr=SR):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / sr)
    g = 10 ** (gain_db / 20)
    bw = freq / q
    H = 1 + (g - 1) * np.exp(-((f - freq) / bw) ** 2)
    return np.fft.irfft(X * H, len(x))


def reverb(x, seconds=2.8, wet=0.35, tone=5000, predelay=0.02, sr=SR, seed=7):
    r = np.random.default_rng(seed)
    n = int(seconds * sr)
    ir = r.standard_normal(n) * np.exp(-np.linspace(0, 7.0, n))
    ir = fft_filter(ir, hi=tone, order=1)
    # early reflections
    for d, g in ((0.011, 0.5), (0.019, 0.35), (0.031, 0.3), (0.047, 0.22)):
        i = int(d * sr)
        if i < n:
            ir[i] += g * 3
    ir = np.concatenate([np.zeros(int(predelay * sr)), ir])
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    L = len(x) + len(ir) - 1
    size = 1 << (L - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:len(x)]
    # wrap the tail into the beginning so the track loops seamlessly
    tail = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[len(x):L]
    y[:len(tail)] += tail[:len(y)]
    y *= np.std(x) / (np.std(y) + 1e-9)
    return x * (1 - wet) + y * wet * 1.4


def place(buf, sig, start_s, gain=1.0, sr=SR):
    i = int(start_s * sr)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i] * gain


def place_wrap(buf, sig, start_s, gain=1.0, sr=SR):
    """Like place() but wraps the overflow to the start (seamless loops)."""
    i = int(start_s * sr) % len(buf)
    n = len(sig)
    first = min(n, len(buf) - i)
    buf[i:i + first] += sig[:first] * gain
    if first < n:
        rest = sig[first:]
        buf[:len(rest)] += rest[:len(buf)] * gain


def master(x, target=0.89):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9)
    x = np.tanh(x * 1.6) / np.tanh(1.6)
    return x * target


def write_wav(name, x, sr=SR):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())
    print(f"  wrote {name}  {len(x)/sr:6.1f}s")

# ----------------------------------------------------------------- instruments

def saw_stack(freq, dur, voices=7, detune_cents=9, vib=0.003, sr=SR):
    t = t_axis(dur, sr)
    out = np.zeros_like(t)
    for v in range(voices):
        cents = (v - (voices - 1) / 2) / max(1, (voices - 1) / 2) * detune_cents
        f = freq * 2 ** (cents / 1200)
        ph = rng.random()
        vibr = 1 + vib * np.sin(2 * np.pi * (4.6 + 0.3 * v) * t + rng.random() * 6)
        phase = np.cumsum(f * vibr / sr) + ph
        out += 2 * (phase % 1) - 1
    return out / voices


def strings(freq, dur, attack=0.45, release=0.9, bright=2600):
    x = saw_stack(freq, dur + release)
    x = fft_filter(x, hi=bright, order=2)
    return x * adsr(len(x), attack, 0.3, 0.85, release)


def string_stab(freq, dur=0.22):
    x = saw_stack(freq, dur + 0.15, voices=5)
    x = fft_filter(x, hi=3200, order=2)
    return x * adsr(len(x), 0.012, 0.1, 0.5, 0.15)


def brass(freq, dur, attack=0.12, release=0.35):
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    env = adsr(n, attack, 0.25, 0.8, release)
    bright = adsr(n, attack * 2.5, 0.5, 0.7, release)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t / 0.6, 0, 1)
    phase = np.cumsum(freq * vib / SR)
    out = np.zeros(n)
    for k in range(1, 22):
        if freq * k > SR / 2.2:
            break
        amp = (1 / k) * np.exp(-k * (1.15 - bright) * 0.42)
        out += amp * np.sin(2 * np.pi * k * phase)
    return out * env


def choir(freq, dur, vowel="ah", attack=0.6, release=1.2):
    formants = {"ah": [(700, 130, 1.0), (1220, 120, 0.5), (2600, 160, 0.25)],
                "oo": [(320, 100, 1.0), (800, 100, 0.35), (2500, 150, 0.08)]}[vowel]
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for v in range(6):
        f = freq * 2 ** ((rng.random() - 0.5) * 14 / 1200)
        vib = 1 + 0.006 * np.sin(2 * np.pi * (5 + rng.random()) * t + rng.random() * 6)
        phase = np.cumsum(f * vib / SR) + rng.random()
        for k in range(1, 40):
            hf = f * k
            if hf > 5000:
                break
            amp = sum(g * np.exp(-((hf - fc) / bw) ** 2) for fc, bw, g in formants) + 0.02 / k
            out += amp * np.sin(2 * np.pi * k * phase)
    out += fft_filter(rng.standard_normal(n), lo=600, hi=3000) * 0.02  # breath
    return out / 6 * adsr(n, attack, 0.4, 0.9, release)


def timpani(freq, dur=2.2, vel=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = freq * (1 + 0.04 * np.exp(-t * 18))
    ph = np.cumsum(f / SR)
    x = np.sin(2 * np.pi * ph) * np.exp(-t * 1.6)
    x += 0.5 * np.sin(2 * np.pi * ph * 1.5) * np.exp(-t * 3)
    x += 0.3 * np.sin(2 * np.pi * ph * 1.99) * np.exp(-t * 4)
    x += fft_filter(rng.standard_normal(n), hi=1500) * np.exp(-t * 40) * 0.6
    return x * vel


def taiko(vel=1.0):
    n = int(1.2 * SR)
    t = np.arange(n) / SR
    f = 48 + 90 * np.exp(-t * 22)
    x = np.sin(2 * np.pi * np.cumsum(f / SR)) * np.exp(-t * 4.5)
    x += fft_filter(rng.standard_normal(n), hi=900) * np.exp(-t * 28) * 0.9
    return np.tanh(x * 1.5) * vel


def cymbal_swell(dur):
    n = int(dur * SR)
    x = fft_filter(rng.standard_normal(n), lo=4000, hi=12000)
    env = np.linspace(0, 1, n) ** 2.5
    return x * env * 0.6


def ks_pluck(freq, dur, bright=0.55, decay=0.996, pos=0.18, isr=96000):
    """Vectorised Karplus-Strong at 96 kHz, decimated to SR (nylon guitar-ish)."""
    n = int(dur * isr)
    N = int(round(isr / freq))
    exc = rng.standard_normal(N)
    exc = fft_filter(exc, hi=isr * 0.06 * bright + 800, order=1, sr=isr)
    # pluck position comb
    k = max(1, int(N * pos))
    exc = exc - np.roll(exc, k)
    y = np.zeros(n + N + 2)
    y[:N] = exc
    blocks = n // N + 1
    # per-period loss tuned so sustain is longer for low notes
    d = decay ** (440.0 / freq) ** 0.35
    for b in range(1, blocks):
        s, e = b * N, min((b + 1) * N, len(y))
        prev = y[s - N:e - N]
        prev2 = y[s - N - 1:e - N - 1] if s - N - 1 >= 0 else np.concatenate([[0], y[s - N:e - N - 1]])
        y[s:e] = d * 0.5 * (prev + prev2)
    y = y[:n]
    y = fft_filter(y, hi=SR * 0.45, order=4, sr=isr)
    y = y[::3]
    t = np.arange(len(y)) / SR
    y *= np.minimum(1, (dur - t) / 0.08).clip(0, 1)  # damp at end
    return y / (np.max(np.abs(y)) + 1e-9)


def cello(freq, dur, attack=0.8, release=1.0):
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    vib = 1 + 0.005 * np.sin(2 * np.pi * 4.8 * t) * np.clip(t / 1.2, 0, 1)
    phase = np.cumsum(freq * vib / SR)
    out = np.zeros(n)
    for k in range(1, 26):
        if freq * k > 6000:
            break
        amp = (1 / k) * (1.0 if k % 2 else 0.7)
        out += amp * np.sin(2 * np.pi * k * phase + rng.random())
    out = eq_peak(out, 300, 5, 1.5)
    out += fft_filter(rng.standard_normal(n), lo=1500, hi=5000) * 0.012  # bow noise
    return out * adsr(n, attack, 0.3, 0.85, release)


def wind(dur, strength=1.0):
    n = int(dur * SR)
    x = rng.standard_normal(n)
    lfo = 0.55 + 0.45 * np.sin(2 * np.pi * np.arange(n) / SR / 7.3) * np.sin(2 * np.pi * np.arange(n) / SR / 3.1 + 1)
    x = fft_filter(x, lo=150, hi=900, order=2) * lfo
    return x * strength

# ----------------------------------------------------------------- tracks

def track_title():
    """'Overture of the Dead Season' - D minor, ~88 s, loops."""
    bpm = 76
    beat = 60 / bpm
    bar = beat * 4
    bars = 28
    total = bars * bar
    st = np.zeros(int(total * SR))
    br = np.zeros_like(st)
    ch = np.zeros_like(st)
    dr = np.zeros_like(st)
    fx = np.zeros_like(st)

    prog = [("D2", ["D3", "F3", "A3", "D4"]), ("Bb1", ["Bb2", "D3", "F3", "Bb3"]),
            ("F2", ["F3", "A3", "C4", "F4"]), ("C2", ["C3", "E3", "G3", "C4"]),
            ("D2", ["D3", "F3", "A3", "D4"]), ("G1", ["G2", "Bb2", "D3", "G3"]),
            ("Bb1", ["Bb2", "D3", "F3", "Bb3"]), ("A1", ["A2", "C#3", "E3", "A3"])]

    # Intro: bars 0-5  - drone, choir, solo horn
    place(st, strings(note_hz("D2"), bar * 6, attack=4.0, release=1.5) * 0.9, 0)
    place(st, strings(note_hz("A2"), bar * 6, attack=6.0, release=1.5) * 0.6, 0)
    for i, (b, chord) in enumerate(prog[:6]):
        for nme in chord[1:3]:
            place(ch, choir(note_hz(nme), bar * 0.95, vowel="oo", attack=1.5) * (0.25 + 0.06 * i), i * bar)
    horn = [("A3", 2), ("D4", 1), ("E4", 1), ("F4", 3), ("E4", 1), ("D4", 2), ("C4", 2), ("D4", 4),
            ("A3", 2), ("D4", 1), ("E4", 1), ("F4", 2), ("G4", 2), ("A4", 6)]
    pos = bar * 0.5
    for nme, beats in horn:
        if pos > bar * 6 - 0.5:
            break
        place(br, brass(note_hz(nme), beats * beat * 0.95, attack=0.25) * 0.55, pos)
        pos += beats * beat
    # timpani roll swell into the theme
    for k in range(32):
        tt = bar * 5 + k * bar / 32
        place(dr, timpani(note_hz("D2"), 0.6, vel=0.15 + 0.85 * k / 32), tt)
    place(fx, cymbal_swell(bar), bar * 5)

    # Theme: bars 6-21 - ostinato strings, brass theme, choir, drums
    theme = [("D4", 3), ("F4", 1), ("A4", 4), ("Bb4", 2), ("A4", 1), ("G4", 1), ("F4", 4),
             ("A4", 3), ("C5", 1), ("G4", 4), ("E4", 2), ("F4", 1), ("G4", 1), ("A4", 4),
             ("D5", 3), ("C5", 1), ("A4", 4), ("Bb4", 2), ("A4", 1), ("G4", 1), ("D4", 4),
             ("G4", 2), ("Bb4", 2), ("D5", 4), ("C#5", 2), ("E5", 2), ("A4", 4)]
    pos = bar * 6
    for nme, beats in theme:
        f = note_hz(nme)
        place(br, brass(f, beats * beat * 0.92) * 0.6, pos)
        place(br, brass(f / 2, beats * beat * 0.92) * 0.45, pos)
        pos += beats * beat
    for r in range(2):
        for i, (b, chord) in enumerate(prog):
            t0 = bar * (6 + r * 8 + i)
            # low string ostinato (8ths)
            root = note_hz(chord[0])
            pattern = [1, 1, 1.5, 1, 1, 1, 1.5, 2]
            for k, mult in enumerate(pattern):
                place(st, string_stab(root * mult / 2 if mult != 2 else root) * 0.5, t0 + k * beat / 2)
            place(st, strings(note_hz(b), bar, attack=0.05, release=0.4) * 0.55, t0)
            for nme in chord[1:]:
                place(st, strings(note_hz(nme) * 2, bar, attack=0.2, release=0.5) * 0.18, t0)
                place(ch, choir(note_hz(nme), bar * 0.98, attack=0.3) * 0.32, t0)
            # drums
            place(dr, taiko(1.0), t0)
            place(dr, taiko(0.55), t0 + beat * 1.5)
            place(dr, taiko(0.8), t0 + beat * 2)
            place(dr, taiko(0.45), t0 + beat * 3.5)
            place(dr, timpani(note_hz(chord[0]) / 2 if note_hz(chord[0]) > 110 else note_hz(chord[0]), 2.0, 0.7), t0)
            if i == 7:
                for k in range(8):
                    place(dr, taiko(0.4 + 0.08 * k), t0 + beat * 2 + k * beat / 4)
                place(fx, cymbal_swell(bar * 0.5), t0 + bar * 0.5)

    # Coda: bars 22-27 - big hits, choir, decay back toward the intro drone
    t0 = bar * 22
    hits = [("D2", 0), ("D2", 1.5), ("Bb1", 3), ("C2", 4), ("D2", 6)]
    for nme, b in hits:
        tt = t0 + b * beat
        place(dr, taiko(1.0), tt)
        place(dr, timpani(note_hz(nme), 2.4, 1.0), tt)
        place(st, string_stab(note_hz(nme) * 2) * 0.8, tt)
        place(br, brass(note_hz(nme) * 2, beat * 1.2) * 0.7, tt)
        place(br, brass(note_hz(nme) * 3, beat * 1.2) * 0.4, tt)
    for nme in ["D3", "F3", "A3", "D4"]:
        place(ch, choir(note_hz(nme), bar * 4, attack=1.0, release=3) * 0.4, t0 + bar * 2)
        place(st, strings(note_hz(nme), bar * 4, attack=1.0, release=3) * 0.3, t0 + bar * 2)
    place(st, strings(note_hz("D2"), bar * 4, attack=2, release=3) * 0.6, t0 + bar * 2)

    st = fft_filter(st, lo=35)
    mix = st * 0.9 + br * 0.75 + ch * 0.8 + dr * 0.95 + fx * 0.5
    mix = reverb(mix, seconds=3.6, wet=0.42, tone=4500)
    return master(mix)


def guitar_piece(bars_def, eighth=0.31, melody=None, swing_seed=3, pad=True):
    rs = np.random.default_rng(swing_seed)
    total = len(bars_def) * 6 * eighth + 4
    g = np.zeros(int(total * SR))
    t = 0.0
    for bar_notes in bars_def:
        bass, mids = bar_notes
        seq = [bass, mids[0], mids[1], mids[2], mids[1], mids[0]]
        for k, nme in enumerate(seq):
            if nme is None:
                t += eighth
                continue
            jitter = rs.normal(0, 0.012)
            vel = (0.95 if k == 0 else 0.55 + 0.1 * rs.random())
            length = 3.8 if k == 0 else 2.4
            place(g, ks_pluck(note_hz(nme), length, bright=0.45 + 0.15 * rs.random()) * vel, max(0, t + jitter))
            t += eighth * (1.0 + rs.normal(0, 0.02))
    if melody:
        for nme, at_eighth, vel in melody:
            place(g, ks_pluck(note_hz(nme), 4.5, bright=0.7) * vel, at_eighth * eighth + 0.02)
    # guitar body resonance
    g = eq_peak(g, 105, 4, 1.2)
    g = eq_peak(g, 220, 3, 1.5)
    g = eq_peak(g, 2900, -4, 1.0)
    g = fft_filter(g, hi=5200, order=2)
    return g


def track_homestead():
    """'Hearth and Hollow' - calm, haunting classical guitar over a lament bass."""
    A = ("A2", ["E3", "A3", "C4"])
    Gs = ("G#2", ["E3", "A3", "C4"])
    G = ("G2", ["E3", "A3", "C4"])
    Fs = ("F#2", ["E3", "A3", "C4"])
    F = ("F2", ["C3", "A3", "E4"])
    E7b9 = ("E2", ["D3", "G#3", "F4"])
    E = ("E2", ["B2", "G#3", "D4"])
    Dm = ("D3", ["F3", "A3", "D4"])
    C = ("C3", ["G3", "C4", "E4"])
    Bdim = ("B2", ["F3", "A3", "D4"])
    sectionA = [A, Gs, G, Fs, F, E7b9, A, E]
    sectionB = [Dm, Dm, C, C, Bdim, E7b9, F, E]
    bars = sectionA + sectionA + sectionB + sectionA
    e = 0.31
    # melody enters on the second A section: (note, position in eighths, velocity)
    mel_notes = [("E5", 0), ("D5", 6), ("C5", 12), ("B4", 18), ("C5", 24), ("A4", 27), ("B4", 30), ("G#4", 36),
                 ("A4", 42)]
    melody = [(n, 48 + p, 0.75) for n, p in mel_notes]
    melody += [("F5", 96), ("E5", 102), ("E5", 108), ("D5", 114), ("D5", 120), ("C5", 126), ("B4", 132), ("G#4", 138)]
    melody = [(m[0], m[1], 0.7) if len(m) == 2 else m for m in melody]
    melody += [("A5", 144, 0.4), ("E5", 186, 0.5)]
    g = guitar_piece(bars, eighth=e, melody=melody)
    n = len(g)
    # haunting undercurrent: wind + a low cello drone + a rare high harmonic
    amb = wind(n / SR, 0.25)
    place(amb, cello(note_hz("A1"), n / SR - 3, attack=6, release=2.5) * 0.05, 0)
    place(amb, cello(note_hz("D#2"), 10, attack=4, release=3) * 0.035, 96 * e)  # tritone unease
    for p in (40, 100, 170):
        place(g, ks_pluck(note_hz("E6"), 3.0, bright=0.2) * 0.18, p * e)
    mix = g + amb
    mix = reverb(mix, seconds=3.2, wet=0.38, tone=4200)
    length = int(len(bars) * 6 * e * SR)
    tail = mix[length:]
    mix = mix[:length]
    mix[:len(tail)] += tail[:length]
    return master(mix, 0.8)


def track_town():
    """'Empty Streets' - sparse guitar and cello in E phrygian for scavenging."""
    e = 0.36
    total = 64 * e * 6 / 3
    n = int(total * SR)
    mix = np.zeros(n)
    notes = ["E3", "F3", "G3", "B3", "C4", "E4", "F4", "D4", "B3", "E4"]
    rs = np.random.default_rng(91)
    t = 0.5
    while t < total - 3:
        nme = notes[rs.integers(len(notes))]
        place(mix, ks_pluck(note_hz(nme), 3.5, bright=0.4) * (0.45 + 0.3 * rs.random()), t)
        if rs.random() < 0.3:
            place(mix, ks_pluck(note_hz(nme) * 1.5, 3.0, bright=0.3) * 0.25, t + e)
        t += e * rs.choice([2, 3, 3, 4, 6])
    for i, nme in enumerate(["E2", "F2", "E2", "D2", "E2", "C2"]):
        place(mix, cello(note_hz(nme), total / 6 - 0.5, attack=2, release=1.5) * 0.18, i * total / 6)
    mix += wind(total, 0.35)
    mix = reverb(mix, seconds=3.5, wet=0.45, tone=3800)
    return master(mix, 0.75)


def track_night():
    """'The Long Dark' - drones, heartbeat and dissonant swells for the night."""
    total = 64.0
    n = int(total * SR)
    mix = np.zeros(n)
    place(mix, cello(note_hz("D1") * 2, total, attack=5, release=0.1) * 0.4, 0)
    place(mix, cello(note_hz("G#1") * 2, total, attack=9, release=0.1) * 0.22, 0)
    # heartbeat
    for k in range(int(total / 1.0)):
        tt = k * 1.0
        place_wrap(mix, taiko(0.55), tt)
        place_wrap(mix, taiko(0.35), tt + 0.28)
    # cluster swells
    for start, base in ((6, "D5"), (22, "Eb5"), (38, "C#5"), (52, "D5")):
        f0 = note_hz(base)
        for c in (0, 1, 2):
            place_wrap(mix, strings(f0 * 2 ** (c / 12), 7, attack=5, release=2) * 0.12, start)
    # metallic scrapes
    for s in (14, 31, 47, 59):
        sc = fft_filter(rng.standard_normal(int(2.5 * SR)), lo=2200, hi=3400, order=4)
        sc *= adsr(len(sc), 0.8, 0.4, 0.6, 1.0)
        place_wrap(mix, sc * 0.5, s)
    mix += wind(total, 0.4)
    mix = reverb(mix, seconds=4.0, wet=0.5, tone=3000)
    return master(mix, 0.8)

# ----------------------------------------------------------------- sfx

def _soft_env(n, attack_s, decay_s, sr=SR):
    t = np.arange(n) / sr
    a = np.clip(t / attack_s, 0, 1)
    a = a * a * (3 - 2 * a)  # smoothstep attack: no click
    return a * np.exp(-t / decay_s)


def _felt(freq, dur, decay_s, sr=SR):
    """Soft felt-hammer tone: a few gently detuned partials, quick smooth attack."""
    n = int(dur * sr)
    t = np.arange(n) / sr
    x = np.zeros(n)
    for k, g in ((1, 1.0), (2, 0.28), (3, 0.08)):
        x += g * np.sin(2 * np.pi * freq * k * t * (1 + 0.0007 * k))
    return x * _soft_env(n, 0.004, decay_s)


def ui_sfx():
    """Quiet, warm interface sounds meant to be heard hundreds of times.
    Never normalised through the tanh master (that is what made the old tick harsh)."""
    out = {}
    # move: a muted wooden tap, low and short
    n = int(0.09 * SR)
    noise = np.random.default_rng(5).standard_normal(n)
    tap = fft_filter(noise, lo=300, hi=1400) * _soft_env(n, 0.002, 0.012)
    body = _felt(330, 0.09, 0.025)
    x = 0.5 * tap / (np.max(np.abs(tap)) + 1e-9) + body
    out["ui_move.wav"] = 0.16 * x / np.max(np.abs(x))
    # accept: two soft felt notes, a fifth apart, slightly staggered
    a = _felt(note_hz("D4"), 0.5, 0.16)
    b = np.concatenate([np.zeros(int(0.045 * SR)), _felt(note_hz("A4"), 0.455, 0.14)])
    x = a + 0.7 * b
    out["ui_accept.wav"] = 0.28 * x / np.max(np.abs(x))
    # back: one lower, darker note
    x = _felt(note_hz("A3"), 0.35, 0.1)
    out["ui_back.wav"] = 0.22 * x / np.max(np.abs(x))
    return out


def sfx_all():
    out = {}
    t = lambda d: t_axis(d)
    # UI
    out.update(ui_sfx())
    # combat
    n = int(0.35 * SR)
    sweep = rng.standard_normal(n) * np.sin(np.linspace(0, np.pi, n)) ** 2
    out["swing.wav"] = master(fft_filter(sweep, lo=400, hi=2500), 0.5)
    d = t(0.3)
    x = np.sin(2 * np.pi * (90 + 60 * np.exp(-d * 30)) * d) * np.exp(-d * 14)
    x += fft_filter(rng.standard_normal(len(d)), hi=1800) * np.exp(-d * 35) * 0.7
    out["hit.wav"] = master(x, 0.75)
    d = t(1.2)
    x = rng.standard_normal(len(d)) * np.exp(-d * 18)
    x += np.sin(2 * np.pi * 60 * d) * np.exp(-d * 9) * 1.5
    out["gunshot.wav"] = master(reverb(fft_filter(x, hi=6000), 1.2, 0.35), 0.9)
    d = t(1.4)
    x = rng.standard_normal(len(d)) * np.exp(-d * 10) * 1.3
    x += np.sin(2 * np.pi * 45 * d) * np.exp(-d * 6) * 2
    out["shotgun.wav"] = master(reverb(fft_filter(x, hi=4500), 1.4, 0.35), 0.95)
    d = t(0.5)
    x = ks_pluck(140, 0.5, bright=0.9) * 0.6 + rng.standard_normal(len(d))[: int(0.5 * SR)] * np.exp(-d * 30) * 0.4
    out["bow.wav"] = master(fft_filter(x, hi=3000), 0.6)
    # zombies
    for i, (f0, dur) in enumerate(((95, 1.6), (120, 1.2), (80, 2.0))):
        d = t(dur)
        wob = f0 * (1 + 0.12 * np.sin(2 * np.pi * (2.5 + i) * d) + 0.05 * rng.standard_normal(len(d)).cumsum() / SR * 3)
        ph = np.cumsum(wob / SR)
        x = 2 * (ph % 1) - 1
        x = eq_peak(x, 600 + 150 * i, 10, 2.0)
        x = eq_peak(x, 1100, 6, 2.0)
        x = fft_filter(x, hi=2200) * adsr(len(d), 0.15, 0.2, 0.8, 0.4)
        x *= 0.7 + 0.3 * np.sin(2 * np.pi * 7 * d)
        out[f"groan{i+1}.wav"] = master(x + fft_filter(rng.standard_normal(len(d)), lo=300, hi=1500) * 0.15, 0.6)
    d = t(0.6)
    x = fft_filter(rng.standard_normal(len(d)), hi=900) * np.exp(-d * 8)
    x += np.sin(2 * np.pi * (70 - 30 * d) * d) * np.exp(-d * 6)
    out["zombie_die.wav"] = master(x, 0.7)
    # world
    x = ks_pluck(note_hz("E5"), 0.6, bright=0.7) + 0.7 * ks_pluck(note_hz("B5"), 0.6, bright=0.7)
    out["pickup.wav"] = master(x, 0.45)
    d = t(0.35)
    x = np.sin(2 * np.pi * 1800 * d) * np.exp(-d * 25) + np.sin(2 * np.pi * 2650 * d) * np.exp(-d * 30) * 0.6
    x += fft_filter(rng.standard_normal(len(d)), hi=3000) * np.exp(-d * 50)
    out["hammer.wav"] = master(x, 0.6)
    d = t(7.0)
    x = np.zeros(len(d))
    f0 = 196
    for ratio, amp, dec in ((0.5, 0.6, 0.35), (1.0, 1.0, 0.5), (1.19, 0.7, 0.7), (1.5, 0.5, 0.9), (2.0, 0.6, 1.1),
                            (2.52, 0.3, 1.5), (3.0, 0.25, 1.8), (4.07, 0.15, 2.5)):
        x += amp * np.sin(2 * np.pi * f0 * ratio * d + rng.random()) * np.exp(-d * dec)
    out["bell.wav"] = master(reverb(x, 3.0, 0.4), 0.8)
    d = t(0.4)
    out["eat.wav"] = master(fft_filter(rng.standard_normal(len(d)), lo=800, hi=4000) * (np.sin(2 * np.pi * 9 * d) > 0.2) * np.exp(-d * 4), 0.4)
    d = t(0.6)
    x = np.sin(2 * np.pi * (300 + 200 * np.sin(2 * np.pi * 6 * d)) * d) * (0.5 + 0.5 * np.sin(2 * np.pi * 6 * d))
    out["drink.wav"] = master(fft_filter(x, hi=1500) * np.exp(-d * 2), 0.35)
    d = t(1.0)
    x = fft_filter(rng.standard_normal(len(d)), lo=200, hi=1200) * np.exp(-d * 5)
    out["door.wav"] = master(x + np.sin(2 * np.pi * 70 * d) * np.exp(-d * 10), 0.5)
    d = t(0.25)
    x = fft_filter(rng.standard_normal(len(d)), lo=200, hi=1400) * np.exp(-d * 30)
    out["step.wav"] = master(x, 0.25)
    d = t(0.8)
    x = brass(note_hz("D3"), 0.5) * 0.6 + brass(note_hz("A3"), 0.5) * 0.4
    out["build_done.wav"] = master(reverb(x[: len(d)], 1.5, 0.3), 0.6)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    print("Synthesizing Dead Season audio (placeholder, procedurally generated)...")
    which = set(sys.argv[1:])
    tracks = {
        "music_title.wav": track_title,
        "music_homestead.wav": track_homestead,
        "music_town.wav": track_town,
        "music_night.wav": track_night,
    }
    for name, fn in tracks.items():
        if which and name not in which and "music" not in which:
            continue
        write_wav(name, fn())
    if "ui" in which:
        for name, x in ui_sfx().items():
            write_wav(name, x)
        return
    if not which or "sfx" in which:
        for name, x in sfx_all().items():
            write_wav(name, x)


if __name__ == "__main__":
    main()
