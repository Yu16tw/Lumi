"""QC + previews for creature island move loops (walk/float x4 + interact).

  python3 art/pipeline/qc_moves.py puff [stella ...]

Checks per clip: frame count 8-12, loop seam (last->first diff is no larger
than the typical step), alpha present, no dark/white fringe on the matte edge,
and that the four directions really differ (not one clip copied four times).
Writes art/archive/creatures_v1/renders/<id>/moves/{sheet.png, preview.gif, preview.webp, qc.json}.
"""
import json, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BG = (255, 244, 232)


def load(d, clip, n):
    return [np.asarray(Image.open(f"{d}/{clip}_{i:02d}.webp").convert("RGBA")).astype(np.float32) / 255
            for i in range(n)]


def diff(a, b):
    return float(np.abs(a - b).mean())


def fringe(f):
    a = f[..., 3]
    edge = (a > 0.08) & (a < 0.6)
    if edge.sum() < 20:
        return 0.0, 0.0
    rgb = f[..., :3][edge]
    lum = rgb.mean(1)
    return float((lum < 0.12).mean()), float((lum > 0.985).mean())


def qc(cid):
    d = f"{ROOT}/app/assets/creatures/{cid}/island"
    meta = json.load(open(f"{d}/island.json"))
    out = f"{ROOT}/art/archive/creatures_v1/renders/{cid}/moves"
    os.makedirs(out, exist_ok=True)
    rep = {"creature": cid, "mode": meta["mode"], "clips": {}, "pass": True}
    clips = {}
    for clip, cm in meta["clips"].items():
        n = cm["frames"]
        fr = load(d, clip, n)
        clips[clip] = fr
        steps = [diff(fr[i], fr[i + 1]) for i in range(n - 1)]
        seam = diff(fr[-1], fr[0])
        dark, white = zip(*[fringe(f) for f in fr])
        cover = float(np.mean([(f[..., 3] > 0.5).mean() for f in fr]))
        corner = float(max(f[:4, :4, 3].max() for f in fr))
        ok = (8 <= n <= 12 and seam <= max(steps) * 1.25 and max(dark) < 0.05 and max(white) < 0.05
              and cover > 0.03 and corner < 0.01)
        rep["clips"][clip] = dict(frames=n, step_mean=round(float(np.mean(steps)), 4),
                                  step_max=round(max(steps), 4), seam=round(seam, 4),
                                  dark_fringe=round(max(dark), 4), white_fringe=round(max(white), 4),
                                  alpha_cover=round(cover, 4), ok=bool(ok))
        rep["pass"] &= bool(ok)
    dirs = [c for c in clips if c != "interact"]
    pair = min(diff(clips[a][0], clips[b][0]) for i, a in enumerate(dirs) for b in dirs[i + 1:])
    rep["min_direction_difference"] = round(pair, 4)
    rep["pass"] &= pair > 0.005

    # previews: 5 clips side by side on the cream background
    order = [c for c in ["walk_fl", "walk_fr", "walk_bl", "walk_br", "float_fl", "float_fr",
                         "float_bl", "float_br", "interact"] if c in clips]
    n = max(len(clips[c]) for c in order)
    res = clips[order[0]][0].shape[0]
    s = 256
    frames = []
    for i in range(n):
        canvas = Image.new("RGB", (s * len(order), s), BG)
        for k, c in enumerate(order):
            f = clips[c][i % len(clips[c])]
            im = Image.fromarray((f * 255).astype(np.uint8), "RGBA").resize((s, s), Image.LANCZOS)
            canvas.paste(im, (k * s, 0), im)
        frames.append(canvas)
    ms = int(1000 / meta["fps"])
    frames[0].save(f"{out}/preview.gif", save_all=True, append_images=frames[1:], duration=ms, loop=0)
    frames[0].save(f"{out}/preview.webp", save_all=True, append_images=frames[1:], duration=ms, loop=0,
                   quality=90)
    sheet = Image.new("RGB", (160 * n, 160 * len(order)), BG)
    for r, c in enumerate(order):
        for i, f in enumerate(clips[c]):
            im = Image.fromarray((f * 255).astype(np.uint8), "RGBA").resize((160, 160), Image.LANCZOS)
            sheet.paste(im, (i * 160, r * 160), im)
    sheet.save(f"{out}/sheet.png")
    json.dump(rep, open(f"{out}/qc.json", "w"), indent=1, ensure_ascii=False)
    print(json.dumps(rep, ensure_ascii=False))
    return rep["pass"]


if __name__ == "__main__":
    bad = [c for c in sys.argv[1:] if not qc(c)]
    print("FAIL" if bad else "PASS", bad)
    sys.exit(1 if bad else 0)
