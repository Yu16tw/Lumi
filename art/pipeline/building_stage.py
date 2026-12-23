"""Files around a building re-render (look version >= 2). No Blender: numpy + Pillow.

Frames are rendered into a staging folder; app/assets is only touched once the
whole building has passed QC. Still parts reuse frame 0 (plan M4).
"""
import glob
import hashlib
import json
import os
import shutil

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
BLOCK, MAX_DIFF, SHARE = 16, 8, 0.99


def look_of(folder):
    """Look version of the pictures in a folder; 0 when there are none."""
    try:
        with open(os.path.join(folder, "meta.json")) as f:
            return json.load(f).get("look_version", 1)
    except FileNotFoundError:
        return 0


def material_files():
    return sorted(glob.glob(os.path.join(HERE, "lumi", "*.py")))


def stamp(settings, files=None):
    """Changes when the settings, the catalogue entry or the material code change."""
    h = hashlib.sha256(json.dumps(settings, sort_keys=True, default=str).encode())
    for p in material_files() if files is None else files:
        with open(p, "rb") as f:
            h.update(f.read())
    return h.hexdigest()


def prepare(stage, raw, key):
    """Keep half-finished work only if it was made with the same stamp."""
    mark = os.path.join(stage, ".stamp")
    if os.path.exists(mark) and open(mark).read() == key:
        return True
    for d in (stage, raw):
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
    with open(mark, "w") as f:
        f.write(key)
    return False


def premultiplied(a):
    a = a.astype(np.int32)
    return np.concatenate([(a[..., :3] * a[..., 3:] + 127) // 255, a[..., 3:]], -1)


def reuse_static(frames, block=BLOCK, max_diff=MAX_DIFF, share=SHARE):
    """uint8 RGBA frames -> (frames, share of blocks taken from frame 0, masks).
    A block is still when at least `share` of its pixels differ from frame 0 by
    at most `max_diff` (in any channel, as seen: premultiplied)."""
    first = frames[0]
    ref = premultiplied(first)
    h, w = first.shape[:2]
    out, masks = [first], []
    for f in frames[1:]:
        close = (np.abs(premultiplied(f) - ref).max(-1) <= max_diff)
        g, mask = f.copy(), np.zeros((h, w), bool)
        for y in range(0, h, block):
            for x in range(0, w, block):
                s = (slice(y, y + block), slice(x, x + block))
                if close[s].mean() >= share:
                    g[s], mask[s] = first[s], True
        out.append(g)
        masks.append(mask)
    frac = float(np.mean([m.mean() for m in masks])) if masks else 0.0
    return out, frac, masks


def reused_error(paths, masks):
    """Worst mean difference (levels of 255) in reused blocks after encoding."""
    first = premultiplied(np.asarray(Image.open(paths[0]).convert("RGBA")))
    worst = 0.0
    for p, m in zip(paths[1:], masks):
        if m.any():
            d = np.abs(premultiplied(np.asarray(Image.open(p).convert("RGBA"))) - first)
            worst = max(worst, float(d[m].mean()))
    return worst


def frame_names(n, emissive):
    return [f"base_{i:02d}.webp" for i in range(n)] + ([f"emit_{i:02d}.webp" for i in range(n)] if emissive else [])


def recover(final):
    """Finish or undo a swap that was cut off."""
    old, new = final + ".old", final + ".new"
    if not os.path.exists(final) and os.path.exists(old):
        os.rename(old, final)
    for d in (old, new):
        shutil.rmtree(d, ignore_errors=True)


def replace(stage, final, names):
    """Swap the whole building in at once. Every name plus meta.json must be staged."""
    names = list(names) + ["meta.json"]
    missing = [n for n in names if not os.path.exists(os.path.join(stage, n))]
    if missing:
        raise FileNotFoundError(f"staging folder is incomplete: {missing[:4]}")
    recover(final)
    old, new = final + ".old", final + ".new"
    if os.path.exists(final):                       # anything else that lives there stays
        shutil.copytree(final, new, ignore=shutil.ignore_patterns("base_*.webp", "emit_*.webp", "meta.json"))
    else:
        os.makedirs(new)
    for n in names:
        shutil.copy2(os.path.join(stage, n), os.path.join(new, n))
    if os.path.exists(final):
        os.rename(final, old)
    os.rename(new, final)
    shutil.rmtree(old, ignore_errors=True)
