"""Cut the square beige slab out of finished building pictures. No Blender: Pillow + numpy 1.26.

    python art/pipeline/split_plinth_mask.py one   --building app/assets/world/buildings/<id> --mask <mask.png or folder> --out <dir>
    python art/pipeline/split_plinth_mask.py batch --buildings app/assets/world/buildings --masks <dir>/  --out <dir>  [--ids a,b]
    add --dry-run to check and report without writing any picture

The mask says what of a frame is ground (Plinth*, Paver* and what grows on them):
    --mask-kind ground  (default) alpha, or brightness without alpha, = ground coverage
    --mask-kind keep    mask.png of render_garden.py: alpha = body coverage, ground held out
A mask folder holds mask.png and/or mask_00.png ... for single frames; batch looks in <masks>/<id>/.

Pixels the mask does not touch keep their RGBA byte for byte (house, roof, windows, smoke).
Pixels shared by body and ground lose the ground's share of alpha and take the colour of the
nearest body pixel, so no green or beige fringe stays. A soft lavender-pink contact shadow of at
most 6 px lies under the foot, on removed ground only. Output is lossless; app/assets is refused.
The report (report.json) is built from the files as written. Exit code 1 if anything fails.
"""
import argparse
import glob
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.realpath(os.path.join(HERE, "..", "..", "app", "assets"))
TOLERANCE = 8                       # of 255: less ground than this is render noise
SHADOW_RGB = (158, 128, 184)        # lavender pink
SHADOW_ALPHA = 0.34
MAX_FEATHER = 6


def load(path):
    return np.asarray(Image.open(path).convert("RGBA")).copy()


def save(arr, path):
    im = Image.fromarray(arr, "RGBA")
    if path.lower().endswith(".webp"):
        im.save(path, "WEBP", lossless=True, exact=True, quality=100, method=4)
    else:
        im.save(path)


def coverage(path):
    """A mask file as uint8 coverage."""
    im = Image.open(path)
    if "A" in im.getbands() or "transparency" in im.info:
        return np.asarray(im.convert("RGBA"))[..., 3].copy()
    return np.asarray(im.convert("L")).copy()


def ground_from(mask, kind, frame):
    """uint8 ground coverage, 0 where it is only noise."""
    if mask.shape != frame.shape[:2]:
        raise ValueError(f"mask is {mask.shape[::-1]}, picture is {frame.shape[1::-1]}")
    g = mask.astype(np.int16)
    if kind == "keep":
        g = frame[..., 3].astype(np.int16) - g
    g = np.clip(g, 0, frame[..., 3])
    g[g <= TOLERANCE] = 0
    return g.astype(np.uint8)


def check_orientation(frame, ground):
    """The lowest thing in a building picture is the slab's front corner."""
    rows = np.nonzero((frame[..., 3] > 128).any(1))[0]
    if not len(rows):
        raise ValueError("picture is empty")
    low = slice(max(rows[-1] - 2, 0), rows[-1] + 1)
    solid = frame[low][..., 3] > 128
    if (ground[low][solid] > 128).mean() < 0.5:
        raise ValueError("the bottom of the picture is not marked as ground: wrong --mask-kind or wrong mask")


def shifted(a, dy, dx):
    """a moved down by dy and right by dx, zeros moved in."""
    h, w = a.shape[:2]
    out = np.zeros_like(a)
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
    return out


def nearest_colour(rgb, source, want, reach=3):
    """Colour of the nearest `source` pixel for the `want` pixels, up to `reach` px away."""
    out, found = rgb.copy(), np.zeros(want.shape, bool)
    offsets = [(y, x) for y in range(-reach, reach + 1) for x in range(-reach, reach + 1) if y or x]
    for dy, dx in sorted(offsets, key=lambda o: o[0] ** 2 + o[1] ** 2):
        take = want & ~found & shifted(source, dy, dx)
        if take.any():
            out[take] = shifted(rgb, dy, dx)[take]
            found |= take
    return out, found


def foot_line(solid, foot_min_y):
    """Lowest body pixel of every column, where it is low enough to stand on the ground."""
    h = solid.shape[0]
    low = h - 1 - np.argmax(solid[::-1], axis=0)
    cols = np.nonzero(solid.any(0) & (low >= foot_min_y))[0]
    foot = np.zeros(solid.shape, bool)
    foot[low[cols], cols] = True
    return foot


def contact_shadow(foot, feather):
    """0..1, 1 at the foot, gone after `feather` px. Never reaches above the foot."""
    s = np.zeros(foot.shape, np.float32)
    for dy in range(0, feather + 1):
        for dx in range(-feather, feather + 1):
            k = 1 - (dy * dy + dx * dx) ** 0.5 / (feather + 1)
            if k > 0:
                np.maximum(s, shifted(foot, dy, dx) * np.float32(k ** 1.3), out=s)
    return s


def greenish(rgb):
    c = rgb.astype(np.int16)
    return (c[..., 1] > c[..., 0] + 8) & (c[..., 1] > c[..., 2] + 8)


def split(frame, ground, feather=MAX_FEATHER, foot_min_y=None, shadow=True):
    """uint8 RGBA + uint8 ground coverage -> (picture, parts for the report)."""
    if not 0 <= feather <= MAX_FEATHER:
        raise ValueError(f"feather must be 0..{MAX_FEATHER}")
    a = frame[..., 3]
    body = (ground == 0) & (a > 0)                       # protected
    left = (a - ground).astype(np.uint8)
    fringe = (ground > 0) & (left > 0)
    removed = (ground > 0) & (left == 0)
    out = frame.copy()
    out[..., 3] = left
    out[removed] = 0
    rgb, found = nearest_colour(frame[..., :3], body & (a >= 200), fringe)
    out[..., :3][fringe] = rgb[fringe]
    shade = np.zeros(a.shape, np.float32)
    if shadow and feather:
        solid = left >= 128
        if foot_min_y is None:                           # no meta: the lower part of the body
            rows = np.nonzero(solid.any(1))[0]
            foot_min_y = rows[0] + 0.55 * (rows[-1] - rows[0]) if len(rows) else 0
        shade = contact_shadow(foot_line(solid, foot_min_y), feather) * SHADOW_ALPHA
        shade *= ground / 255.0                          # only where the slab was
        # body over shadow; only removed and shared pixels, never a protected one
        back = np.where(ground > 0, shade, 0.0)
        top = out[..., 3] / 255.0
        alpha = top + back * (1 - top)
        where = (back * 255 >= 1) & (top < 1)
        col = (out[..., :3] * top[..., None] + np.array(SHADOW_RGB) * (back * (1 - top))[..., None]) / np.maximum(alpha, 1e-6)[..., None]
        out[..., :3][where] = np.round(col[where]).astype(np.uint8)
        out[..., 3][where] = np.round(alpha[where] * 255).astype(np.uint8)
    return out, dict(body=body, fringe=fringe, removed=removed, kept_colour=fringe & ~found, shade=shade)


def measure(frame, out, parts):
    """Numbers for the report, from the written picture."""
    body = parts["body"]
    cut = np.zeros_like(body)
    for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        cut |= shifted(parts["removed"], *d)
    return dict(
        body_pixels=int(body.sum()),
        body_rgb_changed=int(((out[..., :3] != frame[..., :3]).any(-1) & body).sum()),
        body_alpha_changed=int(((out[..., 3] != frame[..., 3]) & body).sum()),
        removed_pixels=int(parts["removed"].sum()),
        fringe_pixels=int(parts["fringe"].sum()),
        shadow_pixels=int((parts["shade"] * 255 >= 1).sum()),
        green_fringe=int((parts["kept_colour"] & greenish(out[..., :3]) & (out[..., 3] > 16)).sum()),
        # not a failure: bushes are green too, but a mask that is 1 px short shows up here
        green_body_on_cut=int((body & cut & greenish(frame[..., :3])).sum()),
    )


def scale_glow(glow, frame, ground):
    """Night glow that lay on the slab goes with it; colour untouched."""
    a = frame[..., 3].astype(np.float32)
    keep = np.where(ground > 0, (a - ground) / np.maximum(a, 1), 1.0)
    out = glow.copy()
    out[..., 3] = np.round(glow[..., 3] * keep).astype(np.uint8)
    return out


def refuse_assets(out):
    real = os.path.realpath(out)
    if real == ASSETS or real.startswith(ASSETS + os.sep):
        raise ValueError("--out must not be inside app/assets")


def mask_for(mask, i):
    """-> (path, own) where own means the mask was made for this frame."""
    if os.path.isfile(mask):
        return mask, False
    own = os.path.join(mask, f"mask_{i:02d}.png")
    if os.path.exists(own):
        return own, True
    one = os.path.join(mask, "mask.png")
    if os.path.exists(one):
        return one, False
    raise FileNotFoundError(f"no mask_{i:02d}.png or mask.png in {mask}")


def process(building, mask, out, kind="ground", feather=MAX_FEATHER, shadow=True, dry=False):
    refuse_assets(out)
    if os.path.realpath(out) == os.path.realpath(building):
        raise ValueError("--out must not be the source folder")
    frames = sorted(glob.glob(os.path.join(building, "base_*.webp")) + glob.glob(os.path.join(building, "base_*.png")))
    if not frames:
        raise FileNotFoundError(f"no base_*.webp in {building}")
    foot_min_y = None
    meta = os.path.join(building, "meta.json")
    if os.path.exists(meta):
        with open(meta) as f:
            m = json.load(f)
        if "anchor_px" in m and "tile_h_px" in m:
            foot_min_y = m["anchor_px"][1] - 0.35 * m["tile_h_px"]
    if not dry:
        os.makedirs(out, exist_ok=True)
    rows, first, shared = [], None, None
    for path in frames:
        name = os.path.basename(path)
        i = int(os.path.splitext(name)[0].split("_")[1])
        frame = load(path)
        mpath, own = mask_for(mask, i)
        if own:
            ground = ground_from(coverage(mpath), kind, frame)
        else:
            # one mask for all frames, turned into ground once: moving smoke is not in a keep mask
            if shared is None:
                first = load(frames[0])
                shared = ground_from(coverage(mpath), kind, first)
            ground = np.minimum(shared, frame[..., 3])
        check_orientation(frame, ground)
        result, parts = split(frame, ground, feather, foot_min_y, shadow)
        if not dry:
            save(result, os.path.join(out, name))
            result = load(os.path.join(out, name))
        row = dict(frame=name, **measure(frame, result, parts))
        if not own and first is not None:
            # something that moves in front of the slab needs a mask of its own frame
            moved = (np.abs(frame.astype(np.int16) - first).max(-1) > 48) & (ground > 128)
            row["moving_over_ground"] = int(moved.sum())
        rows.append(row)
        glow = os.path.join(building, "emit_" + name.split("_", 1)[1])
        if os.path.exists(glow) and not dry:
            save(scale_glow(load(glow), frame, ground), os.path.join(out, os.path.basename(glow)))
    total = {k: sum(r.get(k, 0) for r in rows) for k in rows[0] if k != "frame"}
    total.setdefault("moving_over_ground", 0)
    ok = not (total["body_rgb_changed"] or total["body_alpha_changed"] or total["green_fringe"])
    report = dict(building=os.path.basename(os.path.normpath(building)), ok=ok, dry_run=dry, total=total, frames=rows)
    if not dry:
        with open(os.path.join(out, "report.json"), "w") as f:
            json.dump(report, f, indent=1)
    return report


def line(r):
    t = r["total"]
    return (f"{'OK  ' if r['ok'] else 'FAIL'} {r['building']}: frames {len(r['frames'])}, body changed rgb {t['body_rgb_changed']} "
            f"alpha {t['body_alpha_changed']}, removed {t['removed_pixels']}, green fringe {t['green_fringe']}, "
            f"check by eye: green on cut {t['green_body_on_cut']}, moving over ground {t['moving_over_ground']}")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="what", required=True)
    one, batch = sub.add_parser("one"), sub.add_parser("batch")
    one.add_argument("--building", required=True)
    one.add_argument("--mask", required=True)
    batch.add_argument("--buildings", required=True)
    batch.add_argument("--masks", required=True)
    batch.add_argument("--ids", help="comma separated; default: every folder in --masks")
    for p in (one, batch):
        p.add_argument("--out", required=True)
        p.add_argument("--mask-kind", choices=("ground", "keep"), default="ground")
        p.add_argument("--feather", type=int, choices=range(MAX_FEATHER + 1), default=MAX_FEATHER)
        p.add_argument("--no-shadow", action="store_true")
        p.add_argument("--dry-run", action="store_true")
    a = ap.parse_args(argv)
    if a.what == "one":
        jobs = [(a.building, a.mask, a.out)]
    else:
        ids = a.ids.split(",") if a.ids else sorted(d for d in os.listdir(a.masks) if os.path.isdir(os.path.join(a.masks, d)))
        jobs = [(os.path.join(a.buildings, i), os.path.join(a.masks, i), os.path.join(a.out, i)) for i in ids]
    if not jobs:
        print("nothing to do")
        return 1
    failed = 0
    for building, mask, out in jobs:
        try:
            r = process(building, mask, out, a.mask_kind, a.feather, not a.no_shadow, a.dry_run)
            print(line(r))
            failed += not r["ok"]
        except (OSError, ValueError) as e:
            print(f"FAIL {os.path.basename(os.path.normpath(building))}: {e}")
            failed += 1
    print(f"{len(jobs) - failed} ok, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
