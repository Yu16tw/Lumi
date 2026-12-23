"""Raw 512 px frames of the ten friends -> app assets, model sheets, family picture.

    python3 export_ultra.py [id ...] [--check] [--large 1152]     (needs only Pillow + numpy)

<raw>/creatures/<id>/*.png  (render_ultra.py)
  -> app/assets/creatures/<id>/*.webp and island/*.webp + island.json
  -> art/sheets/friends10/<id>_sheet.png (2560 x 1600), family.png when all are there
Every image gets its edge colours bled outwards first, so no dark fringe can
appear when the app scales it.

The raw folder may hold only one batch (walk, large or loops): whatever needs a
missing picture (card, avatar, island.json, sheet) is left as it is in the app.
--large is the longest side of the turn / pose / expression pictures (768 by
default, 1152 for the big close-ups); bigger raw pictures are scaled down.
"""
import argparse
import json
import os
import re
import sys
import shutil
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.environ.get("LUMI_RAW", os.path.abspath(os.path.join(ROOT, "..", "lumi_raw")))
APP = os.path.join(ROOT, "app", "assets", "creatures")
SHEETS = os.path.join(ROOT, "art", "sheets", "friends10")
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
CAST = {  # zh, latin, title, card colours (light, main)
    "lumia": ("露米婭", "Lumia", "抱光球的貓頭鷹", "#F6E3CE", "#D9A878"), "puffy": ("帕菲", "Puffy", "戴花環的熊貓", "#E3EEF6", "#9DBDE0"),
    "fiona": ("菲歐娜", "Fiona", "藍花橘狐", "#FBE3CC", "#F2B27C"), "noah": ("諾亞", "Noah", "藍貓魔法師", "#DCE6F6", "#8FA9D8"),
    "milulu": ("米露露", "Milulu", "紫白小羊角", "#EDE3FA", "#BDA4E8"), "yulian": ("尤莉安", "Yulian", "拿星星棒的紫貓", "#EFE4F8", "#C3A6E6"),
    "nimo": ("妮夢", "Nimo", "薄荷睡覺貓", "#DFF2EC", "#9CD3C5"), "vera": ("薇拉", "Vera", "抱燈瓶的灰貓頭鷹", "#ECE8F2", "#B4ACD0"),
    "doris": ("桃莉絲", "Doris", "粉斗篷提燈鼠", "#F8E0EA", "#DE9CBC"), "chichiro": ("奇奇洛", "Chichiro", "背包抱蝴蝶鼠", "#E2EEE4", "#9CC0AC")}
VIEWS = [("front", "正面"), ("three_quarter", "3/4"), ("side", "側面"), ("back", "背面")]
POSES = [("idle", "待機"), ("happy", "開心"), ("interact", "互動"), ("sleep", "睡覺")]
EXPRS = [("default", "招牌"), ("happy", "開心"), ("love", "喜歡"), ("curious", "好奇"), ("surprised", "驚訝"), ("shy", "害羞"), ("sad", "難過"), ("sleepy", "想睡")]
CREAM, INK, SOFT = (255, 248, 240), (74, 56, 80), (122, 104, 130)
font = lambda s: ImageFont.truetype(FONT, s)
rgb = lambda h: tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def bleed(im, steps=10):
    """Fill the colour of transparent pixels from their neighbours."""
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    c, al = a[..., :3].copy(), a[..., 3]
    known = al > 8
    for _ in range(steps):
        n, w = np.zeros_like(c), np.zeros(al.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            k = np.roll(known, (dy, dx), (0, 1))
            n += np.roll(c, (dy, dx), (0, 1)) * k[..., None]
            w += k
        new = ~known & (w > 0)
        c[new] = n[new] / w[new][:, None]
        known = known | new
    c[~known] = c[known].mean(0) if known.any() else 0
    return Image.fromarray(np.dstack([c, al]).clip(0, 255).astype(np.uint8), "RGBA")


def webp(im, path, q=95):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, "WEBP", quality=q, method=6, alpha_quality=100, exact=True)


def fit(im, w, h, pad=0):
    bb = im.getchannel("A").point(lambda v: 255 if v > 10 else 0).getbbox()
    im = im.crop(bb)
    k = min((w - 2 * pad) / im.width, (h - 2 * pad) / im.height)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def card(im, light, main, size=768):
    """Codex card: soft colour field, glow behind the friend, grounded shadow."""
    a, b = np.array(rgb(light), float), np.array(rgb(main), float)
    y, x = np.mgrid[0:size, 0:size] / size
    k = np.clip(0.18 + 0.75 * y + 0.10 * np.sin(5 * x), 0, 1)[..., None]
    bg = a * (1 - k * 0.55) + b * k * 0.55
    g = np.exp(-(((x - 0.5) / 0.34) ** 2 + ((y - 0.48) / 0.34) ** 2))[..., None] * 0.75
    out = Image.fromarray((bg * (1 - g) + 255 * g).clip(0, 255).astype(np.uint8)).convert("RGBA")
    f = fit(im, size, size, 56)
    px, py = (size - f.width) // 2, size - 60 - f.height
    sh = Image.new("RGBA", out.size, tuple(int(v * 0.55) for v in rgb(main)) + (0,))
    m = Image.new("L", out.size, 0)
    ImageDraw.Draw(m).ellipse((size * 0.20, size - 92, size * 0.80, size - 34), fill=120)
    sh.putalpha(m.filter(ImageFilter.GaussianBlur(14)))
    out.alpha_composite(sh)
    out.alpha_composite(f, (px, py))
    return out


def sheet(c, d):
    zh, la, title, light, main = CAST[c]
    W, H = 2560, 1600
    S = Image.new("RGBA", (W, H), CREAM + (255,))
    g = ImageDraw.Draw(S)
    g.rectangle((0, 0, 760, H), fill=rgb(light) + (255,))
    g.text((60, 48), zh, font=font(96), fill=INK)
    g.text((64, 168), f"{la}　{title}", font=font(34), fill=SOFT)
    load = lambda n: Image.open(os.path.join(d, n + ".png")).convert("RGBA")

    def cell(im, x, y, w, h, label, crop=True):
        f = fit(im, w, h - 46, 6) if crop else im.resize((min(w, h - 46),) * 2, Image.LANCZOS)
        S.alpha_composite(f, (x + (w - f.width) // 2, y + h - 46 - f.height))
        t = font(26)
        g.text((x + (w - g.textlength(label, font=t)) / 2, y + h - 38), label, font=t, fill=SOFT)
    cell(load("card_src"), 30, 240, 700, 1130, "")
    av = fit(load("turn_front"), 48, 48)
    S.alpha_composite(av, (64, 1496))
    g.text((130, 1504), "48px 實際大小", font=font(24), fill=SOFT)
    for k, (h, x) in enumerate(((light, 440), (main, 520))):
        g.ellipse((x, 1490, x + 60, 1550), fill=rgb(h) + (255,), outline=INK + (90,))
    x0, w = 800, 430
    for title_, y, rows, pre in (("轉身", 40, VIEWS, "turn_"), ("動作", 480, POSES, "pose_")):
        g.text((x0, y), title_, font=font(34), fill=INK)
        for i, (n, lab) in enumerate(rows):
            cell(load(pre + n), x0 + i * w, y + 50, w - 14, 370, lab)
    g.text((x0, 920), "表情", font=font(34), fill=INK)
    for i, (n, lab) in enumerate(EXPRS):
        cell(load("expr_" + n), x0 + i * 215, 966, 205, 250, lab, crop=False)
    g.text((x0, 1236), "待機循環（16 格）", font=font(34), fill=INK)
    for i in range(16):
        im = load(f"anim_idle_{i:02d}").resize((206, 206), Image.LANCZOS)
        S.alpha_composite(im, (x0 + (i % 8) * 215, 1270 + (i // 8) * 160 - 20))
    os.makedirs(SHEETS, exist_ok=True)
    p = os.path.join(SHEETS, f"{c}_sheet.png")
    S.convert("RGB").save(p, optimize=True)
    return p


LARGE_DEFAULT = 768
LARGE_PREFIXES = ("turn_", "pose_", "expr_")


def shrink(im, side):
    """Scale down (never up) to the longest side, without darkening the edges."""
    if max(im.size) <= side:
        return im
    k = side / max(im.size)
    size = (round(im.width * k), round(im.height * k))
    return bleed(im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA"))


def island_json(d, out):
    """island.json from the walk batch, its "stage" from the loop batch."""
    path = os.path.join(out, "island", "island.json")
    walk, stage = os.path.join(d, "island.json"), os.path.join(d, "stage.json")
    if not (os.path.exists(walk) or os.path.exists(stage)):
        return
    j = json.load(open(path)) if os.path.exists(path) else {}
    if os.path.exists(walk):
        j.update(json.load(open(walk)))
    if os.path.exists(stage):
        j["stage"] = json.load(open(stage))         # measures of the loops at rest
    if "frames" not in j:
        print(f"  {os.path.basename(out)}: no walk pictures yet, island.json not written")
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    json.dump(j, open(path, "w"), indent=1)


def picture(job):
    """One raw picture into the app; returns (written, smaller than asked for)."""
    d, out, f, large = job
    small = False
    im = Image.open(os.path.join(d, f)).convert("RGBA")
    if f.startswith("emit_"):                           # light stays on the friend, no rim around it
        a = np.minimum(np.asarray(im.getchannel("A"), np.float32), np.asarray(Image.open(os.path.join(d, f[5:])).convert("RGBA"))[..., 3] * 1.6)
        im.putalpha(Image.fromarray(a.clip(0, 255).astype(np.uint8)))
    im = bleed(im)
    m = re.match(r"(emit_)?island_(.+)\.png", f)
    if f.startswith("emit_"):                           # only the island shows friends at night; their light is soft, half the size is enough
        if not m and not re.match(r"emit_anim_(idle|sleep)_", f):
            return False, False
        im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
    if m:
        webp(im, os.path.join(out, "island", (m.group(1) or "") + m.group(2) + ".webp"))
    else:
        if f.startswith(LARGE_PREFIXES):
            small = max(im.size) < large
            im = shrink(im, large)
        webp(im, os.path.join(out, f[:-4] + ".webp"))
    return True, small


def export(c, large=LARGE_DEFAULT):
    d, out = os.path.join(RAW, "creatures", c), os.path.join(APP, c)
    jobs = [(d, out, f, large) for f in sorted(os.listdir(d)) if f.endswith(".png") and not f.endswith(".part.png") and f != "card_src.png"]
    with ProcessPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        done = list(pool.map(picture, jobs, chunksize=4))
    n, small = sum(w for w, _ in done), sum(s for _, s in done)
    have = lambda name: os.path.exists(os.path.join(d, name))
    if small:
        print(f"  !! {c}: {small} large pictures are under {large} px (rendered at a smaller --res?)")
    if have("expr_default.png"):
        front = Image.open(os.path.join(d, "expr_default.png")).convert("RGBA")
        webp(bleed(front.resize((256, 256), Image.LANCZOS)), os.path.join(out, "avatar.webp"))
    if have("card_src.png"):
        src = Image.open(os.path.join(d, "card_src.png")).convert("RGBA")
        webp(card(src, *CAST[c][3:]), os.path.join(out, "card.webp"))
    island_json(d, out)
    size = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(out) for f in fs)
    needed = (["card_src"] + ["turn_" + v for v, _ in VIEWS] + ["pose_" + v for v, _ in POSES]
              + ["expr_" + v for v, _ in EXPRS] + [f"anim_idle_{i:02d}" for i in range(16)])
    drawn = sheet(c, d) if all(have(n + ".png") for n in needed) else "kept (raw folder is one batch only)"
    print(f"{c}: {n} images, {size / 1e6:.1f} MB, sheet {drawn}")


def check(c):
    """Numbers behind the acceptance list: loops, empty frames, borders, eye drift."""
    d = os.path.join(RAW, "creatures", c)
    bad = []
    fs = os.listdir(d)
    for stem in sorted({re.sub(r"_\d\d\.png$", "", f) for f in fs if re.search(r"_\d\d\.png$", f) and not f.startswith("emit_")}):
        if not all(os.path.exists(os.path.join(d, f"{stem}_{i:02d}.png")) for i in range(16)):
            print(f"  BAD {c} {stem}: frames missing")
            bad.append(stem)
            continue
        F = [np.asarray(Image.open(os.path.join(d, f"{stem}_{i:02d}.png")).convert("RGBA")).astype(np.float32) for i in range(16)]
        P = [f[..., :3] * f[..., 3:] / 255 for f in F]
        dif = [np.abs(P[(i + 1) % 16] - P[i]).mean() for i in range(16)]
        wrap = dif[15] / (np.median(dif[:15]) + 1e-6)
        cover = [(f[..., 3] > 20).mean() for f in F]
        border = max(max(f[0, :, 3].max(), f[-1, :, 3].max(), f[:, 0, 3].max(), f[:, -1, 3].max()) for f in F)
        dark = max(((f[..., :3].max(-1) < 6) & (f[..., 3] > 200)).mean() for f in F)
        ok = wrap < 2.2 and min(cover) > 0.05 and max(cover) / min(cover) < 1.35 and border < 12 and dark < 0.05
        print(f"  {'ok ' if ok else 'BAD'} {c} {stem}: wrap {wrap:.2f} cover {min(cover):.3f}-{max(cover):.3f} border {border:.0f} black {dark:.3f}")
        if not ok:
            bad.append(stem)
    return bad


def family():
    import family_portrait
    family_portrait.main(os.path.join(SHEETS, "family.png"))


HEIR = {"puff": "doris", "misty": "chichiro", "mushie": "puffy", "stella": "fiona", "luna": "yulian", "fluff": "nimo"}


def bust(c, size, pad=0.0):
    """Head and shoulders of the close-up, filling a square."""
    im = Image.open(os.path.join(RAW, "creatures", c, "expr_default.png")).convert("RGBA")
    l, t, r, b = im.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
    s = max(r - l, min(b - t, int((r - l) * 1.05)))
    cx = (l + r) // 2
    im = im.crop((cx - s // 2, t - int(s * 0.03), cx - s // 2 + s, t - int(s * 0.03) + s))
    k = int(size * (1 - 2 * pad))
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.alpha_composite(bleed(im).resize((k, k), Image.LANCZOS), ((size - k) // 2, (size - k) // 2))
    return out


def app_data(ids):
    """Frame numbers in data.dart, notification faces, launcher icon."""
    p = os.path.join(ROOT, "app", "lib", "data.dart")
    s = open(p).read()
    for c in ids:
        st = json.load(open(os.path.join(RAW, "creatures", c, "stage.json")))
        x, y = st["anchor_px"][0] / st["res"], st["anchor_px"][1] / st["res"]
        block = re.search(r"  Creature\(\n    id: '%s',.*?\n  \),\n" % c, s, re.S).group(0)
        new = re.sub(r"frameSize: [\d.]+", f"frameSize: {st['size']:.3f}", block)
        new = re.sub(r"frameCenterZ: [\d.]+", f"frameCenterZ: {(y - 0.5) * st['size']:.3f}", new)
        new = re.sub(r"anchorX: [\d.]+", f"anchorX: {x:.4f}", new)
        s = s.replace(block, new)
    open(p, "w").write(s)
    res = os.path.join(ROOT, "app", "android", "app", "src", "main", "res")
    for c in ids:
        bust(c, 192).save(os.path.join(res, "drawable-nodpi", f"lumi_{c}.png"), optimize=True)
    for old, c in HEIR.items():                          # alarms set before the update still ask for the old name
        bust(c, 192).save(os.path.join(res, "drawable-nodpi", f"lumi_{old}.png"), optimize=True)
    import app_icon
    sys.argv = ["app_icon.py"]
    app_icon.main()
    print("data.dart, notification faces and launcher icon updated")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--data", action="store_true", help="write frame numbers, notification faces and the launcher icon into the app")
    ap.add_argument("--large", type=int, default=LARGE_DEFAULT, help="longest side of turn / pose / expr pictures")
    a = ap.parse_args()
    ids = a.ids or [c for c in CAST if os.path.exists(os.path.join(RAW, "creatures", c, "island.json"))]
    if a.data:
        return app_data(ids)
    for c in ids:
        bad = check(c)
        if bad:
            print("  !!", c, bad)
        if not a.check:
            export(c, a.large)
    if not a.check and all(os.path.exists(os.path.join(RAW, "creatures", c, "card_src.png")) for c in CAST):
        family()


if __name__ == "__main__":
    main()
