"""DORIS - little hamster in a rose wizard hood, from the user's reference #1.

Its own things only: the hooded cape with starry stitching, the gold brow star
and swirls, the bow-shaped clasp and the barrel lantern."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import candy, face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, TAN, TANT = "#E0C2A0", "#FFF6E6", "#9C7050", "#DBB284"
HEAD, R = (0, -0.25, 1.215), (0.505, 0.470, 0.440)
FACE = dict(
    eye_sep=0.232, eye_y=0.006, eye_r=0.092, eye_sx=0.97, eye_sy=1.04, eye_depth=0.62, eye_embed=0.26, eye_toe=0.42,
    pupil_r=0.66, iris_r=1.0, highlights=((-0.22, 0.50, 0.17, 1.0), (0.30, 0.34, 0.07, 1.0), (0.24, -0.46, 0.05, 1.0)),
    nose_y=-0.108, nose_size=0.034, mouth_y=-0.182, mouth_w=0.094, mouth_h=0.55, teeth=False, brows=False,
    cheek_x=0.30, cheek_y=-0.13, cheek_r=0.09, plate_a=0.44, plate_b=0.34, plate_cy=-0.10, plate_edge=0.30, plate_soft=1.0,
    iris="#5A2A10", iris_light="#B4672A", ring="#241008", pupil="#070404", skin="#F1DCCB", nose_col="#E08C86", line_w=0.0042)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(0, 2, 4), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, 8, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-6, -10, -4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "dor_calm", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("dor_calm", dict(eyes="open", mouth="smile", brows="none", blush=0.5))
CLOSEUP = (1.34, 1.70)
SHOT = dict(yaw=-24, pitch=5, size=2.42, crop=None)
LIGHT = dict(key=385, fill=68, rim=1450, top=306, world=0.28, key_col="#FFE9D0", fill_col="#F0E2FF",
             rim_l="#FFCB8E", rim_r="#FFD9A0", top_col="#FFF0DE", sky="#F2ECFF", ground="#EBCFB4")


def _hood(rg, cloth, plush, gold):
    """Hood swept from the face opening over the head into a drooping tip."""
    H = rg.H
    C = [(0, -0.380, 1.200), (0, -0.21, 1.225), (-0.01, 0.02, 1.300), (-0.05, 0.22, 1.420), (-0.17, 0.30, 1.640), (-0.36, 0.26, 1.830),
         (-0.58, 0.18, 1.870), (-0.76, 0.12, 1.740), (-0.87, 0.09, 1.560)]
    W = [0.600, 0.655, 0.690, 0.620, 0.440, 0.270, 0.165, 0.105, 0.075]
    HH = [0.530, 0.560, 0.575, 0.520, 0.400, 0.255, 0.155, 0.100, 0.070]

    def folds(a, t):
        k = 1 + 0.020 * math.sin(3 * a + 14 * t) + 0.014 * math.sin(7 * a - 9 * t) + 0.010 * math.sin(11 * a + 22 * t)
        pinch = 0.095 * math.sin(26 * t + 1.2 * math.sin(a)) * fur.smoothstep(0.42, 0.62, np.array([t]))[0] * (0.6 + 0.4 * math.cos(a))   # gathers of the bent tip
        return k + pinch
    o = K.sweep("DorHood", C, W, cloth, H=HH, nu=120, nv=150, dent=folds)
    co, nr, _ = geo.mesh_arrays(o)
    n1 = np.sin(co[:, 0] * 7 + 2.1 * np.sin(co[:, 2] * 5)) * np.sin(co[:, 2] * 6 + 1.7 * np.sin(co[:, 1] * 6))
    k = np.clip(0.42 + 0.42 * n1 + 0.45 * (co[:, 2] - 1.45), 0, 1)[:, None]
    U.paint(o, candy.cloth(rg.fit, lin("#BC7294") * (1 - k) + lin("#8474BC") * k))
    m = o.modifiers.new("Solid", "SOLIDIFY")
    m.thickness, m.offset = 0.030, -1
    # thick plush edge round the face
    rim0 = [o.data.vertices[i].co.copy() for i in range(0, 120, 2)]
    mid = sum(rim0, Vector()) / len(rim0)
    ring = [v + (mid - v).normalized() * 0.018 + Vector((0, -0.012, 0)) for v in rim0]
    edge = K.tube("DorHoodEdge", ring, 0.034, plush, cyclic=True, res=3)
    me = bpy.data.meshes.new_from_object(edge.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    e2 = bpy.data.objects.new("DorHoodPlush", me)
    geo.link(e2)
    bpy.data.objects.remove(edge)
    pile = fur.grow(e2, fur.Groom(count=int(90000 * rg.hs), length=0.026, length_var=0.5, lift=0.75, bend=0.5, frizz=0.35, curl_amp=0.12, clump=0.25, clump_size=0.02,
                                  clump2=0, radius_root=0.0017, radius_tip=0.0004, color_fn=U.cols("#CDB4B4", "#FFF4EE"), seed=rg.seed()), "DorHoodPile", rg.fur)
    # pompom at the tip
    tip = Vector(C[-1]) + Vector((-0.045, -0.01, -0.055))
    pom = U.ellipsoid("DorPom", tip, (0.074, 0.073, 0.074), seg=40, rings=26)
    rg.skin(pom, U.cols("#E6A998", "#FFE2D2"))
    pf = fur.grow(pom, fur.Groom(count=int(30000 * rg.hs), length=0.022, length_var=0.4, lift=0.9, bend=0.1, frizz=0.25, clump=0.2, clump_size=0.02, clump2=0,
                                 radius_root=0.0017, radius_tip=0.0004, color_fn=U.cols("#E6A998", "#FFE6D8"), seed=rg.seed()), "DorPomFur", rg.fur)
    # stitched star, twigs and gold flecks on the cloth
    S = geo.Surface(o)
    J = []
    c, n = S.onto((-0.02, -0.12, 2.4), (0, 0, 1))
    for x, y, r in ((-0.03, -0.16, 0.052), (0.18, -0.10, 0.018), (-0.18, -0.05, 0.016)):
        q, n = S.onto((x, y, 2.4), (0, -0.15, 1))
        J += K.put(_brow_star("DorHStar%d" % len(J), r, gold, rays=False), K.frame(q + n * 0.012, n, up=(0.3, 1, 0)))
    twig = []
    for i in range(12):
        x, y = -0.10 - 0.012 * i + 0.02 * math.sin(i), -0.16 + 0.032 * i
        q, n = S.onto((x, y, 2.4), (0, 0, 1))
        if q is not None and q.z > 1.45:
            twig.append(q + n * 0.004)
    if len(twig) > 3:
        J.append(K.tube("DorTwig", twig, 0.0042, gold, radii=[1 - 0.06 * i for i in range(len(twig))]))
    rnd = np.random.default_rng(5)
    for i in range(130):
        k = rnd.integers(0, len(co) - 1)
        if nr[k][1] > 0.75 or co[k][1] < -0.33:
            continue
        a = Vector(co[k] + nr[k] * 0.003)
        d = Vector(rnd.normal(size=3))
        d = (d - Vector(nr[k]) * d.dot(Vector(nr[k]))).normalized() * rnd.uniform(0.014, 0.040)
        J.append(K.tube(f"DorFleck{i}", [a - d, a + d * 0.2, a + d], 0.0022, gold, radii=[0.3, 1, 0.3]))
    return o, [e2, pile, pom, pf] + J


def _brow_star(name, r, gold, rays=True):
    o = F.star_mesh(name, r, points=5, inner=0.50, depth=0.42)
    o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    md = o.modifiers.new("b", "BEVEL")
    md.width, md.segments, md.limit_method = r * 0.05, 2, "NONE"
    o.data.materials.append(gold)
    out = [o]
    if rays:                                             # curling side sprigs of the brow star
        for s, pts in ((-1, [(-0.3, 0.1), (-0.9, 0.35), (-1.45, 0.15), (-1.55, -0.25), (-1.2, -0.35)]), (1, [(0.3, 0.1), (0.9, 0.30), (1.35, 0.25), (1.5, -0.05)]),
                       (0, [(0.0, 0.8), (0.05, 1.5), (-0.15, 2.0)])):
            out.append(K.tube(f"{name}Ray{s}", [(x * r, -0.004, z * r) for x, z in pts], r * 0.075, gold, radii=[1.1, 1, 0.85, 0.6, 0.4][:len(pts)]))
        for x, z, k in ((-0.95, 0.62, .15), (1.02, 0.55, .13), (0.45, -1.0, .11)):
            b = geo.uv_sphere(f"{name}B{x}", r=r * k, seg=14, rings=10, loc=(x * r, -0.004, z * r))
            b.data.materials.append(gold)
            out.append(b)
    return out


def _swirl(name, r, gold):
    """Small gold tendril beside the star."""
    pts = [(math.cos(t) * r * (0.25 + 0.16 * t), -0.004, math.sin(t) * r * (0.25 + 0.16 * t)) for t in np.linspace(0, 5.2, 16)]
    obs = [K.tube(name, pts, r * 0.10, gold, radii=list(np.linspace(1.1, 0.5, 16)))]
    for i, (dx, dz, L) in enumerate(((0.2, 1.0, 1.7), (-0.5, 0.8, 1.2), (0.4, -1.0, 1.3))):
        f = U.leaf(f"{name}L{i}", (dx * r * 0.5, -0.004, dz * r * 0.5), (dx * r * L, -0.006, dz * r * L), r * 0.20, nu=5, nv=8, cup=0.4)
        f.data.materials.append(gold)
        obs.append(f)
    return obs


def _clasp(gold):
    """Cape clasp: a ring with two looped wings and a hook for the lantern."""
    obs = [K.tube("DorClaspRing", [(math.cos(a) * 0.036, 0, math.sin(a) * 0.036) for a in np.linspace(0, 6.283, 17)[:-1]], 0.0095, gold, cyclic=True)]
    for s in (-1, 1):
        lp = [(s * (0.036 + 0.052 * (1 - math.cos(a))), 0, 0.034 * math.sin(a)) for a in np.linspace(0, 6.283, 17)[:-1]]
        obs.append(K.tube(f"DorClaspWing{s}", lp, 0.0085, gold, cyclic=True))
        b = geo.uv_sphere(f"DorClaspBead{s}", r=0.016, seg=18, rings=12, loc=(s * 0.150, -0.004, 0.006))
        b.data.materials.append(gold)
        obs.append(b)
    c = geo.uv_sphere("DorClaspHeart", r=0.020, seg=20, rings=14, loc=(0, -0.006, 0))
    c.data.materials.append(gold)
    obs.append(c)
    return obs


def _lantern():
    """Barrel lantern: ribbed glass drum, engraved cap, pointed foot. Hangs from
    the origin (its ring)."""
    br = K.mat("DorBrass", "#6B4420", metal=1.0, rough=0.36)
    dk = K.mat("DorBrassDark", "#432812", metal=1.0, rough=0.45)
    pane = K.mat("DorPane", "#FFB02A", rough=0.4, emit=1.0, ecol="#FFA41C", alpha=0.62, spec=0.0)
    flame = K.mat("DorFlame", "#FFF0B8", emit=5.0, ecol="#FFE07A")
    obs = []

    def lathe(n, prof, mt, seg=48, bumps=0, amp=0.0):
        vs, fs = [], []
        for z, q in prof:
            vs += [(math.cos(2 * math.pi * i / seg) * q * (1 + amp * math.cos(bumps * 2 * math.pi * i / seg)), math.sin(2 * math.pi * i / seg) * q * (1 + amp * math.cos(bumps * 2 * math.pi * i / seg)), z)
                   for i in range(seg)]
        for k in range(len(prof) - 1):
            fs += [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for i in range(seg)]
        o = K.surface(n, vs, [f[::-1] for f in fs], [(0, 0)] * len(vs), mt)
        obs.append(o)
        return o
    lathe("DorLanCap", ((-.052, .004), (-.056, .030), (-.075, .036), (-.082, .058), (-.100, .072), (-.112, .112), (-.128, .126), (-.146, .132), (-.150, .146), (-.166, .148), (-.172, .136)), br, bumps=24, amp=0.012)
    lathe("DorLanBand", ((-.170, .140), (-.178, .150), (-.192, .150), (-.198, .138)), dk)
    lathe("DorLanGlass", tuple((-.196 - .200 * t, .122 + .028 * math.sin(math.pi * t) ** 0.7) for t in np.linspace(0, 1, 12)), pane)
    lathe("DorLanFoot", ((-.392, .124), (-.398, .142), (-.412, .144), (-.420, .128), (-.436, .086), (-.448, .050), (-.462, .034), (-.482, .012), (-.500, .001)), br, bumps=16, amp=0.010)
    for i in range(10):
        a = 2 * math.pi * i / 10 + 0.1
        pts = [(math.cos(a) * (.126 + .030 * math.sin(math.pi * t) ** 0.7), math.sin(a) * (.126 + .030 * math.sin(math.pi * t) ** 0.7), -.194 - .204 * t) for t in np.linspace(0, 1, 7)]
        obs.append(K.tube(f"DorLanRib{i}", pts, 0.0062, dk))
    for i in range(12):                                   # engraved scrolls round the cap
        a = 2 * math.pi * i / 12
        c, s = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        lp = [c * (.128 + .004) + s * (.017 * math.cos(t)) + Vector((0, 0, -.134 + .012 * math.sin(t))) for t in np.linspace(0, 5.4, 9)]
        obs.append(K.tube(f"DorLanScroll{i}", lp, 0.0028, br))
    obs.append(K.tube("DorLanRing", [(math.cos(a) * .024, 0, -.028 + math.sin(a) * .026) for a in np.linspace(0, 6.283, 15)[:-1]], 0.0068, br, cyclic=True))
    fl = U.ellipsoid("DorLanFlame", (0, 0, -.300), (.030, .030, .062), lambda c: (1 - .5 * max(0, c.z), 1 - .5 * max(0, c.z), 1), seg=24, rings=16)
    fl.data.materials.append(flame)
    obs += [fl, K.lamp("DorLanLight", (0, 0, -.29), 6.5, "#FFB45C", 0.06), K.lamp("DorLanFront", (0, -.26, -.27), 1.3, "#FFB45C", 0.08),
            K.halo("DorLanHalo", (0, 0, -.295), 0.27, "#FFB648", 1.25, power=2.1, alpha=0.20)]
    fl.lightgroup = U.RIM_GROUP
    return obs


def build(pose="idle", expr=None, seed=211, hair_scale=1.0, props=True):
    rg = K.Rig("doris", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)
    gold = K.mat("DorGold", "#E8A63A", metal=1.0, rough=0.25, emit=0.10, ecol="#FFB648")
    pink = U.velvet("DorPink", "#E9A79C", grain=0.25, sss=0.55, sss_radius=(1.0, 0.42, 0.30), rough=0.50)
    cloth = U.velvet("DorCloth", "#C99BC0", attr="skin_col", grain=0.55, scale=95, sss=0.10, sheen=0.75, sheen_tint="#FFE6F2", rough=0.75, bump=0.006)
    plush = U.velvet("DorPlush", "#D8C0BC", grain=0.4, sss=0.3)

    # ---------------------------------------------------------------- head
    def shape(c):
        f = c.y < 0
        mz = math.exp(-((c.x / 0.30) ** 2 + ((c.z + 0.30) / 0.24) ** 2)) if f else 0
        pf = math.exp(-(((abs(c.x) - 0.13) / 0.13) ** 2 + ((c.z + 0.38) / 0.12) ** 2)) if f else 0
        ck = math.exp(-(((abs(c.x) - 0.72) / 0.32) ** 2 + ((c.z + 0.36) / 0.34) ** 2))
        return (1 + 0.10 * ck, 1 + 0.20 * mz + 0.09 * pf + 0.08 * ck, 1)
    head, face = rg.head(HEAD, R, shape, FACE, eye_pic=True, iris_size=0.975, iris_off=(0.0, 0.016), sclera="#EBDCD2", rim=("#43241A", 0.0028, 0, 360), ink="#6A4034",
                         lash=1, lash_w=0.0050, lash_len=0.0, mouth_map={"smile": "wcat", "cat": "wcat", "open": "cub", "grin": "cub"}, o_scale=0.55, cub_w=0.55,
                         mouth_in="#7A221E", tongue="#EE746C", lip="#6A4034", nose_shape="tri")

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        r, t = K.fullc(p, "#AE7C52", "#E8C294")
        ax, w = np.abs(x), 0.018 * np.sin(p[:, 0] * 39 + p[:, 2] * 21)
        low = fur.smoothstep(0.03, -0.11, y + 0.10 * np.clip(ax - 0.2, 0, 1) + w)
        blaze = fur.smoothstep(0.12, 0.02, ax + w) * fur.smoothstep(0.20, 0.04, y) * 0.7
        r, t = K.tint(r, t, np.maximum(low, blaze), CR, CRT)
        cap = fur.smoothstep(0.08, 0.30, y) * 0.85                          # browner crown under the hood
        r, t = K.tint(r, t, cap, TAN, TANT)
        eye = np.exp(-(((ax - 0.235) / 0.13) ** 2 + ((y + 0.060) / 0.060) ** 2)) * 0.55       # warm patch below the eyes
        r, t = K.tint(r, t, eye, "#D08E56", "#F2BE86")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.35 * face.blush, "#EFA58E", "#FFCDBA")
        return K.vary(r, t, rng)
    q1, n1 = face.on_face(0.010, 0.225, 0.040)
    q2, n2 = face.on_face(-0.165, 0.165, 0.032)
    q3, n3 = face.on_face(0.155, 0.165, 0.032)
    hf = rg.head_coat(hcol, 0.105, front=0.52, cheek=0.55, spots=((q1, 0.030, 0.055), (q2, 0.020, 0.040)), locks=2300, strands=46, lift=0.20)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs)
    bs = [K.put(_brow_star("DorStar", 0.088, gold), K.frame(q1, n1, roll=0.10)), K.put(_swirl("DorSwirl", 0.046, gold), K.frame(q2, n2, roll=0.5)),
          K.put(_swirl("DorSwirl2", 0.022, gold), K.frame(q3, n3, roll=2.0))]
    rg.add("head", bs)
    rg.relief("brow", "head", bs, lift=0.02, bulge=0.03)
    wm = K.mat("DorWhisker", "#FFF3E2", rough=0.4)
    for s in (-1, 1):
        for i, (dy, dz, L) in enumerate(((0.0, 0.05, 0.27), (-0.02, 0.0, 0.30), (-0.04, -0.06, 0.26))):
            a, n = face.on_face(s * 0.115, -0.150 + dy, 0.0)
            rg.add("head", K.whisker(f"DorWh{s}{i}", a, a + Vector((s * L, -0.10, dz)), wm, bow=0.10, r=0.0013))

    # ---------------------------------------------------------------- hood, ears through the cloth
    hood, trim = _hood(rg, cloth, plush, gold)
    rg.add("head", hood, trim)
    rg.relief("hoodin", "head", lift=0.0, bulge=0.0, depth=-0.10)              # inside of the hood, behind the face
    rg.relief("hood", "head", hood, trim, lift=0.02, bulge=0.05, skins=[o for o in K.flat([hood]) if o.type == "MESH" and len(o.data.polygons) > 300], step=3.0)
    esk = U.velvet("DorEarSkin", "#E9B8A0", attr="skin_col", grain=0.25, sss=0.6, sss_radius=(1.0, 0.40, 0.25))
    for s in (-1, 1):
        e = K.round_ear(f"DorEar{s}", 0.128, 0.042, 0.050, "#EBCBB8", "#F0A08E", esk, inset=0.78)
        ef = rg.coat(e, f"EarFur{s}", U.cols("#DDBBA6", "#FFEBDA"), lambda p, n: np.c_[p[:, 0] * 3, p[:, 0] * 0, p[:, 2] - 0.06], 0.020, under=26000, locks=0, lift=0.5,
                     density=lambda p, n: 0.10 + 0.90 * fur.smoothstep(-0.35, 0.10, n[:, 1]))
        M_ = Matrix.Translation(Vector((s * 0.495, -0.140, 1.530))) @ Euler((math.radians(-6), math.radians(s * 38), math.radians(-s * 14))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + ef, "head", "y", s * (3.0 if rg.hero() else 8.0), to=M_)
        rg.relief("earL" if s < 0 else "earR", f"Ear{s}", e, ef, lift=0.05 if s < 0 else -0.02, bulge=0.05, skins=[o for o in K.flat([hood]) if o.type == "MESH" and len(o.data.polygons) > 300])

    # ---------------------------------------------------------------- body
    def bcol(p, n, rng):
        r, t = K.fullc(p, CR, CRT)
        back = fur.smoothstep(0.0, 0.25, p[:, 1])
        r, t = K.tint(r, t, back, TAN, TANT)
        return K.vary(r, t, rng)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    body = U.ellipsoid("DorBody", (0, 0, 0.440), (0.520, 0.455, 0.440), lambda c: (1 - 0.14 * max(0, c.z), 1 - 0.10 * max(0, c.z) + 0.05 * max(0, -c.z), 1))
    rg.skin(body, bcol)
    bf = rg.coat(body, "BodyFur", bcol, down, 0.085, under=230000, locks=1900, strands=48, spread=0.019, lift=0.24, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]) * (1 - fur.smoothstep(-0.10, 0.02, p[:, 1]) * fur.smoothstep(0.45, 0.60, p[:, 2])))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    # arms with little pink hands that hold the lantern
    lcol = U.cols("#C9AB92", "#F6E4D2")
    hands = ((-1, (-0.185, -0.615, 0.560), (0.92, -0.36, -0.04), (-0.1, -0.35, 1)), (1, (0.225, -0.600, 0.585), (-0.80, -0.55, -0.05), (0.2, -0.45, 1)))
    for s, at, aim, back in hands:
        at = Vector(at)
        w = at - Vector(aim).normalized() * 0.085
        arm = K.limb(f"DorArm{s}", [(s * 0.40, -0.12, 0.76), (s * 0.44, -0.36, 0.64), tuple(w)], [0.120, 0.118, 0.080], U.velvet("DorArmSkin", CR, grain=0.2))
        af = rg.coat(arm, f"ArmFur{s}", lcol, lambda p, n, a=Vector(aim): np.tile(np.array(a), (len(p), 1)), 0.075, under=52000, locks=420, strands=42, spread=0.017, lift=0.30, density=lambda p, n: fur.smoothstep(-0.42, -0.50, p[:, 1]))
        hd = K.paw(f"DorHand{s}", at, aim, back, 0.066, 4, pink, long=0.62, fan=0.34, curl=0.55)
        rg.joint(f"Arm{s}", (s * 0.40, -0.10, 0.76), [arm] + af + hd, "body", "x", 6.0)
        rg.relief("handL" if s < 0 else "handR", f"Arm{s}", hd, lift=0.0, bulge=0.04, depth=0.70)
        ft = K.paw(f"DorFoot{s}", (s * 0.255, -0.415, 0.052), (s * 0.20, -1, -0.06), (0, 0, 1), 0.082, 4, pink, long=0.60, fan=0.40, curl=0.10, thick=0.60)
        rg.joint(f"Foot{s}", (s * 0.255, -0.26, 0.10), ft, "feet")
        rg.relief("footL" if s < 0 else "footR", f"Foot{s}", ft, lift=0.02, bulge=0.04)

    # squirrel tail
    sp = [(-0.10, 0.42, 0.20), (-0.34, 0.60, 0.26), (-0.56, 0.62, 0.46), (-0.66, 0.58, 0.74), (-0.66, 0.54, 1.00)]
    tc, tcomb = K.plume("DorTail", sp, [0.10, 0.17, 0.200, 0.190, 0.110], U.velvet("DorTailSkin", TAN, grain=0.2), res=0.024)
    tf = rg.coat(tc, "TailFur", U.cols("#6E5A52", "#C0AA9C"), tcomb, 0.215, under=150000, locks=1300, strands=66, spread=0.024, lift=0.36, curl=0.09)
    rg.joint("Tail", sp[0], [tc] + tf, "body", "y", 11.0)

    # ---------------------------------------------------------------- cape
    def span(v):                                            # closed at the clasp, open below it
        g = math.radians(3 + 70 * min(1.0, v / 0.9) ** 1.25)
        return -math.pi / 2 + g, 1.5 * math.pi - g

    def cape(u, v):
        a0, a1 = span(v)
        a = a0 + (a1 - a0) * u
        rad = float(np.interp(v, (0, .10, .25, .5, 1.0), (.420, .590, .690, .730, .800)))
        rad += v * (0.050 * math.sin(a * 7 + 0.8) + 0.022 * math.sin(a * 13)) + 0.012 * math.sin(a * 19 + 3 * v)
        left = max(0, -math.cos(a)) * v ** 2 * 0.34         # train on the left
        x, y = math.cos(a) * (rad + left), math.sin(a) * rad * 0.93 + 0.01
        front = math.exp(-((a + math.pi / 2) / 0.75) ** 2) + math.exp(-((a - 1.5 * math.pi) / 0.75) ** 2)
        y -= 0.20 * front * (1 - v) ** 1.5
        z = 0.880 - 0.10 * front * (1 - v) - 0.04 * math.sin(a) - (0.862 - 0.045 * math.sin(a * 7)) * v
        return (x, y, max(0.012, z))
    out = lambda u, v: Vector((math.cos(span(v)[0] + (span(v)[1] - span(v)[0]) * u), math.sin(span(v)[0] + (span(v)[1] - span(v)[0]) * u), 0.05))
    cp = K.sheet("DorCape", cape, cloth, nu=200, nv=60, thick=0.020)
    co, _, _ = geo.mesh_arrays(cp)
    n1 = np.sin(co[:, 0] * 6 + 2.0 * np.sin(co[:, 2] * 4.5 + co[:, 1] * 3))
    k = np.clip(0.38 + 0.40 * n1 + 0.30 * (0.5 - co[:, 2]), 0, 1)[:, None]
    U.paint(cp, candy.cloth(rg.fit, lin("#B96D8E") * (1 - k) + lin("#8370B8") * k))
    J = [K.tube("DorHem", [Vector(cape(u, 0.93)) + out(u, .93) * 0.013 for u in np.linspace(0.01, 0.99, 110)], 0.0034, gold)]
    for q in (0.022, 0.978):
        J.append(K.tube(f"DorHemV{q}", [Vector(cape(q, v)) + out(q, v) * 0.013 for v in np.linspace(0.05, 0.93, 34)], 0.0034, gold))
    rnd = np.random.default_rng(9)
    for i in range(110):
        u, v = rnd.uniform(0.04, 0.96), rnd.uniform(0.10, 0.92)
        p, q = Vector(cape(u, v)), Vector(cape(u + rnd.uniform(-0.012, 0.012), v + 0.05))
        J.append(K.tube(f"DorCFleck{i}", [p + out(u, v) * .012, p.lerp(q, 0.5) + out(u, v) * .012, q + out(u, v) * .012], 0.0023, gold, radii=[0.3, 1, 0.3]))
    collar = K.tube("DorCollar", [Vector(cape(u, 0.0)) + Vector((0, 0, 0.008)) for u in np.linspace(0, 1, 70)], 0.026,
                    U.velvet("DorCollarCloth", "#B06B90", grain=0.5, scale=95, sss=0.1, sheen=0.7, rough=0.75))
    rg.joint("Cape", (0, 0.1, 0.9), [cp, collar] + J, "body", "x", 3.5)
    rg.relief("cape", "Cape", cp, collar, J, lift=0.03, bulge=0.05, skins=[cp], step=3.0)
    rg.relief("lining", "Cape", lift=0.0, bulge=0.01, depth=-0.20)          # rosy inside of the cape behind the belly

    # ---------------------------------------------------------------- clasp + lantern
    fz = Vector((0, -0.600, 0.765))
    cs = K.put(_clasp(gold), Matrix.Translation(fz) @ Matrix.Rotation(math.radians(-6), 4, "X") @ Matrix.Scale(0.80, 4))
    rg.add("body", cs)
    lk = [K.tube(f"DorLink{i}", [(math.cos(a) * (0.011 if i % 2 else 0.004), math.sin(a) * 0 + (0 if i % 2 else math.cos(a) * 0.010), math.sin(a) * 0.017) for a in np.linspace(0, 6.283, 11)[:-1]], 0.0034, gold, cyclic=True)
          for i in range(3)]
    for i, o in enumerate(lk):
        K.put([o], Matrix.Translation(fz + Vector((0, -0.022, -0.044 - 0.026 * i))))
    rg.add("body", lk)
    rg.relief("clasp", "body", cs, lk, lift=0.0, bulge=0.04, depth=0.70)
    if props:
        top = fz + Vector((0.004, -0.060, -0.105))
        ln = K.put(_lantern(), Matrix.Translation(top) @ Matrix.Rotation(math.radians(-3), 4, "Y"))
        rg.place(ln, at=(193, 301, 56))
        rg.joint("Lantern", top, ln, "body", "y", 7.0)
        rg.relief("lantern", "Lantern", [o for o in ln if o.type != "LIGHT"], lift=0.0, bulge=0.09, depth=0.62, glow=0.95, group=U.RIM_GROUP)
    return rg.finish((0, -0.06, 0.92), center=(-0.10, 0, 1.02))


def idle(A, ph, i):
    """Shyly lifts the lantern to light the way, peeks after it and lowers it again."""
    up = (0.5 - 0.5 * math.cos(ph)) ** 1.3
    A.move("Lantern", x=0.030 * up, y=-0.070 * up, z=0.165 * up)
    A.rot("Lantern", y=6 * math.sin(2 * ph - 0.8))
    for k in (-1, 1):
        A.move(f"Arm{k}", y=-0.030 * up, z=0.075 * up)
        A.rot(f"Arm{k}", x=-9 * up)
        A.rot(f"Ear{k}", y=k * 7 * math.sin(2 * ph + 0.7))
    A.rot("head", x=-5 * up + 1.5 * math.cos(ph), y=5 * math.sin(ph), z=7 * up)
    A.rot("Tail", y=6 * math.sin(ph - 0.6))
    A.glow("DorLan", 0.75 + 0.75 * up)
    A.blink(i in (1, 2))
