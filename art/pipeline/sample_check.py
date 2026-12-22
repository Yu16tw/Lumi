"""Is it worth rendering the friends with 256 samples? The same pictures with the samples
of the playable set and with 256, at the sizes a phone shows, plus the time they took.

    python sample_check.py <folder with s32/ s48/ s256/> <log of the renders> <out.png>
"""
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
F = lambda s: ImageFont.truetype(FONT, s)
INK, SOFT, BG, MEADOW = (74, 56, 80), (122, 104, 130), (255, 248, 240), (196, 222, 178)
ROWS = [("lumia", "island_walk_fl_00", "s32", "空島走路・露米婭"), ("lumia", "turn_three_quarter", "s48", "圖鑑立繪・露米婭"),
        ("noah", "turn_three_quarter", "s48", "圖鑑立繪・諾亞"), ("lumia", "expr_default", "s48", "表情特寫・露米婭")]
SIZES = (64, 120, 160)


def lab(rgb):
    c = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4) @ np.array(
        [[0.4124, 0.2126, 0.0193], [0.3576, 0.7152, 0.1192], [0.1805, 0.0722, 0.9505]]) / np.array([0.9505, 1.0, 1.089])
    f = np.where(c > 0.008856, np.cbrt(c), 7.787 * c + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def on(im, px):
    """Friend on meadow green, scaled as the app does it."""
    bg = Image.new("RGBA", (px, px), MEADOW + (255,))
    bg.alpha_composite(im.convert("RGBa").resize((px, px), Image.LANCZOS).convert("RGBA"))
    return bg.convert("RGB")


def diff(a, b, px):
    d = np.linalg.norm(lab(np.asarray(on(a, px)) / 255.0) - lab(np.asarray(on(b, px)) / 255.0), axis=-1)
    m = np.asarray(b.resize((px, px)).getchannel("A")) > 128
    return d[m].mean(), np.percentile(d[m], 99)


def main():
    root, log, out = sys.argv[1:4]
    times, spp = {}, None
    for line in open(log):
        m = re.search(r"^\s*(\w+) (\w+)\.png ([\d.]+)s", line)
        if m:
            times.setdefault((m[1], m[2]), []).append(float(m[3]))
    W, H = 1960, 250 + len(ROWS) * 560
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((40, 28), "低取樣可玩版 與 256 取樣：手機上看得出差別嗎？", font=F(44), fill=INK)
    d.text((40, 92), "每一組左邊是可玩版（空島 32、其他 48 取樣＋AI 降噪），右邊是 256 取樣。上排是 64／120／160 px 原尺寸，", font=F(24), fill=SOFT)
    d.text((40, 126), "下排是同樣大小在 3 倍密度手機螢幕上的實際像素（192／360／480 px）。色差 ΔE 低於約 1 時，並排也幾乎看不出來。", font=F(24), fill=SOFT)
    res = []
    y = 190
    for c, f, low, title in ROWS:
        a, b = (Image.open(f"{root}/{s}/creatures/{c}/{f}.png").convert("RGBA") for s in (low, "s256"))
        d.text((40, y), title, font=F(30), fill=INK)
        x = 40
        for px in SIZES:
            for i, p in enumerate((a, b)):
                im.paste(on(p, px), (x + i * (px + 6), y + 48))
                big = on(p, px * 3).resize((min(px * 3, 300),) * 2, Image.LANCZOS) if px * 3 > 300 else on(p, px * 3)
                im.paste(big, (x + i * (big.width + 6), y + 220))
            m, p99 = diff(a, b, px * 3)
            res.append((title, px, m, p99))
            d.text((x + 2 * px + 24, y + 60), f"{px} px", font=F(26), fill=INK)
            d.text((x + 2 * px + 24, y + 94), f"平均 ΔE {m:.2f}", font=F(22), fill=SOFT)
            x += 2 * min(px * 3, 300) + 40
        y += 560
    im.save(out, optimize=True)
    for r in res:
        print(f"{r[0]} {r[1]}px: mean dE {r[2]:.2f}, 99% {r[3]:.2f}")
    for k, v in times.items():
        print(k, [round(t, 1) for t in v])


if __name__ == "__main__":
    main()
