"""CHICHIRO - round little rucksack traveller with a light butterfly, from the
user's reference #2.

Its own things only: the sage canvas rucksack with cream lily and flower charm,
the vine collar of felt leaves and the glowing blue butterfly."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import candy, face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, GR, GRT = "#E2CBB0", "#FFF8EA", "#6F5F5B", "#A8948A"
HEAD, R = (0, -0.26, 1.395), (0.655, 0.540, 0.535)
FACE = dict(
    eye_sep=0.290, eye_y=0.012, eye_r=0.113, eye_sx=0.97, eye_sy=1.04, eye_depth=0.62, eye_embed=0.26, eye_toe=0.42,
    pupil_r=0.72, iris_r=1.0, highlights=((0.02, 0.50, 0.15, 1.0), (0.34, 0.26, 0.06, 1.0), (-0.20, -0.52, 0.05, 1.0)),
    nose_y=-0.118, nose_size=0.057, mouth_y=-0.232, mouth_w=0.180, mouth_h=0.30, teeth=False, brows=False,
    cheek_x=0.36, cheek_y=-0.20, cheek_r=0.10, plate_a=0.50, plate_b=0.38, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#3E1D10", iris_light="#9A4C24", ring="#1A0B07", pupil="#050304", skin="#EAD5C0", nose_col="#7A5E57", line_w=0.0040)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-1, 2, 5), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, 8, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, -10, -4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "chi_wonder", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("chi_wonder", dict(eyes="open", mouth="open", brows="none", blush=0.4))
CLOSEUP = (1.42, 1.90)
SHOT = dict(yaw=30, pitch=4, size=2.24, crop=None)
LIGHT = dict(key=385, fill=68, rim=1500, top=324, world=0.28, key_col="#FFEAD2", fill_col="#E4ECFF",
             rim_l="#FFE0B8", rim_r="#FFE6C8", top_col="#FFF1DE", sky="#EEF0FF", ground="#EAD2B6")


def _butterfly():
    """Glass butterfly of light: four veined wings, bright rims, fine antennae.
    Built upright in the XZ plane round the origin."""
    wing = K.film("ChiWing", "#D2EEFF", "#6DB6FA", vein="#F4FDFF", glitter="#FFFFFF", alpha=0.40, rim=1.0, glow=0.70, sparkle=0.95, scale=40)
    line = K.mat("ChiVein", "#E9FAFF", emit=2.6, ecol="#D4F2FF")
    obs = []
    for s in (-1, 1):
        for q, (dx, dz, L, w, a, b) in enumerate(((0.84, 0.86, 0.290, 0.092, 0.66, 0.40), (0.72, -0.74, 0.205, 0.070, 0.55, 0.36))):
            d = Vector((s * dx, -0.10, dz)).normalized()
            base = Vector((s * 0.006, 0, 0.018 if q == 0 else -0.012))
            o = K.petal(f"ChiW{s}{q}", base, base + d * L, w, normal=(0, -1, 0), a=a, b=b, cup=0.10, bow=-s * (0.06 if q == 0 else -0.05), nu=17, nv=34)
            o.data.materials.append(wing)
            obs.append(o)
            side = Vector((-d.z, 0, d.x))
            for i, u in enumerate((-0.62, -0.25, 0.12, 0.50)):         # veins run from the root to the rim
                e = base + d * L * (0.93 - 0.24 * abs(u) ** 1.4) + side * (w * u * 0.95)
                m = base + d * L * 0.45 + side * (w * u * 0.62)
                obs.append(K.tube(f"ChiVn{s}{q}{i}", [base, m + Vector((0, -0.010, 0)), e], 0.0021, line, radii=[1.3, 1, 0.5]))
            rim = []                                                     # luminous outline
            top = (a / (a + b)) ** a * (b / (a + b)) ** b
            for t in np.linspace(0.02, 1, 30):
                rim.append((t, 1))
            for t in np.linspace(0.985, 0.02, 30):
                rim.append((t, -1))
            pts = []
            for t, u in rim:
                n = Vector((0, -1, 0)) - d * Vector((0, -1, 0)).dot(d)
                sd = d.cross(n.normalized())
                pts.append(base + d * (L * t) + sd * (-s * (0.06 if q == 0 else -0.05) * L * math.sin(math.pi * t)) + sd * (u * w * (t ** a) * (max(0, 1 - t) ** b) / top))
            obs.append(K.tube(f"ChiRim{s}{q}", pts, 0.0027, line))
    body = U.ellipsoid("ChiBfBody", (0, -0.004, 0.0), (0.0085, 0.0085, 0.052), seg=20, rings=14)
    body.data.materials.append(line)
    obs.append(body)
    for s in (-1, 1):
        obs.append(K.tube(f"ChiAnt{s}", [(0, 0, 0.048), (s * 0.010, -0.004, 0.095), (s * 0.022, -0.006, 0.135)], 0.0018, line, radii=[1, .8, .7]))
        b = geo.uv_sphere(f"ChiAntB{s}", r=0.0048, seg=12, rings=8, loc=(s * 0.022, -0.006, 0.137))
        b.data.materials.append(line)
        obs.append(b)
    for o in obs:
        o.lightgroup = U.RIM_GROUP
    obs += [K.lamp("ChiGlow", (0, -0.03, 0.02), 4.2, "#7DC0FF", 0.10), K.lamp("ChiGlowB", (0, 0.10, 0.06), 2.6, "#7DC0FF", 0.10), K.halo("ChiHalo", (0, 0.03, 0.02), 0.34, "#8CC8FF", 1.0, power=2.0, alpha=0.20)]
    return obs


def _lily(r):
    """Cream star lily that is tucked under the lid of the rucksack."""
    m = K.blade_mat("ChiLily", "#F0DDB4", "#FFF9EA", glow=0.05, alpha=1.0)
    g = K.mat("ChiLilyHeart", "#D9B04E", rough=0.6, sss=0.2)
    obs = []
    for k, (n, el, L) in enumerate(((6, 0.95, 1.0), (5, 1.25, 0.82))):
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * k) / n
            d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
            o = K.petal(f"ChiLilyP{k}{i}", d * r * 0.05, d * r * L, r * 0.27, normal=Vector((-math.cos(a) * math.sin(el), -math.sin(a) * math.sin(el), math.cos(el))), a=0.75, b=0.75, cup=0.45, curl=-0.35)
            o.data.materials.append(m)
            obs.append(o)
    for i in range(5):
        a = 2 * math.pi * i / 5
        obs.append(K.tube(f"ChiStamen{i}", [(0, 0, 0), (math.cos(a) * r * .10, math.sin(a) * r * .10, r * .55)], r * 0.018, g))
    return obs


def _charm():
    """Little yellow flower knot with buds on the rucksack pocket."""
    y, p, g = K.mat("ChiCharmY", "#F0CC62", rough=0.55, sss=0.25), K.mat("ChiCharmP", "#EFA4A0", rough=0.55, sss=0.3), K.mat("ChiCharmG", "#7FA35A", rough=0.55, sss=0.2)
    obs = []
    for i in range(5):
        a = 2 * math.pi * i / 5 + 0.3
        o = K.petal(f"ChiCh{i}", (0, 0, 0), (math.cos(a) * 0.060, -0.012, math.sin(a) * 0.060), 0.026, b=0.35, cup=0.35)
        o.data.materials.append(y)
        obs.append(o)
    c = geo.uv_sphere("ChiChC", r=0.015, seg=16, rings=10, loc=(0, -0.016, 0))
    c.data.materials.append(K.mat("ChiCharmO", "#C98A2E", rough=0.5))
    obs.append(c)
    for i, (x, z, m, r) in enumerate(((0.070, 0.045, p, .014), (0.085, 0.010, y, .012), (0.060, 0.075, p, .011), (-0.030, 0.085, p, .013), (-0.055, 0.105, p, .010))):
        b = geo.uv_sphere(f"ChiBud{i}", r=r, seg=14, rings=10, loc=(x, -0.010, z))
        b.data.materials.append(m)
        obs.append(b)
    for i, (dx, dz) in enumerate(((0.075, -0.060), (0.020, -0.090), (-0.050, -0.070), (-0.085, 0.010))):
        o = U.leaf(f"ChiChL{i}", (dx * .2, 0.004, dz * .2), (dx, -0.010, dz), 0.018, cup=0.3)
        o.data.materials.append(g)
        obs.append(o)
    return obs


def _pack(rg):
    """Canvas rucksack: soft box with pleats, lid, piping, pocket and straps."""
    can = U.velvet("ChiCanvas", "#7FA193", attr="skin_col", grain=0.5, scale=130, sss=0.06, sheen=0.35, sheen_tint="#E6F2EA", rough=0.78, bump=0.005)
    pipe = U.velvet("ChiPiping", "#71897A", grain=0.4, scale=130, sss=0.05, sheen=0.3, rough=0.75)
    obs = []

    def box(n, c, r, e=0.55, pleat=0.0, seg=96, ring=64):
        def sh(v):
            f = lambda q: max(abs(q), 1e-3) ** (e - 1)
            k = 1 + pleat * math.sin(9 * v.z + 2.0 * v.x) * math.sin(5 * math.atan2(v.y, v.x))
            return (f(v.x) * k, f(v.y) * k, f(v.z))
        o = U.ellipsoid(n, c, r, sh, seg=seg, rings=ring)
        co, _, _ = geo.mesh_arrays(o)
        w = (0.5 + 0.5 * np.sin(co[:, 2] * 9 + 2 * np.sin(co[:, 0] * 8)))[:, None] * 0.35 + 0.3 * fur.smoothstep(c[2] - r[2], c[2] + r[2], co[:, 2])[:, None]
        U.paint(o, candy.cloth(rg.fit, lin("#3F5B56") * (1 - w) + lin("#7F9890") * w, (0.09, 0.012, 0.012)))
        o.data.materials.append(can)
        obs.append(o)
        return o
    box("ChiPackBody", (0, 0, 0), (0.215, 0.165, 0.330), pleat=0.030)
    box("ChiPackLid", (0, 0.010, 0.235), (0.232, 0.185, 0.115), e=0.70, pleat=0.018)
    box("ChiPackPocket", (0.0, 0.150, -0.130), (0.150, 0.060, 0.125), e=0.62, pleat=0.03)
    box("ChiPackSideP", (0.205, 0.0, -0.140), (0.055, 0.115, 0.120), e=0.62, pleat=0.03)
    for z, k in ((0.150, 1.085), (-0.030, 1.03)):
        ring = [(math.copysign(abs(math.cos(a)) ** 0.55, math.cos(a)) * 0.215 * k, math.copysign(abs(math.sin(a)) ** 0.55, math.sin(a)) * 0.165 * k, z + 0.010 * math.sin(3 * a)) for a in np.linspace(0, 6.283, 41)[:-1]]
        obs.append(K.tube(f"ChiPipe{z}", ring, 0.0075, pipe, cyclic=True))
    for x in (-0.11, 0.11):                       # closing straps over the lid with little toggles
        obs.append(K.tube(f"ChiBelt{x}", [(x, -0.02, 0.352), (x, 0.13, 0.320), (x, 0.200, 0.230), (x, 0.200, 0.080), (x, 0.206, -0.02)], 0.012, pipe))
        t = geo.uv_sphere(f"ChiTog{x}", r=0.017, seg=16, rings=10, loc=(x, 0.214, -0.02))
        t.data.materials.append(K.mat("ChiToggle", "#C9A469", rough=0.5, sss=0.1))
        obs.append(t)
    return obs


def build(pose="idle", expr=None, seed=311, hair_scale=1.0, props=True):
    rg = K.Rig("chichiro", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)
    handm = U.velvet("ChiHand", "#B9806C", grain=0.25, sss=0.5, sss_radius=(1.0, 0.42, 0.28), rough=0.52)

    # ---------------------------------------------------------------- head: very wide, two white muzzle puffs
    def shape(c):
        f = c.y < 0
        pf = math.exp(-(((abs(c.x) - 0.180) / 0.170) ** 2 + ((c.z + 0.380) / 0.170) ** 2)) if f else 0
        br = math.exp(-((c.x / 0.20) ** 2 + ((c.z + 0.10) / 0.24) ** 2)) if f else 0
        ck = math.exp(-(((abs(c.x) - 0.80) / 0.40) ** 2 + ((c.z + 0.34) / 0.36) ** 2))
        chin = math.exp(-((c.x / 0.18) ** 2 + ((c.z + 0.60) / 0.10) ** 2)) if f else 0
        return (1 + 0.09 * ck, 1 + 0.27 * pf + 0.09 * br + 0.09 * ck + 0.05 * chin, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.975, iris_off=(0.0, 0.016), sclera="#D9C6B8", rim=("#3B211A", 0.0030, 0, 360), ink="#6A4A40",
                         lash=1, lash_w=0.0050, lash_len=0.0, mouth_map={"open": "cub", "grin": "cub", "smile": "wcat", "cat": "wcat"}, cub_w=0.22, o_scale=0.45,
                         mouth_in="#B4594F", tongue="#EE8A7E", lip="#A8675A")

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.020 * np.sin(p[:, 0] * 37 + p[:, 2] * 19)
        r, t = K.fullc(p, "#C6A688", "#F2DDC4")
        side = fur.smoothstep(0.30, 0.52, ax + w) * fur.smoothstep(-0.08, 0.16, y) * 0.75            # tan grey temples
        r, t = K.tint(r, t, side, "#A08674", "#D9BFA4")
        low = np.maximum(fur.smoothstep(0.0, -0.16, y + w), np.exp(-(((ax - 0.13) / 0.16) ** 2 + ((y + 0.18) / 0.13) ** 2)))
        r, t = K.tint(r, t, low, CR, CRT)
        st = fur.smoothstep(0.155, 0.075, ax + 0.6 * w - 0.10 * np.clip(y - 0.15, 0, 0.3)) * fur.smoothstep(-0.09, 0.05, y)
        st = st * (z > -0.5) * (0.90 + 0.10 * np.sin(p[:, 0] * 90 + 3 * np.sin(p[:, 2] * 9)))                      # streaky slate blaze
        r, t = K.tint(r, t, np.clip(st, 0, 1), GR, GRT)
        for s in (-1, 1):                                                                             # brow marks
            bx, by = x - s * 0.185, y - 0.225
            u, v = bx * 0.80 + s * by * 0.60, -s * bx * 0.60 + by * 0.80
            r, t = K.tint(r, t, np.exp(-((u / 0.026) ** 2 + (v / 0.046) ** 2)) * 1.25 * (z > -0.5), "#4E403C", "#75635B")
        ring = np.exp(-(((ax - 0.29) / 0.16) ** 2 + ((y - 0.130) / 0.050) ** 2)) * 0.45
        r, t = K.tint(r, t, ring, "#B08F74", "#E2C8AA")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.20 * face.blush, "#EFB08E", "#FFD8BE")
        return K.vary(r, t, rng)
    hf = rg.head_coat(hcol, 0.110, front=0.36, cheek=0.45, locks=2700, strands=50, lift=0.22)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)
    wm = K.mat("ChiWhisker", "#FFE9C4", rough=0.4, emit=0.15)
    for s in (-1, 1):
        for i in range(6):
            a, n = face.on_face(s * (0.13 + 0.016 * (i % 3)), -0.165 - 0.022 * i, 0.0)
            L = 0.46 - 0.03 * abs(i - 2)
            rg.add("head", K.whisker(f"ChiWh{s}{i}", a, a + Vector((s * L, -0.16 + 0.03 * i, 0.16 - 0.075 * i)), wm, bow=0.13, r=0.0015))
        for i in range(5):                                        # whisker dots on the puffs
            a, n = face.on_face(s * (0.095 + 0.028 * (i % 3)), -0.150 - 0.030 * (i // 3), 0.004)
            d = geo.uv_sphere(f"ChiDot{s}{i}", r=0.0042, seg=8, rings=6, loc=tuple(a))
            d.data.materials.append(K.mat("ChiDotM", "#8A6654", rough=0.6))
            rg.add("head", d)

    esk = U.velvet("ChiEarSkin", "#E0A080", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.40, 0.25))
    for s in (-1, 1):
        e = K.round_ear(f"ChiEar{s}", 0.142, 0.048, 0.056, "#A48A7C", "#E08A6A", esk, inset=0.72)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#9A8074", "#EAD3BC"), lambda p, n: np.c_[p[:, 0] * 3, p[:, 0] * 0, p[:, 2] - 0.06], 0.030, under=34000, locks=0, lift=0.45,
                     density=lambda p, n: fur.smoothstep(-0.80, -0.35, n[:, 1]) * np.clip((np.hypot(p[:, 0], p[:, 2] - 0.116) - 0.082) / 0.02, 0, 1) + (n[:, 1] > 0) * 1.0)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.515, 0.02, 0.255))) @ Euler((math.radians(-4), math.radians(s * 52), math.radians(-s * 10))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef, "head", "y", s * 8.0, to=M_)
        rg.relief("earL" if s < 0 else "earR", f"Ear{s}", lift=0.004, bulge=0.03)

    # ---------------------------------------------------------------- body: egg shaped, cream belly
    def bcol(p, n, rng):
        r, t = K.fullc(p, CR, CRT)
        back = fur.smoothstep(-0.02, 0.22, p[:, 1] + 0.10 * np.sin(p[:, 2] * 9)) * fur.smoothstep(0.10, 0.45, p[:, 2])
        r, t = K.tint(r, t, back * 0.8, "#A38C7C", "#DCC4AC")
        return K.vary(r, t, rng)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    body = U.ellipsoid("ChiBody", (0, 0.02, 0.505), (0.650, 0.570, 0.490), lambda c: (1 - 0.12 * max(0, c.z), 1 - 0.08 * max(0, c.z) + 0.05 * max(0, -c.z), 1 - 0.10 * max(0, -c.z - 0.3)))
    rg.skin(body, bcol)
    bf = rg.coat(body, "BodyFur", bcol, down, 0.095, under=260000, locks=2100, strands=50, spread=0.020, lift=0.24, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    at0 = Vector((0.0, -0.800, 0.690))                              # where the butterfly floats
    acol = U.cols("#7E6A62", "#C2AA9A")
    for s, at, aim, back in ((-1, (-0.215, -0.665, 0.600), (0.80, -0.52, 0.10), (-0.35, -0.35, 1)), (1, (0.215, -0.665, 0.600), (-0.80, -0.52, 0.10), (0.35, -0.35, 1))):
        at = Vector(at)
        w = at - Vector(aim).normalized() * 0.075
        arm = K.limb(f"ChiArm{s}", [(s * 0.46, -0.08, 0.80), (s * 0.52, -0.34, 0.68), tuple(w)], [0.150, 0.150, 0.092], U.velvet("ChiArmSkin", GR, grain=0.2))
        af = rg.coat(arm, f"ArmFur{s}", acol, lambda p, n, a=Vector((-s * 0.5, -0.6, -0.25)): np.tile(np.array(a), (len(p), 1)), 0.090, under=70000, locks=560, strands=46, spread=0.018, lift=0.28)
        hd = K.paw(f"ChiHand{s}", at, aim, back, 0.078, 4, handm, long=0.60, fan=0.34, curl=0.45)
        hz = K.fuzz(rg, hd, U.cols("#A87058", "#E0B49A"), length=0.010)
        rg.joint(f"Arm{s}", (s * 0.44, -0.05, 0.80), [arm] + af + hd + hz, "body", "x", 6.0)
        rg.relief("handL" if s < 0 else "handR", f"Arm{s}", hd, hz, lift=0.02, bulge=0.05)
        ft = K.paw(f"ChiFoot{s}", (s * 0.265, -0.400, 0.066), (s * 0.22, -1, -0.08), (0, 0, 1), 0.112, 5, handm, long=0.36, fan=0.40, curl=0.16, thick=0.72)
        fz = K.fuzz(rg, ft, U.cols("#A87058", "#E0B49A"), length=0.010)
        rg.joint(f"Foot{s}", (s * 0.265, -0.24, 0.10), ft + fz, "feet")
        rg.relief("footL" if s < 0 else "footR", f"Foot{s}", ft, fz, lift=0.02, bulge=0.05)

    sp = [(0.02, 0.44, 0.24), (0.08, 0.72, 0.17), (0.15, 0.98, 0.20), (0.22, 1.20, 0.30), (0.26, 1.34, 0.42)]
    tc, tcomb = K.plume("ChiTail", sp, [0.10, 0.130, 0.140, 0.110, 0.045], U.velvet("ChiTailSkin", GR, grain=0.2), res=0.022)
    tf = rg.coat(tc, "TailFur", U.cols("#6E5B54", "#BBA392"), tcomb, 0.175, under=110000, locks=900, strands=62, spread=0.022, lift=0.32, curl=0.10)
    rg.joint("Tail", sp[0], [tc] + tf, "body", "x", 9.0)

    # ---------------------------------------------------------------- collar of felt leaves on a vine
    felt = K.blade_mat("ChiFelt", "#8A9650", "#C9CB8E", glow=0.03, alpha=1.0)
    vine = K.mat("ChiVine", "#7C8A48", rough=0.6, sss=0.15)
    J = []
    neck = lambda a, k=1.0: Vector((math.cos(a) * 0.535 * k, 0.00 + math.sin(a) * 0.500 * k, 0.925 + 0.03 * math.sin(a)))
    for k in range(3):
        J.append(K.tube(f"ChiCol{k}", [neck(a) + Vector((0.014 * math.cos(7 * a + 2.1 * k), 0.014 * math.sin(7 * a + 2.1 * k), 0.016 * math.sin(9 * a + 2.1 * k))) for a in np.linspace(0, 6.283, 61)[:-1]], 0.0095, vine, cyclic=True))
    rnd = np.random.default_rng(4)
    for i in range(22):
        a = 2 * math.pi * i / 22 + rnd.uniform(-0.06, 0.06)
        o_, tn = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        d = (o_ * 0.85 - Vector((0, 0, 0.50)) + tn * rnd.uniform(-0.45, 0.45)).normalized()
        L = rnd.uniform(0.19, 0.275)
        f = K.petal(f"ChiLeaf{i}", neck(a) + o_ * 0.012, neck(a) + o_ * 0.030 + d * L, L * 0.25, normal=(o_ * 0.7 + Vector((0, 0, 0.7))), a=0.75, b=0.85, cup=-0.25, bow=rnd.uniform(-0.08, 0.08), curl=-0.10)
        f.data.materials.append(felt)
        J.append(f)
    rg.add("body", J)
    rg.relief("leaves", "body", J, lift=0.03, bulge=0.04)

    # ---------------------------------------------------------------- rucksack
    PM = Matrix.Translation((0.120, 0.720, 0.700)) @ Euler((math.radians(-9), math.radians(5), math.radians(-6))).to_matrix().to_4x4() @ Matrix.Scale(1.20, 4)
    pk = K.put(_pack(rg), PM)
    pk += K.put(_lily(0.255), PM @ Matrix.Translation((0.05, -0.03, 0.330)) @ Matrix.Rotation(math.radians(20), 4, "Y"))
    pk += K.put(_charm(), PM @ K.frame(Vector((0.268, -0.030, 0.000)), (1, -0.25, 0.1)))
    strap = U.velvet("ChiStrap", "#6E8878", grain=0.45, scale=130, sss=0.05, sheen=0.3, rough=0.78)
    for s in (-1, 1):
        x0 = PM @ Vector((s * 0.15, -0.14, 0.27))
        x1 = PM @ Vector((s * 0.17, -0.12, -0.27))
        t = K.tube(f"ChiStrap{s}", [x0, Vector((s * 0.36, 0.22, 1.02)), Vector((s * 0.520, -0.03, 0.965)), Vector((s * 0.660, -0.16, 0.80)), Vector((s * 0.695, -0.06, 0.60)), Vector((s * 0.600, 0.22, 0.46)), x1], 0.027, strap)
        me = bpy.data.meshes.new_from_object(t.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(t)
        o = bpy.data.objects.new(f"ChiStrapM{s}", me)
        geo.link(o)
        pk.append(o)
    rg.joint("Pack", tuple(PM @ Vector((0, -0.15, 0.25))), pk, "body", "x", 4.0)
    rg.relief("strap", "Pack", lift=0.02, bulge=0.03)
    rg.relief("lily", "Pack", lift=-0.02, bulge=0.05, depth=-0.30)
    rg.relief("pack", "Pack", pk, lift=0.03, bulge=0.10)
    if props:
        bf_ = K.put(_butterfly(), Matrix.Translation(at0) @ Matrix.Rotation(math.radians(6), 4, "Z") @ Matrix.Rotation(math.radians(-6), 4, "X") @ Matrix.Scale(1.0, 4))
        rg.place(bf_, at=(133.5, 219, 73))
        half = {s: [o for o in bf_ if o.name.startswith((f"ChiW{s}", f"ChiVn{s}", f"ChiRim{s}"))] for s in (-1, 1)}
        wl, wr = (rg.joint(n, tuple(at0), half[s]) for n, s in (("WingL", -1), ("WingR", 1)))
        rg.on["body"] = [o for o in rg.on["body"] if o not in (wl, wr)]
        bp = rg.joint("Butterfly", tuple(at0), [o for o in bf_ if o not in half[-1] + half[1]], "body", "z", 5.0)
        B.attach([wl, wr], bp)
        rg.relief("bflyL", "WingL", [o for o in bf_ if o.type != "LIGHT"], lift=0.0, bulge=0.02, depth=0.90, glow=1.0, group=U.RIM_GROUP)
        rg.relief("bflyR", "WingR", lift=0.0, bulge=0.02, depth=0.90, glow=1.0, group=U.RIM_GROUP)
    return rg.finish((0, -0.06, 0.95), center=(0.06, 0.12, 0.98))


def idle(A, ph, i):
    """The light butterfly beats its wings, flutters up and settles on the paws again."""
    up = (0.5 - 0.5 * math.cos(ph)) ** 1.4
    beat = math.sin(4 * ph)
    A.move("Butterfly", x=0.030 * math.sin(2 * ph), y=-0.020 * up, z=0.150 * up + 0.012 * beat)
    A.rot("WingL", z=-34 * (0.5 + 0.5 * beat) - 6)
    A.rot("WingR", z=34 * (0.5 + 0.5 * beat) + 6)
    A.rot("head", x=-7 * up, y=3 * math.sin(ph))
    for k in (-1, 1):
        A.rot(f"Arm{k}", x=-5 * up)
        A.rot(f"Ear{k}", y=k * 6 * math.sin(2 * ph + 0.4))
    A.rot("Pack", x=2 * math.sin(2 * ph))
    A.rot("Tail", x=6 * math.sin(ph - 0.6))
    A.glow("ChiGlow", 0.85 + 0.45 * up)
    A.blink(i in (13, 14))
