"""LUNA - rebuilt 1:1 from LUMI creature reference #3 (violet fuzz ball).

Measured on the reference: a round ball turned about 20 degrees; a smooth
periwinkle velvet face (no long fur) under a hood of pink-lavender fur that
breaks into small star-shaped tufts with glowing tips; the chin turns into
short violet fuzz combed downwards; navy eyes with a blue crescent of light at
the bottom; two tiny nostrils; a wide flat "w" mouth; round hot-pink cheeks;
two egg-shaped velvet arms at about 70 degrees; one small tuft low at the back.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

from ... import face as F
from ... import fur, geo
from ... import palette as P
from ... import ultra as U
from .. import base as B

COL = dict(
    in_root="#9A52D8", in_tip="#EDBFF8",        # hood next to the face
    out_root="#C77FE2", out_tip="#FFE9F9",      # hood towards the outline
    low_root="#5E49CC", low_tip="#BFAEFA", low_out="#F6CDF4",
    face="#8FA1F6", face_edge="#6A52D4", arm="#AB8CF0",
    blush="#F0168C", iris="#070B38", iris_light="#3560FF", ring="#04061C", pupil="#02030F",
)

R = Vector((0.765, 0.75, 0.835))
CENTER = Vector((0, 0, 0.94))

FACE = dict(
    eye_sep=0.345, eye_y=0.075, eye_r=0.130, eye_sx=0.92, eye_sy=1.03, eye_depth=0.5,
    eye_embed=0.42, eye_toe=0.85, pupil_r=0.40, iris_r=0.80, eye_tilt=0.0,
    highlights=((-0.22, 0.50, 0.25, 1.1), (0.52, 0.10, 0.10, 1.3)),
    nose=False, mouth_y=-0.215, mouth_w=0.195, brows=False,
    cheek_x=0.50, cheek_y=-0.215, cheek_r=0.135,
    plate_a=0.76, plate_b=0.50, plate_cy=-0.075, plate_edge=0.78, plate_soft=0.34,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], pupil=COL["pupil"],
    skin=COL["face"], line_w=0.0082,
)

POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), sq=(1, 1, 1), arms=(0, 0)),
    "happy": dict(h=0.35, tilt=(0, 0, 0), sq=(0.99, 0.99, 1.02), arms=(48, 48)),
    "sleep": dict(h=0.0, tilt=(8, 12, 0), sq=(1.05, 1.05, 0.91), arms=(-18, -18)),
    "interact": dict(h=0.05, tilt=(-6, -9, 10), sq=(1, 1, 1), arms=(0, 62)),
}
EXPR_DEFAULT = {"idle": "luna_smile", "happy": "luna_joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("luna_smile", dict(eyes="open", mouth="wflat", brows="none", blush=1.0))
F.EXPRESSIONS.setdefault("luna_joy", dict(eyes="happy", mouth="open", brows="none", blush=1.0))

LIGHT = dict(key=290, fill=150, rim=1300, top=520, world=0.46, key_col="#EAF0FF", fill_col="#BFD6FF",
             rim_l="#FFDDF3", rim_r="#FFDDF3", top_col="#FFE2F6", sky="#D3E2FF", ground="#B9C4FF")


def body_mesh():
    b = geo.uv_sphere("LunaBody", r=1.0, seg=128, rings=64)
    for v in b.data.vertices:
        c = v.co
        # faint muzzle: a soft bump between nose and mouth
        m = math.exp(-((c.x / 0.22) ** 2 + ((c.z + 0.02) / 0.16) ** 2)) if c.y < 0 else 0.0
        k = 1 + 0.030 * m
        f = 1 + 0.07 * max(0.0, -c.z) * (1 - abs(c.z))          # fuller belly
        v.co = (c.x * R.x * k * f, c.y * R.y * k * f, c.z * R.z * k * (0.97 if c.z < 0 else 1))
    b.location = CENTER
    geo.apply_transform(b)
    return b


def build(pose="idle", expr=None, seed=41, hair_scale=1.0):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Luna", (0, 0, 0))
    bd = B.Build("luna", root)

    body = body_mesh()
    bd.meshes.append(body)
    surf = geo.Surface(body)
    spec = F.FaceSpec(head_center=tuple(CENTER), direction=(0, -1, 0.05), name="luna", **FACE)
    face = U.Face2(spec, surf, nostrils=(0.066, -0.098, 0.009), hi_tint="#BFEFFF", fibre=0.25,
                   iris_glow=0.55).build(expr)
    bd.face = face

    # ---- skin: periwinkle face, violet towards the edge, hot-pink cheeks ----
    lin = lambda h: np.array(P.lin3(h))
    co, _, _ = geo.mesh_arrays(body)
    k = face.plate(co)[:, None]
    x, y, _z = face.plate_coords(co)
    shade = np.maximum(fur.smoothstep(0.02, 0.30, y), fur.smoothstep(-0.30, -0.62, y) * 0.8)[:, None]
    col = (lin(COL["face"]) * (1 - shade) + lin(COL["face_edge"]) * shade) * (1 - k) + lin(COL["low_root"]) * k
    ck = np.clip(cheeks(face, co) * (0.75 + 0.25 * min(face.blush, 1.6)), 0, 1)[:, None]
    col = col * (1 - ck) + lin(COL["blush"]) * ck
    a = body.data.color_attributes.new("skin_col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.c_[col, np.ones(len(col))].astype(np.float32).ravel())
    body.data.materials.append(U.velvet("LunaSkin", COL["face"], attr="skin_col", grain=0.7, sheen=0.35,
                                        sheen_tint="#BFD0FF"))

    # ---- fur fields ----
    C = np.array(CENTER)
    fdir = np.array(face.frame.n)

    def fields(p, n):
        fx, fy, fz = face.plate_coords(p)
        plate = face.plate(p)
        q = (p - C) / np.array(R)
        # 1 = hood (top, sides, back), 0 = chin and belly
        hood = fur.smoothstep(-0.50, -0.05, q[:, 2] + 0.55 * np.clip(q[:, 1], -0.1, 1)
                              + 0.45 * np.clip(np.abs(q[:, 0]) - 0.62, 0, 1))
        outer = fur.smoothstep(0.62, -0.05, q @ fdir - 0.22 * np.clip(q[:, 2], 0, 1))
        return fx, fy, plate, hood, outer

    def colors(p, n, rng, light=0.0):
        fx, fy, plate, hood, outer = fields(p, n)
        h, o = hood[:, None], outer[:, None]
        mix = lambda a, b, w: lin(a) * (1 - w) + lin(b) * w
        root = mix(COL["low_root"], COL["in_root"], h) * (1 - o * h) + lin(COL["out_root"]) * o * h
        tip = (mix(COL["low_tip"], COL["low_out"], o * 0.8) * (1 - h)
               + mix(COL["in_tip"], COL["out_tip"], o) * h)
        # undercoat stays deep violet, the tufts above it carry the pale tips
        dark = lin("#B070E6")
        tip = tip * (1 - 0.70 * h * (1 - o) * (1 - light)) + dark * 0.70 * h * (1 - o) * (1 - light)
        tip = tip * (1 - 0.55 * light * h * (1 - o)) + lin("#F6DDFC") * 0.55 * light * h * (1 - o)
        tip = tip * (1 - 0.35 * light * (1 - h)) + lin("#D9CCFF") * 0.35 * light * (1 - h)
        # the chin grows out of the face without a visible border
        near = ((1 - fur.smoothstep(-0.28, -0.60, fy)) * (1 - hood) * (np.abs(fx) < 0.75))[:, None]
        root = root * (1 - near) + lin("#7672E4") * near
        tip = tip * (1 - near * 0.8) + lin("#96A4F6") * near * 0.8
        cc = np.clip(cheeks(face, p) * (1 - hood * fur.smoothstep(0.1, 0.5, plate)), 0, 1)[:, None]
        root = root * (1 - cc) + lin(COL["blush"]) * cc
        tip = tip * (1 - cc) + lin("#F657AE") * cc
        j = 1 + rng.normal(0, 0.07, (len(p), 1))
        return np.clip(root * j, 0, 1), np.clip(tip * (1 + (j - 1) * 0.5), 0, 1)

    clear = face.clear_mask

    def flow(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        q = p - C
        # hood: away from the face, sweeping down on the sides; belly: straight down
        away = q - (q @ fdir)[:, None] * fdir
        away = away / (np.linalg.norm(away, axis=1, keepdims=True) + 1e-9)
        sweep = np.c_[q[:, 0] * 0.6, np.full(len(p), 0.25), -np.ones(len(p))]
        w = fur.smoothstep(0.30, -0.25, q[:, 2])[:, None]
        fringe = ((1 - fur.smoothstep(0.35, 1.0, plate)) * hood)[:, None]
        fwd = np.c_[q[:, 0] * 1.4, np.full(len(p), -0.3), -np.ones(len(p))]
        up = away * (1 - w) + sweep * w
        back = fur.smoothstep(0.45, 0.85, -(q / np.linalg.norm(q, axis=1, keepdims=True)) @ fdir)[:, None]
        up = up * (1 - back) + np.c_[q[:, 0] * 0.8, np.zeros(len(p)), -np.ones(len(p))] * back
        # side parting: where the coat turns over, it sweeps to one side
        turn = 4 * fringe * (1 - fringe)
        up = up + np.array([[1.1, 0, 0.0]]) * turn
        under_ = np.clip(-n[:, 2] * 2.2 - 0.9, 0, 1)            # below: fan outwards, not to a point
        down = np.c_[q[:, 0] * (0.25 + 3 * under_), q[:, 1] * 3 * under_, -np.ones(len(p))]
        h = hood[:, None]
        return (up * (1 - fringe) + fwd * fringe) * h + down * (1 - h)

    burst = U.bursts(flow, 0.78, 0.30, 1.5, seed + 3)

    def comb(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        k = (hood * (1 - 0.45 * outer) * fur.smoothstep(-0.15, 0.15, p[:, 2] - C[2]))[:, None]
        f = flow(p, n)
        f = f / (np.linalg.norm(f, axis=1, keepdims=True) + 1e-9)
        return burst(p, n) * k + f * (1 - k)

    def dens(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        return clear(p) * (fur.smoothstep(0.02, 0.35, plate) * hood + fur.smoothstep(-0.26, -0.50, fy) * (1 - hood)
                           + (1 - hood) * (np.abs(fx) > 0.7)).clip(0, 1)

    def dens_tuft(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        return clear(p) * (hood * fur.smoothstep(0.08, 0.4, plate) + (1 - hood) * fur.smoothstep(-0.24, -0.50, fy))

    def length(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        chin = 0.20 + 0.70 * fur.smoothstep(-0.26, -0.70, fy)
        chin = np.maximum(chin, 0.8 * outer)
        return ((0.45 + 0.55 * fur.smoothstep(0.1, 0.9, plate)) * hood + chin * (1 - hood)) * face.short_mask(p)

    def lift(p, n):
        fx, fy, plate, hood, outer = fields(p, n)
        f = 1 - fur.smoothstep(0.35, 1.0, plate)
        part = 0.45 * 4 * f * (1 - f)                     # stand up where the flow turns over
        return (0.16 + 0.42 * outer) * (1 - hood) + hood * (1 - part) * part + hood * (1 - part) * (0.42 + 0.38 * fur.smoothstep(0.0, 0.7, outer))

    mat = fur.fur_material("LunaFur", sheen=0.5, roughness=0.36, radial=0.8, coat=0.05, ambient=0.10,
                           tip_power=1.0)
    fly_mat = fur.fur_material("LunaFly", sheen=0.25, roughness=0.3, coat=0.0, ambient=0.08,
                               tip_power=0.7, tip_alpha=0.6)
    under = fur.Groom(count=int(240000 * hair_scale), length=0.105, length_var=0.35, lift_fn=lift, bend=0.5,
                      comb=flow, frizz=0.07, curl_amp=0.01, clump=0.25, clump_size=0.03, clump2=0.0,
                      radius_root=0.0023, radius_tip=0.0003, density=dens, length_fn=length,
                      color_fn=colors, seed=seed)
    tuft = U.tufts(body, "LunaTufts", mat, count=int(2100 * max(hair_scale, 0.1)), strands=max(6, int(80 * hair_scale)),
                   length=0.205, spread=0.022, comb=comb, color_fn=lambda p, n, g: colors(p, n, g, 1.0), density=dens_tuft, length_fn=length,
                   lift_fn=lift, bend=0.42, radius=0.0021, tip_gather=0.80, jitter=0.13, splay=0.12, seed=seed + 1)
    # peach-fuzz so that the bare face is velvet, never plastic
    peach = fur.Groom(count=int(60000 * hair_scale), length=0.014, length_var=0.4, segments=4, lift=0.55,
                      bend=0.3, comb=lambda p, n: np.c_[p[:, 0], np.zeros(len(p)), -np.ones(len(p)) * 0.6],
                      frizz=0.2, clump=0.0, clump2=0.0, radius_root=0.0011, radius_tip=0.0003,
                      density=lambda p, n: clear(p) * (1 - fur.smoothstep(0.0, 0.5, face.plate(p))),
                      color_fn=lambda p, n, rng: peach_cols(face, p, rng, lin), seed=seed + 5)
    bd.hair += [fur.grow(body, under, "LunaUnder", mat), tuft,
                fur.grow(body, peach, "LunaPeach", mat),
                U.flyaways(body, "LunaFly", int(4500 * hair_scale), 0.185, colors, density=dens, length_fn=length,
                           comb=comb, seed=seed + 7, material=fly_mat)]

    # tiny glints of light caught on the hood tips
    rg = np.random.default_rng(seed + 11)
    gl = []
    while len(gl) < 46 and hair_scale > 0.05:
        d = rg.normal(size=3); d /= np.linalg.norm(d)
        if d[2] < 0.15 or d[1] < -0.72:
            continue
        gl.append(B.glow_orb(f"LunaGlint{len(gl)}", tuple(CENTER + Vector(d * (np.array(R) + rg.uniform(0.10, 0.17)))),
                             rg.uniform(0.0035, 0.0065), "#FFF3FF", strength=2.2))
    glints = gl

    # ---- the small tuft low at the back ----
    ang = math.radians(118)
    base = CENTER + Vector((math.sin(ang) * 0.70, -math.cos(ang) * 0.66, -0.38))
    out_d = Vector((math.sin(ang), -math.cos(ang), 0))
    for i, (dz, ln, sp) in enumerate(((0.05, 0.36, 0.0), (-0.03, 0.31, 0.10), (-0.08, 0.25, -0.08))):
        side = Vector((-out_d.y, out_d.x, 0)) * sp
        pts = [base + Vector((0, 0, dz)), base + out_d * ln * 0.45 + side + Vector((0, 0, dz * 1.2 - 0.01)),
               base + out_d * ln + side * 1.6 + Vector((0, 0, dz * 1.5 + 0.035))]
        bd.hair.append(fur.lock(f"LunaTuft{i}", pts, int(1500 * max(hair_scale, 0.1)), 0.075, mat,
                                COL["out_root"], COL["out_tip"], radius_root=0.003, taper=0.8, tip_spread=0.35,
                                frizz=0.03, seed=17 + i))

    # ---- egg-shaped velvet arms ----
    arm_mat = U.velvet("LunaArm", COL["arm"], grain=0.8, scale=120, sheen=0.9, sheen_tint="#F6D9FF", bump=0.004)
    arms = {}
    for side in (-1, 1):
        an = math.radians(76)
        d = Vector((side * math.sin(an), -math.cos(an), 0))
        sh = CENTER + d * 0.70 + Vector((0, 0, -0.36))
        arm = geo.uv_sphere(f"LunaArm{side}", r=1.0, seg=48, rings=24)
        for v in arm.data.vertices:            # egg: fuller at the shoulder
            t = v.co.x
            f = 1.0 - 0.16 * t
            v.co = (t * 0.215, v.co.y * 0.135 * f, v.co.z * 0.145 * f)
        ax = (d * 0.93 + Vector((0, 0, -0.36))).normalized()
        zz = Vector((0, 0, 1)); zz = (zz - ax * zz.dot(ax)).normalized()
        yy = zz.cross(ax)
        rot = Matrix((ax, yy, zz)).transposed().to_4x4()
        arm.matrix_world = Matrix.Translation(sh + ax * 0.17) @ rot
        arm.data.materials.append(arm_mat)
        piv = B.pivot(f"LunaArmPivot{side}", tuple(sh))
        B.attach([arm], piv)
        arms[side] = piv
        bd.meshes.append(arm)

    piv = B.pivot("LunaPivot", (0, 0, 0.4), root)
    B.attach([body] + bd.hair + face.objs + glints, piv)
    for side, r in zip((-1, 1), pz["arms"]):
        B.parent_keep(arms[side], piv)
        arms[side].rotation_euler = (0, math.radians(-side * r), 0)
    piv.rotation_euler = [math.radians(a) for a in pz["tilt"]]
    piv.scale = pz["sq"]
    root.location.z = pz["h"]
    bd.parts = {"body": piv}
    bd.soft = [(arms[-1], "y", 9.0), (arms[1], "y", -9.0)]      # follow the body late
    bd.center = Vector((0, 0, 0.94 + pz["h"]))
    bd.pose = pose
    return bd


def cheeks(face, p):
    """Round, soft-edged cheek discs (the reference has clear pink circles)."""
    s = face.s
    x, y, z = face.plate_coords(p)
    out = np.zeros(len(p))
    for side in (-1, 1):
        d = np.sqrt(((x - side * s.cheek_x) * 1.18) ** 2 + (y - s.cheek_y) ** 2)
        out = np.maximum(out, 1 - fur.smoothstep(s.cheek_r * 0.45, s.cheek_r * 1.38, d))
    return np.where(z > -0.5, out, 0.0)


def peach_cols(face, p, rng, lin):
    n = len(p)
    ck = np.clip(cheeks(face, p), 0, 1)[:, None]
    r = np.tile(lin(COL["face"]), (n, 1)) * (1 - ck) + lin(COL["blush"]) * ck
    t = np.tile(lin("#8FA3F4"), (n, 1)) * (1 - ck) + lin("#FF6FBC") * ck
    j = 1 + rng.normal(0, 0.12, (n, 1))
    return np.clip(r * j, 0, 1), np.clip(t * j, 0, 1)
