"""LUMI look v2 ("ultra"): the parts shared by all six creatures.

* Face2      two-layer eyes: an inner gradient iris with a depth-parallax pupil
             under a separate clear cornea shell, plus nostrils.
* velvet()   skin with subsurface scattering and a fine velvet grain.
* flyaways() third fur layer: ultra-fine, softly curled, translucent strands.
* bursts()   comb field that breaks a groom into small star-shaped tufts.
* lights()   studio with real light/shadow modelling and strong back rims.
* Sway       secondary motion: fur tips, ears and tails follow the body late.

Everything here is additive; the building pipeline keeps using lumi.materials,
lumi.fur and lumi.scene unchanged.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector
from scipy.spatial import cKDTree

from . import face as F
from . import fur, geo
from . import materials as M
from . import palette as P
from . import scene

RIM_GROUP = "emit"       # light group written to the paired emit_XX layer


# ---------------------------------------------------------------------------
# node helper
# ---------------------------------------------------------------------------
class N:
    def __init__(self, name):
        self.m, self.nt, self.out = M._new(name)

    def add(self, kind, **kw):
        n = self.nt.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def link(self, a, b):
        self.nt.links.new(a, b)

    def math(self, op, a, b=None, clamp=False):
        n = self.add("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def ramp(self, fac, stops, interp="EASE"):
        n = self.add("ShaderNodeValToRGB")
        cr = n.color_ramp
        cr.interpolation = interp
        while len(cr.elements) < len(stops):
            cr.elements.new(0.5)
        for e, (p, c) in zip(cr.elements, stops):
            e.position = p
            e.color = P.lin(c) if isinstance(c, str) else (c, c, c, 1)
        self.link(fac, n.inputs["Fac"])
        return n.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        n = self.add("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        for s, v in (("Factor", fac), ("A", a), ("B", b)):
            if isinstance(v, str):
                n.inputs[s].default_value = P.lin(v)
            elif isinstance(v, (int, float)):
                n.inputs[s].default_value = v
            else:
                self.link(v, n.inputs[s])
        return n.outputs["Result"]


# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------
def velvet(name, color, attr=None, grain=0.35, scale=170.0, sss=0.35, sss_radius=(0.5, 0.35, 0.6),
           sheen=0.5, sheen_tint="#FFFFFF", rough=0.62, bump=0.0035):
    """Soft matte skin with a fine velvet grain; never glossy."""
    if name in M._cache:
        return M._cache[name]
    g = N(name)
    b = g.add("ShaderNodeBsdfPrincipled")
    tc = g.add("ShaderNodeTexCoord")
    nz = g.add("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 3.0
    g.link(tc.outputs["Object"], nz.inputs["Vector"])
    if attr:
        a = g.add("ShaderNodeAttribute", attribute_name=attr)
        base = a.outputs["Color"]
    else:
        base = color
    speck = g.ramp(nz.outputs["Fac"], ((0.32, 0.12), (0.70, 0.90)), "LINEAR")
    g.link(g.mix(grain, base, speck, "SOFT_LIGHT"), b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.22
    b.inputs["Subsurface Weight"].default_value = sss
    b.inputs["Subsurface Radius"].default_value = sss_radius
    b.inputs["Subsurface Scale"].default_value = 0.06
    b.inputs["Sheen Weight"].default_value = sheen
    b.inputs["Sheen Tint"].default_value = P.lin(sheen_tint)
    b.inputs["Sheen Roughness"].default_value = 0.45
    if bump:
        bp = g.add("ShaderNodeBump")
        bp.inputs["Strength"].default_value = 0.35
        bp.inputs["Distance"].default_value = bump
        g.link(nz.outputs["Fac"], bp.inputs["Height"])
        g.link(bp.outputs[0], b.inputs["Normal"])
    g.link(b.outputs[0], g.out.inputs["Surface"])
    M._cache[name] = g.m
    return g.m


def iris_mat(name, s):
    """Inner eye layer. Object XY of the flattened ball is the eye disc; the
    pupil is shifted against the view so it reads as sitting deeper."""
    if name in M._cache:
        return M._cache[name]
    g = N(name)
    tc = g.add("ShaderNodeTexCoord")
    sep = g.add("ShaderNodeSeparateXYZ")
    g.link(tc.outputs["Object"], sep.inputs[0])
    x, y = sep.outputs["X"], sep.outputs["Y"]
    r = g.math("SQRT", g.math("ADD", g.math("MULTIPLY", x, x), g.math("MULTIPLY", y, y)))
    # iris: dark under the upper lid, bright crescent of light at the bottom
    vy = g.add("ShaderNodeMapRange")
    vy.inputs["From Min"].default_value = 0.75
    vy.inputs["From Max"].default_value = -0.85
    g.link(y, vy.inputs["Value"])
    grad = g.ramp(vy.outputs["Result"], ((0.0, P.mix_hex(s.iris, "#05050E", 0.7)), (0.5, s.iris),
                                         (1.0, s.iris_light)))
    # fine radial fibres
    ang = g.math("ARCTAN2", y, x)
    cmb = g.add("ShaderNodeCombineXYZ")
    g.link(g.math("MULTIPLY", ang, 7.0), cmb.inputs[0])
    g.link(g.math("MULTIPLY", r, 1.2), cmb.inputs[1])
    nz = g.add("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.2
    nz.inputs["Detail"].default_value = 4.0
    g.link(cmb.outputs[0], nz.inputs["Vector"])
    fib = g.ramp(nz.outputs["Fac"], ((0.32, 0.12), (0.68, 0.88)), "LINEAR")
    iris = g.mix(getattr(s, "fibre", 0.45), grad, fib, "OVERLAY")
    pr = s.pupil_r
    if pr > 0:
        iris = g.mix(g.ramp(r, ((pr - 0.05, 1.0), (pr + 0.035, 0.0))), iris, s.pupil)
    limbus = g.ramp(r, ((s.iris_r - 0.16, 0.0), (s.iris_r, 1.0)))
    col = g.mix(limbus, iris, s.ring)
    b = g.add("ShaderNodeBsdfPrincipled")
    g.link(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.45
    b.inputs["Specular IOR Level"].default_value = 0.1
    g.link(col, b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = getattr(s, "iris_glow", 0.35)
    g.link(b.outputs[0], g.out.inputs["Surface"])
    M._cache[name] = g.m
    return g.m


def cornea_mat(name="Cornea", strength=1.0):
    """Outer eye layer: a clear glass shell (Fresnel gloss over transparent)."""
    if name in M._cache:
        return M._cache[name]
    g = N(name)
    fr = g.add("ShaderNodeFresnel")
    fr.inputs["IOR"].default_value = 1.38
    gl = g.add("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.16
    tr = g.add("ShaderNodeBsdfTransparent")
    mx = g.add("ShaderNodeMixShader")
    g.link(g.math("MULTIPLY", fr.outputs[0], strength, clamp=True), mx.inputs[0])
    g.link(tr.outputs[0], mx.inputs[1])
    g.link(gl.outputs[0], mx.inputs[2])
    g.link(mx.outputs[0], g.out.inputs["Surface"])
    M._cache[name] = g.m
    return g.m


# ---------------------------------------------------------------------------
# face
# ---------------------------------------------------------------------------
class Face2(F.Face):
    """Face with a two-layer eye. Positions come from the same FaceSpec for
    every view, pose and expression, so the eyes can never drift."""

    def __init__(self, spec, surface, nostrils=None, hi_tint="#DDF6FF", **eye):
        for k, v in eye.items():
            setattr(spec, k, v)
        self.nostrils = nostrils
        self.hi_tint = hi_tint
        super().__init__(spec, surface)

    def eyes(self, state="open", lid=0.0, lid_tilt=0.0, look=(0, 0), sparkle=False):
        s = self.s
        iris = iris_mat(f"Iris_{s.name}", s)
        cornea = cornea_mat()
        hi = M.emissive(f"Hi_{s.name}", "#FFFFFF", strength=1.15)
        hi2 = M.emissive(f"Hi2_{s.name}", self.hi_tint, strength=1.0)
        for side in (-1, 1):
            center, rot, rot_look, S, r = self.eye_matrix(side, look)
            self.features.append((center, r * max(s.eye_sx, s.eye_sy) * 1.02, r * 2.0))
            if state in ("happy", "sleep"):
                self._closed_eye(side, state)
                continue
            if state == "wide":
                S = S @ Matrix.Diagonal((1.06, 1.1, 1.0))
            T = Matrix.Translation(center)
            ball = geo.uv_sphere(f"Eye_{side}", r=1.0, seg=64, rings=32)
            ball.matrix_world = T @ (rot_look @ S).to_4x4()
            ball.data.materials.append(iris)
            self._add(ball)
            shell = geo.uv_sphere(f"Cornea_{side}", r=1.0, seg=64, rings=32)
            shell.matrix_world = T @ (rot @ S @ Matrix.Diagonal((1.03, 1.03, 1.22))).to_4x4()
            shell.data.materials.append(cornea)
            shell.visible_shadow = False
            shell.visible_diffuse = False
            self._add(shell)
            hl = [tuple(h) for h in s.highlights]
            if sparkle:
                hl += [(0.10, 0.50, 0.08), (-0.44, -0.2, 0.06)]
            for i, h in enumerate(hl):
                hx, hy, hs = h[:3]
                stretch = h[3] if len(h) > 3 else 1.15
                hz = math.sqrt(max(0.0, 1 - hx * hx - hy * hy))
                p = T @ (rot @ S).to_4x4() @ Vector((hx, hy, hz * 1.24))
                if s.star_highlight and i < 3:
                    o = F.star_mesh(f"Hi_{side}_{i}", r * hs * 1.7, points=4, inner=0.27)
                else:
                    o = geo.uv_sphere(f"Hi_{side}_{i}", r=1.0, seg=24, rings=12)
                    o.scale = (r * hs, r * hs * stretch, r * hs * 0.18)
                o.location = p
                o.rotation_euler = rot.to_euler()
                o.data.materials.append(hi if i else hi2)
                F._camera_only(o)
                self._add(o)
            if state == "half" or lid > 0:
                self._lid(side, center, rot, S @ Matrix.Diagonal((1.04, 1.04, 1.2)),
                          max(lid, 0.45 if state == "half" else lid), lid_tilt)
            elif s.lashes:
                self._lash_line(side, center, rot, S, cover=0.0, tilt=0)

    def _closed_eye(self, side, state):
        lw, self.s.line_w = self.s.line_w, self.s.line_w * 1.55      # readable at 48 px
        super()._closed_eye(side, state)
        self.s.line_w = lw

    def mouth(self, kind="smile"):
        if kind != "wflat":
            return super().mouth(kind)
        s = self.s                                   # wide, shallow "w"
        w, y0 = s.mouth_w * s.mouth_scale, s.mouth_y
        lobe = lambda t: -0.20 * math.sin(math.pi * t) ** 0.8
        half = [(1 - t, lobe(t) + 0.03 * (1 - t)) for t in np.linspace(0, 1, 8)]
        for side in (-1, 1):
            pts = [(side * x * w, y0 + y * w) for x, y in half]
            self.stroke(f"Mouth{side}", pts, s.line_w, self.mat_ink, taper=False,
                        radii=[0.55 + 0.45 * math.sin(math.pi * min(1, i / 7 + 0.15)) for i in range(8)])
        self.features.append((self.on_face(0, y0)[0], w * 1.15, w * 2.2))

    def nose(self):
        super().nose()
        if self.nostrils:
            x, y, r = self.nostrils
            for side in (-1, 1):
                loc, nrm = self.on_face(side * x, y)
                o = geo.uv_sphere(f"Nostril{side}", r=1.0, seg=16, rings=8)
                q = nrm.to_track_quat("Z", "Y").to_matrix().to_4x4()
                o.matrix_world = Matrix.Translation(loc) @ q @ Matrix.Diagonal((r * 1.25, r * 0.8, r * 0.35, 1))
                o.data.materials.append(self.mat_ink)
                o.visible_shadow = False
                self._add(o)


# ---------------------------------------------------------------------------
# fur
# ---------------------------------------------------------------------------
def bursts(flow, radius, size, amount, seed):
    """Comb = `flow` + directions radiating from random cell centres, which
    splits the coat into small star-shaped tufts instead of parallel needles."""
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(4000, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    M_ = max(12, int(4 * math.pi * radius ** 2 / size ** 2))
    cells = d[:M_]
    tree = cKDTree(cells)

    def fn(p, n):
        f = flow(p, n)
        f = f / (np.linalg.norm(f, axis=1, keepdims=True) + 1e-9)
        _, i = tree.query(n)
        v = n - cells[i]
        v = v / (np.linalg.norm(v, axis=1, keepdims=True) + 1e-9)
        return f + v * amount
    return fn


def flyaways(surface, name, count, length, color_fn, density=None, length_fn=None, comb=None,
             curl=0.09, freq=1.2, radius=0.0011, seed=901, lift=0.88, material=None):
    g = fur.Groom(count=count, length=length, length_var=0.45, segments=10, lift=lift, bend=0.35,
                  comb=comb, frizz=0.12, curl_amp=curl, curl_freq=freq, clump=0.0, clump2=0.0,
                  radius_root=radius, radius_tip=0.00015, density=density, length_fn=length_fn,
                  color_fn=color_fn, seed=seed)
    return fur.grow(surface, g, name, material)


def tufts(surface_ob, name, material, count, strands, length, spread, comb, color_fn, density=None,
          length_fn=None, lift_fn=None, lift=0.7, bend=0.5, segments=9, radius=0.0026, tip_gather=0.92,
          jitter=0.10, splay=0.0, seed=71):
    """Hand-groomed pointed tufts: each one is a small fan of strands whose
    roots spread over a disc and whose tips meet in one soft point.
    `splay` opens the tips again a little (feathery ends)."""
    rng = np.random.default_rng(seed)
    co, nrm, tri = geo.mesh_arrays(surface_ob, world=True)
    pos, n, _ = geo.sample_surface(co, nrm, tri, count * 3, rng)
    if density is not None:
        k = rng.random(len(pos)) < np.clip(density(pos, n), 0, 1)
        pos, n = pos[k], n[k]
    # keep tufts evenly spaced: greedy thinning on a jittered grid order
    tree = cKDTree(pos)
    area = 4 * np.pi * np.mean(np.linalg.norm(pos - pos.mean(0), axis=1)) ** 2
    rad = 0.62 * math.sqrt(area / max(count, 1))
    alive = np.ones(len(pos), bool)
    for i in range(len(pos)):
        if alive[i]:
            for j in tree.query_ball_point(pos[i], rad):
                if j > i:
                    alive[j] = False
    pos, n = pos[alive][:count], n[alive][:count]
    T = len(pos)
    L = length * (1 + rng.normal(0, 0.16, T)).clip(0.55, 1.5)
    if length_fn is not None:
        L = L * length_fn(pos, n)
    ok = L > 0.012
    pos, n, L = pos[ok], n[ok], L[ok]
    T = len(pos)
    c = comb(pos, n)
    c = c - (c * n).sum(1, keepdims=True) * n
    c = c / (np.linalg.norm(c, axis=1, keepdims=True) + 1e-9)
    side = np.cross(n, c)
    c = c + side * rng.normal(0, 0.28, (T, 1))
    c = c / (np.linalg.norm(c, axis=1, keepdims=True) + 1e-9)
    lf = lift_fn(pos, n) if lift_fn is not None else np.full(T, lift)
    K = segments
    t = np.linspace(0, 1, K)
    phi = ((1 - lf) * np.pi / 2 + rng.normal(0, 0.08, T))[:, None] + bend * t[None] ** 1.2
    d = np.cos(phi)[..., None] * n[:, None] + np.sin(phi)[..., None] * c[:, None]
    st = d * (L / (K - 1))[:, None, None]
    st[:, 0] = 0
    spine = np.cumsum(st, axis=1)                                 # (T,K,3) relative to the root
    S = strands
    a = rng.random((T, S)) * 2 * np.pi
    rr = np.sqrt(rng.random((T, S))) * spread
    off = (np.cos(a) * rr)[..., None] * c[:, None] + (np.sin(a) * rr)[..., None] * side[:, None]
    gather = 1 - tip_gather * t ** 0.9
    ln = 1 - 0.62 * rng.random((T, S)) ** 1.3 * (0.35 + 0.65 * rr / spread)       # outer strands are shorter
    Pt = pos[:, None, None] + off[:, :, None] * gather[None, None, :, None]
    Pt = Pt + spine[:, None] * ln[..., None, None]
    # drop roots onto the surface curvature
    Pt = Pt - n[:, None, None] * (rr ** 2 * 0.6)[..., None, None]
    j = rng.normal(0, 1, (T, S, 3)) * (jitter * L)[:, None, None]
    Pt = Pt + j[:, :, None] * (t ** 1.6)[None, None, :, None] * 0.5
    if splay:
        Pt = Pt + off[:, :, None] * (splay * t ** 3)[None, None, :, None]
    Pt = Pt.reshape(T * S, K, 3)
    rad_ = radius * ((1 - t) ** 0.85 * 0.96 + 0.04)
    rad_ = np.broadcast_to(rad_, (T * S, K)) * (0.75 + 0.5 * rng.random(T * S))[:, None]
    P0 = np.repeat(pos, S, 0)
    N0 = np.repeat(n, S, 0)
    root, tip = color_fn(P0, N0, rng)
    tone = np.repeat(1 + rng.normal(0, 0.06, (T, 1)), S, 0)        # each tuft has its own tone
    return fur.make_curves(name, Pt, rad_, np.clip(root * tone, 0, 1), np.clip(tip * tone, 0, 1),
                           np.zeros(T * S), material)


# ---------------------------------------------------------------------------
# studio
# ---------------------------------------------------------------------------
def lights(center, size=1.0, key=430, fill=110, rim=900, top=260, world=0.42, key_col="#FFF6EC",
           fill_col="#CFE0FF", rim_l="#FFE3F4", rim_r="#FFE3F4", top_col="#FFEAF7",
           sky="#DDE6FA", ground="#EFE3F6"):
    """Modelled light: one soft key, low fill, bright back rims so that the
    outer fur glows. Rims are in their own light group for the night layer."""
    scene.world(top=sky, bottom=ground, strength=world)
    c, s = Vector(center), size
    out = []

    def a(n, off, power, sz, col, spec=1.0, group=None):
        o = scene.area_light(n, c + Vector(off) * s, c, power * s * s, sz * s, col, spec=spec)
        if group:
            o.lightgroup = group
        out.append(o)
    a("Key", (-2.8, -4.4, 3.4), key, 3.2, key_col)
    a("Fill", (4.4, -3.4, 0.6), fill, 5.0, fill_col, 0.4)
    a("RimL", (-3.4, 3.6, 2.4), rim, 1.8, rim_l, 1.0, RIM_GROUP)
    a("RimR", (3.4, 3.6, 2.2), rim, 1.8, rim_r, 1.0, RIM_GROUP)
    a("Top", (0.0, 2.2, 4.6), top, 2.4, top_col, 0.6, RIM_GROUP)
    return out


def use_emit_group():
    vl = bpy.context.view_layer
    if RIM_GROUP not in [g.name for g in vl.lightgroups]:
        vl.lightgroups.add(name=RIM_GROUP)


# ---------------------------------------------------------------------------
# secondary motion
# ---------------------------------------------------------------------------
class Sway:
    """Moves hair tips (not roots) of every curves object by a per-frame world
    offset. `amount(clip phase)` is periodic, so the last frame flows into the
    first; tufts get slightly different delays, so the coat ripples."""

    def __init__(self, hair, seed=5):
        self.items = []
        rng = np.random.default_rng(seed)
        waves = rng.normal(size=(3, 3)) * 2.2
        for o in hair:
            cv = o.data
            npt = len(cv.points)
            nc = len(cv.curves)
            K = npt // nc
            p = np.empty(npt * 3, dtype=np.float32)
            cv.position_data.foreach_get("vector", p)
            p = p.reshape(nc, K, 3)
            L = np.linalg.norm(p[:, -1] - p[:, 0], axis=1)
            t = np.linspace(0, 1, K, dtype=np.float32) ** 1.8
            w = L[:, None] * t[None]
            delay = 0.03 * np.sin(p[:, 0] @ waves.T).sum(1) / 1.7
            self.items.append((o, p.copy(), w, delay))

    def apply(self, phase, fn):
        """fn(phase array) -> (N,3) tip offset as a fraction of hair length."""
        for o, p, w, delay in self.items:
            off = fn(phase - delay)                       # late tufts look back in time
            q = p + w[..., None] * off[:, None, :].astype(np.float32)
            o.data.position_data.foreach_set("vector", q.reshape(-1))
            o.data.update_tag()
