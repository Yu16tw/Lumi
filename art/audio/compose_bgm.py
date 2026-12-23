#!/usr/bin/env python3
"""Four little pieces for dawn, day, dusk and night, written for LUMI and played by
this script: sine pads, a music box and a soft bass. No samples, no loops and no
melody from anywhere else, so all rights belong to LUMI: All Rights Reserved.

    python art/audio/compose_bgm.py            # writes app/assets/audio/bgm/
    python art/audio/compose_bgm.py --out DIR  # somewhere else

Needs numpy and ffmpeg. The pieces loop without a seam because everything that
rings past the end (notes and room) is folded back to the beginning.
"""
import argparse
import os
import sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402  (loudness meter and checks)

SR = BGM.SR
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(note):
    """'F#4' -> frequency."""
    step = NAMES[note[0]] + note.count("#") - note[1:].count("b")
    return 440.0 * 2 ** ((step + 12 * (int(note[-1]) + 1) - 69) / 12)


# one chord per bar: bass note, then the notes of the pad
PIECES = {
    "dawn": dict(bpm=72, seed=11, bell=0.20, pad=0.085, every=0.5, chance=0.72, chords=[
        ("F2", "A3 C4 E4"), ("E2", "G3 C4 E4"), ("D2", "A3 C4 F4"), ("Bb1", "A3 D4 F4"),
        ("F2", "A3 C4 F4"), ("A1", "A3 C4 E4"), ("Bb1", "Bb3 D4 F4"), ("C2", "G3 D4 E4")]),
    "day": dict(bpm=84, seed=19, bell=0.21, pad=0.075, every=0.5, chance=0.78, chords=[
        ("C2", "G3 C4 E4"), ("A1", "A3 C4 E4"), ("F2", "A3 C4 E4"), ("G2", "B3 D4 G4"),
        ("E2", "G3 B3 E4"), ("A1", "G3 C4 E4"), ("F2", "A3 D4 F4"), ("G2", "B3 D4 E4")]),
    "dusk": dict(bpm=64, seed=23, bell=0.17, pad=0.11, every=0.5, chance=0.55, chords=[
        ("G2", "B3 D4 F#4"), ("F#2", "A3 C#4 E4"), ("E2", "G3 B3 D4"), ("D2", "F#3 A3 C#4"),
        ("G2", "B3 D4 F#4"), ("A2", "C#4 E4 G4"), ("B1", "A3 D4 F#4"), ("A1", "G3 B3 E4")]),
    "night": dict(bpm=52, seed=37, bell=0.14, pad=0.12, every=1.0, chance=0.5, chords=[
        ("C2", "E3 G3 B3"), ("A1", "E3 G3 C4"), ("F2", "E3 A3 C4"), ("G2", "D3 G3 E4"),
        ("E2", "D3 G3 B3"), ("A1", "E3 G3 C4"), ("D2", "F3 A3 C4"), ("G1", "D3 F3 B3")]),
}
ROUNDS = 3  # the eight bars are played three times, the music box differently each time


def voice(f, seconds, partials, attack, decay=None, release=0.0):
    t = np.arange(int(seconds * SR)) / SR
    x = sum(a * np.sin(2 * np.pi * f * k * t + k) * (1 if decay is None else np.exp(-t * d / decay)) for k, a, d in partials)
    env = np.minimum(1, t / attack)
    if release:
        env *= np.clip((seconds - t) / release, 0, 1)
    else:
        env *= np.clip((seconds - t) / 0.05, 0, 1)
    return x * env


def lay(mix, x, at, pan=0.0):
    """Adds a mono note at [at] seconds; what runs over the end comes back at the start."""
    i = (int(at * SR) + np.arange(len(x))) % len(mix)
    left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    np.add.at(mix[:, 0], i, x * left)
    np.add.at(mix[:, 1], i, x * right)


def room(x, seconds, wet, seed):
    """A soft hall: decaying noise, convolved around the loop."""
    n = int(seconds * SR)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / SR
    out = np.empty_like(x)
    for c in range(2):
        ir = rng.standard_normal(n) * np.exp(-t * 4.0 / seconds)
        ir = np.convolve(ir, np.ones(12) / 12, "same")
        ir /= np.sqrt((ir ** 2).sum())
        full = np.zeros(len(x))
        full[:n] = ir
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c]) * np.fft.rfft(full), len(x))
    return x * (1 - wet) + out * wet


def piece(p):
    beat = 60 / p["bpm"]
    bar = 4 * beat
    bars = p["chords"] * ROUNDS
    mix = np.zeros((int(round(len(bars) * bar * SR)), 2))
    rng = np.random.default_rng(p["seed"])
    last = 1
    for i, (bass, chord) in enumerate(bars):
        start = i * bar
        for j, n in enumerate(chord.split()):
            f = hz(n)
            for detune, pan in ((0.9985, -0.45), (1.0015, 0.45)):
                lay(mix, p["pad"] * voice(f * detune, bar + 1.4, [(1, 1.0, 1), (2, 0.16, 1), (3, 0.05, 1)], 1.3, release=1.5), start, pan * (1 if j % 2 else -1))
        lay(mix, 0.17 * voice(hz(bass), bar, [(1, 1.0, 1), (2, 0.2, 1)], 0.12, decay=bar * 0.8, release=0.4), start)
        # the music box walks up and down the chord, an octave or two higher
        ladder = sorted(hz(n) * m for n in chord.split() for m in (2, 4))
        steps = int(round(4 / p["every"]))
        for s in range(steps):
            strong = s == 0
            if not strong and rng.random() > p["chance"]:
                continue
            last = int(np.clip(last + rng.choice([-2, -1, 1, 1, 2]), 0, len(ladder) - 1))
            soft = 1.0 if strong else 0.55 + 0.3 * rng.random()
            x = voice(ladder[last], 2.6, [(1, 1.0, 1), (2.0, 0.30, 1.8), (3.01, 0.10, 3.0), (4.2, 0.05, 5.0)], 0.004, decay=0.75)
            lay(mix, p["bell"] * soft * x, start + s * p["every"] * beat + rng.random() * 0.012, float(rng.uniform(-0.35, 0.35)))
    return room(mix, 2.8, 0.30, p["seed"] + 1)


def write(name, out, lufs=-18.0, peak=-1.5):
    x = piece(PIECES[name])
    for _ in range(3):
        now, tp = BGM.loudness(x)
        gain = min(lufs - now, peak - tp - 0.3)
        x = x * 10 ** (gain / 20)
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, f"bgm_{name}.ogg")
    BGM.ffmpeg("-v", "error", *BGM.RAW, "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1", "-y", path, data=x.astype(np.float32).tobytes())
    r = BGM.check(path, lufs)
    print(("OK  " if r["ok"] else "BAD ") + name, r)
    return r["ok"]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(ROOT, BGM.OUT))
    a = ap.parse_args()
    ok = [write(n, a.out) for n in PIECES]
    sys.exit(0 if all(ok) else 1)


if __name__ == "__main__":
    main()
