"""Mix recipes for the Creative Claw takes in SRC/cc: single clean takes are played back at exact pitches.

The generator strikes all notes of a requested melody at once, so melodies are
sequenced here from its single notes. Every layer is one of our own takes,
except the wind (VidAssets).
"""
import numpy as np
from scipy import signal

SR = 44100
C4, E4, G4, A4, B4, C5, CS5, D5, E5, G5, A5, C6, D6, E6, G6 = (
    261.63, 329.63, 392.0, 440.0, 493.88, 523.25, 554.37, 587.33, 659.26, 783.99, 880.0, 1046.5, 1174.7, 1318.5, 1568.0)


def make(load, filt):
    cache = {}

    def T(name, a=0.0, d=None):
        """A take: declipped, mono, peak 1, optionally cut."""
        if name not in cache:
            x = load(f"cc/{name}.wav", ch=1, af="adeclip")
            on = np.nonzero(np.abs(x[:, 0]) > np.abs(x).max() * 0.01)[0]
            cache[name] = x[max(on[0] - 40, 0):] / np.abs(x).max()
        x = cache[name][int(a * SR):]
        return fade(x[: int(d * SR)] if d else x)

    def fade(x, a=0.003, b=0.04):
        x = x.copy()
        na, nb = min(int(a * SR), len(x) // 3), min(int(b * SR), len(x) // 2)
        x[:na] *= np.linspace(0, 1, na)[:, None]
        x[-nb:] *= (np.cos(np.linspace(0, np.pi, nb)) * 0.5 + 0.5)[:, None]
        return x

    def rate(x, r0, r1=None):
        """Playback speed r0 (gliding to r1): pitch and length change together, like a sampler."""
        r1 = r1 or r0
        x = filt(x, None, min(18000, 18000 / max(r0, r1))) if max(r0, r1) > 1 else x
        n = int(len(x) / ((r0 + r1) / 2))
        pos = np.cumsum(np.linspace(r0, r1, n))
        return np.interp(np.minimum(pos, len(x) - 1), np.arange(len(x)), x[:, 0])[:, None]

    def mix(length, *layers, lo=70, hi=6000, room=0.0):
        """layers: (start seconds, gain, audio); room: wet level of a short soft hall."""
        y = np.zeros((int(length * SR), 1))
        for at, g, x in layers:
            i = int(at * SR)
            x = x[: max(len(y) - i, 0)]
            y[i:i + len(x)] += g * x
        if room:
            n = int(0.7 * SR)
            ir = np.random.default_rng(3).normal(size=n) * np.exp(-np.linspace(0, 7, n))
            ir = filt(ir[:, None], 250, 3500)[:, 0]
            w = signal.fftconvolve(y[:, 0], ir / np.sqrt((ir ** 2).sum()))[: len(y), None]
            y = y + room * w
        return fade(filt(y, lo, hi), 0.002, min(0.35, length * 0.3))

    def damp(x, sec):
        return x * np.exp(-np.arange(len(x)) / (sec * SR))[:, None]

    bank = dict(kal=("sfx_notice_complete", 295.0), box=("sfx_notice_snooze", 1472.0), box2=("notif_musicbox", 1103.0),
                mar=("sfx_med_low_stock", 440.0), cel=("sfx_starlight_gain", 1569.0), bell=("notif_starbell", 524.0),
                drop=("notif_waterdrop", 1022.0))

    def N(inst, hz, bend=1.0):
        name, f0 = bank[inst]
        return rate(T(name), hz / f0, hz / f0 * bend)

    def seq(inst, notes, step, g=1.0, at=0.0, fall=1.0):
        return [(at + i * step, g * fall ** i, N(inst, f)) for i, f in enumerate(notes)]

    cotton = lambda k=1.0: rate(filt(T("fluff_pet"), 200, 3200), k)

    def wings(beats, gap=0.075):
        puff = filt(T("fluff_pet", 0.05, 0.07), 350, 3500)
        puff = puff / np.abs(puff).max()
        return [(i * gap, 0.22 * (0.8 if i % 2 else 1), rate(puff, 1.1 if i % 2 else 0.95)) for i in range(beats)]

    hum = lambda: filt(T("fluff_happy", 0, 0.66), 120, 5000)
    bubble = lambda: filt(T("misty_pet", 0.27, 0.2), 250, 5000)
    leaf = lambda: filt(T("mushie_pet", 0.24, 0.28), 700, 5500)
    pop = lambda: T("puff_happy", 0.27, 0.09)

    def breath(sec, hi=1400):
        x = filt(load("wind.wav", 22, sec, 1), 250, hi)
        n = len(x)
        e = np.interp(np.arange(n), [0, n * 0.3, n], [0, 1, 0]) ** 1.5
        return x / np.abs(x).max() * e[:, None]

    def garden():
        """Birds, leaves and a sparse pentatonic glass/bamboo chime, before the loop crossfade."""
        rms = lambda x: x / np.sqrt((x ** 2).mean())
        y = rms(filt(load("birds.wav", 10, 64), 1500, 7500)) * 0.35 + rms(filt(load("wind.wav", 40, 64), 300, 6000))
        rng, t = np.random.default_rng(11), 1.5
        while t < 58:
            for _ in range(rng.integers(2, 5)):  # one breath of wind moves a few tubes
                inst, hz = ("mar", rng.choice([C5, D5, E5, G5])) if rng.random() < 0.3 else ("box", rng.choice([G5, A5, C6, D6, E6]))
                x, p, i = N(inst, hz) * rng.uniform(0.5, 1.4), rng.uniform(0.25, 0.75), int(t * SR)
                y[i:i + len(x)] += x[: len(y) - i] * [[np.cos(p * np.pi / 2), np.sin(p * np.pi / 2)]]
                t += rng.uniform(0.12, 0.45)
            t += rng.uniform(3.0, 6.5)
        return y

    one = lambda name, length, **k: (lambda: mix(length, (0, 1, T(name)), **k))
    return garden, {
        "fluff_pet": lambda: mix(0.85, (0, 0.8, cotton()), (0.22, 0.45, rate(hum()[::-1], 1.9)), hi=4500),
        "fluff_happy": lambda: mix(1.1, (0, 0.35, cotton(1.3)), (0.05, 0.7, rate(hum()[::-1], 2.1)), (0.45, 0.35, cotton(1.2)), (0.5, 0.9, rate(hum()[::-1], 2.6, 2.4)), hi=5000),
        "fluff_pickup": lambda: mix(0.7, (0, 0.3, cotton(1.4)), (0.04, 0.8, rate(T("fluff_pickup", 0.34, 0.28), 0.6)), lo=200, hi=4500),
        "fluff_sleep": one("fluff_sleep", 1.18, lo=150, hi=4500),
        "puff_pet": lambda: mix(0.7, (0, 0.7, filt(T("puff_pet"), 120, 3500)), (0.2, 0.8, rate(pop(), 0.6, 0.75))),
        "puff_happy": one("puff_happy", 1.15, lo=150, hi=5000),
        "puff_pickup": lambda: mix(0.78, (0, 0.5, filt(rate(T("puff_pickup", 0, 0.5), 0.9, 1.35), 200, 3500)), (0.42, 1, rate(pop(), 0.9, 1.2)), hi=4500),
        "puff_sleep": lambda: mix(1.15, (0, 0.5, filt(rate(T("puff_sleep", 0, 0.6), 0.9, 0.65), 150, 2200)), (0.72, 0.8, rate(pop(), 0.55, 0.42)), hi=3000),
        "luna_pet": lambda: mix(1.0, (0, 1, filt(T("luna_pet"), 110, 1500)), (0.12, 0.4, N("bell", A4)), hi=3500),
        "luna_happy": lambda: mix(1.2, (0, 0.9, filt(T("luna_happy"), 110, 2000)), (0.1, 0.4, N("bell", A4)), (0.45, 0.45, N("bell", CS5)), hi=3500),
        "luna_pickup": lambda: mix(0.8, (0, 1, T("luna_pickup", 0, 0.36)), (0.24, 0.35, N("bell", A4)), lo=150, hi=4000),
        "luna_sleep": lambda: mix(1.2, (0, 0.9, damp(filt(rate(T("luna_pet"), 0.85), 100, 1200), 0.6)), (0.1, 0.35, N("bell", E4)), hi=2500),
        "stella_pet": lambda: mix(1.0, *wings(5), *seq("cel", [G5, C6, E6], 0.085, 0.8), room=0.12),
        "stella_happy": lambda: mix(1.2, *wings(8), *seq("cel", [G5, A5, C6, D6, E6], 0.085, 0.75), room=0.12),
        "stella_pickup": lambda: mix(0.8, *wings(4), (0.24, 0.8, N("cel", C6, 1.12)), room=0.1),
        "stella_sleep": lambda: mix(1.2, *seq("cel", [E6, C6, G5], 0.27, 0.8, fall=0.8), (0.55, 0.25, cotton(0.9)), room=0.12, hi=4500),
        "mushie_pet": lambda: mix(0.75, (0, 0.9, T("mushie_pet", 0.1, 0.13)), (0.17, 1, rate(T("mushie_pet", 0.1, 0.13), 1.15)), (0.0, 0.35, damp(N("mar", G4), 0.08)), (0.17, 0.35, damp(N("mar", A4), 0.08)), (0.33, 0.35, leaf()), hi=5000),
        "mushie_happy": lambda: mix(1.1, (0, 1, T("mushie_happy")), (0.42, 0.15, leaf())),
        "mushie_pickup": lambda: mix(0.75, (0, 0.2, leaf()), (0.06, 1, rate(T("mushie_pickup"), 1.0, 1.5)), hi=5000),
        "mushie_sleep": lambda: mix(1.18, (0, 0.9, T("mushie_sleep")), (0.42, 0.8, rate(T("mushie_sleep"), 0.75)), (0.8, 0.08, leaf()), hi=3500),
        "misty_pet": one("misty_pet", 0.95, lo=180, hi=5000, room=0.12),
        "misty_happy": lambda: mix(1.2, *[(0.02 + i * 0.2, 0.9, rate(bubble(), r)) for i, r in enumerate((0.8, 1.0, 1.26))], (0.45, 0.18, breath(0.7)), room=0.18),
        "misty_pickup": lambda: mix(0.75, (0, 1, T("misty_pickup")), (0.25, 0.12, breath(0.5)), hi=5000),
        "misty_sleep": lambda: mix(1.2, (0, 0.9, rate(bubble()[::-1], 0.75, 0.6)), (0.2, 0.3, breath(1.0, 1000)), room=0.2, hi=3500),
        "sfx_creature_greet": lambda: mix(1.15, (0, 0.8, N("bell", C5)), (0.25, 0.9, N("bell", E5)), room=0.1, hi=4500),
        "sfx_build_select": one("sfx_build_select", 0.42, lo=150, hi=5000),
        "sfx_build_place": lambda: mix(1.1, (0, 1, filt(T("sfx_build_place"), 90, 3000)), (0, 0.45, cotton(0.9)), (0.3, 0.14, N("cel", G5)), (0.4, 0.14, N("cel", C6)), room=0.08),
        "sfx_build_invalid": lambda: mix(0.55, (0, 1, damp(N("mar", C4), 0.07)), (0.0, 0.4, filt(T("sfx_build_select", 0, 0.12), 150, 900)), (0.17, 0.9, damp(N("mar", C4 * 0.89), 0.08)), (0.17, 0.35, filt(T("sfx_build_select", 0, 0.12), 150, 800)), hi=1800),
        "sfx_build_recall": lambda: mix(1.35, (0, 0.45, filt(rate(T("sfx_build_recall", 0, 0.85)[::-1], 0.9, 1.25), 250, 4000)), (0.74, 0.8, N("box2", C6)), room=0.15),
        "sfx_zone_unlock": lambda: mix(2.95, (0, 0.4, breath(1.6, 1800)), (0.3, 0.6, T("sfx_achievement_unlock")), *seq("kal", [C4, E4, G4, C5, E5, G5], 0.13, 0.5, 0.35), *seq("cel", [C6, E6, G6], 0.16, 0.28, 1.2, 0.8), room=0.25),
        "sfx_feed_toss": lambda: mix(0.98, (0, 0.5, filt(T("sfx_feed_toss"), 350, 3800) * 3), (0.42, 0.6, damp(N("bell", A5), 0.35)), room=0.08),
        "sfx_feed_eat": lambda: mix(1.35, (0, 0.9, filt(T("sfx_feed_eat"), 250, 3800)), (0.93, 0.14, N("cel", E6)), hi=4500),
        "sfx_building_tap": lambda: mix(0.4, (0, 0.8, filt(rate(T("sfx_build_select", 0, 0.13), 1.25), 200, 3500)), (0.005, 0.4, damp(N("bell", E5), 0.09)), hi=5000),
        "sfx_notice_complete": lambda: mix(1.75, *seq("kal", [C5, E5, G5], 0.18, 0.9), *seq("cel", [C5, E5, G5], 0.18, 0.45), *seq("cel", [C6, E6, G6], 0.09, 0.09, 0.6, 0.8), room=0.18),
        "sfx_notice_snooze": lambda: mix(1.55, *seq("box", [G5, E5], 0.42, 0.9, fall=0.85), room=0.15, hi=5000),
        "sfx_med_taken": lambda: mix(1.55, (0, 0.6, filt(T("sfx_med_taken", 0, 0.2), 250, 5000)), *seq("cel", [C5, E5], 0.24, 0.7, 0.32), *seq("cel", [C6, E6], 0.24, 0.1, 0.32), room=0.15),
        "sfx_med_low_stock": lambda: mix(1.35, *seq("mar", [A4, G4], 0.33, 1.0, fall=0.9), room=0.1),
        "sfx_starlight_gain": lambda: mix(1.35, *seq("cel", [G5, A5, C6, D6, E6, G6], 0.065, 0.6), room=0.2, hi=5000),
        "sfx_achievement_unlock": lambda: mix(1.98, *seq("kal", [G4, C5, E5], 0.1, 0.4), (0.3, 1, T("sfx_achievement_unlock")), (0.45, 0.25, N("bell", G5)), (0.62, 0.22, N("bell", C6)), room=0.2),
        "sfx_note_save_pin": lambda: mix(0.22, (0, 1, filt(T("sfx_note_save_pin", 0.17, 0.12), 180, 3800)), (0.01, 0.3, filt(T("sfx_build_select", 0, 0.1), 250, 2500)), hi=4500),
        "notif_starbell": lambda: mix(2.45, *seq("bell", [C5, E5, G5], 0.33, 0.8), room=0.12, hi=5000),
        "notif_musicbox": lambda: mix(2.45, *seq("box2", [E5, G5, D5, C5], 0.34, 0.8), *seq("box2", [E5 * 2, G5 * 2, D5 * 2, C5 * 2], 0.34, 0.12), room=0.12, hi=5000),
        "notif_waterdrop": lambda: mix(2.3, *seq("drop", [C5, E5, A5], 0.36, 0.8), *seq("kal", [C5, E5, A5], 0.36, 0.35), room=0.35, hi=5000),
        "notif_cloud_chime": lambda: mix(2.3, (0, 0.9, fade(rate(T("notif_cloud_chime", 0.85), 0.8), 0.12, 0.4)), *[(t, g, N(i, f)) for t, g, i, f in ((0.15, 0.07, "mar", C5), (0.4, 0.05, "box", E6), (0.62, 0.07, "mar", G5), (0.85, 0.05, "box", D6), (1.15, 0.05, "box", G5), (1.3, 0.05, "mar", E5))], room=0.25, hi=5000),
        "notif_warm_chord": lambda: mix(2.45, (0, 1, T("notif_warm_chord")), (0.16, 0.12, N("kal", B4)), room=0.08, hi=4500),
    }
