#!/usr/bin/env python3
"""The music of LUMI, "The Music Box on the Clouds": one theme, four
arrangements (dawn, day, dusk, night), each split into layers the app mixes
while it plays. The notes are read from docs/music_box_score.md, so the score
and the sound cannot drift apart. No samples, no drums. All Rights Reserved,
for LUMI only.
Major keys, small wooden room, nothing sharp: see [warm].

    python art/audio/compose_bgm.py            # writes app/assets/audio/bgm/ and checks it
    python art/audio/compose_bgm.py --check    # only checks what is there
    python art/audio/compose_bgm.py --out DIR  # somewhere else

Needs numpy, scipy and ffmpeg. Every piece is 40 bars of 3/4: gate (2) - theme
(16) - interlude (4) - theme (16) - gate (2). The two gates are the same notes,
and what rings past the end is folded back to the beginning, so it loops.
"""
import argparse
import functools
import json
import os
import re
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402  (ffmpeg and the loudness meter)
import instruments as I  # noqa: E402

SR = I.SR
SCORE = os.path.join(ROOT, "docs", "music_box_score.md")
BARS = 40
T1, T2 = 2, 22                      # first bar (counted from 0) of the two themes
GATE = (0, 1, 38, 39)
LUFS, PEAK = -18.0, -1.5

PIECES = {
    "dawn": dict(bpm=100, chords="chords_dawn", layers=("main", "bed", "pulse"), room=(1.3, .20), seed=101),
    "day": dict(bpm=108, chords="chords_day", layers=("main", "bed", "pulse"), room=(1.1, .18), seed=103),
    "dusk": dict(bpm=90, chords="chords_dusk", layers=("main", "bed"), room=(1.5, .24), seed=107),
    "night": dict(bpm=84, chords="chords_night", layers=("main", "bed"), room=(1.8, .28), seed=109),
}
# how loud each layer is, compared with the whole piece
BALANCE = {"main": -3.0, "bed": -7.0, "pulse": -11.0}
QUALITY = {"main": 5, "bed": 5, "pulse": 5}      # lower settings leave a tick at the loop point
HARSH = -30.0                                    # dB: share of the energy allowed in 2.5-6 kHz
SWING = .06                                      # beats: how late the off-beat eighth steps


def blocks(path=SCORE):
    """The ```score blocks of the score: id -> (kind, text)."""
    text = open(path, encoding="utf-8").read()
    return {m[1]: (m[2], m[3]) for m in re.finditer(r"```score id=(\w+)(?: kind=(\w+))?[^\n]*\n(.*?)```", text, re.S)}


def bars_of(text):
    return [b.split() for b in text.replace("\n", " ").split("|") if b.strip()]


def melody(text):
    """16 bars of [(beat in the bar, MIDI note, beats)]."""
    out = []
    for bar in bars_of(text):
        at, notes = 0.0, []
        for item in bar:
            name, beats = item.split(":")
            beats = float(beats)
            if name != "r":
                notes.append((at, I.midi(name), beats))
            at += beats
        assert abs(at - 3) < 1e-9, bar
        out.append(notes)
    assert len(out) == 16
    return out


def chord_bars(text):
    """Bars of [(beat, chord name, beats)]."""
    out = []
    for bar in bars_of(text):
        at, names = 0.0, []
        for item in bar:
            name, _, beats = item.partition(":")
            beats = float(beats) if beats else 3.0
            names.append((at, name, beats))
            at += beats
        out.append(names)
    return out


def voicings(text):
    out = {}
    for line in text.strip().split("\n"):
        name, rest = line.split("=")
        bass, upper = rest.split("|")
        out[name.strip()] = (I.midi(bass.strip()), [I.midi(n) for n in upper.split()])
    return out


class Layer:
    """One stem: notes are laid on a ring, so tails come back at the start."""

    def __init__(self, samples):
        self.dry = np.zeros((samples, 2))

    def lay(self, x, at, level=1.0, pan=0.0):
        buf = self.dry
        i = (int(round(at * SR)) + np.arange(len(x))) % len(buf)
        np.add.at(buf[:, 0], i, x * level * np.cos((pan + 1) * np.pi / 4))
        np.add.at(buf[:, 1], i, x * level * np.sin((pan + 1) * np.pi / 4))


def warm(x):
    """Takes the edge off, around the loop (a zero-phase filter, so layers still
    add up): rumble out, a little more body, and from 4 kHz up ever softer."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / np.sqrt(1 + (45 / np.maximum(f, 1)) ** 4)                        # rumble
    g *= 10 ** (1.5 * np.exp(-np.log2(np.maximum(f, 1) / 320) ** 2) / 20)     # body
    g *= 10 ** (-1.5 * np.exp(-(np.log2(np.maximum(f, 1) / 3800) / .7) ** 2) / 20)
    g /= np.sqrt(1 + (f / 5000) ** 4)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (g if x.ndim == 1 else g[:, None]), len(x), axis=0)


def room(x, seconds, wet, seed):
    """A small wooden room, convolved around the loop: a few early reflections and
    a short dark tail. The same seed for every layer of a piece, so the layers
    add up to exactly the room of the whole."""
    n = int(seconds * SR)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / SR
    out = np.empty_like(x)
    for c in range(2):
        ir = rng.standard_normal(n) * np.exp(-t * 6.9 / seconds)
        ir = np.convolve(ir, np.ones(20) / 20, "same") * np.clip((t - .012) / .02, 0, 1)
        ir /= np.sqrt((ir ** 2).sum())
        for ms, level in ((7, .45), (11, .36), (17, .28), (23, .22)):
            ir[int((ms + 1.7 * c) * SR / 1000)] += level
        ir /= np.sqrt((ir ** 2).sum())
        full = np.zeros(len(x))
        full[:n] = ir
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c]) * np.fft.rfft(full), len(x))
    return x * (1 - wet) + out * wet


@functools.lru_cache(maxsize=None)
def play(instrument, note, seconds, **kw):
    return getattr(I, instrument)(I.hz(note), seconds, **kw)


def arrange(name, score=None, gate_level=(1.0, 1.0)):
    """The dry layers of one piece. [gate_level] is how firmly the opening and the
    closing gate are played (see [settle])."""
    p = PIECES[name]
    score = score or blocks()
    beat = 60 / p["bpm"]
    bar = 3 * beat
    samples = int(round(BARS * bar * SR))
    layers = {k: Layer(samples) for k in p["layers"]}
    main, bed, pulse = layers["main"], layers["bed"], layers.get("pulse")
    theme = melody(score["theme_night" if name == "night" else "theme"][1])
    voice = voicings(score["voicings"][1])
    body = chord_bars(score[p["chords"]][1])
    gate, between = [[(0.0, "Cadd9", 3.0)]], chord_bars("Fmaj7 | C/E | Dm7 | Gsus4")
    chords = gate * 2 + body + between + body + gate * 2
    assert len(chords) == BARS
    rng = np.random.default_rng(p["seed"])

    def put(layer, instrument, note, b, at, beats, level=1.0, pan=0.0, human=True, **kw):
        """A note in bar [b] at beat [at]. A fixed seed moves it a little in time
        and strength; the gates are never touched."""
        t, v = b * bar + at * beat, level
        take = 1
        if b in GATE:
            v *= gate_level[0] if b < 2 else gate_level[1]
            if at == 0 and b in (0, 38) and instrument in ("harp", "piano", "guitar"):
                t += .1                              # nothing is plucked on the joint itself
        elif human:
            t += rng.uniform(-.010, .010)
            v *= rng.uniform(.90, 1.08)
            take = int(rng.integers(0, 3))
        layer.lay(play(instrument, int(note), round(beats * beat, 4), take=take, **kw), t, v, pan)

    def tones(b, at=0.0):
        """Bass note and upper voicing of the chord sounding at [at] in bar [b]."""
        chord = [c for c in chords[b] if c[0] <= at + 1e-9][-1][1]
        return voice[chord]

    def sing(layer, instrument, start, which, octave, level, pan=0.0, **kw):
        for i in which:
            for at, m, beats in theme[i]:
                put(layer, instrument, m + 12 * octave, start + i, at, beats, level, pan, **kw)

    def strum(b, at, level, pan=-.3):
        """The upper voicing on the guitar, rolled: low string first."""
        for j, m in enumerate(tones(b, at)[1]):
            put(bed, "guitar", m, b, at + .045 * j, .5, level * (1 - .1 * j), pan)

    def arpeggio(b, steps, level, pan=.25, even=False):
        """(beat, which note) on the harp: 0 root, 1 fifth, 2 octave, 3 tenth."""
        for at, k in steps:
            bass, up = tones(b, at)
            tenth = up[-1] + (12 if up[-1] < bass + 15 else 0)
            weight = .6 if even and b in GATE and k == 0 else 1.0
            put(bed, "harp", (bass, bass + 7, bass + 12, tenth)[k], b, at, .8, level * weight, pan, decay=.9)

    def low_note(b):
        low = tones(b)[0]
        while low < I.midi("F2"):
            low += 12
        return low

    phrase_end = (3, 7, 11, 15)

    if name == "dawn":
        sing(main, "music_box", T1, range(16), 1, .30, -.1)
        for i in phrase_end:                                   # the kalimba answers
            up = tones(T1 + i, 1.0)[1]
            for k, (at, m) in enumerate(((1.5, up[-2] + 12), (2 + SWING, up[-1] + 12))):
                put(main, "kalimba", m, T1 + i, at, .5, .11 + .02 * k, .35)
        sing(main, "music_box", T2, list(range(4)) + list(range(12, 16)), 1, .30, -.1)
        sing(main, "recorder", T2, range(4, 12), 1, .17, .15)
        for b in range(BARS):
            soft = .65 + .35 * min(1.0, (b - T1) / 4) if T1 <= b < T1 + 4 else (.65 if b < T1 else 1.0)
            if b in GATE:
                soft = .65
            arpeggio(b, ((0, 0), (.5 + SWING, 1), (1, 2), (2, 3)), .15 * soft)
            strum(b, 1.0, .055 * soft)
            strum(b, 2.0, .048 * soft)
            if b not in GATE:
                put(pulse, "pizz", low_note(b), b, 0, .8, .30, .1)
                put(pulse, "pizz", low_note(b) + 7, b, 2.0, .6, .14, .1)

    if name == "day":
        sing(main, "music_box", T1, range(16), 1, .28, -.15)
        scale = [I.midi(n + str(o)) for o in (3, 4, 5, 6) for n in "CDEFGAB"]
        for i in range(8, 12):                                 # the flute walks under the B phrase
            for at, m, beats in theme[i]:
                low = scale[scale.index(m + 12) - 2]
                put(main, "flute", low, T1 + i, at, beats, .075, .25)
        sing(main, "flute", T2, range(16), 1, .15, .1)
        sing(main, "marimba", T2, range(16), 0, .09, -.2)      # wood under the breath
        for i in phrase_end:                                   # the box only echoes the ends
            for at, m, beats in theme[i][-2:]:
                put(main, "music_box", m + 12, T2 + i, at + .5, beats, .09, -.35)
        for i in phrase_end:
            top = [n + 24 for n in tones(T1 + i, 2.0)[1]]
            top = [n for n in top if I.midi("C6") <= n <= I.midi("G6")] or [I.midi("C6")]
            put(main, "celesta", top[-1], T1 + i, 2.0, 1.0, .08, .4)
            put(main, "windchime", top[0], T2 + i, 2.0, 1.0, .035, -.4)
        for b in range(BARS):
            arpeggio(b, ((0, 0), (.5 + SWING, 1), (1, 2), (1.5 + SWING, 3), (2, 2), (2.5 + SWING, 1)), .12)
            strum(b, 1.0, .070)
            strum(b, 2.0, .058)
            if b not in GATE:
                put(pulse, "pizz", low_note(b), b, 0, .9, .32, .15)
                put(pulse, "pizz", low_note(b) + 7, b, 2.0, .6, .18, .15)
                if b % 2:                                      # a little skip into the next bar
                    put(pulse, "pizz", low_note(b) + 12, b, 2.5 + SWING, .5, .12, .15)

    if name == "dusk":
        sing(main, "guitar", T1, range(16), 0, .34, -.05)
        sing(main, "marimba", T1, range(16), 1, .07, .2)       # a bright edge on the strings
        sing(main, "recorder", T2, range(16), 1, .12, .1)
        sing(main, "guitar", T2, range(16), 0, .17, -.2)
        sing(main, "music_box", T2, range(12, 16), 1, .09, .35)
        for b in range(BARS):
            for at, chord, beats in chords[b]:
                bass, up = voice[chord]
                right = [n + 12 if n < I.midi("C4") else n for n in up]
                for k, m in enumerate((bass, sorted(right)[0], sorted(right)[-1])):
                    if at + k < at + beats:
                        put(bed, "piano", m, b, at + k + (SWING if k else 0), 1.0, ((.08, .10, .12) if b in GATE else (.17, .10, .09))[k], (-.2, .1, .3)[k])
            if b % 4 == 3 and b not in GATE:                   # two soft wooden steps between phrases
                up = tones(b, 2.0)[1]
                put(bed, "marimba", up[0] + 12, b, 2.0, .5, .07, -.4)
                put(bed, "marimba", up[-1] + 12, b, 2.5 + SWING, .5, .08, -.4)

    if name == "night":
        sing(main, "music_box", T1, range(16), 1, .30, -.1)
        sing(main, "kalimba", T2, range(16), 1, .24, .08)
        put(main, "glockenspiel", I.midi("G5"), T1 + 7, 2.0, 1.0, .08, .45)
        put(main, "glockenspiel", I.midi("E5"), T2 + 11, 2.0, 1.0, .08, -.45)
        for b in range(BARS):                                  # a slow rocking harp, never a drone
            arpeggio(b, ((0, 0), (1, 1), (2, 3 if b % 2 else 2)), .12, even=True)

    out = {}
    for key, layer in layers.items():
        length, wet = p["room"]
        out[key] = warm(room(layer.dry, length, wet, p["seed"] + 1))
    return out


def rms(x):
    return float(np.sqrt(np.mean(np.square(x))) + 1e-12)


def db(a, b=1.0):
    return float(20 * np.log10((a + 1e-12) / (b + 1e-12)))


def limit(total, ceiling):
    """One slow gain curve from the sum; used on every layer, so they still add up."""
    peak = np.abs(total).max(1)
    need = np.minimum(1.0, ceiling / (peak + 1e-12))
    if need.min() >= 1:
        return np.ones(len(need))
    from scipy.ndimage import minimum_filter1d, uniform_filter1d
    g = minimum_filter1d(need, int(.02 * SR), mode="wrap")
    return uniform_filter1d(g, int(.01 * SR), mode="wrap")


def balance(layers):
    """Sets the layers against each other, then ONE gain for the whole piece."""
    reference = rms(layers["main"])
    for key, x in layers.items():
        loud = np.abs(x).max(1) > np.abs(x).max() * .02          # a sparse layer is judged where it plays
        layers[key] = x * (reference * 10 ** ((BALANCE[key] - BALANCE["main"]) / 20) / rms(x[loud]))
    ceiling = 10 ** ((PEAK - .7) / 20)
    for _ in range(5):
        total = sum(layers.values())
        lufs, tp = BGM.loudness(total)
        if abs(lufs - LUFS) < .1 and tp <= PEAK - .3:
            break
        g = 10 ** ((LUFS - lufs) / 20)
        curve = limit(total * g, ceiling)[:, None] * g
        layers = {k: v * curve for k, v in layers.items()}
    return layers


def encode(x, path, quality):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    BGM.ffmpeg("-v", "error", *BGM.RAW, "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", "-y", path,
               data=x.astype(np.float32).tobytes())


def decode(path):
    raw, _ = BGM.ffmpeg("-v", "error", "-i", path, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-")
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def harshness(x):
    """S8: how much of the energy sits between 2.5 and 6 kHz, in dB of the whole."""
    power = np.abs(np.fft.rfft(x, axis=0)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return round(float(10 * np.log10(power[(f >= 2500) & (f < 6000)].sum() / power.sum() + 1e-20)), 1)


def samples_of(name):
    return int(round(BARS * 3 * 60 / PIECES[name]["bpm"] * SR))


def seam_checks(x, original, name):
    """S1 and S3-S6 of the score, on the decoded file."""
    return loop_checks(x, original, samples_of(name), int(round(6 * 60 / PIECES[name]["bpm"] * SR)))


def loop_checks(x, original, samples, two_bars):
    """The same checks for any loop of [samples] whose gates are [two_bars] long."""
    r = dict(samples=len(x), s1=len(x) == samples)
    if not r["s1"]:
        return r
    w = int(.05 * SR)
    ring = lambda a: np.concatenate([a[-w:], a[:w]])
    one = lambda a: (a[-SR:], a[:SR])
    silent = all(db(rms(part)) < -60 for part in one(x))
    r["silent_at_seam"] = silent
    if silent:
        r["s3"] = r["s4"] = r["s5"] = r["s6"] = True
        return r
    r["wave_db"] = round(db(rms(ring(x) - ring(original)), rms(ring(original))), 1)
    jump = lambda a: float(np.abs(np.diff(a, 2, axis=0)).max())
    rng = np.random.default_rng(3)
    usual = max(jump(x[i:i + 130]) for i in rng.integers(0, len(x) - 130, 200))
    r["click"] = round(jump(np.concatenate([x[-64:], x[:64]])) / (usual + 1e-12), 2)
    before, after = one(x)
    r["rms_1s_db"] = round(abs(db(rms(before), rms(after))), 2)
    r["rms_gate_db"] = round(abs(db(rms(x[:two_bars]), rms(x[-two_bars:]))), 2)
    r.update(s3=r["wave_db"] <= -20, s4=r["click"] <= 2, s5=r["rms_1s_db"] <= 1.5, s6=r["rms_gate_db"] <= 1.0)
    return r


def passed(r):
    return all(r.get(k, False) for k in ("s1", "s3", "s4", "s5", "s6"))


def settle(name, score):
    """Arranges, levels and checks; while the two ends differ in strength, the
    louder gate is played a little softer (at most 1 dB a round, 3 rounds)."""
    levels = [1.0, 1.0]
    two_bars = int(round(6 * 60 / PIECES[name]["bpm"] * SR))
    for round_ in range(4):
        layers = balance(arrange(name, score, tuple(levels)))
        total = sum(layers.values())
        tilt = db(rms(total[:two_bars]), rms(total[-two_bars:]))
        last = db(rms(total[-SR:]), rms(total[:SR]))
        if (abs(tilt) <= .8 and abs(last) <= 1.3) or round_ == 3:
            return layers, levels, round_
        worst = tilt if abs(tilt) > .8 else -last
        step = 10 ** (-min(1.0, abs(worst)) / 20)
        levels[0 if worst > 0 else 1] *= step


def check_piece(name, out, originals=None):
    """Every layer and their sum. Without [originals] the wave check (S3) compares
    with the file itself and is skipped."""
    report, total, total_orig = {}, 0, 0
    for key in PIECES[name]["layers"]:
        path = os.path.join(out, f"bgm_{name}_{key}.ogg")
        if not os.path.isfile(path):
            return {key: dict(s1=False, missing=True)}, False
        x = decode(path)
        orig = x if originals is None else originals[key]
        report[key] = seam_checks(x, orig, name)
        total, total_orig = total + x, total_orig + orig
    report["all"] = seam_checks(total, total_orig, name)
    lufs, tp = BGM.loudness(total)
    report["all"].update(lufs=lufs, true_peak=tp, harsh_db=harshness(total))
    loud = abs(lufs - LUFS) <= .5 and tp <= PEAK and report["all"]["harsh_db"] <= HARSH
    return report, loud and all(passed(r) for r in report.values())


def compose(name, out, score):
    layers, levels, rounds = settle(name, score)
    for key, x in layers.items():
        encode(x, os.path.join(out, f"bgm_{name}_{key}.ogg"), QUALITY[key])
    report, ok = check_piece(name, out, layers)
    print(("OK  " if ok else "BAD ") + f"{name} ({samples_of(name) / SR:.1f} s, gate fixes {rounds}: " +
          ", ".join(f"{db(v):+.2f} dB" for v in levels) + ")")
    for key, r in report.items():
        print("     ", key.ljust(6), {k: v for k, v in r.items() if not re.fullmatch(r"s\d", k)},
              "failed: " + " ".join(k for k in ("s1", "s3", "s4", "s5", "s6") if not r.get(k)) if not passed(r) else "")
    return report, ok


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(ROOT, BGM.OUT))
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--report", help="write the numbers of every check to this JSON file")
    ap.add_argument("pieces", nargs="*", default=[])
    a = ap.parse_args()
    score = blocks()
    result = {n: check_piece(n, a.out) if a.check else compose(n, a.out, score) for n in (a.pieces or PIECES)}
    if a.check:
        for n, (r, ok) in result.items():
            print(("OK  " if ok else "BAD ") + n, r)
    if a.report:
        with open(a.report, "w") as f:
            json.dump({n: r for n, (r, _) in result.items()}, f, indent=1, default=float)
    sys.exit(0 if all(ok for _, ok in result.values()) else 1)


if __name__ == "__main__":
    main()
