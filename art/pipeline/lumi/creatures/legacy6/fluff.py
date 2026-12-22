"""FLUFF - built directly from LUMI creature reference #5 (white fur hood,
pink face).

A small pink creature wrapped in a big white fluffy "hood" of fur with round
bear ears and a pom-pom + tassel on top; smooth pink face framed by the fur,
amber eyes, tiny red-brown nose, small smile, pink whisker tufts; a layered
white fur collar/bib; white fluffy arms with smooth mitten hands; short pink
legs in cream felt boots; a little tail tassel.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from ... import face as F
from ... import fur, geo
from ... import materials as M
from ... import palette as P
from .. import base as B

COL = dict(
    white=("#E9E4E0", "#FFFFFF"), pink_skin="#EDB2AE", face="#F2C2BC", face_edge="#EBA9A6",
    whisker=("#E89A9C", "#F6C9C8"), mitten="#FBF8F5", boot="#F3E6D3", ear_in="#F6DCDA",
    nose="#C4594A", blush="#EE9C9F",
    iris="#B46A1C", iris_light="#F0B24E", ring="#3A2216", pupil="#20140E",
)

HEAD = Vector((0, 0, 1.46))

FACE = dict(
    eye_sep=0.21, eye_y=-0.03, eye_r=0.108, eye_sx=1.0, eye_sy=1.06, eye_depth=0.55,
    eye_embed=0.25, eye_toe=0.3, pupil_r=0.6, iris_r=0.86,
    highlights=((-0.3, 0.34, 0.26), (0.3, -0.3, 0.1)),
    nose_y=-0.165, nose_size=0.038, mouth_y=-0.25, mouth_w=0.08, brows=False,
    cheek_x=0.31, cheek_y=-0.2, cheek_r=0.09,
    plate_a=0.5, plate_b=0.42, plate_cy=-0.07, plate_bare=True, plate_edge=0.86, plate_soft=0.25,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"], pupil=COL["pupil"],
    skin=COL["face"], nose_col=COL["nose"], line_w=0.0065,
)

POSES = {
    "idle": dict(h=0.0, head=(0, 0, 0), arms=(12, 12), lean=(0, 0, 0)),
    "happy": dict(h=0.3, head=(-8, 0, 0), arms=(120, 120), lean=(0, 0, 0)),
    "sleep": dict(h=0.0, head=(18, 10, 0), arms=(2, 2), lean=(5, 6, 0)),
    "interact": dict(h=0.0, head=(-5, -12, 10), arms=(12, 130), lean=(-3, 0, 0)),
}
EXPR_DEFAULT = {"idle": "fluff_smile", "happy": "joy", "sleep": "sleep", "interact": "love"}
F.EXPRESSIONS.setdefault("fluff_smile", dict(eyes="open", mouth="open", brows="none", blush=1.0))


def head_blob():
    b = geo.Blob("FluffHead", resolution=0.028)
    b.ellipsoid(tuple(HEAD), 0.92, (1.14, 0.92, 0.88))
    b.ellipsoid(tuple(HEAD + Vector((0, -0.36, -0.08))), 0.66, (1.08, 0.7, 0.95))   # flat face
    return b.bake(smooth=8)


def body_blob():
    b = geo.Blob("FluffBody", resolution=0.028)
    b.ellipsoid((0, 0.0, 0.85), 0.86, (1.0, 0.85, 1.0))
    b.ellipsoid((0, 0.0, 0.55), 0.8, (1.05, 0.88, 0.62))
    return b.bake(smooth=6)


def cord(name, pts, r, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 4
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    cu.materials.append(mat)
    ob = bpy.data.objects.new(name, cu)
    geo.link(ob)
    return ob


def build(pose="idle", expr=None, seed=61, hair_scale=1.0):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Fluff", (0, 0, 0))
    bd = B.Build("fluff", root)

    head = head_blob()
    body = body_blob()
    bd.meshes += [head, body]
    hs = geo.Surface(head)
    spec = F.FaceSpec(head_center=tuple(HEAD), direction=(0, -1, -0.03), name="fluff",
                      teeth=False, mouth_h=0.8, **FACE)
    face = F.Face(spec, hs).build(expr)
    bd.face = face
    B.paint_skin(head, face, COL["face_edge"], COL["face"], COL["blush"], blush=face.blush * 0.8)
    head.data.materials.append(M.skin("FluffFaceSkin", COL["face"], attr="skin_col"))
    body.data.materials.append(M.skin("FluffBodySkin", COL["pink_skin"]))

    mat = fur.fur_material("FluffFur", sheen=0.62, roughness=0.3, coat=0.12, ambient=0.12,
                           tip_power=1.1)
    white = fur.solid(*COL["white"], var=0.05)

    # ---- hood: big white fur around the face, layered tufts ----
    density, length = B.groom_masks(face)
    hc = np.array(HEAD + Vector((0, 0.15, 0.2)))

    def hood_comb(p, n):
        v = p - hc[None]
        low = np.clip((HEAD.z - p[:, 2]) / 0.5, 0, 1)
        v[:, 2] -= (0.15 + 0.4 * low) * np.linalg.norm(v, axis=1)
        return v

    def hood_len(p, n):
        side = np.clip(np.abs(n[:, 0]) * 1.2 - 0.2, 0, 1)
        return (0.3 + 0.7 * fur.smoothstep(0.0, 0.5, face.plate(p))) * (0.85 + 0.5 * side)

    def hood_lift(p, n):
        return 0.3 + 0.45 * fur.smoothstep(0.0, 0.8, face.plate(p))

    under = fur.Groom(count=int(70000 * hair_scale), length=0.12, length_var=0.3, lift=0.6, bend=0.5,
                      comb=hood_comb, frizz=0.08, clump=0.3, clump_size=0.05, clump2=0.0,
                      radius_root=0.0035, density=density, length_fn=hood_len,
                      lift_fn=hood_lift, color_fn=white, seed=seed)
    over = fur.Groom(count=int(40000 * hair_scale), length=0.25, length_var=0.35, lift=0.55, bend=0.9,
                     comb=hood_comb, gravity=0.03, frizz=0.025, curl_amp=0.03, clump=0.9,
                     clump_size=0.13, clump_shape=1.05, clump2=0.4, clump2_size=0.05,
                     radius_root=0.009, density=density, length_fn=hood_len,
                     lift_fn=hood_lift, color_fn=white, seed=seed + 1)
    bd.hair += [fur.grow(head, under, "FluffHoodUnder", mat), fur.grow(head, over, "FluffHoodOver", mat)]

    # pink whisker tufts on the cheeks
    wcol = fur.solid(*COL["whisker"], var=0.05)
    whisk = fur.Groom(count=int(5000 * hair_scale), length=0.07, length_var=0.3, lift=0.45, bend=0.5,
                      comb=lambda p, n: np.c_[np.sign(p[:, 0]), np.zeros(len(p)), -0.3 * np.ones(len(p))],
                      frizz=0.05, clump=0.7, clump_size=0.025, clump2=0.0, radius_root=0.0035,
                      density=lambda p, n: np.clip(face.cheek(p) * 3.0, 0, 1) * (face.plate(p) < 0.6),
                      color_fn=wcol, seed=seed + 2)
    bd.hair.append(fur.grow(head, whisk, "FluffWhiskers", mat))

    # round bear ears (fluffy, pink inside)
    ears = []
    for side in (-1, 1):
        eo, ei = B.ear(f"FluffEar{side}", 0.21, 0.38, 0.1, "#F4EFEB", COL["ear_in"], taper=0.15, curl=0.05)
        B.place([eo, ei], (side * 0.62, 0.04, HEAD.z + 0.42), (8, side * 45, 0))
        ears += [eo, ei]
        ge = fur.Groom(count=int(6000 * hair_scale), length=0.09, length_var=0.3, lift=0.7, bend=0.4,
                       frizz=0.08, clump=0.55, clump_size=0.04, clump2=0.0, radius_root=0.0045,
                       color_fn=white, density=lambda p, n: np.clip(n[:, 1] * 2.5 + 0.6, 0, 1),
                       seed=seed + 3 + side)
        bd.hair.append(fur.grow(eo, ge, f"FluffEarFur{side}", mat))
    bd.meshes += ears

    # pom-pom with a little swishing tassel on the crown
    top, _ = hs.cast(HEAD + Vector((0.02, 0.0, 2.0)), (0, 0, -1))
    pc = Vector(top) + Vector((0, 0.02, 0.4))
    pom = geo.uv_sphere("FluffPom", r=0.15, seg=24, rings=12, loc=tuple(pc))
    geo.apply_transform(pom)
    pom.data.materials.append(M.skin("FluffPomSkin", "#F4EFEB"))
    gp = fur.Groom(count=int(9000 * hair_scale), length=0.12, length_var=0.25, lift=0.9, bend=0.2,
                   comb=B.radial_comb(tuple(pc)), frizz=0.06, clump=0.5, clump_size=0.03, clump2=0.0,
                   radius_root=0.0045, color_fn=white, seed=seed + 6)
    bd.hair.append(fur.grow(pom, gp, "FluffPomFur", mat))
    spine = [pc + Vector(v) for v in ((-0.06, 0.0, 0.1), (-0.16, 0.0, 0.17), (-0.29, 0.0, 0.21),
                                      (-0.42, 0.0, 0.22))]
    bd.hair.append(fur.lock("FluffTassel", spine, 1400, 0.07, mat, "#EFEAE6", "#FFFFFF",
                            radius_root=0.0045, taper=0.35, tip_spread=0.6, frizz=0.02, seed=7))
    bd.meshes.append(pom)

    # ---- layered collar/bib + fur on the body ----
    def bib_density(p, n):
        front = np.clip(-n[:, 1] * 1.6 - 0.1, 0, 1) * fur.smoothstep(0.62, 0.4, np.abs(p[:, 0]))
        return front * fur.smoothstep(0.66, 0.8, p[:, 2])

    def bib_len(p, n):
        z = p[:, 2]
        tier = 0.8 + 0.35 * (0.5 + 0.5 * np.cos((z - 0.6) * 9.0))      # stacked tiers
        return tier * (0.7 + 0.3 * fur.smoothstep(0.45, 1.0, z))

    down = lambda p, n: np.c_[p[:, 0] * 0.3, np.zeros(len(p)) - 0.15, -np.ones(len(p))]
    bib = fur.Groom(count=int(30000 * hair_scale), length=0.24, length_var=0.3, lift=0.6, bend=0.9,
                    comb=down, frizz=0.025, clump=0.92, clump_size=0.12, clump_shape=1.0, clump2=0.4,
                    clump2_size=0.045, radius_root=0.009, density=bib_density, length_fn=bib_len,
                    color_fn=white, seed=seed + 8)
    bodyfuzz = fur.Groom(count=int(16000 * hair_scale), length=0.05, length_var=0.3, lift=0.6,
                         comb=down, frizz=0.1, clump=0.2, clump2=0.0, radius_root=0.003,
                         color_fn=fur.solid("#E4A3A2", "#F2C3C1"), seed=seed + 9)
    bd.hair += [fur.grow(body, bib, "FluffBib", mat), fur.grow(body, bodyfuzz, "FluffBodyFuzz", mat)]

    # ---- arms: white fluffy sleeves + smooth mittens ----
    mit_mat = M.paw("FluffMitten", COL["mitten"])
    arms = {}
    for side in (-1, 1):
        sh = Vector((side * 0.48, -0.05, 1.06))
        wr = Vector((side * 0.62, -0.2, 0.68))
        sleeve = B.capsule_limb(f"FluffArm{side}", tuple(sh), tuple(wr), 0.12, 0.12, "#F4EFEB")
        gs = fur.Groom(count=int(9000 * hair_scale), length=0.13, length_var=0.3, lift=0.5, bend=0.7,
                       comb=down, frizz=0.03, clump=0.85, clump_size=0.06, clump2=0.0,
                       radius_root=0.006, color_fn=white, seed=seed + 10 + side)
        sf = fur.grow(sleeve, gs, f"FluffSleeveFur{side}", mat)
        mit = geo.uv_sphere(f"FluffMit{side}", r=1.0, seg=32, rings=16)
        mit.matrix_world = Matrix.Translation(wr + Vector((side * 0.02, -0.04, -0.1))) @ Matrix.Diagonal((0.13, 0.12, 0.15, 1))
        mit.data.materials.append(mit_mat)
        thumb = geo.uv_sphere(f"FluffThumb{side}", r=1.0, seg=16, rings=8)
        thumb.matrix_world = Matrix.Translation(wr + Vector((-side * 0.08, -0.1, -0.06))) @ Matrix.Diagonal((0.05, 0.05, 0.065, 1))
        thumb.data.materials.append(mit_mat)
        piv = B.pivot(f"FluffArmPivot{side}", tuple(sh))
        B.attach([sleeve, sf, mit, thumb], piv)
        arms[side] = piv
        bd.meshes += [sleeve, mit, thumb]
        bd.hair.append(sf)

    # ---- legs + felt boots ----
    boot_mat = M.principled("FluffBoot", COL["boot"], rough=0.85, sss=0.15, sheen=1.0,
                            sheen_tint="#FFFFFF")
    legs = []
    for side in (-1, 1):
        leg = B.capsule_limb(f"FluffLeg{side}", (side * 0.3, 0.0, 0.42), (side * 0.32, -0.04, 0.24),
                             0.12, 0.12, COL["pink_skin"], mat=M.skin("FluffLegSkin", COL["pink_skin"]))
        bb = geo.Blob(f"FluffBoot{side}", resolution=0.022)
        bb.ellipsoid((side * 0.33, -0.08, 0.14), 0.3, (0.95, 1.15, 0.85))
        bb.ellipsoid((side * 0.33, -0.18, 0.1), 0.24, (0.95, 1.0, 0.75))
        boot = bb.bake(smooth=6)
        boot.data.materials.append(boot_mat)
        legs += [leg, boot]
    bd.meshes += legs

    # ---- tail tassel ----
    cpts = [Vector(v) for v in ((-0.5, 0.25, 0.62), (-0.68, 0.22, 0.58), (-0.78, 0.18, 0.5),
                                (-0.82, 0.15, 0.4))]
    cu = cord("FluffTailCord", cpts, 0.022, M.skin("FluffCord", "#E8C9C2"))
    tspine = [cpts[-1] + Vector(v) for v in ((0, 0, 0.02), (0.0, -0.01, -0.1), (0.01, -0.02, -0.22),
                                             (0.02, -0.02, -0.3))]
    tassel = fur.lock("FluffTailTassel", tspine, 900, 0.06, mat, "#EDE7E2", "#FFFFFF",
                      radius_root=0.0045, taper=0.25, tip_spread=1.2, frizz=0.04, seed=11)
    bd.hair.append(tassel)
    bd.extra.append(cu)

    # ---- rig & pose ----
    body_piv = B.pivot("FluffBodyPivot", (0, 0, 0.3), root)
    head_piv = B.pivot("FluffHeadPivot", (0, 0, 1.0), body_piv)
    head_items = [head, pom] + ears + face.objs + [h for h in bd.hair if h.name.startswith(
        ("FluffHood", "FluffWhiskers", "FluffEarFur", "FluffPomFur", "FluffTassel"))]
    B.attach(head_items, head_piv)
    B.attach([body, cu, tassel] + [h for h in bd.hair if h.name in ("FluffBib", "FluffBodyFuzz")], body_piv)
    for side in (-1, 1):
        B.parent_keep(arms[side], body_piv)
    B.attach(legs, root)
    B.update()
    head_piv.rotation_euler = [math.radians(a) for a in pz["head"]]
    for side, r in zip((-1, 1), pz["arms"]):
        arms[side].rotation_euler = (math.radians(-8), math.radians(-side * r), 0)
    body_piv.rotation_euler = [math.radians(a) for a in pz["lean"]]
    root.location.z = pz["h"]
    bd.parts = {"body": body_piv, "head": head_piv}
    bd.center = Vector((0, 0, 1.25 + pz["h"]))
    bd.pose = pose
    return bd
