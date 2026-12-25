"""The little orchestra of "The Music Box on the Clouds": things made of wood,
tine, string and breath, each built from a few decaying modes, a plucked-string
model or a soft pipe (docs/music_box_score.md, 2.5). No samples. All Rights
Reserved, for LUMI only.

Every function returns a mono float array; [f] is in Hz and [d] is the written
length in seconds (the tail may ring on past it). [take] picks one of a few
takes of the same note: a hand never plays twice exactly alike.
"""
import numpy as np
from scipy.signal import lfilter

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


def breath_noise(seed, n, low, high):
    rng = np.random.default_rng(seed)
    f = np.fft.rfftfreq(n, 1 / SR)
    shape = 1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n)
    return x / (np.std(x) + 1e-9)


def phase(f, t, cents=0.0, rate=5.0, after=0.0, drift=0.0, take=0):
    """Phase of a tone with a vibrato that comes in after [after] seconds and a
    slow wander of [drift] cents, like wood and hands."""
    depth = (2 ** (cents / 1200) - 1) * np.clip((t - after) / 0.3, 0, 1)
    wander = (2 ** (drift / 1200) - 1) * np.sin(2 * np.pi * (0.7 + 0.23 * take) * t + 2.1 * take)
    return 2 * np.pi * np.cumsum(f * (1 + depth * np.sin(2 * np.pi * rate * t) + wander)) / SR


def wood(x, f, level, low=180, high=900, seconds=.035, take=0):
    """The small knock of a wooden case under a struck or plucked note."""
    n = min(int(seconds * SR), len(x))
    knock = breath_noise(int(f * 7) + take, n, low, high) * np.sin(np.linspace(0, np.pi, n)) ** 2
    x[:n] += level * knock * np.exp(-np.arange(n) / (.012 * SR))
    return x


def modes(f, seconds, partials, attack, decay, release=0.05, drift=3.0, take=0):
    """Struck: (ratio, level, how much faster it dies)."""
    t = times(seconds)
    p = phase(f * 2 ** ((take - 1) * 1.5 / 1200), t, drift=drift, take=take)
    x = sum(a * np.sin(k * p) * np.exp(-t * q / decay) for k, a, q in partials if f * k < 7000)
    return edges(x, t, attack, release)


def pluck(f, seconds, t60, soft, take=0):
    """A plucked string (Karplus-Strong). [soft] is the cut-off of the finger."""
    f = f * 2 ** ((take - 1) * 2 / 1200)
    delay = SR / f - 1.0                        # the two-point average takes the rest
    n, frac = int(delay), delay - int(delay)
    g = 10 ** (-3 / (f * t60))
    a = np.zeros(n + 3)
    a[0] = 1
    a[n] -= g / 2 * (1 - frac)
    a[n + 1] -= g / 2
    a[n + 2] -= g / 2 * frac
    period = n + 1
    burst = breath_noise(int(f * 10) + take, period, 80, soft)
    burst -= burst.mean()
    burst += 1.6 * np.sin(2 * np.pi * np.arange(period) / period)      # body over fizz
    x = np.zeros(int(seconds * SR))
    x[:period] = burst
    x = lfilter([1.0], a, x)
    return x / (np.abs(x).max() + 1e-9)


def music_box(f, d, take=0):
    """A steel tine on a wooden box: a clear fundamental, a second tine that beats
    very slowly with it, and a brief high mode that is gone at once."""
    partials = [(1, 1, 1), (1.0028, .30, 1.2), (2.0, .09, 2.2), (3.0, .025, 3.5), (6.27, .018, 22)]
    x = modes(f, min(3.0, d + 1.8), partials, .008, .95, .35, 3.0, take)
    return wood(x, f, .030, take=take)


def harp(f, d, decay=None, take=0):
    t60 = 2.2 * (decay or (2.0 if f < 200 else 1.4))
    seconds = min(3.6, max(d, t60 * .8))
    t = times(seconds)
    x = .7 * pluck(f, seconds, t60, 1800, take) + .5 * np.sin(2 * np.pi * f * t) * np.exp(-t * 6.9 / t60)
    return wood(edges(x, t, .007, .3), f, .025, take=take)


def guitar(f, d, take=0):
    """Nylon strings, played with the flesh of the finger."""
    seconds = min(3.2, d + 1.4)
    t = times(seconds)
    x = .75 * pluck(f, seconds, 1.9, 1500, take) + .4 * np.sin(2 * np.pi * f * t) * np.exp(-t * 4.5)
    return wood(edges(x, t, .007, .35), f, .05, 90, 500, .05, take)


def pizz(f, d, take=0):
    t = times(.9)
    x = .6 * pluck(f, .9, .8, 900, take) + .7 * np.sin(2 * np.pi * f * t) * np.exp(-t / .2)
    return wood(edges(x, t, .008, .12), f, .06, 70, 350, .05, take)


def marimba(f, d, take=0):
    x = modes(f, 1.4, [(1, 1, 1), (3.93, .07, 6), (2.0, .04, 3)], .007, .42, .15, 2.0, take)
    return wood(x, f, .06, 200, 1100, take=take)


def kalimba(f, d, take=0):
    x = modes(f, 2.2, [(1, 1, 1), (2.0, .07, 2), (5.4, .035, 12)], .008, .8, .3, 4.0, take)
    return wood(x, f, .05, 300, 1400, take=take)


def pipe(f, d, levels, air, attack, release, cents, take):
    t = times(d + release)
    p = phase(f * 2 ** ((take - 1) * 1.5 / 1200), t, cents, 4.8, .2, 3.0, take)
    x = sum(a * np.sin(k * p) for k, a in levels if f * k < 7000)
    x = x + air * breath_noise(int(f) + take, len(t), .8 * f, min(3000, 3 * f))
    return edges(x, t, attack, release)


def recorder(f, d, take=0):
    """A wooden whistle, round like an ocarina."""
    return pipe(f, d, ((1, 1), (2, .06), (3, .08), (4, .012)), .016, .07, .16, 9, take)


def flute(f, d, take=0):
    return pipe(f, d, ((1, 1), (2, .18), (3, .05), (4, .012)), .020, .085, .2, 10, take)


def violin(f, d, slide_from=None, take=0):
    """A soft, rounded bow; [slide_from] glides up to the note."""
    t = times(d + .25)
    start = f * .985 if slide_from is None else slide_from
    glide = start * (f / start) ** np.clip((t - (.06 if slide_from is None else .1)) / max(.05, d * .55), 0, 1)
    p = phase(glide, t, 14, 5.2, d * .55, 3.0, take)
    x = sum(np.sin(k * p) / k ** 1.9 / (1 + (f * k / 2200) ** 4) for k in range(1, 11) if f * k < 7000)
    x = x + .006 * breath_noise(int(f) + 2, len(t), 500, 2200)
    return edges(x, t, .11, .25)


def piano(f, d, take=0):
    """Felt hammers, lid closed."""
    x = 0
    for cents in (-.7, .7):
        g = f * 2 ** (cents / 1200)
        x = x + modes(g, min(4.0, d + 2.2), [(k * np.sqrt(1 + .0004 * k * k), 1 / k ** 1.9 / (1 + (g * k / 2000) ** 4), 1 + .4 * (k - 1))
                                            for k in range(1, 9)], .010, 1.5, .4, 0.0, take)
    return wood(x / 2, f, .03, 100, 600, take=take)


def celesta(f, d, take=0):
    return modes(f, 2.2, [(1, 1, 1), (2.0, .05, 2), (4, .05, 6)], .006, .9, .3, 2.0, take)


def glockenspiel(f, d, take=0):
    return modes(f, 3.0, [(1, 1, 1), (2.76, .09, 3.5), (5.40, .015, 9)], .005, 1.4, .4, 2.0, take)


def windchime(f, d, seed=5, take=0):
    """Three to five small wooden-framed chimes, a little apart."""
    rng = np.random.default_rng(seed + int(f))
    n = int(rng.integers(3, 6))
    at = np.cumsum(rng.uniform(.04, .11, n)) - .04
    out = np.zeros(int((at[-1] + 1.8) * SR) + 1)
    for i, s in enumerate(at):
        x = modes(f * (1, 1.122, 1.26, 1.498, 1.682)[i], 1.8, [(1, 1, 1), (2.76, .08, 3.5)], .006, .7, .3, 2.0, take)
        j = int(s * SR)
        out[j:j + len(x)] += x * (1 - .12 * i)
    return out


def xylophone(f, d, take=0):
    return wood(modes(f, 1.2, [(1, 1, 1), (3.0, .09, 5), (3.93, .05, 8)], .005, .3, .1, 2.0, take), f, .07, 200, 1200, take=take)


def bell(f, d, take=0):
    return modes(f, 1.6, [(1, 1, 1), (2.76, .08, 3.5), (5.40, .012, 9)], .005, .5, .2, 2.0, take)


def piccolo(f, d, take=0):
    """A small wooden whistle for short, cheeky notes: quick to speak, soft above."""
    return pipe(f, d, ((1, 1), (2, .05), (3, .02)), .012, .035, .09, 6, take)
