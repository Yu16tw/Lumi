"""Pictures of the ten workshop items for the app.

    python render_items.py [id,id|all] [--look] [--overview]

Island camera angle, sky, sun and Khronos PBR Neutral of the buildings, Cycles
160 samples + OpenImageDenoise at 512 px, scaled to 256 x 256 px. Glowing parts
get a soft warm halo from their own light group. Transparent WebP, quality 95.
"""
import argparse
import json
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import render_buildings as RB  # noqa: E402
from lumi import buildings as K, geo  # noqa: E402
from lumi.items import ITEMS  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "app", "assets", "items")
RAW = os.path.join(os.environ.get("LUMI_RAW", os.path.join(ROOT, "..", "lumi_raw")), "items")
NAMES = dict(cloud_candy="雲朵糖", dew_bouquet="晨露花束", moon_tea="月光茶", wish_cake="星願糕", mist_perfume="霧氣香氛",
             aurora_jelly="極光果凍", starmap_cookie="星圖餅乾", dream_pillow="夢境枕", rainbow_nectar="彩虹蜜露", glass_lantern="琉璃小夜燈")
PX, FILL = 256, 0.84


def frame():
    """Camera of the island, moved and zoomed until the item fills the picture."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in bpy.context.scene.objects:
        if o.type in ("MESH", "CURVE"):
            e = o.evaluated_get(dg)
            me = e.to_mesh()
            co = np.empty(len(me.vertices) * 3)
            me.vertices.foreach_get("co", co)
            mw = np.array(o.matrix_world)
            pts.append(co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3])
            e.to_mesh_clear()
    P = np.concatenate(pts)
    cam, _ = K.iso_camera(1, PX)
    R = np.array(cam.rotation_euler.to_matrix())
    x, y = P @ R[:, 0], P @ R[:, 1]
    cd = cam.data
    cd.ortho_scale = max(np.ptp(x), np.ptp(y)) / FILL
    cd.shift_x = cd.shift_y = 0
    mid = R[:, 0] * (x.max() + x.min()) / 2 + R[:, 1] * (y.max() + y.min()) / 2
    cam.location = Vector(mid) + K.iso_direction() * 40
    return cam


def halo(glow, res):
    """Soft bloom of the emissive light group: (rgb, alpha), straight alpha."""
    from scipy.ndimage import gaussian_filter
    g = np.minimum(np.maximum(glow, 0), 4.0)
    b = sum(w * np.stack([gaussian_filter(g[..., i], res * s) for i in range(3)], -1) for w, s in ((0.55, 0.018), (0.45, 0.05)))
    v = RB.srgb(np.minimum(b, 1))
    e = np.minimum(np.arange(res), np.arange(res)[::-1]) / (0.09 * res)          # gone before the edge of the picture
    e = np.clip(e, 0, 1) ** 2 * (3 - 2 * np.clip(e, 0, 1))
    a = np.clip(v.max(-1), 0, 1) * 0.62 * e[None] * e[:, None]
    return v / np.maximum(v.max(-1, keepdims=True), 1e-4), np.where(a < 0.012, 0, a)


def render(iid, look=False, halo_only=False):
    """halo_only: keeps the finished 160-sample picture and only renders its glow again
    (the halo is blurred, so a few samples are plenty)."""
    import cv2
    from PIL import Image
    t = time.time()
    res, spp = (256, 32) if look else (512, 24 if halo_only else 160)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K.reset()
    K.setup_render(res, spp)
    K.lights()
    ITEMS[iid]()
    root = K.pivot("Item")
    bpy.context.view_layer.update()
    for o in list(bpy.context.scene.objects):
        if o is not root and o.parent is None and o.type in ("MESH", "CURVE", "EMPTY"):
            o.matrix_world = Matrix.Rotation(math.radians(45), 4, "Z") @ o.matrix_world
    frame()
    os.makedirs(RAW, exist_ok=True)
    scn = bpy.context.scene
    fo = RB.emit_output(scn)
    png = os.path.join(RAW, f"{iid}.png")
    scn.render.filepath = png if not halo_only else os.path.join(RAW, "_halo.png")
    fo.directory, fo.file_name = RAW + os.sep, f"{iid}_"
    bpy.ops.render.render(write_still=True)
    base = RB.load_rgba(png)
    exr = os.path.join(RAW, f"{iid}_glow.exr")
    col, ha = halo(RB.read_exr_rgb(exr), res)
    a, ha = base[..., 3:], ha[..., None]
    out_a = a + ha * (1 - a)
    pre = np.concatenate([base[..., :3] * a + col * ha * (1 - a), out_a], -1).astype(np.float32)      # premultiplied floats: no dark fringe
    if res != PX:
        pre = np.clip(cv2.resize(pre, (PX, PX), interpolation=cv2.INTER_AREA), 0, 1)
    q = np.concatenate([np.clip(pre[..., :3] / np.maximum(pre[..., 3:], 1e-4), 0, 1), pre[..., 3:]], -1)
    folder = os.path.join(RAW, "look") if look else OUT
    os.makedirs(folder, exist_ok=True)
    p = os.path.join(folder, f"{iid}.webp")
    Image.fromarray((q * 255 + 0.5).astype(np.uint8), "RGBA").save(p, "WEBP", quality=95, method=6, alpha_quality=100)
    al = q[..., 3]
    rep = dict(px=PX, samples=160 if halo_only else spp, seconds=round(time.time() - t, 1), kb=round(os.path.getsize(p) / 1024, 1), cover=round(float((al > 0.5).mean()), 3),
               corners_clear=bool(max(al[0, 0], al[0, -1], al[-1, 0], al[-1, -1]) == 0),
               inside=bool(max((al[0] > 0.5).any(), (al[-1] > 0.5).any(), (al[:, 0] > 0.5).any(), (al[:, -1] > 0.5).any()) == 0))
    print(f"[{iid}] {rep}", flush=True)
    return rep


def overview(folder=OUT, path=os.path.join(ROOT, "art", "renders", "items_overview.png")):
    from PIL import Image, ImageDraw, ImageFont
    F = lambda n: ImageFont.truetype("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc", n)
    W, H, R = 300, 340, 2
    im = Image.new("RGB", (W * 5 + 40, (H * 2 + 40) * R + 60), "#FFF6EC")
    d = ImageDraw.Draw(im)
    d.text((28, 16), "魔法工坊：十種合成物（Cycles，與建築同一套鏡頭與燈光）", font=F(26), fill="#5B4560")
    for r, (bg, fg, note) in enumerate((("#EAF3E4", "#5B4560", "白天"), ("#2E2A55", "#F6EBD8", "夜晚"))):
        y0 = 64 + r * (H * 2 + 40)
        d.rounded_rectangle((16, y0, W * 5 + 24, y0 + H * 2 + 20), 28, fill=bg)
        for i, k in enumerate(NAMES):
            x, y = 20 + (i % 5) * W, y0 + 14 + (i // 5) * H
            p = Image.open(os.path.join(folder, k + ".webp")).convert("RGBA")
            im.paste(p, (x + (W - PX) // 2, y), p)
            t = NAMES[k]
            d.text((x + W / 2 - d.textlength(t, font=F(22)) / 2, y + PX + 12), t, font=F(22), fill=fg)
        d.text((W * 5 - 40, y0 + 8), note, font=F(20), fill=fg)
    im.save(path, optimize=True)
    print("overview", path, im.size)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="?", default="all")
    ap.add_argument("--look", action="store_true", help="quick design check")
    ap.add_argument("--halo", action="store_true", help="only the glow again, the picture itself is kept")
    ap.add_argument("--overview", action="store_true", help="only the overview sheet")
    a = ap.parse_args()
    ids = list(NAMES) if a.ids == "all" else a.ids.split(",")
    rep = {}
    if not a.overview:
        for i in ids:
            rep[i] = render(i, a.look, a.halo)
        if not a.look:
            p = os.path.join(ROOT, "art", "renders", "items_qc.json")
            old = json.load(open(p)) if os.path.exists(p) else {}
            json.dump({**old, **rep}, open(p, "w"), indent=1)
    if a.look:
        overview(os.path.join(RAW, "look"), os.path.join(RAW, "look", "sheet.png"))
    elif all(os.path.exists(os.path.join(OUT, k + ".webp")) for k in NAMES):
        overview()


if __name__ == "__main__":
    main()
