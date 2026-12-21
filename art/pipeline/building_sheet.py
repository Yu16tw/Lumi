"""Overview of the rendered building set, straight from the app assets.

  python3 art/pipeline/building_sheet.py

Writes to art/renders/buildings/:
  overview_day.png / overview_night.png   10 categories x 10 buildings, frame 0
  overview_loop.webp                      the whole set animating (every loop)
  summary.json                            counts, frames, resolution, sizes, QC
The night tile mirrors app/shaders/day_night_emissive.frag (starry setting).
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSETS = os.path.join(ROOT, "app/assets/world/buildings")
OUT = os.path.join(ROOT, "art/renders/buildings")
CAT = os.path.join(ROOT, "app/assets/world/buildings_catalog.json")
TILE = 168


def rgba(path):
    return np.asarray(Image.open(path).convert("RGBA")).astype(np.float32) / 255


def blur(rgb, radius):
    chans = [np.asarray(Image.fromarray((np.clip(rgb[..., i], 0, 1) * 255).astype(np.uint8))
                        .filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255 for i in range(3)]
    return np.stack(chans, -1)


def night(b, e):
    a = b[..., 3:]
    rgb = b[..., :3] * a * np.array([0.30, 0.32, 0.52])
    if e is None:
        return np.concatenate([rgb, a], -1)
    res = b.shape[0]
    glow = e[..., :3] * e[..., 3:]
    add = glow * 1.25 + blur(glow, res * 0.012) * 0.9 + blur(glow, res * 0.035) * 0.6
    out_a = np.clip(np.maximum(a[..., 0], np.clip(add.max(-1) * 1.2, 0, 1)), 0, 1)[..., None]
    return np.concatenate([rgb + add, out_a], -1)


def on_bg(px, bg):
    rgb, a = px[..., :3], px[..., 3:]
    out = rgb + np.array(bg, np.float32) / 255 * (1 - a)
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGB")


def tile(b, e, is_night):
    if is_night:
        px = night(b, e)  # premultiplied colour
    else:
        px = np.concatenate([b[..., :3] * b[..., 3:], b[..., 3:]], -1)
    bg = (34, 32, 62) if is_night else (255, 244, 232)
    return on_bg(px, bg).resize((TILE, TILE), Image.LANCZOS)


def main():
    cat = json.load(open(CAT))
    qc_path = os.path.join(OUT, "_qc.json")
    qc = json.load(open(qc_path)) if os.path.exists(qc_path) else {}
    cats = [c["id"] if isinstance(c, dict) else c for c in cat["categories"]]
    by_cat = {c: [b for b in cat["buildings"] if b["category"] == c] for c in cats}
    rows = len(cats)
    cols = max(len(v) for v in by_cat.values())
    label_h = 18
    sheets = {k: Image.new("RGB", (cols * TILE, rows * (TILE + label_h)), bg)
              for k, bg in (("day", (255, 244, 232)), ("night", (34, 32, 62)))}
    loop_frames = 16
    loop = [Image.new("RGB", (cols * 112, rows * 112), (255, 244, 232)) for _ in range(loop_frames)]
    summary = {"buildings": 0, "complete": 0, "frames_total": 0, "bytes_total": 0, "by_size": {},
               "by_category": {}, "frame_counts": {}, "qc_pass": 0, "qc_fail": [], "missing": []}
    for r, c in enumerate(cats):
        for k, b in enumerate(by_cat[c]):
            bid = b["id"]
            summary["buildings"] += 1
            folder = os.path.join(ASSETS, bid)
            n = b["frame_count"]
            files = [os.path.join(folder, f"base_{i:02d}.webp") for i in range(n)]
            efiles = [os.path.join(folder, f"emit_{i:02d}.webp") for i in range(n)] if b["has_emissive"] else []
            ok = all(os.path.exists(f) for f in files + efiles) and os.path.exists(os.path.join(folder, "meta.json"))
            x, y = k * TILE, r * (TILE + label_h)
            for key in ("day", "night"):
                dr = ImageDraw.Draw(sheets[key])
                dr.text((x + 4, y + TILE + 3), b["id"], fill=(90, 80, 110) if key == "day" else (200, 196, 230))
            if not ok:
                summary["missing"].append(bid)
                continue
            summary["complete"] += 1
            size = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder))
            summary["bytes_total"] += size
            summary["frames_total"] += n
            s = f'{b["footprint_w"]}x{b["footprint_h"]}'
            d = summary["by_size"].setdefault(s, {"count": 0, "frames": 0, "bytes": 0, "res_px": b["resolution_px"]})
            d["count"] += 1
            d["frames"] += n
            d["bytes"] += size
            summary["by_category"][b["category_zh"]] = summary["by_category"].get(b["category_zh"], 0) + 1
            summary["frame_counts"][str(n)] = summary["frame_counts"].get(str(n), 0) + 1
            q = qc.get(bid)
            if q and q.get("pass"):
                summary["qc_pass"] += 1
            else:
                summary["qc_fail"].append(bid)
            b0 = rgba(files[0])
            e0 = rgba(efiles[0]) if efiles else None
            sheets["day"].paste(tile(b0, e0, False), (x, y))
            sheets["night"].paste(tile(b0, e0, True), (x, y))
            for i in range(loop_frames):
                bi = rgba(files[i % n])
                t = tile(bi, None, False).resize((112, 112), Image.LANCZOS)
                loop[i].paste(t, (k * 112, r * 112))
    os.makedirs(OUT, exist_ok=True)
    sheets["day"].save(os.path.join(OUT, "overview_day.png"))
    sheets["night"].save(os.path.join(OUT, "overview_night.png"))
    loop[0].save(os.path.join(OUT, "overview_loop.webp"), save_all=True, append_images=loop[1:], duration=83,
                 loop=0, quality=80, method=4)
    summary["mb_total"] = round(summary["bytes_total"] / 1e6, 1)
    json.dump(summary, open(os.path.join(OUT, "summary.json"), "w"), indent=1, ensure_ascii=False)
    print(json.dumps({k: v for k, v in summary.items() if k != "missing"}, ensure_ascii=False))
    print("missing:", len(summary["missing"]))


if __name__ == "__main__":
    main()
