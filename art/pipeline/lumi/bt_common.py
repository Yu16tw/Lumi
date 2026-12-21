"""Shared parts for the building builders: ground presets, wall mounting,
doors, windows, bushes, lanterns, flags and ribbons with seamless loops.

Everything here is real geometry for Cycles (bevelled, subdivided, GN
scattered); nothing is a flat card except cloth, which is a deformed grid.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import palette as P
from . import world as W

TAU = math.tau
UP = Vector((0, 0, 1))


# ---------------------------------------------------------------- materials
def S(hex_, rough=0.68, **kw):
    return K.stucco(f"S{hex_}{rough}", hex_, rough=rough, **kw)


def V(hex_, sheen=0.7):
    return K.velvet(f"V{hex_}{sheen}", hex_, sheen=sheen)


def G(hex_, strength=3.0, base=None, tag=""):
    return K.glow(f"G{tag}{hex_}", hex_, strength=strength, base_hex=base)


def MET(hex_, rough=0.38):
    return K.metal(f"M{hex_}{rough}", hex_, rough=rough)


GOLD = "#F2D48A"
LEAF = "#93C863"
WOOD = "#C9A184"
WOOD_DARK = "#A98068"


def gold():
    return MET(GOLD, 0.32)


# ---------------------------------------------------------------- ground
def ground(spec, seed=1, round_=False):
    """Footprint base by `geo_nodes_preset`. Returns the walkable top z."""
    n = spec["footprint_w"]
    preset = spec.get("geo_nodes_preset", "moss_flowers")
    flowers = preset in ("meadow", "moss_flowers")
    objs, z0 = K.plinth(n, seed=seed, round_=round_, flowers=flowers,
                        top_hex="#B9DC8A" if preset != "pebble_gaps" else "#9CCB72")
    top = objs[1]
    if preset == "meadow":
        K.scatter(top, "flowers", density=34 * n, seed=seed + 7, min_nz=0.7, noise_lo=0.4, scale=(0.8, 1.3))
    if preset == "pebble_gaps":
        z0 = paving(n, z0, seed, round_)
    return z0


def paving(n, z0, seed, round_=False, keep=None):
    """Pastel stone pavers with moss growing in the gaps."""
    rng = np.random.default_rng(seed + 101)
    mats = [S(h, 0.74) for h in ("#F2E8DA", "#ECE2F2", "#F6EBDD", "#E7EEF2")]
    k = 2 * n + 1
    size = (n - 0.2) / k
    half = (n - 0.2) / 2
    for i in range(k):
        for j in range(k):
            x = -half + size * (i + 0.5)
            y = -half + size * (j + 0.5)
            if round_ and math.hypot(x, y) > half - size * 0.3:
                continue
            if keep is not None and not keep(x, y):
                continue
            if rng.random() < 0.12:
                continue          # a missing paver: moss shows through
            s = size * rng.uniform(0.8, 0.9)
            K.box(f"Paver{i}_{j}", (s, s * rng.uniform(0.86, 1.0), 0.04),
                  (x + rng.uniform(-0.01, 0.01), y + rng.uniform(-0.01, 0.01), z0 + 0.004),
                  mats[int(rng.integers(0, len(mats)))], bevel=0.012, rot=(0, 0, rng.uniform(-4, 4)))
    return z0 + 0.024


# ---------------------------------------------------------------- walls
class Body:
    """A building body that other parts can be mounted on.

    round / octagon / dome: `slot` is an angle in degrees around the centre.
    box: `slot` is (face_deg, u) with face_deg 0 (+x, screen right-front) or
    -90 (-y, screen left-front) and u the offset along that face."""

    def __init__(self, kind, center, z0, H, R=0.0, hx=0.0, hy=0.0, dome_h=0.0):
        self.kind, self.c, self.z0, self.H = kind, Vector(center), z0, H
        self.R, self.hx, self.hy, self.dome_h = R, hx, hy, dome_h

    @property
    def round(self):
        return self.kind != "box"

    @property
    def top(self):
        return self.z0 + self.H

    def radius_at(self, z):
        if self.kind == "dome":
            u = min(0.97, max(0.0, z / self.dome_h))
            return self.R * math.sqrt(1 - u * u)
        return self.R

    def frame(self, slot, z, push=0.0):
        if self.round:
            th = math.radians(slot)
            n = Vector((math.cos(th), math.sin(th), 0))
            t = Vector((-math.sin(th), math.cos(th), 0))
            p = self.c + n * (self.radius_at(z) + push) + Vector((0, 0, self.z0 + z))
        else:
            face, u = slot
            th = math.radians(face)
            n = Vector((round(math.cos(th)), round(math.sin(th)), 0))
            t = Vector((-n.y, n.x, 0))
            ext = self.hx if abs(n.x) > 0.5 else self.hy
            p = self.c + n * (ext + push) + t * u + Vector((0, 0, self.z0 + z))
        rot = Matrix((t, UP, n)).transposed().to_4x4()
        return p, rot, n

    def mount(self, ob, slot, z, w, h, d=1.0, push=0.0):
        p, rot, n = self.frame(slot, z, push)
        ob.matrix_world = Matrix.Translation(p) @ rot @ Matrix.Diagonal((w, h, d, 1))
        return ob

    def outward(self, slot):
        return self.frame(slot, 0)[2]

    # default visible slots
    def door_slot(self):
        return -45 if self.round else (-90, 0.0)

    def window_slots(self, k=3):
        if getattr(self, "slots", None):
            return self.slots[:k]
        if self.round:
            return [-108, 18, -160, 62][:k]
        if k <= 2:
            return [(0, 0.0), (-90, self.hx * 0.55)][:k]
        return [(0, -self.hy * 0.45), (0, self.hy * 0.45), (-90, -self.hx * 0.55), (-90, self.hx * 0.55)][:k]


def window(body, name, slot, z, w, h, frame_m, glass_m):
    g = geo.uv_sphere(name + "Glass", r=1.0, seg=32, rings=16)
    g.data.materials.append(glass_m)
    body.mount(g, slot, z, w * 0.9, h * 0.9, 0.08, push=-0.03)
    fr = W.torus(name + "Frame", 1.0, 0.15, frame_m, segs=40, tsegs=10)
    body.mount(fr, slot, z, w, h, 0.35, push=0.0)
    sill = W.rounded_box(name + "Sill", (1, 1, 1), frame_m, bevel=0.3)
    body.mount(sill, slot, z - h - 0.05, w * 1.5, 0.1, 0.3, push=0.04)
    # four little panes: a cross of mullions
    for k, (ww, hh) in enumerate(((w * 1.7, 0.012), (0.012, h * 1.7))):
        mul = W.rounded_box(f"{name}Mull{k}", (1, 1, 1), frame_m, bevel=0.3)
        body.mount(mul, slot, z, ww, hh, 0.03, push=0.0)
    K.mark_emit(g)
    return [g, fr, sill], g


def door(body, name, slot, door_hex, frame_m, w=0.28, h=0.5, knob=True):
    dm = S(door_hex, 0.6)
    d = W.rounded_box(name, (1, 1, 1), dm, bevel=0.35)
    body.mount(d, slot, h / 2, w, h, 0.1, push=-0.02)
    top = geo.uv_sphere(name + "Top", r=1.0, seg=32, rings=16)
    top.data.materials.append(dm)
    body.mount(top, slot, h, w / 2, w * 0.43, 0.05, push=0.0)
    arch = W.torus(name + "Arch", 1.0, 0.09, frame_m, segs=40, tsegs=8)
    body.mount(arch, slot, h - 0.01, w * 0.57, w * 0.5, 0.9, push=0.01)
    # planks: two shallow grooves
    for k in (-1, 1):
        g = W.rounded_box(f"{name}Plank{k}", (1, 1, 1), S(P.mix_hex(door_hex, "#5E4B6E", 0.25), 0.6), bevel=0.3)
        body.mount(g, slot, h * 0.45, 0.01, h * 0.8, 0.02, push=0.035)
        g.location += Vector(body.frame(slot, 0)[1].col[0][:3]) * (k * w * 0.18)
    if knob:
        kb = geo.uv_sphere(name + "Knob", r=0.018, seg=12, rings=6)
        kb.data.materials.append(gold())
        body.mount(kb, slot, h * 0.45, 1, 1, 1, push=0.06)
        kb.location += Vector(body.frame(slot, 0)[1].col[0][:3]) * (w * 0.3)
    return d


def steps_from(body, slot, z0, k=3, hex_="#F1E6D8"):
    p, rot, n = body.frame(slot, 0)
    out = []
    for i in range(k):
        q = Vector((p.x, p.y, 0)) + n * (0.18 + 0.2 * i)
        out.append(W.rcyl(f"Step{i}", 0.085 - 0.006 * i, 0.04, 0.018, (q.x, q.y, z0 - 0.015), S(hex_, 0.75),
                          segs=24))
    return out


def bush(name, p, r=0.1, flowers=True, seed=1, hex_=LEAF, density=55):
    ob = K.blob(name, [(p, r), ((p[0] + r * 0.7, p[1], p[2] + r * 0.2), r * 0.75),
                       ((p[0] - r * 0.5, p[1] + r * 0.5, p[2] + r * 0.35), r * 0.75)],
                V(hex_), res=max(0.012, r * 0.2), smooth=3)
    if flowers:
        K.scatter(ob, "flowers", density=density, seed=seed, min_nz=0.0, noise_lo=0.35, scale=(0.6, 0.9))
    return ob


def flower_box(body, name, slot, z, w, seed):
    p, rot, n = body.frame(slot, z, 0.09)
    bx = W.rounded_box(name, (1, 1, 1), S("#F4CDBB", 0.7), bevel=0.25)
    body.mount(bx, slot, z, w, 0.07, 0.1, push=0.07)
    t = Vector(rot.col[0][:3])
    balls = [(tuple(p + t * (w * f) + Vector((0, 0, 0.06))), 0.05) for f in (-0.32, 0, 0.32)]
    b = K.blob(name + "Bush", balls, V(LEAF), res=0.014, smooth=3)
    K.scatter(b, "flowers", density=140, seed=seed, min_nz=0.0, noise_lo=0.3, scale=(0.55, 0.8))
    return bx


def finial_star(name, loc, hex_="#FFE8A6", r=0.09, bd=None, spin=True, strength=4.0):
    m = G(hex_, strength, base="#FFF2C8", tag=name)
    st = K.star_mesh(name, r, m, points=5, inner=0.5, depth=0.4)
    st.rotation_euler = (math.radians(90), 0, math.radians(45))
    pv = K.pivot(name + "Pivot", loc)
    st.location = loc
    K.parent([st], pv)
    K.mark_emit(st)
    if bd is not None:
        def anim(ph, pv=pv, z=loc[2]):
            if spin:
                pv.rotation_euler = (0, 0, TAU / 5 * ph)
            pv.location = (loc[0], loc[1], z + 0.02 * math.sin(TAU * ph))
        bd.anims.append(anim)
        bd.anims.append(K.breathe([m], strength, amp=0.2))
    return st


def lantern(name, loc, bd=None, hex_="#FFE3A0", frame_hex="#B9A6C9", s=1.0, hang=0.0, offset=0.0):
    """Little glass lantern: cap, glowing core, glass, ring. Optionally hangs
    from a hook and sways."""
    x, y, z = loc
    fm = MET(frame_hex, 0.45)
    gm = G(hex_, 3.2, base="#FFF1C9", tag="Lan")
    parts = [W.rcyl(name + "Base", 0.05 * s, 0.025 * s, 0.01, (x, y, z), fm, segs=20),
             W.rcyl(name + "Core", 0.034 * s, 0.09 * s, 0.015, (x, y, z + 0.02 * s), gm, segs=20),
             W.lathe(name + "Cap", [(0.06 * s, 0), (0.045 * s, 0.03 * s), (0.015 * s, 0.05 * s), (0, 0.055 * s)],
                     20, fm, (x, y, z + 0.11 * s)),
             W.torus(name + "Ring", 0.012 * s, 0.004 * s, fm, segs=12, tsegs=6)]
    parts[3].location = (x, y, z + 0.175 * s)
    parts[3].rotation_euler = (math.radians(90), 0, 0)
    for k in range(4):
        a = TAU * k / 4 + 0.4
        parts.append(K.tube(f"{name}Bar{k}", [(x + 0.046 * s * math.cos(a), y + 0.046 * s * math.sin(a), z + 0.02 * s),
                                              (x + 0.046 * s * math.cos(a), y + 0.046 * s * math.sin(a),
                                               z + 0.115 * s)], 0.005 * s, fm, res=2))
    K.mark_emit(parts[1])
    pv = None
    if hang:
        top = (x, y, z + 0.18 * s + hang)
        parts.append(K.tube(name + "Chain", [(x, y, z + 0.18 * s), top], 0.004, fm, res=2))
        pv = K.pivot(name + "Pivot", top)
        K.parent(parts, pv)
    if bd is not None:
        bd.anims.append(K.breathe([gm], 3.2, amp=0.2, offset=offset, cycles=2))
        if pv is not None:
            bd.anims.append(K.sway([pv], deg=5, axis=0, offset_step=0.3))
    return parts, pv


def chimney(name, loc, hex_, cap_m, bd, h=0.36, r=0.085, smoke=True):
    x, y, z = loc
    W.rcyl(name, r, h, 0.03, (x, y, z), S(hex_, 0.7), segs=32)
    W.rcyl(name + "Cap", r * 1.3, 0.06, 0.02, (x, y, z + h), cap_m, segs=32)
    if smoke:
        puffs, anim = K.smoke_puffs(name + "Smoke", (x, y, z + h + 0.04), k=5, height=0.75, r=0.09)
        bd.anims.append(anim)


# ---------------------------------------------------------------- cloth / ribbons
def cloth(name, w, h, mat, base_matrix, nx=14, ny=8, amp=0.05, cycles=1, k=2.2, droop=0.0, pinned="left"):
    """Rectangular cloth (flag, banner, awning) as a deformed grid. The wave is
    a travelling sine whose phase is TAU * cycles * ph, so frame N == frame 0."""
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            verts.append((w * i / nx, 0.0, -h * j / ny))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    ob = W.mesh_from(name, verts, faces, mat)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.008
    sd = ob.modifiers.new("sub", "SUBSURF")
    sd.levels = sd.render_levels = 1
    ob.matrix_world = base_matrix
    me = ob.data

    def anim(ph):
        for j in range(ny + 1):
            for i in range(nx + 1):
                u, v = i / nx, j / ny
                f = u if pinned == "left" else (v if pinned == "top" else 1.0)
                y = amp * f * math.sin(TAU * cycles * ph - k * (u if pinned == "left" else v) * math.pi)
                z = -h * v - droop * f * f
                me.vertices[j * (nx + 1) + i].co = (w * u, y, z)
        me.update()
    return ob, anim


def ribbon(name, path_fn, width, mat, n=48, amp=0.05, cycles=1):
    """A glowing ribbon (aurora, rainbow trail) along path_fn(t) -> Vector,
    rippling vertically with a seamless travelling wave."""
    verts, faces = [], []
    for i in range(n + 1):
        verts += [(0, 0, 0), (0, 0, 0)]
    for i in range(n):
        a = 2 * i
        faces.append((a, a + 2, a + 3, a + 1))
    ob = W.mesh_from(name, verts, faces, mat)
    me = ob.data

    def anim(ph):
        for i in range(n + 1):
            t = i / n
            p = path_fn(t)
            dz = amp * math.sin(TAU * (cycles * ph + 1.5 * t))
            me.vertices[2 * i].co = (p.x, p.y, p.z + dz)
            me.vertices[2 * i + 1].co = (p.x, p.y, p.z + dz + width * (0.6 + 0.4 * math.sin(TAU * (ph + t))))
        me.update()
    anim(0)
    return ob, anim


def aurora_mat(name, colors=("#9FF2D4", "#BFA8FF", "#FFB8DE"), strength=3.0):
    """Emissive gradient along the ribbon (object X), fading at the top edge."""
    if name in K._mats:
        return K._mats[name]
    m, nt, out = M._new(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].color = (*P.lin(colors[0])[:3], 1)
    els[1].color = (*P.lin(colors[-1])[:3], 1)
    els[1].position = 1.0
    if len(colors) > 2:
        e = els.new(0.5)
        e.color = (*P.lin(colors[1])[:3], 1)
    nt.links.new(sep.outputs["X"], ramp.inputs["Fac"])
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    em.inputs["Strength"].default_value = strength
    fade = nt.nodes.new("ShaderNodeMapRange")
    fade.inputs["From Min"].default_value = 0.0
    fade.inputs["From Max"].default_value = 1.0
    fade.inputs["To Min"].default_value = 0.85
    fade.inputs["To Max"].default_value = 0.1
    nt.links.new(sep.outputs["Z"], fade.inputs["Value"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(fade.outputs["Result"], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    K._mats[name] = m
    return m


# ---------------------------------------------------------------- small props
def envelope(name, loc, rot, s=1.0, hex_="#FFF6EA", seal="#E98BA6"):
    e = K.box(name, (0.12 * s, 0.085 * s, 0.012 * s), loc, S(hex_, 0.6), bevel=0.004, rot=rot)
    sl = geo.uv_sphere(name + "Seal", r=0.014 * s, seg=12, rings=6)
    sl.data.materials.append(S(seal, 0.5))
    sl.location = loc
    sl.rotation_euler = [math.radians(a) for a in rot]
    sl.scale = (1, 1, 0.4)
    return [e, sl]


def book(name, loc, rot, cover_hex, s=1.0):
    cv = K.box(name, (0.16 * s, 0.11 * s, 0.035 * s), loc, S(cover_hex, 0.6), bevel=0.006, rot=rot)
    pg = K.box(name + "Pages", (0.15 * s, 0.1 * s, 0.026 * s), loc, S("#FFF8EC", 0.8), bevel=0.003, rot=rot)
    pg.location.x += 0.006 * s
    return [cv, pg]


def bubble_mat():
    """Soap bubble: clear in the middle, a lit pastel thin-film rim (diffuse, so
    it never mirrors the dark world into black rings) and a small highlight."""
    name = "BBubble2"
    if name in K._mats:
        return K._mats[name]
    m, nt, out = M._new(name)
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    df = nt.nodes.new("ShaderNodeBsdfDiffuse")
    gl = nt.nodes.new("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.08
    gl.inputs["Color"].default_value = (1, 1, 1, 1)
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.55
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].color = (*P.lin("#C9F3FF")[:3], 1)
    els[1].color = (*P.lin("#FFD3F0")[:3], 1)
    e = els.new(0.5)
    e.color = (*P.lin("#FBF3C2")[:3], 1)
    nt.links.new(lw.outputs["Facing"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], df.inputs["Color"])
    rim = nt.nodes.new("ShaderNodeMath")
    rim.operation = "MULTIPLY"
    rim.inputs[1].default_value = 0.8
    nt.links.new(lw.outputs["Fresnel"], rim.inputs[0])
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(rim.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(df.outputs[0], mix.inputs[2])
    sc = nt.nodes.new("ShaderNodeMixShader")  # 12 % highlight layer
    sc.inputs[0].default_value = 0.12
    nt.links.new(mix.outputs[0], sc.inputs[1])
    nt.links.new(gl.outputs[0], sc.inputs[2])
    nt.links.new(sc.outputs[0], out.inputs["Surface"])
    K._mats[name] = m
    return m


def flame(name, loc, s=1.0, bd=None, offset=0.0):
    """Stylised candle / fire flame: emissive teardrop that flickers in scale
    with two incommensurate-looking but loop-periodic sines."""
    m = G("#FFC56E", 6.0, base="#FFE7B0", tag="Flame")
    f = K.blob(name, [((0, 0, 0), 0.05 * s), ((0, 0, 0.05 * s), 0.035 * s), ((0, 0, 0.09 * s), 0.018 * s)], m,
               res=0.008 * s, smooth=2)
    f.location = loc
    K.mark_emit(f)
    if bd is not None:
        def anim(ph, f=f):
            a = math.sin(TAU * (2 * ph + offset)) * 0.5 + math.sin(TAU * (3 * ph + offset * 1.7)) * 0.5
            f.scale = (1 + 0.08 * a, 1 + 0.08 * a, 1 + 0.16 * a)
            f.rotation_euler = (0.08 * math.sin(TAU * (ph + offset)), 0.06 * math.cos(TAU * (2 * ph + offset)), 0)
        bd.anims.append(anim)
    return f, m


# ---------------------------------------------------------------- generic animators
def spin(objs, turns=1.0, axis=2, offset=0.0):
    """Rotate about one axis by `turns` full turns per loop (use 1/k for a
    k-fold symmetric object to keep it slow and still seamless)."""
    base = [tuple(o.rotation_euler) for o in objs]

    def anim(ph):
        for o, b in zip(objs, base):
            r = list(b)
            r[axis] = b[axis] + TAU * turns * ph + offset
            o.rotation_euler = r
    return anim


def floaters(name, center, radius, height, mat, k=8, r=0.02, seed=3, emit=False, squash=1.0):
    """Things that rise and fade in a loop (pollen, sparkles, bubbles, petals
    falling when height < 0)."""
    rng = np.random.default_rng(seed)
    obs, data = [], []
    for i in range(k):
        o = geo.uv_sphere(f"{name}{i}", r=r * rng.uniform(0.7, 1.2), seg=12, rings=6, scale=(1, 1, squash))
        o.data.materials.append(mat)
        obs.append(o)
        a = rng.uniform(0, TAU)
        rr = radius * math.sqrt(rng.uniform(0.1, 1.0))
        data.append((center[0] + rr * math.cos(a), center[1] + rr * math.sin(a), rng.uniform(0, 1),
                     rng.uniform(0, TAU)))
    if emit:
        K.mark_emit(obs)

    def anim(ph):
        for o, (x, y, off, rot) in zip(obs, data):
            t = (ph + off) % 1.0
            s = math.sin(math.pi * t)
            o.location = (x + 0.04 * math.sin(TAU * (t + off)), y + 0.03 * math.cos(TAU * (t + off)),
                          center[2] + height * t)
            o.rotation_euler = (rot + TAU * t, 0.5 * math.sin(TAU * t), rot)
            o.scale = (max(1e-3, s),) * 3
    return obs, anim


def petal_mat(hex_="#FBC4D8"):
    return S(hex_, 0.6, sss=0.2)


def leafy(name, balls, hex_=LEAF, flowers=0, seed=1, res=None):
    """Foliage clump (metaballs) with optional GN flowers."""
    r0 = min(b[1] for b in balls)
    ob = K.blob(name, balls, V(hex_), res=res or max(0.012, r0 * 0.22), smooth=4)
    if flowers:
        K.scatter(ob, "flowers", density=flowers, seed=seed, min_nz=-0.2, noise_lo=0.35, scale=(0.7, 1.05))
    return ob


def plank_deck(name, x0, x1, y0, y1, z, mat, along="x", w=0.11, gap=0.012, rng=None):
    """Row of soft wooden planks."""
    out = []
    if along == "x":
        k = int((y1 - y0) / (w + gap))
        for i in range(k):
            y = y0 + (i + 0.5) * (w + gap)
            out.append(K.box(f"{name}{i}", (x1 - x0, w, 0.04), ((x0 + x1) / 2, y, z), mat, bevel=0.012,
                             rot=(0, 0, (rng.uniform(-1.2, 1.2) if rng is not None else 0))))
    else:
        k = int((x1 - x0) / (w + gap))
        for i in range(k):
            x = x0 + (i + 0.5) * (w + gap)
            out.append(K.box(f"{name}{i}", (w, y1 - y0, 0.04), (x, (y0 + y1) / 2, z), mat, bevel=0.012,
                             rot=(0, 0, (rng.uniform(-1.2, 1.2) if rng is not None else 0))))
    return out


def face_cam(ob):
    """Turn an XZ-plane prop (stars, crescents, signs) toward the camera."""
    ob.rotation_euler = (math.radians(90), 0, math.radians(45))
    return ob


def wood():
    return S(WOOD, 0.8, shade_hex="#7E5A4A")


def wood_dark():
    return S(WOOD_DARK, 0.8, shade_hex="#6A4A3E")


def stone(hex_="#EDE3D6"):
    return S(hex_, 0.74, shade_hex="#A99AC9")


def rock_ring(name, center, R, k, z, r=0.1, hex_="#E4DAD0", seed=3, moss=True):
    rng = np.random.default_rng(seed)
    balls = []
    for i in range(k):
        a = TAU * i / k + rng.uniform(-0.1, 0.1)
        rr = r * rng.uniform(0.8, 1.25)
        balls.append(((center[0] + R * math.cos(a), center[1] + R * math.sin(a), z + rr * 0.35), rr,
                      (1.2, 1.0, 0.75)))
    ob = K.blob(name, balls, stone(hex_), res=r * 0.18, smooth=3)
    if moss:
        K.scatter(ob, "moss", density=160, seed=seed, min_nz=0.3, noise_lo=0.5, scale=(0.5, 0.85))
    return ob
