"""Turn raw renders into deliverables + app assets (needs only Pillow).

    python export_assets.py [creature ...]

art/archive/creatures_v1/renders/<c>/            raw renders (render_sets.py)
  -> art/archive/creatures_v1/renders/<c>/avatar.png, codex_card.png, anim/sheet_<clip>.png, anim/<clip>.gif
  -> art/archive/creatures_v1/sheets/<c>_sheet.png, art/archive/creatures_v1/sheets/lineup.png
  -> app/assets/creatures/<c>/*.webp, app/assets/world, app/assets/fx
  -> keeps app/lib/data.dart frame sizes in sync with frame.json
"""
import json
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
REN = os.path.join(ROOT, "art", "archive", "creatures_v1", "renders")
SHEETS = os.path.join(ROOT, "art", "archive", "creatures_v1", "sheets")
APP = os.path.join(ROOT, "app", "assets")
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"

CREATURES = ["puff", "stella", "luna", "mushie", "fluff", "misty"]
INFO = {
    "puff": ("Puff", "噗芙", "學院的迎賓毛球", "#F4D7E5", "#F1B3C7", "#D9799A"),
    "stella": ("Stella", "星拉", "鐘塔上的數星星助教", "#D8E7F5", "#8CCBEB", "#4E9FD0"),
    "luna": ("Luna", "露娜", "害羞的月光絨球", "#D9C9F2", "#A685E2", "#7A55C8"),
    "mushie": ("Mushie", "蘑希", "花園的蘑菇守護者", "#D9EBDD", "#E9DCCB", "#C2A68A"),
    "fluff": ("Fluff", "芙芙", "把雲縫成兜帽的小裁縫", "#F4CDBB", "#F2C2BC", "#D98C86"),
    "misty": ("Misty", "米絲蒂", "收集晨露的霧之精靈", "#D8E7F5", "#9A9BE2", "#5E7ED2"),
}
VIEWS = [("front", "正面 Front"), ("three_quarter", "3/4"), ("side", "側面 Side"), ("back", "背面 Back")]
POSES = [("idle", "待機 Idle"), ("happy", "開心 Happy"), ("sleep", "睡覺 Sleep"), ("interact", "互動 Interact")]
EXPRS = ["default", "happy", "surprised", "shy", "sad", "sleepy", "love", "curious"]
EXPR_ZH = {"default": "招牌", "happy": "開心", "surprised": "驚訝", "shy": "害羞", "sad": "難過",
           "sleepy": "想睡", "love": "喜歡", "curious": "好奇"}
CLIPS = {"idle": 10, "happy": 12, "sleep": 6}
CREAM = (255, 244, 232)
INK = (58, 43, 63)


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def font(size):
    return ImageFont.truetype(FONT, size)


def webp(im, path, size=None, q=90):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if size:
        im = im.copy()
        im.thumbnail((size, size), Image.LANCZOS)
    im.save(path, "WEBP", quality=q, method=6, alpha_quality=95)


def gradient(w, h, top, bottom):
    a, b = hexrgb(top) if isinstance(top, str) else top, hexrgb(bottom) if isinstance(bottom, str) else bottom
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        g.putpixel((0, y), tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)))
    return g.resize((w, h))


def glow(size, color=(255, 255, 255), alpha=150, blur=0.18):
    w, h = size
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).ellipse((w * 0.15, h * 0.12, w * 0.85, h * 0.78), fill=alpha)
    m = m.filter(ImageFilter.GaussianBlur(min(w, h) * blur))
    layer = Image.new("RGBA", size, color + (0,))
    layer.putalpha(m)
    return layer


def trim(im, pad=6):
    bb = im.getchannel("A").point(lambda v: 255 if v > 10 else 0).getbbox()
    if not bb:
        return im
    l, t, r, b = bb
    return im.crop((max(l - pad, 0), max(t - pad, 0), min(r + pad, im.width), min(b + pad, im.height)))


def rounded(im, r):
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), r, fill=255)
    out = im.convert("RGBA")
    out.putalpha(m)
    return out


def paste_fit(bg, im, box, align="bottom"):
    x0, y0, x1, y1 = box
    bw, bh = x1 - x0, y1 - y0
    im = im.copy()
    s = min(bw / im.width, bh / im.height)
    im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
    x = x0 + (bw - im.width) // 2
    y = y1 - im.height if align == "bottom" else y0 + (bh - im.height) // 2
    bg.alpha_composite(im, (x, y))


def path(c, *p):
    return os.path.join(REN, c, *p)


# ---------------------------------------------------------------------------
CLOSEUP = {"puff": (1.0, 2.55), "stella": (1.66, 2.9), "luna": (0.88, 3.0),
           "mushie": (1.84, 2.8), "fluff": (1.58, 2.75), "misty": (1.32, 2.5)}


def _soften_shadow(fpath, ground, rx=0.36, ry=0.1, drop=False):
    """The shadow catcher leaves black, partly transparent pixels across the
    whole floor. Keep only a soft contact shadow around the feet."""
    import numpy as np
    im = Image.open(fpath).convert("RGBA")
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3]
    shadow = (rgb.max(-1) < 22) & (al > 0)
    if drop:
        f = np.zeros_like(al)
    else:
        h, w = al.shape
        yy, xx = np.mgrid[0:h, 0:w]
        cy = ground * h
        d = ((xx - w / 2) / (rx * w)) ** 2 + ((yy - cy) / (ry * w)) ** 2
        f = np.clip(1 - d, 0, 1) ** 1.2
    al = np.where(shadow, al * f, al)
    a[..., 3] = al
    Image.fromarray(a.astype(np.uint8), "RGBA").save(fpath)


def clean_shadows(c):
    import math
    mark = path(c, ".shadow_cleaned")
    if os.path.exists(mark) or not os.path.exists(path(c, "frame.json")):
        return
    fr = json.load(open(path(c, "frame.json")))
    g = 0.5 + fr["center"][2] * math.cos(math.radians(6)) / fr["size"]
    for sub in ("turnaround", "poses"):
        d = path(c, sub)
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            if f.endswith(".png"):
                _soften_shadow(os.path.join(d, f), g, rx=0.42 if "side" in f else 0.36)
    for clip in CLIPS:
        d = path(c, "anim", clip)
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            if f.endswith(".png") and f.startswith(c):
                _soften_shadow(os.path.join(d, f), g)
    d = path(c, "expressions")
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if f.endswith(".png"):
            _soften_shadow(os.path.join(d, f), 0, drop=True)
    open(mark, "w").write("ok")


def avatar(c):
    src = path(c, "expressions", f"{c}_expr_default.png")
    if not os.path.exists(src):
        return None
    im = Image.open(src).convert("RGBA")
    w = im.width
    k = 0.8
    crop = im.crop((int(w * (1 - k) / 2), int(w * 0.05), int(w * (1 + k) / 2), int(w * (0.05 + k))))
    S = 256
    crop = crop.resize((S, S), Image.LANCZOS)
    _, _, light, main, _ = INFO[c][1:]
    bg = gradient(S, S, light, main).convert("RGBA")
    bg.alpha_composite(glow((S, S), alpha=170))
    bg.alpha_composite(crop)
    m = Image.new("L", (S * 4, S * 4), 0)
    ImageDraw.Draw(m).ellipse((8, 8, S * 4 - 8, S * 4 - 8), fill=255)
    m = m.resize((S, S), Image.LANCZOS)
    ring = Image.new("RGBA", (S * 4, S * 4), (0, 0, 0, 0))
    ImageDraw.Draw(ring).ellipse((8, 8, S * 4 - 8, S * 4 - 8), outline=(255, 255, 255, 255), width=28)
    ring = ring.resize((S, S), Image.LANCZOS)
    bg.putalpha(m)
    bg.alpha_composite(ring)
    bg.save(path(c, "avatar.png"))
    return bg


def card(c):
    src = path(c, "turnaround", f"{c}_three_quarter.png")
    if not os.path.exists(src):
        return None
    W, H = 480, 600
    _, _, light, main, _ = INFO[c][1:]
    top = tuple(int(v * 0.65 + 255 * 0.35) for v in hexrgb(main))
    bg = gradient(W, H, top, hexrgb(light)).convert("RGBA")
    bg.alpha_composite(glow((W, H), alpha=190, blur=0.2))
    # little floating dots
    d = ImageDraw.Draw(bg)
    for i, (x, y, r) in enumerate(((60, 80, 6), (410, 120, 4), (380, 60, 7), (90, 200, 3), (430, 260, 5),
                                   (40, 330, 4), (250, 40, 3))):
        d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 200))
    im = trim(Image.open(src).convert("RGBA"))
    paste_fit(bg, im, (int(W * 0.06), int(H * 0.08), int(W * 0.94), int(H * 0.97)))
    out = rounded(bg, 40)
    out.save(path(c, "codex_card.png"))
    return bg


def sheets_anim(c):
    out = {}
    for clip, fps in CLIPS.items():
        d = path(c, "anim", clip)
        if not os.path.isdir(d):
            continue
        frames = sorted(f for f in os.listdir(d) if f.endswith(".png"))
        if not frames:
            continue
        ims = [Image.open(os.path.join(d, f)).convert("RGBA") for f in frames]
        w, h = ims[0].size
        sheet = Image.new("RGBA", (w * len(ims), h), (0, 0, 0, 0))
        for i, im in enumerate(ims):
            sheet.alpha_composite(im, (i * w, 0))
        sheet.save(path(c, "anim", f"sheet_{clip}.png"))
        _, _, light, main, _ = INFO[c][1:]
        bg = gradient(w, h, light, "#FFF4E8").convert("RGBA")
        gif = []
        for im in ims:
            f = bg.copy()
            f.alpha_composite(im)
            gif.append(f.convert("RGB").quantize(colors=200, method=Image.MEDIANCUT))
        gif[0].save(path(c, "anim", f"{clip}.gif"), save_all=True, append_images=gif[1:],
                    duration=int(1000 / fps), loop=0, disposal=2)
        out[clip] = ims
    return out


def character_sheet(c):
    name, zh, title, light, main, deep = INFO[c]
    W, H = 2400, 1510
    bg = gradient(W, H, tuple(int(v * 0.35 + 255 * 0.65) for v in hexrgb(main)), CREAM).convert("RGBA")
    d = ImageDraw.Draw(bg)
    d.text((70, 44), f"{name.upper()}  {zh}", font=font(78), fill=INK)
    d.text((76, 140), f"{title}　·　LUMI 角色設定表 Character Sheet", font=font(32), fill=hexrgb(deep))
    # palette swatches
    for i, h in enumerate((light, main, deep)):
        x = W - 360 + i * 105
        d.ellipse((x, 60, x + 86, 146), fill=hexrgb(h), outline=(255, 255, 255), width=6)
        d.text((x + 2, 154), h, font=font(20), fill=INK)

    def panel(box, label):
        x0, y0, x1, y1 = box
        d.rounded_rectangle(box, 28, fill=(255, 255, 255, 150), outline=(255, 255, 255, 255), width=3)
        if label:
            d.text((x0 + 18, y1 - 44), label, font=font(26), fill=INK)

    # turnaround row
    tw = 545
    for i, (v, lab) in enumerate(VIEWS):
        box = (60 + i * (tw + 18), 210, 60 + i * (tw + 18) + tw, 770)
        panel(box, lab)
        f = path(c, "turnaround", f"{c}_{v}.png")
        if os.path.exists(f):
            paste_fit(bg, Image.open(f).convert("RGBA"), (box[0] + 10, box[1] + 6, box[2] - 10, box[3] - 46))
    # expressions grid 4x2
    ew = 262
    d.text((64, 790), "表情 Expressions", font=font(30), fill=hexrgb(deep))
    for i, e in enumerate(EXPRS):
        r, k = divmod(i, 4)
        box = (60 + k * (ew + 14), 838 + r * (ew + 40), 60 + k * (ew + 14) + ew, 838 + r * (ew + 40) + ew + 26)
        panel(box, EXPR_ZH[e])
        f = path(c, "expressions", f"{c}_expr_{e}.png")
        if os.path.exists(f):
            paste_fit(bg, Image.open(f).convert("RGBA"), (box[0] + 6, box[1] + 4, box[2] - 6, box[3] - 40), "center")
    # poses
    d.text((1200, 790), "姿勢 Poses", font=font(30), fill=hexrgb(deep))
    pw = 270
    for i, (p, lab) in enumerate(POSES):
        box = (1200 + i * (pw + 14), 838, 1200 + i * (pw + 14) + pw, 838 + pw + 40)
        panel(box, lab)
        f = path(c, "poses", f"{c}_{p}.png")
        if os.path.exists(f):
            paste_fit(bg, Image.open(f).convert("RGBA"), (box[0] + 6, box[1] + 4, box[2] - 6, box[3] - 44))
    # animation strip (idle frames)
    d.text((1200, 1170), "待機動畫 Idle loop（12 格）", font=font(26), fill=hexrgb(deep))
    fd = path(c, "anim", "idle")
    if os.path.isdir(fd):
        fr = sorted(f for f in os.listdir(fd) if f.endswith(".png"))[::2]
        for i, f in enumerate(fr[:6]):
            box = (1200 + i * 190, 1212, 1200 + i * 190 + 178, 1390)
            d.rounded_rectangle(box, 20, fill=(255, 255, 255, 130))
            paste_fit(bg, Image.open(os.path.join(fd, f)).convert("RGBA"), (box[0] + 4, box[1] + 4, box[2] - 4, box[3] - 4))
    d.text((70, H - 40), "LUMI · 雲上的魔法學院 — soft 3D fur render · Khronos PBR Neutral · 同一攝影棚/同一比例",
           font=font(22), fill=(110, 92, 120))
    os.makedirs(SHEETS, exist_ok=True)
    bg.convert("RGB").save(os.path.join(SHEETS, f"{c}_sheet.png"), optimize=True)


def lineup():
    frames = {}
    for c in CREATURES:
        f = path(c, "turnaround", f"{c}_front.png")
        j = path(c, "frame.json")
        if not (os.path.exists(f) and os.path.exists(j)):
            return
        frames[c] = (Image.open(f).convert("RGBA"), json.load(open(j))["size"])
    W, H = 2600, 1000
    bg = gradient(W, H, "#D8E7F5", "#FFF4E8").convert("RGBA")
    bg.alpha_composite(glow((W, H), alpha=120, blur=0.25))
    d = ImageDraw.Draw(bg)
    d.text((60, 36), "LUMI  毛球家族 Lineup", font=font(56), fill=INK)
    smax = max(s for _, s in frames.values())
    base = 860
    unit = 700 / smax       # px per world unit (true relative size)
    slot = (W - 120) / len(CREATURES)
    for i, c in enumerate(CREATURES):
        im, s = frames[c]
        px = int(s * unit)
        im = im.resize((px, px), Image.LANCZOS)
        g = json.load(open(path(c, "frame.json")))
        ground = (g["center"][2] + s / 2) / s
        x = int(60 + slot * i + slot / 2 - px / 2)
        y = int(base - ground * px)
        bg.alpha_composite(im, (x, y))
        name, zh = INFO[c][0], INFO[c][1]
        tw = d.textlength(f"{zh} {name}", font=font(34))
        d.text((60 + slot * i + slot / 2 - tw / 2, base + 40), f"{zh} {name}", font=font(34), fill=INK)
    os.makedirs(SHEETS, exist_ok=True)
    bg.convert("RGB").save(os.path.join(SHEETS, "lineup.png"), optimize=True)


def app_assets(c):
    dst = os.path.join(APP, "creatures", c)
    os.makedirs(dst, exist_ok=True)
    for v, _ in VIEWS:
        f = path(c, "turnaround", f"{c}_{v}.png")
        if os.path.exists(f):
            webp(Image.open(f).convert("RGBA"), os.path.join(dst, f"turn_{v}.webp"), 640)
    for p, _ in POSES:
        f = path(c, "poses", f"{c}_{p}.png")
        if os.path.exists(f):
            webp(Image.open(f).convert("RGBA"), os.path.join(dst, f"pose_{p}.webp"), 640)
    for e in EXPRS:
        f = path(c, "expressions", f"{c}_expr_{e}.png")
        if os.path.exists(f):
            webp(Image.open(f).convert("RGBA"), os.path.join(dst, f"expr_{e}.webp"), 400)
    for clip in CLIPS:
        d = path(c, "anim", clip)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".png") and f.startswith(c):
                i = f.rsplit("_", 1)[1].split(".")[0]
                webp(Image.open(os.path.join(d, f)).convert("RGBA"), os.path.join(dst, f"anim_{clip}_{i}.webp"), q=86)
    for src, name, size in ((path(c, "avatar.png"), "avatar.webp", 256), (path(c, "codex_card.png"), "card.webp", 480)):
        if os.path.exists(src):
            webp(Image.open(src).convert("RGBA"), os.path.join(dst, name), size)


def sync_dart_frames():
    p = os.path.join(ROOT, "app", "lib", "data.dart")
    s = open(p).read()
    for c in CREATURES:
        j = path(c, "frame.json")
        if not os.path.exists(j):
            continue
        fr = json.load(open(j))
        pat = re.compile(r"(id: '%s',.*?frameSize: )[0-9.]+(,\s*frameCenterZ: )[0-9.]+" % c, re.S)
        s = pat.sub(lambda m: f"{m.group(1)}{fr['size']:.2f}{m.group(2)}{fr['center'][2]:.2f}", s)
    open(p, "w").write(s)


def world_and_fx():
    wd = os.path.join(REN, "world")
    if os.path.exists(os.path.join(wd, "home.png")):
        os.makedirs(os.path.join(APP, "world"), exist_ok=True)
        Image.open(os.path.join(wd, "home.png")).convert("RGB").save(
            os.path.join(APP, "world", "home.webp"), "WEBP", quality=88, method=6)
        meta = json.load(open(os.path.join(wd, "home.json")))
        meta["image"] = "home.webp"
        json.dump(meta, open(os.path.join(APP, "world", "home.json"), "w"), indent=1)
    fd = os.path.join(REN, "fx")
    for n in ("heart", "sparkle", "star", "zzz"):
        f = os.path.join(fd, f"{n}.png")
        if os.path.exists(f):
            webp(trim(Image.open(f).convert("RGBA"), 2), os.path.join(APP, "fx", f"{n}.webp"), 128)


def notif_icons():
    """Large notification icons (companion faces) as Android drawables."""
    res = os.path.join(ROOT, "app", "android", "app", "src", "main", "res", "drawable-nodpi")
    os.makedirs(res, exist_ok=True)
    for c in CREATURES:
        src = path(c, "avatar.png")
        if os.path.exists(src):
            Image.open(src).convert("RGBA").resize((192, 192), Image.LANCZOS).save(
                os.path.join(res, f"lumi_{c}.png"), optimize=True)


def app_icon(c="puff"):
    """Launcher icon (legacy + adaptive foreground) from the creature close-up."""
    src = path(c, "expressions", f"{c}_expr_default.png")
    if not os.path.exists(src):
        return
    import numpy as np
    face = Image.open(src).convert("RGBA")
    # drop the contact shadow pixels for the icon
    arr = np.asarray(face).copy()
    arr[..., 3] = np.where(arr[..., :3].max(-1) < 22, 0, arr[..., 3])
    face = Image.fromarray(arr, "RGBA")
    S = 1024
    bg = gradient(S, S, "#C9B5F0", "#F6C9DC").convert("RGBA")
    bg.alpha_composite(glow((S, S), alpha=200, blur=0.2))
    d = ImageDraw.Draw(bg)
    for x, y, r in ((190, 210, 16), (820, 190, 22), (860, 330, 10), (150, 420, 9)):
        d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 220))
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    paste_fit(fg, face, (int(S * 0.08), int(S * 0.06), int(S * 0.92), int(S * 0.98)), "center")
    full = bg.copy()
    full.alpha_composite(fg)
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).ellipse((0, 0, S - 1, S - 1), fill=255)
    legacy = full.copy()
    legacy.putalpha(m)
    legacy.resize((512, 512), Image.LANCZOS).save(os.path.join(REN, "app_icon.png"))
    res = os.path.join(ROOT, "app", "android", "app", "src", "main", "res")
    for dpi, px in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        legacy.resize((px, px), Image.LANCZOS).save(os.path.join(res, f"mipmap-{dpi}", "ic_launcher.png"))
        # adaptive: 108dp canvas, art inside the 66dp safe circle
        fpx = int(px * 108 / 48)
        canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        inner = full.resize((int(S * 0.66), int(S * 0.66)), Image.LANCZOS)
        mm = Image.new("L", inner.size, 0)
        ImageDraw.Draw(mm).ellipse((0, 0, inner.width - 1, inner.height - 1), fill=255)
        inner.putalpha(mm)
        canvas.alpha_composite(inner, ((S - inner.width) // 2, (S - inner.height) // 2))
        canvas.resize((fpx, fpx), Image.LANCZOS).save(os.path.join(res, f"mipmap-{dpi}", "ic_launcher_foreground.png"))
    os.makedirs(os.path.join(res, "mipmap-anydpi-v26"), exist_ok=True)
    open(os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w").write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/lumi_icon_bg" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n')
    cpath = os.path.join(res, "values", "colors.xml")
    cs = open(cpath).read()
    if "lumi_icon_bg" not in cs:
        cs = cs.replace("</resources>", '    <color name="lumi_icon_bg">#E3D4F6</color>\n</resources>')
        open(cpath, "w").write(cs)


def main():
    todo = [a for a in sys.argv[1:] if not a.startswith("--")] or CREATURES
    for c in todo:
        print("export", c, flush=True)
        if "--partial" not in sys.argv:
            clean_shadows(c)
        avatar(c)
        card(c)
        sheets_anim(c)
        character_sheet(c)
        app_assets(c)
    lineup()
    world_and_fx()
    app_icon()
    notif_icons()
    sync_dart_frames()


if __name__ == "__main__":
    main()
