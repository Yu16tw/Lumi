"""Material test sheet: the seven surfaces of the ten friends next to each other.
fox long fur | panda short fuzz | silky cat fur | fairy wing | cloak cloth | glass jar | glowing butterfly

python material_test.py [res] [spp]  ->  art/renders/_material_test.png
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import render_sets as RS  # noqa: E402
from lumi import creatures, fur, kit as K, scene, ultra as U  # noqa: E402

TMP = "/home/user/lumi_raw/fit"
down = lambda p, n: np.tile([0.15, -0.25, -1.0], (len(p), 1))


def ball(hs, colors, length, under, locks, spread, lift, curl=0.05, strands=50):
    K.reset()
    o = U.ellipsoid("Ball", (0, 0, 0.5), (0.5, 0.5, 0.5), seg=64, rings=40)
    fm = fur.fur_material("BallFur")
    sk = U.velvet("BallSkin", colors[0], grain=0.2)
    o.data.materials.append(sk)
    c = U.cols(*colors)
    for i, (n, ln, cl) in enumerate(((under, length * 0.62, 0.20), (locks * strands, length, 0.75), (int(under * 0.05), length * 1.25, 0.05))):
        fur.grow(o, fur.Groom(count=int(n * hs), length=ln, length_var=0.35, lift=lift, bend=0.6, frizz=0.10, curl_amp=curl, clump=cl, clump_size=spread, comb=down,
                              radius_root=0.0019, radius_tip=0.00022, color_fn=c, seed=11 + i), f"BallHair{i}", fm)
    return Vector((0, 0, 0.5)), 1.35


def fox(hs):
    return ball(hs, ("#C06A2C", "#FBE0C0"), 0.150, 120000, 1500, 0.034, 0.42, 0.10, 56)


def panda(hs):
    return ball(hs, ("#D9C9BE", "#FFFBF5"), 0.055, 200000, 900, 0.016, 0.62, 0.03, 40)


def cat(hs):
    return ball(hs, ("#A9C9BD", "#F2FBF4"), 0.095, 170000, 1900, 0.020, 0.22, 0.02, 46)


def wing(hs):
    K.reset()
    m = K.film("TWing", "#E9D8FF", "#F6C6EA", vein="#FFFFFF", glitter="#FFFFFF", alpha=0.45, rim=1.0, glow=0.25, sparkle=0.9, scale=48, iris=None)
    for i, (dx, dz, L, w) in enumerate(((0.55, 0.84, 0.95, 0.30), (0.95, 0.10, 0.78, 0.24), (0.80, -0.50, 0.55, 0.18))):
        d = Vector((dx, 0, dz)).normalized()
        o = K.petal(f"TW{i}", (-0.35, 0.02 * i, 0.38), Vector((-0.35, 0.02 * i, 0.38)) + d * L, w, a=0.6, b=0.38, cup=0.12, bow=0.08, nu=19, nv=44)
        o.data.materials.append(m)
    return Vector((0.02, 0, 0.62)), 1.25


def cloth(hs):
    K.reset()
    m = U.velvet("TCloth", "#C77FA6", grain=0.5, scale=95, sss=0.10, sheen=0.8, rough=0.75)

    def fn(u, v):
        x = (u - 0.5) * 1.15
        f = 0.07 * math.sin(11 * u + 1.2 * v) * v ** 0.7 + 0.03 * math.sin(23 * u + 2 * v) * v
        return (x * (0.75 + 0.35 * v), -0.20 * math.cos(x * 2.2) + f, 1.02 - 0.95 * v)
    K.sheet("TCape", fn, m, nu=180, nv=90, thick=0.02)
    g = K.mat("TGold", "#E0A64A", metal=0.9, rough=0.28)
    K.tube("THem", [Vector(fn(u, 0.93)) + Vector((0, -0.018, 0)) for u in np.linspace(0.02, 0.98, 90)], 0.0055, g)
    return Vector((0, 0, 0.53)), 1.25


def jar(hs):
    mod = creatures.load("vera")
    K.reset()
    mod._jar(K.mat("TGold", "#E0A64A", metal=0.9, rough=0.28))
    return Vector((0, 0, 0.32)), 0.82


def butterfly(hs):
    mod = creatures.load("chichiro")
    K.reset()
    K.put(mod._butterfly(), Matrix.Rotation(math.radians(20), 4, "Z"))
    return Vector((0, 0, 0.03)), 0.66


SET = [("fox", fox, "狐狸長毛"), ("panda", panda, "熊貓短絨"), ("cat", cat, "貓咪絲滑毛"), ("wing", wing, "妖精透翼"),
       ("cloth", cloth, "披風織物"), ("jar", jar, "玻璃燈瓶"), ("butterfly", butterfly, "發光蝴蝶")]


def sheet():
    from PIL import Image, ImageDraw, ImageFont
    import compare_look as CL
    S = 360
    W = Image.new("RGB", (S * 7, S + 130), (255, 248, 240))
    d = ImageDraw.Draw(W)
    f = lambda s: ImageFont.truetype(CL.FONT, s)
    d.text((24, 14), "LUMI 材質測試", font=f(36), fill=(74, 56, 80))
    for i, (n, _, lab) in enumerate(SET):
        dark = n in ("jar", "butterfly", "wing")
        bg = CL.grad(S, S, *(((40, 36, 84), (70, 60, 118)) if dark else ((222, 236, 246), (246, 236, 224)))).convert("RGBA").resize((S, S))
        im = Image.open(os.path.join(TMP, f"mat_{n}.png")).convert("RGBA").resize((S, S), Image.LANCZOS)
        bg.alpha_composite(im)
        W.paste(bg.convert("RGB"), (i * S, 70))
        d.text((i * S + 18, S + 80), lab, font=f(28), fill=(74, 56, 80))
    p = os.path.join(ROOT, "art", "renders", "_material_test.png")
    W.save(p, optimize=True)
    print("->", os.path.relpath(p, ROOT), W.size)


def main():
    res, spp = (int(v) for v in (sys.argv[1:3] + ["480", "48"][len(sys.argv) - 1:]))
    for n, fn, _ in SET:
        p = os.path.join(TMP, f"mat_{n}.png")
        if os.path.exists(p):
            continue
        RS.setup(res, spp)
        c, size = fn(1.0)
        U.lights(c, **creatures.load("fiona").LIGHT)
        bpy.context.view_layer.update()
        cam = scene.camera(loc=(0, -10, 1), target=tuple(c), lens=70)
        scene.set_camera(cam, tuple(c), 12, -18, 6, ortho_scale=size)
        scene.render_to(p)
        print(n, "ok", flush=True)
    sheet()


if __name__ == "__main__":
    main()
