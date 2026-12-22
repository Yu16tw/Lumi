"""YULIAN - lavender moon kitten with the star wand, from the user's reference #6.

Its own things only: the two pearl crescents, the jewel-and-blossom hair band, the
golden wand with its rose star and the woven basket of tiny flowers."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

WH, WHT, LA, LAT = "#E6D8E2", "#FFFCFD", "#8E7DB4", "#CFC0EA"
HEAD, R = (0, -0.18, 1.190), (0.590, 0.500, 0.480)
FACE = dict(
    eye_sep=0.252, eye_y=-0.070, eye_r=0.116, eye_sx=0.99, eye_sy=1.02, eye_depth=0.62, eye_embed=0.24, eye_toe=0.42, eye_tilt=4.0,
    pupil_r=0.46, iris_r=1.0, highlights=((-0.16, 0.44, 0.17, 1.0), (0.20, 0.30, 0.09, 1.0), (0.26, -0.40, 0.09, 1.0), (-0.36, -0.10, 0.05, 1.0)),
    nose_y=-0.158, nose_size=0.036, mouth_y=-0.240, mouth_w=0.100, mouth_h=0.55, teeth=False, brows=False,
    cheek_x=0.340, cheek_y=-0.190, cheek_r=0.115, plate_a=0.48, plate_b=0.36, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#6432AA", iris_light="#C892F8", ring="#2C1450", pupil="#140826", skin="#EEE0EC", nose_col="#F29A9C", line_w=0.0044)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-4, -14, 2), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, -10, 0), sq=(1.03, 1.03, 0.94)),
    "walk": dict(h=0.0, tilt=(0, 0, 0), head=(-2, -5, 0), sq=(1, 1, 1)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, 12, 4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "yul_smile", "happy": "joy", "sleep": "sleep", "interact": "love", "walk": "yul_smile"}
F.EXPRESSIONS.setdefault("yul_smile", dict(eyes="open", mouth="smile", brows="none", blush=0.9))
CLOSEUP = (1.32, 1.90)
SHOT = dict(yaw=-24, pitch=4, size=2.44, crop=None)
LIGHT = dict(key=396, fill=76, rim=1500, top=342, world=0.31, key_col="#FFF0E2", fill_col="#E8E2FF",
             rim_l="#FFE0C0", rim_r="#FFD8AE", top_col="#FFF4EA", sky="#EEEEFF", ground="#F0DCD8")


def _crescent(name, r, spark):
    """Pearl crescent: smooth horned moon with mother-of-pearl sheen."""
    g = U.N("YulPearl" + name)
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.45
    c = g.ramp(lw.outputs["Facing"], ((0.0, "#FFF6E6"), (0.35, "#F6DDE8"), (0.6, "#CFE0FA"), (0.85, "#FFE8C8"), (1.0, "#FFFFFF")))
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.16
    b.inputs["Roughness"].default_value = 0.16
    b.inputs["Metallic"].default_value = 0.35
    b.inputs["Coat Weight"].default_value = 1.0
    g.link(b.outputs[0], g.out.inputs["Surface"])
    a0, a1 = math.radians(40), math.radians(330)
    pts, W, H = [], [], []
    for t in np.linspace(0, 1, 25):
        a = a0 + (a1 - a0) * t
        k = max(0.0, math.sin(math.pi * t))
        cr = r * (0.86 - 0.10 * k)
        pts.append((math.cos(a) * cr + 0.10 * r, 0, math.sin(a) * cr))
        W.append(r * (0.015 + 0.250 * k ** 0.85))
        H.append(r * (0.015 + 0.130 * k ** 0.8))
    o = K.sweep(name, pts, W, g.m, H=H, nu=28, nv=90, up=(0, 1, 0))
    obs = [o]
    for i, t in enumerate((0.30, 0.44, 0.60)):
        a = a0 + (a1 - a0) * t
        p = Vector((math.cos(a) * r * 0.80 + 0.10 * r, -r * 0.13, math.sin(a) * r * 0.80))
        s = geo.uv_sphere(f"{name}Sp{i}", r=r * 0.035, seg=10, rings=8, loc=tuple(p))
        s.data.materials.append(spark)
        obs.append(s)
    return obs


def _jewel(name, r, mats, sides=6):
    v = [(0, -r * 0.62, 0)] + [(math.cos(2 * math.pi * i / sides) * r * .58, -r * .50, math.sin(2 * math.pi * i / sides) * r * .58) for i in range(sides)] + \
        [(math.cos(2 * math.pi * i / sides) * r, -r * .10, math.sin(2 * math.pi * i / sides) * r) for i in range(sides)] + [(0, r * 0.55, 0)]
    n = sides
    f = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)] + [(1 + i, 1 + (i + 1) % n, 1 + n + (i + 1) % n, 1 + n + i) for i in range(n)] + [(1 + n + i, 1 + n + (i + 1) % n, 1 + 2 * n) for i in range(n)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    for m in mats:
        me.materials.append(m)
    for p in me.polygons:
        p.material_index = (p.index * 2 + p.index // n) % len(mats)
    o = bpy.data.objects.new(name, me)
    geo.link(o)
    return o


def _bits(SF, H, fz):
    """Band of jewels, blossoms, gold leaves and berries over the brow; `fz` =
    list of (direction, blossom size) spots."""
    gold = K.mat("YulGoldB", "#E8B656", metal=1.0, rough=0.28, emit=0.10, ecol="#FFC868")
    blue = [K.crystal_mat("YulBlA", "#3C8CE8", 0.40), K.crystal_mat("YulBlB", "#9CD2FF", 0.70), K.crystal_mat("YulBlC", "#2458C0", 0.30)]
    rose = [K.crystal_mat("YulRoA", "#EE6E94", 0.35), K.crystal_mat("YulRoB", "#FFB6CC", 0.55)]
    pet = [K.blade_mat("YulPetA", "#F0B8D0", "#FFF2F6", glow=0.05, alpha=1.0), K.blade_mat("YulPetB", "#C8B2F0", "#F4ECFF", glow=0.05, alpha=1.0), K.blade_mat("YulPetC", "#F6D6A8", "#FFF6E2", glow=0.05, alpha=1.0)]
    lf = K.mat("YulLeafB", "#8CB07A", rough=0.5, sss=0.25)
    rnd = np.random.default_rng(14)
    obs = []
    for k, (d, kind, r) in enumerate(fz):
        q, n = SF.cast(H, d)
        f = (n * 0.6 + Vector((0, -1, 0.05))).normalized()
        M_ = K.frame(q + n * 0.082, f, roll=rnd.uniform(0, 6)) @ Matrix.Scale(1.38, 4)
        J = []
        if kind == "j":
            J.append(_jewel(f"YulJ{k}", r, blue if k % 2 == 0 else rose))
        elif kind == "f":
            for i in range(5):
                a = 2 * math.pi * i / 5
                dd = Vector((math.cos(a), -0.25, math.sin(a)))
                o = K.petal(f"YulF{k}{i}", dd * r * 0.05, dd * r, r * 0.42, a=0.65, b=0.28, cup=0.3)
                o.data.materials.append(pet[k % 3])
                J.append(o)
            c = geo.uv_sphere(f"YulFc{k}", r=r * 0.16, seg=12, rings=8, loc=(0, -r * 0.14, 0))
            c.data.materials.append(gold)
            J.append(c)
        elif kind == "g":
            for i in range(5):
                a = 2 * math.pi * i / 5 + 0.4
                o = U.leaf(f"YulG{k}{i}", (0, 0, 0), (math.cos(a) * r, -r * 0.3, math.sin(a) * r), r * 0.24, nu=5, nv=10, cup=0.4)
                o.data.materials.append(gold)
                J.append(o)
        else:
            for i in range(3):
                a = rnd.uniform(0, 6.28)
                o = U.leaf(f"YulL{k}{i}", (0, 0, 0), (math.cos(a) * r, -r * 0.2, math.sin(a) * r), r * 0.22, nu=5, nv=10, cup=0.3)
                o.data.materials.append(lf)
                J.append(o)
        for i in range(2):
            b = geo.uv_sphere(f"YulBd{k}{i}", r=rnd.uniform(0.006, 0.011), seg=12, rings=8, loc=(rnd.uniform(-1, 1) * r * 1.2, -0.01, rnd.uniform(-1, 1) * r * 1.2))
            b.data.materials.append([gold, rose[1], blue[1]][(k + i) % 3])
            J.append(b)
        obs += K.put(J, M_)
    return obs


def _wand(gold):
    """Twisted gold rod with a rose-crystal star; runs along +Z from the origin."""
    L = 0.52
    cry = K.mat("YulRod", "#FBE3C6", rough=0.12, coat=1.0, sss=0.3, emit=0.10)
    obs = [K.tube("YulRodCore", [(0, 0, L * t) for t in np.linspace(0, 1, 6)], 0.0135, cry)]
    for k in range(2):
        obs.append(K.tube(f"YulRodTw{k}", [(math.cos(a + k * math.pi) * 0.0150, math.sin(a + k * math.pi) * 0.0150, L * a / 37.0) for a in np.linspace(0, 37.0, 150)], 0.0048, gold, res=2))
    for z, r in ((0.0, 0.022), (-0.018, 0.015), (L, 0.024), (L * 0.80, 0.019)):
        b = U.ellipsoid(f"YulRodB{z}", (0, 0, z), (r, r, r * 0.8), seg=24, rings=16)
        b.data.materials.append(gold)
        obs.append(b)
    dr = U.ellipsoid("YulRodDrop", (0, 0, -0.058), (0.017, 0.017, 0.032), lambda c: (1 - 0.55 * max(0, c.z), 1 - 0.55 * max(0, c.z), 1), seg=20, rings=14)
    dr.data.materials.append(K.crystal_mat("YulDrop", "#FFB48C", 0.6))
    obs.append(dr)
    for i in range(6):                                          # little crown of gold leaves under the star
        a = 2 * math.pi * i / 6
        o = U.leaf(f"YulCr{i}", (0, 0, L - 0.004), (math.cos(a) * 0.058, math.sin(a) * 0.058, L + 0.030), 0.015, normal=(math.cos(a), math.sin(a), -1), nu=5, nv=10, cup=0.3)
        o.data.materials.append(gold)
        obs.append(o)
    # star
    g = U.N("YulStarM")
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.45
    tc = g.add("ShaderNodeTexCoord")
    nz = g.add("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 9.0
    g.link(tc.outputs["Object"], nz.inputs["Vector"])
    c = g.ramp(g.math("ADD", lw.outputs["Facing"], g.math("MULTIPLY", g.math("SUBTRACT", nz.outputs["Fac"], 0.5), 0.8), clamp=True), ((0.0, "#FFF0C8"), (0.35, "#FFD0A0"), (0.75, "#FFAFA8"), (1.0, "#FFF8EC")))
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.88
    b.inputs["Roughness"].default_value = 0.12
    b.inputs["Coat Weight"].default_value = 1.0
    g.link(b.outputs[0], g.out.inputs["Surface"])
    r = 0.215
    P_ = []
    for i in range(10):                                          # soft pillowy star outline
        a = math.pi / 2 + i * math.pi / 5
        P_.append((math.cos(a) * (r if i % 2 == 0 else r * 0.54), math.sin(a) * (r if i % 2 == 0 else r * 0.54)))
    P_ = np.array(P_ + [P_[0]])
    s = np.linspace(0, 10, 201)[:-1]
    X = np.stack([np.interp(s, np.arange(11), P_[:, i]) for i in range(2)], 1)
    k = np.exp(-np.linspace(-1.6, 1.6, 9) ** 2)
    X = np.stack([np.convolve(np.r_[X[-4:, i], X[:, i], X[:4, i]], k / k.sum(), "valid") for i in range(2)], 1)
    vs, fs, n = [], [], len(X)
    rows = [(1.0, 0.0), (0.94, 0.45), (0.82, 0.78), (0.62, 0.95), (0.34, 1.05), (0.0, 1.10)]
    for sg in (-1, 1):
        for q, h in rows:
            vs += [(x * q, sg * h * 0.036 * (0.45 + 0.55 * min(1, 1.25 - q)) - 0.0, z * q) for x, z in X]
    R_ = len(rows)
    for m in range(2):
        for j in range(R_ - 1):
            for i in range(n):
                a_, b_ = m * R_ * n + j * n, m * R_ * n + (j + 1) * n
                q = (a_ + i, a_ + (i + 1) % n, b_ + (i + 1) % n, b_ + i)
                fs.append(q if m == 0 else q[::-1])
    st = K.surface("YulStar", vs, fs, [(0, 0)] * len(vs), g.m)
    glow = K.mat("YulStarCore", "#FFFFFF", emit=5.0, ecol="#FFF0C8")
    S_ = [st]
    c0 = U.ellipsoid("YulStarC", (0, -0.040, 0), (0.046, 0.014, 0.046), seg=20, rings=14)
    c0.data.materials.append(glow)
    S_.append(c0)
    spk = K.mat("YulStarSp", "#FFFFFF", emit=3.0, ecol="#FFF6E0")
    rnd = np.random.default_rng(2)
    for i in range(26):
        a, q = rnd.uniform(0, 6.28), rnd.uniform(0.02, 0.13)
        o = geo.uv_sphere(f"YulStSp{i}", r=rnd.uniform(0.0022, 0.0046), seg=8, rings=6, loc=(math.cos(a) * q, -0.040, math.sin(a) * q))
        o.data.materials.append(spk)
        S_.append(o)
    for i in range(16):                                         # drifting stardust round the star
        a, q = rnd.uniform(0, 6.28), rnd.uniform(0.24, 0.40)
        o = F.star_mesh(f"YulFly{i}", rnd.uniform(0.008, 0.019), points=4, inner=0.30, depth=0.2)
        o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
        o.location = (math.cos(a) * q, rnd.uniform(-0.05, 0.05), math.sin(a) * q)
        o.data.materials.append(K.mat("YulFlyM", "#FFE7A8", emit=2.6, ecol="#FFD98A"))
        F._camera_only(o)
        S_.append(o)
    for o in S_:
        o.lightgroup = U.RIM_GROUP
    S_ += [K.lamp("YulStL", (0, -0.16, 0), 4.0, "#FFC48A", 0.12), K.lamp("YulStL2", (-0.14, 0.06, -0.10), 2.4, "#FFC48A", 0.10), K.halo("YulStHalo", (0, 0.02, 0), 0.34, "#FFD49C", 1.3, power=1.8, alpha=0.40)]
    K.put(S_, Matrix.Translation((0, 0, L + 0.150)))
    return obs, S_, Vector((0, 0, L + 0.15))


def _basket(rg):
    """Hand-woven willow basket: ribs, braided rows, rim, handle, blossoms."""
    w1 = U.velvet("YulWil1", "#7E5630", grain=0.6, scale=80, sss=0.08, sheen=0.1, rough=0.62, bump=0.008)
    w2 = U.velvet("YulWil2", "#A87C44", grain=0.6, scale=80, sss=0.08, sheen=0.1, rough=0.62, bump=0.008)
    obs = []
    rad = lambda z: float(np.interp(z, (0, .03, .10, .18, .25), (.165, .215, .262, .285, .290)))
    nrib = 22
    for i in range(nrib):
        a = 2 * math.pi * i / nrib
        obs.append(K.tube(f"YulRib{i}", [(math.cos(a) * rad(z), math.sin(a) * rad(z), z) for z in np.linspace(0.0, 0.250, 8)], 0.0088, w1))
    for j in range(10):
        z = 0.018 + 0.0245 * j
        pts = []
        for i in range(nrib * 4):
            a = 2 * math.pi * i / (nrib * 4)
            q = rad(z) + 0.0125 * math.cos(a * nrib + (j % 2) * math.pi)
            pts.append((math.cos(a) * q, math.sin(a) * q, z + 0.002 * math.sin(5 * a + j)))
        obs.append(K.tube(f"YulRow{j}", pts, 0.0118, w1 if j % 3 == 0 else w2, cyclic=True, res=2))
    for k in range(3):                                           # braided rim and handle
        obs.append(K.tube(f"YulRim{k}", [(math.cos(a) * (0.292 + 0.013 * math.cos(16 * a + 2.1 * k)), math.sin(a) * (0.292 + 0.013 * math.cos(16 * a + 2.1 * k)), 0.262 + 0.013 * math.sin(16 * a + 2.1 * k)) for a in np.linspace(0, 6.283, 161)[:-1]], 0.0115, [w1, w2, w2][k], cyclic=True, res=2))
        hp = []
        for t in np.linspace(0, 1, 60):
            a = math.pi * t
            q = 0.012
            hp.append((-math.cos(a) * 0.285 + q * math.cos(30 * t + 2.1 * k) * math.cos(a), q * math.sin(30 * t + 2.1 * k), 0.24 + math.sin(a) * 0.300 + q * math.cos(30 * t + 2.1 * k) * math.sin(a)))
        obs.append(K.tube(f"YulHandle{k}", hp, 0.0105, [w1, w2, w1][k], res=2))
    bt = U.ellipsoid("YulBasketIn", (0, 0, 0.235), (0.272, 0.272, 0.030), seg=48, rings=12)
    bt.data.materials.append(K.mat("YulMossB", "#5F7A3E", rough=0.9))
    obs.append(bt)
    pet = [K.blade_mat("YulBf0", "#E98CAE", "#FFD2DE", glow=0.04, alpha=1.0), K.blade_mat("YulBf1", "#F3D7C2", "#FFF8F0", glow=0.04, alpha=1.0), K.blade_mat("YulBf2", "#A890E0", "#DCCEFA", glow=0.04, alpha=1.0),
           K.blade_mat("YulBf3", "#F0BE7A", "#FFE8BE", glow=0.04, alpha=1.0)]
    gr = [K.mat("YulBg0", "#7BA25A", rough=0.5, sss=0.25), K.mat("YulBg1", "#9ABB74", rough=0.5, sss=0.25)]
    ye = K.mat("YulBy", "#E8B23C", rough=0.5)
    rnd = np.random.default_rng(21)
    for i in range(46):
        a, q = rnd.uniform(0, 6.28), 0.285 * math.sqrt(rnd.random())
        c = Vector((math.cos(a) * q, math.sin(a) * q, 0.262 + 0.085 * (1 - (q / 0.285) ** 2) + rnd.uniform(0, 0.025)))
        n = (Vector((c.x * 2.2, c.y * 2.2 - 0.25, 0.7)) + Vector(rnd.normal(size=3)) * 0.25).normalized()
        r = rnd.uniform(0.030, 0.052)
        M_ = K.frame(c, n, up=(0.1, 1, 0.2), roll=rnd.uniform(0, 6))
        J = []
        np_ = 5 if i % 3 else 6
        for k in range(np_):
            t = 2 * math.pi * k / np_
            d = Vector((math.cos(t), -0.35, math.sin(t)))
            o = K.petal(f"YulBp{i}{k}", d * r * 0.05, d * r, r * 0.40, a=0.65, b=0.28, cup=0.32, nu=7, nv=10)
            o.data.materials.append(pet[i % 4])
            J.append(o)
        b = geo.uv_sphere(f"YulBc{i}", r=r * 0.17, seg=10, rings=8, loc=(0, -r * 0.16, 0))
        b.data.materials.append(ye)
        J.append(b)
        obs += K.put(J, M_)
    for i in range(54):
        a, q = rnd.uniform(0, 6.28), rnd.uniform(0.16, 0.30)
        c = Vector((math.cos(a) * q, math.sin(a) * q, 0.255 + rnd.uniform(0, 0.03)))
        d = (Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, rnd.uniform(-0.4, 0.9))) + Vector(rnd.normal(size=3)) * 0.35).normalized()
        L = rnd.uniform(0.045, 0.095)
        o = U.leaf(f"YulBl{i}", c, c + d * L, L * 0.22, normal=(0, 0, 1), nu=5, nv=10, cup=0.3)
        o.data.materials.append(gr[i % 2])
        obs.append(o)
    return obs


def build(pose="idle", expr=None, seed=911, hair_scale=1.0, props=True):
    rg = K.Rig("yulian", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)
    gold = K.mat("YulGold", "#E6B050", metal=1.0, rough=0.26, emit=0.08, ecol="#FFC868")
    pink = U.velvet("YulPink", "#F6E2DE", grain=0.25, sss=0.55, sss_radius=(1.0, 0.5, 0.45), rough=0.5)

    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.27) ** 2 + ((c.z + 0.42) / 0.20) ** 2)) if f else 0
        pf = math.exp(-(((abs(c.x) - 0.110) / 0.11) ** 2 + ((c.z + 0.47) / 0.11) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.34) / 0.38) ** 2)
        return (1 + 0.07 * ck, 1 + 0.13 * mz + 0.08 * pf + 0.05 * ck, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.985, iris_off=(0.0, 0.0), sclera="#C4AEE6", rim=("#45285E", 0.0036, 0, 360), ink="#5A3A6A", iris_glow=0.34, fibre=0.7,
                         lash=4, lash_w=0.0078, lash_len=0.28, mouth_map={"smile": "wcat", "cat": "wcat", "open": "cub", "grin": "cub"}, cub_w=0.55, o_scale=0.55,
                         mouth_in="#8A2E44", tongue="#F08A96", lip="#8A5068", nose_shape="tri")

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax, w = np.abs(x), 0.018 * np.sin(p[:, 0] * 37 + p[:, 2] * 21)
        r, t = K.fullc(p, WH, WHT)
        cap = fur.smoothstep(0.055, 0.20, y + w - 0.25 * np.exp(-(x / 0.10) ** 2) * 0.35)
        side = fur.smoothstep(0.36, 0.50, ax + w) * fur.smoothstep(-0.20, 0.02, y)
        back = fur.smoothstep(-0.28, -0.50, z)
        r, t = K.tint(r, t, np.maximum.reduce([cap * 0.85, side * 0.85, back * 0.9]), LA, LAT)
        for s in (-1, 1):                                                  # round lilac brow dots
            d = np.hypot(x - s * 0.175, y - 0.150)
            r, t = K.tint(r, t, np.exp(-(d / 0.024) ** 4) * (z > -0.5), "#B484C8", "#CFA2DE")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.5)) * 0.45 * face.blush, "#F2A6C0", "#FFD2E0")
        return K.vary(r, t, rng, 0.05)
    hf = rg.head_coat(hcol, 0.122, front=0.36, cheek=0.55, locks=2500, strands=46, lift=0.23)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)
    wm = K.mat("YulWhisker", "#FFFFFF", rough=0.4, emit=0.25)
    for s in (-1, 1):
        for i in range(3):
            a, n = face.on_face(s * 0.115, -0.190 - 0.018 * i, 0.0)
            rg.add("head", K.whisker(f"YulWh{s}{i}", a, a + Vector((s * 0.36, -0.10, 0.11 - 0.075 * i)), wm, bow=0.10, r=0.0014))

    esk = U.velvet("YulEarSkin", "#D8C4DC", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.42, 0.38))
    for s in (-1, 1):
        e = K.ear(f"YulEar{s}", 0.268, 0.63, 0.058, 0.085, esk, sharp=1.70)
        c0, n0, _ = geo.mesh_arrays(e)
        rim_ = np.abs(c0[:, 0]) / (0.268 * np.clip(1.02 - (c0[:, 2] / 0.63) ** 1.7, 0.03, 1) ** 0.72)
        inn = (fur.smoothstep(0.1, -0.5, n0[:, 1]) * fur.smoothstep(0.92, 0.66, rim_) * fur.smoothstep(0.56, 0.46, c0[:, 2]))[:, None]
        U.paint(e, lin("#D9CCE4") * (1 - inn) + lin("#F4A79A") * inn)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#B6A4D2", "#F2EAFA"), lambda p, n: np.c_[p[:, 0] * 1.0, p[:, 0] * 0 + 0.05, np.ones(len(p))], 0.050, under=70000, locks=420, strands=32, spread=0.012, lift=0.32,
                     density=lambda p, n: fur.smoothstep(-0.32, 0.06, n[:, 1]))
        tf = fur.grow(e, fur.Groom(count=int(4200 * rg.hs), length=0.125, length_var=0.4, lift=0.24, bend=0.2, frizz=0.05, clump=0.5, clump_size=0.02, clump2=0, radius_root=0.0016, radius_tip=0.0002,
                                   density=lambda p, n, s=s: ((n[:, 1] < 0.1) & (-s * p[:, 0] > 0.03) & (p[:, 2] < 0.26)).astype(float), color_fn=U.cols("#EAD8E4", "#FFFFFF"),
                                   comb=lambda p, n, s=s: np.c_[np.full(len(p), s * 0.5), p[:, 0] * 0 - 0.1, np.ones(len(p))], seed=rg.seed()), f"YulEarIn{s}", rg.fur)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.360, 0.02, 0.255))) @ Euler((math.radians(-5), math.radians(s * 27), math.radians(-s * 16))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef + [tf], "head", "y", s * 8.0, to=M_)
        rg.relief("earL" if s < 0 else "earR", f"Ear{s}", tf, lift=0.004, bulge=0.03)

    # ---------------------------------------------------------------- moons and jewel band
    SF = rg.surf(head)
    spark = K.mat("YulSpark", "#FFFFFF", emit=2.5)
    bits = _bits(SF, rg.H, [((-0.60, -0.55, 0.40), "j", .036), ((-0.68, -0.50, 0.30), "f", .046), ((-0.52, -0.58, 0.34), "g", .050), ((-0.74, -0.44, 0.40), "f", .040), ((-0.66, -0.52, 0.18), "l", .060), ((-0.46, -0.60, 0.38), "f", .034),
                                    ((-0.78, -0.40, 0.24), "l", .055), ((-0.30, -0.62, 0.62), "j", .018), ((-0.22, -0.62, 0.66), "f", .026), ((-0.10, -0.60, 0.74), "l", .045),
                                    ((0.02, -0.56, 0.80), "l", .050), ((0.14, -0.56, 0.78), "g", .040), ((0.28, -0.56, 0.72), "j", .034), ((0.40, -0.54, 0.64), "f", .046), ((0.50, -0.52, 0.56), "g", .046), ((0.58, -0.50, 0.46), "f", .044),
                                    ((0.64, -0.48, 0.36), "j", .024), ((0.46, -0.54, 0.62), "l", .055), ((0.66, -0.46, 0.26), "f", .036), ((0.60, -0.48, 0.40), "l", .055), ((0.34, -0.56, 0.68), "f", .036)])
    rg.add("head", bits)
    q, n = SF.cast(rg.H, (-0.42, -0.60, 0.52))
    ma = K.put(_crescent("YulMoonA", 0.150, spark), K.frame(q + n * 0.105, (n * 0.35 + Vector((-0.02, -1, 0.05))).normalized(), roll=math.radians(-28)))
    rg.add("head", rg.place(ma, at=(225, 111, 43)))
    q, n = SF.cast(rg.H, (-0.10, -0.34, 0.95))
    mb = K.put(_crescent("YulMoonB", 0.165, spark), K.frame(q + n * 0.185, (0.0, -1, 0.12), roll=math.radians(-14)))
    rg.add("head", rg.place(mb, at=(246, 49, 43)))
    rg.relief("moonA", "head", ma, bits, lift=0.03, bulge=0.05, group=U.RIM_GROUP)
    rg.relief("moonB", "head", mb, lift=0.0, bulge=0.05, group=U.RIM_GROUP)
    rg.relief("jewels", "head", lift=0.02, bulge=0.04)

    # ---------------------------------------------------------------- sitting body
    body = U.ellipsoid("YulBody", (0, 0.05, 0.420), (0.420, 0.400, 0.420), lambda c: (1 - 0.20 * max(0, c.z) + 0.03 * max(0, -c.z), 1 - 0.14 * max(0, c.z), 1))

    def bcol(p, n, rng):
        r, t = K.fullc(p, LA, LAT)
        w = 0.02 * np.sin(p[:, 2] * 30)
        belly = fur.smoothstep(0.30, 0.18, np.abs(p[:, 0]) + w) * fur.smoothstep(0.06, -0.10, p[:, 1])
        r, t = K.tint(r, t, belly, WH, WHT)
        r, t = K.tint(r, t, fur.smoothstep(0.30, 0.12, p[:, 2]) * (1 - belly) * 0.55, "#D3C2DC", "#FAF2FA")
        return K.vary(r, t, rng, 0.05)
    rg.skin(body, bcol)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    bf = rg.coat(body, "BodyFur", bcol, down, 0.095, under=200000, locks=1600, strands=46, spread=0.019, lift=0.26, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    G = Vector((0.555, -0.560, 0.660))                       # paw on the wand
    wax_ = Vector((0.36, -0.10, 0.93)).normalized()
    arms = {-1: ([(-0.300, -0.10, 0.690), (-0.345, -0.330, 0.575), (-0.150, -0.545, 0.600)], [0.118, 0.115, 0.085], Vector((-0.095, -0.605, 0.610)), Vector((0.85, -0.50, 0.12)), Vector((0.1, -0.4, 1))),
            1: ([(0.300, -0.10, 0.690), (0.420, -0.32, 0.640), (0.520, -0.480, 0.650)], [0.116, 0.108, 0.080], G + Vector((-0.012, 0.030, 0.0)), Vector((0.45, -0.85, 0.10)), Vector((0.35, -0.55, 0.9)))}
    for s, (pts, rad, at, aim, bk) in arms.items():
        arm = K.limb(f"YulArm{s}", pts, rad, U.velvet("YulArmSkin", LA, grain=0.2))
        dv = np.array((Vector(pts[-1]) - Vector(pts[0])).normalized())

        def acol(p, n, rng, e=np.array(pts[-1]), s=s):
            r, t = K.fullc(p, LA, LAT) if s < 0 else K.fullc(p, WH, WHT)
            k = fur.smoothstep(0.24, 0.10, np.linalg.norm(p - e, axis=1))
            r, t = K.tint(r, t, k, "#EBD3DC", "#FFF8F6")
            return K.vary(r, t, rng, 0.05)
        af = rg.coat(arm, f"ArmFur{s}", acol, lambda p, n, d=dv: np.tile(d, (len(p), 1)), 0.070, under=64000, locks=480, strands=42, spread=0.017, lift=0.28)
        hd = K.paw(f"YulHand{s}", at, aim, bk, 0.080, 4, pink, long=0.48, fan=0.28, curl=0.55 if s < 0 else 0.95, thick=0.72)
        fz = K.fuzz(rg, hd, U.cols("#F4E4E4", "#FFFCFA"), length=0.009)
        rg.joint(f"Arm{s}", pts[0], [arm] + af + hd + fz, "body", "x", 5.0)
        rg.relief("handL" if s < 0 else "handR", f"Arm{s}", hd, fz, lift=0.02, bulge=0.05, **({} if s < 0 else dict(depth=0.66)))
        hx = s * 0.290
        leg = K.limb(f"YulLeg{s}", [(hx * 0.9, 0.00, 0.21), (hx, -0.20, 0.155), (hx, -0.33, 0.090)], [0.180, 0.158, 0.092], U.velvet("YulLegSkin", LA, grain=0.2))
        lf = rg.coat(leg, f"LegFur{s}", lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, "#BFAED6", "#F0E8F8"), fur.smoothstep(-0.18, -0.32, p[:, 1]), "#EFDDE4", "#FFFAFA"), rng, 0.05), lambda p, n: np.tile(np.array([0, -1.0, -0.35]), (len(p), 1)),
                     0.070, under=64000, locks=460, strands=42, spread=0.017, lift=0.27, density=lambda p, n: fur.smoothstep(0.004, 0.03, p[:, 2]))
        ft = K.paw(f"YulFoot{s}", (hx, -0.390, 0.068), (s * 0.08, -1, -0.05), (0, 0, 1), 0.092, 4, pink, long=0.46, fan=0.30, curl=0.18, thick=0.74)
        fz = K.fuzz(rg, ft, U.cols("#F2DCE0", "#FFFAF8"), length=0.009)
        rg.joint(f"Foot{s}", (hx, -0.10, 0.18), [leg] + lf + ft + fz, "feet")
        if s < 0:
            rg.relief("foot", "Foot-1", ft, fz, lift=0.02, bulge=0.05)

    sp = [(-0.10, 0.42, 0.16), (-0.36, 0.58, 0.20), (-0.56, 0.62, 0.42), (-0.66, 0.62, 0.70), (-0.76, 0.60, 0.92), (-0.91, 0.58, 0.97), (-1.00, 0.56, 0.84), (-0.96, 0.55, 0.72)]
    tc, tcomb = K.plume("YulTail", sp, [0.090, 0.120, 0.140, 0.140, 0.125, 0.105, 0.080, 0.045], U.velvet("YulTailSkin", LA, grain=0.2), res=0.022)
    tf = rg.coat(tc, "TailFur", lambda p, n, rng: K.vary(*K.tint(*K.fullc(p, LA, LAT), fur.smoothstep(0.45, 0.90, p[:, 2]) * 0.65, "#D0BCD8", "#FFF4F8"), rng, 0.05), tcomb, 0.170, under=150000, locks=1350, strands=62, spread=0.023, lift=0.34, curl=0.10)
    rg.joint("Tail", sp[0], [tc] + tf, "body", "y", 11.0)

    dm = K.mat("YulTrail", "#FFEFC0", emit=2.8, ecol="#FFDFA0")
    for j in range(14):                                         # crescent of stardust, only shown by the idle
        a = math.radians(205 - 11.5 * j)
        o = F.star_mesh(f"YulFlyTrail{j}", 0.020 + 0.020 * math.sin(math.pi * (j + 1) / 15), points=4, inner=0.32, depth=0.25)
        o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
        o.location = (0.60 + 0.50 * math.cos(a), -0.72, 1.33 + 0.42 * math.sin(a))
        o.data.materials.append(dm)
        F._camera_only(o)
        o.lightgroup = U.RIM_GROUP
        o.hide_render = True
        rg.bd.trail.append(o)
    rg.on["body"] += rg.bd.trail
    if props:
        rod, star, c = _wand(gold)
        WM = Matrix.Translation(G - wax_ * 0.13 + Vector((0, -0.045, 0))) @ wax_.to_track_quat("Z", "Y").to_matrix().to_4x4()
        rg.joint("Wand", tuple(G), K.put(rod, WM), "body")
        cw = WM @ c
        rg.joint("Star", tuple(cw), K.put(star, Matrix.Translation(cw) @ Matrix.Rotation(math.radians(14), 4, "Y") @ Matrix.Translation(-c)), "body", "y", 7.0)
        rg.relief("star", "Star", star, lift=0.0, bulge=0.06, depth=0.50, glow=1.0, group=U.RIM_GROUP)
        rg.relief("rod", "Wand", rod, lift=0.0, bulge=0.02, depth=0.60)
        walk = pose == "walk"                                   # on the move the basket hangs from the arm
        BM = Matrix.Translation((0.470, -0.330, 0.345) if walk else (0.600, -0.420, 0.0)) @ Matrix.Rotation(math.radians(12), 4, "Z") @ Matrix.Scale(0.56 if walk else 1.0, 4)
        bk = K.put(_basket(rg), BM)
        rg.joint("Basket", tuple(BM.translation + Vector((0, 0, 0.30 if walk else 0))), bk, "body" if walk else "root")
        if not walk:
            rg.relief("basket", "Basket", bk, lift=0.0, bulge=0.12, depth=0.62)
    return rg.finish((0, -0.05, 0.84), center=(-0.04, 0.05, 1.06))


def idle(A, ph, i):
    """Draws a crescent of stardust with the wand, then leans over to smell the basket."""
    w = math.sin(ph)
    for n in ("Wand", "Star", "Arm1"):
        A.rot(n, y=0)
    swing = 0.075 * w
    A.move("Wand", x=swing * 0.55, z=0.030 * math.cos(ph))
    A.move("Star", x=swing * 1.6, z=0.030 * math.cos(ph) - 0.010 * w * w)
    A.rot("Wand", y=9 * w)
    A.rot("Star", y=12 * w)
    A.rot("Arm1", y=3 * w)
    lean = max(0.0, -math.cos(ph)) ** 2
    A.rot("head", x=7 * lean, y=9 * lean, z=8 * lean)
    A.rot("Tail", y=8 * math.sin(ph - 0.7))
    A.glow("YulSt", 0.75 + 0.65 * max(0.0, math.cos(ph)))
    for k in (-1, 1):
        A.rot(f"Ear{k}", y=k * 5 * math.sin(ph + 0.8))
    A.show("trail", ((0, max(0, i)) if i <= 8 else (max(0, (i - 8) * 2), 14)))
    A.blink(9 <= i <= 11)
