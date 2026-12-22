"""MISTY - built directly from LUMI creature reference #6 (violet-to-blue
frizzy egg holding a glowing water drop).

An upright egg of frizzy, slightly spiky fur that fades from lavender-purple
on the crown to periwinkle blue at the bottom; a pale velvety face; small
glossy navy eyes; a thin little smile; short furry pale arms curled in front
of the belly cradling a glowing cyan water drop; two stubby blue legs.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector

from ... import face as F
from ... import fur, geo
from ... import materials as M
from ... import palette as P
from .. import base as B

COL = dict(
    top=("#8A66D4", "#B79CEE"), upper=("#9A86DC", "#C9BDF4"), mid=("#7287D8", "#A5B6EE"),
    low=("#4C6AC6", "#7C96DE"), face=("#D6CEF2", "#F1EDFC"), skin="#C4B8EA",
    arm=("#B9AEEA", "#DCD5F8"), leg=("#5876CC", "#86A0E4"), fly_tip="#6C6A9E",
    blush="#E2A9E0", iris="#10163A", iris_light="#25336C", ring="#0E1334", pupil="#0E1334",
    drop_core="#F2FFFF", drop_edge="#5FD2F2", glow="#8FE6FF",
)

CENTER = Vector((0, 0, 1.2))
HEADC = Vector((0, 0, 1.42))

FACE = dict(
    eye_sep=0.3, eye_y=0.0, eye_r=0.118, eye_sx=0.96, eye_sy=1.04, eye_depth=0.6,
    eye_embed=0.22, eye_toe=0.15, pupil_r=0.0, iris_r=0.9,
    highlights=((0.28, 0.34, 0.15), (-0.3, -0.4, 0.05)),
    nose=False, mouth_y=-0.17, mouth_w=0.11, brows=False,
    cheek_x=0.42, cheek_y=-0.08, cheek_r=0.1,
    plate_a=0.5, plate_b=0.4, plate_cy=-0.08, plate_edge=0.6, plate_soft=0.7,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], pupil=COL["pupil"],
    skin=COL["skin"], line_w=0.0085,
)

# hold: rotation (deg, about X) of the arms+drop rig; negative lifts the drop
POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), sq=(1, 1, 1), hold=0, glow=1.0),
    "happy": dict(h=0.32, tilt=(0, 0, 0), sq=(0.95, 0.95, 1.06), hold=-38, glow=1.5),
    "sleep": dict(h=0.0, tilt=(6, 12, 0), sq=(1.04, 1.04, 0.94), hold=8, glow=0.45),
    "interact": dict(h=0.04, tilt=(-5, -8, 8), sq=(1, 1, 1), hold=-22, glow=1.25),
}
EXPR_DEFAULT = {"idle": "misty_smile", "happy": "misty_joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("misty_smile", dict(eyes="open", mouth="smile", brows="none", blush=0.35))
F.EXPRESSIONS.setdefault("misty_joy", dict(eyes="happy", mouth="open", brows="none", blush=0.7))

SHOULDER = 0.5, -0.4, 0.9
HAND = 0.13, -0.94, 0.66
DROP = Vector((0, -1.06, 0.84))


def body_blob():
    b = geo.Blob("MistyBody", resolution=0.03)
    b.ellipsoid(tuple(CENTER), 0.95, (0.88, 0.82, 1.08))
    b.ellipsoid((0, 0.0, 0.72), 0.8, (1.02, 0.92, 0.7))          # settled bottom
    return b.bake(smooth=8)


def drop_mesh(name, size):
    """Classic teardrop: round bottom, soft point on top."""
    ob = geo.uv_sphere(name, r=1.0, seg=40, rings=24)
    me = ob.data
    co = np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    t = np.arccos(np.clip(co[:, 2], -1, 1))             # 0 at the top
    phi = np.arctan2(co[:, 1], co[:, 0])
    rho = np.sin(t) * np.sin(t / 2) ** 0.85
    new = np.c_[rho * np.cos(phi), rho * np.sin(phi), np.cos(t)] * size
    me.vertices.foreach_set("co", new.ravel())
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    return ob


def seg_dist(p, a, b):
    a, b = np.array(a), np.array(b)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - (a[None] + t[:, None] * ab[None]), axis=1)


def build(pose="idle", expr=None, seed=81, hair_scale=1.0, props=False):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Misty", (0, 0, 0))
    bd = B.Build("misty", root)

    body = body_blob()
    bd.meshes.append(body)
    surf = geo.Surface(body)
    spec = F.FaceSpec(head_center=tuple(HEADC), direction=(0, -1, 0.04), name="misty", **FACE)
    face = F.Face(spec, surf).build(expr)
    bd.face = face
    B.paint_skin(body, face, COL["skin"], COL["face"][0], COL["blush"], blush=face.blush * 0.5)
    body.data.materials.append(M.skin("MistySkin", COL["skin"], attr="skin_col"))

    grad = B.gradient_z([(0.25, *COL["low"]), (0.85, *COL["mid"]), (1.45, *COL["upper"]),
                         (2.1, *COL["top"])], var=0.06)
    colors = B.face_colors(face, grad, COL["face"][0], COL["face"][1], blush_hex=COL["blush"],
                           blush=face.blush)
    density, _ = B.groom_masks(face)

    # keep the belly fur short where the arms and the drop sit
    sh_l, sh_r = (-SHOULDER[0], *SHOULDER[1:]), SHOULDER
    hd_l, hd_r = (-HAND[0], *HAND[1:]), HAND

    def arm_clear(p):
        d = np.minimum(seg_dist(p, sh_l, hd_l), seg_dist(p, sh_r, hd_r))
        d = np.minimum(d, np.linalg.norm(p - np.array(DROP)[None], axis=1) - 0.05)
        return fur.smoothstep(0.12, 0.42, d)

    def len_fn(p, n):
        k = 0.3 + 0.7 * fur.smoothstep(0.0, 0.75, face.plate(p))
        return k * face.short_mask(p) * (0.35 + 0.65 * arm_clear(p))

    def comb(p, n):
        c = np.array([0.0, -0.05, 1.25])
        v = p - c[None]
        low = np.clip((1.15 - p[:, 2]) / 0.8, 0, 1)
        v[:, 2] -= (0.1 + 0.3 * low) * np.linalg.norm(v, axis=1)
        return v

    def lift_fn(p, n):
        return 0.45 + 0.45 * fur.smoothstep(0.0, 0.9, face.plate(p))

    mat = fur.fur_material("MistyFur", sheen=0.5, roughness=0.32, coat=0.15, ambient=0.1,
                           tip_power=1.1)
    under = fur.Groom(count=int(130000 * hair_scale), length=0.15, length_var=0.35, lift=0.7,
                      bend=0.35, comb=comb, frizz=0.16, curl_amp=0.02, clump=0.3, clump_size=0.05,
                      clump2=0.0, radius_root=0.0034, radius_tip=0.0003, density=density,
                      length_fn=len_fn, lift_fn=lift_fn, color_fn=colors, seed=seed)
    over = fur.Groom(count=int(38000 * hair_scale), length=0.27, length_var=0.45, lift=0.8,
                     bend=0.45, comb=comb, gravity=0.01, frizz=0.1, curl_amp=0.02, clump=0.75,
                     clump_size=0.08, clump_shape=1.15, clump2=0.35, clump2_size=0.035,
                     radius_root=0.0065, density=lambda p, n: density(p, n) * face.plate(p),
                     length_fn=len_fn, lift_fn=lift_fn, color_fn=colors, seed=seed + 1)
    tip = np.array(P.lin3(COL["fly_tip"]))

    def fly_cols(pos, nrm, rng):
        r, t = colors(pos, nrm, rng)
        return r, t * 0.45 + tip[None] * 0.55

    fly = fur.Groom(count=int(7000 * hair_scale), length=0.34, length_var=0.5, lift=0.95,
                    bend=0.25, comb=comb, frizz=0.1, clump=0.4, clump_size=0.03, clump2=0.0,
                    radius_root=0.0024, radius_tip=0.0002,
                    density=lambda p, n: density(p, n) * face.plate(p) ** 2,
                    length_fn=len_fn, color_fn=fly_cols, seed=seed + 2)
    bd.hair += [fur.grow(body, under, "MistyUnder", mat), fur.grow(body, over, "MistyOver", mat),
                fur.grow(body, fly, "MistyFly", mat)]

    # ---- stubby blue legs ----
    legs = []
    for side in (-1, 1):
        lb = geo.Blob(f"MistyLeg{side}", resolution=0.02)
        lb.ellipsoid((side * 0.32, -0.12, 0.2), 0.24, (0.95, 1.05, 1.0))
        lb.ellipsoid((side * 0.32, -0.18, 0.11), 0.21, (1.0, 1.1, 0.62))
        leg = lb.bake(smooth=6)
        leg.data.materials.append(M.skin("MistyLegSkin", COL["leg"][0]))
        gl = fur.Groom(count=int(9000 * hair_scale), length=0.07, length_var=0.35, lift=0.6,
                       bend=0.4, comb=lambda p, n: np.c_[np.zeros(len(p)), -0.2 * np.ones(len(p)), -np.ones(len(p))],
                       frizz=0.14, clump=0.35, clump_size=0.03, clump2=0.0, radius_root=0.0032,
                       density=lambda p, n: np.clip(-n[:, 2] * 3 + 2.2, 0, 1),
                       color_fn=fur.solid(*COL["leg"], var=0.05), seed=seed + 3 + side)
        lf = fur.grow(leg, gl, f"MistyLegFur{side}", mat)
        legs.append(leg)
        bd.hair.append(lf)
    bd.meshes += legs

    # ---- arms cradling the drop ----
    arm_skin = M.skin("MistyArmSkin", COL["arm"][0])
    arm_objs = []
    for side in (-1, 1):
        a = (side * SHOULDER[0], SHOULDER[1], SHOULDER[2])
        h = (side * HAND[0], HAND[1], HAND[2])
        arm = B.capsule_limb(f"MistyArm{side}", a, h, 0.14, 0.13, COL["arm"][0], mat=arm_skin)
        ga = fur.Groom(count=int(14000 * hair_scale), length=0.045, length_var=0.35, lift=0.55,
                       bend=0.5, comb=lambda p, n, a=np.array(a): p - a[None], frizz=0.1,
                       clump=0.35, clump_size=0.03, clump2=0.0, radius_root=0.0032,
                       color_fn=fur.solid(*COL["arm"], var=0.04), seed=seed + 6 + side)
        af = fur.grow(arm, ga, f"MistyArmFur{side}", mat)
        bd.meshes.append(arm)
        bd.hair.append(af)
        arm_objs += [arm, af]

    # ---- glowing water drop + light + motes ----
    gk = pz["glow"]
    drop = drop_mesh("MistyDrop", 0.135)
    drop.location = DROP
    drop.data.materials.append(M.water_drop(f"MistyDropMat{gk:.2f}", COL["drop_core"],
                                            COL["drop_edge"], strength=4.0 * gk))
    ld = bpy.data.lights.new("MistyDropLight", "POINT")
    ld.energy = 26.0 * gk
    ld.color = P.lin3(COL["glow"])
    ld.shadow_soft_size = 0.06
    lo = bpy.data.objects.new("MistyDropLight", ld)
    lo.location = DROP + Vector((0, -0.05, 0))
    geo.link(lo)
    motes = []
    for i, off in enumerate(((-0.2, -0.05, 0.12), (0.19, -0.04, 0.2), (-0.15, -0.08, -0.14),
                             (0.16, -0.06, -0.1))):
        motes.append(B.glow_orb(f"MistyMote{i}", tuple(DROP + Vector(off)), 0.012 + 0.004 * (i % 2),
                                "#CFF6FF", strength=4.0 * gk))
    bd.extra += [drop] + motes

    if props:      # floating dust specks around the body (key-art only)
        rng = np.random.default_rng(seed)
        for i in range(16):
            a = rng.uniform(0, 2 * math.pi)
            z = rng.uniform(0.3, 2.1)
            rr = rng.uniform(1.15, 1.45)
            bd.extra.append(B.glow_orb(f"MistySpeck{i}", (math.cos(a) * rr, math.sin(a) * rr * 0.5 - 0.2, z),
                                       rng.uniform(0.008, 0.016), "#B8C4E8", strength=1.2))

    # ---- rig & pose ----
    piv = B.pivot("MistyPivot", (0, 0, 0.35), root)
    hold = B.pivot("MistyHold", (0, SHOULDER[1], SHOULDER[2]), piv)
    B.attach([body] + face.objs + [h for h in bd.hair if h.name in ("MistyUnder", "MistyOver", "MistyFly")], piv)
    B.attach(arm_objs + [drop, lo] + motes, hold)
    B.attach([o for o in bd.extra if o.name.startswith("MistySpeck")], root)
    B.attach(legs + [h for h in bd.hair if h.name.startswith("MistyLegFur")], root)
    B.update()
    hold.rotation_euler = (math.radians(pz["hold"]), 0, 0)
    piv.rotation_euler = [math.radians(a) for a in pz["tilt"]]
    piv.scale = pz["sq"]
    root.location.z = pz["h"]
    bd.parts = {"body": piv, "hold": hold}
    bd.center = Vector((0, 0, 1.1 + pz["h"]))
    bd.pose = pose
    return bd
