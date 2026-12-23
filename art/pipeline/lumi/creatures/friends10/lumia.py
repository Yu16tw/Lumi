"""LUMIA - chestnut owlet that hugs a pearl of light, from the user's reference #1.

Its own things only: the ten-petal pink daisy with its clover leaves, the twig
circlet, the felt shoulder button and the glowing pearl."""
import math

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ... import candy, face as F
from ... import fur, geo, kit as K
from ... import ultra as U
from ...ultra import lin
from .. import base as B

CR, CRT, BR, BRT, DK, DKT = "#DCC7AC", "#FFF7EA", "#6F523C", "#B4957A", "#43322A", "#7E6450"
HEAD, R = (0, -0.18, 1.235), (0.600, 0.520, 0.500)
FACE = dict(
    eye_sep=0.262, eye_y=-0.060, eye_r=0.124, eye_sx=1.0, eye_sy=1.0, eye_depth=0.62, eye_embed=0.24, eye_toe=0.45,
    pupil_r=0.72, iris_r=1.0, highlights=((0.02, 0.40, 0.15, 1.0), (0.26, 0.30, 0.07, 1.0), (-0.24, -0.50, 0.045, 1.0)),
    nose=False, mouth_y=-0.26, mouth_w=0.06, teeth=False, brows=False,
    cheek_x=0.34, cheek_y=-0.20, cheek_r=0.10, plate_a=0.46, plate_b=0.36, plate_cy=-0.08, plate_edge=0.30, plate_soft=1.0,
    iris="#B5561A", iris_light="#E98F34", ring="#54260C", pupil="#070405", skin="#EAD6B8", line_w=0.0040)
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), head=(4, 6, 0), sq=(1, 1, 1)),
    "happy": dict(h=0.28, tilt=(-4, 0, 0), head=(-6, 0, 0), sq=(0.99, 0.99, 1.02)),
    "sleep": dict(h=0.0, tilt=(3, 0, 0), head=(12, 8, 0), sq=(1.03, 1.03, 0.94)),
    "interact": dict(h=0.0, tilt=(-3, 0, 0), head=(-5, -14, -4), sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "lum_gaze", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("lum_gaze", dict(eyes="open", mouth="smile", brows="none", blush=0.3))
CLOSEUP = (1.32, 1.85)
SHOT = dict(yaw=-25, pitch=4, size=2.34, crop=None)
LIGHT = dict(key=430, fill=230, rim=820, top=300, world=0.62, key_col="#FFE8CC", fill_col="#D8E6FF",
             rim_l="#FFE0B8", rim_r="#FFE8CC", top_col="#FFF0DA", sky="#E8EEFF", ground="#EFD6B0")


def _beak(face, open_=0.0):
    """Dark hooked owl beak, lower half hinged for the open expressions."""
    horn = K.mat("LumBeak", "#3A2C28", rough=0.28, coat=0.4, sss=0.1)
    q, n = face.on_face(0.0, -0.165, 0.0)

    def up(c):                                                        # taper towards the hooked tip
        t = (1 - c.z) / 2
        return (1 - 0.72 * t ** 1.5, 1 - 0.30 * t, 1)
    def horn_up(c):                                                    # narrow ridge on top, wide mouth corners, hooked tip
        t = (1 - c.z) / 2
        q = min(1.0, t / 0.62)
        w = 0.42 + 0.68 * q * q * (3 - 2 * q) if t < 0.62 else 1.10 * max(0.0, 1 - ((t - 0.62) / 0.38) ** 1.4)
        return (w, 1 - 0.25 * t, 1)
    a = U.ellipsoid("LumBeakUp", (0, 0, 0), (0.058, 0.058, 0.092), horn_up, seg=56, rings=40)
    for v in a.data.vertices:
        t = (0.092 - v.co.z) / 0.184
        v.co.y -= 0.052 * math.sin(math.pi * min(1, t * 0.95)) - 0.024 * t ** 3 + 0.0
        v.co.y += 9.0 * v.co.x ** 2                                    # corners wrap round the face
    b = U.ellipsoid("LumBeakLow", (0, 0, 0), (0.030, 0.034, 0.040), up, seg=32, rings=20)
    b.data.transform(Matrix.Translation((0, -0.008 - 0.012 * open_, -0.070 - 0.040 * open_)) @ Matrix.Rotation(-0.6 * open_, 4, "X"))
    if open_ <= 0:
        bpy.data.objects.remove(b)
    out = [a, b] if open_ > 0 else [a]
    if open_ > 0.2:
        t = U.ellipsoid("LumTongue", (0, -0.020, -0.066 - 0.018 * open_), (0.020, 0.022, 0.014), seg=20, rings=12)
        t.data.materials.append(K.mat("LumTongueM", "#D9786C", rough=0.4, sss=0.4))
        out.append(t)
    for o in ([a, b] if open_ > 0 else [a]):
        o.data.materials.append(horn)
    return K.put(out, Matrix.Translation(q + Vector((0, -0.016, -0.030))) @ Matrix.Rotation(math.radians(-8), 4, "X") @ Matrix.Diagonal((1.25, 1.12, 1.05, 1))), q


def _daisy(r):
    """Ten broad pink petals with a pleated yellow heart."""
    pet = K.blade_mat("LumPetal", "#CF62B4", "#F3AEDD", glow=0.05, alpha=1.0, vein=0.10, edge=0.30)
    ye = K.mat("LumHeart", "#F0A21E", rough=0.65, sss=0.25)
    obs = []
    for k, (n, L, lift) in enumerate(((9, 1.0, 0.16), (4, 0.86, 0.36))):
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * k) / n + 0.12 * math.sin(3 * i)
            d = Vector((math.cos(a), -lift, math.sin(a)))
            o = K.petal(f"LumPt{k}{i}", d * r * 0.10, d * r * L * (1 + 0.05 * math.sin(5 * i)), r * 0.275, a=0.66, b=0.34, cup=0.22, curl=-0.10)
            o.data.materials.append(pet)
            obs.append(o)
    c = U.ellipsoid("LumDaisyC", (0, -r * 0.15, 0), (r * 0.235, r * 0.13, r * 0.235), lambda c: (1, 1 + 0.10 * math.sin(16 * c.x) * math.sin(16 * c.z), 1), seg=48, rings=32)
    c.data.materials.append(ye)
    obs.append(c)
    for i in range(22):
        a = 2 * math.pi * i / 22
        b = geo.uv_sphere(f"LumSt{i}", r=r * 0.030, seg=10, rings=6, loc=(math.cos(a) * r * 0.215, -r * 0.20, math.sin(a) * r * 0.215))
        b.data.materials.append(ye)
        obs.append(b)
    return obs


def _pearl(r):
    """Milky pearl lit from inside: warm heart, pale rim, two clear highlights."""
    g = U.N("LumPearl")
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.5
    fc = lw.outputs["Facing"]
    tc = g.add("ShaderNodeTexCoord")
    nz = g.add("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 5.0
    nz.inputs["Detail"].default_value = 3.0
    g.link(tc.outputs["Object"], nz.inputs["Vector"])
    k = g.math("ADD", fc, g.math("MULTIPLY", g.math("SUBTRACT", nz.outputs["Fac"], 0.5), 0.45), clamp=True)
    col = g.ramp(k, ((0.0, "#FFE9C8"), (0.40, "#F3D6B4"), (0.72, "#D9C2B8"), (1.0, "#FFFAF4")))
    st = g.ramp(k, ((0.0, 0.42), (0.40, 0.20), (0.80, 0.06), (1.0, 0.38)))
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(col, b.inputs["Base Color"])
    g.link(col, b.inputs["Emission Color"])
    g.link(st, b.inputs["Emission Strength"])
    b.inputs["Roughness"].default_value = 0.10
    b.inputs["Coat Weight"].default_value = 0.8
    b.inputs["Subsurface Weight"].default_value = 0.4
    tr = g.add("ShaderNodeBsdfTransparent")
    mx = g.add("ShaderNodeMixShader")
    mx.inputs[0].default_value = 0.80
    g.link(tr.outputs[0], mx.inputs[1])
    g.link(b.outputs[0], mx.inputs[2])
    g.link(mx.outputs[0], g.out.inputs["Surface"])
    o = geo.uv_sphere("LumOrb", r=r, seg=96, rings=64)
    o.data.materials.append(g.m)
    o.lightgroup = U.RIM_GROUP
    obs = [o]
    hi = K.mat("LumOrbHi", "#FFFFFF", emit=3.0)
    for x, z, k_ in ((-0.12, 0.02, 0.085), (0.05, -0.20, 0.035), (-0.48, 0.52, 0.055)):
        y = -math.sqrt(1 - x * x - z * z)
        h = U.ellipsoid(f"LumOrbH{x}", Vector((x, y, z)) * r * 1.002, (r * k_, r * k_ * 0.35, r * k_), seg=18, rings=12)
        h.data.materials.append(hi)
        F._camera_only(h)
        obs.append(h)
    heart = K.halo("LumOrbHeart", (-r * 0.30, -r * 0.30, -r * 0.34), r * 0.62, "#FFD894", 1.25, power=1.8, alpha=0.62)
    obs.append(heart)
    obs += [K.lamp("LumOrbLight", (0, 0.04, r * 1.20), 5.0, "#FFC27A", 0.12), K.lamp("LumOrbFront", (0, -r * 1.7, -0.02), 2.0, "#FFD09A", 0.14),
            K.halo("LumOrbHalo", (0, 0.05, 0), r * 1.75, "#FFCF92", 1.0, power=2.2, alpha=0.20)]
    return obs


def _feather_mat():
    """Wing feather: umber blade, dark shaft and bars, pale worn tip."""
    g = U.N("LumFeather")
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    oi = g.add("ShaderNodeObjectInfo")
    base = g.mix(oi.outputs["Random"], "#54402F", "#9A7A5E")
    bar = g.math("MULTIPLY", g.ramp(g.math("SINE", g.math("MULTIPLY", t, 15.0)), ((0.55, 0.0), (0.95, 1.0))), 0.45)
    c = g.mix(bar, base, "#3E281A")
    c = g.mix(g.math("MULTIPLY", g.ramp(t, ((0.70, 0.0), (0.97, 1.0))), g.ramp(oi.outputs["Random"], ((0.30, 0.25), (0.60, 0.95)))), c, "#EFDCC0")
    c = g.mix(g.math("MULTIPLY", g.ramp(e, ((0.0, 0.7), (0.10, 0.0))), 0.6), c, "#E7C99C")
    barb = g.math("SINE", g.math("ADD", g.math("MULTIPLY", t, 150.0), g.math("MULTIPLY", e, -60.0)))
    c = g.mix(g.math("MULTIPLY", g.ramp(barb, ((0.6, 0.0), (1.0, 1.0))), 0.20), c, "#2E1C12")
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(c, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.72
    b.inputs["Sheen Weight"].default_value = 0.4
    b.inputs["Subsurface Weight"].default_value = 0.15
    b.inputs["Subsurface Scale"].default_value = 0.03
    g.link(b.outputs[0], g.out.inputs["Surface"])
    return g.m


def build(pose="idle", expr=None, seed=411, hair_scale=1.0, props=True):
    rg = K.Rig("lumia", pose, POSES, expr, EXPR_DEFAULT, seed, hair_scale)

    def shape(c):
        f = c.y < 0
        disc = math.exp(-(((abs(c.x) - 0.42) / 0.30) ** 2 + ((c.z + 0.18) / 0.38) ** 2)) if f else 0
        ck = math.exp(-((c.z + 0.32) / 0.42) ** 2)
        return (1 + 0.07 * ck, 1 + 0.07 * disc, 1)
    head, face = rg.head(HEAD, R, shape, FACE, iris_size=0.985, iris_off=(0.0, 0.0), rim=("#3A2014", 0.0050, 0, 360), ink="#5A3A28", iris_glow=0.22, eye_pic=True,
                         lash=0, mouth_map={k: "none" for k in ("open", "grin", "cat", "smile", "o", "small_o", "frown", "wavy")})
    beak, bq = _beak(face, {"open": 0.8, "grin": 1.0, "o": 0.9, "small_o": 0.4}.get(face.expr.get("mouth"), 0.0))

    cell = K.cells(head, 0.062, seed=11)
    kind = np.random.default_rng(12).random(cell.n)

    def plumage(p, rng, light=0.42):
        """Speckled chestnut feathers: dark roots, a pale tip on part of the cells."""
        i, d = cell(p) if p[:, 2].min() > 0.6 else bcell(p)
        q = (kind if p[:, 2].min() > 0.6 else bkind)[i]
        r, t = K.fullc(p, BR, BRT)
        r, t = K.tint(r, t, (q < 0.34) * 0.85, DK, DKT)
        pale = (q > 1 - light) * fur.smoothstep(0.78, 0.35, d)
        r, t = K.tint(r, t, pale, "#C7AE90", "#F7E8D0")
        return r, t

    def hcol(p, n, rng):
        x, y, z = face.plate_coords(p)
        ax = np.abs(x)
        r, t = plumage(p, rng)
        disc = np.sqrt(((ax - 0.225) / 0.295) ** 2 + ((y + 0.095) / 0.305) ** 2)                      # heart shaped cream face
        low = np.sqrt((x / 0.40) ** 2 + ((y + 0.28) / 0.22) ** 2)
        m = np.maximum(fur.smoothstep(1.06, 0.92, disc), fur.smoothstep(1.06, 0.90, low)) * (z > -0.55)
        brow = np.exp(-(((ax - 0.21 - 0.35 * (y - 0.16)) / 0.15) ** 2 + ((y - 0.20) / 0.075) ** 2)) * (z > -0.5)
        m = np.maximum(m, np.clip(brow * 1.5, 0, 1))
        wedge = fur.smoothstep(0.085, 0.035, ax - 0.16 * np.clip(y + 0.02, 0, 0.5)) * fur.smoothstep(-0.02, 0.10, y)
        m = m * (1 - wedge)
        r, t = K.tint(r, t, m, CR, CRT)
        r, t = K.tint(r, t, wedge * 0.55, "#7A5A44", "#B99A7C")
        rust = np.exp(-(((ax - 0.38) / 0.09) ** 2 + ((y + 0.13) / 0.10) ** 2)) * 0.75                    # rust patch beside each eye
        r, t = K.tint(r, t, rust * (z > -0.5), "#BC7C44", "#E8B47C")
        edge = np.exp(-((disc - 1.05) / 0.07) ** 2) * (y > -0.2) * (z > -0.55) * 0.6
        r, t = K.tint(r, t, edge * (1 - m), DK, "#7E5636")
        r, t = K.tint(r, t, U.cheeks(face, p, soft=(0.2, 1.6)) * 0.22 * face.blush, "#E9A078", "#FFD0A8")
        return K.vary(r, t, rng, 0.07)
    fl_at, fl_n = rg.surf(head).cast(rg.H, (-0.44, -0.52, 0.72))
    hf = rg.head_coat(hcol, 0.105, front=0.55, cheek=0.35, spots=((fl_at, 0.05, 0.10), (bq + Vector((0, -0.01, -0.03)), 0.045, 0.075)), locks=3000, strands=46, spread=0.024, lift=0.26)
    rg.add("head", head, mesh=True)
    rg.add("head", hf, face.objs, beak)
    rg.place(beak, at=None if (face.expr.get("mouth") in ("open", "grin", "o", "small_o")) else (989, 803, 108, 130))
    rg.decal(beak, facing=(-0.2, 0.05), tol=0.12)
    if face.expr.get("mouth") not in ("open", "grin", "o", "small_o"):
        rg.relief("beak", "head", beak, lift=0.035, bulge=0.07)

    # soft down tufts with pale tips over the cap, shoulders and wings: the speckled scale pattern
    fm = _feather_mat()

    def down_tufts(ob, name, comb, n, dens, length=0.088):
        rr = np.random.default_rng(77)

        def col(p, n_, rng):
            q = np.random.default_rng(5).random(len(p) // 64 + 2)[np.arange(len(p)) // 64]      # one tone per tuft (64 strands)
            r, t = K.fullc(p, "#4A3527", "#9A7B60")
            r, t = K.tint(r, t, (q > 0.42) * 1.0, "#5A4230", "#FFF3E2")
            r, t = K.tint(r, t, (q < 0.16) * 1.0, "#2E211B", "#6A5140")
            return K.vary(r, t, rng, 0.05)
        return U.tufts(ob, "Lum" + name, rg.fur, count=int(n * max(rg.hs, .5)), strands=64, length=length, spread=0.029, comb=comb, color_fn=col, density=dens, lift=0.44, bend=0.45,
                       radius=0.0019, tip_gather=0.42, jitter=0.05, leaf=1.3, thin=0.22, wander=0.18, curl=0.05, seed=rg.seed())

    def capd(p, n):
        x, y, z = face.plate_coords(p)
        disc = np.sqrt(((np.abs(x) - 0.225) / 0.34) ** 2 + ((y + 0.095) / 0.35) ** 2)
        k = np.where(z < -0.30, 1.0, fur.smoothstep(1.0, 1.10, disc) * (y > -0.12)) * (p[:, 2] > 0.84)
        k = np.maximum(k, (np.abs(x) < 0.05 + 0.15 * np.clip(y, 0, 1)) & (y > 0.03) & (z > -0.4))
        return k * fur.smoothstep(0.05, 0.10, np.linalg.norm(p - np.array(fl_at), axis=1))
    rg.add("head", down_tufts(head, "Cap", lambda p, n: np.c_[p[:, 0] * 0.6, np.full(len(p), 0.55), -0.6 * np.ones(len(p)) + 0.9 * (p[:, 2] > 1.55)], 620, capd))

    # tousled crest between the ears
    top = [] if rg.hs < 0.3 else rg.coat(head, "Crest", lambda p, n, r_: K.vary(*plumage(p, r_), r_), lambda p, n: np.c_[p[:, 0] * 2, p[:, 1] * 0 + 0.6, np.ones(len(p))], 0.15, under=900, locks=12, strands=60, spread=0.020, lift=0.70,
                  density=lambda p, n: np.exp(-(((p[:, 0] - 0.22) / 0.10) ** 2 + ((p[:, 1] + 0.10) / 0.12) ** 2)) * (p[:, 2] > 1.5))
    if rg.fit:                                                # two cheeky wisps, straight from the picture
        rg.relief("crest", "head", top, lift=-0.10, bulge=0.02)
    rg.add("head", top)

    # ---------------------------------------------------------------- tufted ears
    esk = U.velvet("LumEarSkin", "#B07A52", attr="skin_col", grain=0.3, sss=0.4, sss_radius=(1.0, 0.45, 0.25))
    for s in (-1, 1):
        e = K.ear(f"LumEar{s}", 0.185, 0.44, 0.060, 0.070, esk, sharp=2.3)
        c0, n0, _ = geo.mesh_arrays(e)
        inn = fur.smoothstep(0.1, -0.5, n0[:, 1])[:, None]
        U.paint(e, lin("#A9764C") * (1 - inn) + lin("#6A4630") * inn)

        def ecol(p, n, rng):
            r, t = K.fullc(p, "#8E6A4C", "#DDBE9C")
            r, t = K.tint(r, t, fur.smoothstep(0.1, -0.5, n[:, 1]) * fur.smoothstep(0.36, 0.16, p[:, 2]) * 0.85, "#5A3C2A", "#8E6446")
            r, t = K.tint(r, t, fur.smoothstep(0.24, 0.40, p[:, 2]) * 0.4, "#B08C6A", "#F2DDC2")
            return K.vary(r, t, rng, 0.08)
        fan = lambda p, n: np.c_[p[:, 0] * 3.2, p[:, 0] * 0 + 0.05, np.ones(len(p))]
        eh = rg.coat(e, f"EarFur{s}", ecol, fan, 0.105, under=70000, locks=800, strands=34, spread=0.015, lift=0.34)
        M_ = Matrix.Translation(rg.H + Vector((s * 0.385, 0.02, 0.265))) @ Euler((math.radians(-4), math.radians(s * 44), math.radians(-s * 10))).to_matrix().to_4x4()
        rg.joint(f"Ear{s}", (0, 0, 0), [e] + eh, "head", "y", s * 9.0, to=M_)

    # ---------------------------------------------------------------- body
    body = U.ellipsoid("LumBody", (0, 0.02, 0.510), (0.590, 0.530, 0.480), lambda c: (1 - 0.06 * max(0, c.z), 1, 1))
    bcell = K.cells(body, 0.066, seed=21)
    bkind = np.random.default_rng(22).random(bcell.n)

    def bcol(p, n, rng):
        i, d = bcell(p)
        q = bkind[i]
        r, t = K.fullc(p, BR, BRT)
        r, t = K.tint(r, t, (q < 0.34) * 0.85, DK, DKT)
        r, t = K.tint(r, t, (q > 0.62) * fur.smoothstep(0.78, 0.35, d), "#C7AE90", "#F7E8D0")
        belly = fur.smoothstep(0.46, 0.36, np.abs(p[:, 0]) + 0.02 * np.sin(p[:, 2] * 30)) * fur.smoothstep(0.10, -0.08, p[:, 1])
        r, t = K.tint(r, t, belly, CR, CRT)
        return K.vary(r, t, rng, 0.07)
    rg.skin(body, bcol)
    down = lambda p, n: np.c_[p[:, 0] * 0.7, p[:, 1] * 0.2 - 0.05, -np.ones(len(p))]
    bf = rg.coat(body, "BodyFur", bcol, down, 0.110, under=240000, locks=1900, strands=52, spread=0.024, lift=0.26, density=lambda p, n: fur.smoothstep(0.02, 0.08, p[:, 2]))
    rg.add("body", down_tufts(body, "BodyDown", down, 420, lambda p, n: (p[:, 2] > 0.10) * fur.smoothstep(0.42, 0.50, np.abs(p[:, 0]) + 0.6 * np.clip(p[:, 1], 0, 1))))
    rg.add("body", body, mesh=True)
    rg.add("body", bf)

    # ---------------------------------------------------------------- wings: feathered arms with clawed hands round the pearl
    claw = K.mat("LumClaw", "#4A2E1E", rough=0.35, coat=0.3)
    hand = U.velvet("LumHand", "#B5713C", grain=0.35, sss=0.4, sss_radius=(1.0, 0.45, 0.25), rough=0.6)
    orb = Vector((0.0, -0.760, 0.560))
    arms = {}

    def plume(seed_, n):
        """Plush of the flight feathers: every feather its own brown, pale at the tip."""
        tone = np.random.default_rng(seed_).random(n)[:, None]

        def col(t, i):
            k = fur.smoothstep(0.55, 0.95, t)[:, None]
            return U.lin(DK) * (1 - tone[i]) + U.lin(BR) * tone[i], (U.lin(BR) * (1 - tone[i]) + U.lin(BRT) * tone[i]) * (1 - k) + U.lin("#FBEDD6") * k
        return col
    for s in (-1, 1):
        at = orb + Vector((s * 0.215, 0.055, 0.010))
        P_ = [Vector((s * 0.50, 0.04, 0.86)), Vector((s * 0.62, -0.16, 0.66)), Vector((s * 0.50, -0.46, 0.565)), at + Vector((s * 0.075, 0.10, 0.0))]
        arm = K.limb(f"LumArm{s}", P_, [0.150, 0.185, 0.140, 0.085], U.velvet("LumArmSkin", BR, grain=0.2), res=0.018)
        arms[s] = arm
        acell = K.cells(arm, 0.060, seed=31 + s)
        akind = np.random.default_rng(33 + s).random(acell.n)

        def acol(p, n, rng, acell=acell, akind=akind):
            i, d = acell(p)
            q = akind[i]
            r, t = K.fullc(p, BR, BRT)
            r, t = K.tint(r, t, (q < 0.30) * 0.85, DK, DKT)
            r, t = K.tint(r, t, (q > 0.52) * fur.smoothstep(0.80, 0.35, d), "#CDB496", "#FBEDD6")
            return K.vary(r, t, rng, 0.07)
        flow = lambda p, n, s=s: np.c_[np.full(len(p), -s * 0.15), np.full(len(p), -0.35), -np.ones(len(p))]
        af = rg.coat(arm, f"ArmFur{s}", acol, flow, 0.105, under=90000, locks=760, strands=46, spread=0.022, lift=0.30)
        af.append(down_tufts(arm, f"ArmDown{s}", flow, 150, lambda p, n: fur.smoothstep(-0.52, -0.40, p[:, 1])))
        blades = []
        for row in range(4):                                    # flight feathers folded round the flank
            for i in range(7):
                th = math.radians(-6 + 15 * i + 4 * row)
                z0 = 0.82 - 0.125 * row
                k = math.sqrt(max(0.05, 1 - ((z0 - 0.51) / 0.50) ** 2))
                o_ = Vector((s * math.cos(th), math.sin(th), 0))
                r0 = Vector((o_.x * (0.59 * k + 0.055), o_.y * (0.53 * k + 0.055) + 0.02, z0))
                d = (Vector((0, 0.10, -1)) + o_ * (0.42 - 0.30 * row)).normalized()
                f = U.leaf(f"LumFlight{s}{row}{i}", r0, r0 + d * (0.255 + 0.03 * math.sin(3 * i + row)), 0.060, normal=o_ + Vector((0, 0, 0.2)), cup=0.20, sharp=0.80, nu=9, nv=26)
                f.data.materials.append(fm)
                blades.append(f)
        rg.decal(blades, tol=0.12)
        if candy.on() and not rg.hero():
            af += candy.down(rg, f"FlightDown{s}", blades, plume(37 + s, len(blades)))
        hd = K.paw(f"LumHand{s}", at, (-s * 0.78, -0.62, 0.05), (s * 0.45, -0.75, 0.5), 0.066, 4, hand, long=0.66, fan=0.42, curl=0.50, claw=claw, claw_len=0.34)
        rg.decal(hd)
        hz = K.fuzz(rg, [o for o in hd if "Palm" in o.name], U.cols("#A5622E", "#E2A565"), length=0.022, lift=0.4)
        rg.joint(f"Wing{s}", (s * 0.50, 0.04, 0.86), [arm] + af + blades + hd + hz, "body", "y", s * 5.0)
        rg.relief("handL" if s < 0 else "handR", f"Wing{s}", hd + hz, lift=0.02, bulge=0.04, depth=0.93 if s < 0 else 0.90)
        ft = K.paw(f"LumFoot{s}", (s * 0.235, -0.410, 0.060), (s * 0.18, -1, -0.10), (0, 0, 1), 0.092, 4, hand, long=0.72, fan=0.46, curl=0.18, thick=0.62, claw=claw, claw_len=0.36)
        rg.decal(ft)
        rg.relief("footL" if s < 0 else "footR", f"Foot{s}", ft, lift=0.0, bulge=0.05)
        fz = K.fuzz(rg, [o for o in ft if "Cl" not in o.name and not rg.fit], U.cols("#A5622E", "#E2A565"), length=0.020, lift=0.4)
        rg.joint(f"Foot{s}", (s * 0.235, -0.22, 0.12), ft + fz, "feet")
    tl = []
    for i in range(7):                                          # short tail fan
        q = i / 6 - 0.5
        r0 = Vector((q * 0.22, 0.46, 0.34))
        f = U.leaf(f"LumTailF{i}", r0, r0 + Vector((q * 0.45, 0.62, -0.42)).normalized() * 0.42, 0.062, normal=(q, 0.4, 1), cup=0.15, sharp=0.8)
        f.data.materials.append(fm)
        tl.append(f)
    if candy.on() and not rg.hero():
        tl += candy.down(rg, "TailDown", list(tl), plume(41, len(tl)), own=True)
    rg.joint("Tail", (0, 0.46, 0.34), tl, "body", "x", 7.0)

    # ---------------------------------------------------------------- daisy, leaves, twig circlet, felt button
    SF = rg.surf(head)
    fm_ = K.frame(fl_at + fl_n * 0.105, (fl_n * 0.55 + Vector((-0.05, -1, 0.10))).normalized(), roll=0.2)
    J = rg.place(K.put(_daisy(0.190), fm_), at=(764, 314, 242))
    lf = []
    lg = K.mat("LumLeaf", "#7FB04A", rough=0.5, sss=0.25)
    for i, (dx, dz, L, w) in enumerate(((-0.15, -0.13, .13, .036), (-0.21, -0.12, .11, .032), (-0.24, -0.19, .10, .026))):
        a = fm_ @ Vector((dx * 0.45, 0.035, dz * 0.45))
        o = U.leaf(f"LumLeafB{i}", a, fm_ @ Vector((dx * 1.35, 0.045, dz * 1.35)), w, cup=0.3)
        o.data.materials.append(lg)
        lf.append(o)
    J += rg.place(lf, at=(632, 432, 135))
    twig = K.mat("LumTwig", "#8A6234", rough=0.6)
    for k in range(1):
        pts = []
        for i in range(26):
            u = i / 25
            a = math.radians(242 + 34 * u)
            q, n = SF.nearest(rg.H + Vector((math.cos(a) * 0.50, math.sin(a) * 0.44, 0.285 + 0.035 * math.sin(3 * u * math.pi + k * 1.7))))
            pts.append(q + n * (0.062 + 0.010 * math.sin(17 * u + 2.5 * k)))
        J.append(K.tube(f"LumTwig{k}", pts, 0.0038, twig))
    for i in range(0):
        a = math.radians(214 + 13.5 * i)
        q, n = SF.nearest(rg.H + Vector((math.cos(a) * 0.50, math.sin(a) * 0.44, 0.30)))
        d = Vector((math.sin(5 * i), 0, 0.6 + 0.4 * math.cos(3 * i))).normalized()
        o = U.leaf(f"LumTl{i}", q + n * 0.065, q + n * 0.085 + d * 0.052, 0.014, normal=n, nu=5, nv=10, cup=0.3)
        o.data.materials.append(lg)
        J.append(o)
    rg.add("head", J)
    rg.relief("daisy", "head", [o for o in J if not o.name.startswith("LumTwig")], lift=0.02, bulge=0.06)
    bt = U.ellipsoid("LumButton", K.pin(arms[-1], SHOT, (-0.02, -0.02, 0.98), 431, 612, 0.075)[0], (0.046, 0.034, 0.050), seg=30, rings=20)
    bt.data.materials.append(U.velvet("LumButtonM", "#D8A03A", grain=0.4, sss=0.3))
    rg.add("body", rg.place(bt, K.fuzz(rg, [bt], U.cols("#C08A2C", "#F3CC74"), length=0.016), at=(690, 980, 74)))

    rg.relief("button", "body", bt, lift=0.05, bulge=0.05)
    if props:
        pr = K.put(_pearl(0.205), Matrix.Translation(orb))
        for o in [o for o in pr if rg.fit and o.name[:8] in ("LumOrbH-", "LumOrbH0")]:       # light spots come from the picture
            pr.remove(o)
            bpy.data.objects.remove(o)
        rg.place(pr, at=(990, 1101, 292))
        rg.decal(pr[0], facing=(-0.1, 0.1), tol=0.3)
        rg.relief("pearl", "Orb", [o for o in pr if o.type == "MESH"], lift=0.0, bulge=0.20, depth=0.80, group=U.RIM_GROUP)
        rg.joint("Orb", tuple(orb), pr, "body", "y", 2.0)
    return rg.finish((0, -0.05, 0.92), center=(-0.02, -0.02, 0.98))


def idle(A, ph, i):
    """Looks slowly from side to side like an owl, then hugs the pearl and lets it glow."""
    s = math.sin(ph)
    A.rot("head", x=2 * math.cos(2 * ph), y=5 * math.sin(ph + 0.6), z=17 * math.tanh(1.7 * s) / math.tanh(1.7))
    hug = max(0.0, math.cos(ph)) ** 2
    A.move("Orb", y=0.018 * hug, z=0.020 * hug)
    for k in (-1, 1):
        A.rot(f"Wing{k}", y=-k * 3.5 * hug)
        A.rot(f"Ear{k}", y=k * 4 * math.sin(ph + 0.9 * k))
    A.glow("LumOrb", 0.65 + 0.75 * hug)
    A.blink(i in (7, 8))
