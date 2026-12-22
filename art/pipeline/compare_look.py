"""Before/after gate for the look-v2 creatures.

    python compare_look.py luna <raw_dir> [--ref file --out private.png]

Writes art/archive/creatures_v1/renders/_compare_before_after.png: v1.2.0 left, v2 right, same scale,
on daylight, at night (with the emit layer, same maths as
day_night_emissive.frag), as a 48 px avatar and as a black silhouette, plus the
16-frame idle strip. --ref adds the owner's reference picture and is only for
private review: never commit that output.
"""
import argparse
import json
import os
import subprocess
import sys
import io

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
INK = (58, 43, 63)
NIGHT = (0.44, 0.47, 0.72, 0.78)          # DayPhase.night in island_game.dart
f_ = lambda s: ImageFont.truetype(FONT, s)


def dilate_rgb(im, it=6):
    """Push colour outwards under transparent pixels: no dark fringe when the
    sprite is scaled."""
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    rgb, al = a[..., :3].copy(), a[..., 3]
    known = al > 24
    for _ in range(it):
        acc, cnt = np.zeros_like(rgb), np.zeros(al.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            k = np.roll(known, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * k[..., None]
            cnt += k
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known |= new
    return Image.fromarray(np.dstack([rgb, al]).clip(0, 255).astype(np.uint8), "RGBA")


def trim_scale(im, height):
    bb = im.getchannel("A").point(lambda v: 255 if v > 90 else 0).getbbox()
    k = height / (bb[3] - bb[1])
    pad = int((bb[3] - bb[1]) * 0.12)
    box = (bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad)
    im = im.crop(box)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS), box, k


def night(im, emit, glow=0.55):
    b = np.asarray(im).astype(np.float32) / 255
    rgb = b[..., :3] * b[..., 3:]
    lum = (rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32))[..., None]
    rgb = (lum + (rgb - lum) * NIGHT[3]) * np.array(NIGHT[:3], np.float32)
    al = b[..., 3]
    if emit is not None:
        e = np.asarray(emit).astype(np.float32) / 255
        rgb = rgb + e[..., :3] * e[..., 3:] * glow
    return rgb.clip(0, 1), al


def over(bg, rgb_pm, al):
    b = np.asarray(bg).astype(np.float32) / 255
    return Image.fromarray(((b * (1 - al[..., None]) + rgb_pm).clip(0, 1) * 255).astype(np.uint8))


def grad(w, h, a, b):
    t = np.linspace(0, 1, h)[:, None, None]
    return Image.fromarray(np.broadcast_to((np.array(a) * (1 - t) + np.array(b) * t), (h, w, 3)).astype(np.uint8))


def old_image(c):
    """The v1.2.0 three-quarter render, from git so it survives re-exports."""
    r = subprocess.run(["git", "-C", ROOT, "show", f"829affb:art/renders/{c}/turnaround/{c}_three_quarter.png"],
                       capture_output=True)
    if r.returncode == 0 and r.stdout:
        return Image.open(io.BytesIO(r.stdout)).convert("RGBA")
    return Image.open(os.path.join(ROOT, "art", "archive", "creatures_v1", "renders", c, "turnaround", f"{c}_three_quarter.png")).convert("RGBA")


def no_shadow(im):
    a = np.asarray(im).copy()
    a[..., 3][(a[..., :3].max(-1) < 40) & (a[..., 3] < 235)] = 0
    return Image.fromarray(a)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("creature"); ap.add_argument("raw"); ap.add_argument("--ref"); ap.add_argument("--ref-box")
    ap.add_argument("--out", default=os.path.join(ROOT, "art", "archive", "creatures_v1", "renders", "_compare_before_after.png"))
    a = ap.parse_args()
    c = a.creature
    new = dilate_rgb(Image.open(os.path.join(a.raw, "turn_three_quarter.png")))
    ep = os.path.join(a.raw, "emit_turn_three_quarter.png")
    em = Image.open(ep).convert("RGBA") if os.path.exists(ep) else None
    H = 560
    pair = []
    for im, e in ((no_shadow(old_image(c)), None), (new, em)):
        s, box, k = trim_scale(im, H)
        ee = e.crop(box).resize(s.size, Image.LANCZOS) if e is not None else None
        pair.append((s, ee))
    PW, PH, M = 760, 700, 30
    W, Hh = M * 3 + PW * 2, 1000
    rows = []

    def panel(bg_fn, draw_fn, title, h=PH, dark=False):
        row = Image.new("RGB", (W, h + 64), (255, 250, 245))
        d = ImageDraw.Draw(row)
        for i, (s, e) in enumerate(pair):
            bg = bg_fn(PW, h)
            layer = Image.new("RGBA", (PW, h), (0, 0, 0, 0))
            el = Image.new("RGBA", (PW, h), (0, 0, 0, 0))
            xy = ((PW - s.width) // 2, (h - s.height) // 2)
            layer.paste(s, xy)
            if e is not None:
                el.paste(e, xy)
            out = draw_fn(bg, layer, el if e is not None else None)
            row.paste(out, (M + i * (PW + M), 50))
        d.text((M, 8), title, font=f_(28), fill=INK)
        rows.append(row)

    def day(bg, l, e):
        b = np.asarray(l).astype(np.float32) / 255
        return over(bg, b[..., :3] * b[..., 3:], b[..., 3])
    panel(lambda w, h: grad(w, h, (226, 214, 246), (255, 244, 232)), day, "亮光背景")
    panel(lambda w, h: grad(w, h, (22, 20, 56), (52, 44, 96)), lambda bg, l, e: over(bg, *night(l, e)),
          "夜景：App 夜間色調 + 發光層（舊版沒有發光層）")
    panel(lambda w, h: grad(w, h, (255, 255, 255), (255, 255, 255)),
          lambda bg, l, e: over(bg, np.zeros((*l.size[::-1], 3), np.float32), np.asarray(l)[..., 3] / 255.0), "純黑剪影")

    # 48 px test, real size and enlarged
    row = Image.new("RGB", (W, 300), (255, 250, 245))
    d = ImageDraw.Draw(row)
    d.text((M, 8), "48px 頭像：左為實際大小，右為放大 4 倍", font=f_(28), fill=INK)
    for i, (s, _) in enumerate(pair):
        q = Image.new("RGBA", (max(s.size),) * 2, (0, 0, 0, 0))
        q.paste(s, ((q.width - s.width) // 2, (q.height - s.height) // 2))
        t = Image.new("RGBA", (48, 48), (217, 201, 242, 255))
        t.alpha_composite(q.resize((48, 48), Image.LANCZOS))
        x = M + i * (PW + M)
        row.paste(t.convert("RGB"), (x + 150, 140))
        row.paste(t.convert("RGB").resize((224, 224), Image.LANCZOS), (x + 300, 60))
    rows.append(row)

    fr = [os.path.join(a.raw, f"anim_idle_{i:02d}.png") for i in range(16)]
    if all(map(os.path.exists, fr)):
        row = Image.new("RGB", (W, 470), (255, 250, 245))
        d = ImageDraw.Draw(row)
        d.text((M, 8), "新版待機 16 格循環（毛尖、手與尾毛延遲 1–2 格跟上身體）", font=f_(28), fill=INK)
        cw = (W - 2 * M) // 8
        for i, p in enumerate(fr):
            im = dilate_rgb(Image.open(p)).resize((cw, cw), Image.LANCZOS)
            row.paste(im, (M + i % 8 * cw, 56 + i // 8 * (cw + 6)), im)
        rows.append(row)

    head = Image.new("RGB", (W, 110), (255, 250, 245))
    d = ImageDraw.Draw(head)
    d.text((M, 14), f"LUMI {c.capitalize()}　修改前後比對", font=f_(38), fill=INK)
    d.text((M, 70), "舊版 v1.2.0", font=f_(26), fill=(140, 110, 150))
    d.text((M * 2 + PW, 70), "新版（依參考圖重建）", font=f_(26), fill=(140, 110, 150))
    rows.insert(0, head)
    if a.ref:
        ref = Image.open(a.ref).convert("RGB")
        if a.ref_box:
            ref = ref.crop(tuple(map(int, a.ref_box.split(","))))
        s = pair[1][0]
        row = Image.new("RGB", (W, PW + 64), (255, 250, 245))
        ImageDraw.Draw(row).text((M, 8), "左：你的參考圖　右：新版 3D 模型", font=f_(28), fill=INK)
        row.paste(ref.resize((PW, PW), Image.LANCZOS), (M, 50))
        avg = tuple(int(v) for v in np.asarray(ref)[:40].reshape(-1, 3).mean(0))
        bg = Image.new("RGBA", (PW, PW), avg + (255,))
        k = min(PW * 0.98 / s.width, PW * 0.98 / s.height)
        t = s.resize((int(s.width * k), int(s.height * k)), Image.LANCZOS)
        bg.alpha_composite(t, ((PW - t.width) // 2, (PW - t.height) // 2))
        row.paste(bg.convert("RGB"), (M * 2 + PW, 50))
        rows.insert(1, row)
    sheet = Image.new("RGB", (W, sum(r.height for r in rows) + 20), (255, 250, 245))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y)); y += r.height
    sheet.save(a.out, optimize=True)
    print(a.out, sheet.size)


if __name__ == "__main__":
    main()
