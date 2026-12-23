"""The little orchestra of "The Music Box on the Clouds": every instrument is
additive sine partials and filtered noise (docs/music_box_score.md, 2.5).
No samples. All Rights Reserved, for LUMI only.

Every function returns a mono float array; [f] is in Hz and [d] is the written
length in seconds (the tail may ring on past it).
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import voices as VOICES  # noqa: E402  (formants of the tiny vocal tract)

SR = 44100
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(note):
    """'F#4' / 'Ab4' -> MIDI number."""
    return NAMES[note[0]] + note.count("#") - note[1:].count("b") + 12 * (int(note[-1]) + 1)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def times(seconds):
    return np.arange(int(seconds * SR)) / SR


def edges(x, t, attack, release=0.05):
    """Raised-cosine attack and a soft end, so no note ever clicks."""
    a = np.clip(t / attack, 0, 1)
    r = np.clip((len(t) / SR - t) / release, 0, 1)
    return x * (0.5 - 0.5 * np.cos(np.pi * a)) * (0.5 - 0.5 * np.cos(np.pi * r))


def modes(f, seconds, partials, attack, decay, release=0.05):
    """Struck or plucked: (ratio, level, how much faster it dies)."""
    t = times(seconds)
    x = sum(a * np.sin(2 * np.pi * f * k * t) * np.exp(-t * q / decay) for k, a, q in partials if f * k < 0.45 * SR)
    return edges(x, t, attack, release)


def breath_noise(seed, n, low, high):
    rng = np.random.default_rng(seed)
    f = np.fft.rfftfreq(n, 1 / SR)
    shape = 1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n)
    return x / (np.std(x) + 1e-9)


def phase(f, t, cents=0.0, rate=5.0, after=0.0):
    """Phase of a held tone with a vibrato that comes in after [after] seconds."""
    depth = (2 ** (cents / 1200) - 1) * np.clip((t - after) / 0.3, 0, 1)
    return 2 * np.pi * np.cumsum(f * (1 + depth * np.sin(2 * np.pi * rate * t))) / SR


def music_box(f, d):
    return modes(f, min(3.0, d + 1.8), [(1, 1, 1), (2, .30, 1.8), (3.01, .10, 3), (4.2, .05, 5)], .004, .75, .3)


def harp(f, d, decay=None):
    decay = decay or (2.2 if f < 200 else 1.4)
    seconds = min(3.6, max(d, decay * 2))
    x = modes(f, seconds, [(k, 1 / k ** 1.6, 1 + 0.35 * (k - 1)) for k in range(1, 11)], .003, decay, .3)
    n = int(.012 * SR)
    pluck = breath_noise(int(f * 10), n, 400, 2500) * np.sin(np.linspace(0, np.pi, n)) ** 2
    x[:n] += 10 ** (-30 / 20) * pluck
    return x


def recorder(f, d):
    t = times(d + .09)
    p = phase(f, t, 8, 4.8)
    x = sum(a * np.sin(k * p) for k, a in ((1, 1), (2, .08), (3, .16), (5, .04)) if f * k < .45 * SR)
    x = x + 10 ** (-32 / 20) * breath_noise(int(f), len(t), f, 3 * f)
    return edges(x, t, .045, .09)


def flute(f, d):
    t = times(d + .12)
    p = phase(f, t, 9, 5.0, .3)
    x = sum(a * np.sin(k * p) for k, a in ((1, 1), (2, .35), (3, .12), (4, .04)) if f * k < .45 * SR)
    x = x + 10 ** (-28 / 20) * breath_noise(int(f) + 1, len(t), 1500, 5000)
    return edges(x, t, .06, .12)


def strings(f, d, attack=.6):
    """Three players a little apart, rounded off above 2.8 kHz."""
    t = times(d + 1.5)
    x = 0
    for j, cents in enumerate((-5, 0, 5)):
        g = f * 2 ** (cents / 1200)
        for k in range(1, 13):
            if g * k < .45 * SR:
                x = x + np.sin(2 * np.pi * g * k * t + 2.4 * j + 1.7 * k * k) / k / (1 + (g * k / 2800) ** 4)
    return edges(x / 3, t, min(attack, d * .8), 1.5)


def bowed(f, d, body=(220, 450, 900), attack=.09, release=.2, slide_from=None):
    """Cello (or, with a higher body, violin)."""
    t = times(d + release)
    start = f * .97 if slide_from is None else slide_from
    glide = start + (f - start) * np.clip(t / .04, 0, 1)
    p = phase(glide, t, 12, 5.2, .4)
    x = 0
    for k in range(1, 17):
        if f * k >= .45 * SR:
            break
        res = 1 + sum(1.4 / (1 + ((f * k - b) / (.18 * b)) ** 2) for b in body)
        x = x + res * np.sin(k * p) / k / (1 + (f * k / 3200) ** 4)
    x = x + 10 ** (-36 / 20) * breath_noise(int(f) + 2, len(t), 800, 4000)
    return edges(x, t, attack, release)


def pizz(f, d):
    return modes(f, .9, [(k, 1 / k ** 1.6 / (1 + (f * k / 1800) ** 4), 1 + .35 * (k - 1)) for k in range(1, 11)], .006, .35, .1)


def piano(f, d):
    x = 0
    for cents in (-.5, .5):
        g = f * 2 ** (cents / 1200)
        x = x + modes(g, min(4.0, d + 2.2), [(k * np.sqrt(1 + .0004 * k * k), 1 / k ** 1.5 / (1 + (g * k / 3000) ** 4), 1 + .3 * (k - 1))
                                            for k in range(1, 13)], .005, 1.8, .4)
    return x / 2


def horn(f, d):
    t = times(d + .3)
    p = phase(f, t)
    swell = np.clip(t / .5, 0, 1)
    x = sum((.55 + .45 * swell) ** (k - 1) / k ** 1.2 / (1 + (f * k / 1400) ** 4) * np.sin(k * p) for k in range(1, 9))
    return edges(x, t, .12, .3)


def choir(f, d, vowel="u", attack=.9, singers=6, seed=1):
    """A small humming choir: vowel formants of voices.py, no words."""
    rng = np.random.default_rng(seed + int(f))
    t = times(d + 1.5)
    formants = np.array(VOICES.V[vowel], float) * 1.25
    out = np.zeros(len(t))
    for _ in range(singers):
        g = f * 2 ** (rng.uniform(-9, 9) / 1200)
        late = rng.uniform(0, .08)
        p = phase(g, t, rng.uniform(6, 12), rng.uniform(4.6, 5.4), .25) + rng.uniform(0, 6.3)
        x = sum(float(VOICES.gain(np.array([g * k]), formants[None])[0]) * np.sin(k * p) / k ** 1.3 for k in range(1, 17) if g * k < 7000)
        out += edges(x, np.clip(t - late, 0, None), attack, 1.5)
    return edges(out / singers, t, .02, 1.5)


def celesta(f, d):
    return modes(f, 2.2, [(1, 1, 1), (4, .18, 3), (10, .02, 8)], .003, 1.0, .3)


def glockenspiel(f, d):
    return modes(f, 3.0, [(1, 1, 1), (2.76, .25, 2.5), (5.40, .08, 5)], .002, 1.6, .4)


def windchime(f, d, seed=5):
    """Three to five small bells, a little apart."""
    rng = np.random.default_rng(seed + int(f))
    n = int(rng.integers(3, 6))
    at = np.cumsum(rng.uniform(.04, .11, n)) - .04
    out = np.zeros(int((at[-1] + 1.8) * SR) + 1)
    for i, s in enumerate(at):
        x = modes(f * (1, 1.122, 1.26, 1.498, 1.682)[i], 1.8, [(1, 1, 1), (2.76, .25, 2.5)], .002, .8, .3)
        j = int(s * SR)
        out[j:j + len(x)] += x * (1 - .12 * i)
    return out


def xylophone(f, d):
    return modes(f, 1.2, [(1, 1, 1), (3.93, .20, 4), (9.2, .04, 8)], .002, .28, .1)


def bell(f, d):
    return modes(f, 1.6, [(1, 1, 1), (2.76, .2, 2.5), (5.40, .06, 5)], .002, .5, .2)
