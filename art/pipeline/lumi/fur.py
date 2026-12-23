"""LUMI fur system.

Strands are generated with numpy (fully deterministic per seed) and stored in a
Blender hair-curves object that Cycles renders as real 3D hair.

Look rules (see docs/ART_BIBLE.md, "Fur"):
  * two layers: a dense short undercoat (volume, no gaps) + a longer guard coat
    that forms soft, rounded tufts (clumps).
  * root darker -> tip lighter, so every tuft reads with depth on a phone screen.
  * tips taper to almost nothing; never stiff, never needle-sharp.
"""
from dataclasses import dataclass, field
from typing import Callable, Optional

import bpy
import numpy as np
from scipy.spatial import cKDTree

from . import candy, geo
from . import palette as P


@dataclass
class Groom:
    count: int = 60000
    length: float = 0.25
    length_var: float = 0.25
    segments: int = 8
    radius_root: float = 0.0035
    radius_tip: float = 0.0002
    lift: float = 0.75          # 1 = strands stand straight out, 0 = lie flat
    bend: float = 0.6           # extra bend (radians) towards comb along strand
    comb: Callable = None       # f(pos, nrm) -> (N,3) desired flow direction
    gravity: float = 0.0
    frizz: float = 0.12         # random tip jitter (fraction of length)
    curl_amp: float = 0.0
    curl_freq: float = 1.5
    clump: float = 0.55         # 0..1 how much tips gather into tufts
    clump_shape: float = 1.6    # >1 keeps roots separate, tips together
    clump_size: float = 0.08    # average tuft spacing (world units)
    clump2: float = 0.25        # secondary small clumps
    clump2_size: float = 0.03
    density: Optional[Callable] = None   # f(pos,nrm)->0..1 (rejection mask)
    length_fn: Optional[Callable] = None  # f(pos,nrm)->length factor
    color_fn: Optional[Callable] = None   # f(pos,nrm,rng)->(root(N,3), tip(N,3))
    glow_fn: Optional[Callable] = None    # f(pos,nrm)->0..1 tip glow
    lift_fn: Optional[Callable] = None    # f(pos,nrm)->per-strand lift override
    seed: int = 1
    min_len: float = 0.004


def _tangent_basis(n):
    a = np.where(np.abs(n[:, 2:3]) < 0.9, np.array([[0, 0, 1.0]]), np.array([[1.0, 0, 0]]))
    t1 = np.cross(n, a)
    t1 /= np.linalg.norm(t1, axis=1, keepdims=True) + 1e-12
    t2 = np.cross(n, t1)
    return t1, t2


def _normalize(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


def strands(pos, nrm, g: Groom, rng):
    """Compute strand points. Returns (P (N,K,3), radius (N,K), keep mask, lengths)."""
    N = len(pos)
    K = g.segments
    t = np.linspace(0, 1, K)

    # --- length ---------------------------------------------------------
    L = g.length * (1.0 + g.length_var * (rng.random(N) * 2 - 1))
    if g.length_fn is not None:
        L *= g.length_fn(pos, nrm)

    # --- flow direction (comb) in tangent plane ------------------------
    if g.comb is not None:
        c = g.comb(pos, nrm)
    else:
        c = np.tile(np.array([[0, 0, -1.0]]), (N, 1))
    c = c - (np.sum(c * nrm, axis=1, keepdims=True)) * nrm
    bad = np.linalg.norm(c, axis=1) < 1e-4
    t1, t2 = _tangent_basis(nrm)
    c[bad] = t1[bad]
    c = _normalize(c)

    # --- build the centre-line by integrating a bending direction ------
    lift = g.lift_fn(pos, nrm) if g.lift_fn is not None else g.lift
    phi0 = (1.0 - lift) * (np.pi / 2) + rng.normal(0, 0.12, N)
    phi = phi0[:, None] + g.bend * t[None, :] ** 1.3
    phi = np.clip(phi, 0, np.pi * 0.95)
    d = np.cos(phi)[..., None] * nrm[:, None, :] + np.sin(phi)[..., None] * c[:, None, :]
    seg = (L / (K - 1))[:, None, None]
    steps = d * seg
    steps[:, 0, :] = 0
    Pts = pos[:, None, :] + np.cumsum(steps, axis=1)

    # gravity (sag grows with t^2)
    if g.gravity:
        Pts[:, :, 2] -= g.gravity * L[:, None] * t[None, :] ** 2

    # frizz: per-strand random offset, grows towards tip
    if g.frizz:
        jitter = rng.normal(0, 1, (N, 3)) * (g.frizz * L)[:, None]
        Pts += jitter[:, None, :] * (t[None, :, None] ** 1.5)

    # curl: helical wobble around the strand
    if g.curl_amp:
        ph = rng.random(N) * 2 * np.pi
        ang = 2 * np.pi * g.curl_freq * t[None, :] + ph[:, None]
        amp = (g.curl_amp * L)[:, None] * t[None, :]
        Pts += (np.cos(ang) * amp)[..., None] * t1[:, None, :] + (np.sin(ang) * amp)[..., None] * t2[:, None, :]

    # --- clumping: tips gather into soft tufts -------------------------
    def clump(Pts, strength, size, shape, rng):
        if strength <= 0:
            return Pts
        area_guess = max(len(pos) * 1e-6, 1e-6)
        # number of guides from desired tuft spacing (approx via bbox area)
        ext = pos.max(0) - pos.min(0)
        surf = 2 * (ext[0] * ext[1] + ext[1] * ext[2] + ext[0] * ext[2]) * 0.6
        M = int(np.clip(surf / (size * size), 8, N // 3))
        gi = rng.choice(N, size=M, replace=False)
        tree = cKDTree(pos[gi])
        _, nn = tree.query(pos, k=1)
        guide = Pts[gi][nn]
        # each strand gets its own strength jitter for organic variety
        s = strength * (0.7 + 0.6 * rng.random(N))
        f = (t[None, :] ** shape) * s[:, None]
        # move towards guide shape but keep own root
        target = guide - guide[:, :1, :] + Pts[:, :1, :]
        tip_pull = guide - target
        out = Pts + (target - Pts) * (t[None, :, None] * 0.3) * s[:, None, None]
        out = out + tip_pull * f[..., None]
        return out

    Pts = clump(Pts, g.clump, g.clump_size, g.clump_shape, rng)
    Pts = clump(Pts, g.clump2, g.clump2_size, max(1.0, g.clump_shape - 0.4), rng)

    rad = g.radius_root * (1 - t[None, :]) ** 0.7 + g.radius_tip * t[None, :]
    rad = np.broadcast_to(rad, (N, K)).copy()
    rad *= (0.75 + 0.5 * rng.random(N))[:, None]
    keep = L > g.min_len
    return Pts, rad, keep, L


def grow(surface_ob, g: Groom, name, material, parent=None, extra_mask=None):
    """Grow fur on `surface_ob` (world space) and return the hair object."""
    if candy.on():
        g = candy.groom(g)
    rng = np.random.default_rng(g.seed)
    co, nrm, tri = geo.mesh_arrays(surface_ob, world=True)
    # oversample then reject by density mask
    over = 1.0 if g.density is None else 1.6
    pos, n, area = geo.sample_surface(co, nrm, tri, int(g.count * over), rng)
    if g.density is not None:
        w = np.clip(g.density(pos, n), 0, 1)
        if extra_mask is not None:
            w = w * np.clip(extra_mask(pos, n), 0, 1)
        keep = rng.random(len(pos)) < w
        pos, n = pos[keep], n[keep]
        if len(pos) > g.count:
            sel = rng.choice(len(pos), g.count, replace=False)
            pos, n = pos[sel], n[sel]
    Pts, rad, keep, L = strands(pos, n, g, rng)
    Pts, rad, pos, n = Pts[keep], rad[keep], pos[keep], n[keep]
    N, K = rad.shape

    if g.color_fn is not None:
        root, tip = g.color_fn(pos, n, rng)
    else:
        root = np.tile(np.array([[0.8, 0.8, 0.8]]), (N, 1))
        tip = np.ones((N, 3))
    glow = g.glow_fn(pos, n) if g.glow_fn is not None else np.zeros(N)

    return make_curves(name, Pts, rad, root, tip, glow, material, parent)


def make_curves(name, Pts, rad, root, tip, glow, material, parent=None):
    N, K = rad.shape
    cv = bpy.data.hair_curves.new(name)
    cv.add_curves([K] * N)
    cv.position_data.foreach_set("vector", Pts.reshape(-1).astype(np.float32))
    ra = cv.attributes.get("radius") or cv.attributes.new("radius", "FLOAT", "POINT")
    ra.data.foreach_set("value", rad.reshape(-1).astype(np.float32))
    _set_curve_color(cv, "root_col", root)
    _set_curve_color(cv, "tip_col", tip)
    ga = cv.attributes.new("glow", "FLOAT", "CURVE")
    ga.data.foreach_set("value", np.asarray(glow, dtype=np.float32))
    try:
        cv.set_types(type="CATMULL_ROM")
    except Exception:
        pass
    cv.materials.append(material)
    ob = bpy.data.objects.new(name, cv)
    geo.link(ob)
    if parent is not None:
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()
    ob["strands"] = int(N)
    return ob


def lock(name, spine, count, root_radius, material, root_hex, tip_hex, seed=7,
         radius_root=0.004, radius_tip=0.0003, taper=1.2, tip_spread=0.15, frizz=0.04,
         segments=12, parent=None, glow=0.0, twist=0.0):
    """A sculpted lock of fur that follows a spine (curl tufts, swirls, tails).

    spine: list of 3D points from root to tip. Strands start spread over a disk
    of `root_radius` and converge towards the spine as they approach the tip,
    which gives a soft, pointed, hand-groomed lock.
    """
    rng = np.random.default_rng(seed)
    sp = np.array(spine, dtype=np.float64)
    # resample spine uniformly along its length
    seglen = np.linalg.norm(np.diff(sp, axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seglen)]) / max(seglen.sum(), 1e-9)
    t = np.linspace(0, 1, segments)
    S = np.stack([np.interp(t, s, sp[:, i]) for i in range(3)], axis=1)
    tang = np.gradient(S, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True) + 1e-12
    # parallel-transport frames along the spine
    a = np.array([0, 0, 1.0]) if abs(tang[0, 2]) < 0.9 else np.array([1.0, 0, 0])
    n1 = np.cross(tang[0], a); n1 /= np.linalg.norm(n1)
    frames = []
    for i in range(segments):
        n1 = n1 - tang[i] * (n1 @ tang[i]); n1 /= np.linalg.norm(n1) + 1e-12
        n2 = np.cross(tang[i], n1)
        frames.append((n1.copy(), n2.copy()))
    F1 = np.array([f[0] for f in frames]); F2 = np.array([f[1] for f in frames])
    ang = rng.random(count) * 2 * np.pi
    rr = np.sqrt(rng.random(count)) * root_radius
    ox, oy = np.cos(ang) * rr, np.sin(ang) * rr
    shrink = (1 - t) ** taper
    tw = twist * t
    c, si = np.cos(tw), np.sin(tw)
    X = ox[:, None] * c[None] - oy[:, None] * si[None]
    Y = ox[:, None] * si[None] + oy[:, None] * c[None]
    X = X * shrink[None] + rng.normal(0, tip_spread * root_radius, (count, 1)) * t[None] ** 2
    Y = Y * shrink[None] + rng.normal(0, tip_spread * root_radius, (count, 1)) * t[None] ** 2
    P = S[None] + X[..., None] * F1[None] + Y[..., None] * F2[None]
    total = seglen.sum()
    P += rng.normal(0, frizz * total, (count, 1, 3)) * (t[None, :, None] ** 2)
    # individual strands are slightly shorter than the spine
    cut = 0.75 + 0.25 * rng.random(count)
    for i in range(count):
        k = cut[i]
        if k < 0.999:
            tt = t * k
            P[i] = np.stack([np.interp(tt, t, P[i][:, j]) for j in range(3)], axis=1)
    rad = (radius_root * (1 - t) ** 0.8 + radius_tip * t)[None].repeat(count, 0)
    root = np.tile(np.array(P_lin(root_hex))[None], (count, 1))
    tip = np.tile(np.array(P_lin(tip_hex))[None], (count, 1))
    g = np.full(count, glow)
    return make_curves(name, P, rad, root, tip, g, material, parent)


def P_lin(h):
    return P.lin3(h)


def _set_curve_color(cv, name, rgb):
    N = len(rgb)
    a = cv.attributes.new(name, "FLOAT_COLOR", "CURVE")
    rgba = np.concatenate([rgb, np.ones((N, 1))], axis=1).astype(np.float32)
    a.data.foreach_set("color", rgba.reshape(-1))


# ---------------------------------------------------------------------------
# Colour helpers for grooms (return linear RGB arrays)
# ---------------------------------------------------------------------------
def solid(hex_root, hex_tip, var=0.06):
    r = np.array(P.lin3(hex_root))
    t = np.array(P.lin3(hex_tip))

    def fn(pos, nrm, rng):
        N = len(pos)
        k = 1 + rng.normal(0, var, (N, 1))
        return np.clip(r[None] * k, 0, 1), np.clip(t[None] * (1 + rng.normal(0, var * 0.5, (N, 1))), 0, 1)
    return fn


def lerp_cols(a, b, w):
    return a * (1 - w[:, None]) + b * w[:, None]


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0 + 1e-12), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------
# Material
# ---------------------------------------------------------------------------
def fur_material(name, roughness=0.32, radial=0.75, coat=0.15, tip_power=0.8,
                 glow_color=None, glow_strength=0.0, tip_alpha=0.0, sheen=0.25, ambient=0.12, point=False):
    """Stylised pastel fur: Principled Hair (direct colouring) for the soft
    sheen + a little diffuse so pastel colours stay creamy instead of glassy."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    hi = nt.nodes.new("ShaderNodeHairInfo")
    a_root = nt.nodes.new("ShaderNodeAttribute"); a_root.attribute_name = "root_col"
    a_tip = nt.nodes.new("ShaderNodeAttribute"); a_tip.attribute_name = "tip_col"
    a_glow = nt.nodes.new("ShaderNodeAttribute"); a_glow.attribute_name = "glow"
    pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"
    pw.inputs[1].default_value = tip_power
    nt.links.new(hi.outputs["Intercept"], pw.inputs[0])
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    nt.links.new(pw.outputs[0], mix.inputs["Factor"])
    nt.links.new(a_root.outputs["Color"], mix.inputs["A"])
    nt.links.new(a_tip.outputs["Color"], mix.inputs["B"])

    # per-strand brightness variation
    rv = nt.nodes.new("ShaderNodeMapRange")
    v0, v1 = candy.STRAND if candy.on() else (0.92, 1.06)
    rv.inputs["To Min"].default_value = v0
    rv.inputs["To Max"].default_value = v1
    nt.links.new(hi.outputs["Random"], rv.inputs["Value"])
    mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    for i in range(3):
        nt.links.new(rv.outputs[0], comb.inputs[i])
    nt.links.new(mix.outputs["Result"], mul.inputs["A"])
    nt.links.new(comb.outputs[0], mul.inputs["B"])
    if point:                                  # colours fitted to the reference, one per hair point
        a_pt = nt.nodes.new("ShaderNodeAttribute")
        a_pt.attribute_name = "pt_col"
        nt.links.new(a_pt.outputs["Color"], mul.inputs["A"])
    col = mul.outputs["Result"]

    hair = nt.nodes.new("ShaderNodeBsdfHairPrincipled")
    hair.parametrization = "COLOR"
    nt.links.new(col, hair.inputs["Color"])
    hair.inputs["Roughness"].default_value = roughness
    hair.inputs["Radial Roughness"].default_value = radial
    hair.inputs["Coat"].default_value = coat
    hair.inputs["IOR"].default_value = 1.55
    if "Random Roughness" in hair.inputs:
        hair.inputs["Random Roughness"].default_value = 0.15

    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    nt.links.new(col, diff.inputs["Color"])
    sh = nt.nodes.new("ShaderNodeMixShader")
    sh.inputs[0].default_value = sheen  # amount of diffuse "creaminess"
    nt.links.new(hair.outputs[0], sh.inputs[1])
    nt.links.new(diff.outputs[0], sh.inputs[2])
    last = sh.outputs[0]

    if ambient > 0:
        # stylised "multiple scattering": pastel fur keeps glowing from within
        # instead of going grey in the crevices between tufts.
        amb = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(col, amb.inputs["Color"])
        ip = nt.nodes.new("ShaderNodeMath"); ip.operation = "POWER"
        ip.inputs[1].default_value = 0.5
        nt.links.new(hi.outputs["Intercept"], ip.inputs[0])
        am = nt.nodes.new("ShaderNodeMapRange")
        am.inputs["To Min"].default_value = ambient * 0.6
        am.inputs["To Max"].default_value = ambient
        nt.links.new(ip.outputs[0], am.inputs["Value"])
        nt.links.new(am.outputs[0], amb.inputs["Strength"])
        add0 = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(last, add0.inputs[0])
        nt.links.new(amb.outputs[0], add0.inputs[1])
        last = add0.outputs[0]

    if glow_color is not None and glow_strength > 0:
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = P.lin(glow_color)
        gp = nt.nodes.new("ShaderNodeMath"); gp.operation = "POWER"
        gp.inputs[1].default_value = 2.5
        nt.links.new(hi.outputs["Intercept"], gp.inputs[0])
        gm = nt.nodes.new("ShaderNodeMath"); gm.operation = "MULTIPLY"
        nt.links.new(gp.outputs[0], gm.inputs[0])
        nt.links.new(a_glow.outputs["Fac"], gm.inputs[1])
        gs = nt.nodes.new("ShaderNodeMath"); gs.operation = "MULTIPLY"
        gs.inputs[1].default_value = glow_strength
        nt.links.new(gm.outputs[0], gs.inputs[0])
        nt.links.new(gs.outputs[0], em.inputs["Strength"])
        add = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(last, add.inputs[0])
        nt.links.new(em.outputs[0], add.inputs[1])
        last = add.outputs[0]

    if tip_alpha > 0:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 0.55
        mr.inputs["From Max"].default_value = 1.0
        mr.inputs["To Min"].default_value = 0.0
        mr.inputs["To Max"].default_value = tip_alpha
        nt.links.new(hi.outputs["Intercept"], mr.inputs["Value"])
        ms = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(mr.outputs[0], ms.inputs[0])
        nt.links.new(last, ms.inputs[1])
        nt.links.new(tr.outputs[0], ms.inputs[2])
        last = ms.outputs[0]

    nt.links.new(last, out.inputs["Surface"])
    return m
