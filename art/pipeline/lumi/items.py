"""The ten things made in the magic workshop.

Same camera angle, sky, sun, tone mapping and soft bevelled clay-and-velvet
materials as the hundred buildings (lumi/buildings.py), so an item looks as if
it had been carried out of one of them. Every builder models its item standing
at the origin and facing -Y; render_items.py turns it to the island camera.
Glowing parts are marked for the "emit" light group and get a soft halo.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import palette as P
from . import world as W
from .bt_common import G, MET, S, V, aurora_mat, gold

TAU = math.tau
ITEMS = {}


def item(name):
    def deco(fn):
        ITEMS[name] = fn
        return fn
    return deco


# ---------------------------------------------------------------- helpers
def surf(name, fn, mat, nu=96, nv=24, closed=True, thick=0.0):
    """Surface through fn(u, v) -> (x, y, z); u runs round, v from bottom to top."""
    us = np.linspace(0, 1, nu, endpoint=not closed)
    vs = [tuple(fn(u, v)) for v in np.linspace(0, 1, nv) for u in us]
    fs = [(j * nu + i, j * nu + (i + 1) % nu, (j + 1) * nu + (i + 1) % nu, (j + 1) * nu + i)
          for j in range(nv - 1) for i in range(nu if closed else nu - 1)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    me.update()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    me.materials.append(mat)
    if thick:
        md = ob.modifiers.new("solid", "SOLIDIFY")
        md.thickness, md.offset = thick, 0
    for p in me.polygons:
        p.use_smooth = True
    return ob


def ball(name, loc, r, mat, sq=(1, 1, 1), seg=40):
    o = geo.uv_sphere(name, r=r, seg=seg, rings=seg // 2, loc=loc, scale=sq)
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def star(name, r, loc, mat, rot=(90, 0, 0), depth=0.4, inner=0.52):
    o = K.star_mesh(name, r, mat, points=5, inner=inner, depth=depth)
    o.location = loc
    o.rotation_euler = [math.radians(a) for a in rot]
    return o


def ring(name, R, r, z, mat, segs=72):
    o = W.torus(name, R, r, mat, segs=segs)
    o.location.z = z
    return o


def bow(name, at, s, mat, tails=True):
    """Soft satin bow facing the viewer."""
    x0, y0, z0 = at
    obs = []
    for k in (-1, 1):
        def loop(u, v, k=k):
            a = TAU * u
            w = 0.5 + 0.5 * math.sin(math.pi * min(1, v * 1.02)) ** 0.7
            x = k * s * (0.10 + 0.95 * v)
            fat = math.sin(math.pi * (0.08 + 0.84 * v)) ** 0.8
            return (x0 + x, y0 + math.cos(a) * s * 0.20 * fat, z0 + s * 0.10 * v + math.sin(a) * s * 0.40 * fat * w)
        obs.append(surf(f"{name}Loop{k}", loop, mat, 40, 24))
        if tails:
            def tail(u, v, k=k):
                q = (u - 0.5) * s * 0.30 * (0.7 + 0.5 * v)
                return (x0 + k * s * (0.12 + 0.55 * v) + q * 0.8, y0 - s * 0.05 - 0.10 * s * math.sin(v * 3), z0 - s * (0.10 + 0.95 * v) + q * 0.5 * k)
            obs.append(surf(f"{name}Tail{k}", tail, mat, 8, 20, closed=False, thick=s * 0.035))
    obs.append(ball(name + "Knot", (x0, y0 - s * 0.06, z0), s * 0.17, mat, (1.05, 0.9, 1.15), 24))
    return obs


def crescent(name, R, at, mat, depth=0.10, bite=0.55, tilt=-24):
    """Rounded moon in the XZ plane: a full outer edge, a hollow inner one, pointed tips."""
    span = math.radians(118)

    def f(u, v):
        t = math.pi + span * (2 * v - 1)                                   # opens to the right
        inner = R * (1 - bite * math.cos((t - math.pi) * 90 / 118) ** 1.15) if abs(t - math.pi) < span - 1e-6 else R
        mid, w = (R + inner) / 2, (R - inner) / 2
        a = TAU * u
        rr = mid + math.cos(a) * w
        return (math.cos(t) * rr, math.sin(a) * min(depth, w * 0.95 + 0.002), math.sin(t) * rr)
    o = surf(name, f, mat, 28, 64)
    o.location = at
    o.rotation_euler = (0, math.radians(tilt), 0)
    return o


def flower(name, at, r, col, heart, aim=(0, -1, 0.5), n=5, wide=0.62):
    """Five round petals and a golden heart, facing `aim`."""
    q = Vector(aim).to_track_quat("Z", "Y").to_matrix().to_4x4()
    M = Matrix.Translation(at) @ q
    obs = []
    for i in range(n):
        a = TAU * i / n
        p = ball(f"{name}P{i}", (0, 0, 0), r * 0.52, col, (wide * 1.35, 1.0, 0.30), 24)
        p.matrix_world = M @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0, r * 0.56, 0.05 * r)) @ Matrix.Rotation(math.radians(24), 4, "X") @ p.matrix_basis
        obs.append(p)
    h = ball(name + "H", (0, 0, 0), r * 0.30, heart, (1, 1, 0.7), 20)
    h.matrix_world = M @ Matrix.Translation((0, 0, 0.10 * r)) @ h.matrix_basis
    return obs + [h]


def leaf(name, root, tip, w, mat, up=(0, -0.6, 1)):
    a, b = Vector(root), Vector(tip)
    d = b - a
    s = d.cross(Vector(up)).normalized()
    n = s.cross(d).normalized()

    def f(u, v):
        q = (u - 0.5) * 2
        wide = w * math.sin(math.pi * min(1, 0.04 + v * 0.98)) ** 0.75
        return a + d * v + s * q * wide + n * (0.35 * abs(q) * wide + math.sin(math.pi * v) * d.length * 0.12)
    return surf(name, f, mat, 12, 24, closed=False, thick=w * 0.10)


def dew(name, at, r):
    """A drop with a light of its own."""
    return ball(name, at, r, G("#BFEFFF", 1.1, base="#E4FAFF", tag="Dew"), (1, 1, 1.12), 24)


def glassy(name, tint, milk=0.12):
    return K.frosted_glass(name, tint, rough=0.10, milk=milk)


# ---------------------------------------------------------------- the first five
@item("cloud_candy")
def cloud_candy():
    """雲朵糖: a cloud of spun sugar on a striped stick."""
    K.blob("Cloud", [((0, 0, 0.98), 0.37), ((-0.27, 0.0, 0.90), 0.27), ((0.27, 0.0, 0.91), 0.27), ((-0.18, 0.0, 1.19), 0.27), ((0.19, 0.0, 1.20), 0.26), ((0.0, -0.16, 0.86), 0.25), ((0.0, 0.0, 1.38), 0.20),
                     ((-0.12, -0.20, 1.10), 0.20), ((0.16, -0.20, 1.04), 0.19), ((-0.30, -0.14, 1.04), 0.16)], V("#FBCFE0", 0.9), res=0.030, smooth=8)
    K.blob("CloudSide", [((0.36, -0.08, 0.80), 0.19), ((0.47, -0.02, 0.95), 0.15), ((0.20, -0.18, 0.74), 0.16), ((0.44, 0.02, 1.10), 0.12)], V("#DCCDF6", 0.9), res=0.026, smooth=8)
    K.blob("CloudLow", [((-0.35, -0.08, 0.79), 0.18), ((-0.46, -0.02, 0.93), 0.14), ((-0.17, -0.18, 0.73), 0.15)], V("#FFEBD0", 0.9), res=0.026, smooth=8)
    W.rcyl("Stick", 0.052, 0.74, 0.03, (0, 0, 0), S("#FFF8EE", 0.5), segs=40)
    K.smooth_tube("Stripe", [(math.cos(a) * 0.050, math.sin(a) * 0.050, 0.05 + 0.62 * a / (TAU * 4)) for a in np.linspace(0, TAU * 4, 120)], 0.016, S("#F49DB8", 0.5))
    bow("Bow", (0, -0.075, 0.55), 0.21, S("#B9A1E8", 0.42))
    rng = np.random.default_rng(4)
    cols = [G("#FFE08A", 0.5, base="#FFE7A6", tag="Spr"), S("#9FD8F2", 0.4), S("#FFFFFF", 0.4), S("#F7A6C0", 0.4)]
    for i, (x, z) in enumerate([(-0.20, 1.10), (0.02, 1.02), (0.12, 1.30), (-0.08, 1.33), (-0.34, 1.0), (0.10, 0.84), (-0.13, 0.86), (0.30, 1.14)]):
        y = -0.385 + 0.75 * (abs(x) ** 1.7) + 0.16 * abs(z - 1.0)
        if i % 2:
            star(f"Spr{i}", 0.050, (x, y, z), cols[0], rot=(80, float(rng.uniform(-30, 30)), 0))
        else:
            ball(f"Dot{i}", (x, y, z), 0.026, cols[1 + i // 2 % 3], seg=16)


@item("dew_bouquet")
def dew_bouquet():
    """晨露花束: morning flowers in a paper cone, still wet."""
    paper, inner = S("#FFF1DE", 0.75), S("#F6CFDC", 0.75)
    for k, (m, s, dz) in enumerate(((inner, 1.0, 0.0), (paper, 0.94, -0.02))):
        surf(f"Cone{k}", lambda u, v, s=s, dz=dz: ((0.05 + 0.36 * v ** 0.9) * s * math.cos(TAU * u) * (1 + 0.07 * v * math.sin(TAU * u * 7)),
                                                  (0.05 + 0.36 * v ** 0.9) * s * math.sin(TAU * u) * (1 + 0.07 * v * math.sin(TAU * u * 7)),
                                                  0.02 + 0.74 * v + dz + v * v * (0.05 * math.sin(TAU * u * 7 + 0.6) - 0.10 * math.sin(TAU * u))), m, 120, 26, thick=0.014)
    bow("Bow", (0, -0.17, 0.30), 0.22, S("#8FC7E8", 0.42))
    hearts = gold()
    fl = [((0.0, -0.20, 0.98), 0.20, "#F7A9C2", (0, -1, 0.55)), ((-0.26, -0.08, 0.96), 0.16, "#FFE3A3", (-0.6, -1, 0.6)), ((0.27, -0.08, 0.97), 0.17, "#C9B2F2", (0.6, -1, 0.6)),
          ((-0.13, 0.06, 1.18), 0.16, "#BFE0FA", (-0.3, -0.8, 1.0)), ((0.15, 0.05, 1.19), 0.16, "#FFD0BC", (0.3, -0.8, 1.0)), ((0.0, -0.05, 1.33), 0.13, "#FFFFFF", (0, -0.6, 1.0))]
    for i, (p, r, c, a) in enumerate(fl):
        flower(f"F{i}", p, r, S(c, 0.62, sss=0.2), hearts, a)
    g1, g2 = S("#8CC97A", 0.6), S("#A9D98F", 0.6)
    for i, (r, t, w) in enumerate([((-0.20, -0.05, 0.80), (-0.52, -0.14, 1.02), 0.085), ((0.20, -0.05, 0.80), (0.53, -0.14, 1.02), 0.085), ((-0.10, 0.10, 0.95), (-0.34, 0.12, 1.32), 0.075),
                                   ((0.12, 0.10, 0.95), (0.35, 0.12, 1.33), 0.075), ((-0.12, -0.26, 0.80), (-0.22, -0.46, 0.84), 0.06), ((0.13, -0.26, 0.80), (0.24, -0.45, 0.85), 0.06)]):
        leaf(f"Leaf{i}", r, t, w, g1 if i % 2 else g2)
    K.mark_emit([dew(f"Dew{i}", p, r) for i, (p, r) in enumerate([((-0.10, -0.34, 1.05), 0.030), ((0.34, -0.22, 1.07), 0.028), ((-0.36, -0.20, 1.00), 0.026), ((0.10, -0.08, 1.34), 0.024),
                                                                      ((-0.47, -0.16, 0.99), 0.034), ((0.47, -0.18, 1.00), 0.030), ((0.09, -0.36, 0.93), 0.024)])])


@item("moon_tea")
def moon_tea():
    """月光茶: a cup of tea with the moon in it."""
    china, rim = S("#FFF8F0", 0.32, coat=0.5), gold()
    W.lathe("Saucer", [(0, 0.0), (0.24, 0.0), (0.30, 0.03), (0.60, 0.09), (0.615, 0.115), (0.58, 0.115), (0.30, 0.062), (0, 0.055)], 96, china)
    ring("SaucerRim", 0.605, 0.013, 0.108, rim)
    W.lathe("Cup", [(0, 0.07), (0.18, 0.07), (0.20, 0.10), (0.17, 0.13), (0.30, 0.20), (0.41, 0.36), (0.455, 0.60), (0.468, 0.665), (0.440, 0.668), (0.42, 0.58), (0.38, 0.40), (0.27, 0.25), (0, 0.23)], 96, china)
    ring("CupRim", 0.455, 0.015, 0.668, rim)
    surf("Band", lambda u, v: ((0.4175 + 0.032 * v + 0.004) * math.cos(TAU * u), (0.4175 + 0.032 * v + 0.004) * math.sin(TAU * u), 0.385 + 0.125 * v), S("#C6B4EE", 0.4), 96, 6, thick=0.008)
    tea = W.lathe("Tea", [(0, 0.0), (0.436, 0.0), (0.436, -0.02), (0, -0.02)], 96, G("#FFD98A", 0.75, base="#F6C26E", tag="Tea"), (0, 0, 0.625))
    moon = crescent("Moon", 0.29, (0.03, -0.02, 0.645), G("#FFF6CF", 2.6, base="#FFF9E2", tag="Moon"), depth=0.030, bite=0.58, tilt=0)
    moon.rotation_euler = (math.radians(-90), 0, math.radians(35))
    hd = K.smooth_tube("Handle", [(0.43, 0, 0.56), (0.60, 0, 0.60), (0.68, 0, 0.47), (0.60, 0, 0.32), (0.385, 0, 0.29)], 0.036, china)
    steam = G("#E9E4FF", 0.9, base="#FFFFFF", tag="Steam")
    st = [K.smooth_tube(f"Steam{k}", [(k * 0.13 + 0.055 * math.sin(6 * t + k), 0.05, 0.78 + (0.40 - 0.10 * abs(k)) * t) for t in np.linspace(0, 1, 26)], 0.030, steam, taper=[math.sin(math.pi * (0.06 + 0.88 * t)) for t in np.linspace(0, 1, 26)])
          for k in (-1, 0, 1)]
    stars = [star("St1", 0.085, (-0.40, -0.30, 0.165), G("#FFE49A", 1.0, base="#FFE9B0", tag="St"), rot=(28, 0, 14)), star("St2", 0.055, (0.36, -0.36, 0.150), G("#FFE49A", 1.0, base="#FFE9B0", tag="St"), rot=(24, 0, -20))]
    star("Badge", 0.075, (0, -0.455, 0.45), rim, rot=(80, 0, 0), depth=0.3)
    K.mark_emit([tea, moon] + st + stars)


@item("wish_cake")
def wish_cake():
    """星願糕: a little layer cake with a wishing star."""
    W.lathe("Plate", [(0, 0.0), (0.34, 0.0), (0.62, 0.05), (0.63, 0.075), (0.58, 0.078), (0, 0.045)], 96, S("#EADCF8", 0.35, coat=0.4))
    ring("PlateRim", 0.62, 0.012, 0.073, gold())
    for k, (c, z, h) in enumerate((("#F6D79A", 0.06, 0.17), ("#FFF7EC", 0.225, 0.065), ("#F9C3D2", 0.285, 0.17), ("#FFF7EC", 0.45, 0.065))):
        W.rcyl(f"Layer{k}", 0.46 if k % 2 == 0 else 0.475, h, 0.03, (0, 0, z), S(c, 0.78 if k % 2 == 0 else 0.5), segs=96)
    icing = S("#FFFDF8", 0.42, sss=0.15)

    def drip(u, v):
        n = 0.5 + 0.5 * math.sin(TAU * u * 9 + 0.7) * math.cos(TAU * u * 4)
        low = 0.40 - 0.13 * n ** 1.4
        R = 0.488 + 0.020 * math.sin(math.pi * v)
        return (R * math.cos(TAU * u), R * math.sin(TAU * u), low + (0.545 - low) * v)
    surf("Drip", drip, icing, 220, 20, thick=0.034)
    W.rcyl("Top", 0.497, 0.055, 0.027, (0, 0, 0.515), icing, segs=96)
    puff = S("#FFF1F4", 0.5, sss=0.15)
    for i in range(8):
        a = TAU * i / 8 + 0.2
        for j, (r, z) in enumerate(((0.078, 0.595), (0.058, 0.655), (0.034, 0.705))):
            ball(f"Puff{i}{j}", (0.375 * math.cos(a), 0.375 * math.sin(a), z), r, puff, (1, 1, 0.72), 24)
        if i % 2:
            ball(f"Berry{i}", (0.375 * math.cos(a), 0.375 * math.sin(a), 0.745), 0.052, S("#EE7E9B", 0.3, coat=0.5), (1, 1, 1.05), 24)
    st = star("Wish", 0.255, (0, 0, 0.90), G("#FFE08A", 1.5, base="#FFE7A0", tag="Wish"), rot=(82, 0, 0), depth=0.42)
    K.smooth_tube("Pin", [(0, 0.01, 0.56), (0, 0.01, 0.80)], 0.016, gold())
    small = [star(f"Dot{i}", 0.045, (0.50 * math.cos(a), 0.50 * math.sin(a), z), gold(), rot=(90, 0, math.degrees(a) + 90), depth=0.35) for i, (a, z) in enumerate([(-1.05, 0.28), (-1.57, 0.20), (-2.10, 0.30), (-0.55, 0.16), (-2.62, 0.17)])]
    K.mark_emit(st)


@item("mist_perfume")
def mist_perfume():
    """霧氣香氛: a round flask with morning mist inside."""
    prof = [(0.0, 0.02), (0.24, 0.02), (0.30, 0.045), (0.44, 0.17), (0.505, 0.36), (0.47, 0.55), (0.34, 0.70), (0.17, 0.775), (0.135, 0.82), (0.135, 0.88)]
    W.lathe("Liquid", [(0, 0.05), (0.27, 0.055), (0.40, 0.17), (0.462, 0.355), (0.452, 0.45), (0, 0.45)], 96, G("#CDB6F6", 0.35, base="#C5A9F2", tag="Liq"))
    mist = K.blob("Mist", [((-0.16, -0.02, 0.50), 0.15), ((0.10, 0.02, 0.54), 0.16), ((0.0, -0.10, 0.60), 0.12), ((0.24, -0.02, 0.48), 0.10)], G("#F6EEFF", 0.55, base="#FFFFFF", tag="Mist"), res=0.022, smooth=6)
    W.lathe("Flask", prof, 96, glassy("PerfGlass", "#E8DDFB", 0.10))
    K.soften(W.rcyl("Collar", 0.165, 0.085, 0.022, (0, 0, 0.86), gold(), segs=64), bevel=0, sub=0)
    ring("Foot", 0.30, 0.026, 0.035, gold())
    W.rcyl("Neck", 0.095, 0.075, 0.02, (0, 0, 0.94), S("#FFF6EA", 0.4), segs=48)
    cap = K.blob("CapCloud", [((0, 0, 1.12), 0.135), ((-0.13, 0, 1.08), 0.095), ((0.13, 0, 1.08), 0.095), ((0.03, 0, 1.22), 0.085)], V("#FFFFFF", 0.9), res=0.02, smooth=6)
    # atomiser: soft ball on a braided hose
    K.smooth_tube("Hose", [(0.14, 0, 0.905), (0.34, -0.05, 0.96), (0.53, -0.12, 0.88), (0.60, -0.16, 0.72)], 0.024, S("#F2B7CB", 0.6))
    ball("Bulb", (0.62, -0.18, 0.57), 0.125, V("#F6AFC6", 0.8), (0.9, 0.9, 1.25), 40)
    ball("BulbTip", (0.625, -0.185, 0.395), 0.030, gold(), seg=20)
    moon = crescent("Label", 0.125, (0.0, -0.500, 0.34), gold(), depth=0.022, bite=0.60, tilt=20)
    star("LabelStar", 0.052, (0.055, -0.515, 0.36), G("#FFE49A", 0.9, base="#FFE9B0", tag="St"), rot=(90, 0, 0), depth=0.3)
    puffs = [ball(f"Puff{i}", p, r, G("#EFE6FF", 0.7, base="#FFFFFF", tag="Puff"), (1.15, 1, 0.85), 28) for i, (p, r) in enumerate([((-0.36, -0.12, 1.06), 0.075), ((-0.47, -0.14, 1.17), 0.055), ((-0.42, -0.10, 1.29), 0.036)])]
    K.mark_emit([mist] + puffs)


# ---------------------------------------------------------------- the advanced five
def _north_light(name, stops, strength=0.9, alpha=0.90, axis="Z"):
    """Jelly with northern lights inside: soft colour bands along one axis."""
    from . import materials as M
    if name in K._mats:
        return K._mats[name]
    m, nt, out = M._new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value, nz.inputs["Detail"].default_value = 2.2, 2.0
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    add.inputs[1].default_value, add.inputs[2].default_value = 0.34, -0.17
    mix = nt.nodes.new("ShaderNodeMath")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    while len(els) < len(stops):
        els.new(0.5)
    for e, (p, c) in zip(els, stops):
        e.position, e.color = p, (*P.lin(c)[:3], 1)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.12
    b.inputs["Coat Weight"].default_value = 0.6
    b.inputs["Subsurface Weight"].default_value = 0.35
    b.inputs["Subsurface Radius"].default_value = (0.12, 0.12, 0.12)
    b.inputs["Alpha"].default_value = alpha
    b.inputs["Emission Strength"].default_value = strength
    L = nt.links.new
    L(tc.outputs["Generated"], sep.inputs[0])
    L(tc.outputs["Generated"], nz.inputs["Vector"])
    L(nz.outputs["Fac"], add.inputs[0])
    L(sep.outputs[axis], mix.inputs[0])
    L(add.outputs[0], mix.inputs[1])
    L(mix.outputs[0], ramp.inputs[0])
    L(ramp.outputs[0], b.inputs["Base Color"])
    L(ramp.outputs[0], b.inputs["Emission Color"])
    L(b.outputs[0], out.inputs[0])
    K._mats[name] = m
    return m


@item("aurora_jelly")
def aurora_jelly():
    """極光果凍: fluted jelly with northern lights inside."""
    W.lathe("Plate", [(0, 0.0), (0.36, 0.0), (0.64, 0.055), (0.65, 0.08), (0.60, 0.082), (0, 0.045)], 96, S("#FFF6EC", 0.32, coat=0.5))
    ring("PlateRim", 0.64, 0.012, 0.078, gold())
    mat = _north_light("Aurora", [(0.0, "#8C7CF0"), (0.30, "#6FA8F5"), (0.55, "#63DFC8"), (0.80, "#B6F0B4"), (1.0, "#FFD3EA")], 0.62, 0.93)

    def dome(u, v):
        if v < 0.90:
            q = v / 0.90
            R = 0.50 - 0.13 * q ** 1.7
            z = 0.045 + 0.52 * q
        else:
            q = (v - 0.90) / 0.10
            R = 0.37 * (1 - q) + 0.10 * q
            z = 0.565 + 0.065 * math.sin(q * math.pi / 2) - 0.03 * q
        fl = 1 + 0.062 * abs(math.sin(TAU * u * 6)) ** 0.8 * (1 - 0.6 * v)
        return (R * fl * math.cos(TAU * u), R * fl * math.sin(TAU * u), z)
    jelly = K.soften(surf("Jelly", dome, mat, 192, 40), bevel=0, sub=1)
    top = W.lathe("JellyTop", [(0, 0.598), (0.115, 0.600)], 64, mat)
    cream = S("#FFFFFF", 0.45, sss=0.15)
    for j, (r, z) in enumerate(((0.155, 0.64), (0.115, 0.725), (0.070, 0.795), (0.032, 0.845))):
        ball(f"Cream{j}", (0, 0, z), r, cream, (1, 1, 0.62), 36)
    st = star("Star", 0.135, (0.02, -0.03, 0.945), G("#FFE08A", 1.5, base="#FFE7A0", tag="Star"), rot=(80, -10, 0), depth=0.42)
    leaf("Mint1", (0.05, -0.05, 0.76), (0.24, -0.10, 0.86), 0.06, S("#8ED1A2", 0.55))
    glints = [ball(f"In{i}", p, r, G("#FFFFFF", 1.6, tag="Glint"), seg=16) for i, (p, r) in enumerate([((-0.22, -0.46, 0.36), 0.018), ((0.16, -0.49, 0.26), 0.014), ((0.30, -0.36, 0.44), 0.016), ((-0.08, -0.47, 0.50), 0.012), ((-0.36, -0.34, 0.20), 0.014)])]
    K.mark_emit([jelly, top, st] + glints)


@item("starmap_cookie")
def starmap_cookie():
    """星圖餅乾: a constellation iced on a biscuit."""
    def cookie(tag, M, R=0.50):
        obs = [W.rcyl(tag + "Dough", R, 0.13, 0.055, (0, 0, 0), S("#E9BE86", 0.8), segs=96),
               W.rcyl(tag + "Ice", R * 0.885, 0.045, 0.022, (0, 0, 0.115), S("#6E78C6", 0.36, coat=0.35), segs=96)]
        edge = S("#FFF3DC", 0.5)
        for i in range(26):
            a = TAU * i / 26
            obs.append(ball(f"{tag}Pearl{i}", (R * 0.885 * math.cos(a), R * 0.885 * math.sin(a), 0.150), 0.030, edge, seg=18))
        for o in obs:
            o.matrix_world = M @ o.matrix_basis
        return obs
    lie = Matrix.Translation((0.10, 0.12, 0.0)) @ Matrix.Rotation(math.radians(20), 4, "Z")
    cookie("Low", lie)
    stand = Matrix.Translation((-0.02, -0.16, 0.60)) @ Matrix.Rotation(math.radians(66), 4, "X") @ Matrix.Rotation(math.radians(6), 4, "Z")
    cookie("Front", stand, 0.56)
    pts = [(-0.34, -0.10), (-0.20, 0.16), (0.02, 0.28), (0.24, 0.20), (0.36, -0.02), (0.20, -0.22), (-0.06, -0.28)]
    z = 0.170
    gd, big = gold(), G("#FFE49A", 1.1, base="#FFE9B0", tag="Map")
    glow = []
    for i, (x, y) in enumerate(pts):
        if i < len(pts) - 1:
            q = pts[i + 1]
            o = K.smooth_tube(f"Line{i}", [(x + (q[0] - x) * t, y + (q[1] - y) * t, z) for t in np.linspace(0.12, 0.88, 6)], 0.0095, S("#FFF6E0", 0.45))
            o.matrix_world = stand @ o.matrix_basis
        s = K.star_mesh(f"S{i}", 0.080 if i in (2, 4) else 0.058, big, points=5, inner=0.52, depth=0.35)
        s.matrix_world = stand @ Matrix.Translation((x, y, z + 0.012)) @ Matrix.Rotation(0.4 * i, 4, "Z")
        glow.append(s)
    m = crescent("CMoon", 0.15, (0, 0, 0), gd, depth=0.024, bite=0.60, tilt=0)
    m.matrix_world = stand @ Matrix.Translation((0.01, -0.01, z + 0.012)) @ Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Rotation(math.radians(-24), 4, "Y")
    for i, (x, y) in enumerate([(-0.30, 0.30), (0.10, 0.08), (-0.14, -0.10), (0.33, 0.32), (-0.02, 0.44), (0.40, -0.24)]):
        b = ball(f"Dust{i}", (0, 0, 0), 0.013, S("#FFFFFF", 0.4), seg=12)
        b.matrix_world = stand @ Matrix.Translation((x, y, z)) @ b.matrix_basis
    for i, (x, y, r) in enumerate([(0.52, -0.34, 0.115), (-0.50, -0.42, 0.095)]):                                  # two star biscuits
        s = star(f"Bis{i}", r * 1.5, (x, y, 0.06), S("#EFC78F", 0.8), rot=(6, 4, 25 * i + 10), depth=0.42)
        t = star(f"BisIce{i}", r * 1.05, (x, y, 0.105), S("#F7B6CB" if i else "#BFE3F4", 0.4), rot=(6, 4, 25 * i + 10), depth=0.36)
    K.mark_emit(glow)


@item("dream_pillow")
def dream_pillow():
    """夢境枕: a velvet pillow with an embroidered night."""
    A, B, H = 0.68, 0.50, 0.29
    tilt = Matrix.Translation((0, 0.02, 0.50)) @ Matrix.Rotation(math.radians(56), 4, "X")

    def half(sg):
        def f(u, v):
            a = TAU * u
            ca, sa = math.cos(a), math.sin(a)
            sq = (abs(ca) ** 5 + abs(sa) ** 5) ** (-1 / 5)                   # rounded rectangle with drawn-in sides
            pinch = 1 - 0.060 * (1 - min(1, (sq - 1) / 0.148)) 
            r = v
            h = sg * H * (1 - r ** 2.6) ** 0.62
            wob = 1 + 0.018 * math.sin(a * 9) * r ** 6
            return (A * r * ca * sq * pinch * wob, B * r * sa * sq * pinch * wob, h)
        return f
    vel = V("#C9B8F1", 0.9)
    front = surf("Front", half(1), vel, 160, 40)
    back = surf("Back", half(-1), V("#B7A3E8", 0.9), 160, 30)
    cord = K.smooth_tube("Cord", [half(1)(u, 1.0) for u in np.linspace(0, 1, 200, endpoint=False)], 0.024, gold(), closed=True)
    obs = [front, back, cord]
    for sx in (-1, 1):
        for sy in (-1, 1):
            c = Vector((sx * A * 0.985, sy * B * 0.985, 0))
            knob = ball(f"Tk{sx}{sy}", c, 0.044, gold(), seg=20)
            obs.append(knob)
            d = Vector((sx * 0.7, sy * 0.7, 0.05))
            for q in range(7):
                a = TAU * q / 7
                off = Vector((math.cos(a) * -sy * 0.022, math.cos(a) * sx * 0.022, math.sin(a) * 0.022))
                obs.append(K.smooth_tube(f"Ts{sx}{sy}{q}", [c + d * t * 0.20 + off * (0.4 + 1.6 * t) for t in np.linspace(0.12, 1, 6)], 0.012, S("#FFE3A8", 0.6)))
    top = lambda x, y: H * max(0.0, 1 - (max(abs(x) / A, abs(y) / B)) ** 2.6) ** 0.62
    moon = crescent("PMoon", 0.235, (0, 0, 0), G("#FFE9AE", 0.75, base="#FFEDBD", tag="PMoon"), depth=0.045, bite=0.60, tilt=0)
    moon.matrix_basis = Matrix.Translation((-0.09, 0.02, top(0.1, 0.05) + 0.012)) @ Matrix.Rotation(math.radians(-90), 4, "X") @ Matrix.Rotation(math.radians(22), 4, "Y")
    obs.append(moon)
    glow = [moon]
    for i, (x, y, r) in enumerate([(0.17, 0.10, 0.085), (0.31, -0.10, 0.055), (0.07, -0.16, 0.048), (-0.36, 0.16, 0.055), (-0.34, -0.17, 0.042), (0.36, 0.20, 0.040)]):
        s = K.star_mesh(f"PS{i}", r, G("#FFF3CF", 0.75, base="#FFF7E0", tag="PStar"), points=5, inner=0.52, depth=0.35)
        s.matrix_basis = Matrix.Translation((x, y, top(x, y) + 0.008)) @ Matrix.Rotation(0.5 * i, 4, "Z")
        obs.append(s)
        glow.append(s)
    for o in obs:
        o.matrix_world = tilt @ o.matrix_basis
    K.blob("Rest", [((-0.48, -0.20, 0.06), 0.25), ((-0.24, -0.30, 0.05), 0.27), ((0.03, -0.34, 0.06), 0.29), ((0.30, -0.29, 0.05), 0.27), ((0.52, -0.18, 0.06), 0.24), ((-0.70, -0.06, 0.05), 0.18), ((0.73, -0.05, 0.05), 0.18),
                    ((0.0, 0.0, 0.04), 0.30), ((0.35, 0.05, 0.04), 0.26), ((-0.35, 0.05, 0.04), 0.26)], V("#FFFFFF", 0.9), res=0.034, smooth=8)
    K.mark_emit(glow)


@item("rainbow_nectar")
def rainbow_nectar():
    """彩虹蜜露: seven soft colours in a honey jar."""
    prof = [(0, 0.03), (0.33, 0.03), (0.41, 0.075), (0.455, 0.20), (0.46, 0.50), (0.43, 0.66), (0.33, 0.755), (0.315, 0.82)]
    nectar = W.lathe("Nectar", [(0, 0.06), (0.32, 0.062), (0.385, 0.10), (0.423, 0.21), (0.428, 0.50), (0.402, 0.64), (0.35, 0.69), (0, 0.69)], 96,
                     _north_light("Rainbow", [(0.02, "#B79BF2"), (0.20, "#86B8F5"), (0.38, "#7FDCC6"), (0.55, "#C5EA98"), (0.72, "#FFE28A"), (0.86, "#FFBE8F"), (1.0, "#FF9DB4")], 0.55, 1.0))
    W.lathe("Jar", prof, 96, glassy("NectarGlass", "#FFF6EA", 0.05))
    ring("Lip", 0.325, 0.030, 0.825, S("#FFF9F0", 0.25, coat=0.6))

    def cap(u, v):                                                         # linen cover, frilled below the string
        a = TAU * u
        if v < 0.55:
            q = v / 0.55
            return (0.355 * q ** 0.8 * math.cos(a), 0.355 * q ** 0.8 * math.sin(a), 0.955 - 0.045 * q ** 3)
        q = (v - 0.55) / 0.45
        R = 0.355 + 0.005 * math.sin(q * 6) + 0.115 * max(0, q - 0.35) * (1 + 0.35 * math.sin(a * 14))
        return (R * math.cos(a), R * math.sin(a), 0.91 - 0.19 * q)
    surf("Cloth", cap, S("#FBD0DC", 0.8), 200, 40, thick=0.014)
    ring("String", 0.368, 0.014, 0.845, gold())
    bow("Bow", (0, -0.39, 0.84), 0.13, gold())
    for i in range(12):                                                    # dots on the linen
        a, r = TAU * (i * 0.618 % 1), 0.09 + 0.22 * ((i * 0.37) % 1)
        ball(f"Pd{i}", (r * math.cos(a), r * math.sin(a), 0.962 - 0.040 * (r / 0.355) ** 3), 0.021, S("#FFFFFF", 0.7), (1, 1, 0.4), 14)
    # label with a heart-shaped drop
    surf("Label", lambda u, v: (0.475 * math.sin((u - 0.5) * 1.05), -0.475 * math.cos((u - 0.5) * 1.05), 0.24 + 0.25 * v), S("#FFF8EA", 0.7), 30, 8, closed=False, thick=0.010)
    drop = surf("Drop", lambda u, v: (0.070 * math.sin(math.pi * v) ** 0.9 * (1 - 0.42 * v) * 1.25 * math.cos(TAU * u), -0.492 + 0.030 * math.sin(math.pi * v) * math.sin(TAU * u), 0.285 + 0.165 * v),
                G("#FFD27A", 0.9, base="#FFDB92", tag="Drop"), 32, 24)
    # honey dipper beside the jar
    tilt = Matrix.Translation((0.62, -0.20, 0.08)) @ Matrix.Rotation(math.radians(-14), 4, "Y")
    w = S("#D9AE82", 0.7)
    parts = [W.rcyl("DipStick", 0.026, 0.74, 0.012, (0, 0, 0.10), w, segs=24), ball("DipTop", (0, 0, 0.86), 0.042, w, seg=24)]
    parts += [W.rcyl(f"Dip{i}", r, 0.030, 0.013, (0, 0, -0.06 + 0.044 * i), w, segs=48) for i, r in enumerate((0.060, 0.088, 0.098, 0.088, 0.062))]
    honey = ball("DipHoney", (0, 0, 0.0), 0.105, _north_light("Rainbow", [], 0.5), (0.98, 0.98, 0.66), 32)
    for o in parts + [honey]:
        o.matrix_world = tilt @ o.matrix_basis
    K.mark_emit([nectar, drop, honey])


@item("glass_lantern")
def glass_lantern():
    """琉璃小夜燈: a stained-glass night light."""
    g = gold()
    W.lathe("Base", [(0, 0), (0.34, 0), (0.36, 0.03), (0.33, 0.07), (0.20, 0.11), (0.14, 0.17), (0.11, 0.26), (0.13, 0.33), (0.20, 0.375), (0.20, 0.40), (0, 0.40)], 96, S("#F9EBDD", 0.45, coat=0.3))
    ring("BaseRim", 0.350, 0.016, 0.034, g)
    ring("Waist", 0.118, 0.018, 0.255, g)
    prof = lambda v: (0.17 + 0.37 * math.sin(math.pi * (0.10 + 0.80 * v)) ** 0.9 - 0.03 * v, 0.42 + 0.66 * v)
    cols = ["#FFC1D3", "#FFDF9E", "#BFEBCB", "#B5DBFA", "#D2C0F7", "#FFD0B0", "#F7B9E0", "#C9F0E6"]
    n, rows = 8, 3
    panes = []
    for i in range(n):
        for j in range(rows):
            c = cols[(i * 3 + j * 2) % len(cols)]
            v0, v1 = j / rows, (j + 1) / rows

            def pane(u, v, i=i, v0=v0, v1=v1):
                r, z = prof(v0 + (v1 - v0) * v)
                a = TAU * (i + u) / n
                b = 1 + 0.016 * math.sin(math.pi * u) * math.sin(math.pi * v)
                return (r * b * math.cos(a), r * b * math.sin(a), z)
            panes.append(surf(f"Pane{i}{j}", pane, G(c, 1.35, base=c, tag="Pane"), 10, 8, closed=False))
    for i in range(n):
        a = TAU * i / n
        K.smooth_tube(f"Rib{i}", [(prof(v)[0] * 1.012 * math.cos(a), prof(v)[0] * 1.012 * math.sin(a), prof(v)[1]) for v in np.linspace(0, 1, 26)], 0.0125, g)
    for j in range(rows + 1):
        r, z = prof(j / rows)
        ring(f"Hoop{j}", r * 1.012, 0.017 if j in (0, rows) else 0.0125, z, g)
    r1, z1 = prof(1)
    W.lathe("Hood", [(r1 * 1.03, z1), (r1 * 0.95, z1 + 0.05), (0.10, z1 + 0.13), (0.05, z1 + 0.17), (0, z1 + 0.18)], 64, S("#C9B6F0", 0.42, coat=0.3))
    st = star("Finial", 0.115, (0, 0, z1 + 0.275), G("#FFE49A", 1.6, base="#FFE9B0", tag="Fin"), rot=(82, 0, 0), depth=0.42)
    # a chain of tiny crystals
    chain = [ball(f"Bead{i}", (0.30 + 0.022 * i, -0.34, 0.30 - 0.055 * i), 0.018 if i < 4 else 0.034, g if i < 4 else G("#BFE6FF", 1.0, tag="Bead"), (1, 1, 1.25 if i == 4 else 1), 18) for i in range(5)]
    K.smooth_tube("Arm", [(prof(0)[0] * 0.72, -0.10, 0.41), (0.25, -0.26, 0.40), (0.30, -0.34, 0.345)], 0.011, g)
    K.mark_emit(panes + [st, chain[-1]])
