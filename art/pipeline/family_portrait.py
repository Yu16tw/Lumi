"""Family portrait of the ten friends in one picture (2560 x 1440).

python3 family_portrait.py [out.png]
Uses the formal pose_idle render of each friend; as long as that does not exist, the
comparison render of the reference fit is used and the title says "preview".
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from friend_sheet import FONT, NAMES

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RAW, FIT = "/home/user/lumi_raw/creatures", "/home/user/lumi_raw/fit"
# back row, front row: (id, height as a part of the picture)
ROWS = [(0.545, [("noah", .44), ("lumia", .37), ("yulian", .41), ("vera", .38), ("nimo", .36)]),
        (0.915, [("puffy", .41), ("fiona", .43), ("doris", .42), ("chichiro", .40), ("milulu", .42)])]


def picture(c):
    for formal, p in ((True, f"{RAW}/{c}/card_src.png"), (True, f"{RAW}/{c}/pose_idle.png"), (False, f"{FIT}/{c}_final.png")):
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA")
            return im.crop(im.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()), formal
    return None, False


def main(out=None):
    W, H = 2560, 1440
    y = np.linspace(0, 1, H)[:, None, None]
    top, mid, low = (np.array(q, float) for q in ((217, 201, 242), (244, 215, 229), (255, 244, 232)))      # Lavender, Pink, Cream
    g = np.where(y < 0.5, top + (mid - top) * y * 2, mid + (low - mid) * (y * 2 - 1))
    bg = Image.fromarray(np.broadcast_to(g, (H, W, 3)).astype(np.uint8)).convert("RGBA")
    fog = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(fog)
    for x, yy, r, a in ((300, 930, 420, 120), (900, 900, 520, 110), (1600, 910, 560, 110), (2250, 930, 430, 120), (1280, 1400, 1500, 130)):
        d.ellipse((x - r, yy - r * 0.32, x + r, yy + r * 0.32), fill=(255, 251, 245, a))
    bg.alpha_composite(fog.filter(ImageFilter.GaussianBlur(46)))
    f = lambda s: ImageFont.truetype(FONT, s)
    d, ok, missing = ImageDraw.Draw(bg), True, []
    for base, row in ROWS:
        for i, (c, h) in enumerate(row):
            im, formal = picture(c)
            ok &= formal
            if im is None:
                missing.append(c)
                continue
            s = min(h * H / im.height, 0.196 * W / im.width)
            im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
            x, yb = int(W * (0.5 + (i - 2) * 0.194)), int(base * H)
            sh = Image.new("RGBA", (W, H))
            ImageDraw.Draw(sh).ellipse((x - im.width * 0.36, yb - 20, x + im.width * 0.36, yb + 22), fill=(120, 90, 130, 105))
            bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(16)))
            bg.alpha_composite(im, (x - im.width // 2, yb - im.height))
            t = NAMES[c]
            d.text((x - d.textlength(t, font=f(30)) / 2, yb + 26), t, font=f(30), fill=(94, 70, 104))
    t = "雲上的十位朋友" + ("" if ok else "（預覽）")
    d.text(((W - d.textlength(t, font=f(56))) / 2, 24), t, font=f(56), fill=(94, 70, 104))
    p = out or os.path.join(ROOT, "art", "sheets", "friends10", "family.png" if ok else "family_preview.png")
    bg.convert("RGB").save(p, optimize=True)
    print("->", os.path.relpath(p, ROOT), "missing:", missing or "none")


if __name__ == "__main__":
    main(*sys.argv[1:2])
