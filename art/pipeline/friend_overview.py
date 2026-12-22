"""One picture with all ten friends: the owner's reference next to the model.
python3 friend_overview.py GATE_DIR -> art/renders/friends10/_overview.png"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

from friend_sheet import FONT, INK, NAMES, ROOT

G, W, H = sys.argv[1], 640, 560
S = Image.new("RGB", (2 * (W * 2 + 60) + 40, 5 * (H + 80) + 130), (255, 248, 240))
d = ImageDraw.Draw(S)
f = lambda s: ImageFont.truetype(FONT, s)
d.text((40, 34), "十隻新朋友：左邊是你的圖，右邊是 3D 模型", font=f(48), fill=INK)
for i, (c, n) in enumerate(NAMES.items()):
    x, y = 40 + (i % 2) * (W * 2 + 60), 130 + (i // 2) * (H + 80)
    r = Image.open(glob.glob(os.path.join(ROOT, "art", "references", "creatures_v2", f"{c}_reference.*"))[0]).convert("RGB")
    if c == "fiona":
        r = r.crop((60, 370, 1020, 1480))
    k = max(W / r.width, H / r.height)
    r = r.resize((round(r.width * k), round(r.height * k)), Image.LANCZOS)
    o = (r.height - H) // 2 if c not in ("doris", "puffy", "fiona", "lumia") else (r.height - H) // 3
    r = r.crop(((r.width - W) // 2, o, (r.width - W) // 2 + W, o + H))
    S.paste(r, (x, y))
    bg = Image.new("RGBA", (W, H), (216, 226, 216, 255))
    m = Image.open(next(p for p in (os.path.join(G, c, "ref.png"), os.path.join(G, f"n_{c}.png")) if os.path.exists(p))).convert("RGBA")
    m = m.crop(m.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox())
    k = min((W - 40) / m.width, (H - 30) / m.height)
    m = m.resize((round(m.width * k), round(m.height * k)), Image.LANCZOS)
    bg.alpha_composite(m, ((W - m.width) // 2, H - 14 - m.height))
    S.paste(bg.convert("RGB"), (x + W, y))
    d.text((x, y + H + 14), n, font=f(36), fill=INK)
p = os.path.join(ROOT, "art", "renders", "friends10", "_overview.png")
S.save(p, optimize=True)
print(p, S.size)
