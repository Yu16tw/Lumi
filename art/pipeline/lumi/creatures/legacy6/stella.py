"""STELLA - built directly from LUMI creature reference #2 (winged sky puff).

Big round head: sky-blue crown fur with a curl on top, white fluffy cheeks,
smooth white face, huge teal eyes with lashes and glittering highlights,
tiny pink nose, small open smile, pink blush. Small white body with a ruff of
blue-lavender feather tufts on the chest, smooth white stubby arms and feet.
Large glowing translucent iridescent wings.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

from ... import face as F
from ... import fur, geo
from ... import materials as M
from ... import palette as P
from .. import base as B

COL = dict(
    white=("#E6EAF5", "#FFFFFF"), crown=("#5DB6E2", "#C4EDFA"), crown_deep="#3E9FD6",
    chest=("#93ABE6", "#DCE6FB"), face="#FFFFFF", skin="#F4F6FC", limb="#EEF1FA",
    ear_pink="#F6C4D6", blush="#F7AFC6", nose="#F2899F",
    iris="#2C9C98", iris_light="#8FE0CF", ring="#1F2A3A", brow="#3A3444",
)

HEAD = Vector((0, 0, 1.72))

FACE = dict(
    eye_sep=0.39, eye_y=-0.17, eye_r=0.225, eye_sx=1.0, eye_sy=1.04, eye_depth=0.5,
    eye_embed=0.3, eye_toe=0.3, pupil_r=0.5, iris_r=0.84,
    highlights=((-0.30, 0.32, 0.27), (0.34, -0.30, 0.11), (0.12, 0.44, 0.075), (-0.42, -0.1, 0.05)),
    lashes=True,
    nose_y=-0.36, nose_size=0.027, mouth_y=-0.47, mouth_w=0.07, mouth_h=0.95, teeth=False,
    brow_y=0.12, brow_len=0.15, cheek_x=0.55, cheek_y=-0.46, cheek_r=0.12,
    plate_a=0.8, plate_b=0.56, plate_cy=-0.25, plate_edge=0.78, plate_soft=0.4,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], skin=COL["face"],
    brow=COL["brow"], nose_col=COL["nose"], line_w=0.0105,
)

POSES = {
    # arms = raise angle (deg) of (left, right) arm; wings = open factor (1 open, 0 folded)
    "idle":     dict(h=0.0, head=(0, 0, 0), arms=(10, 10), wings=1.0, wlift=0, sq=(1, 1, 1)),
    "happy":    dict(h=0.45, head=(-6, 0, 0), arms=(125, 125), wings=1.0, wlift=14, sq=(0.97, 0.97, 1.04)),
    "sleep":    dict(h=0.0, head=(14, 10, 0), arms=(-4, -4), wings=0.35, wlift=-18, sq=(1.03, 1.03, 0.95)),
    "interact": dict(h=0.12, head=(-4, -12, 8), arms=(10, 140), wings=0.9, wlift=5, sq=(1, 1, 1)),
}
EXPR_DEFAULT = {"idle": "happy_open", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("happy_open", dict(eyes="open", mouth="open", brows="neutral", blush=0.9,
                                             sparkle=False))


def head_blob():
    b = geo.Blob("StellaHead", resolution=0.035)
    b.ellipsoid(tuple(HEAD), 1.02, (1.14, 1.0, 0.86))
    b.ellipsoid(tuple(HEAD + Vector((0, -0.3, -0.18))), 0.76, (1.08, 0.8, 0.8))   # face
    return b.bake(smooth=8)


def body_blob():
    b = geo.Blob("StellaBody", resolution=0.03)
    b.ellipsoid((0, 0.02, 0.66), 0.74, (1.12, 0.92, 0.95))
    b.ellipsoid((0, -0.05, 0.45), 0.66, (1.12, 0.95, 0.7))
    return b.bake(smooth=6)


def build(pose="idle", expr=None, seed=31, hair_scale=1.0):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Stella", (0, 0, 0))
    bd = B.Build("stella", root)

    head = head_blob()
    body = body_blob()
    bd.meshes += [head, body]
    hs = geo.Surface(head)

    spec = F.FaceSpec(head_center=tuple(HEAD), direction=(0, -1, -0.05), name="stella", **FACE)
    face = F.Face(spec, hs).build(expr)
    bd.face = face
    B.paint_skin(head, face, COL["white"][0], COL["face"], COL["blush"], blush=face.blush)
    head.data.materials.append(M.skin("StellaSkin", COL["face"], attr="skin_col"))
    body.data.materials.append(M.skin("StellaBodySkin", COL["skin"]))

    mat = fur.fur_material("StellaFur", sheen=0.6, roughness=0.3, coat=0.12, ambient=0.12,
                           tip_power=1.0)

    # ---- head fur: blue crown cap + white cheeks, pink near the hidden ears ----
    white_r, white_t = (np.array(P.lin3(c)) for c in COL["white"])
    crown_r, crown_t = (np.array(P.lin3(c)) for c in COL["crown"])
    deep = np.array(P.lin3(COL["crown_deep"]))
    pink = np.array(P.lin3(COL["ear_pink"]))
    ears = [HEAD + Vector((-0.72, -0.05, 0.42)), HEAD + Vector((0.72, -0.05, 0.42))]

    def head_cols(pos, nrm, rng):
        N = len(pos)
        z = pos[:, 2] - HEAD.z
        wav = 0.06 * np.sin(pos[:, 0] * 9.0) + 0.04 * np.sin(pos[:, 1] * 7.0)
        cap = fur.smoothstep(0.0, 0.16, z - 0.1 + wav)
        side = np.abs(pos[:, 0]) / 1.0
        cap = cap * (1 - fur.smoothstep(0.62, 0.95, side) * fur.smoothstep(0.4, 0.0, z))
        r = white_r[None] * (1 - cap[:, None]) + crown_r[None] * cap[:, None]
        t = white_t[None] * (1 - cap[:, None]) + crown_t[None] * cap[:, None]
        # deeper blue inside the crown swirl
        swirl = np.clip(1 - np.linalg.norm(pos - np.array(HEAD + Vector((0, -0.25, 0.75))), axis=1) / 0.45, 0, 1)
        r = r * (1 - swirl[:, None] * 0.6) + deep[None] * swirl[:, None] * 0.6
        for e in ears:
            k = np.clip(1 - np.linalg.norm(pos - np.array(e), axis=1) / 0.32, 0, 1) ** 1.5
            r = r * (1 - k[:, None]) + pink[None] * k[:, None]
            t = t * (1 - k[:, None] * 0.5) + pink[None] * k[:, None] * 0.5
        k = 1 + rng.normal(0, 0.04, (N, 1))
        return np.clip(r * k, 0, 1), np.clip(t, 0, 1)

    colors = B.face_colors(face, head_cols, "#FFFFFF", "#FFFFFF", blush=face.blush)
    crown_c = np.array(HEAD + Vector((0, -0.25, 0.75)))

    def head_comb(p, n):
        v = p - crown_c[None]
        z = p[:, 2] - HEAD.z
        low = np.clip(-z / 0.6, 0, 1)
        v[:, 2] -= low * 0.4 * np.linalg.norm(v, axis=1)
        v[:, 2] *= 0.6          # flare sideways: wide fluffy head
        return v

    density, length = B.groom_masks(face)

    def lift_fn(p, n):
        return 0.35 + 0.5 * fur.smoothstep(0.0, 0.9, face.plate(p))

    under = fur.Groom(count=int(80000 * hair_scale), length=0.15, length_var=0.3, lift=0.7,
                      bend=0.4, comb=head_comb, frizz=0.08, clump=0.25, clump_size=0.06, clump2=0.0,
                      radius_root=0.004, density=density, length_fn=length, lift_fn=lift_fn,
                      color_fn=colors, seed=seed)
    over = fur.Groom(count=int(46000 * hair_scale), length=0.36, length_var=0.4, lift=0.8,
                     bend=0.85, comb=head_comb, gravity=0.04, frizz=0.03, curl_amp=0.03,
                     clump=0.86, clump_size=0.17, clump_shape=1.15, clump2=0.4, clump2_size=0.06,
                     radius_root=0.009, density=density, length_fn=length, lift_fn=lift_fn,
                     color_fn=colors, seed=seed + 1)
    bd.hair += [fur.grow(head, under, "StellaHeadUnder", mat), fur.grow(head, over, "StellaHeadOver", mat)]

    # curl on the crown
    top, _ = hs.cast(HEAD + Vector((0, -0.1, 2.0)), (0, 0, -1))
    t0 = Vector(top)
    spine = [t0 + Vector(v) for v in ((0, 0, -0.05), (0.0, 0.0, 0.2), (0.03, 0.02, 0.42), (0.12, 0.03, 0.56),
                                      (0.25, 0.04, 0.58), (0.33, 0.04, 0.5), (0.31, 0.03, 0.41),
                                      (0.24, 0.02, 0.40))]
    bd.hair.append(fur.lock("StellaCurl", spine, 1800, 0.12, mat, "#9ED6EE", "#F2FBFF",
                            radius_root=0.006, taper=1.0, tip_spread=0.3, frizz=0.01, seed=9))

    # ---- body fur: white with a blue-lavender feather ruff on the chest ----
    chest_r, chest_t = (np.array(P.lin3(c)) for c in COL["chest"])

    def body_cols(pos, nrm, rng):
        N = len(pos)
        front = np.clip(-nrm[:, 1] * 1.4, 0, 1) * fur.smoothstep(0.85, 0.45, np.abs(pos[:, 0]) / 0.6)
        front = front * fur.smoothstep(0.28, 0.5, pos[:, 2])
        r = white_r[None] * (1 - front[:, None]) + chest_r[None] * front[:, None]
        t = white_t[None] * (1 - front[:, None]) + chest_t[None] * front[:, None]
        k = 1 + rng.normal(0, 0.05, (N, 1))
        return np.clip(r * k, 0, 1), np.clip(t, 0, 1)

    down = lambda p, n: np.tile(np.array([[0, 0, -1.0]]), (len(p), 1))
    ruff = fur.Groom(count=int(26000 * hair_scale), length=0.19, length_var=0.3, lift=0.38,
                     bend=0.6, comb=down, frizz=0.02, clump=0.95, clump_size=0.13, clump_shape=0.9,
                     clump2=0.3, clump2_size=0.04, radius_root=0.008, color_fn=body_cols,
                     density=lambda p, n: fur.smoothstep(0.12, 0.3, p[:, 2]), seed=seed + 3)
    fuzz = fur.Groom(count=int(30000 * hair_scale), length=0.08, length_var=0.3, lift=0.6,
                     comb=down, frizz=0.1, clump=0.2, clump2=0.0, radius_root=0.003,
                     color_fn=body_cols, seed=seed + 4)
    bd.hair += [fur.grow(body, ruff, "StellaRuff", mat), fur.grow(body, fuzz, "StellaFuzz", mat)]

    # ---- limbs ----
    limb_mat = M.paw("StellaLimb", COL["limb"])
    feet = []
    for side in (-1, 1):
        pw, _ = B.paw(f"StellaFoot{side}", 0.18, COL["limb"], beans=False, toes=3, length=1.1)
        B.place([pw], (side * 0.3, -0.32, 0.1), (0, 0, side * -10))
        leg = B.capsule_limb(f"StellaLeg{side}", (side * 0.27, -0.1, 0.36), (side * 0.29, -0.25, 0.14),
                             0.16, 0.15, COL["limb"], mat=limb_mat)
        feet += [pw, leg]
    bd.meshes += feet

    arms = {}
    for side, ang in zip((-1, 1), pz["arms"]):  # noqa
        sh = Vector((side * 0.52, -0.3, 0.86))
        arm = B.capsule_limb(f"StellaArm{side}", tuple(sh), (side * 0.40, -0.64, 0.6), 0.15, 0.16,
                             COL["limb"], mat=limb_mat)
        piv = B.pivot(f"StellaArmPivot{side}", tuple(sh))
        B.attach([arm], piv)
        arms[side] = (piv, ang)
        bd.meshes.append(arm)

    # ---- wings ----
    wmat = M.wing("StellaWing")
    wings = {}
    # angel-wing layout: feathers grow from an arm bone that rises from the
    # shoulder to the wrist; long primaries at the wrist point up/out, shorter
    # secondaries near the shoulder point out/down.  They overlap into a solid
    # wing shape with a curved leading edge.
    nf = 8
    for side in (-1, 1):
        shoulder = Vector((side * 0.40, 0.36, 1.02))
        wrist = Vector((side * 0.78, 0.46, 1.78))
        piv = B.pivot(f"StellaWingPivot{side}", tuple(shoulder))
        for i in range(nf):
            u = 1 - i / (nf - 1)                       # 1 at wrist .. 0 at shoulder
            base = shoulder.lerp(wrist, u ** 0.9) + Vector((side * 0.12 * math.sin(math.pi * u), 0, 0))
            a = 66 - 74 * (i / (nf - 1))               # 66 deg .. -8 deg
            L = 1.0 + 0.18 * math.sin(math.pi * (1 - i / (nf - 1)) * 0.8)
            W = 0.22 - 0.03 * (i / (nf - 1))
            f = B.feather(f"StellaFeather{side}_{i}", L, W, curl=-0.18, twist=0.08 * side, thick=0.0)
            f.data.materials.append(wmat)
            ar = math.radians(a)
            d = Vector((side * math.cos(ar), 0.18, math.sin(ar))).normalized()
            zax = Vector((0, -1, 0))
            zax = (zax - d * zax.dot(d)).normalized()
            xax = d.cross(zax)
            R = Matrix((xax, d, zax)).transposed().to_4x4()
            f.matrix_world = Matrix.Translation(base + Vector((0, 0.035 * i, 0))) @ R @ Matrix.Diagonal((1, L, L, 1))
            f.scale = (1, L, L)
            B.parent_keep(f, piv)
            bd.extra.append(f)
        wings[side] = piv

    # ---- rig & pose ----
    body_piv = B.pivot("StellaBodyPivot", (0, 0, 0.3), root)
    head_piv = B.pivot("StellaHeadPivot", (0, 0, 1.05), body_piv)
    B.attach([head] + [h for h in bd.hair if h.name.startswith("StellaHead") or h.name == "StellaCurl"]
             + face.objs, head_piv)
    B.attach([body] + [h for h in bd.hair if h.name in ("StellaRuff", "StellaFuzz")] + feet, body_piv)
    for side in (-1, 1):
        B.parent_keep(arms[side][0], body_piv)
        B.parent_keep(wings[side], body_piv)
    B.update()
    head_piv.rotation_euler = [math.radians(a) for a in pz["head"]]
    for side in (-1, 1):
        piv, raise_deg = arms[side]
        piv.rotation_euler = (math.radians(-8), math.radians(-side * raise_deg), 0)
        wp = wings[side]
        wp.rotation_euler = (0, math.radians(-side * pz["wlift"]),
                             math.radians(side * (1 - pz["wings"]) * 70))
    body_piv.scale = pz["sq"]
    root.location.z = pz["h"]
    bd.parts = {"body": body_piv, "head": head_piv}
    bd.center = Vector((0, 0, 1.3 + pz["h"]))
    bd.pose = pose
    return bd
