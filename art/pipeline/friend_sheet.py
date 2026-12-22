"""Gate sheet for one of the ten friends: the user's picture next to the 3D
model, turnaround, expressions and a real-size 48 px avatar.

python3 friend_sheet.py shinyinli <raw_dir> [--crop x0,y0,x1,y1]
-> art/renders/friends10/<id>/compare.png
"""
import argparse
import glob
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
NAMES = dict(chumilon="啾米朧 Chumilon", yamboya="漾啵芽 Yamboya", ligudo="栗咕朵 Ligudo", nomotuan="糯墨糰 Nomotuan", shinyinli="杏嚶璃 Shinyinli", umiaran="霧喵嵐 Umiaran",
             aoyurin="嗷芋鈴 Aoyurin", yuemisa="月咪紗 Yuemisa", fuyamien="呼芽綿 Fuyamien", guzuron="咕燭絨 Guzuron")
BG, INK, SOFT = (255, 248, 240), (74, 56, 80), (216, 226, 216)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("id")
    ap.add_argument("raw")
    ap.add_argument("--crop", default="")
    a = ap.parse_args()
    f = lambda s: ImageFont.truetype(FONT, s)
    W = Image.new("RGB", (2000, 1880), BG)
    d = ImageDraw.Draw(W)

    def cell(path, x, y, s, label, bg=SOFT):
        c = Image.new("RGBA", (s, s), bg + (255,))
        if os.path.exists(path):
            c.alpha_composite(Image.open(path).convert("RGBA").resize((s, s), Image.LANCZOS))
        W.paste(c.convert("RGB"), (x, y))
        d.text((x + 4, y + s + 8), label, font=f(26), fill=INK)
    d.text((40, 26), NAMES[a.id], font=f(56), fill=INK)
    ref = Image.open(glob.glob(os.path.join(ROOT, "art", "refs", "friends10", f"*_{a.id}.*"))[0]).convert("RGB")
    if a.crop:
        ref = ref.crop(tuple(int(v) for v in a.crop.split(",")))
    ref.thumbnail((940, 940), Image.LANCZOS)
    k = 940 / max(ref.size)
    ref = ref.resize((round(ref.width * k), round(ref.height * k)), Image.LANCZOS)
    W.paste((205, 215, 205), (40, 120, 980, 1060))
    W.paste(ref, (40 + (940 - ref.width) // 2, 120 + (940 - ref.height) // 2))
    d.text((44, 1068), "你的參考圖", font=f(26), fill=INK)
    p = lambda n: os.path.join(a.raw, n + ".png")
    cell(p("ref"), 1020, 120, 940, "新做的 3D 模型（同角度）")
    s = 460
    for i, (n, lab) in enumerate((("front", "正面"), ("side", "側面"), ("back", "背面"))):
        cell(p(n), 40 + i * (s + 20), 1130, s, lab)
    e = 220
    for i, (n, lab) in enumerate((("e_love", "喜歡"), ("e_sleep", "睡覺"), ("e_surprised", "驚訝"), ("e_shy", "害羞"))):
        cell(p(n), 1480 + (i % 2) * (e + 20), 1130 + (i // 2) * (e + 60), e, lab)
    if os.path.exists(p("front")):
        im = Image.open(p("front")).convert("RGBA")
        im = im.crop(im.getbbox()).resize((48, 48), Image.LANCZOS)
        c = Image.new("RGBA", (48, 48), SOFT + (255,))
        c.alpha_composite(im)
        W.paste(c.convert("RGB"), (40, 1720))
        W.paste(c.convert("RGB").resize((144, 144), Image.LANCZOS), (110, 1680))
        d.text((275, 1735), "48px 頭像（左為實際大小）", font=f(26), fill=INK)
    out = os.path.join(ROOT, "art", "renders", "friends10", a.id, "compare.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    W.save(out, optimize=True)
    print(out, W.size)


if __name__ == "__main__":
    main()
