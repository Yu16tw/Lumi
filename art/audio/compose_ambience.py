#!/usr/bin/env python3
"""The seven looping sounds of LUMI's surroundings, played by this script: breeze,
fountain, garden wind chimes, night meadow, cloud sea, soft rain and dawn mist.
Filtered noise and sines only; no samples, so all rights belong to LUMI: All Rights Reserved.

    python art/audio/compose_ambience.py            # writes app/assets/audio/ambience/
    python art/audio/compose_ambience.py --out DIR  # somewhere else

Needs numpy and ffmpeg. Everything is built around the loop, so there is no seam.
"""
import argparse
import os
import sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402  (loudness meter and checks)

SR = BGM.SR
OUT = os.path.join("app", "assets", "audio", "ambience")


def noise(rng, seconds, low, high):
    """Band-limited noise that loops: shaped in the spectrum of the whole piece."""
    n = int(seconds * SR)
    f = np.fft.rfftfreq(n, 1 / SR)
    shape = 1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n)
    return x / np.abs(x).max()


def swell(n, rng, depth, waves):
    """A slow rise and fall; whole periods only, so the loop stays closed."""
    t = np.arange(n) / n
    s = sum(np.sin(2 * np.pi * (k * t + rng.random())) for k in waves) / len(waves)
    return 1 + depth * s


def lay(mix, x, at, pan):
    i = (int(at * SR) + np.arange(len(x))) % len(mix)
    np.add.at(mix[:, 0], i, x * np.cos((pan + 1) * np.pi / 4))
    np.add.at(mix[:, 1], i, x * np.sin((pan + 1) * np.pi / 4))


def rain(seconds=48.0):
    rng = np.random.default_rng(41)
    n = int(seconds * SR)
    mix = np.zeros((n, 2))
    for c in range(2):
        mix[:, c] = 0.20 * noise(rng, seconds, 500, 5200) * swell(n, rng, 0.12, (3, 7)) + 0.12 * noise(rng, seconds, 90, 700)
    # single drops on leaves and roofs
    for _ in range(int(seconds * 14)):
        long = 0.012 + 0.025 * rng.random()
        t = np.arange(int(long * SR)) / SR
        f = 1400 + 2600 * rng.random()
        drop = np.sin(2 * np.pi * f * t) * np.exp(-t * 5 / long) * np.minimum(1, t / 0.001)
        lay(mix, 0.05 * rng.random() ** 2 * drop, rng.random() * seconds, rng.uniform(-0.9, 0.9))
    return mix


def mist(seconds=56.0):
    rng = np.random.default_rng(53)
    n = int(seconds * SR)
    mix = np.zeros((n, 2))
    for c in range(2):
        mix[:, c] = 0.16 * noise(rng, seconds, 120, 900) * swell(n, rng, 0.45, (2, 3, 5))
    for k in range(9):
        t = np.arange(int(3.5 * SR)) / SR
        f = float(rng.choice([784.0, 880.0, 1046.5, 1174.7]))
        chime = (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 2.01 * t)) * np.exp(-t / 0.9) * np.minimum(1, t / 0.02)
        lay(mix, 0.022 * chime * np.clip((3.5 - t) / 0.2, 0, 1), (k + 0.6 * rng.random()) * seconds / 9, rng.uniform(-0.6, 0.6))
    return mix


def bed(rng, seconds, layers):
    """Stereo noise layers: (level, low Hz, high Hz, swell depth, swell waves)."""
    n = int(seconds * SR)
    mix = np.zeros((n, 2))
    for c in range(2):
        for level, low, high, depth, waves in layers:
            mix[:, c] += level * noise(rng, seconds, low, high) * swell(n, rng, depth, waves)
    return mix


def ping(f, seconds, decay, partials=((1, 1.0), (2.01, 0.2))):
    t = np.arange(int(seconds * SR)) / SR
    x = sum(a * np.sin(2 * np.pi * f * k * t) for k, a in partials)
    return x * np.exp(-t / decay) * np.minimum(1, t / 0.01) * np.clip((seconds - t) / 0.05, 0, 1)


def breeze(seconds=50.0):
    rng = np.random.default_rng(61)
    return bed(rng, seconds, [(0.16, 150, 800, 0.5, (3, 5, 8)), (0.05, 1500, 4500, 0.7, (5, 11))])


def fountain(seconds=40.0):
    rng = np.random.default_rng(67)
    mix = bed(rng, seconds, [(0.09, 700, 4800, 0.15, (7, 13)), (0.07, 200, 900, 0.2, (11,))])
    for _ in range(int(seconds * 22)):   # bubbles: short upward chirps
        t = np.arange(int((0.02 + 0.03 * rng.random()) * SR)) / SR
        f = 500 + 1100 * rng.random()
        drop = np.sin(2 * np.pi * (f * t + f * 6 * t * t)) * np.sin(np.pi * t / t[-1]) ** 2
        lay(mix, 0.045 * rng.random() ** 2 * drop, rng.random() * seconds, rng.uniform(-0.6, 0.6))
    return mix


def windchime(seconds=52.0):
    rng = np.random.default_rng(71)
    mix = bed(rng, seconds, [(0.07, 200, 1200, 0.45, (2, 5)), (0.02, 1800, 4000, 0.6, (7,))])
    for k in range(14):                  # gusts of two to four chimes
        at = (k + 0.7 * rng.random()) * seconds / 14
        for j in range(int(rng.integers(2, 5))):
            f = float(rng.choice([1046.5, 1174.7, 1318.5, 1568.0, 1760.0]))
            lay(mix, 0.028 * (0.4 + 0.6 * rng.random()) * ping(f, 3.0, 0.8, ((1, 1.0), (2.76, 0.18))), at + j * 0.19, rng.uniform(-0.7, 0.7))
    return mix


def meadow(seconds=48.0):
    rng = np.random.default_rng(73)
    mix = bed(rng, seconds, [(0.09, 120, 700, 0.35, (2, 3)), (0.012, 2000, 5000, 0.3, (5,))])
    for f, every, level, pan in ((4200.0, 1.5, 0.016, -0.55), (3800.0, 2.0, 0.011, 0.5), (4650.0, 3.0, 0.007, 0.1)):
        t = np.arange(int(0.45 * SR)) / SR   # one cricket: a short train of soft pulses
        chirp = np.sin(2 * np.pi * f * t) * np.clip(np.sin(2 * np.pi * 26 * t), 0, 1) ** 2 * np.sin(np.pi * t / 0.45)
        for i in range(int(seconds / every)):
            lay(mix, level * chirp, i * every + 0.08 * rng.random(), pan)
    return mix


def cloud(seconds=54.0):
    rng = np.random.default_rng(79)
    return bed(rng, seconds, [(0.20, 80, 450, 0.45, (2, 3, 5)), (0.04, 450, 1100, 0.6, (3, 7))])


PIECES = {"amb_sky_breeze": breeze, "amb_water_fountain": fountain, "amb_garden_windchime": windchime,
          "amb_night_meadow": meadow, "amb_cloud_mist": cloud, "amb_soft_rain": rain, "amb_dawn_mist": mist}


def write(name, out, lufs, peak=-1.5):
    x = PIECES[name]()
    for _ in range(3):
        now, tp = BGM.loudness(x)
        x = x * 10 ** (min(lufs - now, peak - tp - 0.3) / 20)
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, f"{name}.ogg")
    BGM.ffmpeg("-v", "error", *BGM.RAW, "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1", "-y", path, data=x.astype(np.float32).tobytes())
    r = BGM.check(path, lufs)
    print(("OK  " if r["ok"] else "BAD ") + name, r)
    return r["ok"]


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(ROOT, OUT))
    # as quiet as the other ambience pieces, not as loud as the music
    ap.add_argument("--lufs", type=float, default=-24.0)
    a = ap.parse_args()
    ok = [write(n, a.out, a.lufs) for n in PIECES]
    sys.exit(0 if all(ok) else 1)


if __name__ == "__main__":
    main()
