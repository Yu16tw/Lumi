"""FIONA - crystal fennec, built from the user's own reference #5."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

OR, ORT, CR, CRT = "#DA7E38", "#FFC586", "#E9D8CD", "#FFFDFA"
HEAD = Vector((0, -0.22, 1.27))
R = (0.560, 0.49, 0.470)
FACE = dict(
    eye_sep=0.262, eye_y=-0.045, eye_r=0.110, eye_sx=0.97, eye_sy=1.04, eye_depth=0.62, eye_embed=0.30, eye_toe=0.42,
    pupil_r=0.68, iris_r=1.0, highlights=((0.10, 0.52, 0.150, 1.0), (0.36, 0.30, 0.065, 1.0), (-0.30, -0.44, 0.05, 1.0)),
    nose_y=-0.176, nose_size=0.056, mouth_y=-0.246, mouth_w=0.158, mouth_h=0.60, teeth=False, brows=False, brow_y=0.12, brow_len=0.1,
    cheek_x=0.33, cheek_y=-0.20, cheek_r=0.08, plate_a=0.46, plate_b=0.34, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#4E1F0A", iris_light="#A8561E", ring="#1E0A05", pupil="#050304", skin="#F4E3D8", nose_col="#3A2320", line_w=0.0040,
)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(-9, -17, 0), sq=(1, 1, 1)),
    "happy": dict(h=0.30, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(14, -10, 0), sq=(1.03, 1.03, 0.94)),
    "walk": dict(h=0.0, tilt=(0, 0, 0), head=(-4, -5, 0), sq=(1, 1, 1)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, 13, 6), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "fio_smile", "happy": "joy", "sleep": "sleep", "interact": "love", "walk": "fio_smile"}
F.EXPRESSIONS.setdefault("fio_smile", dict(eyes="open", mouth="open", brows="none", blush=0.5))
CLOSEUP = (1.42, 1.75)
SHOT = dict(yaw=-25, pitch=4, size=2.45, crop=(60, 370, 1020, 1480))
LIGHT = dict(key=430, fill=95, rim=1700, top=340, world=0.25, key_col="#FFE9CC", fill_col="#E6E2FF",
             rim_l="#FFCF90", rim_r="#FFDDA8", top_col="#FFF3E2", sky="#EEF0FF", ground="#EBD2B8")


# --------------------------------------------------------------------------- Fio's own jewellery
def _gem(name, r, h, mats, waist=0.35, sides=6):
    """Pointed hex gem, hanging from the origin; every facet has its own tone."""
    vs = [(0, 0, 0)]
    for z, k in ((-h * 0.10, 0.62), (-h * waist, 1.0), (-h * 0.62, 0.80)):
        vs += [(math.cos(2 * math.pi * i / sides) * r * k, math.sin(2 * math.pi * i / sides) * r * k, z) for i in range(sides)]
    vs.append((0, 0, -h))
    fs = [(0, 1 + (i + 1) % sides, 1 + i) for i in range(sides)]
    for q in range(2):
        a = 1 + q * sides
        fs += [(a + i, a + (i + 1) % sides, a + sides + (i + 1) % sides, a + sides + i) for i in range(sides)]
    a = 1 + 2 * sides
    fs += [(a + i, a + (i + 1) % sides, len(vs) - 1) for i in range(sides)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    o = bpy.data.objects.new(name, me)
    geo.link(o)
    for m in mats:
        o.data.materials.append(m)
    for f in o.data.polygons:
        f.material_index = (f.index * 2 + f.index // sides) % len(mats)
    return o


def _ice_flower(name, r, n, mats, core, cup=0.12, half=False):
    """Six faceted ice petals round a glowing bead (forehead mark, tail)."""
    obs = []
    for i in range(n):
        a = 2 * math.pi * i / n + math.pi / 2
        d, s = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        f = Vector((0, -1, 0))
        w = r * 0.21
        b0, tip = d * r * 0.13, d * r + f * cup * r
        m1, m2 = d * r * 0.52 + f * r * 0.24, d * r * 0.52 - f * r * 0.02
        vs = [b0, tip, m1, m1 * 0.0 + d * r * 0.55 + s * w + f * r * 0.05, d * r * 0.55 - s * w + f * r * 0.05, m2]
        fs = [(0, 3, 2), (2, 3, 1), (0, 2, 4), (4, 2, 1), (0, 5, 3), (3, 5, 1), (0, 4, 5), (5, 4, 1)]
        me = bpy.data.meshes.new(f"{name}{i}")
        me.from_pydata([tuple(v) for v in vs], [], fs)
        for m in mats:
            me.materials.append(m)
        for k, t in enumerate((0, 1, 2, 1, 0, 1, 2, 1)):
            me.polygons[k].material_index = t
        o = bpy.data.objects.new(f"{name}{i}", me)
        geo.link(o)
        obs.append(o)
    c = geo.uv_sphere(name + "C", r=r * 0.13, seg=16, rings=10, loc=(0, -r * 0.16, 0))
    c.data.materials.append(core)
    return obs + [c]


def _sapphire(name, r, material, heart):
    """Layered blue lotus of the ear jewels."""
    obs = []
    for q, (n, k, up) in enumerate(((9, 1.0, 0.30), (8, 0.80, 0.55), (6, 0.52, 0.75))):
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * q) / n
            d = Vector((math.cos(a), 0, math.sin(a)))
            p = U.leaf(f"{name}P{q}{i}", d * r * 0.08, d * r * k + Vector((0, -up * r, 0)), r * 0.24 * k ** 0.5, nu=5, nv=9, cup=-0.35, sharp=0.9)
            p.data.materials.append(material)
            obs.append(p)
    for i in range(5):
        a = 2 * math.pi * i / 5
        c = geo.uv_sphere(f"{name}S{i}", r=r * 0.055, seg=10, rings=6, loc=(math.cos(a) * r * 0.10, -r * 0.62, math.sin(a) * r * 0.10))
        c.data.materials.append(heart)
        obs.append(c)
    return obs


def _lantern(loc):
    """Bronze forest lantern with a blue finial and arching bellflowers."""
    br = K.mat("FioBronze", "#8A5A34", metal=1.0, rough=0.36)
    glow = K.mat("FioFlame", "#FFE07A", emit=4.0, ecol="#FFDC5A")
    glass = K.mat("FioPane", "#FFAA18", rough=0.4, emit=0.85, ecol="#FFA210", alpha=0.62, spec=0.0)
    L, obs = Vector(loc), []

    def ringm(n, prof, sides=6, mt=br, rot=0.0):
        vs, fs = [], []
        for z, q in prof:
            vs += [(math.cos(2 * math.pi * i / sides + rot) * q, math.sin(2 * math.pi * i / sides + rot) * q, z) for i in range(sides)]
        for k in range(len(prof) - 1):
            fs += [(k * sides + i, k * sides + (i + 1) % sides, (k + 1) * sides + (i + 1) % sides, (k + 1) * sides + i) for i in range(sides)]
        fs += [tuple(range(sides))[::-1], tuple(range((len(prof) - 1) * sides, len(prof) * sides))]
        me = bpy.data.meshes.new(n)
        me.from_pydata(vs, [], fs)
        me.materials.append(mt)
        o = bpy.data.objects.new(n, me)
        geo.link(o)
        md = o.modifiers.new("b", "BEVEL")
        md.width, md.segments = 0.003, 2
        obs.append(o)
        return o
    ringm("FioLanBase", ((0, .098), (.012, .104), (.022, .088), (.036, .100), (.050, .100), (.056, .092)))
    ringm("FioLanGlass", ((.056, .078), (.255, .078)), mt=glass)
    ringm("FioLanRoof", ((.252, .100), (.264, .132), (.274, .128), (.300, .088), (.322, .050), (.334, .046), (.342, .030), (.356, .032), (.362, .014)))
    for i in range(6):
        a = 2 * math.pi * i / 6
        x, y = math.cos(a) * .086, math.sin(a) * .086
        obs.append(K.tube(f"FioLanPost{i}", [(x, y, .05), (x * 1.04, y * 1.04, .15), (x, y, .256)], .0065, br))
        b = a + math.pi / 6                                   # pointed arch in every window
        c, s = Vector((math.cos(b), math.sin(b), 0)), Vector((-math.sin(b), math.cos(b), 0))
        obs.append(K.tube(f"FioLanArch{i}", [c * .076 + s * .040 + Vector((0, 0, .19)), c * .078 + s * .030 + Vector((0, 0, .228)), c * .079 + Vector((0, 0, .246)),
                                               c * .078 - s * .030 + Vector((0, 0, .228)), c * .076 - s * .040 + Vector((0, 0, .19))], .0036, br))
        obs.append(K.tube(f"FioLanCurl{i}", [Vector((x, y, .262)) * 1.0, Vector((x * 1.62, y * 1.62, .268)), Vector((x * 1.72, y * 1.72, .288))], .0042, br))
    fl = U.ellipsoid("FioLanFlame", (0, 0, .128), (.026, .026, .062), lambda c: (1 - .55 * max(0, c.z), 1 - .55 * max(0, c.z), 1), seg=24, rings=16)
    fl.data.materials.append(glow)
    gm = _gem("FioLanGem", 0.022, 0.078, [K.crystal_mat("LanGem", "#3C8CF0", 0.5), K.crystal_mat("LanGemL", "#C7E8FF", 0.8)], waist=0.62)
    K.put([gm], Matrix.Translation((0, 0, .438)))
    obs += [fl, gm]
    # vine with four violet bells
    leaf = K.mat("FioVine", "#5E8E3C", rough=0.5, sss=0.2)
    bellm = K.blade_mat("FioBell", "#8E6FD6", "#D9C4FB", glow=0.05, alpha=1.0)
    arc = [Vector(v) for v in ((-.13, -.02, .0), (-.175, -.02, .16), (-.165, -.02, .32), (-.105, -.02, .430), (-.02, -.02, .462), (.055, -.02, .430), (.088, -.02, .375))]
    obs.append(K.tube("FioVineStem", arc, .0062, leaf, radii=[1.3, 1.2, 1, .9, .8, .7, .5]))
    for q, (b, sc) in enumerate(((arc[1] + Vector((-.055, 0, .06)), 1.0), (arc[2] + Vector((-.040, 0, .035)), 1.05), (arc[3] + Vector((.012, 0, -.005)), 0.95), (arc[6], 0.62))):
        obs.append(K.tube(f"FioBellStem{q}", [b + Vector((.03, .01, .012)), b + Vector((.008, 0, .018)), b], .0035, leaf))
        for i in range(6):
            t = 2 * math.pi * i / 6
            d = Vector((math.cos(t), math.sin(t), 0))
            p = U.leaf(f"FioBellP{q}{i}", b, b + (d * .046 + Vector((0, 0, -.085))) * sc, .034 * sc, normal=d, nu=7, nv=12, cup=0.35, sharp=0.55)
            p.data.materials.append(bellm)
            obs.append(p)
    for i, (x, z, dx, dz, ln) in enumerate(((-.17, .05, -1, .15, .11), (-.12, .03, .7, .35, .09), (-.175, .16, -.8, .5, .08), (-.16, .33, -.7, .7, .06), (-.10, .43, -.5, .8, .06),
                                            (-.02, .46, .4, .9, .05), (-.15, .10, .9, .2, .07), (.11, .02, .9, .4, .08), (.13, .0, .8, .1, .09))):
        f = U.leaf(f"FioVineLeaf{i}", (x, -.03, z), Vector((x, -.03, z)) + Vector((dx, -.3, dz)).normalized() * ln, ln * .30, nu=7, nv=12, cup=0.25)
        f.data.materials.append(leaf)
        obs.append(f)
    ld = bpy.data.lights.new("FioLanLight", "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = 3.2, tuple(lin("#FFB257")), 0.06
    lo = bpy.data.objects.new("FioLanLight", ld)
    lo.location = (0, 0, .15)
    geo.link(lo)
    lo.lightgroup = U.RIM_GROUP
    fl.lightgroup = U.RIM_GROUP
    obs += [lo, K.halo("FioLanHalo", (0, 0, .15), 0.20, "#FFC05A", 1.2, power=2.2, alpha=0.11)]
    return K.put(obs, Matrix.Translation(L))


def _star(name, r, material, depth=0.38, inner=0.50):
    o = F.star_mesh(name, r, points=5, inner=inner, depth=depth)
    o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    md = o.modifiers.new("b", "BEVEL")
    md.width, md.segments, md.limit_method = r * 0.05, 2, "NONE"
    o.data.materials.append(material)
    return [o]


def _braid(name, pts, r, mats, turns=10):
    """Three strands wound round each other."""
    P = np.array(pts, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    q = np.linspace(0, s[-1], turns * 10)
    C = np.stack([np.interp(q, s, P[:, i]) for i in range(3)], 1)
    T = U.unit(np.gradient(C, axis=0))
    A = U.unit(np.cross(T, [0, 0, 1.0]))
    D = np.cross(T, A)
    obs = []
    for k, m in enumerate(mats):
        a = 2 * np.pi * (turns * q / s[-1] + k / len(mats))
        obs.append(K.tube(f"{name}{k}", C + r * 0.62 * (np.cos(a)[:, None] * A + np.sin(a)[:, None] * D), r * 0.62, m, res=2))
    return obs


def build(pose="idle", expr=None, seed=101, hair_scale=1.0, props=True):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    hs = hair_scale
    K.reset()
    root = B.pivot("Fio", (0, 0, 0))
    bd = B.Build("fiona", root)
    ft = K.Fitted()
    ft.fit_init("fiona", expr, EXPR_DEFAULT, POSES)
    furm = fur.fur_material("FioFur", **ft.fur_args(dict(sheen=0.5, roughness=0.34, radial=0.78, coat=0.05, ambient=0.045, tip_power=0.9), {}))
    ft.furm = furm
    skin = U.velvet("FioSkin", CR, attr="skin_col", grain=0.2)
    white = U.velvet("FioPaw", "#F6EAE2", grain=0.3, sss=0.4, sss_radius=(0.8, 0.45, 0.35))

    # ------------------------------------------------ head
    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.30) ** 2 + ((c.z + 0.50) / 0.22) ** 2)) if f else 0
        pf = math.exp(-(((abs(c.x) - 0.12) / 0.12) ** 2 + ((c.z + 0.53) / 0.11) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.36) / 0.40) ** 2)
        return (1 + 0.11 * ck, 1 + 0.36 * mz + 0.12 * pf, 1)
    head = U.ellipsoid("FioHead", HEAD, R, shape, *((288, 176) if ft.fit else (128, 64)))
    spec = F.FaceSpec(head_center=tuple(HEAD), direction=(0, -1, 0), name="fiona", **{**FACE, **(dict(eye_depth=FACE["eye_depth"] * 0.5) if ft.hero() else {})})
    face = U.Face2(spec, geo.Surface(head), hi_tint="#FFFFFF", fibre=0.6, iris_glow=0.16, sclera="#E9D9D2", iris_size=0.972, iris_off=(0.0, 0.018),
                   rim=("#3A1C12", 0.0026, 0, 360), ink="#6A3E30", lash=2, lash_w=0.0060, lash_len=0.16,
                   mouth_map={"open": "cub", "grin": "cub", "cat": "wcat", "smile": "wcat"}, o_scale=0.48, cub_w=0.58, mouth_in="#7A1E1A", tongue="#F0706A", lip="#6A3A30").build(expr)
    ft.face_fit(face, head, True, 0.026)
    bd.face = face
    HC = np.array(HEAD)

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        r, t = K.fullc(p, OR, ORT)
        ax, w = np.abs(x), 0.02 * np.sin(p[:, 0] * 41 + p[:, 2] * 23)
        low = fur.smoothstep(0.05, -0.10, y + 0.22 * np.clip(ax - 0.30, 0, 0.3) + w)              # cream mask below the eyes
        blaze = fur.smoothstep(0.13, 0.02, ax + w) * fur.smoothstep(0.13, -0.06, y) * 0.8
        brow = np.exp(-(((ax - 0.205) / 0.090) ** 2 + ((y - 0.115) / 0.050) ** 2)) * 0.80 + np.exp(-(((ax - 0.27) / 0.17) ** 2 + ((y + 0.045) / 0.15) ** 2)) * 0.45
        top = fur.smoothstep(0.26, 0.46, y) * 0.35
        k = np.maximum.reduce([low, blaze, brow, top]) * np.where(z > -0.9, 1, 0.3)
        r, t = K.tint(r, t, k, CR, CRT)
        mg = np.exp(-((x / 0.19) ** 2 + ((y + 0.25) / 0.14) ** 2))
        r, t = K.tint(r, t, mg * 0.9, "#F1E4DD", "#FFFFFF")
        ck = U.cheeks(face, p, soft=(0.2, 1.6)) * 0.22 * face.blush
        r, t = K.tint(r, t, ck, "#F0A08C", "#FFC9B8")
        return K.vary(r, t, rng)
    co, _, _ = geo.mesh_arrays(head)
    rt = hcol(co, co, np.random.default_rng(1))
    U.paint(head, rt[0] * 0.3 + rt[1] * 0.7)
    head.data.materials.append(skin)
    fc = np.array([0, -0.66, 1.16])

    def hflow(p, n):
        v = U.unit(p - fc)
        v[:, 1] = np.maximum(v[:, 1], 0.05)
        v[:, 2] -= 0.35 * fur.smoothstep(1.35, 1.05, p[:, 2])
        return v

    def hlen(p, n):
        x, y, z = face.plate_coords(p)
        e = fur.smoothstep(0.35, 1.0, np.sqrt((x / 0.50) ** 2 + ((y + 0.05) / 0.40) ** 2))
        cheek = fur.smoothstep(0.34, 0.52, np.abs(p[:, 0])) * fur.smoothstep(1.45, 1.20, p[:, 2])
        return (0.30 + 0.70 * e) * face.short_mask(p) * (1 + 0.50 * cheek)
    jewels = [HEAD + Vector((sd * 0.405, -0.20, 0.300)) for sd in (-1, 1)]
    mark = np.array(face.on_face(0.0, 0.215)[0])

    def clear(p, n):
        k = face.clear_mask(p) * fur.smoothstep(0.035, 0.060, np.linalg.norm(p - mark, axis=1))
        return k
    hair_h = K.coat(head, "FioHead", furm, hcol, hflow, 0.128, under=300000, locks=2900, strands=56, spread=0.020, density=clear, length_fn=hlen,
                    lift_fn=lambda p, n: 0.22 + 0.22 * fur.smoothstep(0.30, 0.52, np.abs(p[:, 0])) + 0.12 * fur.smoothstep(-0.2, 0.5, n[:, 1]),
                    fly=0, hs=hs, seed=seed)
    headstuff = [head] + hair_h + face.objs
    bd.meshes.append(head)
    bd.hair += hair_h

    # ------------------------------------------------ ears
    soft = []
    ears = []
    esk = U.velvet("FioEar", "#E59A6C", attr="skin_col", grain=0.25, sss=0.5, sss_radius=(1.0, 0.4, 0.25))
    gold = K.mat("FioGold", "#E9B04A", metal=1.0, rough=0.28, emit=0.14, ecol="#FFC25A")
    sapph = K.blade_mat("Sapphire", "#1B2E9E", "#4F74F0", glow=0.10, alpha=1.0)
    glass = K.film("GlassLeaf", "#A9A4EE", "#F0EEFF", alpha=0.55, rim=0.8, glow=0.08, sparkle=0.4, scale=70)
    drop = [K.gem_mat("LilacGem", "#F2EBFF", "#AE9BEC", 0.40), K.gem_mat("LilacGemL", "#FFFFFF", "#CBBCF6", 0.50), K.gem_mat("LilacGemD", "#DCD0FF", "#8E7BD8", 0.30)]
    for side in (-1, 1):
        e = K.ear(f"FioEar{side}", 0.285, 0.66, 0.070, 0.085, esk, sharp=2.6)
        c0, n0, _ = geo.mesh_arrays(e)
        inn = (fur.smoothstep(0.15, -0.55, n0[:, 1]) * fur.smoothstep(0.25, 0.15, np.abs(c0[:, 0]) / np.maximum(0.25, 1 - (c0[:, 2] / 0.70) ** 2.6)))[:, None]
        U.paint(e, lin("#F0B07C") * (1 - inn) + lin("#E8906A") * inn)
        out = lambda p, n: 0.05 + 0.95 * fur.smoothstep(-0.45, 0.05, n[:, 1])

        def ecol(p, n, rng, side=side):
            r, t = K.fullc(p, "#E6A067", "#FFDDB6")
            r, t = K.tint(r, t, fur.smoothstep(0.42, 0.60, p[:, 2]) * 0.55, CR, CRT)
            r, t = K.tint(r, t, fur.smoothstep(0.1, -0.6, n[:, 1]) * 0.7, "#EDA27C", "#FBD2B8")
            return K.vary(r, t, rng)
        up = lambda p, n: np.c_[p[:, 0] * 1.2, p[:, 0] * 0 + 0.1, np.ones(len(p))]
        h1 = K.coat(e, f"FioEarFur{side}", furm, ecol, up, 0.075, under=90000, locks=1000, strands=36, spread=0.014, lift=0.40, density=out, hs=hs, seed=seed + 11 + side)
        h1 += K.coat(e, f"FioEarFine{side}", furm, ecol, up, 0.045, under=70000, locks=0, lift=0.22, density=lambda p, n: fur.smoothstep(0.1, -0.2, n[:, 1]),
                     hs=hs, seed=seed + 13 + side)

        # long cream hair growing over the opening from the inner side
        def dn(p, n, side=side):
            u = -side * p[:, 0]
            return np.where((n[:, 1] < 0.1) & (u > 0.035) & (u < 0.19) & (p[:, 2] < 0.40) & (p[:, 2] > 0.02), 1.0, 0.0)
        h2 = fur.grow(e, fur.Groom(count=int(6500 * hs), length=0.29, length_var=0.45, lift=0.24, bend=0.20, frizz=0.05, curl_amp=0.010, clump=0.55,
                                   clump_size=0.022, clump2=0, radius_root=0.0019, radius_tip=0.0002, density=dn, color_fn=U.cols("#F6B684", "#FFF4E4"),
                                   comb=lambda p, n, s=side: np.c_[np.full(len(p), s * 0.45), p[:, 0] * 0 - 0.10, np.ones(len(p))], seed=seed + 15 + side), f"FioEarIn{side}", furm)
        # jewellery at the ear root
        J = []
        fl = _sapphire(f"FioSaph{side}", 0.072, sapph, gold)
        J += K.put(fl, K.frame((side * 0.02, -0.17, 0.045), (side * 0.15, -1, 0.05)))
        lf = U.leaf(f"FioLeaf{side}", (-side * 0.05, -0.15, 0.08), (-side * 0.13, -0.16, 0.25), 0.052, bow=0.05 * side)
        lf.data.materials.append(glass)
        J.append(lf)
        for i in range(7):                                              # gold filigree sprig
            a = Vector((side * (0.035 + 0.012 * i), -0.170, -0.030 - 0.013 * i))
            g1 = U.leaf(f"FioGold{side}{i}", a, a + Vector((side * (0.058 if i % 2 else -0.042), -0.014, -0.020)), 0.020, nu=5, nv=8, cup=0.4)
            g1.data.materials.append(gold)
            b1 = geo.uv_sphere(f"FioBead{side}{i}", r=0.0085, seg=12, rings=8, loc=tuple(a + Vector((side * (-0.012 if i % 2 else 0.018), -0.012, 0.010))))
            b1.data.materials.append(gold)
            J += [g1, b1]
        J.append(K.tube(f"FioStem{side}", [(side * 0.03, -0.165, 0.0), (side * 0.075, -0.170, -0.06), (side * 0.13, -0.165, -0.155)], 0.0045, gold))
        ch = [Vector((side * 0.132, -0.170, -0.150 - 0.016 * i)) for i in range(6)]
        for i, c in enumerate(ch):
            q = geo.uv_sphere(f"FioChain{side}{i}", r=0.0062, seg=10, rings=6, loc=tuple(c))
            q.data.materials.append(gold)
            J.append(q)
        J += K.put([_gem(f"FioDrop{side}", 0.021, 0.115, drop)], Matrix.Translation(ch[-1]))
        K.put(J, Matrix.Translation(jewels[0 if side < 0 else 1] + Vector((0, -0.045, -0.045))) @ Matrix.Rotation(math.radians(-side * 14), 4, "Z") @ Matrix.Scale(1.25, 4) @ Matrix.Translation((0, 0.16, 0)))
        headstuff += J
        ft.relief("ornL" if side < 0 else "ornR", "head", J, lift=0.05, bulge=0.05, group=U.RIM_GROUP)
        ep = B.pivot(f"FioEarPivot{side}", (0, 0, 0))
        B.attach([e] + h1 + [h2], ep)
        ep.matrix_world = Matrix.Translation(HEAD + Vector((side * 0.335, 0.03, 0.190))) @ Euler((math.radians(-4), math.radians(side * 33), math.radians(-side * 16))).to_matrix().to_4x4()
        ears.append(ep)
        bd.meshes.append(e)
        bd.hair += h1 + [h2]
        bd.extra += J
        soft.append((ep, "y", side * 9.0))

    # forehead crystal flower
    ice = [K.gem_mat("IceA", "#8FB4FF", "#1E44F0", 0.90), K.gem_mat("IceB", "#C9DCFF", "#4668FF", 0.95), K.gem_mat("IceC", "#EDE6FF", "#8E7CFF", 0.95)]
    core = K.mat("IceCore", "#EAF4FF", emit=2.2, ecol="#BFE0FF")
    qm, nq = face.on_face(0.0, 0.215, 0.026)
    fl = K.put(_ice_flower("FioMark", 0.102, 6, ice, core), K.frame(qm, nq, roll=0.2))
    fl.append(K.halo("FioMarkHalo", qm + nq * 0.02, 0.150, "#6C8CFF", 1.1, power=2.4, alpha=0.20))
    headstuff += fl
    bd.extra += fl
    ft.relief("frost", "head", fl, lift=0.03, bulge=0.03, group=U.RIM_GROUP)

    # ------------------------------------------------ body
    CC, CR3 = Vector((0, -0.10, 0.70)), (0.365, 0.325, 0.405)
    RC, RR = Vector((0, 0.34, 0.385)), (0.395, 0.420, 0.375)
    chest = U.ellipsoid("FioChest", CC, CR3, lambda c: (1 + 0.10 * max(0, -c.z), 1, 1))
    rump = U.ellipsoid("FioRump", RC, RR)
    lil = "#9A8FDC"

    def bcol(p, n, rng):
        x, y, z = p.T
        w = 0.03 * np.sin(z * 37 + x * 19)
        r, t = K.fullc(p, OR, ORT)
        bib = fur.smoothstep(0.30, 0.20, np.abs(x) + w + 0.10 * np.clip(0.75 - z, 0, 1)) * fur.smoothstep(-0.12, -0.24, y + w)
        ruff = fur.smoothstep(0.78, 0.92, z + w) * fur.smoothstep(0.2, -0.05, y)
        hip = fur.smoothstep(0.22, 0.32, np.abs(x) + w) * fur.smoothstep(0.58, 0.40, z) * fur.smoothstep(0.02, 0.18, y) * 0.92
        r, t = K.tint(r, t, np.maximum.reduce([bib, ruff, hip]), CR, CRT)
        sh = np.exp(-(((z - 0.70 + 0.35 * np.clip(y, 0, 1)) / 0.09) ** 2)) * fur.smoothstep(0.18, 0.40, y) * 0.75   # lilac shimmer on the back
        r, t = K.tint(r, t, sh, lil, "#D8D0FA")
        return K.vary(r, t, rng)
    down = lambda p, n: np.c_[p[:, 0] * 0.8, 0.25 + p[:, 1] * 0.3, -np.ones(len(p))]
    for ob in (chest, rump):
        co, _, _ = geo.mesh_arrays(ob)
        U.paint(ob, bcol(co, co, np.random.default_rng(1))[0])
        ob.data.materials.append(skin)
    inside = lambda p, c, r: np.linalg.norm((p - np.array(c)) / np.array(r), axis=1)
    clen = lambda p, n: 0.45 + 0.55 * fur.smoothstep(0.05, -0.20, p[:, 1]) * fur.smoothstep(0.42, 0.70, p[:, 2])
    h_ch = K.coat(chest, "FioChest", furm, bcol, down, 0.235, under=110000, locks=950, strands=80, spread=0.026, leaf=1.25, lift=0.30,
                  density=lambda p, n: fur.smoothstep(0.9, 1.02, inside(p, RC, RR)), length_fn=clen, curl=0.10, fly=0, hs=hs, seed=seed + 21)
    h_ru = K.coat(rump, "FioRump", furm, bcol, down, 0.125, under=130000, locks=1100, strands=50, spread=0.020, lift=0.26,
                  density=lambda p, n: fur.smoothstep(0.9, 1.02, inside(p, CC, CR3)) * (1.0 if ft.fit else fur.smoothstep(0.01, 0.06, p[:, 2])), hs=hs, seed=seed + 25,
                  length_fn=(lambda p, n: 0.35 + 0.65 * fur.smoothstep(0.0, 0.12, p[:, 2])) if ft.fit else None)
    bodystuff = [chest, rump] + h_ch + h_ru
    bd.meshes += [chest, rump]
    bd.hair += h_ch + h_ru

    # ------------------------------------------------ legs
    feet = []

    def lcol(p, n, rng):
        r, t = K.fullc(p, OR, ORT)
        w = 0.03 * np.sin(p[:, 0] * 40)
        r, t = K.tint(r, t, fur.smoothstep(0.36, 0.22, p[:, 2] + w), "#EADBD0", CRT)
        return K.vary(r, t, rng)
    for side in (-1, 1):
        x = side * 0.190
        tx = [((x + (i - 1) * 0.070, -0.535 + 0.014 * abs(i - 1), 0.058), 0.050) for i in range(3)]
        fl_ = K.limb(f"FioFore{side}", [(x * 0.95, -0.20, 0.52), (x, -0.30, 0.26), (x, -0.36, 0.10), (x, -0.44, 0.085)], [0.165, 0.132, 0.116, 0.104], white)
        hf = K.coat(fl_, f"FioForeFur{side}", furm, lcol, lambda p, n: np.c_[p[:, 0] * 0, -0.25 * np.ones(len(p)), -np.ones(len(p))], 0.085, under=52000, locks=420,
                    strands=44, spread=0.016, lift=0.28, length_fn=lambda p, n: 0.16 + 0.84 * fur.smoothstep(0.10, 0.34, p[:, 2]),
                    density=lambda p, n: fur.smoothstep(0.004, 0.03, p[:, 2]), hs=hs, seed=seed + 31 + side)
        hx = side * 0.360
        tx = [((hx + (i - 1) * 0.058, -0.195 + 0.012 * abs(i - 1), 0.058), 0.046) for i in range(3)]
        hl = K.limb(f"FioHind{side}", [(hx, 0.12, 0.15), (hx, -0.04, 0.108), (hx, -0.14, 0.102)], [0.140, 0.122, 0.114], white)
        hh = K.coat(hl, f"FioHindFur{side}", furm, U.cols("#EADBD0", CRT), lambda p, n: np.c_[p[:, 0] * 0, -np.ones(len(p)), -0.6 * np.ones(len(p))], 0.085 if ft.fit else 0.040,
                    under=70000 if ft.fit else 26000, locks=380 if ft.fit else 0, strands=44, spread=0.017, lift=0.3, density=None if ft.fit else lambda p, n: fur.smoothstep(0.004, 0.03, p[:, 2]), hs=hs, seed=seed + 35 + side)
        tb = []
        for tag2, (cx, cy, cz), wd in (("f", (x, -0.505, 0.062), 0.064), ("h", (hx, -0.222, 0.082), 0.074)):
            for i in range(3):
                u_ = i - 1
                o = U.ellipsoid(f"FioToe{tag2}{side}{i}", (cx + u_ * wd, cy + 0.018 * abs(u_), cz), (wd * 0.52, 0.084 if tag2 == "f" else 0.072, cz * 0.98), seg=32, rings=20)
                o.data.materials.append(white)
                tf = fur.grow(o, fur.Groom(count=int(3200 * hs), length=0.013, length_var=0.4, lift=0.4, bend=0.4, frizz=0.1, clump=0.1, clump_size=0.02, clump2=0,
                                           radius_root=0.0018, radius_tip=0.0003, color_fn=U.cols("#E3CFC4", CRT), seed=seed + 60 + i), f"FioToeFur{tag2}{side}{i}", furm)
                tb.append((tag2, o, tf))
        for tag, obs, loc in (("F", [fl_] + hf, (x, -0.2, 0.5)), ("H", [hl] + hh, (hx, 0.1, 0.2))):
            fp = B.pivot(f"Fio{tag}{side}", loc)
            mine = [q_ for g_, o_, f_ in tb if g_ == tag.lower() for q_ in (o_, f_)]
            B.attach(obs + mine, fp)
            bd.meshes += mine[::2]
            bd.hair += mine[1::2]
            feet.append(fp)
            nm = {("F", -1): "pawFL", ("F", 1): "pawFR", ("H", -1): "pawH"}.get((tag, side))
            if nm:
                ft.relief(nm, fp, mine, lift=0.02, bulge=0.05)
        bd.meshes += [fl_, hl]
        bd.hair += hf + hh

    # ------------------------------------------------ tail: orange -> cream -> lilac tip
    sp = [(-0.10, 0.70, 0.24), (-0.38, 0.80, 0.26), (-0.60, 0.80, 0.48), (-0.66, 0.78, 0.76), (-0.62, 0.76, 1.00), (-0.70, 0.75, 1.20), (-0.86, 0.74, 1.32)]
    core_t, tcomb = K.plume("FioTail", sp, [0.11, 0.19, 0.250, 0.255, 0.205, 0.120, 0.035], U.velvet("FioTailSkin", OR, grain=0.2), res=0.024)

    def tcol(p, n, rng):
        z = p[:, 2] + 0.04 * np.sin(p[:, 0] * 23 + p[:, 1] * 17)
        r, t = K.fullc(p, "#E48640", "#FFC07C")
        r, t = K.tint(r, t, fur.smoothstep(0.72, 0.98, z), "#DCCFD8", "#FFFBF8")
        r, t = K.tint(r, t, fur.smoothstep(1.02, 1.22, z), "#7E72DC", "#CFC6FF")
        return K.vary(r, t, rng)
    h_t = K.coat(core_t, "FioTailFur", furm, tcol, tcomb, 0.25, under=170000, locks=1700, strands=78, spread=0.026, leaf=1.1, lift=0.27, curl=0.10, fly=0, hs=hs, seed=seed + 41)
    ts = Vector((-0.66, 0.385, 0.66))
    J = K.put(_ice_flower("FioTailFl", 0.108, 6, ice, core), K.frame(ts, (-0.25, -1, 0.1)))
    J.append(K.halo("FioTailHalo", ts + Vector((-0.01, -0.03, 0)), 0.150, "#6C8CFF", 1.1, power=2.4, alpha=0.20))
    for i in range(7):                                        # crystal sprig below the tail flower
        c0_ = ts + Vector((0.012 * i, -0.005, -0.115 - 0.024 * i))
        f = U.leaf(f"FioSprig{i}", c0_, c0_ + Vector((0.055 if i % 2 else -0.050, -0.012, -0.030)), 0.013, nu=5, nv=8, cup=0.3)
        f.data.materials.append(ice[i % 3])
        J.append(f)
    ft.relief("tailflower", "Tail", J, lift=0.03, bulge=0.03, group=U.RIM_GROUP)
    tp = B.pivot("FioTailPivot", sp[0])
    B.attach([core_t] + h_t + J, tp)
    bd.meshes.append(core_t)
    bd.hair += h_t
    bd.extra += J
    soft.append((tp, "y", 11.0))

    # ------------------------------------------------ lilac glass feathers on the shoulders
    wing = K.film("LilacFeather", "#4F56CC", "#A9ACF4", glitter="#FFFFFF", alpha=0.82, rim=0.42, glow=0.02, sparkle=0.75, scale=52)
    wp = []
    for side in (-1, 1):
        w = B.pivot(f"FioWing{side}", (side * 0.27, 0.02, 0.88))
        blades = []
        S0 = Vector((side * 0.30, -0.02, 0.80))
        out_, up_, bk = Vector((side, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0))
        for i in range(8):                                   # flight feathers: long, close together
            q = i / 7
            an_ = math.radians(24 - 62 * q)
            d_ = out_ * math.cos(an_) + up_ * math.sin(an_) + bk * (0.62 - 0.20 * q)
            blades.append((S0 + out_ * (0.10 * (1 - q)) + up_ * (0.03 - 0.10 * q) - bk * 0.012 * i, d_, 0.62 - 0.34 * q ** 0.9, 0.078 - 0.018 * q, 0.10))
        for i in range(6):                                   # coverts lying over their roots
            q = i / 5
            an_ = math.radians(16 - 66 * q)
            d_ = out_ * math.cos(an_) + up_ * math.sin(an_) + bk * (0.40 - 0.2 * q)
            blades.append((S0 + out_ * (0.02 + 0.02 * q) + up_ * (0.02 - 0.09 * q) - bk * (0.085 + 0.012 * i), d_, 0.30 - 0.09 * q, 0.056, 0.06))
        for cx, cy, cz, k, n_ in ((0.335, -0.27, 0.70, 1.0, 6), (0.285, -0.40, 0.69, 0.82, 5)):   # small sprays on the chest fur
            for i in range(n_):
                q = i / (n_ - 1)
                an_ = math.radians(-2 - 74 * q)
                d_ = out_ * math.cos(an_) + up_ * math.sin(an_) - bk * 0.10
                blades.append((Vector((side * cx, cy - 0.006 * i, cz)), d_, (0.23 - 0.05 * abs(q - 0.4)) * k, 0.040 * k, 0.04))
        mine = []
        for i, (a0, d_, L, wd, bw) in enumerate(blades):
            if ft.fit:                                       # as dainty as in the picture
                L, wd = L * 0.70, wd * 0.72
            f = U.leaf(f"FioFeather{side}{i}", a0, a0 + d_.normalized() * L, wd, normal=(side * 0.45, -1, 0.35), bow=side * bw, cup=0.14, sharp=0.86)
            f.data.materials.append(wing)
            B.attach([f], w)
            bd.extra.append(f)
            mine.append(f)
        if side < 0:
            ft.relief("wingL", "Wing-1", mine, lift=0.0, bulge=0.03)
            ft.relief("tuftL", "Wing-1", lift=0.03, bulge=0.03)
        else:
            ft.relief("wingR", "Wing1", mine, lift=-0.06, bulge=0.02, depth=-0.05)
        wp.append(w)
        soft.append((w, "y", -side * 10.0))

    # ------------------------------------------------ collar, star, pendant
    an = np.linspace(math.radians(-200), math.radians(20), 40)
    ring = [(math.cos(a) * 0.405, -0.10 + math.sin(a) * 0.465, 0.850 + 0.070 * math.sin(a)) for a in an]
    neck = _braid("FioCollar", ring, 0.020, [K.mat("Cord1", "#A99BC9", rough=0.7), K.mat("Cord2", "#C99A7E", rough=0.7), K.mat("Cord3", "#8C93C0", rough=0.7)], turns=16)
    fz = Vector((0, -0.605, 0.762))
    st = K.put(_star("FioStar", 0.055, gold), K.frame(fz, (0, -1, 0.1)))
    lk = K.tube("FioLink", [(math.cos(a) * 0.012, 0, math.sin(a) * 0.012) for a in np.linspace(0, 6.28, 13)[:-1]], 0.0035, gold, cyclic=True)
    K.put([lk], Matrix.Translation(fz + Vector((0, 0, -0.058))))
    ld = bpy.data.lights.new("FioGemLight", "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = 1.8, tuple(lin("#5AA8FF")), 0.05
    lo = bpy.data.objects.new("FioGemLight", ld)
    lo.location = fz + Vector((0, -0.12, -0.16))
    geo.link(lo)
    lo.lightgroup = U.RIM_GROUP
    l2 = bpy.data.lights.new("FioMarkLight", "POINT")
    l2.energy, l2.color, l2.shadow_soft_size = 0.55, tuple(lin("#6E8CFF")), 0.04
    lm = bpy.data.objects.new("FioMarkLight", l2)
    lm.location = qm + nq * 0.10
    geo.link(lm)
    lm.lightgroup = U.RIM_GROUP
    headstuff.append(lm)
    gem = _gem("FioGem", 0.050, 0.205, [K.gem_mat("BlueGem", "#BFEBFF", "#1E6CFF", 1.35), K.gem_mat("BlueGemL", "#E6F9FF", "#3E9BFF", 1.6), K.gem_mat("BlueGemD", "#8FD2FF", "#1450F0", 1.1)], waist=0.42)
    gp = B.pivot("FioGemPivot", tuple(fz + Vector((0, -0.005, -0.065))))
    K.put([gem], Matrix.Translation(fz + Vector((0, -0.005, -0.068))))
    B.attach([gem], gp)
    soft.append((gp, "x", 14.0))
    gh = K.halo("FioGemHalo", fz + Vector((0, -0.03, -0.165)), 0.170, "#5AA6FF", 1.25, power=2.2, alpha=0.26)
    B.attach([gh], gp)
    bd.extra += neck + st + [lk, gem, gh]
    ft.relief("braid", "body", neck, lift=0.03, bulge=0.05)
    ft.relief("necklace", "body", st, lk, lift=0.06, bulge=0.03)
    ft.relief("gem", "Gem", gem, gh, lift=0.045, bulge=0.06, glow=0.95, group=U.RIM_GROUP)

    rg = np.random.default_rng(seed)
    dust, dm = [], K.mat("FioDust", "#E9E2FF", emit=1.6, ecol="#D8D0FF")
    for ob, off, n_, pv in ((rump, 0.075, 34, None), (core_t, 0.10, 34, tp), (head, 0.070, 26, "head")):
        co, nr, tri = geo.mesh_arrays(ob)
        for k in rg.choice(len(co), n_, replace=False):
            if nr[k][1] > 0.6 or co[k][2] < 0.12:
                continue
            o = geo.uv_sphere(f"FioDust{len(dust)}", r=rg.uniform(0.0022, 0.0050), seg=8, rings=6, loc=tuple(co[k] + nr[k] * off))
            o.data.materials.append(dm)
            o.visible_shadow = False
            dust.append(o)
            if pv == "head":
                headstuff.append(o)
            elif pv:
                B.attach([o], pv)
            else:
                bodystuff.append(o)
    # the bellflower lantern of the picture stands on the ground beside the fox; it stays home when she walks
    lamp = _lantern((-0.62, -0.50, 0.0)) if props and pose != "walk" else []
    bd.extra += lamp
    if lamp:
        lp = B.pivot("FioLampPivot", (0, 0, 0), root)
        B.attach(lamp, lp)
        bd.still = [lp]
        ft.place([o for o in lamp if o.type != "LIGHT"], at=(424, 1340, 170))
        ft.relief("lantern", lp, [o for o in lamp if o.type != "LIGHT"], lift=0.0, bulge=0.10, depth=0.66, glow=0.95, group=U.RIM_GROUP)

    # ------------------------------------------------ rig
    piv = B.pivot("FioPivot", (0, 0, 0.25), root)
    hp = B.pivot("FioHeadPivot", (0, -0.06, 0.98), piv)
    bd.trail, bd.eyes = [], {}
    if ft.eye_reliefs or any(o.name.startswith("Eye_") for o in face.objs):
        bd.eyes, shut = K.blink_eyes(face, head, dict(ink="#6A3E30", lashes=False))
        headstuff += shut
    for o in headstuff + ears:
        B.parent_keep(o, hp)
    for o in bodystuff + [tp] + wp + neck + st + [lk, gp, lo]:
        B.parent_keep(o, piv)
    for f in feet:
        B.parent_keep(f, piv if pose == "happy" else root)
    B.update()
    bd.joints = {"Ear-1": ears[0], "Ear1": ears[1], "Wing-1": wp[0], "Wing1": wp[1], "Tail": tp, "Gem": gp}
    if ft.fit:
        ft.fit_apply(bd, hp, piv, root, headstuff + bodystuff + neck + st + dust + lamp)
    hp.rotation_euler = [math.radians(a) for a in pz["head"]]
    piv.rotation_euler = [math.radians(a) for a in pz["tilt"]]
    piv.scale = pz["sq"]
    root.location.z = pz["h"]
    for o in getattr(bd, "still", []):
        o.location.z = -pz["h"]
    soft.append((hp, "x", 3.0))
    bd.parts = {"body": piv, "head": hp}
    bd.soft, bd.feet = soft, feet
    bd.center = Vector((-0.10, 0, 1.10 + pz["h"]))
    bd.pose = pose
    return bd


def idle(A, ph, i):
    """Tilts the head with a smile while the big tail sweeps; the crystals breathe light."""
    s = math.sin(ph)
    A.rot("head", x=1.5 * math.cos(ph), y=7 * s, z=3 * math.sin(ph + 0.7))
    A.rot("Tail", y=9 * math.sin(ph - 0.5), z=8 * math.sin(ph - 0.5))
    for k in (-1, 1):
        A.rot(f"Ear{k}", y=k * (4 * math.sin(ph + 0.8) + (7 if i in (11, 12) and k > 0 else 0)))
        A.rot(f"Wing{k}", y=-k * 5 * math.sin(ph - 0.3))
    A.rot("Gem", x=5 * math.sin(ph - 0.9), y=6 * math.sin(ph - 0.9))
    A.glow("FioGem", 0.60 + 0.80 * (0.5 + 0.5 * math.sin(ph)))
    A.glow("FioMark", 0.70 + 0.60 * (0.5 + 0.5 * math.sin(ph - 1.0)))
    A.blink(i in (5, 6))
