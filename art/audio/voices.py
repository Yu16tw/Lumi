"""Voices of the ten friends, synthesised from scratch (numpy only, no samples,
no third-party licence, no credits; All Rights Reserved, for LUMI only).

    python voices.py OUT_DIR        -> <id>_{pet,happy,pickup,sleep}.ogg, 44.1 kHz mono

A tiny vocal tract is modelled per friend: an additive glottal source whose
harmonics are weighted by moving formants, breath noise shaped by the same
formants, plus growl / roll / purr modulation. Every friend has its own pitch
range, tract length, vowels, breathiness and rhythm; nothing is pitch-shifted
from another friend.
"""
import os
import subprocess
import sys

import numpy as np
from scipy import signal

SR, HOP = 44100, 64
V = {  # vowel formants of an adult tract (Hz); scaled up by 1 / tract length
    "a": (780, 1250, 2650, 3700), "e": (520, 1850, 2600, 3700), "i": (300, 2300, 3000, 3900), "o": (470, 850, 2550, 3500),
    "u": (330, 780, 2350, 3400), "m": (270, 1050, 2200, 3300), "n": (290, 1500, 2500, 3400), "ae": (680, 1700, 2500, 3600), "w": (310, 640, 2300, 3300)}
BW = (80, 110, 170, 260)


def curve(pts, n):
    """Smooth control curve through (time 0..1, value)."""
    t, v = zip(*pts)
    x = np.linspace(0, 1, n)
    y = np.interp(x, t, v)
    k = max(3, n // 9) | 1                                         # rounded, never angular
    w = np.hanning(k + 2)[1:-1]
    return np.convolve(np.pad(y, k // 2, mode="edge"), w / w.sum(), "valid")


def tract(vowels, n, scale):
    """Formant tracks: vowels = [(time, name)]."""
    F_ = np.array([V[v] for _, v in vowels], float) * scale
    t = [p for p, _ in vowels]
    return np.stack([curve(list(zip(t, F_[:, i])), n) for i in range(4)], 1)


def gain(f, F_, nasal=0.0):
    """Magnitude of the formant filter at frequencies f (n,) for one frame set."""
    g = np.zeros(np.broadcast(f, F_[..., 0]).shape)
    for i, (b, a) in enumerate(zip(BW, (1.0, 0.72, 0.42, 0.22))):
        bw = b * (1 + F_[..., i] / 2600)
        g = g + a / np.sqrt(1 + ((f - F_[..., i]) / (0.5 * bw)) ** 2)
    if nasal:
        g = g * (1 - nasal * 0.75 / (1 + ((f - 1100) / 260) ** 2)) + nasal * 0.7 / np.sqrt(1 + ((f - 270) / 60) ** 2)
    return g


def voice(dur, f0, vowels, amp, scale, tilt=1.5, breath=0.12, nasal=0.0, vib=(0, 0), jitter=0.006, rough=0.0, roll=(0, 0), trem=(0, 0), soft=0.0, seed=1):
    """One syllable. f0 / amp are (time, value) curves; vib, trem, roll = (Hz, depth)."""
    rng = np.random.default_rng(seed)
    N = int(dur * SR)
    n = N // HOP + 2
    tt = np.arange(n) * HOP / SR
    p = curve(f0, n)
    wob = signal.lfilter([1], [1, -0.94], rng.normal(size=n)) * 0.34
    p = p * (1 + jitter * wob) * (1 + vib[1] * np.sin(2 * np.pi * vib[0] * tt) * np.clip(tt / (0.35 * dur), 0, 1))
    F_ = tract(vowels, n, scale)
    A = np.clip(curve(amp, n), 0, None)
    if trem[0]:
        A = A * (1 - trem[1] * (0.5 - 0.5 * np.cos(2 * np.pi * trem[0] * tt)))
    if roll[0]:                                                   # rolled "rrr": quick soft closures
        A = A * (1 - roll[1] * np.clip(np.sin(2 * np.pi * roll[0] * tt), 0, 1) ** 1.5)
    up = np.arange(N) / HOP
    idx = np.arange(n)
    ph = 2 * np.pi * np.cumsum(np.interp(up, idx, p)) / SR
    x = np.zeros(N)
    H = int(min(60, 0.42 * SR / p.min()))
    for h in range(1, H + 1):
        fh = p * h
        a = h ** (-tilt) * gain(fh, F_, nasal) * (fh < 0.42 * SR) * np.exp(-soft * (h - 1))
        x += np.interp(up, idx, a * A) * np.sin(h * ph + rng.uniform(0, 0.5))
    if rough:                                                     # sub-harmonic grain
        x *= 1 - rough * (0.5 - 0.5 * np.cos(ph / 2 + 0.4 * np.interp(up, idx, wob)))
    # breath: white noise pushed through the same formants, pulsing with the voice
    if breath:
        L = 1024
        nz = rng.normal(size=N + 2 * L)
        f, t, Z = signal.stft(nz, SR, nperseg=L, noverlap=L - 256)
        k = np.clip((t * SR / HOP).astype(int), 0, n - 1)
        G = gain(f[:, None], F_[k][None], nasal) * A[k][None] ** 0.8
        _, y = signal.istft(Z * G * (f[:, None] / 2500.0 + 0.25) / (1 + (f[:, None] / 4600.0) ** 4), SR, nperseg=L, noverlap=L - 256)
        y = y[:N] * (0.65 + 0.35 * np.cos(ph))
        x = x + breath * y * (np.sqrt(np.mean(x ** 2)) / (np.sqrt(np.mean(y ** 2)) + 1e-9))
    return x


def purr(dur, amp, f0=26, scale=1.3, seed=1, bright=900):
    """Sleepy purr: soft low pulses with breathy bursts."""
    rng = np.random.default_rng(seed)
    N = int(dur * SR)
    t = np.arange(N) / SR
    A = np.interp(t / dur, *zip(*amp))
    ph = np.cumsum(f0 * (1 + 0.05 * np.sin(2 * np.pi * 1.7 * t))) / SR
    pulse = np.clip(np.cos(2 * np.pi * ph), 0, 1) ** 3
    nz = signal.sosfilt(signal.butter(2, (140 * scale, bright * scale), "band", fs=SR, output="sos"), rng.normal(size=N))
    body = np.sin(2 * np.pi * 95 * scale * t) * pulse
    return (nz / nz.std() * 0.5 * (0.25 + pulse) + 0.8 * body) * A


def breathy(dur, amp, lo, hi, seed=1):
    """Air only: a sleepy sigh or a little nose puff."""
    rng = np.random.default_rng(seed)
    N = int(dur * SR)
    t = np.linspace(0, 1, N)
    y = signal.sosfilt(signal.butter(2, (lo, hi), "band", fs=SR, output="sos"), rng.normal(size=N))
    return y / y.std() * np.interp(t, *zip(*amp))


def seq(*parts):
    """Lay parts [(start seconds, signal, gain)] on one track."""
    N = max(int(s * SR) + len(x) for s, x, _ in parts)
    y = np.zeros(N + 1)
    for s, x, g in parts:
        i = int(s * SR)
        y[i:i + len(x)] += x / (np.abs(x).max() + 1e-9) * g
    return y


env = lambda a=0.12, r=0.45, s=0.85: [(0, 0), (a, 1), (1 - r, s), (1 - r * 0.45, s * 0.42), (1 - r * 0.15, s * 0.10), (1, 0)]


# --------------------------------------------------------------------------- the cast
def lumia(k):        # calm round owl: "hoo", almost pure tone, warm air
    c = dict(scale=1.35, tilt=2.5, breath=0.30, jitter=0.004, soft=0.35)
    hoo = lambda d, a, b, e, s: voice(d, [(0, a * 0.90), (0.25, b), (1, e)], [(0, "w"), (0.3, "u"), (1, "w")], env(0.18, 0.5), vib=(5.2, 0.010), seed=s, **c)
    return {"pet": lambda: seq((0, hoo(0.26, 392, 400, 392, 1), .7), (0.30, hoo(0.58, 440, 466, 392, 2), 1.0)),
            "happy": lambda: seq((0, hoo(0.17, 440, 452, 440, 3), .75), (0.21, hoo(0.17, 494, 505, 494, 4), .85), (0.43, hoo(0.56, 587, 600, 494, 5), 1.0)),
            "pickup": lambda: hoo(0.46, 392, 430, 587, 6),
            "sleep": lambda: seq((0, hoo(0.80, 330, 336, 294, 7), 1.0), (0.62, breathy(0.55, [(0, 0), (.4, 1), (1, 0)], 350, 1500, 8), 0.16))}[k]()


def puffy(k):        # slow nasal panda cub: "mm-ma"
    c = dict(scale=1.45, tilt=1.75, breath=0.13, jitter=0.007)
    mm = lambda d, f, vow, nas, s, a=0.16: voice(d, f, vow, env(a, 0.45), nasal=nas, seed=s, **c)
    return {"pet": lambda: seq((0, mm(0.72, [(0, 330), (.35, 392), (1, 311)], [(0, "m"), (.30, "m"), (.55, "a"), (1, "o")], 0.55, 1), 1.0)),
            "happy": lambda: seq((0, mm(0.30, [(0, 392), (.5, 466), (1, 415)], [(0, "m"), (.4, "a"), (1, "a")], 0.35, 2), .85), (0.34, mm(0.52, [(0, 440), (.4, 554), (1, 415)], [(0, "m"), (.35, "a"), (1, "o")], 0.35, 3), 1.0)),
            "pickup": lambda: mm(0.46, [(0, 349), (.5, 392), (1, 523)], [(0, "m"), (.6, "m"), (1, "u")], 0.70, 4),
            "sleep": lambda: seq((0, mm(0.95, [(0, 294), (.3, 311), (1, 233)], [(0, "m"), (.5, "n"), (1, "m")], 0.85, 5, 0.25), 1.0), (0.80, breathy(0.40, [(0, 0), (.3, 1), (1, 0)], 300, 1300, 6), 0.14))}[k]()


def fiona(k):        # crystal fox: bright sweet "ying"
    c = dict(scale=1.75, tilt=1.55, breath=0.10, jitter=0.005)
    yi = lambda d, f, s, nas=0.30, vib=(6.2, 0.018), v=((0, "i"), (.35, "e"), (.75, "i"), (1, "n")): voice(d, f, list(v), env(0.10, 0.45), nasal=nas, vib=vib, seed=s, **c)
    return {"pet": lambda: yi(0.78, [(0, 698), (.22, 932), (.55, 880), (1, 659)], 1),
            "happy": lambda: seq((0, yi(0.15, [(0, 784), (.5, 1047), (1, 880)], 2, .2, (0, 0)), .8), (0.20, yi(0.15, [(0, 880), (.5, 1175), (1, 988)], 3, .2, (0, 0)), .9), (0.42, yi(0.50, [(0, 932), (.3, 1319), (1, 880)], 4), 1.0)),
            "pickup": lambda: yi(0.42, [(0, 659), (.6, 880), (1, 1175)], 5, .25, (0, 0)),
            "sleep": lambda: seq((0, yi(0.82, [(0, 622), (.25, 659), (1, 466)], 6, .55, (4.5, .012), ((0, "n"), (.4, "i"), (1, "n"))), 1.0), (0.66, breathy(0.45, [(0, 0), (.3, 1), (1, 0)], 700, 2600, 7), 0.12))}[k]()


def noah(k):         # lazy wizard cat: breathy "mrr-ow"
    c = dict(scale=1.55, tilt=1.55, breath=0.24, jitter=0.008)
    me = lambda d, f, v, s, r=(0, 0), a=0.16: voice(d, f, v, env(a, 0.5), roll=r, seed=s, **c)
    ow = [(0, "m"), (.18, "i"), (.42, "a"), (.72, "o"), (1, "u")]
    return {"pet": lambda: seq((0, me(0.24, [(0, 330), (1, 392)], [(0, "u"), (1, "e")], 1, (27, .85)), .6), (0.20, me(0.76, [(0, 415), (.30, 523), (1, 330)], ow, 2), 1.0)),
            "happy": lambda: seq((0, me(0.30, [(0, 392), (1, 587)], [(0, "u"), (1, "i")], 3, (29, .85)), .8), (0.34, me(0.62, [(0, 523), (.30, 698), (1, 440)], [(0, "m"), (.2, "i"), (.55, "a"), (1, "a")], 4), 1.0)),
            "pickup": lambda: me(0.50, [(0, 392), (.45, 466), (1, 622)], [(0, "m"), (.35, "e"), (1, "i")], 5),
            "sleep": lambda: seq((0, purr(1.15, [(0, 0), (.25, 1), (.75, .8), (1, 0)], 25, 1.25, 6), .65), (0.22, me(0.72, [(0, 330), (.3, 349), (1, 247)], [(0, "m"), (.4, "o"), (1, "u")], 7), .75))}[k]()


def milulu(k):       # bouncy horned cub: trembling "me-e-eh"
    c = dict(scale=1.70, tilt=1.45, breath=0.10, jitter=0.009)
    me = lambda d, f, s, tr=(10.5, .55), v=((0, "m"), (.14, "e"), (.6, "ae"), (1, "e")): voice(d, f, list(v), env(0.10, 0.35), trem=tr, vib=(10.5, .022), seed=s, **c)
    return {"pet": lambda: me(0.72, [(0, 554), (.25, 659), (1, 554)], 1),
            "happy": lambda: seq((0, me(0.26, [(0, 622), (.5, 784), (1, 698)], 2, (12, .35)), .85), (0.30, me(0.62, [(0, 698), (.25, 932), (1, 659)], 3), 1.0)),
            "pickup": lambda: me(0.44, [(0, 587), (.6, 740), (1, 988)], 4, (0, 0), ((0, "m"), (.3, "e"), (1, "i"))),
            "sleep": lambda: seq((0, me(0.88, [(0, 494), (.25, 523), (1, 370)], 5, (6.5, .30), ((0, "m"), (.35, "e"), (1, "m"))), 1.0), (0.72, breathy(0.42, [(0, 0), (.3, 1), (1, 0)], 500, 2000, 6), 0.13))}[k]()


def yulian(k):       # dreamy moon kitten: airy, whispered "miu"
    c = dict(scale=1.80, tilt=2.0, breath=0.42, jitter=0.004, soft=0.06)
    mi = lambda d, f, s, v=((0, "m"), (.20, "i"), (.60, "i"), (1, "u")): voice(d, f, list(v), env(0.22, 0.55), vib=(5.0, .016), seed=s, **c)
    return {"pet": lambda: mi(0.86, [(0, 587), (.35, 784), (1, 587)], 1),
            "happy": lambda: seq((0, mi(0.34, [(0, 659), (.5, 880), (1, 784)], 2), .8), (0.36, mi(0.70, [(0, 784), (.35, 1047), (1, 784)], 3, ((0, "m"), (.2, "i"), (.7, "i"), (1, "e"))), 1.0)),
            "pickup": lambda: mi(0.52, [(0, 587), (.5, 698), (1, 988)], 4, ((0, "m"), (.4, "i"), (1, "i"))),
            "sleep": lambda: seq((0, mi(0.92, [(0, 523), (.3, 554), (1, 392)], 5, ((0, "m"), (.35, "i"), (1, "m"))), 1.0), (0.74, breathy(0.44, [(0, 0), (.35, 1), (1, 0)], 800, 3200, 6), 0.16))}[k]()


def nimo(k):         # sleepyhead: snore, purr, half a "nyam"
    c = dict(scale=1.60, tilt=1.8, breath=0.26, jitter=0.008)
    ny = lambda d, f, v, s, nas=.5: voice(d, f, v, env(0.22, 0.5), nasal=nas, seed=s, **c)
    return {"pet": lambda: seq((0, purr(0.95, [(0, 0), (.3, 1), (1, 0)], 27, 1.4, 1), .55), (0.16, ny(0.66, [(0, 440), (.35, 494), (1, 370)], [(0, "n"), (.3, "i"), (.6, "a"), (1, "m")], 2), .9)),
            "happy": lambda: seq((0, ny(0.30, [(0, 466), (.5, 554), (1, 494)], [(0, "n"), (.4, "a"), (1, "m")], 3), .8), (0.33, ny(0.28, [(0, 494), (.5, 622), (1, 523)], [(0, "n"), (.4, "a"), (1, "m")], 4), .9), (0.62, purr(0.62, [(0, 0), (.3, 1), (1, 0)], 28, 1.4, 5), .55)),
            "pickup": lambda: ny(0.62, [(0, 392), (.4, 440), (.7, 415), (1, 523)], [(0, "n"), (.4, "e"), (1, "n")], 6),
            "sleep": lambda: seq((0, breathy(0.55, [(0, 0), (.6, 1), (1, 0)], 260, 1300, 7), .35), (0.10, purr(0.52, [(0, 0), (.6, 1), (1, 0)], 31, 1.2, 8, 700), .5), (0.72, breathy(0.62, [(0, 0), (.25, 1), (1, 0)], 420, 2100, 9), .30), (0.76, ny(0.50, [(0, 370), (.3, 392), (1, 294)], [(0, "u"), (.6, "u"), (1, "m")], 10), .55))}[k]()


def vera(k):         # night-story owl: low, grainy, rolled "hrru"
    c = dict(scale=1.20, tilt=2.05, breath=0.34, jitter=0.010)
    hr = lambda d, f, s, r=(0, 0), v=((0, "w"), (.4, "o"), (1, "u")), g=.18: voice(d, f, list(v), env(0.16, 0.5), roll=r, rough=g, seed=s, **c)
    return {"pet": lambda: seq((0, hr(0.40, [(0, 262), (1, 294)], 1, (21, .8)), .75), (0.36, hr(0.60, [(0, 311), (.3, 330), (1, 247)], 2), 1.0)),
            "happy": lambda: seq((0, hr(0.20, [(0, 294), (1, 311)], 3), .8), (0.24, hr(0.20, [(0, 330), (1, 349)], 4), .85), (0.48, hr(0.62, [(0, 392), (.3, 415), (1, 311)], 5, (19, .55)), 1.0)),
            "pickup": lambda: hr(0.52, [(0, 262), (.5, 311), (1, 440)], 6, (23, .5)),
            "sleep": lambda: seq((0, hr(0.95, [(0, 233), (.3, 247), (1, 185)], 7, (15, .45), ((0, "w"), (.5, "u"), (1, "w"))), 1.0), (0.72, breathy(0.50, [(0, 0), (.4, 1), (1, 0)], 260, 1100, 8), .20))}[k]()


def doris(k):        # shy lantern mouse: tiny quick "chu"
    c = dict(scale=2.25, tilt=1.7, breath=0.16, jitter=0.004)
    ch = lambda d, a, b, s, v=((0, "i"), (.4, "u"), (1, "u")): voice(d, [(0, a * 0.82), (.30, b), (1, a * 0.92)], list(v), [(0, 0), (.14, 1), (.6, .75), (1, 0)], seed=s, **c)
    return {"pet": lambda: seq((0, ch(0.10, 1319, 1568, 1), .75), (0.15, ch(0.10, 1397, 1661, 2), .8), (0.34, ch(0.24, 1319, 1760, 3), 1.0)),
            "happy": lambda: seq(*[(t, ch(d, f, f * 1.22, 4 + i), g) for i, (t, d, f, g) in enumerate(((0, .09, 1319, .75), (.12, .09, 1480, .8), (.24, .09, 1661, .85), (.42, .10, 1480, .8), (.55, .26, 1760, 1.0)))]),
            "pickup": lambda: seq((0, ch(0.08, 1480, 1865, 11), .7), (0.12, ch(0.26, 1397, 2093, 12, ((0, "i"), (.5, "i"), (1, "u"))), 1.0)),
            "sleep": lambda: seq((0, ch(0.34, 1175, 1245, 13), .9), (0.44, ch(0.42, 1047, 1109, 14), .8), (0.80, breathy(0.32, [(0, 0), (.3, 1), (1, 0)], 1200, 4200, 15), .10))}[k]()


def chichiro(k):     # curious traveller: round springy "ki-ki"
    c = dict(scale=1.95, tilt=1.65, breath=0.09, jitter=0.005)
    ki = lambda d, a, b, e, s, v=((0, "u"), (.35, "i"), (1, "i")): voice(d, [(0, a), (.45, b), (1, e)], list(v), [(0, 0), (.10, 1), (.55, .8), (1, 0)], seed=s, **c)
    return {"pet": lambda: seq((0, ki(0.13, 698, 1047, 988, 1), .8), (0.19, ki(0.30, 784, 1175, 880, 2, ((0, "u"), (.35, "i"), (1, "e"))), 1.0)),
            "happy": lambda: seq(*[(t, ki(d, a, b, e, 3 + i), g) for i, (t, d, a, b, e, g) in enumerate(((0, .11, 784, 1175, 1109, .8), (.16, .11, 784, 1175, 1109, .8), (.36, .11, 880, 1319, 1245, .85), (.52, .36, 988, 1480, 1047, 1.0)))]),
            "pickup": lambda: ki(0.36, 587, 880, 1397, 9, ((0, "u"), (.5, "o"), (1, "i"))),
            "sleep": lambda: seq((0, ki(0.62, 587, 659, 494, 10, ((0, "u"), (.4, "i"), (1, "u"))), .9), (0.66, ki(0.34, 494, 523, 440, 11, ((0, "u"), (1, "m"))), .55), (0.78, breathy(0.36, [(0, 0), (.3, 1), (1, 0)], 600, 2400, 12), .11))}[k]()


CAST = dict(lumia=lumia, puffy=puffy, fiona=fiona, noah=noah, milulu=milulu, yulian=yulian, nimo=nimo, vera=vera, doris=doris, chichiro=chichiro)
KINDS = ("pet", "happy", "pickup", "sleep")


def room(x, seed=3):
    """A small soft room so the voice does not sound glued to the ear."""
    rng = np.random.default_rng(seed)
    n = int(0.22 * SR)
    ir = rng.normal(size=n) * np.exp(-np.arange(n) / (0.045 * SR))
    ir = signal.sosfilt(signal.butter(2, (350, 5200), "band", fs=SR, output="sos"), ir)
    ir[: int(0.006 * SR)] = 0
    w = signal.fftconvolve(np.r_[x, np.zeros(n)], ir)[: len(x) + n]
    return np.r_[x, np.zeros(n)] + w / (np.abs(w).max() + 1e-9) * np.abs(x).max() * 0.16


def master(x, peak_db=-7.0):
    x = signal.sosfiltfilt(signal.butter(2, 110, "high", fs=SR, output="sos"), x)
    x = signal.sosfiltfilt(signal.butter(2, 9500, "low", fs=SR, output="sos"), x)
    x = room(x)
    e = np.abs(signal.hilbert(x))
    on = np.nonzero(e > e.max() * 10 ** (-52 / 20))[0]
    x = x[max(0, on[0] - 90): on[-1] + 400].copy()
    a, r = int(0.004 * SR), int(0.045 * SR)
    x[:a] *= np.linspace(0, 1, a) ** 2
    x[-r:] *= np.linspace(1, 0, r) ** 2
    return x / np.abs(x).max() * 10 ** (peak_db / 20)


def save(x, path):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "7", "-map_metadata", "-1", path],
                   input=x.astype(np.float32).tobytes(), check=True)


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in CAST.items():
        row = []
        for k in KINDS:
            x = master(fn(k))
            save(x, os.path.join(out, f"{name}_{k}.ogg"))
            f, P = signal.welch(x, SR, nperseg=4096)
            row.append(f"{k} {len(x) / SR:.2f}s rms {20 * np.log10(np.sqrt(np.mean(x ** 2))):.1f}dB centre {int((f * P).sum() / P.sum())}Hz")
        print(name, "|", " | ".join(row))
