"""Lays snow on the pictures that are already there: no rendering, no Blender.

    python3 snow_layers.py              every building and the shore scenery
    python3 snow_layers.py teapot_house only these (buildings or scenery names)

One still, half-size picture per thing goes to app/assets/snow/. The app draws
it over the moving picture, under the same light. Only what stays in all frames
gets snow, so smoke, flags and mill sails stay clear. Small corrections per
building are in snow_rules.json. Run again after buildings are rendered anew.

Needs Pillow and numpy 1.26 (never 2.x in this pipeline).
"""
import json
import pathlib
import sys
import zlib

import numpy as np
from PIL import Image, ImageFilter

HERE = pathlib.Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "app" / "assets"
OUT = ASSETS / "snow"
WHITE = np.array([255, 250, 244.0])  # cream
SHADE = np.array([206, 208, 238.0])  # the pale lilac blue under a cap
TREES = ("pine", "pink", "shrub", "boulder", "rock_a", "rock_b", "rock_c", "rock_d")


def smooth(v, k):
    return np.convolve(np.pad(v, k, "edge"), np.ones(2 * k + 1) / (2 * k + 1), "valid")


def ramp(v, lo, hi):
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def filtered(mask, f):
    return np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(f)) / 255.0


def caps(solid, thickness, thin, seed, allowed=None):
    """Snow along the top outline. Features narrower than [thin] pixels
    (chimney pots, spires, masts) are left as they are."""
    S = solid.shape[0]
    wide = filtered(solid, ImageFilter.MinFilter(thin))
    wide = (filtered(wide, ImageFilter.MaxFilter(thin)) > 0.5) & solid
    has = wide.any(0)
    top = np.where(has, wide.argmax(0), S)
    roof = has if allowed is None else has & (top < allowed)
    slope = np.abs(np.gradient(smooth(np.where(has, top, S).astype(float), 3)))
    x = np.arange(S)
    phase = np.random.default_rng(seed).random() * 6
    wave = 0.82 + 0.30 * np.sin(x / 9 + phase) + 0.14 * np.sin(x / 4 + phase * 2)
    thick = smooth(thickness * np.clip(1.2 - 0.3 * slope, 0.3, 1) * wave * roof, 4)
    yy = np.arange(S)[:, None]
    return roof[None] & (yy >= top[None] - 1) & (yy <= top[None] + thick[None]) & wide


def paint(rgb, al, cover):
    """Colours the cover, rounds its corners and gives it a little thickness."""
    S = al.shape[0]
    # blur, then a steep ramp: sharp tips become round
    round_ = ramp(filtered(cover, ImageFilter.GaussianBlur(2.2)), 0.30, 0.66)
    cover = np.maximum(round_, cover * 0.25)
    solid = al / 255.0
    cover = cover * solid
    below = np.zeros_like(cover)
    below[3:] = cover[:-3]
    lip = np.clip(below - cover, 0, 1) * solid * 0.62
    lum = np.clip((rgb @ np.array([0.2126, 0.7152, 0.0722])) / 225, 0.62, 1.04)[..., None]
    col = SHADE + (WHITE - SHADE) * np.clip((lum - 0.62) / 0.40, 0, 1)
    a = cover + lip * (1 - cover)
    col = (col * cover[..., None] + SHADE * (lip * (1 - cover))[..., None]) / np.maximum(a, 1e-6)[..., None]
    out = np.dstack([col.clip(0, 255), a.clip(0, 1) * 255]).astype(np.uint8)
    out[a < 0.02] = 0
    return Image.fromarray(out, "RGBA")


def puffs(cover, al, rules):
    """Round dollops for roofs made of balls: [x, y, rx, ry] in 0..1."""
    S = al.shape[0]
    yy, xx = np.mgrid[0:S, 0:S] / S
    for x, y, rx, ry in rules:
        d = ((xx - x) / rx) ** 2 + ((yy - y) / ry) ** 2
        cover = np.maximum(cover, ramp(1.15 - d, 0, 0.3) * 0.96)
    return cover


def building(b, rule):
    folder = ASSETS / "world" / "buildings" / b["id"]
    meta = json.loads((folder / "meta.json").read_text())
    al = rgb = None
    for i in range(0, meta["frames"], 2):
        im = Image.open(folder / f"base_{i:02d}.webp").convert("RGBA")
        a = np.asarray(im.resize((im.width // 2, im.height // 2), Image.LANCZOS))
        al = a[..., 3] if al is None else np.minimum(al, a[..., 3])
        if rgb is None:
            rgb = a[..., :3].astype(np.int16)
    S = al.shape[0]
    k = S / 384
    solid = al > 200
    res = meta["resolution_px"]
    cx, cy = meta["anchor_px"][0] * S / res, meta["anchor_px"][1] * S / res
    half = meta["tile_w_px"] * S / res * meta["footprint"][0] / 2
    yy, xx = np.mgrid[0:S, 0:S]
    plot = np.abs(xx - cx) / half + np.abs(yy - cy + 3 * k) / (half / 2)
    r, g, bl = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # the turf of the plot (mint walls are bluer than this)
    turf = solid & (plot < 1.02) & (g > r) & (g > bl + 48) & (yy > cy - half / 2 * 1.02)
    turf = filtered(turf, ImageFilter.MedianFilter(5)) > 0.5
    cover = turf * rule.get("turf", 0.88)
    if b["category"] != "paths":
        thick = rule.get("thick", 30 if b["category"] in ("cloud_homes", "academy") else 15) * k
        # nothing on the far rim of the plot: that is ground, not roof
        rim = cy - half / 2 * (1 - np.abs(np.arange(S) - cx) / half) - 8 * k
        cap = caps(solid, thick, rule.get("thin", 23), zlib.crc32(b["id"].encode()), allowed=rim)
        cover = np.maximum(cover, cap * rule.get("cap", 0.98))
    cover = puffs(cover, al, rule.get("puffs", []))
    return paint(rgb, al, cover)


def scenery(name):
    im = Image.open(ASSETS / "scenery" / f"{name}.webp").convert("RGBA")
    w, h = im.width // 2, im.height // 2
    side = max(w, h)
    a = np.asarray(im.resize((w, h), Image.LANCZOS))
    square = np.zeros((side, side, 4), np.uint8)
    square[:h, :w] = a
    al, rgb = square[..., 3], square[..., :3].astype(np.int16)
    solid = al > 200
    cover = caps(solid, side * 0.10, 7, zlib.crc32(name.encode())) * 0.97
    # what faces the sky is lit brightest: clumps settle there, tier by tier
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722])
    lo, hi = np.percentile(lum[solid], (48, 86) if name == "pine" else (62, 93))
    cover = np.maximum(cover, ramp(filtered(lum / 255 * solid, ImageFilter.GaussianBlur(1.6)) * 255, lo, hi) * solid * (0.55 if name.startswith("rock") else 0.9))
    if name.startswith("rock"):
        r, g, bl = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        turf = solid & (g >= r - 6) & (g > bl + 40)
        cover = np.maximum(cover, filtered(turf, ImageFilter.MedianFilter(5)) * 0.9)
    return paint(rgb, al, cover).crop((0, 0, w, h))


def main(only):
    rules = json.loads((HERE / "snow_rules.json").read_text())
    catalog = json.loads((ASSETS / "world" / "buildings_catalog.json").read_text())["buildings"]
    OUT.mkdir(exist_ok=True)
    total = count = 0
    jobs = [(b["id"], lambda b=b: building(b, rules.get(b["id"], {}))) for b in catalog if not b.get("snowy")]
    jobs += [(f"scenery_{n}", lambda n=n: scenery(n)) for n in TREES]
    for name, make in jobs:
        if only and name not in only and name.removeprefix("scenery_") not in only:
            continue
        path = OUT / f"{name}.webp"
        make().save(path, "WEBP", quality=88, method=4)
        total += path.stat().st_size
        count += 1
    print(f"{count} snow layers, {total / 1024 / 1024:.2f} MB")


if __name__ == "__main__":
    main(set(sys.argv[1:]))
