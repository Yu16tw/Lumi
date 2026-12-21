"""LUNA - built directly from LUMI creature reference #3 (violet fuzz ball).

A round ball of short, dense, velvety violet fuzz with a messier, spikier
crown; small glossy navy eyes; a wide little "w" mouth; big bright pink blush
circles; two smooth lilac fin-like arms.
"""
import math

import numpy as np
from mathutils import Vector

from .. import face as F
from .. import fur, geo
from .. import materials as M
from .. import palette as P
from . import base as B

COL = dict(
    top=("#8348D0", "#B98DEE"), mid=("#9264D8", "#C6A6F2"), low=("#7563D2", "#AE9DEC"),
    face=("#B596EC", "#DCCDFA"), skin="#A684E2", arm="#B193EA",
    blush="#F0559A", iris="#141E5E", iris_light="#2E46A6", ring="#121A45", pupil="#121A45",
)

CENTER = Vector((0, 0, 0.82))

FACE = dict(
    eye_sep=0.32, eye_y=0.04, eye_r=0.128, eye_sx=0.84, eye_sy=1.1, eye_depth=0.62,
    eye_embed=0.2, eye_toe=0.4, pupil_r=0.0, iris_r=0.93,
    highlights=((0.30, 0.36, 0.30), (-0.32, -0.42, 0.12)),
    nose=False, mouth_y=-0.17, mouth_w=0.115, brows=False,
    cheek_x=0.47, cheek_y=-0.12, cheek_r=0.12,
    plate_a=0.62, plate_b=0.48, plate_cy=-0.02, plate_edge=0.7, plate_soft=0.5,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], pupil=COL["pupil"],
    skin=COL["skin"], line_w=0.0095,
)

POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), sq=(1, 1, 1), arms=(20, 20)),
    "happy": dict(h=0.35, tilt=(0, 0, 0), sq=(0.95, 0.95, 1.07), arms=(70, 70)),
    "sleep": dict(h=0.0, tilt=(8, 14, 0), sq=(1.06, 1.06, 0.9), arms=(-10, -10)),
    "interact": dict(h=0.05, tilt=(-6, -10, 10), sq=(1, 1, 1), arms=(15, 85)),
}
EXPR_DEFAULT = {"idle": "luna_smile", "happy": "luna_joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("luna_smile", dict(eyes="open", mouth="cat", brows="none", blush=2.4))
F.EXPRESSIONS.setdefault("luna_joy", dict(eyes="happy", mouth="open", brows="none", blush=2.4))


def body_blob():
    b = geo.Blob("LunaBody", resolution=0.03)
    b.ellipsoid(tuple(CENTER), 1.28, (1.0, 0.95, 0.9))
    return b.bake(smooth=8)


def build(pose="idle", expr=None, seed=41, hair_scale=1.0):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Luna", (0, 0, 0))
    bd = B.Build("luna", root)

    body = body_blob()
    bd.meshes.append(body)
    surf = geo.Surface(body)
    spec = F.FaceSpec(head_center=tuple(CENTER), direction=(0, -1, 0.05), name="luna", **FACE)
    face = F.Face(spec, surf).build(expr)
    bd.face = face
    B.paint_skin(body, face, COL["skin"], COL["face"][0], COL["blush"], blush=face.blush * 0.6)
    body.data.materials.append(M.skin("LunaSkin", COL["skin"], attr="skin_col"))

    body_col = B.gradient_z([(0.2, *COL["low"]), (0.9, *COL["mid"]), (1.8, *COL["top"])])
    colors = B.face_colors(face, body_col, COL["face"][0], COL["face"][1], blush_hex=COL["blush"],
                           blush=face.blush)
    density, length = B.groom_masks(face)

    def len_fn(p, n):
        # velvet face, short body fuzz, longer messy crown
        crown = fur.smoothstep(1.25, 1.85, p[:, 2])
        k = 0.45 + 0.55 * fur.smoothstep(0.0, 0.8, face.plate(p))
        return k * (1.0 + 1.4 * crown)

    def comb(p, n):
        c = np.array([0.1, -0.2, 1.7])
        v = p - c[None]
        v[:, 2] -= 0.3 * np.linalg.norm(v, axis=1)
        return v

    mat = fur.fur_material("LunaFur", sheen=0.5, roughness=0.32, coat=0.2, ambient=0.06,
                           tip_power=1.1)
    fuzz = fur.Groom(count=int(170000 * hair_scale), length=0.11, length_var=0.35, lift=0.85,
                     bend=0.3, comb=comb, frizz=0.12, clump=0.25, clump_size=0.05, clump2=0.0,
                     radius_root=0.0032, radius_tip=0.0003, density=density,
                     length_fn=lambda p, n: face.short_mask(p) * len_fn(p, n), color_fn=colors,
                     seed=seed)
    spikes = fur.Groom(count=int(14000 * hair_scale), length=0.17, length_var=0.4, lift=0.9,
                       bend=0.35, comb=comb, frizz=0.05, clump=0.75, clump_size=0.08,
                       clump_shape=1.2, clump2=0.0, radius_root=0.006, density=lambda p, n: density(p, n) * face.plate(p),
                       length_fn=lambda p, n: len_fn(p, n), color_fn=colors, seed=seed + 1)
    bd.hair += [fur.grow(body, fuzz, "LunaFuzz", mat), fur.grow(body, spikes, "LunaSpikes", mat)]

    # smooth lilac fin arms
    arm_mat = M.principled("LunaArm", COL["arm"], rough=0.35, sss=0.4, sss_radius=(0.6, 0.4, 0.8),
                           coat=0.25, coat_rough=0.2, sheen=0.4)
    arms = {}
    for side, raise_deg in zip((-1, 1), pz["arms"]):
        sh = Vector((side * 0.74, -0.24, 0.6))
        arm = B.capsule_limb(f"LunaArm{side}", tuple(sh), (side * 0.96, -0.36, 0.5), 0.12, 0.12,
                             COL["arm"], mat=arm_mat)
        piv = B.pivot(f"LunaArmPivot{side}", tuple(sh))
        B.attach([arm], piv)
        arms[side] = (piv, raise_deg)
        bd.meshes.append(arm)

    piv = B.pivot("LunaPivot", (0, 0, 0.4), root)
    B.attach([body] + bd.hair + face.objs, piv)
    for side in (-1, 1):
        B.parent_keep(arms[side][0], piv)
    B.update()
    for side in (-1, 1):
        ap, r = arms[side]
        ap.rotation_euler = (0, math.radians(-side * r), 0)
    piv.rotation_euler = [math.radians(a) for a in pz["tilt"]]
    piv.scale = pz["sq"]
    root.location.z = pz["h"]
    bd.parts = {"body": piv}
    bd.center = Vector((0, 0, 0.82 + pz["h"]))
    bd.pose = pose
    return bd
