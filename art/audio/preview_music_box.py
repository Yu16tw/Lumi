#!/usr/bin/env python3
"""Six MP3s to listen to before the music goes into the app: the four times of
day (layers added up), the blends between them, and the ten friends' motifs.

    python art/audio/preview_music_box.py --out DIR

Run compose_bgm.py and compose_motifs.py first. The files are for listening
only and are never committed.
"""
import argparse
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose_bgm as M  # noqa: E402
import compose_motifs  # noqa: E402

SR, ROOT = M.SR, M.ROOT
NAMES = {"dawn": "1-晨曦", "day": "2-白天", "dusk": "3-黃昏", "night": "4-星空"}


def mp3(x, path):
    M.BGM.ffmpeg("-v", "error", *M.BGM.RAW, "-c:a", "libmp3lame", "-q:a", "2", "-map_metadata", "-1", "-y", path,
                 data=x.astype(np.float32).tobytes())


def blend(pieces, hold=22.0, fade=3.2):
    """As in the app: the old piece plays on to the end of its phrase, then both
    fade with equal power while the new one begins with its gate."""
    n = int(fade * SR)
    ramp = np.linspace(0, np.pi / 2, n)[:, None]
    out = None
    for i, (name, x) in enumerate(pieces):
        phrase = 12 * 60 / M.PIECES[name]["bpm"]
        keep = int(np.ceil(hold / phrase) * phrase * SR)
        part = x[:keep + n].copy()
        if i:
            part[:n] *= np.sin(ramp)
        part[-n:] *= np.cos(ramp)
        if out is None:
            out = part
        else:
            out[-n:] += part[:n]
            out = np.concatenate([out, part[n:]])
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--out", required=True)
    ap.add_argument("--bgm", default=os.path.join(ROOT, M.BGM.OUT))
    ap.add_argument("--motifs", default=os.path.join(ROOT, compose_motifs.OUT))
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    whole = {}
    for name, title in NAMES.items():
        whole[name] = sum(M.decode(os.path.join(a.bgm, f"bgm_{name}_{key}.ogg")) for key in M.PIECES[name]["layers"])
        mp3(whole[name], os.path.join(a.out, f"{title}.mp3"))
    mp3(blend([(n, whole[n]) for n in ("dawn", "day", "dusk", "night")]), os.path.join(a.out, "5-跨時段淡化示範.mp3"))
    gap = np.zeros((int(.9 * SR), 2))
    row = []
    for name in compose_motifs.read():
        row += [M.decode(os.path.join(a.motifs, f"motif_{name}.ogg")) * .7071, gap]
    mp3(np.concatenate(row), os.path.join(a.out, "6-十位夥伴小動機連播.mp3"))
    print("6 files in", a.out)


if __name__ == "__main__":
    main()
