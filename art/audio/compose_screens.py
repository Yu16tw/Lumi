#!/usr/bin/env python3
"""One piece of music for each main screen of LUMI (notes, reminders, market,
books, mini games, settings), all in C major and all opening with a turn of the
music box's four notes. The scores are section 9 of docs/music_box_score.md.
No samples. All Rights Reserved, for LUMI only.

    python art/audio/compose_screens.py                  # writes app/assets/audio/bgm/ and checks
    python art/audio/compose_screens.py --check          # only checks what is there
    python art/audio/compose_screens.py --preview DIR    # also MP3s to listen to

Needs numpy, scipy and ffmpeg. Every piece is 36 bars: gate (2) - A - B - A - B
(8 each) - gate (2). The two gates are the same notes, the second time round
changes instruments, and everything sits a quarter beat late on the ring, so no
note starts on the loop point.
"""
import argparse
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose_bgm as M  # noqa: E402
import instruments as I  # noqa: E402

SR, BARS, LEAD = M.SR, 36, .25
SECTIONS = (2, 10, 18, 26)          # first bar of A, B, A, B
GATE = (0, 1, 34, 35)

PIECES = {
    "notes": dict(bpm=105, meter=4, swing=.04, room=(1.1, .17), seed=201, title="1-星光手札"),
    "notice": dict(bpm=120, meter=4, swing=.04, room=(1.0, .15), seed=203, title="2-星光委託所"),
    "market": dict(bpm=112, meter=4, swing=.12, room=(.9, .14), seed=207, title="3-工坊小市集"),
    "book": dict(bpm=98, meter=3, swing=.05, room=(1.5, .22), seed=209, title="4-手冊與圖鑑"),
    "play": dict(bpm=135, meter=4, swing=.12, room=(.8, .12), seed=211, title="5-小遊戲"),
    "cozy": dict(bpm=90, meter=4, swing=.03, room=(1.4, .20), seed=213, title="6-設定與年鑑"),
}


def file_of(name):
    return f"bgm_{name}.ogg"


def samples_of(name):
    p = PIECES[name]
    return int(round(BARS * p["meter"] * 60 / p["bpm"] * SR))


def two_bars_of(name):
    p = PIECES[name]
    return int(round(2 * p["meter"] * 60 / p["bpm"] * SR))


def melody(text, meter):
    """16 bars of [(beat in the bar, MIDI note, beats)]."""
    out = []
    for bar in M.bars_of(text):
        at, notes = 0.0, []
        for item in bar:
            name, beats = item.split(":")
            beats = float(beats)
            if name != "r":
                notes.append((at, I.midi(name), beats))
            at += beats
        assert abs(at - meter) < 1e-9, bar
        out.append(notes)
    assert len(out) == 16
    return out


def chord_bars(text, meter):
    """Bars of [(beat, chord name, beats)]."""
    out = []
    for bar in M.bars_of(text):
        at, names = 0.0, []
        for item in bar:
            name, _, beats = item.partition(":")
            beats = float(beats) if beats else float(meter)
            names.append((at, name, beats))
            at += beats
        assert abs(at - meter) < 1e-9, bar
        out.append(names)
    assert len(out) == 16
    return out


def arrange(name, score=None):
    """The finished, unlevelled sound of one piece."""
    p = PIECES[name]
    score = score or M.blocks()
    meter, beat = p["meter"], 60 / p["bpm"]
    layer = M.Layer(samples_of(name))
    voice = M.voicings(score["voicings"][1])
    tune = melody(score[f"screen_{name}"][1], meter)
    body = chord_bars(score[f"screen_{name}_chords"][1], meter)
    gate = [[(0.0, "C", float(meter))]] * 2
    chords = gate + body + body + gate
    assert len(chords) == BARS
    rng = np.random.default_rng(p["seed"])

    def put(instrument, note, b, at, beats, level, pan=0.0, **kw):
        swung = p["swing"] if abs(at % 1 - .5) < 1e-9 else 0.0
        t = (b * meter + at + swung + LEAD) * beat
        v, take = level, 1
        if b not in GATE:
            t += rng.uniform(-.008, .008)
            v *= rng.uniform(.91, 1.08)
            take = int(rng.integers(0, 3))
        layer.lay(M.play(instrument, int(note), round(beats * beat, 4), take=take, **kw), t, v, pan)

    def tones(b, at=0.0):
        chord = [c for c in chords[b] if c[0] <= at + 1e-9][-1][1]
        return voice[chord]

    def low(b, at=0.0):
        m = tones(b, at)[0]
        while m < I.midi("F2"):
            m += 12
        return m

    def sing(instrument, section, octave, level, pan=0.0, staccato=1.0):
        """Section 0..3 of the form; A and B of the tune alternate."""
        first = 8 * (section % 2)
        for i in range(8):
            for at, m, beats in tune[first + i]:
                put(instrument, m + 12 * octave, SECTIONS[section] + i, at, beats * staccato, level, pan)

    def chord(instrument, b, at, level, pan=-.3, beats=.5, roll=.035):
        for j, m in enumerate(tones(b, at)[1]):
            put(instrument, m, b, at + roll * j, beats, level * (1 - .1 * j), pan)

    def sparkle(instrument, level, bars=(3, 7), pan=.4):
        """Two high chord notes at the end of a phrase."""
        for s in SECTIONS:
            for i in bars:
                up = tones(s + i, meter - 1)[1]
                put(instrument, up[-2] + 12, s + i, meter - 1, .5, level, pan)
                put(instrument, up[-1] + 12, s + i, meter - .5, .5, level * 1.15, pan)

    if name == "notes":
        for s, (lead, octave, level) in enumerate((("music_box", 1, .26), ("music_box", 1, .26), ("recorder", 1, .14), ("music_box", 1, .26))):
            sing(lead, s, octave, level, -.1)
        sing("guitar", 2, 0, .10, .2)
        for b in range(BARS):                                  # finger picking: thumb, then the upper strings
            for k in range(8):
                bass, up = tones(b, k / 2)
                m = (bass, up[0], up[1], up[2], bass + 12, up[2], up[1], up[0])[k]
                put("guitar", m, b, k / 2, .5, .17 if k in (0, 4) else .09, -.25 if k % 4 == 0 else .2)
            if b not in GATE:
                put("pizz", low(b), b, 0, .8, .16, .1)
        sparkle("celesta", .06, (7,))

    if name == "notice":
        sing("xylophone", 0, 1, .22, -.1)
        sing("xylophone", 1, 1, .22, -.1)
        sing("marimba", 2, 1, .26, -.1)
        sing("kalimba", 2, 0, .09, .25)
        sing("xylophone", 3, 1, .22, -.1)
        sing("marimba", 3, 0, .11, .25)
        for b in range(BARS):
            for k in (0, 2):
                put("pizz", low(b, k), b, k, .9, .30, .1)
                put("pizz", low(b, k + 1) + 7, b, k + 1, .6, .15, .1)
            for k in (1.5, 3.5):
                chord("harp", b, k, .075, -.3, .4, .02)
            if b % 2:
                put("pizz", low(b, 3.5) + 12, b, 3.5, .4, .11, .15)
        sparkle("glockenspiel", .05, (3, 7))

    if name == "market":
        sing("piccolo", 0, 1, .12, .05, .8)
        sing("piccolo", 1, 1, .12, .05, .8)
        sing("marimba", 2, 1, .24, -.15)
        sing("piccolo", 3, 1, .12, .05, .8)
        sing("kalimba", 3, 0, .10, -.25)
        for b in range(BARS):
            for k, step in ((0, 0), (1, 7), (2, 12), (3, 7)):  # an oom-pah that walks
                put("pizz", low(b, k) + step, b, k, .7, .30 if k in (0, 2) else .18, .1)
            for k in (.5, 1.5, 2.5, 3.5):
                chord("guitar", b, k, .055, -.3, .25, .015)
        sparkle("bell", .045, (7,))

    if name == "book":
        sing("celesta", 0, 1, .22, -.1)
        sing("glockenspiel", 1, 1, .15, .1)
        sing("celesta", 1, 0, .09, -.2)
        sing("recorder", 2, 1, .13, .1)
        sing("celesta", 3, 1, .20, -.1)
        for b in range(BARS):
            for k in range(6):
                bass, up = tones(b, k / 2)
                m = (bass, up[0], up[1], up[2] , up[1], up[0])[k]
                put("harp", m + (12 if k == 3 else 0), b, k / 2, .8, .17 if k == 0 else .10, -.25 if k < 3 else .25, decay=.9)
        sparkle("glockenspiel", .06, (3, 7))

    if name == "play":
        sing("xylophone", 0, 1, .22, -.15, .8)
        sing("xylophone", 1, 1, .22, -.15, .8)
        sing("piccolo", 2, 1, .12, .1, .7)
        sing("xylophone", 2, 0, .09, -.25, .8)
        sing("xylophone", 3, 1, .20, -.15, .8)
        sing("piccolo", 3, 1, .08, .2, .7)
        for b in range(BARS):
            for k, step in enumerate((0, 12, 7, 12)):          # a bouncing bass
                put("pizz", low(b, k) + step, b, k, .5, .32 if k in (0, 2) else .20, .05)
            for k in (.5, 1.5, 2.5, 3.5):
                chord("harp", b, k, .060, .3, .25, .012)
            for k in (1, 3):                                   # two wooden taps, no drums
                put("marimba", tones(b, k)[1][1], b, k, .2, .09, -.35)
            if b % 4 == 3 and b not in GATE:
                for j, m in enumerate(tones(b, 3)[1]):
                    put("kalimba", m + 12, b, 3 + j * .25, .25, .08, .4)

    if name == "cozy":
        sing("piano", 0, 1, .24, -.05)
        sing("piano", 1, 1, .24, -.05)
        sing("music_box", 2, 1, .24, -.1)
        sing("recorder", 3, 1, .13, .1)
        sing("piano", 3, 0, .08, -.2)
        for b in range(BARS):
            for k, which in enumerate((0, 1, 2, 3)):
                bass, up = tones(b, k)
                put("guitar", (bass + 12, up[0], up[1], up[2])[which], b, k, .9, .15 if k == 0 else .09, -.3)
            chord("harp", b, 2, .06, .3, .8, .05)
            if b not in GATE:
                put("pizz", low(b), b, 0, 1.0, .18, .1)
        sparkle("celesta", .055, (7,))

    seconds, wet = p["room"]
    return M.warm(M.room(layer.dry, seconds, wet, p["seed"] + 1))


def level(x):
    """One gain (and the shared slow limiter) to -18 LUFS."""
    ceiling = 10 ** ((M.PEAK - .7) / 20)
    for _ in range(5):
        lufs, tp = M.BGM.loudness(x)
        if abs(lufs - M.LUFS) < .1 and tp <= M.PEAK - .3:
            break
        g = 10 ** ((M.LUFS - lufs) / 20)
        x = x * (M.limit(x * g, ceiling)[:, None] * g)
    return x


def check_piece(name, out, original=None):
    """S1 and S3-S8 of the score on the decoded file."""
    path = os.path.join(out, file_of(name))
    if not os.path.isfile(path):
        return dict(missing=True), False
    x = M.decode(path)
    r = M.loop_checks(x, x if original is None else original, samples_of(name), two_bars_of(name))
    if not r["s1"]:
        return r, False
    lufs, tp = M.BGM.loudness(x)
    r.update(lufs=lufs, true_peak=tp, harsh_db=M.harshness(x))
    ok = M.passed(r) and abs(lufs - M.LUFS) <= .5 and tp <= M.PEAK and r["harsh_db"] <= M.HARSH
    return r, ok


def mp3(x, path):
    M.BGM.ffmpeg("-v", "error", *M.BGM.RAW, "-c:a", "libmp3lame", "-q:a", "2", "-map_metadata", "-1", "-y", path,
                 data=x.astype(np.float32).tobytes())


def preview(out, bgm):
    """One MP3 per screen, the four island pieces, and a walk through the
    screens with the app's 1.6 s blends."""
    os.makedirs(out, exist_ok=True)
    pieces = {p["title"]: M.decode(os.path.join(bgm, file_of(n))) for n, p in PIECES.items()}
    for n, title in zip(M.PIECES, ("7-空島晨曦", "8-空島白天", "9-空島黃昏", "10-空島星空")):
        pieces[title] = sum(M.decode(os.path.join(bgm, f"bgm_{n}_{k}.ogg")) for k in M.PIECES[n]["layers"])
    for title, x in pieces.items():
        mp3(x, os.path.join(out, f"{title}.mp3"))
    fade, hold = int(1.6 * SR), int(9 * SR)
    ramp = np.linspace(0, np.pi / 2, fade)[:, None]
    walk = None
    for title in ("8-空島白天", "1-星光手札", "2-星光委託所", "3-工坊小市集", "4-手冊與圖鑑", "5-小遊戲", "6-設定與年鑑", "8-空島白天"):
        part = pieces[title][:hold + fade].copy()
        part[:fade] *= np.sin(ramp)
        part[-fade:] *= np.cos(ramp)
        if walk is None:
            walk = part
        else:
            walk[-fade:] += part[:fade]
            walk = np.concatenate([walk, part[fade:]])
    mp3(walk, os.path.join(out, "0-換畫面淡化示範.mp3"))
    print(len(pieces) + 1, "files in", out)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(M.ROOT, M.BGM.OUT))
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--preview", help="folder for listening MP3s (needs the island pieces too)")
    ap.add_argument("pieces", nargs="*", default=[])
    a = ap.parse_args()
    score = M.blocks()
    good = True
    for name in a.pieces or PIECES:
        x = None
        if not a.check:
            x = level(arrange(name, score))
            M.encode(x, os.path.join(a.out, file_of(name)), 5)
        r, ok = check_piece(name, a.out, x)
        good &= ok
        print(("OK  " if ok else "BAD ") + f"{name:7}", {k: v for k, v in r.items() if k[0] != "s" or len(k) != 2})
        if not ok:
            print("      failed:", [k for k in ("s1", "s3", "s4", "s5", "s6") if not r.get(k)])
    if a.preview:
        preview(a.preview, a.out)
    sys.exit(0 if good else 1)


if __name__ == "__main__":
    main()
