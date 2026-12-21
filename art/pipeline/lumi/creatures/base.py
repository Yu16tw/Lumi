"""Shared building blocks for LUMI creatures: rig pivots, paws, ears, FX."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from .. import face as F
from .. import fur
from .. import geo
from .. import materials as M
from .. import palette as P


def update():
    bpy.context.view_layer.update()


def parent_keep(child, parent):
    update()
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def pivot(name, loc, parent=None):
    e = geo.empty(name, loc)
    if parent is not None:
        parent_keep(e, parent)
    return e


def attach(objs, parent):
    for o in objs:
        if o is not None:
            parent_keep(o, parent)


class Build:
    """Result of building a creature for one pose/expression."""

    def __init__(self, name, root):
        self.name = name
        self.root = root
        self.parts = {}
        self.meshes = []
        self.hair = []
        self.extra = []
        self.face = None
        self.center = Vector((0, 0, 0.8))
        self.height = 1.6

    def bounds(self):
        update()
        pts = []
        for o in self.meshes + self.hair + self.extra:
            if o is None or o.name not in bpy.data.objects:
                continue
            for c in o.bound_box:
                pts.append(o.matrix_world @ Vector(c))
        a = np.array(pts)
        return a.min(0), a.max(0)


# ---------------------------------------------------------------------------
# Paws: smooth, slightly velvety, with pink toe beans (LUMI signature detail)
# ---------------------------------------------------------------------------
def paw(name, size, color, pad_color=P.PAD, toes=3, beans=True, length=1.15, toe_beans=True,
        pad_scale=1.0):
    """Builds a paw in local space: sole faces -Z, toes point -Y. Returns the
    paw object (origin at the ankle/top) and its bean objects."""
    b = geo.Blob(name, resolution=size * 0.09)
    b.ellipsoid((0, 0, 0), size, (1.0, length, 0.72))
    spread = size * 0.55
    for i in range(toes):
        x = (i - (toes - 1) / 2) * spread * 0.9
        b.ball((x, -size * 0.78, -size * 0.12), size * 0.42, stiff=3.0)
    ob = b.bake(smooth=4)
    ob.data.materials.append(M.paw(f"Paw_{name}", color))
    beans_obs = []
    if beans:
        surf = geo.Surface(ob)
        mat = M.pad(f"Pad_{name}", pad_color)
        spots = [((0, size * 0.12 * pad_scale), (0.42 * pad_scale, 0.36 * pad_scale))]
        for i in range(toes if toe_beans else 0):
            x = (i - (toes - 1) / 2) * spread * 0.9
            spots.append(((x, -size * 0.72), (0.17, 0.17)))
        for j, ((x, y), (rx, ry)) in enumerate(spots):
            loc, nrm = surf.cast((x, y, -size * 3), (0, 0, 1))
            if loc is None:
                continue
            bo = geo.uv_sphere(f"{name}_bean{j}", r=1.0, seg=20, rings=10)
            n = Vector(nrm).normalized()
            rot = n.to_track_quat("Z", "Y").to_matrix()
            bo.matrix_world = Matrix.Translation(loc - n * size * 0.02) @ (rot @ Matrix.Diagonal((size * rx, size * ry, size * 0.1))).to_4x4()
            bo.data.materials.append(mat)
            beans_obs.append(bo)
    return ob, beans_obs


def place(objs, loc, rot_deg=(0, 0, 0), scale=1.0, origin=(0, 0, 0)):
    """Rigidly transform freshly built (identity) objects into place."""
    R = Euler([math.radians(a) for a in rot_deg]).to_matrix().to_4x4()
    T = Matrix.Translation(loc) @ R @ Matrix.Scale(scale, 4) @ Matrix.Translation(-Vector(origin))
    for o in objs:
        o.matrix_world = T @ o.matrix_world


def ear(name, w, h, d, color, inner_color, taper=0.75, curl=0.15):
    """Petal-shaped ear with a pink inner ear. Local: base at origin, tip +Z,
    front (inner ear) faces -Y."""
    outer = geo.uv_sphere(name, r=1.0, seg=32, rings=16)
    for v in outer.data.vertices:
        z = v.co.z
        k = 1 - taper * max(0.0, z) ** 1.2
        v.co.x *= w * k
        v.co.y = v.co.y * d * k + curl * (z + 1) ** 2 * h * 0.12
        v.co.z = (z + 1) * 0.5 * h
    outer.data.materials.append(M.skin(f"Ear_{name}", color))
    inner = geo.uv_sphere(name + "_in", r=1.0, seg=24, rings=12)
    for v in inner.data.vertices:
        z = v.co.z
        k = 1 - taper * max(0.0, z) ** 1.2
        v.co.x *= w * 0.62 * k
        v.co.y = v.co.y * d * 0.35 * k + curl * (z + 1) ** 2 * h * 0.12 - d * 0.62
        v.co.z = (z + 1) * 0.5 * h * 0.84 + h * 0.06
    inner.data.materials.append(M.skin(f"EarIn_{name}", inner_color))
    return outer, inner


# ---------------------------------------------------------------------------
# FX
# ---------------------------------------------------------------------------
def sparkle(name, loc, r, color=P.SPARKLE, strength=5.0, rot=0.0, cam=None):
    ob = F.star_mesh(name, r, points=4, inner=0.22, depth=0.08)
    ob.location = loc
    if cam is not None:
        d = (Vector(cam) - Vector(loc)).normalized()
        q = d.to_track_quat("Z", "Y")
        ob.rotation_euler = q.to_euler()
        ob.rotation_mode = "XYZ"
    ob.data.materials.append(M.emissive(f"Spark_{color}", color, strength))
    F._camera_only(ob)
    return ob


def glow_orb(name, loc, r, color, strength=3.0):
    ob = geo.uv_sphere(name, r=r, seg=24, rings=12, loc=loc)
    ob.data.materials.append(M.soft_glow(f"Orb_{color}", color, strength))
    F._camera_only(ob)
    return ob


def heart(name, loc, size, color="#F59AB5", rot=(90, 0, 0)):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = size * 0.18
    cu.bevel_depth = size * 0.12
    cu.bevel_resolution = 4
    sp = cu.splines.new("POLY")
    ts = np.linspace(0, 2 * np.pi, 48)[:-1]
    x = 16 * np.sin(ts) ** 3
    y = 13 * np.cos(ts) - 5 * np.cos(2 * ts) - 2 * np.cos(3 * ts) - np.cos(4 * ts)
    sp.points.add(len(ts) - 1)
    for p, a, b in zip(sp.points, x, y):
        p.co = (a / 17 * size, b / 17 * size, 0, 1)
    sp.use_cyclic_u = True
    cu.materials.append(M.principled(f"Heart_{color}", color, rough=0.25, sss=0.3, coat=0.8,
                                     emission=color, emission_strength=0.5))
    ob = bpy.data.objects.new(name, cu)
    geo.link(ob)
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    return ob


def zzz(name, loc, size, color="#B9A6EE", cam=None):
    obs = []
    for i, (dx, dz, k) in enumerate(((0, 0, 1.0), (0.55, 0.55, 0.75), (0.95, 1.0, 0.55))):
        cu = bpy.data.curves.new(f"{name}{i}", "FONT")
        cu.body = "z" if i else "Z"
        cu.size = size * k
        cu.extrude = size * k * 0.08
        cu.bevel_depth = size * k * 0.035
        cu.align_x = "CENTER"
        try:
            cu.font = bpy.data.fonts.load("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", check_existing=True)
        except Exception:
            pass
        cu.materials.append(M.principled(f"Zzz_{color}", color, rough=0.3, sss=0.2,
                                         emission=color, emission_strength=0.6))
        ob = bpy.data.objects.new(f"{name}{i}", cu)
        geo.link(ob)
        ob.location = Vector(loc) + Vector((dx * size, 0, dz * size))
        ob.rotation_euler = (math.radians(90), math.radians(-12 + 10 * i), 0)
        obs.append(ob)
    return obs


def groom_masks(face, base_len_fn=None, bare_plate=None):
    """Combine face masks into density/length functions for a groom."""
    bare = face.s.plate_bare if bare_plate is None else bare_plate

    def density(pos, nrm):
        d = face.clear_mask(pos)
        if bare:
            d = d * np.clip(face.plate(pos) * 1.4, 0, 1)
        return d

    def length(pos, nrm):
        plate = face.plate(pos)
        k = (0.11 + 0.89 * plate) * face.short_mask(pos)
        if base_len_fn is not None:
            k = k * base_len_fn(pos, nrm)
        return k
    return density, length


def face_colors(face, body_fn, face_hex, face_tip_hex, blush_hex=P.BLUSH, blush=0.6):
    """Colour fn: body colours outside, pale face plate, blush on cheeks."""
    fr = np.array(P.lin3(face_hex))
    ft = np.array(P.lin3(face_tip_hex))
    bl = np.array(P.lin3(blush_hex))

    def fn(pos, nrm, rng):
        r, t = body_fn(pos, nrm, rng)
        k = face.plate(pos)
        r = r * k[:, None] + fr[None] * (1 - k[:, None])
        t = t * k[:, None] + ft[None] * (1 - k[:, None])
        c = np.clip(face.cheek(pos) * blush, 0, 1)
        r = r * (1 - c[:, None] * 0.85) + bl[None] * c[:, None] * 0.85
        t = t * (1 - c[:, None] * 0.7) + bl[None] * c[:, None] * 0.7
        return r, t
    return fn


def gradient_z(stops, var=0.05):
    """Vertical colour gradient for fur. stops: [(z, root_hex, tip_hex), ...]"""
    zs = np.array([s[0] for s in stops])
    R = np.array([P.lin3(s[1]) for s in stops])
    T = np.array([P.lin3(s[2]) for s in stops])

    def fn(pos, nrm, rng):
        z = pos[:, 2]
        r = np.stack([np.interp(z, zs, R[:, i]) for i in range(3)], 1)
        t = np.stack([np.interp(z, zs, T[:, i]) for i in range(3)], 1)
        k = 1 + rng.normal(0, var, (len(pos), 1))
        return np.clip(r * k, 0, 1), np.clip(t * (1 + (k - 1) * 0.5), 0, 1)
    return fn


def paint_skin(ob, face, body_hex, face_hex, blush_hex=P.BLUSH, blush=0.6, name="skin_col"):
    """Vertex colour for bare skin: face plate colour fading to body colour,
    with soft blush on the cheeks. Used by skin materials via `attr`."""
    co, _, _ = geo.mesh_arrays(ob, world=True)
    k = face.plate(co)
    b = np.array(P.lin3(body_hex)); f = np.array(P.lin3(face_hex)); bl = np.array(P.lin3(blush_hex))
    col = f[None] * (1 - k[:, None]) + b[None] * k[:, None]
    c = np.clip(face.cheek(co) * blush, 0, 1)[:, None]
    col = col * (1 - c * 0.75) + bl[None] * c * 0.75
    me = ob.data
    a = me.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    rgba = np.concatenate([col, np.ones((len(col), 1))], 1).astype(np.float32)
    a.data.foreach_set("color", rgba.reshape(-1))
    return a


def radial_comb(center, down=0.0):
    """Comb that points away from `center` (radial pompom), optionally drooping."""
    c = np.array(center, dtype=float)

    def fn(p, n):
        v = p - c[None]
        if down:
            v[:, 2] -= down * np.linalg.norm(v, axis=1)
        return v
    return fn


def feather(name, length, width, curl=0.15, twist=0.0, thick=0.012, rows=24, cols=8):
    """Petal/feather blade. Local: root at origin, extends +Y (0..length),
    width along X, slight curl towards -Z. Object-space Y is normalised to
    0..1 by the object scale so wing materials can use it as a gradient."""
    verts, faces = [], []
    for i in range(rows + 1):
        t = i / rows
        hw = width * (t ** 0.55) * (1 - t ** 3.2) ** 0.5 + width * 0.12 * (1 - t)
        for j in range(cols + 1):
            u = j / cols * 2 - 1
            x = u * hw
            z = -curl * (t ** 2) - 0.25 * width * (u * u) * 0.3
            ang = twist * t
            xr = x * math.cos(ang) - z * math.sin(ang)
            zr = x * math.sin(ang) + z * math.cos(ang)
            verts.append((xr, t, zr / length))
    w = cols + 1
    for i in range(rows):
        for j in range(cols):
            a = i * w + j
            faces.append((a, a + 1, a + w + 1, a + w))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    ob.scale = (1, length, length)
    if thick > 0:
        m = ob.modifiers.new("Solid", "SOLIDIFY")
        m.thickness = thick / length
        m.offset = 0
    s = ob.modifiers.new("Subd", "SUBSURF")
    s.levels = 1
    s.render_levels = 2
    return ob


def capsule_limb(name, a, b, r0, r1, color, mat=None, res=0.02):
    """Smooth stubby limb between points a and b (radius r0 at a, r1 at b)."""
    bl = geo.Blob(name, resolution=res)
    a, b = Vector(a), Vector(b)
    for i in range(7):
        t = i / 6
        bl.ball(tuple(a.lerp(b, t)), (r0 + (r1 - r0) * t) * 1.45, stiff=2.0)
    ob = bl.bake(smooth=6)
    ob.data.materials.append(mat or M.paw(f"Limb_{name}", color))
    return ob
