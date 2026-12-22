"""PUFF - built directly from LUMI creature reference #1 (pink fluffball).

Round ball of long pink fur growing in soft pointed tufts that radiate from
the face; a smooth pale face mask framed by fur; big teal-blue eyes with
large pupils; thin pink brows; tiny pink nose; wide open happy mouth with
teeth and tongue; small pink pointed ears; two cream paws with pink beans
facing forward (sitting pose).
"""
import numpy as np
from mathutils import Vector

from ... import face as F
from ... import fur, geo
from ... import materials as M
from ... import palette as P
from .. import base as B

COL = dict(
    fur_low=("#E294AE", "#F8D2DE"), fur_mid=("#ECAABF", "#FEE8EF"), fur_top=("#F1BACB", "#FFF6F9"),
    face="#FFF6F2", face_edge="#F8DDE4", body_skin="#EFA3BA",
    ear="#F2A2B9", ear_in="#F9CBD7", paw="#FFF4EF", pad="#F4A6B9",
    brow="#E78CA6", nose="#F08AA4", blush="#F7A2B8",
    iris="#3C9EC2", iris_light="#94D8EA", ring="#4A2638",
)

FACE = dict(
    eye_sep=0.235, eye_y=0.03, eye_r=0.158, eye_sx=1.0, eye_sy=1.02, eye_depth=0.5,
    eye_embed=0.25, eye_toe=0.25,
    pupil_r=0.55, iris_r=0.83, highlights=((0.26, 0.30, 0.23), (-0.30, -0.34, 0.085)),
    nose_y=-0.085, nose_size=0.024,
    mouth_y=-0.20, mouth_w=0.14, mouth_scale=1.0, mouth_h=1.2,
    brow_y=0.225, brow_len=0.14,
    cheek_x=0.31, cheek_y=-0.11, cheek_r=0.09,
    plate_a=0.58, plate_b=0.43, plate_cy=-0.02, plate_bare=True, plate_edge=0.80, plate_soft=0.35,
    iris=COL["iris"], iris_light=COL["iris_light"], ring=COL["ring"],
    skin=COL["face"], brow=COL["brow"], nose_col=COL["nose"], line_w=0.0075,
)

CENTER = Vector((0, 0, 1.0))

POSES = {
    "idle": dict(h=0.0, tilt=(0, 0, 0), sq=(1, 1, 1), feet=(-78, 0.0)),
    "happy": dict(h=0.32, tilt=(0, 0, 0), sq=(0.96, 0.96, 1.06), feet=(-40, 0.05)),
    "sleep": dict(h=0.0, tilt=(6, 16, 0), sq=(1.05, 1.05, 0.92), feet=(-86, -0.03)),
    "interact": dict(h=0.0, tilt=(-8, -10, 10), sq=(1.0, 1.0, 1.0), feet=(-70, 0.02)),
}
EXPR_DEFAULT = {"idle": "joy", "happy": "joy", "sleep": "sleep", "interact": "love"}


def body_blob():
    b = geo.Blob("PuffBody", resolution=0.035)
    b.ball((0, 0.02, 1.0), 0.98)                                  # core (~0.66 radius)
    b.ellipsoid((0, 0.02, 0.68), 0.86, (1.0, 0.96, 0.62))          # settled bottom
    b.ellipsoid((0, -0.26, 0.98), 0.66, (0.86, 0.8, 0.64))         # face mask bulge
    return b.bake(smooth=8)


def build(pose="idle", expr=None, seed=21, hair_scale=1.0):
    pz = POSES[pose]
    expr = expr if expr is not None else EXPR_DEFAULT[pose]
    root = B.pivot("Puff", (0, 0, 0))
    bd = B.Build("puff", root)

    body = body_blob()
    bd.meshes.append(body)
    surf = geo.Surface(body)

    spec = F.FaceSpec(head_center=tuple(CENTER), direction=(0, -1, -0.02), name="puff", **FACE)
    face = F.Face(spec, surf).build(expr)
    bd.face = face
    B.paint_skin(body, face, COL["body_skin"], COL["face"], COL["blush"], blush=face.blush * 0.9)
    body.data.materials.append(M.skin("PuffSkin", COL["face"], attr="skin_col"))

    # --- fur: tufts radiate from the face; lower half droops into a "beard" ---
    fc = np.array([0, -0.15, 0.98])

    def comb(p, n):
        v = p - fc[None]
        low = np.clip((0.95 - p[:, 2]) / 0.6, 0, 1)
        v[:, 2] -= low * 0.4 * np.linalg.norm(v, axis=1)
        return v

    body_col = B.gradient_z([(0.2, *COL["fur_low"]), (1.0, *COL["fur_mid"]), (1.9, *COL["fur_top"])])
    edge = np.array(P.lin3("#FFF3F6"))

    def colors(pos, nrm, rng):
        r, t = body_col(pos, nrm, rng)
        k = face.plate(pos)
        w = np.clip(1 - (k - 0.0) / 0.5, 0, 1)[:, None] * 0.75     # lighter fur ringing the face
        r = r * (1 - w) + edge[None] * w
        t = t * (1 - w * 0.6) + edge[None] * w * 0.6
        return r, t

    density, length = B.groom_masks(face)

    def len_fn(p, n):
        # short fur hugs the mask edge and layers over it; the chin "beard"
        # starts right under the mouth
        k = face.plate(p)
        return 0.22 + 0.78 * fur.smoothstep(0.0, 0.6, k)

    def density2(p, n):
        return density(p, n)

    def lift_fn(p, n):
        # fur lies flat over the mask edge, stands up away from the face
        k = face.plate(p)
        return 0.3 + 0.55 * fur.smoothstep(0.0, 0.9, k)

    mat = fur.fur_material("PuffFur", sheen=0.55, roughness=0.3, coat=0.15, ambient=0.1,
                          tip_power=1.2)
    under = fur.Groom(count=int(80000 * hair_scale), length=0.17, length_var=0.3, lift=0.75,
                      bend=0.4, comb=comb, frizz=0.08, clump=0.25, clump_size=0.06, clump2=0.0,
                      radius_root=0.004, lift_fn=lift_fn, density=density2, length_fn=len_fn,
                      color_fn=colors, seed=seed)
    over = fur.Groom(count=int(46000 * hair_scale), length=0.5, length_var=0.45, lift=0.8,
                     bend=0.75, comb=comb, gravity=0.05, frizz=0.025, curl_amp=0.03,
                     clump=0.9, clump_size=0.2, clump_shape=1.05, clump2=0.45,
                     clump2_size=0.07, radius_root=0.011, lift_fn=lift_fn, density=density2, length_fn=len_fn,
                     color_fn=colors, seed=seed + 1)
    fly = fur.Groom(count=int(2500 * hair_scale), length=0.46, length_var=0.35, lift=0.9,
                    bend=0.3, comb=comb, frizz=0.06, clump=0.0, clump2=0.0, radius_root=0.002,
                    density=density2, length_fn=len_fn, color_fn=colors, seed=seed + 2)
    bd.hair += [fur.grow(body, g, n, mat) for g, n in ((under, "PuffUnder"), (over, "PuffOver"),
                                                      (fly, "PuffFly"))]

    # --- ears: small pink points poking out of the fur on the crown sides ---
    ears = []
    for side in (-1, 1):
        d = Vector((side * 0.62, -0.14, 0.77)).normalized()
        base, nrm = surf.cast(CENTER, d)
        eo, ei = B.ear(f"PuffEar{side}", 0.095, 0.62, 0.045, COL["ear"], COL["ear_in"], taper=0.92,
                       curl=0.0)
        tilt = np.degrees(np.arctan2(d.x, d.z))
        B.place([eo, ei], tuple(base - d * 0.02), (8, tilt, 0))
        ears += [eo, ei]
    bd.meshes += ears

    # --- paws (sitting: soles face the viewer) ---
    rx, spread = pz["feet"]
    feet = []
    for side in (-1, 1):
        pw, beans = B.paw(f"PuffPaw{side}", 0.24, COL["paw"], pad_color=COL["pad"], toes=3,
                          length=1.0, toe_beans=False, pad_scale=1.45)
        B.place([pw] + beans, (side * (0.40 + spread), -0.88, 0.12), (rx, 0, side * 12))
        feet += [pw] + beans
    bd.meshes += feet

    # --- rig & pose ---
    piv = B.pivot("PuffPivot", (0, 0, 0.5), root)
    B.attach([body] + bd.hair + face.objs + ears + feet, piv)
    B.update()
    piv.rotation_euler = [np.radians(a) for a in pz["tilt"]]
    piv.scale = pz["sq"]
    root.location.z = pz["h"]
    bd.parts = {"body": piv}
    bd.center = Vector((0, 0, 1.0 + pz["h"]))
    bd.pose = pose
    return bd
