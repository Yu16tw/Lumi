"""LUMI world kit: "A Magical Academy Above the Clouds".

Style targets (taken from the art direction, not copied from any game):
puffy hand-made clay shapes, a lime-green grass slab with a soft rounded
"frosting" rim, a bulbous teal rock underside, round trees with little pink
five-petal flowers, cherry-blossom trees, cream cumulus clouds, a teal sky and
warm light from the upper left.

The academy itself is an original design: a round lavender main hall with a
shingled pink cone roof and a golden star, a tall periwinkle moon tower, a
mint-domed observatory, floating spell books and a courtyard "dew fountain"
with a hovering crystal.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from . import face as F
from . import geo
from . import materials as M
from . import palette as P

TAU = 2 * math.pi

C = dict(
    grass_top="#ACD862", grass_side="#93C64C", rock_top="#2F9290", rock_low="#1B6670",
    stone="#F0E4D2", wall="#CDB8EE", wall_shade="#BCA5E6", trim="#F6DE97", roof="#F2BFD3",
    tower="#CADDF3", tower_roof="#9DB7EA", obs_wall="#F7ECDD", dome="#BDE4D0",
    door="#A6D8C2", gold="#F4CE6E", glass="#FFE6A6", leaf="#8DC451", leaf_light="#A7D467",
    trunk="#B06B58", blossom="#F5B9CF", blossom_light="#FAD5E2", petal_pink="#F6B3C9",
    petal_blue="#A7DDF0", petal_white="#FFF6EE", cloud="#FFF0D6", rock_deco="#D3CBDD",
    water="#BFEAF3", crystal="#B7C9FF", book_a="#F4CDBB", book_b="#D8E7F5", book_c="#D9EBDD",
    page="#FFF8EC", bush="#86BF4E", lantern="#FFE3A0", sky_top="#5FA6BE", sky_mid="#8FCCD3",
    sky_low="#B5E2DF",
)


# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------
def clay(name, hex_, rough=0.62, sss=0.05, sheen=0.3, emission=None, es=0.0, coat=0.0):
    return M.principled(name, hex_, rough=rough, sss=sss, sheen=sheen, sheen_tint="#FFFFFF",
                        emission=emission, emission_strength=es, coat=coat, coat_rough=0.2)


def _mix_by(nt, fac, a_hex, b_hex):
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(fac, mix.inputs["Factor"])
    mix.inputs["A"].default_value = P.lin(a_hex)
    mix.inputs["B"].default_value = P.lin(b_hex)
    return mix.outputs["Result"]


def grass_mat():
    """Lime top, a little deeper on the rounded rim (geometry normal Z)."""
    name = "WGrass"
    if name in M._cache:
        return M._cache[name]
    m, nt, out = M._new(name)
    geo_n = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo_n.outputs["Normal"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 0.35
    mr.inputs["From Max"].default_value = 0.95
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.35
    col = _mix_by(nt, mr.outputs["Result"], C["grass_side"], C["grass_top"])
    mix2 = nt.nodes.new("ShaderNodeMix")
    mix2.data_type = "RGBA"
    mix2.blend_type = "MULTIPLY"
    mix2.inputs["Factor"].default_value = 0.12
    nt.links.new(col, mix2.inputs["A"])
    nt.links.new(noise.outputs["Color"], mix2.inputs["B"])
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(mix2.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Sheen Weight"].default_value = 0.35
    b.inputs["Subsurface Weight"].default_value = 0.04
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    M._cache[name] = m
    return m


def rock_mat(z_top=-0.6, z_low=-9.0):
    name = "WRock"
    if name in M._cache:
        return M._cache[name]
    m, nt, out = M._new(name)
    tc = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Position"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = z_low
    mr.inputs["From Max"].default_value = z_top
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    col = _mix_by(nt, mr.outputs["Result"], C["rock_low"], C["rock_top"])
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.55
    b.inputs["Sheen Weight"].default_value = 0.4
    b.inputs["Sheen Tint"].default_value = P.lin("#BFF0EC")
    b.inputs["Coat Weight"].default_value = 0.1
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    M._cache[name] = m
    return m


def cloud_mat():
    return M.principled("WCloud", C["cloud"], rough=0.9, sss=0.3, sss_radius=(1.0, 0.8, 0.6),
                        sheen=0.6, sheen_tint="#FFFFFF", emission=C["cloud"], emission_strength=0.18)


# ---------------------------------------------------------------------------
# mesh helpers
# ---------------------------------------------------------------------------
def mesh_from(name, verts, faces, mat=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.validate()
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    if mat is not None:
        me.materials.append(mat)
    return ob


def lathe(name, prof, segs=64, mat=None, loc=(0, 0, 0), closed=False):
    """Revolve a (r, z) profile around Z. r == 0 points become poles."""
    verts, rings = [], []
    for r, z in prof:
        if r <= 1e-6:
            verts.append((0.0, 0.0, z))
            rings.append([len(verts) - 1] * segs)
        else:
            idx = []
            for i in range(segs):
                a = TAU * i / segs
                verts.append((r * math.cos(a), r * math.sin(a), z))
                idx.append(len(verts) - 1)
            rings.append(idx)
    pairs = list(zip(rings[:-1], rings[1:]))
    if closed:
        pairs.append((rings[-1], rings[0]))
    faces = []
    for A, B in pairs:
        for i in range(segs):
            j = (i + 1) % segs
            f = []
            for v in (A[i], A[j], B[j], B[i]):
                if v not in f:
                    f.append(v)
            if len(f) >= 3:
                faces.append(f)
    ob = mesh_from(name, verts, faces, mat)
    ob.location = loc
    return ob


def arc(cx, cz, rad, a0, a1, n=6):
    return [(cx + rad * math.cos(math.radians(a)), cz + rad * math.sin(math.radians(a)))
            for a in np.linspace(a0, a1, n)]


def rounded_cyl_prof(R, H, b, bulge=0.0, n=7, taper=0.0):
    """Soft cylinder: rounded top/bottom edges, optional belly bulge/taper."""
    prof = [(0.0, 0.0)]
    prof += arc(R - b, b, b, -90, 0, n)[:-1]
    for z in np.linspace(b, H - b, 9):
        u = (z - b) / max(H - 2 * b, 1e-6)
        prof.append((R + bulge * math.sin(math.pi * u) - taper * R * u, z))
    Rt = R - taper * R
    prof += arc(Rt - b, H - b, b, 0, 90, n)[1:]
    prof.append((0.0, H))
    return prof


def rcyl(name, R, H, b, loc, mat, bulge=0.0, taper=0.0, segs=64):
    return lathe(name, rounded_cyl_prof(R, H, b, bulge, taper=taper), segs, mat, loc)


def torus(name, Rm, rt, mat=None, segs=48, tsegs=12):
    prof = [(Rm + rt * math.cos(a), rt * math.sin(a))
            for a in np.linspace(-math.pi / 2, 1.5 * math.pi, tsegs, endpoint=False)]
    return lathe(name, prof, segs, mat, closed=True)


def shingle_roof(name, R, H, mat, rows=6, lip=0.14, loc=(0, 0, 0), segs=72):
    prof = [(0.0, 0.0), (R * 0.97, 0.0)]
    n = rows * 14
    top = H * 0.9
    for k in range(n + 1):
        z = top * k / n
        u = (z / (top / rows)) % 1.0 if k < n else 1.0
        bulge = lip * (1 - u) ** 1.4 * min(1.0, u * 9 + 0.15)
        prof.append((R * (1 - z / H) + bulge, z))
    rr = R * (1 - top / H)
    prof += [(rr * 0.75, top + rr * 0.35), (rr * 0.35, top + rr * 0.62), (0.0, top + rr * 0.72)]
    return lathe(name, prof, segs, mat, loc)


def place_on_wall(ob, center, theta, z, R, w, h, d=1.0, push=0.0):
    """Orient an XY-plane object so it lies on a vertical cylinder wall."""
    n = Vector((math.cos(theta), math.sin(theta), 0))
    t = Vector((-math.sin(theta), math.cos(theta), 0))
    up = Vector((0, 0, 1))
    rot = Matrix((t, up, n)).transposed().to_4x4()
    p = Vector(center) + n * (R + push) + Vector((0, 0, z))
    ob.matrix_world = Matrix.Translation(p) @ rot @ Matrix.Diagonal((w, h, d, 1))
    return ob


def window(name, center, theta, z, R, w, h, frame_mat, glass_mat):
    g = geo.uv_sphere(name + "Glass", r=1.0, seg=32, rings=16)
    g.data.materials.append(glass_mat)
    place_on_wall(g, center, theta, z, R, w * 0.9, h * 0.9, 0.08, push=-0.03)
    fr = torus(name + "Frame", 1.0, 0.13, frame_mat, segs=40, tsegs=10)
    place_on_wall(fr, center, theta, z, R, w, h, 0.9, push=0.0)
    sill = rounded_box(name + "Sill", (1, 1, 1), frame_mat, bevel=0.3)
    place_on_wall(sill, center, theta, z - h - 0.06, R, w * 1.5, 0.11, 0.32, push=0.04)
    return [g, fr, sill]


def puffy_star(name, r, mat, points=5, inner=0.5, depth=0.32):
    ob = F.star_mesh(name, r, points=points, inner=inner, depth=depth)
    ob.data.materials.append(mat)
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def crescent(name, r, mat, thick=0.25, d=0.45, r2=1.0):
    """A slim crescent moon in the XZ plane (outer circle r, cut by a circle of
    r2*r offset by d*r), about 0.45 r thick at the middle, tips toward +x.

    Built as a quad strip between the two arcs: a single concave n-gon would
    be subdivided as a fan from its centroid, which lies in the bite, and the
    bite fills back in (the moon then reads as a disc with a wedge cut out)."""
    bm = bmesh.new()
    d, r2 = d * r, r2 * r
    x = (r * r - r2 * r2 + d * d) / (2 * d)
    y = math.sqrt(r * r - x * x)
    ao, ai = math.atan2(y, x), math.atan2(y, x - d)
    n = 30
    outer = [(r * math.cos(a), r * math.sin(a)) for a in np.linspace(ao, TAU - ao, n)]
    inner = [(d + r2 * math.cos(a), r2 * math.sin(a)) for a in np.linspace(ai, TAU - ai, n)]
    vo = [bm.verts.new((px, 0, pz)) for px, pz in outer]
    vi = [vo[0]] + [bm.verts.new((px, 0, pz)) for px, pz in inner[1:-1]] + [vo[-1]]
    faces = [bm.faces.new((vo[0], vo[1], vi[1]))]
    for i in range(1, n - 2):
        faces.append(bm.faces.new((vo[i], vo[i + 1], vi[i + 1], vi[i])))
    faces.append(bm.faces.new((vo[n - 2], vo[n - 1], vi[n - 2])))
    ext = bmesh.ops.extrude_face_region(bm, geom=faces)
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y += thick * r
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    me.materials.append(mat)
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2
    for p in me.polygons:
        p.use_smooth = True
    return ob


def rounded_box(name, size, mat, bevel=0.2, loc=(0, 0, 0), rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    me.materials.append(mat)
    ob.scale = size
    bv = ob.modifiers.new("bev", "BEVEL")
    bv.width = bevel
    bv.segments = 4
    bv.affect = "EDGES"
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    for p in me.polygons:
        p.use_smooth = True
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    return ob


def instance(src, name, loc, rot=(0, 0, 0), scale=1.0):
    ob = bpy.data.objects.new(name, src.data)
    geo.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    ob.scale = (scale, scale, scale) if np.isscalar(scale) else scale
    return ob


def flower_mesh(name, petal_hex, center_hex="#FFE7A6", r=0.12, petals=5):
    """Little puffy five-petal flower, lying in its local XY plane."""
    b = geo.Blob(name, resolution=r * 0.12)
    for i in range(petals):
        a = TAU * i / petals + math.pi / 2
        b.ellipsoid((math.cos(a) * r * 0.55, math.sin(a) * r * 0.55, 0), r * 0.62,
                    (1.0, 0.72, 0.38), rot=(0, 0, math.degrees(a)))
    ob = b.bake(smooth=3)
    ob.data.materials.append(clay(f"WPetal_{petal_hex}", petal_hex, rough=0.55, sss=0.15))
    c = geo.uv_sphere(name + "C", r=r * 0.26, seg=16, rings=8, scale=(1, 1, 0.6))
    c.location = (0, 0, r * 0.12)
    c.data.materials.append(clay(f"WPetalC_{center_hex}", center_hex))
    geo.apply_transform(c)
    # merge centre into the flower mesh
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.from_mesh(c.data)
    for f in bm.faces[-len(c.data.polygons):]:
        f.material_index = 1
    bm.to_mesh(me)
    bm.free()
    me.materials.append(c.data.materials[0])
    bpy.data.objects.remove(c)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def scatter_on(ob, count, rng, src, prefix, scale=(0.8, 1.2), offset=0.0, up_bias=0.0,
               min_nz=-1.0):
    """Stick little things (flowers) onto a mesh surface, facing out."""
    co, nrm, tri = geo.mesh_arrays(ob)
    pos, n, _ = geo.sample_surface(co, nrm, tri, count * 3, rng)
    keep = n[:, 2] >= min_nz
    pos, n = pos[keep][:count], n[keep][:count]
    out = []
    for i, (p, nn) in enumerate(zip(pos, n)):
        nn = Vector(nn) + Vector((0, 0, up_bias))
        nn.normalize()
        q = nn.to_track_quat("Z", "Y")
        o = instance(src, f"{prefix}{i}", Vector(p) + nn * offset, scale=rng.uniform(*scale))
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = q
        out.append(o)
    return out


# ---------------------------------------------------------------------------
# island
# ---------------------------------------------------------------------------
def outline(theta, rx, ry, seed=3):
    rng = np.random.default_rng(seed)
    ph = rng.uniform(0, TAU, 4)
    k = (1 + 0.022 * np.sin(7 * theta + ph[0]) + 0.018 * np.sin(11 * theta + ph[1])
         + 0.03 * np.sin(3 * theta + ph[2]) + 0.012 * np.sin(17 * theta + ph[3]))
    return np.c_[np.cos(theta) * rx * k, np.sin(theta) * ry * k]


def grass_slab(rx=9.6, ry=7.0, H=0.95, b=0.5, segs=220):
    th = np.linspace(0, TAU, segs, endpoint=False)
    base = outline(th, rx, ry)
    nrm2 = base / np.linalg.norm(base, axis=1, keepdims=True)
    lump = 0.06 * np.sin(th * 23 + 1.0) + 0.04 * np.sin(th * 37 + 2.0)
    # profile: (inset, z) from top-inner down the rim to the bottom-inner
    prof = [(b * 2.2, 0.0), (b * 1.5, 0.0)]
    prof += [(b - b * math.sin(a), -(b - b * math.cos(a))) for a in np.linspace(0, math.pi / 2, 8)]
    prof += [(0.0, -z) for z in np.linspace(b + 0.05, H - b * 0.6, 3)]
    prof += [(b * 0.6 - b * 0.6 * math.cos(a), -(H - b * 0.6) - b * 0.6 * math.sin(a))
             for a in np.linspace(0, math.pi / 2, 6)[1:]]
    prof += [(b * 2.2, -H)]
    verts, rings = [], []
    for inset, z in prof:
        ring = base - nrm2 * inset
        zz = z + (lump * (1 if z > -H * 0.5 else 0.3) if inset < b * 1.2 else 0)
        for (x, y), dz in zip(ring, np.broadcast_to(zz, (segs,))):
            verts.append((x, y, dz))
        rings.append(list(range(len(verts) - segs, len(verts))))
    faces = []
    for A, B in zip(rings[:-1], rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            faces.append([A[j], A[i], B[i], B[j]])
    # top: concentric rings to the centre with gentle hills
    top_ring = rings[0]
    inner = base - nrm2 * b * 2.2
    prev = top_ring
    for s in np.linspace(0.9, 0.1, 9):
        idx = []
        for (x, y) in inner * s:
            verts.append((x, y, 0.0))
            idx.append(len(verts) - 1)
        for i in range(segs):
            j = (i + 1) % segs
            faces.append([prev[i], prev[j], idx[j], idx[i]])
        prev = idx
    verts.append((0, 0, 0.0))
    c = len(verts) - 1
    for i in range(segs):
        faces.append([prev[i], prev[(i + 1) % segs], c])
    # bottom cap
    bot = rings[-1]
    verts.append((0, 0, -H))
    cb = len(verts) - 1
    for i in range(segs):
        faces.append([bot[(i + 1) % segs], bot[i], cb])
    ob = mesh_from("IslandGrass", verts, faces, grass_mat())
    # make normals consistent/outward
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def rock_underside(rx=9.6, ry=7.0, depth=6.5, seed=11):
    rng = np.random.default_rng(seed)
    b = geo.Blob("IslandRock", resolution=0.2, threshold=0.6)
    b.ellipsoid((0, 0, -1.5), 8.8, (rx / 8.8 * 0.93, ry / 8.8 * 0.93, 0.1))
    layers = 5
    for k in range(1, layers + 1):
        t = k / layers
        shrink = (1 - 0.82 * t) ** 1.1
        n = int(16 * shrink) + 4
        for i in range(n):
            a = TAU * i / n + rng.uniform(-0.2, 0.2)
            rr = rng.uniform(0.7, 0.98)
            x = math.cos(a) * rx * 0.8 * shrink * rr
            y = math.sin(a) * ry * 0.8 * shrink * rr
            z = -1.6 - depth * t * rng.uniform(0.8, 1.05)
            rad = (3.0 - 1.2 * t) * rng.uniform(0.85, 1.2)
            b.ellipsoid((x, y, z), rad, (1.0, 1.0, rng.uniform(0.8, 1.05)))
        b.ellipsoid((0, 0, -1.6 - depth * t), 5.0 * shrink + 1.2, (rx / 9.6, ry / 9.6 * 1.05, 0.7))
    for i in range(3):          # a few drips at the very bottom
        a = TAU * i / 3 + 0.4
        b.ball((math.cos(a) * 1.3, math.sin(a) * 1.0, -1.6 - depth * 1.12 - 0.4 * i), 1.4 - 0.25 * i)
    ob = b.bake(smooth=4)
    ob.data.materials.append(rock_mat(z_top=-0.8, z_low=-2.0 - depth))
    return ob


# ---------------------------------------------------------------------------
# props
# ---------------------------------------------------------------------------
def tree(name, loc, h=3.2, r=1.7, seed=0, flowers=26, blossom=False, flower_src=None):
    rng = np.random.default_rng(seed)
    x, y = loc
    trunk_m = clay("WTrunk" + ("B" if blossom else ""), "#8A5248" if blossom else C["trunk"])
    tb = geo.Blob(name + "Trunk", resolution=0.05)
    lean = Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.1, 0.2), 0))
    pts = [Vector((x, y, 0)) + lean * (t ** 2) + Vector((0, 0, h * 0.5 * t)) for t in np.linspace(0, 1, 8)]
    for i, p in enumerate(pts):
        tb.ball(tuple(p), 0.38 - 0.12 * i / 7, stiff=2.0)
    tb.ellipsoid((x, y, 0.05), 0.5, (1.0, 1.0, 0.5))
    top = pts[-1]
    for k in range(3):
        a = TAU * k / 3 + rng.uniform(0, 1)
        end = top + Vector((math.cos(a) * r * 0.45, math.sin(a) * r * 0.45, h * 0.22))
        for t in np.linspace(0, 1, 5):
            tb.ball(tuple(top.lerp(end, t)), 0.2 - 0.08 * t, stiff=2.0)
    trunk = tb.bake(smooth=4)
    trunk.data.materials.append(trunk_m)
    cb = geo.Blob(name + "Canopy", resolution=0.07, threshold=0.75)
    cc = top + Vector((0, 0, h * 0.35))
    cb.ellipsoid(tuple(cc), r * 0.9, (1.0, 0.95, 0.85))
    n = 11
    for i in range(n):
        a = TAU * i / n + rng.uniform(-0.3, 0.3)
        el = rng.uniform(-0.35, 0.95)
        d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el) * 0.85))
        cb.ball(tuple(cc + d * r * rng.uniform(0.72, 0.95)), r * rng.uniform(0.5, 0.66), stiff=3.0)
    cb.ball(tuple(cc + Vector((0, 0, r * 0.75))), r * 0.62, stiff=3.0)
    canopy = cb.bake(smooth=4)
    leaf = C["blossom"] if blossom else C["leaf"]
    canopy.data.materials.append(clay("WCanopy" + ("B" if blossom else ""), leaf, rough=0.6, sss=0.08,
                                      sheen=0.5))
    objs = [trunk, canopy]
    if flower_src is not None:
        objs += scatter_on(canopy, flowers, rng, flower_src, name + "Fl", scale=(0.8, 1.3),
                           offset=-0.01, min_nz=-0.3)
    return objs


def bush(name, loc, r=0.7, seed=0, color=None, flower_src=None, flowers=6):
    rng = np.random.default_rng(seed)
    b = geo.Blob(name, resolution=0.05)
    x, y = loc
    for i in range(5):
        a = TAU * i / 5 + rng.uniform(0, 0.5)
        b.ball((x + math.cos(a) * r * 0.45, y + math.sin(a) * r * 0.35, r * 0.45), r * rng.uniform(0.55, 0.7))
    b.ellipsoid((x, y, r * 0.55), r * 0.8, (1.1, 0.9, 0.85))
    ob = b.bake(smooth=4)
    ob.data.materials.append(clay("WBush" + (color or ""), color or C["bush"], sheen=0.5, sss=0.06))
    out = [ob]
    if flower_src is not None:
        out += scatter_on(ob, flowers, rng, flower_src, name + "Fl", scale=(0.7, 1.0), min_nz=0.0)
    return out


def big_rock(name, loc, s=1.4, seed=0):
    rng = np.random.default_rng(seed)
    b = geo.Blob(name, resolution=0.06)
    x, y = loc
    b.ellipsoid((x, y, s * 0.55), s, (1.0, 0.8, 0.9))
    for i in range(3):
        b.ball((x + rng.uniform(-0.6, 0.6) * s, y + rng.uniform(-0.3, 0.3) * s, s * rng.uniform(0.2, 0.5)),
               s * rng.uniform(0.45, 0.6))
    ob = b.bake(smooth=6)
    ob.data.materials.append(clay("WRockDeco", C["rock_deco"], rough=0.7))
    return [ob]


def cloud(name, loc, w=4.0, seed=0, puffs=9, flat=0.55):
    rng = np.random.default_rng(seed)
    b = geo.Blob(name, resolution=max(0.06, w * 0.03))
    x, y, z = loc
    for i in range(puffs):
        t = (i + 0.5) / puffs
        px = x + (t - 0.5) * w * 0.92
        bump = math.sin(math.pi * t)
        r = w * (0.1 + 0.1 * bump) * rng.uniform(0.85, 1.15)
        b.ball((px, y + rng.uniform(-0.1, 0.1) * w, z + r * 0.25), r, stiff=3.0)
    for i in range(max(2, puffs // 3)):          # second, smaller row on top
        t = rng.uniform(0.25, 0.75)
        r = w * rng.uniform(0.1, 0.15)
        b.ball((x + (t - 0.5) * w * 0.7, y + rng.uniform(-0.05, 0.05) * w, z + w * 0.17), r, stiff=3.0)
    b.ellipsoid((x, y, z - w * 0.01), w * 0.45, (1.0, 0.42, flat * 0.32))
    ob = b.bake(smooth=6)
    ob.data.materials.append(cloud_mat())
    return [ob]


def star_cloud(name, loc, r=1.6, rot=(90, 0, 12)):
    ob = puffy_star(name, r, cloud_mat(), points=5, inner=0.55, depth=0.45)
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    return [ob]


def lantern(name, loc, h=1.4):
    x, y = loc
    pole = rcyl(name + "Pole", 0.06, h, 0.03, (x, y, 0), clay("WLanternPole", "#8E6A8F"), segs=16)
    cap = rcyl(name + "Cap", 0.2, 0.12, 0.05, (x, y, h + 0.22), clay("WLanternPole", "#8E6A8F"), segs=24)
    orb = geo.uv_sphere(name + "Orb", r=0.18, seg=24, rings=12, loc=(x, y, h + 0.08))
    orb.data.materials.append(M.principled("WLanternGlow", C["lantern"], rough=0.3,
                                           emission=C["lantern"], emission_strength=3.5))
    return [pole, cap, orb]


def fountain(loc):
    x, y = loc
    stone = clay("WStone", C["stone"], rough=0.7)
    prof = [(0, 0.0), (1.1, 0.0), (1.15, 0.05), (1.15, 0.38)] + arc(1.05, 0.38, 0.1, 0, 180, 9)[1:] + \
        [(0.95, 0.3), (0.0, 0.3)]
    basin = lathe("FountainBasin", prof, 64, stone, (x, y, 0))
    water = rcyl("FountainWater", 0.96, 0.06, 0.03, (x, y, 0.3),
                 M.principled("WWater", C["water"], rough=0.08, coat=1.0, coat_rough=0.02,
                              emission="#CFF4FA", emission_strength=0.25))
    pillar = rcyl("FountainPillar", 0.2, 0.95, 0.08, (x, y, 0.3), stone, bulge=-0.04, segs=32)
    bowl = lathe("FountainBowl", [(0, 0), (0.42, 0.02)] + arc(0.38, 0.12, 0.08, -40, 90, 5) + [(0.0, 0.2)],
                 40, stone, (x, y, 1.2))
    # hovering crystal (elongated octahedron, rounded)
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in ((0, 0, 0.62), (0, 0, -0.32), (0.22, 0, 0), (-0.22, 0, 0), (0, 0.22, 0), (0, -0.22, 0))]
    for a, b_, c in ((0, 2, 4), (0, 4, 3), (0, 3, 5), (0, 5, 2), (1, 4, 2), (1, 3, 4), (1, 5, 3), (1, 2, 5)):
        bm.faces.new((vs[a], vs[b_], vs[c]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("Crystal")
    bm.to_mesh(me)
    bm.free()
    cr = bpy.data.objects.new("Crystal", me)
    geo.link(cr)
    cr.location = (x, y, 2.05)
    cr.rotation_euler = (0, 0, math.radians(20))
    me.materials.append(M.principled("WCrystal", C["crystal"], rough=0.1, coat=1.0, coat_rough=0.02,
                                     emission="#C9D6FF", emission_strength=1.6))
    out = [basin, water, pillar, bowl, cr]
    for i, (dx, dy, dz, rr) in enumerate(((0.55, -0.1, 2.3, 0.05), (-0.5, 0.15, 1.9, 0.04),
                                          (0.2, -0.45, 2.6, 0.035), (-0.3, -0.35, 2.45, 0.03))):
        o = geo.uv_sphere(f"CrystalMote{i}", r=rr, seg=12, rings=6, loc=(x + dx, y + dy, dz))
        o.data.materials.append(M.emissive("WMote", "#E7EEFF", 6.0))
        out.append(o)
    lt = bpy.data.lights.new("CrystalLight", "POINT")
    lt.energy = 60
    lt.color = P.lin3("#CAD6FF")
    lt.shadow_soft_size = 0.2
    lo = bpy.data.objects.new("CrystalLight", lt)
    lo.location = (x, y - 0.2, 2.1)
    geo.link(lo)
    return out


def stepping_stones(path, rng):
    out = []
    stone = clay("WStoneStep", "#EFE2CF", rough=0.75)
    for i, (x, y) in enumerate(path):
        r = rng.uniform(0.32, 0.42)
        o = rcyl(f"Step{i}", r, 0.12, 0.05, (x, y, -0.04), stone, segs=28)
        o.scale = (1.0, rng.uniform(0.75, 0.9), 1.0)
        o.rotation_euler = (0, 0, rng.uniform(0, math.pi))
        out.append(o)
    return out


def book(name, loc, rot, cover, s=0.5):
    cm = clay("WBook_" + cover, cover, rough=0.55)
    pm = clay("WPage", C["page"], rough=0.8)
    T = Matrix.Translation(loc) @ Euler([math.radians(v) for v in rot]).to_matrix().to_4x4()
    a = rounded_box(name, (1, 1, 1), cm, bevel=0.12)
    a.matrix_world = T @ Matrix.Diagonal((s * 0.75, s * 0.16, s, 1))
    b = rounded_box(name + "Pages", (1, 1, 1), pm, bevel=0.1)
    b.matrix_world = T @ Matrix.Translation((s * 0.035, 0, 0)) @ Matrix.Diagonal((s * 0.72, s * 0.12, s * 0.93, 1))
    return [a, b]


# ---------------------------------------------------------------------------
# the academy (original design)
# ---------------------------------------------------------------------------
def academy(center=(0.0, 1.4)):
    cx, cy = center
    o = Vector((cx, cy, 0))
    stone = clay("WStone", C["stone"], rough=0.7)
    wall = clay("WWall", C["wall"], rough=0.65, sss=0.05)
    trim = clay("WTrim", C["trim"], rough=0.5)
    roof = clay("WRoof", C["roof"], rough=0.55, sss=0.06, sheen=0.4)
    gold = M.principled("WGold", C["gold"], rough=0.3, coat=0.6, emission=C["gold"], emission_strength=0.25)
    glass = M.principled("WGlass", C["glass"], rough=0.25, coat=0.8, emission=C["glass"], emission_strength=1.1)
    objs = []

    # main hall
    objs.append(rcyl("HallPlinth", 2.75, 0.4, 0.15, o + Vector((0, 0, -0.05)), stone))
    objs.append(rcyl("HallWall", 2.2, 3.3, 0.12, o + Vector((0, 0, 0.3)), wall, bulge=0.06))
    for z, rr in ((0.48, 2.25), (3.45, 2.2), (2.0, 2.27)):
        t = torus(f"HallTrim{z}", rr, 0.1 if z != 2.0 else 0.07, trim)
        t.location = o + Vector((0, 0, z))
        objs.append(t)
    objs.append(shingle_roof("HallRoof", 2.85, 3.1, roof, rows=6, lip=0.16, loc=o + Vector((0, 0, 3.5))))
    st = puffy_star("HallStar", 0.62, gold, depth=0.4)
    st.location = o + Vector((0, 0, 7.25))
    st.rotation_euler = (math.radians(90), 0, 0)
    objs.append(st)
    ball = geo.uv_sphere("HallFinial", r=0.16, loc=tuple(o + Vector((0, 0, 6.55))))
    ball.data.materials.append(gold)
    objs.append(ball)
    # windows: lower arched + upper round
    for k, th in enumerate(np.radians([-150, -118, -62, -30, 30, 90, 150, 210])):
        objs += window(f"HallWinA{k}", o, th, 1.2, 2.2, 0.34, 0.5, trim, glass)
        objs += window(f"HallWinB{k}", o, th + math.radians(16 if k % 2 else -16), 2.75, 2.2, 0.24, 0.24, trim, glass)
    # big door facing -Y
    th = math.radians(-90)
    door = geo.uv_sphere("HallDoor", r=1.0, seg=40, rings=20)
    door.data.materials.append(clay("WDoor", C["door"], rough=0.5))
    place_on_wall(door, o, th, 1.05, 2.2, 0.62, 0.95, 0.12, push=-0.02)
    dfr = torus("HallDoorFrame", 1.0, 0.12, trim, segs=48, tsegs=10)
    place_on_wall(dfr, o, th, 1.05, 2.2, 0.7, 1.03, 1.2, push=0.02)
    knob = geo.uv_sphere("HallDoorKnob", r=0.07, loc=(o.x + 0.3, o.y - 2.3, 0.95))
    knob.data.materials.append(gold)
    objs += [door, dfr, knob]
    # door steps (half discs)
    for i, (rr, zz) in enumerate(((1.0, 0.0), (0.82, 0.12))):
        s = rcyl(f"HallStep{i}", rr, 0.16, 0.06, (o.x, o.y - 2.25 - 0.15 * (1 - i), zz - 0.06), stone)
        s.scale = (1.0, 0.5, 1.0)
        objs.append(s)
    # sign plaque: crescent+star emblem above the door
    em = puffy_star("HallEmblem", 0.26, gold, depth=0.3)
    place_on_wall(em, o, th, 2.45, 2.2, 1, 1, 1, push=0.12)
    objs.append(em)

    # moon tower (back-left)
    tc = o + Vector((-2.6, 1.3, 0))
    objs.append(rcyl("TowerPlinth", 1.3, 0.35, 0.12, tc + Vector((0, 0, -0.05)), stone))
    objs.append(rcyl("TowerWall", 1.0, 6.0, 0.1, tc + Vector((0, 0, 0.25)), clay("WTower", C["tower"], sss=0.05), taper=0.06))
    for z, rr in ((0.4, 1.04), (6.1, 0.97), (4.2, 0.99)):
        t = torus(f"TowerTrim{z}", rr, 0.08, trim)
        t.location = tc + Vector((0, 0, z))
        objs.append(t)
    objs.append(shingle_roof("TowerRoof", 1.38, 2.7, clay("WTowerRoof", C["tower_roof"], sheen=0.4), rows=5,
                             lip=0.1, loc=tc + Vector((0, 0, 6.2))))
    moon = crescent("TowerMoon", 0.42, gold)
    moon.location = tc + Vector((0, 0, 9.35))
    moon.rotation_euler = (0, math.radians(-15), 0)
    objs.append(moon)
    for k, (th, z) in enumerate(((-110, 4.9), (-60, 3.3), (-135, 2.0), (-20, 5.4), (60, 3.0), (150, 4.4))):
        objs += window(f"TowerWin{k}", tc, math.radians(th), z, 0.97, 0.2, 0.27, trim, glass)

    # observatory (back-right)
    oc = o + Vector((2.75, 1.0, 0))
    objs.append(rcyl("ObsWall", 1.35, 2.2, 0.12, oc + Vector((0, 0, -0.05)), clay("WObs", C["obs_wall"]), bulge=0.04))
    t = torus("ObsTrim", 1.38, 0.09, trim)
    t.location = oc + Vector((0, 0, 2.1))
    objs.append(t)
    dome = lathe("ObsDome", [(0, 0)] + arc(0, 0, 1.38, 0, 90, 16)[:-1] + [(0, 1.38)], 64,
                 clay("WDome", C["dome"], sheen=0.4, coat=0.2), oc + Vector((0, 0, 2.12)))
    objs.append(dome)
    tube = rcyl("ObsTelescope", 0.17, 1.4, 0.06, (0, 0, 0), clay("WBrass", "#E7C27A", rough=0.35, coat=0.4), segs=24)
    tube.matrix_world = Matrix.Translation(oc + Vector((0.25, -0.55, 2.9))) @ Matrix.Rotation(math.radians(-50), 4, "X") @ Matrix.Rotation(math.radians(-20), 4, "Y")
    objs.append(tube)
    for k, th in enumerate((-120, -70, -30)):
        objs += window(f"ObsWin{k}", oc, math.radians(th), 1.05, 1.35, 0.2, 0.2, trim, glass)
    return objs


# ---------------------------------------------------------------------------
# scene assembly
# ---------------------------------------------------------------------------
def sky(top=C["sky_top"], mid=C["sky_mid"], low=C["sky_low"], strength=1.0):
    w = bpy.data.worlds.new("LumiSky")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Normal"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1.0
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position, cr.elements[0].color = 0.3, P.lin(low)
    cr.elements[1].position, cr.elements[1].color = 0.85, P.lin(top)
    e = cr.elements.new(0.55)
    e.color = P.lin(mid)
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    nt.links.new(bg.outputs[0], out.inputs["Surface"])
    return w


def sun(direction=(-0.55, -0.5, 0.67), energy=3.2, color="#FFEFD8", angle=12):
    ld = bpy.data.lights.new("Sun", "SUN")
    ld.energy = energy
    ld.color = P.lin3(color)
    ld.angle = math.radians(angle)
    ob = bpy.data.objects.new("Sun", ld)
    geo.link(ob)
    d = Vector(direction).normalized()
    ob.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    return ob


def build_island(seed=5):
    rng = np.random.default_rng(seed)
    objs = [grass_slab(), rock_underside()]
    objs += academy()

    fl_pink = flower_mesh("FlowerPink", C["petal_pink"], r=0.13)
    fl_white = flower_mesh("FlowerWhite", "#FFF1F4", center_hex="#F6C25E", r=0.11)
    fl_blue = flower_mesh("FlowerBlue", C["petal_blue"], r=0.13)
    for src in (fl_pink, fl_white, fl_blue):
        src.hide_render = True             # template only

    # trees: green ones frame the back, blossoms in front-right / left
    for i, (x, y, h, r) in enumerate(((-6.6, 2.6, 3.4, 2.1), (-4.6, 4.6, 3.9, 2.2), (5.5, 3.9, 3.8, 2.2),
                                      (7.6, 1.0, 3.0, 1.8), (-7.8, -0.9, 2.8, 1.7))):
        objs += tree(f"Tree{i}", (x, y), h, r, seed=10 + i, flowers=24, flower_src=fl_pink)
    for i, (x, y, h, r) in enumerate(((5.2, -2.9, 2.6, 1.55), (7.0, -1.2, 2.3, 1.35), (-4.4, 1.2, 2.4, 1.4))):
        objs += tree(f"Blossom{i}", (x, y), h, r, seed=30 + i, flowers=60, blossom=True, flower_src=fl_white)
    for i, (x, y) in enumerate(((-3.6, -0.6), (3.6, -0.9), (-2.2, -2.2), (2.3, -2.3), (6.6, -4.0), (-6.4, -3.6),
                                (0.0, 4.6), (2.6, 4.9))):
        objs += bush(f"Bush{i}", (x, y), r=rng.uniform(0.5, 0.75), seed=50 + i,
                     flower_src=fl_pink if i % 2 else fl_white, flowers=5)
    objs += big_rock("Rock0", (-6.3, -1.6), s=1.1, seed=3)
    objs += fountain((0.0, -4.0))
    objs += stepping_stones([(0, -2.8), (0.25, -3.35), (-0.95, -4.6), (-0.6, -5.4), (-0.1, -6.1),
                             (1.0, -4.95), (0.5, -5.7)], rng)
    for i, (x, y) in enumerate(((-1.6, -2.9), (1.7, -3.0), (-5.0, -4.8), (4.2, -5.4))):
        objs += lantern(f"Lantern{i}", (x, y))

    # ground petals / tiny flowers
    co_count = 0
    for i in range(140):
        a = rng.uniform(0, TAU)
        rr = math.sqrt(rng.uniform(0.02, 1.0))
        x, y = math.cos(a) * 8.6 * rr, math.sin(a) * 6.2 * rr
        if abs(x) < 3.4 and -0.2 < y < 3.8:
            continue                    # not inside the academy
        src = (fl_pink, fl_blue, fl_white)[i % 3]
        o = instance(src, f"Petal{i}", (x, y, 0.02), rot=(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, TAU)),
                     scale=rng.uniform(0.7, 1.25))
        objs.append(o)
        co_count += 1

    # floating spell books + motes around the tower
    for i, (pos, rot, cov) in enumerate((((-1.0, 1.4, 6.0), (10, 25, 30), C["book_a"]),
                                         ((-4.3, 2.0, 5.3), (-15, -20, 60), C["book_b"]),
                                         ((-3.6, -0.4, 7.4), (20, 10, -20), C["book_c"]))):
        objs += book(f"Book{i}", pos, rot, cov, s=0.55)
    for i in range(10):
        a = rng.uniform(0, TAU)
        p = (-2.6 + math.cos(a) * rng.uniform(1.5, 2.6), 2.7 + math.sin(a) * rng.uniform(1.2, 2.0), rng.uniform(4.5, 9.0))
        o = geo.uv_sphere(f"Mote{i}", r=rng.uniform(0.04, 0.08), seg=12, rings=6, loc=p)
        o.data.materials.append(M.emissive("WMoteGold", "#FFF1C4", 5.0))
        objs.append(o)
    return objs


def build_sky_props(wide=False):
    objs = []
    if not wide:      # landscape key art: a cream cloud bank along the top edge
        spots = [((-17, 9, 8.4), 8.0, 1), ((-10, 11, 8.9), 8.5, 2), ((-2.5, 12, 9.3), 9.0, 3),
                 ((5, 11, 9.0), 8.5, 4), ((12, 10, 8.6), 8.0, 5), ((19, 10, 8.2), 7.5, 6),
                 ((14, -2, -6.5), 5.0, 7), ((-14.5, -1, -5.5), 5.5, 8), ((2, 16, -8.0), 8.0, 9)]
    else:             # portrait home screen: clouds above and below the island
        spots = [((-9, 10, 16.5), 7.0, 1), ((-1.5, 12, 17.5), 8.0, 2), ((7, 10, 16.8), 7.5, 3),
                 ((-6, 14, 24.0), 6.5, 4), ((6, 14, 25.5), 6.0, 5), ((-10, 4, -9.0), 6.5, 6),
                 ((8, 2, -10.5), 6.5, 7), ((0, 6, -15.5), 8.0, 8), ((-12, 10, 7.5), 5.0, 9),
                 ((12.5, 10, 8.5), 5.0, 10)]
    for i, (p, w, s) in enumerate(spots):
        objs += cloud(f"Cloud{i}", p, w=w, seed=s)
    objs += star_cloud("StarCloud", (14.5, 6.0, 3.2) if not wide else (8.0, 6.0, 12.5), r=1.5)
    if wide:
        objs += star_cloud("StarCloud2", (-8.5, 5.0, 21.0), r=1.1, rot=(90, 0, -10))
    return objs


def spawn_points():
    """Grass spots in front of the academy where creatures can stand."""
    return {
        "puff": (-1.75, -4.6), "misty": (1.65, -4.75), "luna": (-3.7, -5.0),
        "stella": (3.6, -4.6), "mushie": (-5.3, -2.4), "fluff": (2.9, -2.3),
    }
