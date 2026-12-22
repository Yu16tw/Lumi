"""Modelling tools for the ten LUMI friends: materials, tubes, soft limbs, ears,
plume tails and the coat groomer. NO ornaments live here: every friend models
its own accessories inside its own file, so no two friends share a prop."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import fur, geo
from . import ultra as U
from .creatures import base as B

_m = {}


def mat(name, col, metal=0.0, rough=0.4, emit=0.0, ecol=None, trans=0.0, ior=1.45, sss=0.0, coat=0.0, alpha=1.0):
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    b = g.add("ShaderNodeBsdfPrincipled")
    i = b.inputs
    i["Base Color"].default_value = (*U.lin(col), 1)
    i["Metallic"].default_value = metal
    i["Roughness"].default_value = rough
    i["Emission Color"].default_value = (*U.lin(ecol or col), 1)
    i["Emission Strength"].default_value = emit
    i["Transmission Weight"].default_value = trans
    i["IOR"].default_value = ior
    i["Subsurface Weight"].default_value = sss
    i["Subsurface Scale"].default_value = 0.05
    i["Coat Weight"].default_value = coat
    i["Alpha"].default_value = alpha
    g.link(b.outputs[0], g.out.inputs["Surface"])
    _m[name] = g.m
    return g.m


def reset():
    _m.clear()


gold = lambda: mat("Gold", "#E2A63C", metal=1.0, rough=0.24)
leafgreen = lambda: mat("LeafGreen", "#6FA04A", rough=0.5, sss=0.2)


def crystal_mat(name, col, glow=0.6):
    """Faceted gem: tinted body, bright facing edges, soft inner light."""
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    c = g.mix(g.math("MULTIPLY", lw.outputs["Facing"], 0.35), col, "#FFFFFF")
    b = g.add("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.08
    b.inputs["Coat Weight"].default_value = 1.0
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = glow
    tr = g.add("ShaderNodeBsdfTransparent")
    mx = g.add("ShaderNodeMixShader")
    mx.inputs[0].default_value = 0.86
    g.link(tr.outputs[0], mx.inputs[1])
    g.link(b.outputs[0], mx.inputs[2])
    g.link(mx.outputs[0], g.out.inputs["Surface"])
    _m[name] = g.m
    return g.m


def blade_mat(name, root, tip, glow=0.12, alpha=0.86):
    """Petal / glass feather with veins and a bright rim (uses U.leaf attrs)."""
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    c = g.mix(g.ramp(t, ((0.0, 0.0), (1.0, 1.0))), root, tip)
    w = g.math("SINE", g.math("ADD", g.math("MULTIPLY", t, 46.0), g.math("MULTIPLY", e, -16.0)))
    vein = g.math("MULTIPLY", g.ramp(w, ((0.72, 0.0), (1.0, 1.0))), 0.30)
    rim = g.math("MAXIMUM", g.ramp(e, ((0.82, 0.0), (1.0, 0.85))), g.ramp(e, ((0.0, 0.5), (0.08, 0.0))))
    c = g.mix(g.math("MAXIMUM", vein, rim), c, "#FFFFFF")
    b = g.add("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.28
    b.inputs["Coat Weight"].default_value = 0.5
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = glow
    tl = g.add("ShaderNodeBsdfTranslucent")
    g.link(c, tl.inputs["Color"])
    m1 = g.add("ShaderNodeMixShader")
    m1.inputs[0].default_value = 0.35
    g.link(b.outputs[0], m1.inputs[1])
    g.link(tl.outputs[0], m1.inputs[2])
    tr = g.add("ShaderNodeBsdfTransparent")
    m2 = g.add("ShaderNodeMixShader")
    m2.inputs[0].default_value = alpha
    g.link(tr.outputs[0], m2.inputs[1])
    g.link(m1.outputs[0], m2.inputs[2])
    g.link(m2.outputs[0], g.out.inputs["Surface"])
    _m[name] = g.m
    return g.m


# --------------------------------------------------------------------------- placing
def frame(loc, n, up=(0, 0, 1), roll=0.0):
    """Matrix whose -Y faces along `n` (ornaments are modelled facing -Y)."""
    y = -Vector(n).normalized()
    z = (Vector(up) - y * Vector(up).dot(y)).normalized()
    x = y.cross(z)
    return Matrix.Translation(loc) @ Matrix((x, y, z)).transposed().to_4x4() @ Matrix.Rotation(roll, 4, "Y")


def put(objs, m):
    B.update()
    for o in objs:
        o.matrix_world = m @ o.matrix_world
    return objs


def tube(name, pts, r, material, radii=None, cyclic=False, res=6):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = r, 4, True
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, (q, p) in enumerate(zip(sp.points, pts)):
        q.co = (*p, 1)
        q.radius = radii[i] if radii else 1.0
    sp.use_cyclic_u, sp.use_endpoint_u, sp.order_u, sp.resolution_u = cyclic, not cyclic, 3, res
    cu.materials.append(material)
    o = bpy.data.objects.new(name, cu)
    geo.link(o)
    return o


# --------------------------------------------------------------------------- animal parts
def ear(name, w, h, thick, cup, material, sharp=1.7, inner=0.72):
    """Cupped upright ear: base at the origin, tip +Z, opening towards -Y."""
    o = geo.uv_sphere(name, r=1.0, seg=72, rings=48)
    for v in o.data.vertices:
        x, y, z = v.co
        t = (z + 1) / 2
        half = w * (max(0.0, 1 - t ** sharp) ** 0.72) * min(1.0, 0.72 + 0.9 * t)
        r = math.sqrt(max(1e-9, 1 - z * z))
        u, q = x / r, y / r
        yy = thick * q * min(1.0, r * 1.6)
        if q < 0 and abs(u) < 1:
            yy += (cup * (1 - (abs(u) / inner) ** 2.4) if abs(u) < inner else 0) * min(1, r * 1.5)
        v.co = (u * half, yy - 0.35 * cup * u * u + 0.10 * h * t * t, t * h)
    o.data.update()
    o.data.materials.append(material)
    return o


def limb(name, pts, radii, material, extra=(), res=0.016, smooth=5):
    """Soft limb through `pts`; extra = [(centre, radius)] adds toes etc."""
    b = geo.Blob(name, resolution=res)
    P = [Vector(p) for p in pts]
    for i in range(len(P) - 1):
        for t in np.linspace(0, 1, 6, endpoint=i == len(P) - 2):
            b.ball(tuple(P[i].lerp(P[i + 1], t)), (radii[i] + (radii[i + 1] - radii[i]) * t) * 1.32, stiff=2.0)
    for c, r in extra:
        b.ball(tuple(c), r * 1.25, stiff=7.0)
    o = b.bake(smooth=smooth)
    o.data.materials.append(material)
    return o


def plume(name, spine, radii, skin, res=0.02):
    """Tail core + comb that follows the spine to the tip."""
    core = limb(name, spine, radii, skin, res=res)
    S = np.array(spine, float)

    def comb(p, n):
        i = np.argmin(np.linalg.norm(p[:, None] - S[None], axis=2), axis=1)
        return U.unit(S[np.minimum(i + 1, len(S) - 1)] - S[np.maximum(i - 1, 0)])
    return core, comb


def coat(ob, name, material, colors, comb, length, under=100000, locks=1200, strands=50, spread=0.022, lift=0.35, lift_fn=None,
         density=None, length_fn=None, curl=0.08, leaf=0.9, thin=0.55, wander=0.25, gather=0.86, bend=0.5, fly=0, hs=1.0, seed=1, r=0.0020):
    """Undercoat + hand-groomed tufts + optional flyaways as one coat."""
    lf = lift_fn or (lambda p, n: np.full(len(p), lift))
    out = [fur.grow(ob, fur.Groom(count=int(under * hs), length=length * 0.55, length_var=0.4, lift_fn=lf, bend=bend, comb=comb, frizz=0.08,
                                  curl_amp=0.010, clump=0.3, clump_size=0.03, clump2=0, radius_root=r * 1.08, radius_tip=0.0003,
                                  density=density, length_fn=length_fn, color_fn=colors, seed=seed), name + "Under", material)]
    if locks:
        out.append(U.tufts(ob, name + "Tufts", material, count=int(locks * max(hs, .1)), strands=max(6, int(strands * hs)), length=length, spread=spread,
                           comb=comb, color_fn=colors, density=density, length_fn=length_fn, lift_fn=lf, bend=bend, radius=r, tip_gather=gather,
                           jitter=0.08, thin=thin, wander=wander, curl=curl, leaf=leaf, seed=seed + 1))
    if fly:
        out.append(U.flyaways(ob, name + "Fly", int(fly * hs), length * 1.05, colors, density=density, length_fn=length_fn, comb=comb, lift=0.62,
                              seed=seed + 2, material=material))
    return out


def tint(r, t, k, a, b):
    k = np.clip(k, 0, 1)[:, None]
    return r * (1 - k) + U.lin(a) * k, t * (1 - k) + U.lin(b) * k


def fullc(p, a, b):
    return np.tile(U.lin(a), (len(p), 1)), np.tile(U.lin(b), (len(p), 1))


def vary(r, t, rng, v=0.05):
    j = 1 + rng.normal(0, v, (len(r), 1))
    return np.clip(r * j, 0, 1), np.clip(t * (1 + (j - 1) * 0.4), 0, 1)
