"""NOAH - little blue cat wizard, from the user's reference #4.

Its own things only: the star-and-moon wizard hat with the gold tassel, the root
staff with its floating blue star, the gathered capelet and gold-leaf glass wings."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import candy, face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

BL, BLT, WH, WHT = "#6A80A4", "#B4C4DA", "#D9D6DE", "#FFFDFC"
HEAD, R = (0, -0.16, 1.150), (0.545, 0.475, 0.445)
FACE = dict(
    eye_sep=0.232, eye_y=-0.095, eye_r=0.098, eye_sx=1.02, eye_sy=0.98, eye_depth=0.62, eye_embed=0.24, eye_toe=0.42, eye_tilt=2.0,
    pupil_r=0.68, iris_r=1.0, highlights=((-0.12, 0.10, 0.16, 1.0), (0.24, -0.02, 0.07, 1.0), (-0.20, -0.50, 0.06, 1.0)),
    nose_y=-0.180, nose_size=0.034, mouth_y=-0.252, mouth_w=0.092, mouth_h=0.55, teeth=False, brows=False, lashes=False,
    cheek_x=0.30, cheek_y=-0.19, cheek_r=0.10, plate_a=0.44, plate_b=0.34, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#33425E", iris_light="#8FB0D2", ring="#1E2434", pupil="#0A0D16", skin="#E8DAE0", lid_col="#D3CCD8", nose_col="#EE9A96", line_w=0.0044)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-3, 19, -2), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, 12, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, -10, -4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "noah_drowsy", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("noah_drowsy", dict(eyes="open", lid=0.16, lid_tilt=-3, mouth="smile", brows="none", blush=0.7))
CLOSEUP = (1.30, 1.95)
SHOT = dict(yaw=20, pitch=5, size=2.66, crop=None)
LIGHT = dict(key=407, fill=72, rim=1250, top=306, world=0.31, key_col="#FFF0E0", fill_col="#DCE8FF",
             rim_l="#FFE4C4", rim_r="#FFE8D0", top_col="#FFF4EA", sky="#E8F0FF", ground="#F0DEDA")


def _star5(name, r, m, depth=0.30, inner=0.50, bev=0.06):
    o = F.star_mesh(name, r, points=5, inner=inner, depth=depth)
    o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    md = o.modifiers.new("b", "BEVEL")
    md.width, md.segments, md.limit_method = r * bev, 2, "NONE"
    o.data.materials.append(m)
    return o


def _moon(name, r, m, thick=0.30):
    """Rounded crescent, opening to the right."""
    pts, rad = [], []
    for t in np.linspace(math.radians(48), math.radians(312), 26):
        pts.append((math.cos(t) * r * 0.80, 0, math.sin(t) * r * 0.80))
        rad.append(max(0.05, math.sin((t - math.radians(48)) / math.radians(264) * math.pi)) ** 0.75)
    return K.tube(name, pts, r * thick, m, radii=rad)


def _hat(gold, fit=None):
    """Felt wizard hat: wavy brim, crumpled cone that bends over, gold trim,
    embroidered stars and moons, tassel. Origin = middle of the head opening."""
    felt = U.velvet("NoaFelt", "#34479E", attr="skin_col", grain=0.50, scale=120, sss=0.05, sheen=0.55, sheen_tint="#A9C0F4", rough=0.72, bump=0.006)
    C = [(0, 0, -0.02), (0, 0.00, 0.10), (0.02, 0.01, 0.26), (0.08, 0.02, 0.44), (0.20, 0.02, 0.60), (0.37, 0.0, 0.665), (0.52, -0.02, 0.600), (0.61, -0.03, 0.450), (0.64, -0.03, 0.330)]
    W = [0.405, 0.375, 0.315, 0.250, 0.195, 0.145, 0.095, 0.050, 0.014]

    def folds(a, t):
        k = 1 + 0.020 * math.sin(3 * a + 9 * t) + 0.012 * math.sin(5 * a - 16 * t)
        k += 0.125 * math.sin(30 * t + 1.1 * math.sin(a)) * math.exp(-((t - 0.60) / 0.16) ** 2) * (0.55 - 0.45 * math.cos(a))
        return k + 0.05 * math.sin(17 * t) * math.exp(-((t - 0.18) / 0.10) ** 2) * math.sin(2 * a)
    cone = K.sweep("NoaCone", C, W, felt, nu=96, nv=130, dent=folds, up=(0, 1, 0))

    def brim(u, v):
        a = 2 * math.pi * u
        r = 0.370 + (0.360 + 0.020 * math.sin(2 * a + 1)) * v
        z = 0.030 - 0.080 * v ** 1.4 + 0.052 * v ** 2 * math.sin(2 * a + 0.5) + 0.020 * v * math.sin(5 * a)
        return (math.cos(a) * r, math.sin(a) * r * 0.94, z)
    br = K.sheet("NoaBrim", brim, felt, nu=140, nv=18, thick=0.022, cyclic=True)
    for o in (cone, br):
        co, _, _ = geo.mesh_arrays(o)
        k = np.clip(0.45 + 0.40 * np.sin(co[:, 0] * 8 + 2.5 * np.sin(co[:, 2] * 9 + co[:, 1] * 6)) + 0.35 * (co[:, 2] - 0.2), 0, 1)[:, None]
        U.paint(o, candy.cloth(fit, lin("#26357C") * (1 - k) + lin("#4E5CA8") * k, (0.11, 0.004, 0.045)))
    obs = [cone, br]
    trim = [brim(u, 1.0) for u in np.linspace(0, 1, 91)[:-1]]
    obs.append(K.tube("NoaBrimTrim", trim, 0.0115, gold, cyclic=True, res=3))
    trim2 = [Vector(brim(u, 0.86)) + Vector((0, 0, 0.013)) for u in np.linspace(0, 1, 91)[:-1]]
    obs.append(K.tube("NoaBrimStitch", trim2, 0.0036, gold, cyclic=True, res=3))
    band = [(math.cos(a) * 0.392, math.sin(a) * 0.392, 0.055 + 0.012 * math.sin(3 * a)) for a in np.linspace(0, 6.283, 61)[:-1]]
    obs.append(K.tube("NoaBand", band, 0.0090, gold, cyclic=True))
    # embroidery on the cone: cast from its axis to the felt
    SF = geo.Surface(cone)

    def on(z, deg, off=0.004):
        c = Vector((float(np.interp(z, [p[2] for p in C[:6]], [p[0] for p in C[:6]])), 0.0, z))
        d = Vector((math.sin(math.radians(deg)), -math.cos(math.radians(deg)), 0))
        q, n = SF.cast(c, d)
        return q + n * off, n
    marks = [("s", 0.155, -46, 0.082, 0.1), ("m", 0.150, 6, 0.098, 0.5), ("s", 0.330, -22, 0.074, 0.3), ("s", 0.150, 58, 0.070, 0.2), ("s", 0.150, 112, 0.075, 0.5), ("m", 0.160, 165, 0.090, 2.4), ("s", 0.155, -100, 0.072, 0.3),
             ("s", 0.320, 60, 0.050, 0.8), ("m", 0.335, 120, 0.060, 1.2), ("s", 0.330, -90, 0.055, 0.4), ("s", 0.335, 180, 0.060, 0.1), ("s", 0.470, 0, 0.040, 0.6), ("m", 0.475, -60, 0.042, 0.2),
             ("s", 0.255, 28, 0.030, 0.2), ("s", 0.245, -72, 0.026, 0.9), ("s", 0.420, 32, 0.026, 0.4), ("s", 0.250, 140, 0.028, 0.4), ("s", 0.540, -20, 0.028, 0.4)]
    for i, (kind, z, deg, r, roll) in enumerate(marks):
        q, n = on(z, deg)
        r *= 1.38 if r > 0.045 else 1.15
        o = _star5(f"NoaMk{i}", r, gold, depth=0.16, bev=0.05) if kind == "s" else _moon(f"NoaMk{i}", r, gold, 0.24)
        obs += K.put([o], K.frame(q, n, roll=roll))
    for i in range(34):                                               # flecks and tiny swirls on brim and cone
        a, v = 2 * math.pi * i / 34 + 0.4 * math.sin(7 * i), 0.30 + 0.42 * ((i * 0.618) % 1)
        p = Vector(brim(a / (2 * math.pi), v)) + Vector((0, 0, 0.013))
        if i % 3 == 0:
            obs += K.put([_star5(f"NoaBk{i}", 0.026, gold, depth=0.15)], K.frame(p, (0.05, -0.1, 1), up=(0, 1, 0), roll=i))
        else:
            d = Vector((math.cos(3 * i), math.sin(3 * i), 0)) * 0.018
            obs.append(K.tube(f"NoaBf{i}", [p - d, p + Vector((d.y, -d.x, 0)) * 0.4, p + d], 0.0034, gold, radii=[0.4, 1, 0.4]))
    # drooping tassel at the tip: bead, star flower and hanging crescent
    t0 = Vector(C[-1])
    T = [geo.uv_sphere("NoaTasBead", r=0.026, seg=20, rings=14, loc=tuple(t0 + Vector((0, 0, -0.022))))]
    T[0].data.materials.append(gold)
    T.append(K.tube("NoaTasLink", [t0 + Vector((0, 0, -0.045)), t0 + Vector((0.004, 0, -0.080))], 0.004, gold))
    T += K.put([_star5("NoaTasStar", 0.050, gold, depth=0.4)], Matrix.Translation(t0 + Vector((0.004, 0, -0.112))))
    T += K.put([_moon("NoaTasMoon", 0.052, gold, 0.26)], Matrix.Translation(t0 + Vector((0.008, 0, -0.200))) @ Matrix.Rotation(math.radians(70), 4, "Y"))
    return obs, T, t0


def _staff():
    """Twisted root staff: forked twigs hold a star of blue light that floats
    above them. Runs along +Z from the origin (lower end)."""
    wood = U.velvet("NoaWood", "#7A5636", attr="skin_col", grain=0.7, scale=60, sss=0.05, sheen=0.1, rough=0.70, bump=0.012)
    L = 1.62
    obs = []

    def limbw(name, pts, r0, r1, knots=0.10):
        n = 60
        o = K.sweep(name, pts, list(np.linspace(r0, r1, len(pts))), wood, nu=18, nv=n, dent=lambda a, t: 1 + knots * math.sin(3 * a + 40 * t) * 0.6 + knots * math.sin(17 * t * len(pts)) * 0.7, up=(1, 0, 0))
        co, _, _ = geo.mesh_arrays(o)
        k = (0.5 + 0.5 * np.sin(co[:, 2] * 40 + 4 * np.sin(co[:, 0] * 60)))[:, None]
        U.paint(o, lin("#5A3C26") * (1 - k) + lin("#A67C50") * k)
        obs.append(o)
    main = [(0.02 * math.sin(4.5 * t), 0.014 * math.cos(5 * t), L * t) for t in np.linspace(0, 1, 9)]
    limbw("NoaStaff", main, 0.044, 0.028)
    limbw("NoaRootA", [(0, 0, 0.42), (0.030, 0.010, 0.26), (0.075, 0.02, 0.10), (0.16, 0.03, 0.01)], 0.028, 0.014)
    limbw("NoaRootB", [(0, 0, 0.36), (-0.035, 0.02, 0.20), (-0.060, 0.05, 0.07), (-0.13, 0.08, 0.00)], 0.020, 0.011)
    limbw("NoaTwist", [(0.030, -0.01, 0.30), (-0.028, -0.028, 0.46), (0.030, -0.012, 0.62), (-0.020, 0.018, 0.78)], 0.013, 0.007)
    top = Vector(main[-1])
    for i, (dx, dy, dz, r) in enumerate(((0.20, 0.0, 0.050, .020), (-0.21, 0.01, -0.005, .020), (0.095, -0.07, 0.16, .017), (-0.095, 0.05, 0.13, .017), (0.02, 0.10, 0.07, .014))):
        e = top + Vector((dx, dy, dz))
        m = top.lerp(e, 0.55) + Vector((0, 0, -0.018))
        limbw(f"NoaTwig{i}", [top - Vector((0, 0, 0.02)), m, e], r, r * 0.55)
        for j, k in enumerate((0.55, 0.92)):
            p = top.lerp(e, k)
            limbw(f"NoaTwl{i}{j}", [p, p + Vector((0.02 * (-1) ** j, -0.012, 0.030)), p + Vector((0.030 * (-1) ** j, -0.018, 0.055))], r * 0.5, r * 0.22)
    lf = K.mat("NoaLeaf", "#7E9A56", rough=0.55, sss=0.2)
    for i, (dx, dz) in enumerate(((0.03, -0.10), (-0.02, -0.14))):
        o = U.leaf(f"NoaLf{i}", top + Vector((dx * 0.3, -0.02, -0.02)), top + Vector((dx, -0.03, dz)), 0.018, cup=0.3)
        o.data.materials.append(lf)
        obs.append(o)
    # star of light
    c = top + Vector((-0.080, -0.02, 0.270))
    g = U.N("NoaStarM")
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.4
    col = g.ramp(lw.outputs["Facing"], ((0.0, "#9FE4FF"), (0.6, "#4FB4FF"), (1.0, "#E8FBFF")))
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(col, b.inputs["Base Color"])
    g.link(col, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.95
    b.inputs["Roughness"].default_value = 0.08
    b.inputs["Coat Weight"].default_value = 1.0
    g.link(b.outputs[0], g.out.inputs["Surface"])
    st = _star5("NoaStar", 0.172, g.m, depth=0.34, inner=0.50, bev=0.03)
    core = K.mat("NoaStarCore", "#FFFFFF", emit=5.0, ecol="#E6FBFF")
    ln = K.mat("NoaStarLine", "#F2FDFF", emit=3.0, ecol="#D8F6FF")
    S_ = [st]
    out = [(math.cos(math.pi / 2 + i * math.pi / 5) * (0.172 if i % 2 == 0 else 0.086), -0.004, math.sin(math.pi / 2 + i * math.pi / 5) * (0.172 if i % 2 == 0 else 0.086)) for i in range(10)]
    for i in range(10):
        S_.append(K.tube(f"NoaStL{i}", [out[i], out[(i + 1) % 10]], 0.0036, ln))
        S_.append(K.tube(f"NoaStR{i}", [(0, -0.052, 0), out[i]], 0.0020, ln))
    cb = geo.uv_sphere("NoaStC", r=0.024, seg=20, rings=14, loc=(0, -0.048, 0))
    cb.data.materials.append(core)
    S_.append(cb)
    for o in S_:
        o.lightgroup = U.RIM_GROUP
    S_ += [K.lamp("NoaStarL", (0, -0.12, 0), 3.5, "#6CC4FF", 0.10), K.lamp("NoaStarL2", (0, 0.10, -0.10), 2.0, "#6CC4FF", 0.10), K.halo("NoaStarHalo", (0, 0.02, 0), 0.27, "#74C8FF", 1.2, power=2.0, alpha=0.34)]
    K.put(S_, Matrix.Translation(c) @ Matrix.Rotation(math.radians(-10), 4, "Y"))
    return obs, S_, c


def build(pose="idle", expr=None, seed=711, hair_scale=1.0, props=True):
    rg = K.Rig("noah", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)
    gold = K.mat("NoaGold", "#E4AE48", metal=1.0, rough=0.30, emit=0.10, ecol="#FFC460")
    pink = U.velvet("NoaPink", "#F0C6C2", grain=0.25, sss=0.55, sss_radius=(1.0, 0.5, 0.42), rough=0.5)

    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.28) ** 2 + ((c.z + 0.46) / 0.20) ** 2)) if f else 0
        pf = math.exp(-(((abs(c.x) - 0.115) / 0.11) ** 2 + ((c.z + 0.52) / 0.11) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.34) / 0.38) ** 2)
        return (1 + 0.11 * ck, 1 + 0.13 * mz + 0.08 * pf + 0.05 * ck, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.985, iris_off=(0.0, 0.0), sclera="#7C93B8", rim=("#3A3444", 0.0032, 0, 360), ink="#4C4452", iris_glow=0.28, fibre=0.8, lid_arch=0.34,
                         lash=0, mouth_map={"smile": "wcat", "cat": "wcat", "open": "cub", "grin": "cub"}, cub_w=0.55, o_scale=0.55,
                         mouth_in="#8A2E34", tongue="#F08A86", lip="#8A5660", nose_shape="tri")

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.016 * np.sin(p[:, 0] * 41 + p[:, 2] * 23)
        r, t = K.fullc(p, BL, BLT)
        low = fur.smoothstep(-0.04, -0.17, y + w + 0.10 * np.clip(ax - 0.25, 0, 1))
        blaze = fur.smoothstep(0.100, 0.030, ax + w - 0.05 * np.clip(-y, 0, 0.2)) * fur.smoothstep(0.17, 0.02, y)
        ring = np.exp(-(((ax - 0.235) / 0.125) ** 2 + ((y + 0.040) / 0.085) ** 2)) * 0.75                    # pale rose lids
        r, t = K.tint(r, t, np.maximum(low, blaze) * (z > -0.7), WH, WHT)
        r, t = K.tint(r, t, ring, "#D8C6D2", "#F4E6EC")
        stripes = (np.sin(ax * 62 + 3 * y) > 0.35) * fur.smoothstep(0.08, 0.20, y) * fur.smoothstep(0.34, 0.20, ax) * 0.45
        r, t = K.tint(r, t, stripes, "#5C7090", "#9FB2CC")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.45 * face.blush, "#EFA9B4", "#FFD5DA")
        return K.vary(r, t, rng)
    hf = rg.head_coat(hcol, 0.128, front=0.36, cheek=0.65, locks=2400, strands=46, lift=0.22)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)
    wm = K.mat("NoaWhisker", "#FFFFFF", rough=0.4, emit=0.2)
    for s in (-1, 1):
        for i in range(4):
            a, n = face.on_face(s * 0.110, -0.205 - 0.018 * i, 0.0)
            rg.add("head", K.whisker(f"NoaWh{s}{i}", a, a + Vector((s * 0.34, -0.10, 0.10 - 0.075 * i)), wm, bow=0.10, r=0.0014))
        for i in range(0):                                            # gold flecks on the brow
            q, n = face.on_face(s * (0.075 + 0.07 * i), 0.235 - 0.05 * i, 0.040)
            f = U.leaf(f"NoaFk{s}{i}", q, q + Vector((s * 0.035, 0, -0.060)), 0.009, normal=n, nu=5, nv=8, cup=0.3)
            f.data.materials.append(gold)
            rg.add("head", f)

    esk = U.velvet("NoaEarSkin", "#9FB0C8", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.45, 0.40))
    for s in (-1, 1):
        e = K.ear(f"NoaEar{s}", 0.185, 0.36, 0.050, 0.070, esk, sharp=1.55)
        c0, n0, _ = geo.mesh_arrays(e)
        inn = (fur.smoothstep(0.1, -0.5, n0[:, 1]) * fur.smoothstep(0.95, 0.70, np.abs(c0[:, 0]) / (0.185 * np.clip(1.02 - c0[:, 2] / 0.36, 0.05, 1) ** 0.72)))[:, None]
        U.paint(e, lin("#A9B8CE") * (1 - inn) + lin("#F2B4AC") * inn)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#7F92B0", "#D3DDEA"), lambda p, n: np.c_[p[:, 0] * 1.0, p[:, 0] * 0 + 0.05, np.ones(len(p))], 0.040, under=52000, locks=260, strands=30, spread=0.012, lift=0.32,
                     density=lambda p, n: fur.smoothstep(-0.35, 0.05, n[:, 1]))
        tufts = fur.grow(e, fur.Groom(count=int(2600 * rg.hs), length=0.105, length_var=0.4, lift=0.30, bend=0.2, frizz=0.06, clump=0.5, clump_size=0.02, clump2=0, radius_root=0.0016, radius_tip=0.0002,
                                      density=lambda p, n, s=s: ((n[:, 1] < 0.1) & (-s * p[:, 0] > 0.02) & (p[:, 2] < 0.17)).astype(float), color_fn=U.cols("#E8D6DA", "#FFFFFF"),
                                      comb=lambda p, n, s=s: np.c_[np.full(len(p), s * 0.6), p[:, 0] * 0 - 0.1, np.ones(len(p))], seed=rg.seed()), f"NoaEarIn{s}", rg.fur)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.420, -0.06, 0.255))) @ Euler((math.radians(-6), math.radians(s * 36), math.radians(-s * 14))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef + [tufts], "head", "y", s * 8.0, to=M_)

    hat, tas, t0 = _hat(gold, rg.fit)
    HM = Matrix.Translation(rg.H + Vector((0.0, 0.035, 0.330))) @ Euler((math.radians(-7), math.radians(2), 0)).to_matrix().to_4x4() @ Matrix.Scale(1.07, 4)
    rg.add("head", K.put(hat, HM))
    rg.joint("Tassel", tuple(HM @ t0), K.put(tas, HM), "head", "y", 16.0)
    rg.relief("hat", "head", hat, lift=0.01, bulge=0.03, skins=[o for o in hat if o.type == "MESH"], step=3.0)
    rg.relief("tassel", "Tassel", tas, lift=0.0, bulge=0.03)

    # ---------------------------------------------------------------- body
    body = U.ellipsoid("NoaBody", (0, 0.03, 0.405), (0.420, 0.390, 0.405), lambda c: (1 - 0.16 * max(0, c.z), 1 - 0.10 * max(0, c.z), 1))

    def bcol(p, n, rng):
        r, t = K.fullc(p, BL, BLT)
        belly = fur.smoothstep(0.27, 0.17, np.abs(p[:, 0]) + 0.02 * np.sin(p[:, 2] * 30)) * fur.smoothstep(0.02, -0.12, p[:, 1])
        r, t = K.tint(r, t, belly, "#DDD3D8", "#FFFBFA")
        return K.vary(r, t, rng)
    rg.skin(body, bcol)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    bf = rg.coat(body, "BodyFur", bcol, down, 0.105, under=190000, locks=1500, strands=46, spread=0.019, lift=0.26, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    # staff axis: from the ground in front (viewer's right) up to the left; both paws hold it
    low, high = Vector((0.330, -0.560, 0.010)), Vector((-0.640, -0.700, 1.300))
    ax = (high - low).normalized()
    g1, g2 = low + ax * 0.545, low + ax * 1.010
    lcol = lambda p, n, rng: K.vary(*K.fullc(p, BL, BLT), rng)
    for s, g_, sh in ((1, g1, (0.32, -0.06, 0.680)), (-1, g2, (-0.32, -0.06, 0.690))):
        w = g_ + Vector((0.115 if s > 0 else 0.105, 0.075, -0.030 if s > 0 else -0.075))
        el = Vector(sh).lerp(w, 0.5) + Vector((s * 0.10, -0.02, -0.080))
        arm = K.limb(f"NoaArm{s}", [sh, tuple(el), tuple(w)], [0.118, 0.110, 0.080], U.velvet("NoaArmSkin", BL, grain=0.2))
        dv = np.array((w - el).normalized())
        af = rg.coat(arm, f"ArmFur{s}", lcol, lambda p, n, d=dv: np.tile(d, (len(p), 1)), 0.070, under=60000, locks=460, strands=42, spread=0.017, lift=0.28)
        aim = (g_ - w).normalized()
        hd = K.paw(f"NoaHand{s}", g_ - aim * 0.055, aim, (0.1, -1, 0.35), 0.082, 4, pink, long=0.52, fan=0.30, curl=0.95, thick=0.70)
        hf_ = K.fuzz(rg, hd, U.cols("#EFCFCF", "#FFF6F4"), length=0.007)
        rg.joint(f"Arm{s}", sh, [arm] + af + hd + hf_, "body", "x", 4.0)
        rg.relief("handL" if s < 0 else "handR", f"Arm{s}", hd, hf_, lift=0.0, bulge=0.04, depth=0.82)
        hx = s * 0.270
        leg = K.limb(f"NoaLeg{s}", [(hx * 0.9, -0.02, 0.20), (hx, -0.22, 0.150), (hx, -0.34, 0.085)], [0.170, 0.150, 0.088], U.velvet("NoaLegSkin", BL, grain=0.2))
        lf = rg.coat(leg, f"LegFur{s}", lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, BL, BLT), fur.smoothstep(-0.24, -0.34, p[:, 1]), "#E6D0D4", "#FFF6F4"), rng), lambda p, n: np.tile(np.array([0, -1.0, -0.35]), (len(p), 1)),
                     0.062, under=60000, locks=420, strands=42, spread=0.017, lift=0.26, density=lambda p, n: fur.smoothstep(0.004, 0.03, p[:, 2]))
        ft = K.paw(f"NoaFoot{s}", (hx, -0.395, 0.062), (s * 0.10, -1, -0.05), (0, 0, 1), 0.086, 4, pink, long=0.50, fan=0.32, curl=0.18, thick=0.72)
        ff_ = K.fuzz(rg, ft, U.cols("#E4C0C4", "#FFF2F0"), length=0.013)
        rg.joint(f"Foot{s}", (hx, -0.10, 0.18), [leg] + lf + ft + ff_, "feet")
        if s > 0:
            rg.relief("foot", "Foot1", ft, ff_, lift=0.02, bulge=0.04)

    # ---------------------------------------------------------------- capelet, gathered at a cord with a gold clasp
    cloth = U.velvet("NoaCape", "#5D7299", attr="skin_col", grain=0.5, scale=130, sss=0.08, sheen=0.5, sheen_tint="#DCE6FF", rough=0.74, bump=0.006)

    def cape(u, v):
        a = math.radians(-85) + math.radians(350) * u
        g = math.exp(-(((a + math.pi / 2) % (2 * math.pi) - 0) / 0.5) ** 2)
        rr = 0.300 + 0.175 * v ** 0.8 + 0.012 * math.sin(16 * a) * (0.6 + 0.4 * v)
        z = 0.800 + 0.030 * math.sin(a) - 0.225 * v + 0.008 * v * math.sin(8 * a + 1)
        return (math.cos(a) * rr * 1.04, math.sin(a) * rr - 0.02, z)
    cp = K.sheet("NoaCapelet", cape, cloth, nu=220, nv=20, thick=0.013)
    co, _, _ = geo.mesh_arrays(cp)
    k = (0.5 + 0.5 * np.sin(np.arctan2(co[:, 1], co[:, 0]) * 16))[:, None] * 0.7
    U.paint(cp, lin("#465A82") * (1 - k) + lin("#93A8CC") * k)
    J = [cp, K.tube("NoaCord", [(math.cos(a) * 0.318, math.sin(a) * 0.305 - 0.02, 0.806 + 0.03 * math.sin(a)) for a in np.linspace(0, 6.283, 61)[:-1]], 0.013, cloth, cyclic=True)]
    U.paint(J[1], np.tile(lin("#6F86B0"), (1, 1))) if J[1].type == "MESH" else None
    J[1].data.materials[0] = U.velvet("NoaCordM", "#6F86B0", grain=0.4, sheen=0.4, rough=0.7)
    c0 = Vector((0, -0.352, 0.772))
    J += K.put([_star5("NoaClasp", 0.034, gold, depth=0.4)], Matrix.Translation(c0 + Vector((0, -0.016, 0))))
    for s in (-1, 1):
        J.append(K.tube(f"NoaCordEnd{s}", [c0, c0 + Vector((s * 0.050, -0.030, -0.070)), c0 + Vector((s * 0.062, -0.034, -0.150))], 0.0085, J[1].data.materials[0]))
        b = geo.uv_sphere(f"NoaCordB{s}", r=0.017, seg=16, rings=10, loc=tuple(c0 + Vector((s * 0.062, -0.034, -0.162))))
        b.data.materials.append(gold)
        J.append(b)
    rg.joint("Capelet", (0, 0, 0.80), J, "body", "x", 3.0)
    rg.relief("cape", "Capelet", J, lift=0.03, bulge=0.03)

    # ---------------------------------------------------------------- glass wings with gold leaf
    wg = K.film("NoaWing", "#8DBDEC", "#C9E4FB", vein="#FFF2D8", glitter="#FFE7A8", alpha=0.64, rim=0.95, glow=0.22, sparkle=0.75, scale=38, iris="#A9D8E8")
    for s in (-1, 1):
        W = []
        for i, (dx, dy, dz, L, w, a, b) in enumerate(((0.90, 0.36, 0.48, 0.84, 0.190, 0.80, 0.34), (0.94, 0.38, -0.12, 0.64, 0.145, 0.75, 0.32), (0.74, 0.36, -0.52, 0.42, 0.100, 0.7, 0.32))):
            base = Vector((s * 0.10, 0.36, 0.60 - 0.035 * i))
            d = Vector((s * dx, dy, dz)).normalized()
            nrm = Vector((-s * 0.35, -1, 0.05))
            o = K.petal(f"NoaW{s}{i}", base, base + d * L, w, normal=nrm, a=a, b=b, cup=0.10, bow=-s * 0.07, nu=17, nv=34)
            o.data.materials.append(wg)
            W.append(o)
            side = d.cross(nrm.normalized()).normalized()
            for j, u in enumerate((-0.55, -0.12, 0.34)):
                e = base + d * L * (0.90 - 0.22 * abs(u)) + side * (w * u)
                W.append(K.tube(f"NoaVn{s}{i}{j}", [base, base + d * L * 0.45 + side * (w * u * 0.6) + Vector((0, -0.006, 0)), e], 0.0021, gold, radii=[1.4, 1, 0.4]))
        rg.joint(f"Wing{s}", (s * 0.08, 0.36, 0.60), W, "body", "z", s * 13.0)
        if s > 0:
            rg.relief("wing", "Wing1", W, lift=0.0, bulge=0.02, depth=-0.42)
        else:
            rg.relief("wing0", "Wing-1", W)

    # ---------------------------------------------------------------- long plume tail
    sp = [(0.04, 0.34, 0.24), (0.32, 0.52, 0.21), (0.62, 0.62, 0.33), (0.78, 0.62, 0.60), (0.90, 0.60, 0.88), (1.10, 0.58, 1.04), (1.32, 0.56, 1.00)]
    tc, tcomb = K.plume("NoaTail", sp, [0.150, 0.155, 0.130, 0.118, 0.110, 0.095, 0.045], U.velvet("NoaTailSkin", BL, grain=0.2), res=0.022)

    def tcol(p, n, rng):
        k = fur.smoothstep(0.25, 1.0, p[:, 2] * 0.55 + p[:, 0] * 0.5)
        r, t = K.fullc(p, "#7F90B2", "#C6D0E4")
        r, t = K.tint(r, t, k, "#C9A9BE", "#FFEFF0")
        return K.vary(r, t, rng)
    tf = rg.coat(tc, "TailFur", tcol, tcomb, 0.150, under=130000, locks=1200, strands=58, spread=0.022, lift=0.36, curl=0.09)
    rg.joint("Tail", sp[0], [tc] + tf, "body", "y", 9.0)

    if props:
        st, star, c = _staff()
        q = ax.to_track_quat("Z", "Y").to_matrix().to_4x4()
        SM = Matrix.Translation(low) @ q
        rg.joint("Staff", tuple(low), K.put(st, SM), "body")
        cw = SM @ c
        fix = Matrix.Translation(cw) @ Matrix.Translation(-c)
        rg.joint("Star", tuple(cw), K.put(star, fix), "body", "y", 6.0)
        rg.relief("staff", "Staff", st, lift=0.0, bulge=0.045, depth=0.74)
        rg.relief("star", "Star", star, lift=0.0, bulge=0.05, depth=0.76, glow=0.95, group=U.RIM_GROUP)
    return rg.finish((0, -0.04, 0.82), center=(0.17, 0.10, 1.08))


def idle(A, ph, i):
    """Dozes off on the staff - nod, nod - until the star flashes and wakes him."""
    nod = (0, 1, 3, 5, 8, 11, 14, 16, 18, 19, 7, -3, -4, -2, -1, 0)[i]
    A.rot("head", x=nod, y=0.25 * nod)
    A.blink(4 <= i <= 9)
    flash = (0.8, .8, .75, .7, .65, .6, .6, .6, .65, 1.3, 2.2, 1.9, 1.5, 1.2, 1.0, .9)[i]
    A.glow("NoaStar", flash)
    A.move("Star", z=0.014 * math.sin(ph))
    A.size("Star", 0.92 + 0.08 * flash)
    A.rot("Star", y=6 * math.sin(ph))
    A.rot("Tassel", y=0.7 * nod)
    A.rot("Tail", y=5 * math.sin(ph))
    for k in (-1, 1):
        A.rot(f"Wing{k}", z=k * 5 * math.sin(ph))
        A.rot(f"Ear{k}", y=k * (6 if i in (10, 11) else 0))
