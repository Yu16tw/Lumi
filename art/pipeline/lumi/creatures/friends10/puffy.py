"""PUFFY - panda cub with the flower crown, from the user's reference #2.

Its own things only: the forget-me-not and jasmine crown, the frayed sky-blue
scarf, the scroll-and-star pendant and the round water leaf."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import candy, face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, DK, DKT = "#E4D3BE", "#FFFCF4", "#0C0909", "#231C1C"
HEAD, R = (0, -0.14, 1.290), (0.635, 0.540, 0.530)
FACE = dict(
    eye_sep=0.247, eye_y=-0.105, eye_r=0.088, eye_sx=0.98, eye_sy=1.04, eye_depth=0.62, eye_embed=0.22, eye_toe=0.42,
    pupil_r=0.62, iris_r=1.0, highlights=((0.12, 0.44, 0.17, 1.0), (0.34, 0.20, 0.07, 1.0), (-0.26, -0.44, 0.06, 1.0)),
    nose_y=-0.200, nose_size=0.044, mouth_y=-0.285, mouth_w=0.148, mouth_h=0.5, teeth=False, brows=False,
    cheek_x=0.34, cheek_y=-0.26, cheek_r=0.10, plate_a=0.50, plate_b=0.40, plate_cy=-0.12, plate_edge=0.30, plate_soft=1.0,
    iris="#4E2410", iris_light="#A35A28", ring="#1C0B06", pupil="#060303", skin="#3A2A26", nose_col="#2A1E1C", line_w=0.0046)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-2, 15, -6), sq=(1, 1, 1)),
    "happy": dict(h=0.26, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, 10, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, -12, -4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "puffy_smile", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("puffy_smile", dict(eyes="open", mouth="smile", brows="none", blush=0.5, look=(-0.06, 0.02)))
CLOSEUP = (1.36, 1.90)
SHOT = dict(yaw=14, pitch=4, size=2.26, crop=None)
LIGHT = dict(key=396, fill=72, rim=1400, top=324, world=0.3, key_col="#FFEBD0", fill_col="#E6EAFF",
             rim_l="#FFD8A4", rim_r="#FFE0B4", top_col="#FFF2DE", sky="#EEF0FF", ground="#EFD8B8")


def _crown(SF, H, high=0.098):
    """Flower garland that leans over one ear: three blue five-petal blooms, one
    white jasmine, buds, berries and a cushion of small leaves."""
    blue = K.blade_mat("PufBlue", "#4A72C4", "#8FB2EC", glow=0.04, alpha=1.0, vein=0.05, edge=0.30)
    white = K.blade_mat("PufWhite", "#E4D4BE", "#FFFDF6", glow=0.04, alpha=1.0, vein=0.05, edge=0.30)
    gr = [K.mat("PufLeafA", "#6F8F4E", rough=0.55, sss=0.2), K.mat("PufLeafB", "#93A968", rough=0.55, sss=0.2), K.mat("PufLeafC", "#55753C", rough=0.55, sss=0.2)]
    ye = K.mat("PufHeart", "#D9A23C", rough=0.5, sss=0.2)
    obs = []
    path = [Vector((math.sin(a) * 0.70, -0.30 + 0.05 * math.cos(3 * a), math.cos(a) * 0.62)) for a in np.linspace(math.radians(2), math.radians(72), 36)]
    base = []
    for d in path:                                                # follow the head surface
        q, n = SF.cast(H, d)
        base.append((q + n * high, n))
    obs.append(K.tube("PufVine", [b[0] for b in base], 0.0105, K.mat("PufVineM", "#7A7A48", rough=0.6), radii=None))
    rnd = np.random.default_rng(6)
    for i in range(210):
        q, n = base[rnd.integers(0, len(base))]
        t = Vector(rnd.normal(size=3))
        d = (n * rnd.uniform(0.3, 1.0) + t * 0.6 + Vector((0, -0.45, 0))).normalized()
        L = rnd.uniform(0.055, 0.125)
        a = q + Vector(rnd.normal(size=3)) * 0.018
        o = U.leaf(f"PufLf{i}", a, a + d * L, L * rnd.uniform(0.20, 0.30), normal=n + Vector((0, -0.6, 0)), cup=0.30, bow=rnd.uniform(-0.1, 0.1), nu=7, nv=12)
        o.data.materials.append(gr[i % 3])
        obs.append(o)

    def bloom(name, u, r, m, n_p, cup, lift=0.0, side=0.0):
        q, n = base[int(u * (len(base) - 1))]
        f = (n * 0.55 + Vector((0, -1, 0.05))).normalized()
        M_ = K.frame(q + f * (0.050 + lift) + Vector((0, 0, side)), f, roll=rnd.uniform(0, 1.2))
        J = []
        for i in range(n_p):
            a = 2 * math.pi * i / n_p
            d = Vector((math.cos(a), -0.20, math.sin(a)))
            o = K.petal(f"{name}{i}", d * r * 0.06, d * r, r * 0.42, a=0.72, b=0.26, cup=cup, curl=-0.12)
            o.data.materials.append(m)
            J.append(o)
        c = U.ellipsoid(name + "C", (0, -r * 0.14, 0), (r * 0.15, r * 0.10, r * 0.15), seg=24, rings=16)
        c.data.materials.append(ye)
        J.append(c)
        for i in range(8):
            a = 2 * math.pi * i / 8
            J.append(K.tube(f"{name}S{i}", [(math.cos(a) * r * .08, -r * .16, math.sin(a) * r * .08), (math.cos(a) * r * .22, -r * .34, math.sin(a) * r * .22)], r * 0.018, ye))
            b = geo.uv_sphere(f"{name}D{i}", r=r * 0.040, seg=8, rings=6, loc=(math.cos(a) * r * .225, -r * .345, math.sin(a) * r * .225))
            b.data.materials.append(ye)
            J.append(b)
        obs.extend(K.put(J, M_))
    bloom("PufB1", 0.18, 0.112, blue, 5, 0.22, 0.01, 0.0)
    bloom("PufW1", 0.45, 0.118, white, 5, 0.20, 0.015, 0.0)
    bloom("PufB2", 0.80, 0.112, blue, 5, 0.22, 0.02, 0.0)
    bloom("PufB3", 0.62, 0.052, blue, 5, 0.25, 0.0, 0.055)
    bloom("PufW2", 0.02, 0.070, white, 5, 0.25, 0.0, 0.02)
    bloom("PufW3", 0.30, 0.046, white, 5, 0.25, 0.0, 0.075)
    bloom("PufB4", 0.95, 0.044, blue, 5, 0.25, 0.0, -0.03)
    for i in range(22):
        q, n = base[rnd.integers(0, len(base))]
        c = q + n * rnd.uniform(0.01, 0.05) + Vector(rnd.normal(size=3)) * 0.035 + Vector((0, -0.03, 0))
        b = geo.uv_sphere(f"PufBud{i}", r=rnd.uniform(0.007, 0.013), seg=12, rings=8, loc=tuple(c))
        b.data.materials.append([ye, blue, white][i % 3])
        obs.append(b)
    return obs


def _pendant(gold):
    """Gold scroll with a hanging five-point star."""
    obs = [K.tube("PufScroll", [(0.040 * math.cos(t) * (1 - 0.105 * t), 0, 0.042 * math.sin(t) * (1 - 0.105 * t)) for t in np.linspace(-1.4, 6.4, 34)], 0.0088, gold, radii=list(np.linspace(1.2, 0.7, 34)))]
    c = geo.uv_sphere("PufScrollC", r=0.014, seg=16, rings=10, loc=(0, -0.004, 0))
    c.data.materials.append(gold)
    obs.append(c)
    for i in range(3):
        k = i % 2
        obs.append(K.tube(f"PufLink{i}", [(math.cos(a) * (0.011 if k else 0.003), (0 if k else math.cos(a) * 0.010), -0.058 - 0.021 * i + math.sin(a) * 0.015) for a in np.linspace(0, 6.283, 11)[:-1]], 0.0036, gold, cyclic=True))
    st = F.star_mesh("PufStar", 0.082, points=5, inner=0.52, depth=0.36)
    st.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    md = st.modifiers.new("b", "BEVEL")
    md.width, md.segments, md.limit_method = 0.006, 3, "NONE"
    st.data.materials.append(gold)
    st.location = (0.0, 0, -0.190)
    st.rotation_euler = (0, math.radians(8), 0)
    obs.append(st)
    return obs


def build(pose="idle", expr=None, seed=611, hair_scale=1.0, props=True):
    rg = K.Rig("puffy", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale, ambient=0.050)
    gold = K.mat("PufGold", "#D99A38", metal=1.0, rough=0.28, emit=0.06, ecol="#FFB648")

    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.30) ** 2 + ((c.z + 0.44) / 0.22) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.36) / 0.40) ** 2)
        return (1 + 0.10 * ck, 1 + 0.17 * mz + 0.05 * ck, 1)
    head, face = rg.head(HEAD, R, shape, FACE, iris_size=0.90, iris_off=(0.02, 0.02), sclera="#E9DDD2", rim=("#1E1412", 0.0040, 0, 360), ink="#4A2E28", closed_ink="#B89684",
                         eye_pic=True, lash=1, lash_w=0.0055, lash_len=0.0, mouth_map={"smile": "wcat", "cat": "wcat", "open": "cub", "grin": "cub"}, cub_w=0.52, o_scale=0.45,
                         mouth_in="#7A2420", tongue="#EE746C", lip="#4A2E28")

    def patch(x, y):
        """Slanted eye patches of the panda, wider towards the outer cheek."""
        k = np.zeros(len(x))
        for s in (-1, 1):
            u, v = s * x - 0.262, y + 0.120
            a, b = u * 0.80 + v * 0.60, -u * 0.60 + v * 0.80
            k = np.maximum(k, fur.smoothstep(1.08, 0.90, np.sqrt((a / (0.150 + 0.05 * np.clip(-v, 0, 1))) ** 2 + (b / 0.205) ** 2) + 0.03 * np.sin(x * 60 + y * 47)))
        return k

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        r, t = K.fullc(p, CR, CRT)
        r, t = K.tint(r, t, patch(x, y) * (z > -0.6), DK, DKT)
        for s in (-1, 1):                                                 # tiny brow strokes
            u, v = (x - s * 0.150) * 0.75 + s * (y - 0.145) * 0.66, -s * (x - s * 0.150) * 0.66 + (y - 0.145) * 0.75
            r, t = K.tint(r, t, np.exp(-((u / 0.018) ** 2 + (v / 0.034) ** 2)) * 1.1 * (z > -0.5), "#6E5C5A", "#8E7C78")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.35 * face.blush, "#F1B49A", "#FFDCC8")
        return K.vary(r, t, rng)
    hf = rg.head_coat(hcol, 0.100, front=0.42, cheek=0.40, locks=2500, strands=48, lift=0.24)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)

    esk = U.velvet("PufEarSkin", "#3A2A26", attr="skin_col", grain=0.25, sss=0.3, sss_radius=(1.0, 0.45, 0.35))
    for s in (-1, 1):
        e = K.round_ear(f"PufEar{s}", 0.185, 0.065, 0.075, "#1C1413", "#7C544C", esk, inset=0.54)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#150F0E", "#4A3834"), lambda p, n: np.c_[p[:, 0] * 3, p[:, 0] * 0, p[:, 2] - 0.06], 0.060, under=70000, locks=500, strands=36, spread=0.014, lift=0.40,
                     density=lambda p, n: fur.smoothstep(-0.55, -0.10, n[:, 1] + 0.0 * p[:, 0]) + (np.hypot(p[:, 0], p[:, 2] - 0.15) > 0.125))
        M_ = Matrix.Translation(rg.H + Vector((s * 0.440, 0.03, 0.340))) @ Euler((math.radians(-6), math.radians(s * 40), math.radians(-s * 12))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef, "head", "y", s * 7.0, to=M_)
    cr = _crown(rg.surf(head), rg.H, 0.040 if candy.on() and rg.fit and rg.fit.mode != "hero" else 0.098)     # rests on the shorter plush, also seen from behind
    rg.add("head", cr)
    rg.relief("crown", "head", cr, lift=0.03, bulge=0.07)

    # ---------------------------------------------------------------- sitting body
    body = U.ellipsoid("PufBody", (0, 0.02, 0.475), (0.590, 0.500, 0.470), lambda c: (1 + 0.05 * max(0, -c.z), 1 + 0.05 * max(0, -c.z), 1))
    bcol = lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, CR, CRT), fur.smoothstep(0.66, 0.78, p[:, 2] + 0.02 * np.sin(p[:, 0] * 25)) * fur.smoothstep(-0.10, 0.10, p[:, 1]), DK, DKT), rng)
    rg.skin(body, bcol)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    bf = rg.coat(body, "BodyFur", bcol, down, 0.095, under=240000, locks=1900, strands=48, spread=0.020, lift=0.26, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    dark = U.velvet("PufDarkSkin", "#17100F", grain=0.3, sss=0.15)
    dcol = U.cols(DK, "#2C2322")
    pad = U.velvet("PufPad", "#5A413A", grain=0.4, sss=0.3, rough=0.6)
    arms = {-1: ([(-0.42, -0.06, 0.800), (-0.575, -0.30, 0.660), (-0.400, -0.560, 0.700)], [0.150, 0.160, 0.140]),
            1: ([(0.44, -0.06, 0.790), (0.560, -0.34, 0.600), (0.300, -0.590, 0.625), (0.085, -0.620, 0.690)], [0.155, 0.180, 0.165, 0.140])}
    for s, (pts, rad) in arms.items():
        arm = K.limb(f"PufArm{s}", pts, rad, dark, res=0.018)
        dv = np.array((Vector(pts[-1]) - Vector(pts[1])).normalized())
        af = rg.coat(arm, f"ArmFur{s}", dcol, lambda p, n, d=dv: np.tile(d, (len(p), 1)), 0.060, under=110000, locks=760, strands=42, spread=0.017, lift=0.30)
        for o in af:
            o["strict"] = True
        rg.joint(f"Arm{s}", pts[0], [arm] + af, "body", "x", 5.0)
        lp = [(s * 0.34, -0.10, 0.20), (s * 0.40, -0.40, 0.175), (s * 0.385, -0.585, 0.200)]           # legs stretched towards the viewer
        leg = K.limb(f"PufLeg{s}", lp, [0.170, 0.175, 0.182], dark, res=0.018)
        lf = rg.coat(leg, f"LegFur{s}", dcol, lambda p, n: np.tile(np.array([0, -1.0, 0.1]), (len(p), 1)), 0.060, under=110000, locks=760, strands=42, spread=0.017, lift=0.30,
                     density=(lambda p, n: fur.smoothstep(0.004, 0.04, p[:, 2])) if rg.fit else lambda p, n, s=s: fur.smoothstep(0.004, 0.04, p[:, 2]) * np.clip(1 - (p[:, 1] < -0.66) * np.max([np.hypot((p[:, 0] - s * 0.385 - a) / (c + 0.012), (p[:, 2] - 0.200 - b) / (d + 0.012)) < 1 for a, b, c, d in ((0, -0.030, 0.082, 0.066), (-0.078, 0.070, 0.030, 0.034), (0.0, 0.098, 0.031, 0.036), (0.078, 0.070, 0.030, 0.034))], axis=0), 0, 1))
        for o in lf:
            o["strict"] = True
        sole = []
        for i, (dx, dz, rx, rz) in enumerate(() if rg.fit else ((0, -0.030, 0.082, 0.066), (-0.078, 0.070, 0.030, 0.034), (0.0, 0.098, 0.031, 0.036), (0.078, 0.070, 0.030, 0.034))):
            o = U.ellipsoid(f"PufSole{s}{i}", (s * 0.385 + dx, -0.776 + 0.9 * (dx * dx + dz * dz), 0.200 + dz), (rx, 0.018, rz), seg=30, rings=18)
            o.data.materials.append(pad)
            sole.append(o)
        rg.joint(f"Leg{s}", lp[0], [leg] + lf + sole, "feet")
    tail = U.ellipsoid("PufTail", (0, 0.52, 0.22), (0.10, 0.09, 0.09), seg=40, rings=26)
    rg.skin(tail, U.cols(CR, CRT))
    rg.add("body", tail, rg.coat(tail, "TailFur", U.cols(CR, CRT), None or (lambda p, n: np.c_[p[:, 0], p[:, 1] - 0.4, p[:, 2] * 0 - 0.3]), 0.070, under=16000, locks=160, strands=40, spread=0.015, lift=0.5))

    # ---------------------------------------------------------------- frayed scarf
    cl = U.velvet("PufScarf", "#8FB4C4", attr="skin_col", grain=0.55, scale=150, sss=0.12, sheen=0.4, rough=0.80, bump=0.006)

    def scarf(u, v):
        a = 2 * math.pi * u
        fr = math.exp(-(((a - 1.5 * math.pi)) / 0.9) ** 2)
        w = 0.105 + 0.030 * fr
        fold = 0.020 * math.sin(v * 9 + 2.0 * math.sin(3 * a)) + 0.010 * math.sin(17 * a + 6 * v)
        rr = 1.0 + 0.10 * v
        return (math.cos(a) * (0.485 * rr + fold), math.sin(a) * (0.460 * rr + fold) - 0.02 - 0.06 * fr * v, 0.885 + 0.05 * math.sin(a) - w * v - 0.05 * fr * v + 0.010 * math.sin(11 * a))
    sc = [K.sheet("PufScarfRing", scarf, cl, nu=150, nv=16, thick=0.012, cyclic=True)]

    def flap(x0, y0, z0, ang, L, w, seed_):
        """Hanging end of the cloth with a torn hem."""
        ra = np.random.default_rng(seed_)
        jag = ra.uniform(-0.05, 0.05, 15)

        def fn(u, v):
            q = (u * 2 - 1)
            ww = w * (0.55 + 0.55 * v)
            x = x0 + math.sin(ang) * L * v + q * ww * math.cos(ang)
            z = z0 - math.cos(ang) * L * v + q * ww * math.sin(ang) + (jag[min(14, int(u * 14.99))] * L * 1.2 if v > 0.97 else 0)
            y = y0 - 0.025 * math.sin(5 * v + 4 * q) - 0.030 * math.cos(3.2 * q + 2 * v) - 0.05 * v
            return (x, y, z)
        return K.sheet(f"PufFlap{seed_}", fn, cl, nu=28, nv=22, thick=0.010)
    sc += [flap(-0.10, -0.535, 0.790, 0.25, 0.27, 0.100, 1), flap(-0.02, -0.560, 0.760, -0.35, 0.22, 0.080, 2)]
    fl3 = flap(0, 0, 0, 0.35, 0.36, 0.110, 3)
    sc += K.put([fl3], Matrix.Translation((0.500, -0.10, 0.860)) @ Matrix.Rotation(math.radians(55), 4, "Z"))
    for o in sc:
        co, _, _ = geo.mesh_arrays(o)
        k = (0.5 + 0.5 * np.sin(co[:, 0] * 19 + 4 * np.sin(co[:, 2] * 15)))[:, None]
        U.paint(o, lin("#6E97A8") * (1 - k) + lin("#B4D0D8") * k)
    rnd = np.random.default_rng(12)
    th = K.mat("PufThread", "#C6DCE0", rough=0.8)
    for i in range(26):                                              # loose threads of the hem
        x, z = rnd.uniform(-0.18, 0.14), rnd.uniform(0.50, 0.56)
        sc.append(K.tube(f"PufTh{i}", [(x, -0.620, z + 0.03), (x + rnd.uniform(-.02, .02), -0.635, z), (x + rnd.uniform(-.03, .03), -0.630, z - rnd.uniform(.01, .04))], 0.0016, th))
    rg.joint("Scarf", (0, -0.1, 0.88), sc, "body", "x", 2.5)
    rg.relief("scarfL", "Scarf", sc, lift=0.02, bulge=0.03)
    rg.relief("scarfR", "Scarf", lift=-0.05, bulge=0.03, depth=0.10)
    pz_ = Vector((-0.135, -0.690, 0.655))
    pd = K.put(_pendant(gold), Matrix.Translation(pz_) @ Matrix.Rotation(math.radians(-6), 4, "X"))
    rg.joint("Pendant", tuple(pz_ + Vector((0, 0, 0.05))), pd, "body", "y", 8.0)
    rg.relief("star", "Pendant", pd, lift=0.05, bulge=0.05)

    # round water leaf held in the left paw
    if props:
        lm = K.mat("PufPad2", "#8DB256", rough=0.38, sss=0.25, coat=0.3)
        lv = K.mat("PufPadV", "#CFE09A", rough=0.5, sss=0.2)
        J = []

        def disc(u, v):
            a = math.radians(14) + (2 * math.pi - math.radians(28)) * u + math.pi / 2
            r_ = 0.128 * v * (1 + 0.03 * math.sin(6 * a))
            return (math.cos(a) * r_, -0.030 * v * v + 0.012 * math.sin(4 * a) * v, math.sin(a) * r_)
        J.append(K.sheet("PufLeafDisc", disc, lm, nu=72, nv=12, thick=0.006))
        for i in range(9):
            a = math.pi / 2 + math.radians(30) + math.radians(300) * i / 8
            J.append(K.tube(f"PufLeafV{i}", [(0, -0.004, 0), (math.cos(a) * 0.06, -0.012, math.sin(a) * 0.06), (math.cos(a) * 0.118, -0.031, math.sin(a) * 0.118)], 0.0022, lv, radii=[1.3, 0.9, 0.4]))
        J.append(K.tube("PufLeafStem", [(0, 0.0, 0), (0.01, 0.03, -0.09), (-0.02, 0.05, -0.20)], 0.0060, lv))
        rg.relief("leaf", "Leaf", J, lift=0.0, bulge=0.03, depth=0.72)
        rg.joint("Leaf", (-0.330, -0.700, 0.700), K.put(J, Matrix.Translation((-0.300, -0.730, 0.845)) @ Matrix.Rotation(math.radians(-18), 4, "Z") @ Matrix.Rotation(math.radians(16), 4, "Y")), "body", "y", 6.0)
    return rg.finish((0, -0.05, 0.92), center=(0.0, -0.02, 0.96), feet_follow=("happy",))


def idle(A, ph, i):
    """Nibbles the round leaf in tiny bites; the flower crown rocks along."""
    near = 0.5 - 0.5 * math.cos(ph)
    bite = near * math.sin(4 * ph)
    A.move("Leaf", x=0.150 * near, y=-0.020 * near, z=0.095 * near + 0.010 * bite)
    A.rot("Leaf", y=-10 * near)
    A.rot("Arm-1", x=-9 * near, z=7 * near)
    A.rot("head", x=4 * near + 2.2 * bite, y=-4 * near, z=3 * near)
    for k in (-1, 1):
        A.rot(f"Ear{k}", y=k * 3 * math.sin(2 * ph + k))
    A.rot("Pendant", y=5 * math.sin(ph - 0.8))
    A.blink(i in (8, 9))
