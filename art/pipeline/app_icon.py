"""Launcher icons of LUMI: Fiona in front of a lavender sky.

    python app_icon.py [portrait.png] [--app <folder of the Flutter app>]

portrait: transparent picture of Fiona at the angle of her owner's drawing
(default: the finished close-up of the app, else the 900 px comparison render).
Writes art/renders/app_icon.png, the Android launcher (old and adaptive), the
web app icons and, when the folder exists, the iPhone icon set.
"""
import argparse
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.environ.get("LUMI_RAW", os.path.abspath(os.path.join(ROOT, "..", "lumi_raw")))


def portrait(path=None):
    """The whole picture and the square around her head."""
    for p in (path, os.path.join(RAW, "creatures", "fiona", "card_src.png"), os.path.join(RAW, "fit", "fiona_final.png")):
        if p and os.path.exists(p):
            break
    im = Image.open(p).convert("RGBA")
    a = np.asarray(im)[..., 3]
    ys, xs = np.nonzero(a > 128)
    x0, x1, y0 = xs.min(), xs.max(), ys.min()
    h = ys.max() - y0
    # the head: columns that are filled above the tail
    top = a[y0:y0 + int(h * 0.36)] > 128
    cx = np.nonzero(top.any(0))[0]
    mid = (cx.min() + cx.max()) / 2
    side = max((cx.max() - cx.min()) * 1.12, h * 0.60)
    box = (int(mid - side / 2), int(y0 - side * 0.05), int(mid + side / 2), int(y0 - side * 0.05 + side))
    print("portrait", os.path.relpath(p, ROOT), im.size, "box", box)
    return im, box


def sky(n):
    y, x = np.mgrid[0:n, 0:n] / n
    a, b, c = (np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float) for h in ("#F6E9FB", "#D3C2F5", "#B9A3EA"))
    t = np.clip((y * 0.8 + x * 0.2), 0, 1)[..., None]
    col = np.where(t < 0.5, a + (b - a) * t * 2, b + (c - b) * (t - 0.5) * 2)
    r = np.hypot(x - 0.5, y - 0.46)[..., None]
    col = col + (np.array([255, 246, 226]) - col) * np.clip(1 - r / 0.46, 0, 1) ** 1.6 * 0.75        # warm light behind the head
    im = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(im)
    for sx, sy, s in ((0.16, 0.20, 0.030), (0.85, 0.16, 0.024), (0.90, 0.52, 0.016), (0.10, 0.55, 0.018), (0.72, 0.08, 0.012)):
        pts = [((sx + np.cos(k * np.pi / 4 - np.pi / 2) * s * (1 if k % 2 == 0 else 0.32)) * n, (sy + np.sin(k * np.pi / 4 - np.pi / 2) * s * (1 if k % 2 == 0 else 0.32)) * n) for k in range(8)]
        d.polygon(pts, fill=(255, 250, 230, 235))
    return im


def stand(face, n, size, bottom):
    """Transparent n x n picture: the square round the head is `size` wide and ends at
    `bottom` (both 0-1). Tail and shoulders run on to the edge of the icon."""
    im, (x0, y0, x1, y1) = face
    k = n * size / (x1 - x0)
    f = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    at = (round(n / 2 - (x0 + x1) / 2 * k), round(n * bottom - y1 * k))
    big = Image.new("RGBA", (n * 3, n * 3), (0, 0, 0, 0))
    big.alpha_composite(f, (at[0] + n, at[1] + n))
    glow = Image.new("RGBA", big.size, (92, 66, 128, 0))
    glow.putalpha(big.getchannel("A").point(lambda v: v * 9 // 25).filter(ImageFilter.GaussianBlur(n * 0.02)))
    glow.alpha_composite(big)
    return glow.crop((n, n, 2 * n, 2 * n))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("portrait", nargs="?")
    ap.add_argument("--app", default=os.path.join(ROOT, "app"))
    ap.add_argument("--preview")
    a = ap.parse_args()
    N = 1024
    face = portrait(a.portrait)
    full = sky(N)
    full.alpha_composite(stand(face, N, 0.95, 1.03))
    safe = sky(N)                                                   # maskable: the outer tenth may be cut away
    safe.alpha_composite(stand(face, N, 0.80, 1.03))
    if a.preview:
        r = Image.new("L", (N, N), 0)
        ImageDraw.Draw(r).rounded_rectangle((0, 0, N - 1, N - 1), 225, fill=255)
        c = Image.new("L", (N, N), 0)
        ImageDraw.Draw(c).ellipse((0, 0, N - 1, N - 1), fill=255)
        o = Image.new("RGB", (1500, 560), "#EDEDED")
        o.paste(full.resize((480, 480)), (20, 40), r.resize((480, 480)))
        o.paste(safe.resize((480, 480)), (510, 40), c.resize((480, 480)))
        for i, n in enumerate((192, 96, 48)):
            o.paste(full.resize((n, n), Image.LANCZOS), (1010 + (0, 210, 320)[i], 60), r.resize((n, n), Image.LANCZOS))
        return o.save(a.preview)
    full.convert("RGB").resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "art", "renders", "app_icon.png"), optimize=True)

    res = os.path.join(a.app, "android", "app", "src", "main", "res")
    round_ = Image.new("L", (N, N), 0)
    ImageDraw.Draw(round_).ellipse((8, 8, N - 9, N - 9), fill=255)
    legacy = full.copy()
    legacy.putalpha(round_)
    fg = stand(face, N, 0.66, 0.90)                                  # adaptive: only the middle two thirds are certain
    for d, n in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        legacy.resize((n, n), Image.LANCZOS).save(os.path.join(res, f"mipmap-{d}", "ic_launcher.png"), optimize=True)
        k = n * 108 // 48
        fg.resize((k, k), Image.LANCZOS).save(os.path.join(res, f"mipmap-{d}", "ic_launcher_foreground.png"), optimize=True)

    web = os.path.join(a.app, "web")
    if os.path.isdir(web):
        os.makedirs(os.path.join(web, "icons"), exist_ok=True)
        for n in (192, 512):
            full.convert("RGB").resize((n, n), Image.LANCZOS).save(os.path.join(web, "icons", f"Icon-{n}.png"), optimize=True)
            safe.convert("RGB").resize((n, n), Image.LANCZOS).save(os.path.join(web, "icons", f"Icon-maskable-{n}.png"), optimize=True)
        full.convert("RGB").resize((180, 180), Image.LANCZOS).save(os.path.join(web, "icons", "apple-touch-icon.png"), optimize=True)
        full.convert("RGB").resize((48, 48), Image.LANCZOS).save(os.path.join(web, "favicon.png"), optimize=True)
    ios = os.path.join(a.app, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    if os.path.isdir(ios):
        for e in json.load(open(os.path.join(ios, "Contents.json")))["images"]:
            if "filename" in e:
                n = round(float(e["size"].split("x")[0]) * int(e.get("scale", "1x")[0]))
                full.convert("RGB").resize((n, n), Image.LANCZOS).save(os.path.join(ios, e["filename"]), optimize=True)
    print("icons written")


if __name__ == "__main__":
    main()
