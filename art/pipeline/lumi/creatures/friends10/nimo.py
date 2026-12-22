"""NIMO - mint sleepyhead that naps on its paws, from the user's reference #7.

Its own things only: the two-leaf sprout on the head, the iridescent lilac ribbon
with the gold star, and the little cloud it rides when it has to move."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, MI, MIT = "#E4DACA", "#FFFDF6", "#A2CDC4", "#E6F6F0"
HEAD, R = (0, -0.30, 0.700), (0.640, 0.540, 0.545)
FACE = dict(
    eye_sep=0.285, eye_y=-0.055, eye_r=0.120, eye_sx=1.02, eye_sy=0.98, eye_depth=0.62, eye_embed=0.24, eye_toe=0.42,
    pupil_r=0.62, iris_r=1.0, highlights=((-0.12, 0.42, 0.17, 1.0), (0.26, 0.28, 0.07, 1.0), (-0.20, -0.44, 0.06, 1.0)),
    nose_y=-0.195, nose_size=0.042, mouth_y=-0.282, mouth_w=0.136, mouth_h=0.50, teeth=False, brows=False, lashes=False,
    cheek_x=0.385, cheek_y=-0.195, cheek_r=0.125, plate_a=0.52, plate_b=0.40, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#2F6E72", iris_light="#8FDCCB", ring="#173A40", pupil="#081A1E", skin="#F6EAE4", lid_col="#F3E6E2", nose_col="#F0A09A", line_w=0.0056)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(5, -17, 14), sq=(1, 1, 1)),
    "happy": dict(h=0.24, tilt=(-5, 0, 0), head=(-10, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(0, 0, 0), head=(7, 14, 0), sq=(1.02, 1.02, 0.97)),
    "interact": dict(h=0.0, tilt=(-2, 0, 0), head=(-12, 10, 0), sq=(1, 1, 1)),
    "walk": dict(h=0.0, tilt=(0, 0, 0), head=(3, -12, 0), sq=(1, 1, 1), cloud=True),
}
EXPR_DEFAULT = {"idle": "nimo_doze", "happy": "joy", "sleep": "nimo_doze", "interact": "love", "walk": "nimo_doze"}
F.EXPRESSIONS.setdefault("nimo_doze", dict(eyes="sleep", mouth="smile", brows="none", blush=1.1))
CLOSEUP = (0.78, 1.80)
SHOT = dict(yaw=36, pitch=9, size=2.24, crop=None)
LIGHT = dict(key=396, fill=76, rim=1050, top=306, world=0.31, key_col="#FFF0E0", fill_col="#E2F0FF",
             rim_l="#FFE4C2", rim_r="#FFEACC", top_col="#FFF6EA", sky="#ECF4FF", ground="#E9E2D0")


def _sprout():
    """Fresh two-leaf seedling with a curling tendril. Root at the origin."""
    g = U.N("NimLeaf")
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    c = g.mix(g.ramp(t, ((0.0, 0.0), (1.0, 1.0))), "#5E9E2E", "#A6D65A")
    c = g.mix(g.math("MULTIPLY", g.ramp(e, ((0.0, 1.0), (0.07, 0.0))), 0.8), c, "#D6F09A")
    w = g.math("SINE", g.math("ADD", g.math("MULTIPLY", t, 42.0), g.math("MULTIPLY", e, -14.0)))
    c = g.mix(g.math("MULTIPLY", g.ramp(w, ((0.75, 0.0), (1.0, 1.0))), 0.30), c, "#C8E88A")
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.30
    b.inputs["Coat Weight"].default_value = 0.5
    b.inputs["Subsurface Weight"].default_value = 0.35
    b.inputs["Subsurface Scale"].default_value = 0.03
    g.link(c, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.05
    g.link(b.outputs[0], g.out.inputs["Surface"])
    st = K.mat("NimStem", "#86B848", rough=0.4, sss=0.3)
    obs = [K.tube("NimStemA", [(0, 0, -0.05), (0.004, -0.004, 0.05), (-0.004, -0.006, 0.115), (-0.012, -0.006, 0.140)], 0.0090, st, radii=[1.3, 1.1, 0.9, 0.7]),
           K.tube("NimStemB", [(0.002, -0.004, 0.06), (0.030, -0.010, 0.110), (0.060, -0.012, 0.128)], 0.0070, st, radii=[1, 0.9, 0.7]),
           K.tube("NimTend", [(0.055, -0.012, 0.125), (0.115, -0.018, 0.110), (0.150, -0.020, 0.070), (0.158, -0.020, 0.038)], 0.0048, st, radii=[1, .8, .6, .3])]
    for n, a, tip, w_, bow in (("A", (-0.012, -0.006, 0.138), (-0.275, -0.030, 0.150), 0.062, 0.10), ("B", (0.058, -0.012, 0.127), (0.225, -0.030, 0.165), 0.044, -0.10)):
        o = K.petal(f"NimLeaf{n}", a, tip, w_, normal=(0, -0.55, 0.85), a=0.70, b=0.62, cup=-0.28, bow=bow, curl=-0.10, nu=15, nv=34)
        o.data.materials.append(g.m)
        obs.append(o)
    return obs


def _ribbon(gold):
    """Iridescent satin bow with long tails; a rounded gold star hangs from the knot."""
    g = U.N("NimSatin")
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.4
    c = g.ramp(lw.outputs["Facing"], ((0.0, "#CDA9E8"), (0.40, "#DDBDF0"), (0.70, "#F6CDE8"), (1.0, "#EEEAFF")))
    tc = g.add("ShaderNodeTexCoord")
    vo = g.add("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 90.0
    g.link(tc.outputs["Object"], vo.inputs["Vector"])
    sp = g.math("MULTIPLY", g.ramp(vo.outputs["Distance"], ((0.08, 1.0), (0.18, 0.0))), 0.55)
    c = g.mix(sp, c, "#FFF4FF")
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.26
    b.inputs["Coat Weight"].default_value = 0.5
    b.inputs["Sheen Weight"].default_value = 0.5
    g.link(c, b.inputs["Emission Color"])
    g.link(g.math("ADD", g.math("MULTIPLY", sp, 0.6), 0.04), b.inputs["Emission Strength"])
    g.link(b.outputs[0], g.out.inputs["Surface"])
    sat = g.m
    obs = []
    for s in (-1, 1):
        def loop(u, v, s=s):
            a = 2 * math.pi * u
            L = 0.5 - 0.5 * math.cos(a)
            x = s * (0.028 + 0.245 * L ** 0.75)
            w = 0.028 + 0.078 * math.sin(math.pi * min(1, 0.10 + 0.68 * L)) ** 0.9
            y = -0.052 * math.sin(a) * (0.35 + 0.65 * L) - 0.012 + 0.010 * math.sin(6 * v)
            return (x, y, (v * 2 - 1) * w + s * 0.045 * L + 0.008 * math.sin(3 * a))
        obs.append(K.sheet(f"NimLoop{s}", loop, sat, nu=72, nv=14, thick=0.008, cyclic=True))
    for i, (dx, dz, L, tw, w0) in enumerate(((0.92, -0.16, 0.42, 0.9, 0.030), (0.18, -0.98, 0.30, -0.8, 0.030), (0.55, -0.72, 0.24, 0.6, 0.024))):
        d = Vector((dx, -0.10, dz)).normalized()
        sd = Vector((-d.z, 0, d.x)).normalized()

        def tail(u, v, d=d, sd=sd, L=L, tw=tw, w0=w0):
            q = u * 2 - 1
            w = w0 + 0.022 * v
            wave = 0.028 * math.sin(6.0 * v + tw)
            p = d * (L * v) + sd * (q * w * math.cos(0.8 * math.sin(4 * v + tw)) + wave) + Vector((0, -0.020 - 0.030 * math.sin(5 * v + tw) - q * w * 0.7 * math.sin(4 * v + tw), 0))
            if v > 0.985:
                p -= d * 0.030 * (1 - abs(q))
            return p
        obs.append(K.sheet(f"NimTail{i}", tail, sat, nu=12, nv=48, thick=0.007))
    kn = U.ellipsoid("NimKnot", (0, -0.036, 0), (0.044, 0.036, 0.040), lambda c: (1 + 0.05 * math.sin(9 * c.z), 1, 1), seg=36, rings=24)
    kn.data.materials.append(sat)
    obs.append(kn)
    st = F.star_mesh("NimStar", 0.088, points=5, inner=0.56, depth=0.34)
    st.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    md = st.modifiers.new("b", "BEVEL")
    md.width, md.segments, md.limit_method = 0.009, 3, "NONE"
    st.data.materials.append(gold)
    K.put([st], Matrix.Translation((-0.012, -0.080, -0.098)) @ Matrix.Rotation(math.radians(-10), 4, "Y"))
    obs.append(st)
    obs.append(K.tube("NimStarLink", [(0, -0.070, -0.012), (-0.006, -0.078, -0.030)], 0.005, gold))
    return obs


def _cloud(rg):
    """Small dream cloud for travelling."""
    m = U.velvet("NimCloud", "#F4F6FF", grain=0.10, sss=0.6, sss_radius=(0.8, 0.8, 1.0), sheen=0.8, rough=0.85, bump=0.0)
    b = geo.Blob("NimCloudB", resolution=0.03)
    for x, y, z, r in ((0, -0.30, -0.08, .52), (0.46, -0.30, -0.10, .36), (-0.46, -0.28, -0.10, .38), (0, 0.45, -0.08, .62), (0.52, 0.35, -0.10, .42), (-0.52, 0.38, -0.10, .42), (0, 1.02, -0.10, .44), (0.36, 0.86, -0.12, .36), (-0.36, 0.86, -0.12, .36),
                       (0.25, -0.66, -0.12, .30), (-0.25, -0.64, -0.12, .30)):
        b.ellipsoid((x * 1.28, 0.3 + (y - 0.3) * 1.18, z), r * 1.14, (1, 1, 0.50), stiff=2.0)
    o = b.bake(smooth=6)
    o.data.materials.append(m)
    return o


def build(pose="idle", expr=None, seed=1011, hair_scale=1.0, props=True):
    rg = K.Rig("nimo", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale, ambient=0.060)
    gold = K.mat("NimGold", "#E2A83E", metal=1.0, rough=0.28, emit=0.10, ecol="#FFC252")
    pink = U.velvet("NimPink", "#F0CBC6", grain=0.25, sss=0.55, sss_radius=(1.0, 0.5, 0.45), rough=0.5)
    closed = F.EXPRESSIONS[rg.expr]["eyes"] == "sleep"

    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.30) ** 2 + ((c.z + 0.44) / 0.20) ** 2)) if f else 0
        pf = math.exp(-(((abs(c.x) - 0.115) / 0.12) ** 2 + ((c.z + 0.50) / 0.115) ** 2)) if f else 0
        lid = math.exp(-(((abs(c.x) - 0.445) / 0.17) ** 2 + ((c.z + 0.105) / 0.15) ** 2)) if f and closed else 0      # puffy closed lids
        ck = math.exp(-((c.z + 0.34) / 0.40) ** 2)
        return (1 + 0.10 * ck, 1 + 0.12 * mz + 0.09 * pf + 0.05 * ck + 0.055 * lid, 1)
    head, face = rg.head(HEAD, R, shape, FACE, iris_size=0.985, iris_off=(0.0, 0.0), sclera="#A9D6CC", rim=("#3A4A4C", 0.0036, 0, 360), ink="#3E2C34", iris_glow=0.28,
                         lash=3, lash_w=0.0062, lash_len=0.24, mouth_map={"smile": "wcat", "cat": "wcat", "open": "cub", "grin": "cub"}, cub_w=0.50, o_scale=0.50,
                         mouth_in="#8A2E34", tongue="#F08A86", lip="#7A4A50", nose_shape="tri")
    if closed and not rg.eye_reliefs:                       # heavier lash line with soft outer lashes
        r0 = FACE["eye_r"]
        for s in (-1, 1):
            arc = lambda t: (s * FACE["eye_sep"] + t * r0 * 0.98, FACE["eye_y"] - 0.30 * r0 - 0.24 * r0 * (1 - t * t) + 0.16 * r0 * t * s)
            face.stroke(f"NimLid{s}", [arc(t) for t in np.linspace(-1, 1, 21)], 0.0098, face.mat_ink, off=0.006, radii=[0.35 + 0.75 * math.sin(math.pi * (0.08 + 0.80 * (i / 20 if s > 0 else 1 - i / 20))) for i in range(21)])
            for k, t in enumerate(np.linspace(0.05, 0.98, 6)):
                x, y = arc(s * t)
                L = 0.024 + 0.022 * t
                face.stroke(f"NimLash{s}{k}", [(x, y), (x + s * L * (0.25 + 0.55 * t), y - L * (0.85 - 0.35 * t)), (x + s * L * (0.55 + 0.75 * t), y - L * (1.05 - 0.55 * t))], 0.0042, face.mat_ink, off=0.012, radii=[1, 0.7, 0.2])

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.03 * np.sin(p[:, 0] * 23 + p[:, 2] * 19)
        r, t = K.fullc(p, MI, MIT)
        mask = fur.smoothstep(1.12, 0.72, np.sqrt((x / 0.54) ** 2 + ((y + 0.18) / 0.34) ** 2) + w) * (z > -0.55)
        blaze = fur.smoothstep(0.20, 0.06, ax + w) * fur.smoothstep(0.30, 0.04, y) * 0.55
        r, t = K.tint(r, t, np.maximum(mask, blaze), CR, CRT)
        if closed:
            lid = np.exp(-(((ax - 0.285) / 0.115) ** 2 + ((y + 0.045) / 0.062) ** 2) ** 2)
            r, t = K.tint(r, t, lid * 0.95, "#F2DEDC", "#FFF6F4")
        for s in (-1, 1):                                          # faint rose brow marks
            r, t = K.tint(r, t, np.exp(-(((x - s * 0.215) / 0.040) ** 2 + ((y - 0.130) / 0.020) ** 2)) * 0.95 * (z > -0.5), "#E2A6B0", "#F3C6CC")
        frost = fur.smoothstep(0.16, 0.40, y) * 0.30
        r, t = K.tint(r, t, frost, "#BFE2DA", "#FFFFFF")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.15, 1.35)) * 0.60 * min(1.3, face.blush), "#F5A3A6", "#FFC8C6")
        return K.vary(r, t, rng, 0.05)
    lidm = (lambda p, n: 1 - 0.72 * np.exp(-(((np.abs(face.plate_coords(p)[0]) - 0.285) / 0.125) ** 2 + ((face.plate_coords(p)[1] + 0.045) / 0.075) ** 2) ** 2)) if closed else None
    hf = rg.head_coat(hcol, 0.165, front=0.40, cheek=0.40, locks=2500, strands=56, spread=0.022, lift=0.30, len_fn=lidm, droop=0.20)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)

    esk = U.velvet("NimEarSkin", "#CFE6DE", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.45, 0.35))
    for s in (-1, 1):
        e = K.round_ear(f"NimEar{s}", 0.190, 0.062, 0.075, "#CDE6DC", "#EFB29C", esk, inset=0.62)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#98C8BC", "#EAF8F2"), lambda p, n: np.c_[p[:, 0] * 3, p[:, 0] * 0, p[:, 2] - 0.06], 0.075, under=80000, locks=620, strands=38, spread=0.014, lift=0.44,
                     density=lambda p, n: fur.smoothstep(-0.80, -0.35, n[:, 1]) * np.clip((np.hypot(p[:, 0], p[:, 2] - 0.156) - 0.088) / 0.02, 0, 1) + (n[:, 1] > 0) * 1.0)
        tf = fur.grow(e, fur.Groom(count=int(1500 * rg.hs), length=0.12, length_var=0.4, lift=0.35, bend=0.2, frizz=0.06, clump=0.5, clump_size=0.02, clump2=0, radius_root=0.0016, radius_tip=0.0002,
                                   density=lambda p, n: ((n[:, 1] < 0.0) & (p[:, 2] < 0.10) & (p[:, 1] > -0.05)).astype(float), color_fn=U.cols("#F6E6DC", "#FFFFFF"),
                                   comb=lambda p, n: np.c_[p[:, 0] * 0.5, p[:, 0] * 0 - 0.2, np.ones(len(p))], seed=rg.seed()), f"NimEarIn{s}", rg.fur)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.455, 0.03, 0.345))) @ Euler((math.radians(-8), math.radians(s * 42), math.radians(-s * 12))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef + [tf], "head", "y", s * 7.0, to=M_)
        rg.relief("earL" if s < 0 else "earR", f"Ear{s}", tf, lift=0.012, bulge=0.03)
    SF = rg.surf(head)
    q, n = SF.cast(rg.H, (-0.26, -0.18, 0.92))
    sprout = K.put(_sprout(), Matrix.Translation(q + n * 0.055) @ Matrix.Rotation(math.radians(24), 4, "Z") @ Matrix.Rotation(math.radians(6), 4, "Y") @ Matrix.Scale(1.12, 4))
    rg.joint("Sprout", tuple(q), sprout, "head", "y", 9.0)
    rg.relief("sprout", "Sprout", sprout, lift=0.02, bulge=0.04)
    dm = K.mat("NimDust", "#FFFFFF", emit=1.9, ecol="#F2FFFA")
    rg.add("head", K.dust(rg, head, 110, 0.125, dm, r=(0.002, 0.0046), keep=lambda c: c[2] > 0.92))

    # ---------------------------------------------------------------- long body lying behind the head
    body = U.ellipsoid("NimBody", (0, 0.58, 0.440), (0.560, 0.760, 0.450), lambda c: (1 + 0.06 * max(0, c.y), 1, 1 - 0.10 * max(0, -c.z - 0.4)))

    def bcol(p, n, rng):
        x, y, z = p.T
        w = 0.05 * np.sin(y * 13 + x * 9) + 0.03 * np.sin(y * 31 + z * 21)
        r, t = K.fullc(p, "#D5DDD0", "#FFFFF8")
        k = fur.smoothstep(0.26, 0.58, z + w) * 0.85
        r, t = K.tint(r, t, k, MI, MIT)
        r, t = K.tint(r, t, fur.smoothstep(0.66, 0.86, z + w) * 0.35, "#B5DCD2", "#FFFFFF")
        return K.vary(r, t, rng, 0.05)
    rg.skin(body, bcol)
    flow = lambda p, n: np.c_[p[:, 0] * 0.9, np.full(len(p), 0.75), -0.55 * np.ones(len(p)) + 0.3 * (p[:, 2] > 0.7)]
    bf = rg.coat(body, "BodyFur", bcol, flow, 0.175, under=280000, locks=2200, strands=60, spread=0.023, lift=0.32, curl=0.10, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)
    rg.add("body", K.dust(rg, body, 60, 0.135, dm, r=(0.002, 0.0044), keep=lambda c: c[2] > 0.6))
    tail = U.ellipsoid("NimTailB", (0, 1.34, 0.36), (0.120, 0.110, 0.110), seg=40, rings=26)
    rg.skin(tail, U.cols(MI, MIT))
    rg.joint("Tail", (0, 1.26, 0.36), [tail] + rg.coat(tail, "TailFur", U.cols(MI, "#E4F8F0"), lambda p, n: n + np.array([0, 0.2, 0]), 0.100, under=30000, locks=240, strands=44, spread=0.014, lift=0.80), "body", "x", 9.0)

    acol = lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, MI, MIT), fur.smoothstep(-0.62, -0.76, p[:, 1] + 0.02 * np.sin(p[:, 0] * 40)), "#EBDCD4", "#FFFAF4"), rng, 0.05)
    for s in (-1, 1):
        pts = [(s * 0.42, -0.02, 0.250), (s * 0.46 + 0.10, -0.36, 0.165), (s * 0.300 + 0.22, -0.660, 0.125), (s * 0.215 + 0.25, -0.790, 0.105)]      # both paws tucked under the chin
        arm = K.limb(f"NimArm{s}", pts, [0.180, 0.150, 0.128, 0.108], U.velvet("NimArmSkin", "#BFDAD0", grain=0.2))
        af = rg.coat(arm, f"ArmFur{s}", acol, lambda p, n, s=s: np.tile(np.array([-s * 0.35, -1.0, -0.15]), (len(p), 1)), 0.095, under=90000, locks=640, strands=48, spread=0.019, lift=0.30,
                     density=lambda p, n: fur.smoothstep(0.004, 0.04, p[:, 2]))
        hd = K.paw(f"NimHand{s}", (s * 0.195 + 0.25, -0.855, 0.085), (-s * 0.25, -1, -0.08), (0, 0, 1), 0.112, 4, pink, long=0.46, fan=0.30, curl=0.24, thick=0.74)
        fz = K.fuzz(rg, hd, U.cols("#F1D6D0", "#FFF8F4"), length=0.010)
        rg.joint(f"Arm{s}", pts[0], [arm] + af + hd + fz, "feet")
        rg.relief("handL" if s < 0 else "handR", f"Arm{s}", hd, fz, lift=0.02, bulge=0.05)
        hx = s * 0.500
        leg = K.limb(f"NimLeg{s}", [(hx, 0.72, 0.26), (hx * 1.10, 0.52, 0.160), (hx * 1.12, 0.34, 0.090)], [0.210, 0.150, 0.092], U.velvet("NimLegSkin", "#D9E4DA", grain=0.2))
        lf = rg.coat(leg, f"LegFur{s}", lambda p, n, rng: K.vary(*K.fullc(p, "#CFDCD0", "#FFFFF8"), rng, 0.05), lambda p, n: np.tile(np.array([0, -1.0, -0.4]), (len(p), 1)), 0.110, under=60000, locks=420, strands=48, spread=0.019, lift=0.30,
                     density=lambda p, n: fur.smoothstep(0.004, 0.04, p[:, 2]))
        ft = K.paw(f"NimFoot{s}", (hx * 1.12, 0.270, 0.066), (s * 0.12, -1, -0.05), (0, 0, 1), 0.090, 4, pink, long=0.46, fan=0.30, curl=0.18, thick=0.74)
        rg.joint(f"Leg{s}", (hx, 0.7, 0.26), [leg] + lf + ft + K.fuzz(rg, ft, U.cols("#F1D6D0", "#FFF8F4"), length=0.010), "feet")

    # ---------------------------------------------------------------- ribbon round the neck, bow on the side
    sat = None
    bow = _ribbon(gold)
    sat = bow[0].data.materials[0]

    def band(u, v):
        a = 2 * math.pi * u
        return (math.cos(a) * 0.560, 0.02 + 0.10 * math.sin(a) + (v - 0.5) * 0.075, 0.480 + math.sin(a) * 0.430)
    bnd = K.sheet("NimBand", band, sat, nu=120, nv=6, thick=0.007, cyclic=True)
    rg.add("body", bnd)
    bp = Vector((0.640, -0.470, 0.400))
    K.put(bow, K.frame(bp, (0.62, -0.78, 0.12), roll=math.radians(-24)) @ Matrix.Scale(1.16, 4))
    rg.joint("Bow", tuple(bp), rg.place(bow, at=(312, 269, 158)), "body", "x", 5.0)
    rg.relief("bow", "Bow", bow, bnd, lift=0.06, bulge=0.07)
    if rg.pz.get("cloud"):
        rg.add("body", _cloud(rg))
    return rg.finish((0, 0.06, 0.62), body_at=(0, 0.3, 0.05), center=(-0.02, 0.24, 0.62), nod=2.0, feet_follow=("happy", "walk"))


def idle(A, ph, i):
    """Fast asleep: deep slow breath, the seedling bows with it, one ear twitches."""
    b = math.sin(ph)
    A.piv.scale = (A.piv.scale.x * (1 + 0.010 * b), A.piv.scale.y * (1 + 0.004 * b), A.piv.scale.z * (1 + 0.026 * b))
    A.move("head", z=0.010 * b)
    A.rot("head", x=-1.8 * b, y=0.8 * math.sin(ph - 0.6))
    A.rot("Sprout", x=5 * math.sin(ph - 0.9), y=9 * math.sin(ph - 1.1))
    A.rot("Ear1", y=(0, 0, 0, 0, 0, 0, 0, 0, 0, 9, -5, 7, -2, 0, 0, 0)[i])
    A.rot("Tail", x=6 * math.sin(ph - 0.5))
    A.rot("Bow", x=2 * b)
