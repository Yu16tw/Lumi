"""Geometry helpers: soft metaball bodies, surface sampling, surface projection."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree


def link(ob, parent=None):
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def empty(name, loc=(0, 0, 0), parent=None):
    ob = bpy.data.objects.new(name, None)
    ob.location = loc
    ob.empty_display_size = 0.3
    return link(ob, parent)


# ---------------------------------------------------------------------------
# Metaball "clay": smooth-union of ellipsoids/capsules, the base of every body.
# ---------------------------------------------------------------------------
class Blob:
    """Collects metaball primitives and bakes them into a clean mesh.

    elements: (type, co, radius, size_xyz, rotation_quat, negative, stiffness)
    """

    def __init__(self, name, resolution=0.045, threshold=0.6):
        self.name = name
        self.res = resolution
        self.threshold = threshold
        self.items = []

    def ball(self, co, r, stiff=2.0, neg=False):
        self.items.append(("BALL", co, r, (1, 1, 1), (1, 0, 0, 0), neg, stiff))
        return self

    def ellipsoid(self, co, r, size, rot=(0, 0, 0), stiff=2.0, neg=False):
        q = _euler_q(rot)
        self.items.append(("ELLIPSOID", co, r, size, q, neg, stiff))
        return self

    def capsule(self, co, r, half_len, rot=(0, 0, 0), stiff=2.0, neg=False):
        q = _euler_q(rot)
        self.items.append(("CAPSULE", co, r, (half_len, 1, 1), q, neg, stiff))
        return self

    def bake(self, smooth=6, subdiv=0, remesh=None):
        mb = bpy.data.metaballs.new(self.name + "_mb")
        mb.resolution = self.res
        mb.render_resolution = self.res
        mb.threshold = self.threshold
        for typ, co, r, size, q, neg, stiff in self.items:
            el = mb.elements.new(type=typ)
            el.co = co
            el.radius = r
            el.stiffness = stiff
            el.use_negative = neg
            el.rotation = q
            if typ == "ELLIPSOID":
                el.size_x, el.size_y, el.size_z = size
            elif typ == "CAPSULE":
                el.size_x = size[0]
        ob = bpy.data.objects.new(self.name + "_mb", mb)
        bpy.context.scene.collection.objects.link(ob)
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        bpy.data.objects.remove(ob)
        bpy.data.metaballs.remove(mb)
        me.name = self.name
        out = bpy.data.objects.new(self.name, me)
        link(out)
        clean_mesh(out, smooth=smooth, remesh=remesh, subdiv=subdiv)
        return out


def _euler_q(rot):
    from mathutils import Euler
    return Euler([math.radians(a) for a in rot]).to_quaternion()


def clean_mesh(ob, smooth=6, remesh=None, subdiv=0):
    """Weld, optionally voxel-remesh, relax and shade smooth."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    if remesh:
        m = ob.modifiers.new("Remesh", "REMESH")
        m.mode = "VOXEL"
        m.voxel_size = remesh
        m.adaptivity = 0
        apply_modifiers(ob)
    if smooth:
        m = ob.modifiers.new("Smooth", "LAPLACIANSMOOTH")
        m.iterations = smooth
        m.lambda_factor = 0.4
        m.use_volume_preserve = True
        apply_modifiers(ob)
    if subdiv:
        m = ob.modifiers.new("Subd", "SUBSURF")
        m.levels = subdiv
        m.render_levels = subdiv
        apply_modifiers(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = old.name
    bpy.data.meshes.remove(old)


def uv_sphere(name, r=1.0, seg=48, rings=24, loc=(0, 0, 0), scale=(1, 1, 1)):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    ob.scale = scale
    return link(ob)


def apply_transform(ob):
    bpy.context.view_layer.update()
    mw = ob.matrix_world.copy()
    ob.data.transform(mw)
    ob.matrix_world = Matrix.Identity(4)
    if ob.parent:
        ob.matrix_parent_inverse = ob.parent.matrix_world.inverted()


# ---------------------------------------------------------------------------
# Mesh -> numpy, surface sampling
# ---------------------------------------------------------------------------
def mesh_arrays(ob, world=True):
    me = ob.data
    me.calc_loop_triangles()
    nv = len(me.vertices)
    co = np.empty(nv * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    nrm = np.empty(nv * 3, dtype=np.float64)
    me.vertices.foreach_get("normal", nrm)
    nrm = nrm.reshape(-1, 3)
    nt = len(me.loop_triangles)
    tri = np.empty(nt * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("vertices", tri)
    tri = tri.reshape(-1, 3)
    if world:
        M = np.array(ob.matrix_world)
        co = co @ M[:3, :3].T + M[:3, 3]
        N = np.array(ob.matrix_world.to_3x3().inverted().transposed())
        nrm = nrm @ N.T
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    return co, nrm, tri


def sample_surface(co, nrm, tri, count, rng):
    """Area-weighted uniform sampling of a triangle mesh.

    Returns positions, smooth (interpolated) normals, and the triangle ids.
    """
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    p = area / area.sum()
    idx = rng.choice(len(tri), size=count, p=p)
    u = rng.random(count)
    v = rng.random(count)
    flip = u + v > 1
    u[flip], v[flip] = 1 - u[flip], 1 - v[flip]
    w = 1 - u - v
    t = tri[idx]
    pos = co[t[:, 0]] * w[:, None] + co[t[:, 1]] * u[:, None] + co[t[:, 2]] * v[:, None]
    n = nrm[t[:, 0]] * w[:, None] + nrm[t[:, 1]] * u[:, None] + nrm[t[:, 2]] * v[:, None]
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    return pos, n, area.sum()


class Surface:
    """Ray-cast helper for placing face parts on a (world-space) mesh."""

    def __init__(self, obs):
        if not isinstance(obs, (list, tuple)):
            obs = [obs]
        verts, polys = [], []
        off = 0
        for ob in obs:
            co, _, tri = mesh_arrays(ob, world=True)
            verts.extend(map(tuple, co))
            polys.extend([tuple(int(i) + off for i in t) for t in tri])
            off += len(co)
        self.bvh = BVHTree.FromPolygons(verts, polys)

    def cast(self, origin, direction, dist=50.0):
        loc, nrm, _, _ = self.bvh.ray_cast(Vector(origin), Vector(direction).normalized(), dist)
        return loc, nrm

    def onto(self, point, normal, back=2.0):
        """Project `point` onto the surface along -normal (parallel projection)."""
        n = Vector(normal).normalized()
        loc, nrm = self.cast(Vector(point) + n * back, -n, back * 4)
        return loc, nrm

    def nearest(self, point):
        loc, nrm, _, d = self.bvh.find_nearest(Vector(point))
        return loc, nrm


class Frame:
    """Local 2D frame on the face: origin, right, up, normal (all world space)."""

    def __init__(self, origin, normal, up_hint=(0, 0, 1)):
        self.o = Vector(origin)
        self.n = Vector(normal).normalized()
        up = Vector(up_hint)
        # Looking at the face (along -n), +r is screen-right and +u is up.
        self.r = up.cross(self.n).normalized()
        self.u = self.n.cross(self.r).normalized()

    def p(self, x, y, z=0.0):
        return self.o + self.r * x + self.u * y + self.n * z

    def rot_quat(self):
        """Quaternion that maps local X->right, Y->up, Z->normal."""
        m = Matrix((self.r, self.u, self.n)).transposed()
        return m.to_quaternion()


def look_quat(normal, up=(0, 0, 1)):
    n = Vector(normal).normalized()
    return n.to_track_quat("Z", "Y")


def quat_from_axes(x, y, z):
    m = Matrix((Vector(x), Vector(y), Vector(z))).transposed()
    return m.to_quaternion()
