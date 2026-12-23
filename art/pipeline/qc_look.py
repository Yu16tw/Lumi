"""The "handmade model" look check (plan M1). Needs Pillow + numpy, no Blender.

    python3 qc_look.py                        # every building in app/assets
    python3 qc_look.py cream_cloud_house,shell_house
    python3 qc_look.py all --dir NEW --old OLD    # NEW/<id>/base_00.webp against OLD/<id>/
    python3 qc_look.py --image x.webp [--old-image y.webp]

dark    luminance (0-1) of the darkest 2 % of the solid pixels    0.30 - 0.40
mid     median luminance (0-1) of the solid pixels                0.74 - 0.82
detail  median over solid 8x8 blocks of the luminance std (0-255) 6 - 8
dE      CIE76 between the mean colours of 10 % thumbnails, old and new, <= 6
Before Phase 2 the medians over 100 buildings are 0.54 / 0.86 / 3.6.
"""
import argparse
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.abspath(os.path.join(HERE, "..", "..", "app", "assets", "world", "buildings"))
LIMITS = dict(dark=(0.30, 0.40), mid=(0.74, 0.82), detail=(6.0, 8.0))
MAX_DE = 6.0
SOLID = 250


def metrics(path):
    a = np.asarray(Image.open(path).convert("RGBA"), np.float32)
    lum = a[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    solid = a[..., 3] >= SOLID
    if not solid.any():
        raise ValueError(f"no solid pixels in {path}")
    h, w = (s // 8 * 8 for s in lum.shape)

    def blocks(x):
        return x[:h, :w].reshape(h // 8, 8, w // 8, 8).swapaxes(1, 2).reshape(-1, 64)
    full = blocks(solid).all(1)
    return dict(dark=float(np.percentile(lum[solid], 2)) / 255, mid=float(np.median(lum[solid])) / 255,
                detail=float(np.median(blocks(lum)[full].std(1))) if full.any() else 0.0)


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


def check(new, old=None):
    """Numbers, the names of the failed ones, and pass. `old` adds the colour drift."""
    r = metrics(new)
    failed = [k for k, (lo, hi) in LIMITS.items() if not lo <= r[k] <= hi]
    if old and os.path.exists(old):
        r["dE"] = float(np.linalg.norm(mean_lab(new) - mean_lab(old)))
        if r["dE"] > MAX_DE:
            failed.append("dE")
    r.update(failed=failed, ok=not failed)
    return r


def line(name, r):
    de = f" dE {r['dE']:.1f}" if "dE" in r else ""
    return (f"  {'ok ' if r['ok'] else 'OUT'} {name}: dark {r['dark']:.2f} mid {r['mid']:.2f} "
            f"detail {r['detail']:.1f}{de}" + (f"  <- {','.join(r['failed'])}" if r["failed"] else ""))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="?", default="all")
    ap.add_argument("--dir", default=ASSETS)
    ap.add_argument("--old", help="folder with the earlier pictures, same layout")
    ap.add_argument("--image")
    ap.add_argument("--old-image")
    ap.add_argument("--json", help="also write the numbers here")
    a = ap.parse_args(argv)
    if a.image:
        todo = {os.path.basename(a.image): (a.image, a.old_image)}
    else:
        ids = sorted(os.listdir(a.dir)) if a.ids == "all" else a.ids.split(",")
        todo = {i: (os.path.join(a.dir, i, "base_00.webp"), a.old and os.path.join(a.old, i, "base_00.webp"))
                for i in ids}
    res, missing = {}, []
    for name, (new, old) in todo.items():
        if not os.path.exists(new) or (old and not os.path.exists(old)):
            missing.append(name)
            continue
        res[name] = check(new, old)
        print(line(name, res[name]))
    if res:
        med = {k: float(np.median([r[k] for r in res.values()])) for k in LIMITS}
        print(f"{len(res)} checked, {sum(r['ok'] for r in res.values())} in range; medians "
              + " ".join(f"{k} {v:.2f}" for k, v in med.items()))
    if missing:
        print("missing pictures:", ", ".join(missing))
    if a.json:
        with open(a.json, "w") as f:
            json.dump(res, f, indent=1)
    return 0 if res and not missing and all(r["ok"] for r in res.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
