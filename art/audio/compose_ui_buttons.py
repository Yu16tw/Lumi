#!/usr/bin/env python3
"""The six button sounds of LUMI, made of the same wood, tine and paper as
"The Music Box on the Clouds". Synthesised here, no samples from anywhere:
All Rights Reserved, for LUMI only.

    python art/audio/compose_ui_buttons.py                  # writes app/assets/audio/ui/ and checks
    python art/audio/compose_ui_buttons.py --out DIR        # somewhere else
    python art/audio/compose_ui_buttons.py --preview DIR    # also one MP3 to listen to

Needs numpy<2, scipy and ffmpeg. The sound files are never committed.
"""
import argparse
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402  (ffmpeg wrapper)
sys.path.insert(0, HERE)
import instruments as I  # noqa: E402

SR = I.SR
PEAK = 10 ** (-6 / 20)          # no file goes above this
FLOOR = 10 ** (-8.5 / 20)       # make_audio.py reads a mono file 3 dB low and wants -12 or more
WINDOW = int(.05 * SR)


def hz(name):
    return I.hz(I.midi(name))


def seq(*parts):
    """Lays (start seconds, signal) on one track."""
    out = np.zeros(max(int(s * SR) + len(x) for s, x in parts))
    for s, x in parts:
        i = int(s * SR)
        out[i:i + len(x)] += x
    return out


def bend(f0, f1, seconds, settle, decay, attack=.004):
    """A round tone that slides from [f0] to [f1]: the springy part of a sound."""
    t = I.times(seconds)
    f = f1 + (f0 - f1) * np.exp(-t / settle)
    p = 2 * np.pi * np.cumsum(f) / SR
    return I.edges((np.sin(p) + .12 * np.sin(2 * p)) * np.exp(-t / decay), t, attack, .03)


def rustle(seed, seconds, low, high):
    x = I.breath_noise(seed, int(seconds * SR), low, high)
    return x / np.abs(x).max() * np.sin(np.linspace(0, np.pi, len(x))) ** 2


def cut(x, seconds, release=.06):
    """A short note of an instrument that would otherwise ring on."""
    x = x[:int(seconds * SR)]
    return I.edges(x.copy(), I.times(len(x) / SR)[:len(x)], .001, release)


def tap():
    """A light wooden 'bup'."""
    return seq((0, bend(330, 620, .12, .018, .032)), (0, .45 * cut(I.marimba(hz("E5"), .1), .12)))


def confirm():
    """'Ding-lu': two tines going up."""
    return seq((0, cut(I.kalimba(hz("E5"), .1), .3, .12)), (.095, cut(I.kalimba(hz("A5"), .2), .45, .2)))


def back():
    """A soft low 'dong' that settles downwards."""
    return seq((0, bend(300, 220, .3, .05, .085, .008)), (0, .35 * cut(I.marimba(hz("A3"), .2), .26)))


def tab():
    """A page turned, brushing a wind chime."""
    chime = [(.05 + i * .042, .2 * cut(I.music_box(hz(n), .1, i % 3), .22, .12)) for i, n in enumerate(("A5", "C6", "D6"))]
    return seq((0, .5 * rustle(11, .17, 500, 2000)), (.07, .3 * rustle(12, .12, 900, 2300)), *chime)


def reward():
    """'Ding-ling': a little fall of starlight."""
    notes = (("G5", 0, .8), ("C6", .075, .85), ("E6", .15, 1.0), ("G6", .245, .55))
    return seq(*[(at, a * cut(I.music_box(hz(n), .5, i % 3), .75, .35)) for i, (n, at, a) in enumerate(notes)])


def toggle():
    """A springy 'pa-da': two wooden clicks, the second one hopping up."""
    return seq((0, .8 * cut(I.marimba(hz("A4"), .05), .06, .02)), (0, .5 * bend(520, 360, .05, .012, .016, .002)),
               (.07, bend(440, 700, .11, .022, .03, .002)), (.07, .4 * cut(I.marimba(hz("E5"), .05), .1, .04)))


# id -> (builder, loudness next to the others in dB)
SOUNDS = {
    "sfx_btn_tap": (tap, -2.0),
    "sfx_btn_confirm": (confirm, 0.0),
    "sfx_btn_back": (back, -1.0),
    "sfx_btn_tab": (tab, -3.0),
    "sfx_btn_reward": (reward, 0.0),
    "sfx_btn_toggle": (toggle, -2.0),
}
TARGET = -14.0                  # dB RMS of the loudest 50 ms, before the offsets


def soften(x):
    """Rumble out below 110 Hz, and 2.5-6 kHz pushed far down."""
    n = 2 ** int(np.ceil(np.log2(len(x) * 2)))
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1)
    g = 1 / np.sqrt(1 + (110 / f) ** 6)
    g /= np.sqrt(1 + (f / 2300) ** 16)
    return np.fft.irfft(np.fft.rfft(x, n) * g, n)[:len(x)]


def loudness(x):
    """dB RMS of the loudest 50 ms."""
    p = np.convolve(x * x, np.ones(WINDOW) / WINDOW, "full")
    return 10 * np.log10(p.max() + 1e-20)


def render(name):
    build, offset = SOUNDS[name]
    x = soften(np.r_[build(), np.zeros(int(.02 * SR))])
    a, b = int(.002 * SR), int(.035 * SR)
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 2
    x *= 10 ** ((TARGET + offset - loudness(x)) / 20)
    top = np.abs(x).max()
    return x * (min(PEAK, max(FLOOR, top)) / top)


def save(x, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    BGM.ffmpeg("-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
               "-map_metadata", "-1", "-y", path, data=x.astype(np.float32).tobytes())


def decode(path):
    raw, _ = BGM.ffmpeg("-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-")
    return np.frombuffer(raw, np.float32).astype(np.float64)


def measure(x):
    power = np.abs(np.fft.rfft(x, 1 << 17)) ** 2
    f = np.fft.rfftfreq(1 << 17, 1 / SR)
    return dict(seconds=len(x) / SR, peak=20 * np.log10(np.abs(x).max() + 1e-12),
                edge=max(np.abs(x[:32]).max(), np.abs(x[-32:]).max()),
                harsh=10 * np.log10(power[(f >= 2500) & (f <= 6000)].sum() / power.sum() + 1e-20),
                loud=loudness(x), spectrum=np.sqrt(power) / np.linalg.norm(np.sqrt(power)))


def check(folder):
    """Reads the files back: short, soft, no clicks, evenly loud, six different sounds."""
    bad, got = [], {}
    for name in SOUNDS:
        path = os.path.join(folder, f"{name}.ogg")
        if not os.path.isfile(path):
            bad.append(f"{name}: missing")
            continue
        m = got[name] = measure(decode(path))
        print(f"{name:18} {m['seconds']:5.2f}s peak {m['peak']:6.1f} loud {m['loud']:6.1f} 2.5-6k {m['harsh']:6.1f} dB")
        if not (.08 <= m["seconds"] <= 1.2 and -9 <= m["peak"] <= -5 and m["edge"] < .02 and m["harsh"] <= -30):
            bad.append(f"{name}: seconds {m['seconds']:.2f} peak {m['peak']:.1f} edge {m['edge']:.3f} harsh {m['harsh']:.1f}")
    if got:
        loud = [m["loud"] for m in got.values()]
        if max(loud) - min(loud) > 6:
            bad.append(f"loudness spread {max(loud) - min(loud):.1f} dB")
    names = list(got)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            alike = float(got[a]["spectrum"] @ got[b]["spectrum"])
            if alike > .9:
                bad.append(f"{a} and {b} sound alike ({alike:.2f})")
    for b in bad:
        print("BAD", b)
    print(f"button sounds: {'OK' if not bad else 'FAILED'}")
    return not bad


def preview(folder, out):
    """All six in order, each twice, with a breath between them."""
    silence = lambda s: np.zeros(int(s * SR))  # noqa: E731
    parts = [silence(.3)]
    for name in SOUNDS:
        x = decode(os.path.join(folder, f"{name}.ogg"))
        parts += [x, silence(.35), x, silence(1.1)]
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "ui_buttons_preview.mp3")
    BGM.ffmpeg("-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libmp3lame", "-q:a", "2",
               "-map_metadata", "-1", "-y", path, data=np.concatenate(parts).astype(np.float32).tobytes())
    print(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(ROOT, "app", "assets", "audio"))
    ap.add_argument("--preview")
    a = ap.parse_args()
    folder = os.path.join(a.out, "ui")
    for name in SOUNDS:
        save(render(name), os.path.join(folder, f"{name}.ogg"))
    ok = check(folder)
    if a.preview:
        preview(folder, a.preview)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
