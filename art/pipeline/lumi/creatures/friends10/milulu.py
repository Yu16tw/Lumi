"""MILULU - lilac and cream cub with little curled horns, from the user's
reference #5.

Its own things only: the ribbed ram horns, the white daisy with two leaves, the
organza ribbon with bell and sapphire, the rose glitter wings and the pompom tail."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, LI, LIT = "#E8D3BA", "#FFF9EA", "#8468BE", "#C6B4F0"
HEAD, R = (0, -0.18, 1.300), (0.650, 0.545, 0.560)
FACE = dict(
    eye_sep=0.270, eye_y=0.000, eye_r=0.122, eye_sx=0.96, eye_sy=1.06, eye_depth=0.62, eye_embed=0.24, eye_toe=0.42,
    pupil_r=0.62, iris_r=1.0, highlights=((0.06, 0.40, 0.17, 1.0), (0.34, 0.14, 0.07, 1.0), (-0.26, -0.46, 0.055, 1.0)),
    nose=False, mouth_y=-0.232, mouth_w=0.152, mouth_h=0.66, teeth=False, brows=False,
    cheek_x=0.400, cheek_y=-0.140, cheek_r=0.150, plate_a=0.52, plate_b=0.42, plate_cy=-0.12, plate_edge=0.30, plate_soft=1.0,
    iris="#3E2018", iris_light="#8A5038", ring="#1C0D09", pupil="#050304", skin="#F4E2D6", line_w=0.0050)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(0, 1, 2), sq=(1, 1, 1)),
    "happy": dict(h=0.30, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(14, -8, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, 12, 4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "mil_laugh", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("mil_laugh", dict(eyes="open", mouth="open", brows="none", blush=1.2))
CLOSEUP = (1.36, 1.95)
SHOT = dict(yaw=-15, pitch=5, size=2.50, crop=None)
LIGHT = dict(key=407, fill=76, rim=1400, top=342, world=0.31, key_col="#FFF0E0", fill_col="#EDE4FF",
             rim_l="#FFE2C4", rim_r="#FFE8CE", top_col="#FFF4EA", sky="#F0EEFF", ground="#EFDDD0")


def _horn(side):
    """Small ram horn: ribbed spiral that curls outward. Root at the origin."""
    m = U.velvet("MilHorn", "#D9B9AC", attr="skin_col", grain=0.35, scale=70, sss=0.45, sss_radius=(1.0, 0.55, 0.42), sheen=0.15, rough=0.48, bump=0.006)
    pts, W = [], []
    for t in np.linspace(0, 1, 15):
        a = math.radians(-78 + 300 * t)                 # spiral in the XZ plane
        r = 0.092 * (1 - 0.62 * t)
        pts.append((side * (0.020 + (math.cos(a) * r - math.cos(math.radians(-78)) * 0.092)), -0.120 * t, 0.115 + math.sin(a) * r))
        W.append(0.094 * (1 - 0.58 * t ** 1.2))
    pts = [(0, 0, -0.06), (side * 0.002, 0, -0.01)] + pts
    W = [0.108, 0.102] + W
    o = K.sweep(f"MilHornM{side}", pts, W, m, nu=48, nv=200, dent=lambda a, t: 1 + 0.075 * abs(math.sin(15 * t)) ** 0.7 - 0.03, up=(0, 1, 0))
    co, _, _ = geo.mesh_arrays(o)
    at = np.array([d.value for d in o.data.attributes["wt"].data])
    k = (np.abs(np.sin(15 * at)) ** 0.7)[:, None]
    base = lin("#C8A49A") * (1 - at[:, None]) + lin("#F0D9C8") * at[:, None]
    U.paint(o, base * (0.62 + 0.42 * k))
    return o


def _daisy(r):
    """Single white daisy: eleven spoon petals, button heart, two leaves."""
    w = K.blade_mat("MilPetal", "#E6D8CE", "#FFFFFF", glow=0.04, alpha=1.0, vein=0.05, edge=0.2)
    y = K.mat("MilHeart", "#F2A818", rough=0.6, sss=0.25)
    obs = []
    for i in range(11):
        a = 2 * math.pi * i / 11
        d = Vector((math.cos(a), -0.22 - 0.06 * math.sin(4 * i), math.sin(a)))
        o = K.petal(f"MilP{i}", d * r * 0.12, d * r * (1 + 0.04 * math.sin(3 * i)), r * 0.215, a=0.95, b=0.26, cup=0.26, curl=-0.08)
        o.data.materials.append(w)
        obs.append(o)
    c = U.ellipsoid("MilDaisyC", (0, -r * 0.16, 0), (r * 0.24, r * 0.15, r * 0.24), lambda c: (1, 1 + 0.12 * math.sin(18 * c.x) * math.sin(18 * c.z), 1), seg=48, rings=30)
    c.data.materials.append(y)
    obs.append(c)
    g = K.mat("MilLeafM", "#7DB455", rough=0.5, sss=0.25)
    for i, (dx, dz, L) in enumerate(((-0.95, -0.55, 1.35), (-0.45, -1.0, 1.15))):
        d = Vector((dx, 0.10, dz)).normalized()
        o = K.petal(f"MilLeaf{i}", d * r * 0.35, d * r * L, r * 0.26, a=0.75, b=0.60, cup=0.25)
        o.data.materials.append(g)
        obs.append(o)
    return obs


def _collar(gold):
    """Sheer ribbon bow behind a round bell with a sapphire drop."""
    org = K.film("MilOrganza", "#F6B8C0", "#FFDCE0", vein="#FFF2F2", glitter="#FFFFFF", alpha=0.62, rim=0.5, glow=0.08, sparkle=0.4, scale=70)
    obs = []
    for s in (-1, 1):
        for i, (dx, dz, L, w) in enumerate(((1.0, 0.16, 0.245, 0.052), (0.95, 0.45, 0.185, 0.040), (0.90, -0.42, 0.190, 0.034))):
            d = Vector((s * dx, -0.16, dz)).normalized()
            o = K.petal(f"MilBow{s}{i}", (s * 0.02, 0.012, 0.0), Vector((s * 0.02, 0.012, 0.0)) + d * L, w, a=0.55, b=0.34, cup=0.55 if i == 0 else 0.35, bow=-s * 0.08)
            o.data.materials.append(org)
            obs.append(o)
    c0 = Vector((0, -0.055, -0.022))
    bell = U.ellipsoid("MilBell", c0, (0.076, 0.074, 0.076), seg=64, rings=40)
    bell.data.materials.append(gold)
    obs.append(bell)
    for z, k in ((0.006, 1.0), (-0.010, 0.995)):
        obs.append(K.tube(f"MilBellR{z}", [c0 + Vector((math.cos(a) * 0.0775 * k, math.sin(a) * 0.0755 * k, z)) for a in np.linspace(0, 6.283, 49)[:-1]], 0.0042, gold, cyclic=True))
    dk = K.mat("MilSlot", "#24160A", rough=0.6)
    obs.append(K.tube("MilBellCut", [c0 + Vector((math.sin(a) * 0.074, -math.cos(a) * 0.072, -0.026)) for a in np.linspace(-0.75, 0.75, 19)], 0.0055, dk, radii=[1.4] + [0.7] * 17 + [1.4]))
    obs.append(K.tube("MilBellLoop", [c0 + Vector((math.cos(a) * 0.016, 0, 0.080 + math.sin(a) * 0.016)) for a in np.linspace(0, 6.283, 15)[:-1]], 0.0055, gold, cyclic=True))
    # square sapphire in a claw setting
    m = [K.crystal_mat("MilSapA", "#2E7BE0", 0.45), K.crystal_mat("MilSapB", "#7FC2FF", 0.75), K.crystal_mat("MilSapC", "#1A4FC0", 0.30)]
    q = 0.036
    v = [(0, -0.020, 0)] + [(math.cos(a) * q * .55, -0.018, math.sin(a) * q * .55) for a in np.arange(8) * math.pi / 4] + [(math.cos(a) * q * (1.22 if i % 2 == 0 else 1.0), -0.002, math.sin(a) * q * (1.22 if i % 2 == 0 else 1.0)) for i, a in enumerate(np.arange(8) * math.pi / 4)] + [(0, 0.022, 0)]
    f = [(0, 1 + (i + 1) % 8, 1 + i) for i in range(8)] + [(1 + i, 1 + (i + 1) % 8, 9 + (i + 1) % 8, 9 + i) for i in range(8)] + [(9 + i, 9 + (i + 1) % 8, 17) for i in range(8)]
    me = bpy.data.meshes.new("MilSap")
    me.from_pydata(v, [], f)
    for x in m:
        me.materials.append(x)
    for p in me.polygons:
        p.material_index = (p.index * 2 + p.index // 8) % 3
    g = bpy.data.objects.new("MilSapphire", me)
    geo.link(g)
    gc = c0 + Vector((0.018, -0.024, -0.150))
    J = K.put([g], Matrix.Translation(gc))
    obs += J
    obs.append(K.tube("MilSapRing", [gc + Vector((math.cos(a) * 0.044 * (1 + 0.10 * math.cos(4 * a)), 0.002, math.sin(a) * 0.044 * (1 + 0.10 * math.cos(4 * a)))) for a in np.linspace(0, 6.283, 33)[:-1]], 0.0040, gold, cyclic=True))
    obs.append(K.tube("MilSapLink", [c0 + Vector((0.004, -0.010, -0.074)), gc + Vector((0, 0, 0.046))], 0.0036, gold))
    obs.append(K.halo("MilSapHalo", gc, 0.085, "#6FB4FF", 1.1, power=2.2, alpha=0.22))
    return obs


def build(pose="idle", expr=None, seed=811, hair_scale=1.0, props=True):
    rg = K.Rig("milulu", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale, ambient=0.060)
    gold = K.mat("MilGold", "#DDA63C", metal=1.0, rough=0.22, emit=0.08, ecol="#FFC050")
    pink = U.velvet("MilPink", "#E8B4AE", grain=0.25, sss=0.55, sss_radius=(1.0, 0.45, 0.38), rough=0.5)

    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.34) ** 2 + ((c.z + 0.26) / 0.150) ** 2)) if f else 0                 # soft beak-like muzzle roll
        ck = math.exp(-((c.z + 0.32) / 0.42) ** 2)
        chin = math.exp(-((c.x / 0.30) ** 2 + ((c.z + 0.62) / 0.16) ** 2)) if f else 0
        return (1 + 0.09 * ck, 1 + 0.18 * mz + 0.05 * ck + 0.05 * chin, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.93, iris_off=(-0.02, 0.0), sclera="#F2E8E6", rim=("#4A2A2A", 0.0036, 0, 360), ink="#5A3434",
                         lash=2, lash_w=0.0062, lash_len=0.14, mouth_map={"open": "moon", "grin": "moon", "smile": "arc", "cat": "arc"}, o_scale=0.50,
                         mouth_in="#5C1518", tongue="#EE6A6E", lip="#7A4040", tongue_w=0.62)
    # rosy muzzle with two nostrils
    mm = U.velvet("MilMuzzle", "#F2BFB4", grain=0.20, sss=0.6, sss_radius=(1.0, 0.45, 0.35), rough=0.45)
    dk = K.mat("MilNostril", "#B4605C", rough=0.6, sss=0.3)
    nos = []
    for s in (-1, 1):
        q, n = face.on_face(s * 0.070, -0.118, 0.004)
        o = U.ellipsoid(f"MilNos{s}", (0, 0, 0), (0.019, 0.013, 0.006), seg=20, rings=12)
        o.data.transform(Matrix.Translation(q) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Rotation(s * 0.5, 4, "Z"))
        o.data.materials.append(dk)
        nos.append(o)
        face.features.append((q, 0.022, 0.030))

    def muzzle(x, y):
        return fur.smoothstep(1.10, 0.75, np.sqrt((x / 0.185) ** 2 + ((y + 0.138) / 0.080) ** 2))

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.03 * np.sin(p[:, 0] * 23 + p[:, 2] * 17)
        r, t = K.fullc(p, CR, CRT)
        back = np.maximum(fur.smoothstep(-0.30, -0.62, z + 0.7 * w), fur.smoothstep(0.42, 0.56, ax + w) * fur.smoothstep(-0.40, -0.08, y))
        r, t = K.tint(r, t, back, LI, LIT)
        r, t = K.tint(r, t, muzzle(x, y) * (z > -0.5) * 0.75, "#F2C6B8", "#FFE4D8")
        for s in (-1, 1):                                                 # lilac brow ticks
            u, v = (x - s * 0.225) * 0.95 - s * (y - 0.225) * 0.30, s * (x - s * 0.225) * 0.30 + (y - 0.225) * 0.95
            r, t = K.tint(r, t, np.exp(-((u / 0.036) ** 2 + (v / 0.014) ** 2)) * 1.1 * (z > -0.5), "#C79ABE", "#E3BCD8")
        ck = U.cheeks(face, p, soft=(0.10, 1.10), sx=0.85) * 0.62 * min(1.3, face.blush)
        r, t = K.tint(r, t, ck, "#F48A9C", "#FFB0B8")
        return K.vary(r, t, rng, 0.05)

    def ml(p, n):
        x, y, z = face.plate_coords(p)
        return 1 - 0.80 * muzzle(x, y) * (z > -0.5)
    S0 = rg.surf(head)
    fl_at, fl_n = S0.cast(rg.H, (-0.62, -0.46, 0.60))
    hf = rg.head_coat(hcol, 0.150, front=0.40, cheek=0.45, locks=2500, strands=58, spread=0.022, lift=0.28, len_fn=ml, spots=((fl_at, 0.03, 0.08),))
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs, nos)
    if rg.hero() and rg.fit.face_pic:                          # the nostrils are part of the everyday face of the picture
        for o in nos:
            for l in (rg.bd.extra, rg.on["head"]):
                l.remove(o)
            bpy.data.objects.remove(o)

    # ---------------------------------------------------------------- ears, horns, daisy
    esk = U.velvet("MilEarSkin", "#D8B4C4", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.42, 0.35))
    for s in (-1, 1):
        e = K.ear(f"MilEar{s}", 0.200, 0.40, 0.060, 0.080, esk, sharp=2.9)
        c0, n0, _ = geo.mesh_arrays(e)
        rim_ = np.abs(c0[:, 0]) / (0.200 * np.clip(1.02 - (c0[:, 2] / 0.40) ** 2.9, 0.05, 1) ** 0.72)
        inn = (fur.smoothstep(0.1, -0.5, n0[:, 1]) * fur.smoothstep(0.92, 0.62, rim_) * fur.smoothstep(0.39, 0.34, c0[:, 2]))[:, None]
        U.paint(e, lin("#BBA6DC") * (1 - inn) + lin("#F29A90") * inn)
        ef = rg.coat(e, f"EarFur{s}", lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, "#9A84CC", "#DCD0F6"), fur.smoothstep(0.26, 0.40, p[:, 2]) * 0.4, "#C9B4D8", "#FFF0F4"), rng),
                     lambda p, n: np.c_[p[:, 0] * 1.4, p[:, 0] * 0 + 0.05, np.ones(len(p))], 0.075, under=66000, locks=620, strands=38, spread=0.014, lift=0.36,
                     density=lambda p, n: fur.smoothstep(-0.30, 0.08, n[:, 1]))
        M_ = Matrix.Translation(rg.H + Vector((s * 0.455, 0.00, 0.320))) @ Euler((math.radians(-4), math.radians(s * 42), math.radians(-s * 10))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef, "head", "y", s * 9.0, to=M_)
        rg.relief("earL" if s < 0 else "earR", f"Ear{s}", lift=0.004, bulge=0.03)
        q, n = S0.cast(rg.H, (s * 0.335, -0.16, 0.86))
        hn = K.put([_horn(s)], Matrix.Translation(q + n * 0.03) @ Matrix.Rotation(math.radians(s * 14), 4, "Y") @ Matrix.Rotation(math.radians(6), 4, "X") @ Matrix.Scale(1.12, 4))
        rg.add("head", rg.place(hn, at=(255.0, 64.0, 54) if s < 0 else (431, 66, 54)))
        rg.relief("hornL" if s < 0 else "hornR", "head", hn, lift=-0.02, bulge=0.07)
    ds = K.put(_daisy(0.128), K.frame(fl_at + fl_n * 0.080, (fl_n * 0.45 + Vector((0.05, -1, 0.10))).normalized(), roll=0.15))
    rg.add("head", rg.place(ds, at=(241, 122, 78)))
    rg.relief("daisy", "head", ds, lift=0.05, bulge=0.05)

    # ---------------------------------------------------------------- body: cream front, lilac back
    CC, C3 = Vector((0, -0.08, 0.560)), (0.520, 0.420, 0.400)
    RC, R3 = Vector((0, 0.30, 0.420)), (0.590, 0.500, 0.415)
    chest = U.ellipsoid("MilChest", CC, C3)
    rump = U.ellipsoid("MilRump", RC, R3)

    def bcol(p, n, rng):
        x, y, z = p.T
        w = 0.03 * np.sin(z * 31 + x * 17)
        r, t = K.fullc(p, LI, LIT)
        bib = fur.smoothstep(0.40, 0.29, np.abs(x) + w) * fur.smoothstep(-0.06, -0.20, y + w)
        ruff = fur.smoothstep(0.74, 0.88, z + w) * fur.smoothstep(0.10, -0.08, y)
        hip = fur.smoothstep(0.34, 0.44, np.abs(x) + w) * fur.smoothstep(0.42, 0.22, z) * 0.85
        r, t = K.tint(r, t, np.maximum(bib, ruff), CR, CRT)
        r, t = K.tint(r, t, hip, "#D9CBD4", "#FFF7F2")
        return K.vary(r, t, rng, 0.05)
    down = lambda p, n: np.c_[p[:, 0] * 0.8, 0.25 + p[:, 1] * 0.3, -np.ones(len(p))]
    inside = lambda p, c, r: np.linalg.norm((p - np.array(c)) / np.array(r), axis=1)
    for ob in (chest, rump):
        rg.skin(ob, bcol)
    h1 = rg.coat(chest, "ChestFur", bcol, down, 0.215, under=130000, locks=1050, strands=80, spread=0.026, leaf=1.2, lift=0.32, curl=0.10,
                 density=lambda p, n: fur.smoothstep(0.9, 1.02, inside(p, RC, R3)), length_fn=lambda p, n: 0.55 + 0.45 * fur.smoothstep(0.05, -0.20, p[:, 1]) * fur.smoothstep(0.40, 0.66, p[:, 2]))
    h2 = rg.coat(rump, "RumpFur", bcol, down, 0.145, under=170000, locks=1350, strands=54, spread=0.021, lift=0.30,
                 density=lambda p, n: fur.smoothstep(0.9, 1.02, inside(p, CC, C3)) * fur.smoothstep(0.01, 0.06, p[:, 2]))
    rg.add("body", chest, rump, mesh=True)
    rg.add("body", h1, h2)

    def lcol(p, n, rng):
        r, t = K.fullc(p, "#A592CE", "#DCD0F4")
        r, t = K.tint(r, t, fur.smoothstep(0.42, 0.18, p[:, 2] + 0.03 * np.sin(p[:, 0] * 40)), "#DCCBD4", "#FFF6F2")
        return K.vary(r, t, rng, 0.05)
    for s in (-1, 1):
        x = s * 0.305
        leg = K.limb(f"MilFore{s}", [(x * 1.05, -0.18, 0.50), (x, -0.30, 0.26), (x, -0.38, 0.12), (x, -0.44, 0.090)], [0.180, 0.155, 0.128, 0.098], U.velvet("MilLegSkin", "#D8C4D4", grain=0.2))
        lf = rg.coat(leg, f"ForeFur{s}", lcol, lambda p, n: np.c_[p[:, 0] * 0, -0.30 * np.ones(len(p)), -np.ones(len(p))], 0.120, under=76000, locks=620, strands=50, spread=0.019, lift=0.32,
                     length_fn=lambda p, n: 0.40 + 0.60 * fur.smoothstep(0.08, 0.30, p[:, 2]), density=lambda p, n: fur.smoothstep(0.02, 0.05, p[:, 2]) * fur.smoothstep(-0.56, -0.48, p[:, 1]))
        ft = K.paw(f"MilPaw{s}", (x, -0.500, 0.066), (s * 0.06, -1, -0.10), (0, 0, 1), 0.112, 4, pink, long=0.56, fan=0.32, curl=0.22, thick=0.68)
        fz = K.fuzz(rg, ft, U.cols("#E6B8B4", "#FFE6E0"), length=0.007)
        rg.joint(f"Fore{s}", (x, -0.2, 0.5), [leg] + lf + ft + fz, "feet")
        rg.relief("pawFL" if s < 0 else "pawFR", f"Fore{s}", ft, fz, lift=0.02, bulge=0.05)
        hx = s * 0.480
        hl = K.limb(f"MilHind{s}", [(hx, 0.14, 0.20), (hx * 1.03, -0.06, 0.140), (hx * 1.03, -0.16, 0.095)], [0.190, 0.150, 0.095], U.velvet("MilLegSkin2", "#D8C4D4", grain=0.2))
        hh = rg.coat(hl, f"HindFur{s}", lcol, lambda p, n: np.c_[p[:, 0] * 0, -np.ones(len(p)), -0.5 * np.ones(len(p))], 0.105, under=56000, locks=430, strands=48, spread=0.019, lift=0.32,
                     density=lambda p, n: fur.smoothstep(0.02, 0.05, p[:, 2]) * fur.smoothstep(-0.27, -0.19, p[:, 1]))
        f2 = K.paw(f"MilHPaw{s}", (hx * 1.03, -0.220, 0.060), (s * 0.10, -1, -0.10), (0, 0, 1), 0.098, 4, pink, long=0.54, fan=0.32, curl=0.22, thick=0.68)
        fz = K.fuzz(rg, f2, U.cols("#E6B8B4", "#FFE6E0"), length=0.007)
        rg.joint(f"Hind{s}", (hx, 0.1, 0.2), [hl] + hh + f2 + fz, "feet")
        if s < 0:
            rg.relief("pawH", "Hind-1", f2, fz, lift=0.02, bulge=0.05)

    # ---------------------------------------------------------------- tail with pompom
    sp = [(-0.18, 0.66, 0.22), (-0.50, 0.76, 0.17), (-0.80, 0.72, 0.26), (-0.94, 0.66, 0.46), (-0.96, 0.62, 0.64)]
    tc, tcomb = K.plume("MilTail", sp, [0.110, 0.115, 0.105, 0.090, 0.070], U.velvet("MilTailSkin", "#C4B4D8", grain=0.2), res=0.022)
    tf = rg.coat(tc, "TailFur", lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, "#CDBCD8", "#FFF5F4"), fur.smoothstep(0.45, 0.20, p[:, 2]) * 0.8, LI, LIT), rng), tcomb, 0.095, under=70000, locks=560, strands=48, spread=0.019, lift=0.34)
    pc = Vector((-0.96, 0.61, 0.775))
    pom = U.ellipsoid("MilPom", pc, (0.110, 0.108, 0.108), seg=48, rings=32)
    rg.skin(pom, U.cols("#A98AD8", "#E4D2FF"))
    pf = rg.coat(pom, "PomFur", U.cols("#9A78D0", "#E6D4FF"), lambda p, n: n + np.c_[p[:, 0] * 0, p[:, 0] * 0, 0.2 * np.ones(len(p))], 0.120, under=50000, locks=420, strands=46, spread=0.014, lift=0.88, curl=0.12)
    rg.joint("Tail", sp[0], [tc] + tf + [pom] + pf, "body", "y", 12.0)

    # ---------------------------------------------------------------- rose glitter wings: three lobes a side
    wg = K.film("MilWing", "#EFA0C0", "#FBC6D8", vein="#FFF6F0", glitter="#FFFFFF", alpha=0.62, rim=0.95, glow=0.16, sparkle=1.0, scale=52, iris="#D9C0F4")
    vn = K.mat("MilWingV", "#FFEAF0", rough=0.3, emit=0.5, ecol="#FFDCE8")
    for s in (-1, 1):
        W = []
        for i, (dx, dy, dz, L, w, a, b) in enumerate(((0.74, 0.16, 0.62, 0.98, 0.185, 0.90, 0.36), (0.94, 0.18, 0.16, 0.70, 0.140, 0.85, 0.34), (0.90, 0.16, -0.24, 0.46, 0.100, 0.8, 0.34))):
            base = Vector((s * 0.390, 0.22, 0.930 - 0.060 * i))
            d = Vector((s * dx, dy, dz)).normalized()
            nrm = Vector((-s * 0.20, -1, 0.10))
            o = K.petal(f"MilW{s}{i}", base, base + d * L, w, normal=nrm, a=a, b=b, cup=0.10, bow=-s * 0.08, nu=17, nv=36)
            o.data.materials.append(wg)
            W.append(o)
            side = d.cross(nrm.normalized()).normalized()
            for j, u in enumerate((-0.6, -0.22, 0.18, 0.56)):
                e = base + d * L * (0.92 - 0.25 * abs(u)) + side * (w * u)
                W.append(K.tube(f"MilVn{s}{i}{j}", [base, base + d * L * 0.5 + side * (w * u * 0.65) + Vector((0, -0.006, 0)), e], 0.0017, vn, radii=[1.4, 1, 0.4]))
        rg.joint(f"Wing{s}", (s * 0.36, 0.22, 0.90), W, "body", "z", s * 16.0)
        rg.relief("wingL" if s < 0 else "wingR", f"Wing{s}", W, lift=0.0, bulge=0.02, depth=-0.30, group=U.RIM_GROUP)

    # ---------------------------------------------------------------- collar and fairy dust
    rib = K.film("MilRibbon", "#F2A9B6", "#FFD4DA", vein="#FFF0F0", alpha=0.75, rim=0.4, glow=0.06, sparkle=0.3, scale=70)

    def band(u, v):
        a = 2 * math.pi * u
        return (math.cos(a) * 0.475, -0.06 + math.sin(a) * 0.500, 0.855 + 0.045 * math.sin(a) + (v - 0.5) * 0.050 + 0.008 * math.sin(9 * a))
    bnd = K.sheet("MilBand", band, rib, nu=120, nv=5, thick=0.005, cyclic=True)
    rg.add("body", bnd)
    c0 = Vector((0, -0.655, 0.760))
    cl = K.put(_collar(gold), Matrix.Translation(c0) @ Matrix.Scale(1.0, 4))
    rg.joint("Bell", tuple(c0 + Vector((0, 0, 0.05))), cl, "body", "y", 7.0)
    rg.relief("bell", "Bell", cl, bnd, lift=0.05, bulge=0.07)
    dm = K.mat("MilDust", "#FFF4FF", emit=1.8, ecol="#F6E4FF")
    rg.add("head", K.dust(rg, head, 60, 0.115, dm, keep=lambda c: abs(c[0]) > 0.25 or c[2] > 1.62))
    rg.add("body", K.dust(rg, rump, 70, 0.110, dm), K.dust(rg, chest, 30, 0.130, dm))
    return rg.finish((0, -0.06, 0.95), center=(-0.16, 0, 1.04))


def idle(A, ph, i):
    """Too happy to sit still: wing flutters, a bouncy head bob and a wagging pompom."""
    f = math.sin(4 * ph)
    for k in (-1, 1):
        A.rot(f"Wing{k}", z=k * 17 * f, y=-k * 5 * f)
        A.rot(f"Ear{k}", y=k * 6 * math.sin(2 * ph + 0.6))
    A.rot("head", x=-3 + 2.5 * math.cos(2 * ph), y=5 * math.sin(ph))
    A.rot("Tail", y=13 * math.sin(2 * ph - 0.6))
    A.rot("Bell", y=13 * math.sin(2 * ph - 0.9))
    A.move("head", z=0.022 * abs(math.sin(ph)))
    A.blink(i == 12)
