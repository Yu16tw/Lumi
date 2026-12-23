"""The "dreamy look" check (plan_art_unification_dreamy.md, section 0). Needs Pillow + numpy, no Blender.

    python3 qc_look.py                           # every building in app/assets
    python3 qc_look.py cream_cloud_house,shell_house
    python3 qc_look.py all --dir NEW --old OLD   # NEW/<id>/base_00.webp against OLD/<id>/
    python3 qc_look.py --characters              # turn_three_quarter of the ten friends
    python3 qc_look.py --characters lumia,puffy --dir NEW   # NEW/<id>/turn_three_quarter.webp
    python3 qc_look.py --image x.webp [--old-image y.webp]            # one building
    python3 qc_look.py --image x.png --character lumia [--eyes table]  # one friend

dark    luminance (0-1) of the darkest 2 % of the solid pixels
mid     median luminance (0-1) of the solid pixels
detail  median over solid 8x8 blocks of the luminance std (0-255)
shadow  mean colour of the darkest 2 % (printed only, never fails)
dE      buildings with an old picture: CIE76 between the mean colours of 10 % thumbnails, <= 6

               buildings (the standard)   friends (the target)
dark           >= 0.30                    >= 0.42  (puffy >= 0.30)
mid            0.72 - 0.92                0.70 - 0.85
detail         1.0 - 11.0                 3.5 - 6.0

The building limits are the range of the 100 current pictures (dark 0.31-0.72, mid 0.73-0.90,
detail 1.1-10.3) with a small margin: they only catch a picture that leaves the family.
The friend limits are the plan's start values and are measured without the eyes. Friend pictures
are first resized to 768 px so that render sizes can be compared.
"""
import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.abspath(os.path.join(HERE, "..", "..", "app", "assets", "world", "buildings"))
CREATURES = os.path.abspath(os.path.join(HERE, "..", "..", "app", "assets", "creatures"))
BUILDING = dict(dark=(0.30, 1.0), mid=(0.72, 0.92), detail=(1.0, 11.0))
FRIEND = dict(dark=(0.42, 1.0), mid=(0.70, 0.85), detail=(3.5, 6.0))
FRIEND_OWN = dict(puffy=dict(dark=(0.30, 1.0)))     # the panda is allowed to stay deeper
FRIEND_SIZE = 768
FRIEND_VIEW = "turn_three_quarter"
# Eye ellipses (x, y, rx, ry) on the FRIEND_VIEW picture at 768 px. A new look keeps the
# skeleton, canvas and anchor, so they stay valid; nimo's eyes are closed.
EYES = dict(
    chichiro=[(196, 371, 27, 27), (338, 370, 27, 27)],
    doris=[(412, 309, 29, 30), (559, 295, 18, 27)],
    fiona=[(418, 427, 25, 25), (523, 383, 23, 25)],
    lumia=[(374, 431, 32, 32), (501, 447, 22, 28)],
    milulu=[(378, 413, 26, 27), (505, 409, 23, 25)],
    nimo=[],
    noah=[(282, 467, 18, 19), (361, 498, 17, 18)],
    puffy=[(253, 270, 30, 32), (415, 319, 32, 34)],
    vera=[(311, 447, 32, 32), (442, 394, 31, 33)],
    yulian=[(383, 464, 29, 27), (491, 438, 21, 27)],
)
MAX_DE = 6.0
SOLID = 250


def load(path, size=None):
    im = Image.open(path).convert("RGBA")
    if size and max(im.size) != size:
        s = size / max(im.size)
        im = im.convert("RGBa").resize((round(im.width * s), round(im.height * s)), Image.LANCZOS).convert("RGBA")
    return np.asarray(im, np.float32)


def metrics(path, size=None, eyes=()):
    a = load(path, size)
    lum = a[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    solid = a[..., 3] >= SOLID
    if eyes:
        yy, xx = np.ogrid[:a.shape[0], :a.shape[1]]
        k = max(a.shape[:2]) / FRIEND_SIZE
        for x, y, rx, ry in eyes:
            solid &= ((xx - x * k) / (rx * k)) ** 2 + ((yy - y * k) / (ry * k)) ** 2 > 1
    if not solid.any():
        raise ValueError(f"no solid pixels in {path}")
    h, w = (s // 8 * 8 for s in lum.shape)

    def blocks(x):
        return x[:h, :w].reshape(h // 8, 8, w // 8, 8).swapaxes(1, 2).reshape(-1, 64)
    full = blocks(solid).all(1)
    low = np.percentile(lum[solid], 2)
    shadow = a[..., :3][solid & (lum <= low)].mean(0)
    return dict(dark=float(low) / 255, mid=float(np.median(lum[solid])) / 255,
                detail=float(np.median(blocks(lum)[full].std(1))) if full.any() else 0.0,
                shadow="#" + "".join(f"{int(round(float(c))):02X}" for c in shadow))


def mean_lab(path):
    """Alpha-weighted mean colour of the 10 % thumbnail, in CIE Lab (D65)."""
    im = Image.open(path).convert("RGBA")
    small = im.convert("RGBa").resize((max(1, im.width // 10), max(1, im.height // 10)), Image.LANCZOS)
    a = np.asarray(small, np.float64) / 255                    # premultiplied
    rgb = np.clip(a[..., :3].sum((0, 1)) / max(a[..., 3].sum(), 1e-9), 0, 1)
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    xyz = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]]) @ lin
    t = xyz / np.array([0.95047, 1.0, 1.08883])
    f = np.where(t > 0.008856, np.cbrt(t), 7.787 * t + 16 / 116)
    return np.array([116 * f[1] - 16, 500 * (f[0] - f[1]), 200 * (f[1] - f[2])])


def check(new, old=None, character=None, eyes=None):
    """Numbers, the names of the failed ones, and pass.

    Without `character` the picture is a building and `old` adds the colour drift. With it, the
    friend limits apply and `eyes` (default: EYES of that friend) are left out of the numbers."""
    if character:
        if character not in EYES:
            raise ValueError(f"unknown friend {character}")
        limits = dict(FRIEND, **FRIEND_OWN.get(character, {}))
        r = metrics(new, FRIEND_SIZE, EYES[character] if eyes is None else eyes)
    else:
        limits, r = BUILDING, metrics(new)
    failed = [k for k, (lo, hi) in limits.items() if not lo <= r[k] <= hi]
    if not character and old and os.path.exists(old):
        r["dE"] = float(np.linalg.norm(mean_lab(new) - mean_lab(old)))
        if r["dE"] > MAX_DE:
            failed.append("dE")
    r.update(failed=failed, ok=not failed)
    return r


def line(name, r):
    de = f" dE {r['dE']:.1f}" if "dE" in r else ""
    return (f"  {'ok ' if r['ok'] else 'OUT'} {name}: dark {r['dark']:.2f} mid {r['mid']:.2f} "
            f"detail {r['detail']:.1f} shadow {r['shadow']}{de}"
            + (f"  <- {','.join(r['failed'])}" if r["failed"] else ""))


def summary(res):
    out = [f"{len(res)} checked, {sum(r['ok'] for r in res.values())} in range",
           "          min     p5  median    p95    max"]
    for k in BUILDING:
        v = np.array([r[k] for r in res.values()])
        nums = (v.min(), np.percentile(v, 5), np.median(v), np.percentile(v, 95), v.max())
        out.append(f"  {k:6s}" + "".join(f"{x:7.2f}" for x in nums))
    return "\n".join(out)


def parse_eyes(text):
    return [tuple(float(v) for v in e.split(",")) for e in text.split(";")]


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="?", default="all")
    ap.add_argument("--characters", action="store_true", help="check the friends instead of the buildings")
    ap.add_argument("--dir", help="folder with <id>/<picture>, default app/assets")
    ap.add_argument("--old", help="buildings: folder with the earlier pictures, same layout")
    ap.add_argument("--image")
    ap.add_argument("--old-image")
    ap.add_argument("--character", help="with --image: the friend in the picture")
    ap.add_argument("--eyes", default="auto",
                    help=f"with --image: auto (table if the file name starts with {FRIEND_VIEW}), table, none, "
                         "or 'x,y,rx,ry;...' at 768 px")
    ap.add_argument("--json", help="also write the numbers here")
    a = ap.parse_args(argv)
    # name -> (new, old, friend id, eyes)
    if a.image:
        name, eyes = os.path.basename(a.image), None
        if a.character:
            if a.eyes == "auto" and not name.startswith(FRIEND_VIEW) or a.eyes == "none":
                eyes = []
                print(f"  note: eyes are counted in {name} (see --eyes)")
            elif a.eyes not in ("auto", "table"):
                eyes = parse_eyes(a.eyes)
        todo = {name: (a.image, a.old_image, a.character, eyes)}
    else:
        root = a.dir or (CREATURES if a.characters else ASSETS)
        if a.ids != "all":
            ids = a.ids.split(",")
        else:
            ids = sorted(d for d in os.listdir(root) if os.path.isdir(os.path.join(root, d)))
        pic = FRIEND_VIEW + ".webp" if a.characters else "base_00.webp"
        todo = {i: (os.path.join(root, i, pic), a.old and os.path.join(a.old, i, pic),
                    i if a.characters else None, None) for i in ids}
    res, missing = {}, []
    for name, (new, old, friend, eyes) in todo.items():
        if not os.path.exists(new) or (old and not os.path.exists(old)):
            missing.append(name)
            continue
        if friend:
            with Image.open(new) as im:
                if max(im.size) < FRIEND_SIZE:
                    print(f"  note: {name} is {max(im.size)} px, upscaling lowers detail")
        res[name] = check(new, old, friend, eyes)
        print(line(name, res[name]))
    if len(res) > 1:
        print(summary(res))
    if missing:
        print("missing pictures:", ", ".join(missing))
    if a.json:
        with open(a.json, "w") as f:
            json.dump(res, f, indent=1)
    return 0 if res and not missing and all(r["ok"] for r in res.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
