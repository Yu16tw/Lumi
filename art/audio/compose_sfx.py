#!/usr/bin/env python3
"""Every short sound of LUMI, played by this script: sine partials and filtered
noise, no samples from anywhere, so all rights belong to LUMI: All Rights Reserved.

    python art/audio/compose_sfx.py            # writes app/assets/audio/ and res/raw/
    python art/audio/compose_sfx.py --out DIR  # assets go under DIR instead

Needs numpy and ffmpeg. Each file is mono, peaks at -7 dBFS, starts and ends on
silence and has nothing shrill (low pass at 7 kHz).
"""
import argparse
import os
import sys
import zlib

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402  (ffmpeg wrapper)

SR = BGM.SR
PEAK = 10 ** (-7 / 20)

# equal-tempered notes used below
G3, C4, E4, F4, G4, A4, C5, D5, E5, F5, G5, A5, B5, C6, D6, E6, G6 = (
    196.0, 261.6, 329.6, 349.2, 392.0, 440.0, 523.3, 587.3, 659.3, 698.5, 784.0, 880.0, 987.8, 1046.5, 1174.7, 1318.5, 1568.0)

# instruments: (partial, level, how much faster than the base it dies)
BELL = [(1, 1.0, 1), (2.0, 0.30, 1.8), (3.01, 0.10, 3.0), (4.2, 0.05, 5.0)]
WOOD = [(1, 1.0, 1), (2.76, 0.22, 3.5), (5.4, 0.06, 6.0)]
SOFT = [(1, 1.0, 1), (2, 0.14, 1.5), (3, 0.04, 2.0)]


def t_(seconds):
    return np.arange(int(seconds * SR)) / SR


def note(f, seconds, partials=BELL, decay=0.18, attack=0.006, level=1.0):
    t = t_(seconds)
    x = sum(a * np.sin(2 * np.pi * f * k * t) * np.exp(-t * d / decay) for k, a, d in partials)
    return level * x * np.minimum(1, t / attack) * np.clip((seconds - t) / 0.02, 0, 1)


def band(rng, x, low, high):
    """Keeps [low, high] Hz of x, with soft edges."""
    n = len(x) * 2
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1)
    shape = 1 / (1 + (low / f) ** 4) / (1 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(x, n) * shape, n)[: len(x)]


def air(rng, seconds, low, high, peak=0.35, level=1.0):
    """A breath of noise that swells and fades; paper, wind, cloth."""
    n = int(seconds * SR)
    p = max(1, int(n * peak))
    env = np.r_[np.sin(np.linspace(0, np.pi / 2, p)) ** 2, np.cos(np.linspace(0, np.pi / 2, n - p)) ** 2]
    y = band(rng, rng.standard_normal(n), low, high) * env
    return level * y / (np.abs(y).max() + 1e-9)


def glide(f0, f1, seconds, attack=0.01, level=1.0):
    t = t_(seconds)
    f = f0 * (f1 / f0) ** (t / seconds)
    return level * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / attack) * (1 - t / seconds) ** 1.5


def seq(*parts):
    """Lays (start seconds, signal) on one track."""
    out = np.zeros(max(int(s * SR) + len(x) for s, x in parts))
    for s, x in parts:
        i = int(s * SR)
        out[i:i + len(x)] += x
    return out


def run(notes, gap, seconds, partials=BELL, decay=0.2, start=0.0):
    return [(start + i * gap, note(f, seconds, partials, decay)) for i, f in enumerate(notes)]


def taps(f, at, level=1.0):
    return (at, note(f, 0.14, WOOD, decay=0.035, attack=0.002, level=level))


def paper(rng, seconds, start=0.0, level=1.0):
    """A page: two soft rustles sliding into each other and a tiny slap."""
    return [(start, air(rng, seconds * 0.7, 700, 4200, 0.45, level)),
            (start + seconds * 0.3, air(rng, seconds * 0.6, 1400, 5500, 0.3, 0.7 * level)),
            (start + seconds * 0.82, air(rng, 0.05, 200, 1500, 0.1, 0.6 * level))]


# id -> (folder, builder(rng))
SFX = {
    # ---- buttons, sheets and the handbook
    "sfx_ui_tap": ("ui", lambda r: note(C5 * 1.5, 0.12, SOFT, decay=0.03, attack=0.003)),
    "sfx_ui_toggle": ("ui", lambda r: seq(taps(E5, 0.0, 0.8), taps(G5, 0.06))),
    "sfx_ui_open_sheet": ("ui", lambda r: seq((0, air(r, 0.22, 500, 3000, 0.6, 0.5)), (0.03, glide(G4, C5, 0.2, 0.05, 0.6)))),
    "sfx_ui_close_sheet": ("ui", lambda r: seq((0, air(r, 0.18, 400, 2400, 0.25, 0.5)), (0.0, glide(C5, G4, 0.18, 0.02, 0.6)))),
    "sfx_ui_bookmark": ("ui", lambda r: seq((0, air(r, 0.09, 1200, 4500, 0.3, 0.45)), taps(A4, 0.07), (0.09, note(E5, 0.22, SOFT, 0.08, level=0.35)))),
    "sfx_ui_page": ("ui", lambda r: seq(*paper(r, 0.30))),
    "sfx_ui_book_open": ("ui", lambda r: seq(taps(G3, 0.0, 0.9), *paper(r, 0.34, 0.08, 0.7), *run([C5, G5], 0.09, 0.5, SOFT, 0.18, 0.28))),
    "sfx_note_open_page": ("ui", lambda r: seq(*paper(r, 0.24), (0.14, note(D5, 0.3, SOFT, 0.1, level=0.3)))),
    "sfx_note_save_pin": ("ui", lambda r: seq(taps(C4, 0.0), (0.0, air(r, 0.04, 1500, 4000, 0.1, 0.4)), taps(G4, 0.09, 0.5))),
    # ---- reminders: calm, never an alarm
    "sfx_notice_complete": ("ui", lambda r: seq(*run([C5, E5, G5], 0.13, 0.9, BELL, 0.3))),
    "sfx_notice_snooze": ("ui", lambda r: seq(*run([G5, E5], 0.28, 0.8, SOFT, 0.3))),
    "sfx_notice_skip": ("ui", lambda r: seq((0, air(r, 0.3, 300, 1800, 0.4, 0.4)), (0.04, note(A4, 0.3, SOFT, 0.1, 0.03, 0.4)))),
    "sfx_med_taken": ("ui", lambda r: seq((0, note(G6, 0.3, [(1, 1, 1), (2.32, 0.3, 2)], 0.06, 0.002, 0.3)), *run([E5, A5], 0.16, 0.7, BELL, 0.25, 0.1))),
    "sfx_med_low_stock": ("ui", lambda r: seq(*run([A4, A4], 0.24, 0.45, WOOD, 0.12))),
    # ---- collecting, the workshop, letters, the academy
    "sfx_starlight_gain": ("ui", lambda r: seq(*run([C6, D6, E6, G6], 0.055, 0.45, BELL, 0.12), (0.0, air(r, 0.35, 3000, 6500, 0.3, 0.12)))),
    "sfx_item_pickup": ("ui", lambda r: seq((0, glide(G4, D6, 0.13, 0.008)), (0.1, note(D6, 0.3, BELL, 0.1, level=0.6)))),
    "sfx_craft_start": ("ui", lambda r: seq(taps(F4, 0.0), taps(F4, 0.14, 0.8), taps(C5, 0.28), (0.3, air(r, 0.35, 600, 3000, 0.5, 0.25)))),
    "sfx_craft_done": ("ui", lambda r: seq(taps(C5, 0.0), *run([G5, C6], 0.1, 0.7, BELL, 0.22, 0.12))),
    "sfx_order_deliver": ("ui", lambda r: seq(taps(G4, 0.0), *run([G4, C5, E5, G5], 0.09, 0.8, BELL, 0.26, 0.08))),
    "sfx_achievement_unlock": ("ui", lambda r: seq(*run([C5, E5, G5, B5, D6], 0.07, 1.2, SOFT, 0.45), (0.35, note(G6, 0.9, BELL, 0.3, level=0.25)))),
    "sfx_academy_levelup": ("ui", lambda r: seq(*run([C5, E5, G5], 0.14, 0.7, BELL, 0.25), *run([C4, G4, C5, E5, G5, C6], 0.012, 1.7, SOFT, 0.7, 0.46),
                                                *run([E6, G6, E6, G6], 0.15, 0.4, BELL, 0.1, 0.7), (0.45, air(r, 1.2, 3500, 6500, 0.3, 0.1)))),
    "sfx_mail_new": ("ui", lambda r: seq(*paper(r, 0.16, 0.0, 0.5), *run([E5, C6], 0.15, 0.7, BELL, 0.22, 0.12))),
    "sfx_camera_shutter": ("ui", lambda r: seq((0, air(r, 0.035, 900, 5500, 0.05, 1.0)), taps(C4, 0.0, 0.5), (0.085, air(r, 0.05, 600, 4000, 0.05, 0.7)), taps(G3, 0.085, 0.4))),
    "sfx_festival_bell": ("ui", lambda r: seq(*[(i * 0.11, note(f, 0.7, [(1, 1, 1), (2.01, 0.35, 1.4), (2.93, 0.18, 2.2)], 0.22, 0.003, 0.8))
                                                for i, f in enumerate([G5, C6, G5, E6, C6])])),
    # ---- the island
    "sfx_creature_greet": ("creatures", lambda r: seq(*run([C5, E5], 0.25, 0.8, BELL, 0.25))),
    "sfx_build_select": ("island", lambda r: seq(taps(A4, 0.0))),
    "sfx_building_tap": ("island", lambda r: seq(taps(D5, 0.0), (0.02, note(A5, 0.25, SOFT, 0.07, level=0.35)))),
    "sfx_build_place": ("island", lambda r: seq((0, glide(G4 * 0.8, C4 * 0.5, 0.16, 0.006)), (0, air(r, 0.14, 120, 900, 0.15, 0.5)), *run([G5, C6], 0.06, 0.45, BELL, 0.1, 0.1))),
    "sfx_build_move": ("island", lambda r: seq((0, air(r, 0.24, 350, 2500, 0.5, 0.6)), (0.0, glide(C4, A4, 0.2, 0.04, 0.5)), taps(E4, 0.22))),
    "sfx_build_paint": ("island", lambda r: seq(*[(i * 0.075 + r.random() * 0.012, air(r, 0.07, 250 + 120 * i, 2200 + 300 * i, 0.2, 0.9 - 0.12 * i)) for i in range(4)], taps(C4, 0.02, 0.5))),
    "sfx_build_invalid": ("island", lambda r: seq(taps(E4 * 0.75, 0.0, 0.8), taps(C4 * 0.75, 0.15))),
    "sfx_build_flip": ("island", lambda r: seq((0, air(r, 0.2, 800, 3800, 0.5, 0.7)), taps(C5, 0.15, 0.5))),
    "sfx_build_recall": ("island", lambda r: seq((0, air(r, 0.45, 500, 3500, 0.85, 0.45)), (0, glide(E4, E5, 0.45, 0.2, 0.4)), (0.42, note(G5, 0.6, BELL, 0.2)))),
    "sfx_zone_unlock": ("island", lambda r: seq((0, air(r, 1.6, 200, 2200, 0.5, 0.45)), *run([C4, E4, G4, C5, E5, G5, C6], 0.13, 1.4, SOFT, 0.5, 0.25),
                                                *run([E6, G6, D6], 0.19, 0.6, BELL, 0.14, 1.25))),
    "sfx_feed_toss": ("island", lambda r: seq((0, air(r, 0.22, 600, 3200, 0.5, 0.6)), (0.2, note(E6, 0.3, BELL, 0.09, level=0.5)))),
    "sfx_feed_eat": ("island", lambda r: seq(*[(s, air(r, 0.07, 500, 3200, 0.12, 0.8)) for s in (0.0, 0.11, 0.3, 0.4)], *run([G5, B5], 0.08, 0.35, BELL, 0.09, 0.56))),
    "sfx_camera_focus": ("island", lambda r: seq((0, air(r, 0.5, 300, 2600, 0.45, 0.7)), (0.3, note(C6, 0.3, SOFT, 0.08, level=0.2)))),
}

# sounds a notification channel can use (res/raw, never committed)
NOTIF = {
    "notif_starbell": lambda r: seq(*run([C5, E5, G5], 0.3, 1.6, BELL, 0.55)),
    "notif_musicbox": lambda r: seq(*run([E5, G5, C6, G5], 0.28, 1.4, BELL, 0.45)),
    "notif_waterdrop": lambda r: seq(*[(s, seq((0, glide(f * 0.7, f * 1.3, 0.07, 0.004)), (0.04, note(f, 1.4, SOFT, 0.45, level=0.7)))) for s, f in ((0, E5), (0.4, A5), (0.8, C5))]),
    "notif_cloud_chime": lambda r: seq((0, note(A4, 1.8, SOFT, 1.2, 0.12)), (0, air(r, 1.6, 900, 3000, 0.3, 0.06)), *run([C6, A5, E6], 0.37, 1.0, WOOD, 0.25, 0.2)),
    "notif_warm_chord": lambda r: seq(*run([C4, E4, G4, 493.9], 0.09, 2.0, SOFT, 0.9)),
}


def render(name, build):
    # the seed follows the name, so adding a sound never changes the others
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    x = build(rng)
    x = band(rng, x - x.mean(), 90, 7000)
    a, b = int(0.002 * SR), int(0.03 * SR)
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x / np.abs(x).max() * PEAK


def save(x, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    BGM.ffmpeg("-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
               "-map_metadata", "-1", "-y", path, data=x.astype(np.float32).tobytes())


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(ROOT, "app", "assets", "audio"))
    ap.add_argument("--raw", default=os.path.join(ROOT, "app", "android", "app", "src", "main", "res", "raw"))
    a = ap.parse_args()
    for name, (folder, build) in SFX.items():
        save(render(name, build), os.path.join(a.out, folder, f"{name}.ogg"))
    for name, build in NOTIF.items():
        save(render(name, build), os.path.join(a.raw, f"{name}.ogg"))
    print(f"{len(SFX)} effects, {len(NOTIF)} notification sounds")


if __name__ == "__main__":
    main()
