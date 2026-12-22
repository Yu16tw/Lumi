"""VERA - moon grey owl with the candle jar, from the user's reference #8.

Its own things only: the wisteria sprig, the satin bow with the brass bell and
the vine-wrapped glass jar with a burning candle."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

WH, WHT, GY, GYT, DG, DGT = "#D8CDC4", "#FFFBF5", "#74727F", "#B2AFBC", "#53515E", "#8D8A99"
HEAD, R = (0, -0.16, 1.180), (0.650, 0.540, 0.525)
FACE = dict(
    eye_sep=0.278, eye_y=0.000, eye_r=0.122, eye_sx=0.98, eye_sy=1.05, eye_depth=0.62, eye_embed=0.22, eye_toe=0.42,
    pupil_r=0.80, iris_r=1.0, highlights=((0.04, 0.48, 0.13, 1.0), (0.30, 0.36, 0.07, 1.0), (-0.22, -0.40, 0.045, 1.0)),
    nose=False, mouth_y=-0.20, mouth_w=0.06, teeth=False, brows=False,
    cheek_x=0.36, cheek_y=-0.17, cheek_r=0.10, plate_a=0.52, plate_b=0.40, plate_cy=-0.04, plate_edge=0.30, plate_soft=1.0,
    iris="#7A4A22", iris_light="#D89A56", ring="#3A2010", pupil="#060508", skin="#EFE8E2", line_w=0.0040)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-3, -20, -2), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, -10, 0), sq=(1.03, 1.03, 0.94)),
    "walk": dict(h=0.0, tilt=(0, 0, 0), head=(-2, -6, 0), sq=(1, 1, 1)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-5, 16, 4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "vera_gaze", "happy": "joy", "sleep": "sleep", "interact": "love", "walk": "vera_gaze"}
F.EXPRESSIONS.setdefault("vera_gaze", dict(eyes="open", mouth="smile", brows="none", blush=0.35))
CLOSEUP = (1.28, 1.95)
SHOT = dict(yaw=-3, pitch=4, size=2.60, crop=None)
LIGHT = dict(key=385, fill=72, rim=1150, top=306, world=0.3, key_col="#FFF0DE", fill_col="#E4E4FF",
             rim_l="#FFEBD2", rim_r="#FFF0DC", top_col="#FFF4E6", sky="#EEF0FF", ground="#EFDCC4")


def _beak(face, open_=0.0):
    """Tiny slate beak, almost hidden in the bristles."""
    horn = K.mat("VerBeak", "#57505A", rough=0.32, coat=0.35, sss=0.1)
    q, n = face.on_face(0.0, -0.135, 0.0)
    up = lambda c: (1 - 0.70 * ((1 - c.z) / 2) ** 1.4, 1 - 0.3 * (1 - c.z) / 2, 1)
    a = U.ellipsoid("VerBeakUp", (0, 0, 0), (0.034, 0.046, 0.058), up, seg=36, rings=26)
    for v in a.data.vertices:
        t = (0.058 - v.co.z) / 0.116
        v.co.y -= 0.028 * math.sin(math.pi * min(1, t * 0.9)) - 0.018 * t ** 3
    a.data.materials.append(horn)
    out = [a]
    if open_ > 0.2:
        b = U.ellipsoid("VerBeakLow", (0, -0.006, -0.050 - 0.028 * open_), (0.022, 0.026, 0.022), up, seg=28, rings=18)
        b.data.materials.append(horn)
        t = U.ellipsoid("VerTongue", (0, -0.016, -0.044 - 0.012 * open_), (0.014, 0.016, 0.010), seg=20, rings=12)
        t.data.materials.append(K.mat("VerTongueM", "#D9786C", rough=0.4, sss=0.4))
        out += [b, t]
    return K.put(out, Matrix.Translation(q + Vector((0, -0.008, -0.020)))), q


def _sprig():
    """Wisteria twig: violet blossoms in little clusters between fresh leaves."""
    vi = [K.mat("VerBlA", "#9A78D8", rough=0.45, sss=0.4), K.mat("VerBlB", "#B79AEA", rough=0.45, sss=0.4), K.mat("VerBlC", "#7E5CC4", rough=0.45, sss=0.4)]
    lg = K.mat("VerLeaf", "#7FA45A", rough=0.5, sss=0.25)
    tw = K.mat("VerTwig", "#6E7A46", rough=0.6)
    P_ = [Vector(p) for p in ((-0.250, 0, 0.085), (-0.130, -0.012, 0.060), (0.0, -0.016, 0.010), (0.130, -0.012, -0.070), (0.215, 0, -0.165), (0.250, 0, -0.235))]
    obs = [K.tube("VerTw", P_, 0.0065, tw, radii=[.6, .9, 1, .9, .7, .5])]
    rnd = np.random.default_rng(3)

    def bloom(c, r, k):
        for i in range(5):
            a = 2 * math.pi * i / 5 + k
            o = K.petal(f"VerP{k}{i}", c, c + Vector((math.cos(a) * r, -r * 0.45, math.sin(a) * r)), r * 0.42, a=0.6, b=0.3, cup=0.4)
            o.data.materials.append(vi[(i + int(k)) % 3])
            obs.append(o)
        b = geo.uv_sphere(f"VerPc{k}", r=r * 0.17, seg=10, rings=8, loc=tuple(c + Vector((0, -r * 0.18, 0))))
        b.data.materials.append(K.mat("VerPcM", "#F6E3A0", rough=0.5))
        obs.append(b)
    k = 0
    for cx, cz, n_ in ((-0.115, 0.115, 7), (0.075, 0.035, 8), (0.150, -0.020, 4)):
        for i in range(n_):
            a = rnd.uniform(0, 6.28)
            q = rnd.uniform(0, 0.060)
            bloom(Vector((cx + math.cos(a) * q, -0.030 - 0.030 * rnd.random(), cz + math.sin(a) * q)), rnd.uniform(0.026, 0.040), k)
            k += 1
    for i, (x, z, dx, dz, L) in enumerate(((-0.25, 0.085, -.5, .9, .09), (-0.22, 0.08, -.9, -.2, .08), (-0.16, 0.07, .2, 1, .075), (-0.03, 0.02, -.6, -.8, .085), (0.02, 0.0, .3, 1, .07), (0.14, -0.08, -.7, -.7, .085),
                                           (0.19, -0.13, .9, .3, .085), (0.22, -0.18, -.8, -.5, .075), (0.25, -0.23, .3, -1, .085), (0.24, -0.21, .9, -.2, .075), (0.10, 0.06, .9, .7, .07))):
        a = Vector((x, -0.008, z))
        o = U.leaf(f"VerLf{i}", a, a + Vector((dx, -0.25, dz)).normalized() * L, L * 0.24, cup=0.3, nu=7, nv=14)
        o.data.materials.append(lg)
        obs.append(o)
    return obs


def _bow(gold):
    """Satin bow, lilac into blue, with a brass sleigh bell and a drop."""
    sat = U.velvet("VerSatin", "#9C8AD8", attr="skin_col", grain=0.12, scale=60, sss=0.15, sheen=0.5, rough=0.34, bump=0.0)
    obs = []

    def paint_(o, a, b, axis, lo, hi):
        co, _, _ = geo.mesh_arrays(o)
        k = fur.smoothstep(lo, hi, co[:, axis])[:, None]
        U.paint(o, lin(a) * (1 - k) + lin(b) * k)
        obs.append(o)
    for s in (-1, 1):
        def loop(u, v, s=s):                                         # puffy loop: a closed band bent back on itself
            a = 2 * math.pi * u
            L = 0.5 - 0.5 * math.cos(a)
            x = s * (0.030 + 0.185 * L ** 0.80)
            w = 0.026 + 0.066 * math.sin(math.pi * min(1, 0.12 + 0.72 * L)) ** 0.8
            y = -0.040 * math.sin(a) * (0.4 + 0.6 * L) - 0.010
            z = (v * 2 - 1) * w + 0.040 * L + 0.006 * math.sin(3 * a) * (v - 0.5)
            return (x, y, z)
        paint_(K.sheet(f"VerLoop{s}", loop, sat, nu=64, nv=12, thick=0.007, cyclic=True), "#8A74CE", "#B7A2EC", 2, -0.05, 0.11)

        def tail(u, v, s=s):
            w = 0.030 + 0.034 * v
            x = s * (0.030 + 0.165 * v + 0.025 * math.sin(3 * v)) + (u * 2 - 1) * w * 0.90
            z = -0.020 - 0.215 * v + (u * 2 - 1) * w * 0.42 * s + (0.030 * (1 - abs(u * 2 - 1)) if v > 0.98 else 0)
            y = -0.012 - 0.022 * math.sin(5 * v + 1) - 0.012 * math.cos(math.pi * (u - 0.5))
            return (x, y, z)
        paint_(K.sheet(f"VerBTail{s}", tail, sat, nu=14, nv=40, thick=0.007), "#7FA0DC" if s < 0 else "#F0A8B4", "#9C8AD8", 2, -0.24, -0.05)
    br = K.mat("VerBrass", "#E2AE4C", metal=1.0, rough=0.24, emit=0.10, ecol="#FFC860")
    bell = U.ellipsoid("VerBell", (0, -0.062, 0.004), (0.086, 0.082, 0.084), seg=64, rings=40)
    bell.data.materials.append(br)
    obs.append(bell)
    c0 = Vector((0, -0.062, 0.004))
    ring = lambda n, z, k, r: obs.append(K.tube(n, [c0 + Vector((math.cos(a) * 0.087 * k, math.sin(a) * 0.083 * k, z)) for a in np.linspace(0, 6.283, 49)[:-1]], r, br, cyclic=True))
    ring("VerBellR1", 0.010, 1.0, 0.0052)
    ring("VerBellR2", -0.010, 1.0, 0.0052)
    dk = K.mat("VerBellSlot", "#2A1A0C", rough=0.6)
    slot = [c0 + Vector((math.sin(a) * 0.0865, -math.cos(a) * 0.0825, -0.030 - 0.006 * math.cos(3 * a))) for a in np.linspace(-0.85, 0.85, 21)]
    obs.append(K.tube("VerBellCut", slot, 0.0062, dk, radii=[1.3] + [0.8] * 19 + [1.3]))
    obs.append(K.tube("VerBellCut2", [c0 + Vector((0, -math.cos(a) * 0.083, -math.sin(a) * 0.085)) for a in np.linspace(0.36, 1.2, 10)], 0.0055, dk))
    obs.append(K.tube("VerBellTop", [c0 + Vector((math.cos(a) * 0.018, 0, 0.088 + math.sin(a) * 0.018)) for a in np.linspace(0, 6.283, 17)[:-1]], 0.0060, br, cyclic=True))
    obs.append(K.tube("VerChain", [c0 + Vector((0.012, -0.030, -0.082)), c0 + Vector((0.016, -0.034, -0.140)), c0 + Vector((0.016, -0.032, -0.190))], 0.0028, br))
    d = U.ellipsoid("VerDrop", c0 + Vector((0.016, -0.032, -0.212)), (0.015, 0.015, 0.024), lambda c: (1 - 0.6 * max(0, c.z), 1 - 0.6 * max(0, c.z), 1), seg=20, rings=14)
    d.data.materials.append(K.mat("VerDropM", "#EBD9B4", rough=0.2, coat=0.6, sss=0.3))
    obs.append(d)
    return obs


def _jar(gold):
    """Glass jar with a lip, honey-gold vines and a burning candle. Stands at the origin."""
    g = U.N("VerGlass")                                              # cheap clean glass: bright rims, clear middle
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.42
    gl = g.add("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.06
    df = g.add("ShaderNodeEmission")
    df.inputs["Color"].default_value = (*lin("#FFF3DC"), 1)
    df.inputs["Strength"].default_value = 0.80
    ad = g.add("ShaderNodeMixShader")
    ad.inputs[0].default_value = 0.55
    g.link(gl.outputs[0], ad.inputs[1])
    g.link(df.outputs[0], ad.inputs[2])
    tr = g.add("ShaderNodeBsdfTransparent")
    tr.inputs["Color"].default_value = (*lin("#FFFBF0"), 1)
    mx = g.add("ShaderNodeMixShader")
    g.link(g.math("ADD", g.math("MULTIPLY", g.math("POWER", lw.outputs["Facing"], 1.7), 0.95), 0.070, clamp=True), mx.inputs[0])
    g.link(tr.outputs[0], mx.inputs[1])
    g.link(ad.outputs[0], mx.inputs[2])
    g.link(mx.outputs[0], g.out.inputs["Surface"])
    glass = g.m
    obs = []

    def lathe(n, prof, mt, seg=72, twist=None):
        vs, fs = [], []
        for z, q in prof:
            vs += [(math.cos(2 * math.pi * i / seg) * q, math.sin(2 * math.pi * i / seg) * q, z + (twist(2 * math.pi * i / seg, z) if twist else 0)) for i in range(seg)]
        for k in range(len(prof) - 1):
            fs += [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for i in range(seg)]
        fs.append(tuple(range(seg))[::-1])
        o = K.surface(n, vs, fs, [(0, 0)] * len(vs), mt)
        obs.append(o)
        return o
    prof = [(0.012, .02), (0.004, .20), (0.012, .245), (0.045, .272), (0.12, .285), (0.24, .290), (0.36, .285), (0.445, .262), (0.500, .232), (0.525, .222), (0.600, .222), (0.612, .238), (0.630, .240), (0.640, .230)]
    j = lathe("VerJar", prof, glass)
    F._camera_only(j)
    for z, q, r in ((0.632, .232, .0075), (0.548, .225, .0052), (0.578, .225, .0042)):
        o = K.tube(f"VerLip{z}", [(math.cos(a) * q, math.sin(a) * q, z) for a in np.linspace(0, 6.283, 61)[:-1]], r, glass, cyclic=True)
        F._camera_only(o)
        obs.append(o)
    obs.append(K.tube("VerGoldRing", [(math.cos(a) * .226, math.sin(a) * .226, .522 + .004 * math.sin(5 * a)) for a in np.linspace(0, 6.283, 61)[:-1]], 0.0062, gold, cyclic=True))
    # candle
    wax = K.mat("VerWax", "#FFEBC4", rough=0.45, sss=0.6, emit=0.42, ecol="#FFC878")
    lathe("VerCandle", [(0.030, .130), (0.036, .142), (0.215, .140), (0.232, .134), (0.238, .118), (0.222, .100), (0.212, .02)], wax, twist=lambda a, z: 0.010 * math.sin(2 * a) if z > 0.2 else 0)
    obs.append(K.tube("VerWick", [(0, 0, .205), (0.003, 0, .245), (0.008, 0, .268)], 0.0050, K.mat("VerWickM", "#3A2416", rough=0.8)))
    fl = U.ellipsoid("VerFlame", (0.006, 0, .325), (.026, .026, .074), lambda c: (1 - .80 * max(0, c.z) ** 0.8, 1 - .80 * max(0, c.z) ** 0.8, 1), seg=28, rings=22)
    fl.data.materials.append(K.mat("VerFlameM", "#FFF3C4", emit=8.0, ecol="#FFD680"))
    fl.lightgroup = U.RIM_GROUP
    F._camera_only(fl)
    obs += [fl, K.lamp("VerCandleL", (0, 0, .36), 7.0, "#FFBE6A", 0.05), K.lamp("VerCandleF", (-0.05, -0.36, .30), 2.4, "#FFC078", 0.12), K.halo("VerFlameHalo", (0, 0, .32), .20, "#FFCB74", 1.4, power=2.0, alpha=0.42)]
    # vines climbing round the glass
    vine = K.mat("VerVine", "#B08B34", metal=0.35, rough=0.42)
    leaf = K.mat("VerVineLeaf", "#C9B24A", rough=0.5, sss=0.25)
    rj = lambda z: float(np.interp(z, [p[0] for p in prof[2:]], [p[1] for p in prof[2:]])) + 0.008
    rnd = np.random.default_rng(8)
    for k, (a0, turns, z0, z1) in enumerate(((3.4, 0.62, 0.02, 0.46), (5.9, -0.66, 0.03, 0.40), (4.4, 0.34, 0.02, 0.30), (0.6, 0.5, 0.02, 0.52), (2.2, -0.5, 0.02, 0.44))):
        pts = []
        for t in np.linspace(0, 1, 26):
            z = z0 + (z1 - z0) * t + 0.022 * math.sin(9 * t + k)
            a = a0 + turns * 2 * math.pi * t * 0.55 + 0.10 * math.sin(7 * t + 2 * k)
            pts.append(Vector((math.cos(a) * rj(z), math.sin(a) * rj(z), z)))
        obs.append(K.tube(f"VerVn{k}", pts, 0.0052, vine, radii=list(np.linspace(1.2, 0.5, 26))))
        for i in range(3, 25, 3):
            p = pts[i]
            o_ = Vector((p.x, p.y, 0)).normalized()
            d = (o_ * 0.5 + Vector((-o_.y, o_.x, 0)) * rnd.choice([-1, 1]) + Vector((0, 0, rnd.uniform(-0.3, 1.0)))).normalized()
            f = U.leaf(f"VerVl{k}{i}", p, p + d * rnd.uniform(0.032, 0.052), 0.011, normal=o_, nu=5, nv=10, cup=0.35)
            f.data.materials.append(leaf)
            obs.append(f)
    return obs


def _feather_mat():
    g = U.N("VerFeather")
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    oi = g.add("ShaderNodeObjectInfo")
    c = g.mix(oi.outputs["Random"], "#5F5E6E", "#9A98A6")
    c = g.mix(g.math("MULTIPLY", g.ramp(t, ((0.55, 0.0), (1.0, 1.0))), 0.75), c, "#D6D3DA")
    c = g.mix(g.math("MULTIPLY", g.ramp(e, ((0.0, 0.8), (0.10, 0.0))), 0.6), c, "#E6E2E4")
    barb = g.math("SINE", g.math("ADD", g.math("MULTIPLY", t, 150.0), g.math("MULTIPLY", e, -60.0)))
    c = g.mix(g.math("MULTIPLY", g.ramp(barb, ((0.6, 0.0), (1.0, 1.0))), 0.18), c, "#3E3C4A")
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.72
    b.inputs["Sheen Weight"].default_value = 0.4
    b.inputs["Subsurface Weight"].default_value = 0.15
    b.inputs["Subsurface Scale"].default_value = 0.03
    g.link(b.outputs[0], g.out.inputs["Surface"])
    return g.m


def build(pose="idle", expr=None, seed=511, hair_scale=1.0, props=True):
    rg = K.Rig("vera", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)
    gold = K.mat("VerGold", "#D9A03E", metal=1.0, rough=0.25)

    def shape(c):
        f = c.y < 0
        disc = math.exp(-(((abs(c.x) - 0.40) / 0.32) ** 2 + ((c.z + 0.12) / 0.42) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.30) / 0.42) ** 2)
        return (1 + 0.08 * ck, 1 + 0.07 * disc, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.985, iris_off=(0.0, 0.0), rim=("#33241E", 0.0056, 0, 360), ink="#5A4C50", iris_glow=0.24,
                         lash=2, lash_w=0.0050, lash_len=0.12, mouth_map={k: "none" for k in ("open", "grin", "cat", "smile", "o", "small_o", "frown", "wavy")})
    beak, bq = _beak(face, {"open": 0.8, "grin": 1.0, "o": 0.9, "small_o": 0.4}.get(face.expr.get("mouth"), 0.0))

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.018 * np.sin(p[:, 0] * 31 + p[:, 2] * 17)
        r, t = K.fullc(p, GY, GYT)
        r, t = K.tint(r, t, 0.35 * (np.sin(p[:, 0] * 47 + 5 * np.sin(p[:, 2] * 13)) > 0.55), DG, DGT)
        disc = np.sqrt(((ax - 0.250) / 0.275) ** 2 + ((y + 0.020) / 0.290) ** 2)
        low = np.sqrt((x / 0.415) ** 2 + ((y + 0.225) / 0.225) ** 2)
        m = np.maximum(fur.smoothstep(1.08, 0.90, disc + w), fur.smoothstep(1.06, 0.88, low + w)) * (z > -0.6)
        wedge = fur.smoothstep(0.105, 0.040, ax - 0.30 * np.clip(y - 0.02, 0, 0.5)) * fur.smoothstep(-0.07, 0.10, y)
        m = m * (1 - wedge)
        r, t = K.tint(r, t, m, WH, WHT)
        r, t = K.tint(r, t, wedge * 0.7, "#6E6A76", "#AAA6B2")
        for s in (-1, 1):                                                  # brow flecks
            u, v = (x - s * 0.150) * 0.55 + s * (y - 0.190) * 0.83, -s * (x - s * 0.150) * 0.83 + (y - 0.190) * 0.55
            r, t = K.tint(r, t, np.exp(-((u / 0.040) ** 2 + (v / 0.020) ** 2)) * 1.1 * (z > -0.5), "#6A6470", "#9A94A0")
        r, t = K.tint(r, t, np.exp(-(((ax - 0.05) / 0.05) ** 2 + ((y + 0.08) / 0.08) ** 2)) * 0.35, "#C09A6C", "#EBD3AE")   # honey tint beside the beak
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.18 * face.blush, "#EFB6A8", "#FFDCD2")
        return K.vary(r, t, rng, 0.06)
    SF = rg.surf(head)
    fl_at, fl_n = SF.cast(rg.H, (0.40, -0.52, 0.74))
    hf = rg.head_coat(hcol, 0.150, front=0.46, cheek=0.35, spots=((bq + Vector((0, -0.01, -0.02)), 0.022, 0.050),), locks=2700, strands=58, spread=0.022, lift=0.28, side_lift=0.20)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs, beak)
    if face.expr.get("mouth") not in ("open", "grin", "o", "small_o"):
        rg.relief("beak", "head", beak, lift=0.030, bulge=0.05, skins=[head])

    # ---------------------------------------------------------------- big plumed ears
    esk = U.velvet("VerEarSkin", "#B9B0B8", attr="skin_col", grain=0.3, sss=0.4, sss_radius=(1.0, 0.6, 0.5))
    for s in (-1, 1):
        e = K.ear(f"VerEar{s}", 0.190, 0.52, 0.060, 0.070, esk, sharp=2.6)
        c0, n0, _ = geo.mesh_arrays(e)
        inn = fur.smoothstep(0.1, -0.5, n0[:, 1])[:, None]
        U.paint(e, lin("#9A98A4") * (1 - inn) + lin("#D6C4C6") * inn)

        def ecol(p, n, rng):
            r, t = K.fullc(p, "#7E7B88", "#C2BEC8")
            inn = fur.smoothstep(0.1, -0.5, n[:, 1])
            r, t = K.tint(r, t, inn * 0.85, "#D2C2C6", "#FFF6F2")
            r, t = K.tint(r, t, fur.smoothstep(0.30, 0.50, p[:, 2]) * 0.5, "#BDB6C0", "#F6F0F2")
            return K.vary(r, t, rng, 0.06)
        fan = lambda p, n: np.c_[p[:, 0] * 3.4, p[:, 0] * 0 + 0.05, np.ones(len(p))]
        eh = rg.coat(e, f"EarFur{s}", ecol, fan, 0.175, under=90000, locks=1100, strands=44, spread=0.016, lift=0.34, curl=0.10)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.420, 0.02, 0.290))) @ Euler((math.radians(-6), math.radians(s * 42), math.radians(-s * 12))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + eh, "head", "y", s * 9.0, to=M_)
    sg = K.put(_sprig(), K.frame(fl_at + fl_n * 0.050, (fl_n * 0.6 + Vector((0.05, -1, 0.15))).normalized(), roll=0.05))
    rg.add("head", rg.place(sg, at=(335, 121, 104)))
    rg.relief("sprig", "head", sg, lift=0.02, bulge=0.05)

    # ---------------------------------------------------------------- body
    body = U.ellipsoid("VerBody", (0, 0.02, 0.440), (0.500, 0.450, 0.435), lambda c: (1 + 0.03 * max(0, -c.z), 1, 1))

    def bcol(p, n, rng):
        r, t = K.fullc(p, "#D9CBBE", "#FFF9F0")
        back = np.maximum(fur.smoothstep(0.36, 0.46, np.abs(p[:, 0]) + 0.02 * np.sin(p[:, 2] * 30)), fur.smoothstep(-0.05, 0.12, p[:, 1]))
        r, t = K.tint(r, t, back, GY, GYT)
        r, t = K.tint(r, t, fur.smoothstep(0.42, 0.12, p[:, 2]) * (1 - back) * 0.45, "#C9A98C", "#F6DFC6")
        return K.vary(r, t, rng, 0.06)
    rg.skin(body, bcol)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    bf = rg.coat(body, "BodyFur", bcol, down, 0.130, under=220000, locks=1700, strands=56, spread=0.024, lift=0.30, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    # ---------------------------------------------------------------- wings: left folded, right one rests on the jar
    fm = _feather_mat()
    skin = U.velvet("VerHand", "#C9A890", grain=0.3, sss=0.4, sss_radius=(1.0, 0.5, 0.35), rough=0.55)
    claw = K.mat("VerClaw", "#94786A", rough=0.35, coat=0.3)
    walk = pose == "walk"                                       # carries the jar in the wing when it walks
    JAR, JS = (Vector((0.330, -0.560, 0.215)), 0.58) if walk else (Vector((0.720, -0.260, 0.0)), 1.12)
    wcol = lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, "#7A7886", "#BDBAC6"), 0.6 * (np.sin(p[:, 0] * 40 + p[:, 2] * 53 + 3 * np.sin(p[:, 1] * 31)) > 0.35), "#9C99A6", "#EDEAEE"), rng, 0.07)
    for s in (-1, 1):
        if s < 0:
            P_ = [Vector((-0.42, 0.02, 0.760)), Vector((-0.540, -0.03, 0.56)), Vector((-0.520, -0.06, 0.32)), Vector((-0.44, -0.08, 0.16))]
            rad = [0.120, 0.135, 0.105, 0.045]
        else:
            P_ = [Vector((0.40, 0.00, 0.760)), Vector((0.55, -0.22, 0.680)), JAR + Vector((0.02, 0.05, 0.66 * JS + 0.04))] if walk else [Vector((0.40, 0.00, 0.780)), Vector((0.60, -0.10, 0.800)), Vector((0.715, -0.28, 0.790))]
            rad = [0.130, 0.130, 0.090]
        arm = K.limb(f"VerArm{s}", P_, rad, U.velvet("VerArmSkin", GY, grain=0.2), res=0.018)
        flow = lambda p, n, d=np.array((P_[-1] - P_[0]).normalized()): np.tile(d + np.array([0, 0, -0.25]), (len(p), 1))
        af = rg.coat(arm, f"ArmFur{s}", wcol, flow, 0.115, under=80000, locks=700, strands=48, spread=0.021, lift=0.32)
        blades = []
        for row in range(4):
            for i in range(5):
                q = i / 4
                if s < 0:
                    r0 = Vector((-(0.600 - 0.06 * q), -0.06 + 0.32 * q, 0.62 - 0.105 * row))
                    d = Vector((0.12, 0.10 + 0.12 * q, -1)).normalized()
                    nn = (-1, 0.35 * q, 0.10)
                else:
                    r0 = Vector((0.46 + 0.05 * row, 0.05 + 0.055 * i, 0.72 - 0.04 * row))
                    d = Vector((0.25, 0.10 * q, -1)).normalized()
                    nn = (0.6, -0.8, 0.10)
                f = U.leaf(f"VerFlight{s}{row}{i}", r0, r0 + d * (0.235 + 0.03 * math.sin(3 * i + row)), 0.047, normal=nn, cup=0.18, sharp=0.80, nu=9, nv=24)
                f.data.materials.append(fm)
                blades.append(f)
        obs = [arm] + af + blades
        if s > 0:
            hd = K.paw("VerHandR", JAR + Vector((0.0, -0.07 if walk else -0.125, 0.655 * JS + (0.0 if walk else 0.005))), (0.02, -0.95, -0.42), (0, -0.35, 1), 0.080, 4, skin, long=0.72, fan=0.36, curl=0.55, claw=claw, claw_len=0.30)
            hz = K.fuzz(rg, [o for o in hd if "Cl" not in o.name], U.cols("#C0A088", "#EFD9C8"), length=0.007, lift=0.4)
            obs += hd + hz
            if not walk:
                rg.relief("handR", "Wing1", hd, hz, lift=0.0, bulge=0.05, depth=0.47)
        rg.joint(f"Wing{s}", tuple(P_[0]), obs, "body", "y", s * 5.0)
        ft = K.paw(f"VerFoot{s}", (s * 0.225, -0.385, 0.062), (s * 0.12, -1, -0.10), (0, 0, 1), 0.098, 3, skin, long=0.80, fan=0.44, curl=0.20, thick=0.62, claw=claw, claw_len=0.40)
        fz = K.fuzz(rg, [o for o in ft if "Cl" not in o.name], U.cols("#C0A088", "#EFD9C8"), length=0.007, lift=0.4)
        rg.joint(f"Foot{s}", (s * 0.225, -0.20, 0.12), ft + fz, "feet")
        rg.relief("footL" if s < 0 else "footR", f"Foot{s}", ft, fz, lift=0.0, bulge=0.05)
    tl = []
    for i in range(7):
        q = i / 6 - 0.5
        r0 = Vector((q * 0.20, 0.40, 0.30))
        f = U.leaf(f"VerTailF{i}", r0, r0 + Vector((q * 0.45, 0.62, -0.38)).normalized() * 0.36, 0.055, normal=(q, 0.4, 1), cup=0.15, sharp=0.8)
        f.data.materials.append(fm)
        tl.append(f)
    rg.joint("Tail", (0, 0.40, 0.30), tl, "body", "x", 7.0)

    # ---------------------------------------------------------------- ribbon collar, bow and bell
    rib = U.velvet("VerRibbon", "#7F9CD0", attr="skin_col", grain=0.12, scale=60, sss=0.12, sheen=0.5, rough=0.36, bump=0.0)

    def band(u, v):
        a = 2 * math.pi * u
        k = 1.0 + 0.012 * math.sin(9 * a)
        return (math.cos(a) * 0.475 * k, 0.0 + math.sin(a) * 0.480 * k, 0.735 + 0.055 * math.sin(a) + (v - 0.5) * 0.075 + 0.006 * math.sin(11 * a))
    bd = K.sheet("VerBand", band, rib, nu=120, nv=6, thick=0.008, cyclic=True)
    co, _, _ = geo.mesh_arrays(bd)
    k = (0.5 + 0.5 * np.sin(co[:, 0] * 9))[:, None]
    U.paint(bd, lin("#7C94C8") * (1 - k) + lin("#A99AE0") * k)
    rg.add("body", bd)
    bq_ = Vector((0.0, -0.545, 0.690))
    bw = K.put(_bow(gold), Matrix.Translation(bq_) @ Matrix.Rotation(math.radians(-4), 4, "X") @ Matrix.Rotation(math.radians(-5), 4, "Y") @ Matrix.Scale(1.12, 4))
    rg.joint("Bell", tuple(bq_ + Vector((0, 0, 0.06))), bw, "body", "y", 6.0)
    rg.relief("bow", "Bell", bw, bd, lift=0.05, bulge=0.07)
    if props:
        jr = K.put(_jar(gold), Matrix.Translation(JAR) @ Matrix.Scale(JS, 4))
        if not walk:
            rg.place(jr, at=(474, 453, 166))
            rg.relief("jar", "Jar", [o for o in jr if o.type != "LIGHT"], lift=0.0, bulge=0.16, depth=0.24, glow=0.95, group=U.RIM_GROUP)
        rg.joint("Jar", tuple(JAR), jr, "body" if walk else "root")
    return rg.finish((0, -0.05, 0.84), center=(0.03, -0.02, 1.00))


def idle(A, ph, i):
    """Rocks the head from one side to the other and winks over the candle."""
    s = math.sin(ph)
    A.rot("head", x=1.5 * math.cos(2 * ph), y=16 * (0.5 - 0.5 * math.cos(ph)), z=5 * s)
    for k in (-1, 1):
        A.rot(f"Ear{k}", y=k * 6 * math.sin(ph + 0.5 * k))
    A.rot("Bell", y=7 * math.sin(ph - 0.9))
    A.rot("Wing-1", y=3 * s)
    fl = 1 + 0.10 * math.sin(3 * ph) + 0.08 * math.sin(5 * ph + 1)
    A.glow("VerCandle", fl)
    A.glow("VerFlame", fl)
    A.blink(6 <= i <= 9, side=1)
