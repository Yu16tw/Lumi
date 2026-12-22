"""MUSHIE - built directly from LUMI creature reference #4 (white long-fur
forest critter that lives among toadstools).

Standing pear-shaped body, long silky white fur flowing downward with warm
beige streaks on the crown, brows and flanks; spiky tufts on top; rounded
ears with pink insides; big turquoise eyes with dark liner and star sparkles;
round pink nose; gentle smile; big pink blush; tiny arms with pink fingers;
pink toes peeking out; a big fluffy tail curling up behind.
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
    white=("#E7E1DA", "#FFFFFF"), beige=("#C2A68A", "#E7D8C6"), face=("#FBF8F5", "#FFFFFF"),
    skin="#F4EEE8", ear="#F3ECE6", ear_in="#F4B4C2", pink="#F3A3B4", nose="#F190A4",
    blush="#F59AB2", brow="#C9AC8C",
    iris="#22A9D2", iris_light="#8BE3F4", ring="#22283A",
    cap="#E2584E", cap_dark="#C9443F", spot="#FFF6EE", stem="#FBF3EA",
)

HEAD = Vector((0, 0, 1.7))

FACE = dict(
    eye_sep=0.32, eye_y=0.0, eye_r=0.158, eye_sx=1.0, eye_sy=1.06, eye_depth=0.5,
    eye_embed=0.28, eye_toe=0.35, pupil_r=0.52, iris_r=0.84,
    highlights=((-0.2, 0.2, 0.2), (0.22, -0.2, 0.12)), star_highlight=True, lashes=True,
    nose_y=-0.155, nose_size=0.045, mouth_y=-0.245, mouth_w=0.11,
    brow_y=0.25, brow_len=0.12, cheek_x=0.43, cheek_y=-0.24, cheek_r=0.13,
    plate_a=0.6, plate_b=0.48, plate_cy=-0.08, plate_edge=0.72, plate_soft=0.5,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], skin=COL["face"][0],
    brow=COL["brow"], nose_col=COL["nose"], line_w=0.0095,
)

POSES = {
    "idle": dict(h=0.0, head=(0, 0, 0), lean=(0, 0, 0), arms=0, tail=0),
    "happy": dict(h=0.3, head=(-8, 0, 0), lean=(0, 0, 0), arms=60, tail=15),
    "sleep": dict(h=0.0, head=(16, 12, 0), lean=(6, 8, 0), arms=-5, tail=-10),
    "interact": dict(h=0.0, head=(-6, -14, 10), lean=(-4, 0, 0), arms=30, tail=10),
}
EXPR_DEFAULT = {"idle": "neutral", "happy": "joy", "sleep": "sleep", "interact": "curious"}


def body_blob():
    b = geo.Blob("MushieBody", resolution=0.03)
    b.ellipsoid(tuple(HEAD), 1.0, (1.05, 0.92, 0.9))                     # head
    b.ellipsoid(tuple(HEAD + Vector((0, -0.22, -0.12))), 0.66, (1.05, 0.8, 0.82))  # face
    b.ellipsoid((0, 0.03, 0.8), 0.9, (0.84, 0.8, 1.0))                   # pear body
    b.ellipsoid((0, 0.0, 0.56), 0.86, (0.98, 0.86, 0.66))                # round belly
    b.ellipsoid(tuple(HEAD + Vector((0, 0.02, -0.18))), 0.8, (1.22, 0.8, 0.55))   # cheek fluff base
    return b.bake(smooth=8)


def toadstool(name, loc, h, r, rot=0.0):
    """Red toadstool with white spots (prop from the reference's meadow)."""
    stem = B.capsule_limb(name + "Stem", (loc[0], loc[1], loc[2]), (loc[0], loc[1], loc[2] + h),
                          r * 0.32, r * 0.26, COL["stem"],
                          mat=M.principled("ToadStem", COL["stem"], rough=0.6, sss=0.3))
    cap = geo.uv_sphere(name + "Cap", r=1.0, seg=40, rings=20)
    for v in cap.data.vertices:
        if v.co.z < 0:
            v.co.z *= 0.18
    cap.matrix_world = Matrix.Translation((loc[0], loc[1], loc[2] + h)) @ Matrix.Diagonal((r, r, r * 0.62, 1))
    cap.data.materials.append(M.mushroom_cap("ToadCap", COL["cap"], COL["cap_dark"], COL["spot"]))
    return [stem, cap]


def build(pose="idle", expr=None, seed=51, hair_scale=1.0, props=False):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Mushie", (0, 0, 0))
    bd = B.Build("mushie", root)

    body = body_blob()
    bd.meshes.append(body)
    surf = geo.Surface(body)
    spec = F.FaceSpec(head_center=tuple(HEAD), direction=(0, -1, -0.04), name="mushie", **FACE)
    face = F.Face(spec, surf).build(expr)
    bd.face = face
    B.paint_skin(body, face, COL["skin"], COL["face"][0], COL["blush"], blush=face.blush)
    body.data.materials.append(M.skin("MushieSkin", COL["skin"], attr="skin_col"))

    wr, wt = (np.array(P.lin3(c)) for c in COL["white"])
    br, bt = (np.array(P.lin3(c)) for c in COL["beige"])

    def body_cols(pos, nrm, rng):
        N = len(pos)
        x, y, z = pos[:, 0], pos[:, 1], pos[:, 2]
        # crown stripes
        crown = fur.smoothstep(HEAD.z + 0.3, HEAD.z + 0.55, z) * (0.5 + 0.5 * np.sin(x * 16.0 + 0.6)) ** 3
        # brow patches above the eyes
        brow = np.zeros(N)
        for s_ in (-1, 1):
            d = np.sqrt((x - s_ * 0.3) ** 2 + ((z - (HEAD.z + 0.26)) * 1.6) ** 2)
            brow = np.maximum(brow, np.clip(1 - d / 0.14, 0, 1) * (y < 0))
        # flank / shoulder streaks
        flank = fur.smoothstep(0.4, 0.6, np.abs(x)) * fur.smoothstep(0.6, 0.9, z) * \
            fur.smoothstep(1.55, 1.2, z) * (0.5 + 0.5 * np.sin(z * 14.0 + x * 5)) ** 2
        back = fur.smoothstep(0.1, 0.45, y) * fur.smoothstep(1.1, 1.8, z) * 0.6
        k = np.clip(np.maximum.reduce([crown, brow * 0.9, flank * 0.8, back]), 0, 1)[:, None]
        r = wr[None] * (1 - k) + br[None] * k
        t = wt[None] * (1 - k) + bt[None] * k
        j = 1 + rng.normal(0, 0.04, (N, 1))
        return np.clip(r * j, 0, 1), np.clip(t, 0, 1)

    colors = B.face_colors(face, body_cols, COL["face"][0], COL["face"][1], blush=face.blush)
    density, length = B.groom_masks(face)
    crown_c = np.array(HEAD + Vector((0, 0.0, 0.2)))

    def comb(p, n):
        z = p[:, 2]
        v = p - crown_c[None]
        top = fur.smoothstep(HEAD.z + 0.2, HEAD.z + 0.5, z)
        down = np.tile(np.array([[0, 0, -1.0]]), (len(p), 1))
        v = v / (np.linalg.norm(v, axis=1, keepdims=True) + 1e-9)
        return v * (0.45 + 0.55 * top[:, None]) + down * (1 - top[:, None]) * 0.75

    def len_fn(p, n):
        z = p[:, 2]
        body_long = (1.0 + 0.25 * fur.smoothstep(1.3, 0.8, z)) * (0.55 + 0.45 * fur.smoothstep(0.1, 0.5, z))
        crown = 1.0 + 0.45 * fur.smoothstep(HEAD.z + 0.35, HEAD.z + 0.6, z)
        return body_long * crown

    def lift_fn(p, n):
        z = p[:, 2]
        return 0.22 + 0.68 * fur.smoothstep(HEAD.z + 0.25, HEAD.z + 0.55, z) + 0.15 * fur.smoothstep(0.0, 0.8, face.plate(p))

    mat = fur.fur_material("MushieFur", sheen=0.6, roughness=0.3, coat=0.15, ambient=0.1,
                           tip_power=1.0)
    under = fur.Groom(count=int(110000 * hair_scale), length=0.13, length_var=0.3, lift=0.6,
                      bend=0.5, comb=comb, frizz=0.08, clump=0.25, clump_size=0.06, clump2=0.0,
                      radius_root=0.0035, density=density, lift_fn=lift_fn,
                      length_fn=lambda p, n: length(p, n) * len_fn(p, n), color_fn=colors, seed=seed)
    over = fur.Groom(count=int(52000 * hair_scale), length=0.24, length_var=0.4, lift=0.5,
                     bend=0.9, comb=comb, gravity=0.03, frizz=0.025, curl_amp=0.03, curl_freq=0.6,
                     clump=0.82, clump_size=0.15, clump_shape=1.2, clump2=0.35, clump2_size=0.05,
                     radius_root=0.007, density=density, lift_fn=lift_fn,
                     length_fn=lambda p, n: length(p, n) * len_fn(p, n), color_fn=colors,
                     seed=seed + 1)
    bd.hair += [fur.grow(body, under, "MushieUnder", mat), fur.grow(body, over, "MushieOver", mat)]

    # ---- ears: rounded, pointing out sideways, pink insides, fluffy rim ----
    ears = []
    for side in (-1, 1):
        eo, ei = B.ear(f"MushieEar{side}", 0.2, 0.42, 0.07, COL["ear"], COL["ear_in"], taper=0.45,
                       curl=0.1)
        B.place([eo, ei], (side * 0.56, -0.05, HEAD.z - 0.12), (6, side * 115, side * -10))
        ears += [eo, ei]
        g = fur.Groom(count=int(3500 * hair_scale), length=0.09, length_var=0.3, lift=0.7, bend=0.4,
                      frizz=0.1, clump=0.5, clump_size=0.04, clump2=0.0, radius_root=0.004,
                      color_fn=fur.solid("#ECE6E0", "#FFFFFF"),
                      density=lambda p, n: np.clip(n[:, 1] * 2 + 0.4, 0, 1), seed=seed + 5 + side)
        bd.hair.append(fur.grow(eo, g, f"MushieEarFur{side}", mat))
    bd.meshes += ears

    # ---- tiny arms with pink fingers, pink toes ----
    pink = M.pad("MushiePink", COL["pink"])
    arms = {}
    fingers = []
    for side in (-1, 1):
        sh = Vector((side * 0.44, -0.42, 1.02))
        hand = Vector((side * 0.28, -0.74, 0.8))
        arm = B.capsule_limb(f"MushieArm{side}", tuple(sh), tuple(hand), 0.11, 0.1, COL["white"][1])
        ga = fur.Groom(count=int(6000 * hair_scale), length=0.12, length_var=0.3, lift=0.45, bend=0.6,
                       comb=lambda p, n: np.tile(np.array([[0, 0, -1.0]]), (len(p), 1)), frizz=0.05,
                       clump=0.6, clump_size=0.05, clump2=0.0, radius_root=0.0045,
                       color_fn=fur.solid("#E9E3DC", "#FFFFFF"), seed=seed + 8 + side)
        af = fur.grow(arm, ga, f"MushieArmFur{side}", mat)
        fs = []
        for i in range(4):
            a = (i - 1.5) * 0.065
            fo = geo.uv_sphere(f"MushieFinger{side}{i}", r=1.0, seg=16, rings=8)
            fo.matrix_world = Matrix.Translation(hand + Vector((a + side * 0.02, -0.07, -0.06 - 0.012 * abs(i - 1.5)))) @ Matrix.Diagonal((0.036, 0.04, 0.03, 1))
            fo.data.materials.append(pink)
            fs.append(fo)
        piv = B.pivot(f"MushieArmPivot{side}", tuple(sh))
        B.attach([arm, af] + fs, piv)
        arms[side] = piv
        bd.meshes += [arm] + fs
        bd.hair.append(af)
    toes = []
    for side in (-1, 1):
        for i in range(4):
            a = side * 0.3 + (i - 1.5) * 0.072
            to = geo.uv_sphere(f"MushieToe{side}{i}", r=1.0, seg=16, rings=8)
            to.matrix_world = Matrix.Translation((a, -0.56 + 0.02 * abs(i - 1.5), 0.1)) @ Matrix.Diagonal((0.042, 0.055, 0.036, 1))
            to.data.materials.append(pink)
            toes.append(to)
    bd.meshes += toes

    # ---- big fluffy tail curling up behind on the left ----
    spine = [Vector(v) for v in ((-0.4, 0.42, 0.3), (-0.66, 0.5, 0.34), (-0.86, 0.52, 0.5),
                                 (-0.94, 0.5, 0.7), (-0.92, 0.46, 0.86))]
    tb = geo.Blob("MushieTail", resolution=0.03)
    for i in range(len(spine) - 1):
        for t in np.linspace(0, 1, 4, endpoint=False):
            p = spine[i].lerp(spine[i + 1], t)
            k = (i + t) / (len(spine) - 1)
            tb.ball(tuple(p), 0.28 * (1 - 0.55 * k), stiff=2.0)
    tail = tb.bake(smooth=6)
    tail.data.materials.append(M.skin("MushieTailSkin", "#EDE7E0"))
    tip = np.array(spine[-1]) + np.array([0, 0, 0.3])
    tcomb = lambda p, n: tip[None] - p + np.array([[0, 0.05, 0.0]])
    gt = fur.Groom(count=int(24000 * hair_scale), length=0.26, length_var=0.35, lift=0.35, bend=0.6,
                   comb=tcomb, frizz=0.04, curl_amp=0.03, clump=0.8, clump_size=0.12, clump_shape=1.2,
                   clump2=0.3, clump2_size=0.04, radius_root=0.0065,
                   color_fn=B.gradient_z([(0.4, "#CDB89F", "#EFE6DA"), (1.0, "#E5DED6", "#FFFFFF"),
                                          (1.6, "#ECE7E1", "#FFFFFF")]), seed=seed + 9)
    tail_fur = fur.grow(tail, gt, "MushieTailFur", mat)
    tail_piv = B.pivot("MushieTailPivot", tuple(spine[0]))
    B.attach([tail, tail_fur], tail_piv)
    bd.meshes.append(tail)
    bd.hair.append(tail_fur)

    if props:
        for i, (x, y, h, r) in enumerate(((-1.35, -0.55, 0.34, 0.24), (1.25, -0.35, 0.42, 0.3),
                                          (1.62, 0.2, 0.26, 0.18))):
            bd.extra += toadstool(f"Toad{i}", (x, y, 0.0), h, r)

    # ---- rig & pose ----
    body_piv = B.pivot("MushieBodyPivot", (0, 0, 0.2), root)
    B.attach([body] + [h for h in bd.hair if h.name in ("MushieUnder", "MushieOver")]
             + [h for h in bd.hair if h.name.startswith("MushieEarFur")] + face.objs + ears, body_piv)
    for side in (-1, 1):
        B.parent_keep(arms[side], body_piv)
    B.parent_keep(tail_piv, body_piv)
    B.attach(toes, root)
    B.update()
    for side in (-1, 1):
        arms[side].rotation_euler = (math.radians(-pz["arms"]), math.radians(-side * pz["arms"] * 0.4), 0)
    tail_piv.rotation_euler = (math.radians(pz["tail"]), 0, math.radians(-pz["tail"]))
    body_piv.rotation_euler = [math.radians(a) for a in pz["lean"]]
    root.location.z = pz["h"]
    bd.parts = {"body": body_piv}
    bd.center = Vector((0, 0, 1.25 + pz["h"]))
    bd.pose = pose
    return bd
