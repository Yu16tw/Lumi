"""Finished still pictures of the ten friends for the app, before their full
animation sets exist.

    python export_stills.py [--app <folder of the Flutter app>] [--preview out.png]

From <lumi_raw>/fit/<id>_final.png (the picture that was checked against the owner's
drawing; <id>_fit.png while that is still missing) it writes per friend:
  turn_three_quarter.webp 512, avatar.webp 256 (face), card.webp 768
and the measures in data.dart, the faces on notifications, and the same faces under
the names of the first cast, because alarms set by an older version still ask for them.
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import export_ultra as X  # noqa: E402
import fit_ref as F  # noqa: E402

IDS = list(X.CAST)
SIDE = 512


def source(c):
    for kind, zoom in (("final", F.ZOOM), ("fit", 1.0)):
        p = os.path.join(F.TMP, f"{c}_{kind}.png")
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA")
            vw = json.load(open(os.path.join(F.TMP, c + "_view.json")))
            return im, vw["size"] * zoom / im.width, kind                        # world units per pixel


def eyes(c, im, upp):
    """Middle of the face and distance of the eyes in pixels of the render."""
    d = np.load(os.path.join(F.FIT, c + ".npz"))
    k, o = float(d["scale"]), d["origin"]
    if "eyes" in d.files:
        e = d["eyes"][:, :2]
    else:                                                                       # asleep: from the nose upwards
        _, _, sp = F.picture(c)
        n = np.array(sp["nose"][:2], float)
        w = 0.34 / k
        e = np.array([n + (-w / 2, -w * 0.42), n + (w / 2, -w * 0.42)])
    p = (e - o) * k / upp + im.width / 2
    return p.mean(0), float(np.hypot(*(p[1] - p[0])))


def square(im, box, size, pad=(0, 0, 0, 0)):
    """box = (x0, y0, side) may reach over the border."""
    x0, y0, s = (int(round(v)) for v in box)
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    out.paste(im, (-x0, -y0))
    return X.bleed(out).resize((size, size), Image.LANCZOS)


def stills(c):
    im, upp, kind = source(c)
    a = np.asarray(im)[..., 3]
    ys, xs = np.nonzero(a > 40)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    side = max(x1 - x0, y1 - y0) * 1.06
    foot = 0.955                                                                # the ground, from the top
    left = (x0 + x1) / 2 - side / 2
    stand = square(im, (left, y1 - side * foot, side), SIDE)
    # what stands on the ground: the middle of the lowest twentieth
    low = np.nonzero((a[int(y1 - (y1 - y0) * 0.06):y1] > 40).any(0))[0]
    anchor = (low.min() + low.max()) / 2
    (ex, ey), dist = eyes(c, im, upp)
    f = np.clip(dist * 3.3, (y1 - y0) * 0.42, (y1 - y0) * 0.80) if len(np.load(os.path.join(F.FIT, c + ".npz")).get("eyes", [])) else (y1 - y0) * 0.98
    face = square(im, (ex - f / 2, ey - f * 0.50, f), 256)
    size = side * upp
    return dict(kind=kind, stand=stand, face=face, card=square(im, (0, 0, im.width), 1024), size=size, center=(foot - 0.5) * size, anchor=float(np.clip((anchor - left) / side, 0.42, 0.58)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", default=os.path.join(X.ROOT, "app"))
    ap.add_argument("--preview")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    S = {c: stills(c) for c in (a.ids or IDS)}
    if a.preview:
        o = Image.new("RGBA", (260 * len(S), 560), "#DDEBD3")
        for i, (c, s) in enumerate(S.items()):
            o.alpha_composite(s["stand"].resize((250, 250)), (260 * i + 5, 5))
            bg = Image.new("RGBA", (250, 250), X.CAST[c][3])
            bg.alpha_composite(s["face"].resize((250, 250)))
            o.paste(bg, (260 * i + 5, 290))
        o.convert("RGB").save(a.preview)
    p = os.path.join(a.app, "lib", "data.dart")
    src = open(p).read()
    res = os.path.join(a.app, "android", "app", "src", "main", "res", "drawable-nodpi")
    total = 0
    for c, s in S.items():
        out = os.path.join(a.app, "assets", "creatures", c)
        os.makedirs(out, exist_ok=True)
        X.webp(s["stand"], os.path.join(out, "turn_three_quarter.webp"))
        X.webp(s["face"], os.path.join(out, "avatar.webp"))
        X.webp(X.card(s["card"], *X.CAST[c][3:]), os.path.join(out, "card.webp"))
        total += sum(os.path.getsize(os.path.join(out, f)) for f in ("turn_three_quarter.webp", "avatar.webp", "card.webp"))
        block = re.search(r"  Creature\(\n    id: '%s',.*?\n  \),\n" % c, src, re.S).group(0)
        new = re.sub(r"frameSize: [\d.]+", f"frameSize: {s['size']:.3f}", block)
        new = re.sub(r"frameCenterZ: [\d.]+", f"frameCenterZ: {s['center']:.3f}", new)
        new = re.sub(r"anchorX: [\d.]+", f"anchorX: {s['anchor']:.4f}", new)
        src = src.replace(block, new)
        for name in [c] + [old for old, heir in X.HEIR.items() if heir == c]:
            s["face"].resize((192, 192), Image.LANCZOS).save(os.path.join(res, f"lumi_{name}.png"), optimize=True)
        print(f"{c}: from {s['kind']}, {s['size']:.2f} units, anchor {s['anchor']:.2f}")
    open(p, "w").write(src)
    print(f"{total / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
