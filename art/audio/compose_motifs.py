#!/usr/bin/env python3
"""The little motif of each of the ten friends (2-4 seconds), read from
docs/music_box_score.md, section 3, and played by instruments.py. All Rights
Reserved, for LUMI only.

    python art/audio/compose_motifs.py            # writes app/assets/audio/motifs/
    python art/audio/compose_motifs.py --out DIR  # somewhere else
"""
import argparse
import os
import re
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose_bgm as M  # noqa: E402  (score, hall, ffmpeg)
import instruments as I  # noqa: E402

SR = I.SR
OUT = os.path.join("app", "assets", "audio", "motifs")
PEAK, QUIET = -9.0, {"nimo": -13.0}                      # Nimo is asleep
INSTRUMENTS = {"音樂盒": ["music_box"], "木琴": ["xylophone"], "小提琴": ["violin"], "鋼片琴": ["celesta"], "豎琴+鈴鐺": ["harp", "bell"],
               "長笛": ["flute"], "鐘琴+豎琴": ["glockenspiel", "harp"], "鋼琴": ["piano"], "木笛": ["recorder"]}


def read(path=M.SCORE):
    """id -> dict(bpm, secs, inst, parts=[[(beat, from, to, beats, strength, short)]])."""
    block = re.search(r"```motifs\n(.*?)```", open(path, encoding="utf-8").read(), re.S)[1]
    out, now = {}, None
    for line in block.split("\n"):
        head = re.match(r"(\w+)\s+bpm=(\d+)\s+secs=([\d.]+)\s+inst=(\S+)", line)
        if head:
            now = out[head[1]] = dict(bpm=int(head[2]), secs=float(head[3]), inst=head[4], parts=[])
        elif line.strip():
            notes = []
            for item in line.split(":", 1)[1].split("|"):
                beat, name, length, strength = item.split()
                short = name.endswith("!")
                a, _, b = name.rstrip("!").partition("~")
                notes.append((float(beat), I.midi(a), I.midi(b) if b else None, float(length), float(strength), short))
            now["parts"].append(notes)
    return out


def motif(name, m):
    beat = 60 / m["bpm"]
    mix = np.zeros((int(m["secs"] * SR), 2))
    for part, notes in enumerate(m["parts"]):
        voices = INSTRUMENTS[m["inst"]]
        instrument = voices[min(part, len(voices) - 1)]
        for at, start, end, beats, strength, short in notes:
            d = beats * beat * (.45 if short else 1)
            if instrument == "violin":
                # one bow: the pitch holds, slides, and the vibrato starts once it has arrived
                x = I.bowed(I.hz(end or start), d, body=(460, 1000, 2800), attack=.06, release=.18,
                            slide_from=I.hz(start) if end else None)
                if end:
                    t = np.arange(len(x)) / SR
                    f = I.hz(start) * (I.hz(end) / I.hz(start)) ** np.clip((t - .1) / (d * .6), 0, 1)
                    phase = 2 * np.pi * np.cumsum(f * (1 + .007 * np.clip((t - d * .7) / .3, 0, 1) * np.sin(2 * np.pi * 5.2 * t))) / SR
                    x = I.edges(sum(np.sin(k * phase) / k ** 1.4 for k in range(1, 9)), t, .06, .18)
            else:
                x = getattr(I, instrument)(I.hz(start), d)
            if short:
                n = min(len(x), int((d + .12) * SR))
                x = x[:n] * np.clip((n - np.arange(n)) / (.12 * SR), 0, 1)
            i = int(at * beat * SR)
            x = x[:max(0, len(mix) - i)] / (np.abs(x).max() + 1e-9) * strength * (.8 if instrument == "bell" else 1)
            mix[i:i + len(x)] += x[:, None]
    # a small room that ends inside the file
    wet = M.room(np.concatenate([mix, np.zeros((SR, 2))]), 1.4, .22, 7)[:len(mix)]
    mono = wet.mean(1)
    mono *= np.clip((len(mono) - np.arange(len(mono))) / (.35 * SR), 0, 1) ** 2
    mono *= np.clip(np.arange(len(mono)) / (.002 * SR), 0, 1)
    return mono * (10 ** (QUIET.get(name, PEAK) / 20) / np.abs(mono).max())


def write(name, m, out):
    x = motif(name, m)
    os.makedirs(out, exist_ok=True)
    M.BGM.ffmpeg("-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5",
                 "-map_metadata", "-1", "-y", os.path.join(out, f"motif_{name}.ogg"), data=x.astype(np.float32).tobytes())


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", default=os.path.join(M.ROOT, OUT))
    a = ap.parse_args()
    all_ = read()
    assert len(all_) == 10
    for name, m in all_.items():
        write(name, m, a.out)
    print(f"{len(all_)} motifs")


if __name__ == "__main__":
    main()
