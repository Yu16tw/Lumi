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

from . import candy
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


def iris_mat(name, s, side=0):
    """Inner eye layer. Object XY of the flattened ball is the eye disc; the
    pupil is shifted against the view so it reads as sitting deeper."""
    if name in M._cache:
        return M._cache[name]
    g = N(name)
    sep = g.add("ShaderNodeSeparateXYZ")
    if candy.on():                                    # places on the round ball: fitting to the picture bends the mesh, not the iris
        tc = g.add("ShaderNodeAttribute")
        tc.attribute_name = "eye_co"
        g.link(tc.outputs["Vector"], sep.inputs[0])
    else:
        tc = g.add("ShaderNodeTexCoord")
        g.link(tc.outputs["Object"], sep.inputs[0])
    x, y = sep.outputs["X"], sep.outputs["Y"]
    size, off = getattr(s, "iris_size", 1.0), getattr(s, "iris_off", (0.0, 0.0))
    if size != 1.0 or off != (0.0, 0.0):              # iris disc inside a visible eye white
        x = g.math("DIVIDE", g.math("ADD", x, side * off[0]), size)
        y = g.math("DIVIDE", g.math("SUBTRACT", y, off[1]), size)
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
    if getattr(s, "sclera", None):
        col = g.mix(g.ramp(r, ((0.955, 0.0), (0.99, 1.0))), col, s.sclera)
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
        if getattr(spec, "ink", None):              # softer line colour than plain ink
            self.mat_ink = M.principled(f"Ink_{spec.name}", spec.ink, rough=0.5)

    def eyes(self, state="open", lid=0.0, lid_tilt=0.0, look=(0, 0), sparkle=False):
        s = self.s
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
            ball = geo.uv_sphere(f"Eye_{side}", r=1.0, seg=192, rings=128)
            ball.matrix_world = T @ (rot_look @ S).to_4x4()
            co = np.empty(len(ball.data.vertices) * 3, np.float32)
            ball.data.vertices.foreach_get("co", co)
            ball.data.attributes.new("eye_co", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", co)
            ball.data.materials.append(iris_mat(f"Iris_{s.name}_{side}", s, side))
            self._add(ball)
            shell = geo.uv_sphere(f"Cornea_{side}", r=1.0, seg=64, rings=32)
            shell.matrix_world = T @ (rot @ S @ Matrix.Diagonal((1.03, 1.03, 1.22))).to_4x4()
            shell.data.materials.append(cornea)
            shell.visible_shadow = False
            shell.visible_diffuse = False
            self._add(shell)
            hl = [tuple(h) for h in s.highlights]
            if candy.on() and (state == "half" or lid > 0.2):
                hl = [tuple(h) for h in candy.HALF]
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
            self._eyelid_rim(side, center, rot, S)
            if state == "half" or lid > 0:
                self._lid(side, center, rot, S @ Matrix.Diagonal((1.04, 1.04, 1.2)),
                          max(lid, 0.45 if state == "half" else lid), lid_tilt)
            elif s.lashes:
                self._lash_line(side, center, rot, S, cover=0.0, tilt=0)

    def _eyelid_rim(self, side, center, rot, S):
        """Soft coloured lid that hugs the eye opening: rim=(colour, width, a0,
        a1) drawn on the face itself, so it can never sink into the skin.
        lash=n adds a heavy upper line with n curved lashes on the outer half."""
        s = self.s
        c = math.sqrt(max(0.05, 1 - min(0.95, s.eye_embed) ** 2))
        r = s.eye_r * s.scale
        ex, ey = r * s.eye_sx * c * getattr(s, "rim_k", 1.0), r * s.eye_sy * c * getattr(s, "rim_k", 1.0)
        X, Y = side * s.eye_sep, s.eye_y
        rim = getattr(s, "rim", None)
        if rim:
            colr, w, a0, a1 = rim
            m = M.principled(f"RimMat_{s.name}", colr, rough=0.45, sss=0.3)
            full = a1 - a0 >= 359
            an = np.radians(np.linspace(a0, a1, 49)[:-1] if full else np.linspace(a0, a1, 40))
            self.stroke(f"Rim_{side}", [(X + side * math.cos(a) * ex, Y + math.sin(a) * ey) for a in an], w, m,
                        off=w * 0.25, taper=not full, cyclic=full)
        n = getattr(s, "lash", 0)
        if n:
            an = np.radians(np.linspace(-14, 158, 40))
            lw = getattr(s, "lash_w", 0.010)
            self.stroke(f"LashLine_{side}", [(X + side * math.cos(a) * ex * 1.02, Y + math.sin(a) * ey * 1.02) for a in an],
                        lw, self.mat_ink, off=0.010, radii=[0.35 + 0.65 * math.sin(math.pi * k / 39) ** 0.6 for k in range(40)])
            ln = getattr(s, "lash_len", 0.30)
            for k, a in enumerate(np.radians(np.linspace(-4, 78, n)) if n > 2 else (math.radians(8),)):
                pts = []
                for t in np.linspace(0, 1, 7):
                    q = 1.02 + ln * t
                    b = a + 0.16 * t * t
                    pts.append((X + side * math.cos(b) * ex * q, Y + math.sin(b) * ey * q))
                self.stroke(f"Lash_{side}_{k}", pts, lw * 0.75, self.mat_ink, off=0.018,
                            radii=[1 - 0.88 * t for t in np.linspace(0, 1, 7)])

    def _lid(self, side, center, rot, S, cover, tilt):
        """Relaxed upper lid with an arched edge (lid_arch) instead of a straight cut."""
        arch = getattr(self.s, "lid_arch", None)
        if arch is None:
            return super()._lid(side, center, rot, S, cover, tilt)
        s = self.s
        h, k = 1.0 - 2.0 * cover, math.tan(math.radians(tilt)) * side
        cut = lambda x: h - arch * 0.55 + arch * (1 - x * x) + k * x
        nu, nv, R_ = 73, 31, 1.05
        vs, fs = [], []
        for j in range(nv):
            for i in range(nu):
                x = -0.995 + 1.99 * i / (nu - 1)
                top = math.sqrt(max(0.0, 1 - x * x))
                y0 = min(cut(x), top)
                y = y0 + (top - y0) * j / (nv - 1)
                vs.append((x * R_, y * R_, R_ * math.sqrt(max(0.0, 1 - x * x - y * y)) + 0.02))
        fs = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu - 1)]
        me = bpy.data.meshes.new(f"Lid_{side}")
        me.from_pydata(vs, [], fs)
        me.polygons.foreach_set("use_smooth", [True] * len(fs))
        me.materials.append(M.skin(f"Lid_{s.name}", s.lid_col or s.skin))
        ob = bpy.data.objects.new(f"Lid_{side}", me)
        geo.link(ob)
        T = Matrix.Translation(center) @ (rot @ S).to_4x4()
        ob.matrix_world = T
        self._add(ob)
        xs = np.linspace(-0.97, 0.97, 27)
        pts = [T @ Vector((x * 1.06, cut(x) * 1.06, 1.08 * math.sqrt(max(0.0, 1 - x * x - cut(x) ** 2)) + 0.02)) for x in xs if x * x + cut(x) ** 2 < 0.985]
        if side < 0:
            pts = pts[::-1]                                  # inner -> outer
        for i, (u_, v_) in enumerate(((0.10, 0.05), (0.24, 0.16), (0.36, 0.30))):       # lash line runs out into a soft wing
            q = pts[-1] if i == 0 else base
            base = pts[-1] if i == 0 else base
            pts.append(base + (rot @ Vector((side * u_, v_, -0.05))) * s.eye_r)
        n = len(pts)
        cu = bpy.data.curves.new(f"LidLash_{side}", "CURVE")
        cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = "3D", s.line_w * 1.25, 3, True
        sp = cu.splines.new("NURBS")
        sp.points.add(n - 1)
        for i, (pt, p) in enumerate(zip(sp.points, pts)):
            t = i / (n - 1)
            pt.co = (*p, 1)
            pt.radius = 0.35 + 0.95 * t ** 1.2 if t < 0.86 else max(0.08, 1.15 * (1 - t) / 0.14)
        sp.use_endpoint_u, sp.order_u = True, 3
        cu.materials.append(self.mat_ink)
        o = bpy.data.objects.new(f"LidLash_{side}", cu)
        geo.link(o)
        o.visible_shadow = False
        self._add(o)

    def _closed_eye(self, side, state):
        lw, self.s.line_w = self.s.line_w, self.s.line_w * 1.55      # readable at 48 px
        ink = self.mat_ink
        if getattr(self.s, "closed_ink", None):                      # light line on a dark eye patch
            self.mat_ink = M.principled(f"ClosedInk_{self.s.name}", self.s.closed_ink, rough=0.5)
        if candy.on():                                              # short plush right up to the lash line instead of a bare disc
            c, r, rs = self.features.pop()
            x0, y0 = side * self.s.eye_sep, self.s.eye_y
            for t in np.linspace(-1, 1, 13):
                q = t * self.s.eye_r * self.s.eye_sx * 0.95
                h = (1 - t * t)
                y = y0 - 0.02 + 0.55 * self.s.eye_r * h ** 0.9 - 0.25 * self.s.eye_r if state == "happy" else y0 - 0.25 * self.s.eye_r - 0.38 * self.s.eye_r * h
                self.features.append((self.on_face(x0 + q, y)[0], self.s.line_w * 2.2, r * 1.2))
        super()._closed_eye(side, state)
        self.mat_ink = ink
        self.s.line_w = lw

    def mouth(self, kind="smile"):
        kind = getattr(self.s, "mouth_map", {}).get(kind, kind)
        if kind == "frown" and candy.on():                # enough points to stay on a round muzzle
            w, y0 = self.s.mouth_w, self.s.mouth_y
            self.stroke("Mouth", [(x * w, y0 + 0.08 * w - 0.40 * w * x * x) for x in np.linspace(-0.8, 0.8, 13)], self.s.line_w * 0.9, self.mat_ink, off=0.010)
            return
        if kind == "none":             # beaks bring their own mouth
            return
        if kind in ("laugh", "tri", "wopen", "cub", "moon"):
            return self._open_mouth(kind)
        if kind in ("wcat", "arc"):
            s = self.s
            w, y0 = s.mouth_w * s.mouth_scale, s.mouth_y
            xs = np.linspace(-1, 1, 19)
            if kind == "arc":
                pts = [(x * w, y0 - 0.38 * w * (1 - x * x)) for x in xs]
            else:
                pts = [(x * w, y0 - 0.30 * w * math.sin(math.pi * min(1, abs(x) / 0.92)) ** 0.75
                        + 0.10 * w * max(0, abs(x) - 0.8) / 0.2) for x in xs]
            self.stroke("Mouth", pts, s.line_w, self.mat_ink, radii=[0.6 + 0.4 * (1 - abs(x) ** 4) for x in xs])
            self.features.append((self.on_face(0, y0)[0], w * 1.05, w * 2.0))
            return
        if kind in ("o", "small_o") and getattr(self.s, "o_scale", None):      # round mouth sized for a muzzle
            k, y = self.s.mouth_scale, self.s.mouth_y
            self.s.mouth_scale, self.s.mouth_y = k * self.s.o_scale, y - 0.045
            super().mouth(kind)
            self.s.mouth_scale, self.s.mouth_y = k, y
            return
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

    def _open_mouth(self, kind):
        s = self.s
        w, y0 = s.mouth_w * s.mouth_scale, s.mouth_y
        h = w * s.mouth_h
        u = np.linspace(-1, 1, 25)
        if kind == "cub":              # long smile line of a muzzle, small mouth open below its middle
            self.mouth("wcat")
            W, w = w, w * getattr(s, "cub_w", 0.50)
            line = lambda x: -0.30 * W * np.sin(np.pi * np.minimum(1, np.abs(x) / W / 0.92)) ** 0.75   # hangs from the smile
            top = line(u * w)
            bot = line(w) - h * (1 - np.abs(u) ** 2.1) ** 0.62
            self.features.append((self.on_face(0, y0 - h * 0.6)[0], w * 1.35, w * 2.0))
        elif kind == "laugh":          # wide "D": straight top lip, round chin
            top = -0.05 * w * (1 - u ** 2) + 0.03 * w
            bot = -h * np.sqrt(np.clip(1 - np.abs(u) ** 2.4, 0, 1))
        elif kind == "tri":            # small pointed corners, soft triangle
            top = 0.26 * w * np.abs(u) ** 1.5 - 0.10 * w * (1 - np.abs(u))
            bot = 0.26 * w - (h + 0.26 * w) * (1 - np.abs(u) ** 1.5) ** 0.85
        elif kind == "moon":           # upper lip hugs a round muzzle, corners pulled up
            top = 0.42 * w * np.abs(u) ** 1.9 - 0.02 * w
            bot = 0.42 * w - (h + 0.42 * w) * (1 - np.abs(u) ** 2.3) ** 0.62
        else:                          # "w" upper lip, shallow opening
            top = 0.20 * w * np.abs(u) ** 2 - 0.16 * w * np.sin(np.pi * np.abs(u)) ** 0.9
            bot = 0.20 * w - (h + 0.20 * w) * (1 - np.abs(u) ** 2.2) ** 0.9
        bot = np.minimum(bot, top)
        inside = M.principled(f"MouthIn_{s.name}", getattr(s, "mouth_in", "#4A1016"), rough=0.6, sss=0.2)
        tongue = M.principled(f"Tongue_{s.name}", getattr(s, "tongue", "#E2574F"), rough=0.4, sss=0.4, coat=0.3)
        Tp = [(x * w, y0 + t) for x, t in zip(u, top)]
        Bt = [(x * w, y0 + b) for x, b in zip(u, bot)]
        self.patch("Mouth", Tp + Bt[::-1][1:-1], inside, off=0.003, rings=6)
        tw = getattr(s, "tongue_w", 0.66)
        v = np.linspace(-1, 1, 15)
        lo = np.interp(v * tw, u, bot) + 0.03 * h
        hi = lo.min() + (0.42 if kind != "tri" else 0.62) * h * np.sqrt(np.clip(1 - v ** 2, 0, 1)) + 0.02 * h
        hi = np.maximum(hi, lo)
        self.patch("Tongue", [(x * tw * w, y0 + b) for x, b in zip(v, lo)]
                   + [(x * tw * w, y0 + b) for x, b in zip(v[::-1][1:-1], hi[::-1][1:-1])], tongue, off=0.0055)
        if s.teeth:
            v = np.linspace(-0.94, 0.94, 15)
            t0 = np.interp(v, u, top) - 0.01 * w
            t1 = t0 - 0.20 * h * (1 - np.abs(v) ** 6) ** 0.5
            self.patch("Teeth", [(x * w, y0 + b) for x, b in zip(v, t0)] + [(x * w, y0 + b) for x, b in
                       zip(v[::-1][1:-1], t1[::-1][1:-1])], M.principled("Tooth2", "#F7F1EA", rough=0.3), off=0.0075)
        lipm = self.mat_ink if getattr(s, "lip", None) is None else M.principled(f"Lip_{s.name}", s.lip, rough=0.45, sss=0.3)
        self.stroke("MouthLine", Tp + Bt[::-1][1:], s.line_w * (0.55 if kind not in ("wopen", "cub") else 0.4), lipm, off=0.004, taper=False)
        if kind == "wopen":
            self.stroke("LipTop", Tp, s.line_w * 0.8, self.mat_ink, off=0.0045, taper=True)
        self.features.append((self.on_face(0, y0 - h * 0.4)[0], w * 1.08, w * 1.8))

    def nose(self):
        if getattr(self.s, "nose_shape", None) == "tri" and self.s.nose:
            s = self.s                                 # little inverted triangle
            r, y = s.nose_size, s.nose_y
            a = np.linspace(0, 2 * np.pi, 28)[:-1]
            rr = 1 / (1 + getattr(s, "nose_k", 0.42) * np.cos(3 * (a + np.pi / 2) + np.pi))
            pts = [(r * 1.25 * k * math.cos(t), y + r * 0.85 * k * math.sin(t)) for k, t in zip(rr, a)]
            m = M.principled(f"Nose_{s.name}", s.nose_col, rough=0.35, sss=0.3, coat=0.3)
            self.patch("Nose", pts, m, off=0.008)
            self.features.append((self.on_face(0, y)[0], r * 1.5, r * 3))
            return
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
          jitter=0.10, splay=0.0, seed=71, leaf=0.9, flat=1.0, thin=0.62, wander=0.28, curl=0.0):
    """Hand-groomed pointed tufts: each one is a small fan of strands whose
    roots spread over a disc and whose tips meet in one soft point.
    `splay` opens the tips again a little (feathery ends)."""
    tip = 0.04
    if candy.on():
        k = candy.tufts(dict(count=count, strands=strands, length=length, spread=spread, radius=radius, tip_gather=tip_gather, thin=thin, wander=wander, jitter=jitter, curl=curl))
        count, strands, length, spread, radius, tip_gather, thin, wander, jitter, curl = k.values()
        tip = candy.on()["tip"] / radius                          # round ends instead of needles
    rng = np.random.default_rng(seed)
    co, nrm, tri = geo.mesh_arrays(surface_ob, world=True)
    pos, n, _ = geo.sample_surface(co, nrm, tri, count * 3, rng)
    if density is not None:
        k = rng.random(len(pos)) < np.clip(density(pos, n), 0, 1)
        if k.sum() < 8:                                          # tiny region: look for it with many more samples
            pos, n, _ = geo.sample_surface(co, nrm, tri, max(count * 60, 20000), rng)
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
    c = c + side * rng.normal(0, wander, (T, 1))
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
    off = (np.cos(a) * rr * flat)[..., None] * c[:, None] + (np.sin(a) * rr)[..., None] * side[:, None]
    gather = (1 - tip_gather * t ** leaf) * (1 + (0.55 * np.sin(np.pi * t) if leaf > 1.2 else 0))
    ln = 1 - thin * rng.random((T, S)) ** 1.3 * (0.35 + 0.65 * rr / spread)       # outer strands are shorter
    Pt = pos[:, None, None] + off[:, :, None] * gather[None, None, :, None]
    Pt = Pt + spine[:, None] * ln[..., None, None]
    # drop roots onto the surface curvature
    Pt = Pt - n[:, None, None] * (rr ** 2 * 0.6)[..., None, None]
    j = rng.normal(0, 1, (T, S, 3)) * (jitter * L)[:, None, None]
    Pt = Pt + j[:, :, None] * (t ** 1.6)[None, None, :, None] * 0.5
    if curl:                                                       # whole lock bends like a wisp
        bendv = side * rng.normal(0, 1, (T, 1)) + n * rng.normal(0, 0.6, (T, 1))
        Pt = Pt + (bendv * (curl * L)[:, None])[:, None, None] * (t ** 2.2)[None, None, :, None]
    if splay:
        Pt = Pt + off[:, :, None] * (splay * t ** 3)[None, None, :, None]
    Pt = Pt.reshape(T * S, K, 3)
    rad_ = radius * ((1 - t) ** (0.45 if candy.on() else 0.85) * (1 - tip) + tip)
    rad_ = np.broadcast_to(rad_, (T * S, K)) * (0.75 + 0.5 * rng.random(T * S))[:, None]
    P0 = np.repeat(pos, S, 0)
    N0 = np.repeat(n, S, 0)
    root, tip = color_fn(P0, N0, rng)
    tone = np.repeat(1 + rng.normal(0, 0.06, (T, 1)), S, 0)        # each tuft has its own tone
    return fur.make_curves(name, Pt, rad_, np.clip(root * tone, 0, 1), np.clip(tip * tone, 0, 1),
                           np.zeros(T * S), material)


def ellipsoid(name, center, radii, shape=None, seg=128, rings=64):
    """Clean UV ellipsoid; `shape(unit co) -> (kx, ky, kz)` sculpts it."""
    b = geo.uv_sphere(name, r=1.0, seg=seg, rings=rings)
    for v in b.data.vertices:
        c = v.co.copy()
        k = shape(c) if shape else (1, 1, 1)
        v.co = (c.x * radii[0] * k[0], c.y * radii[1] * k[1], c.z * radii[2] * k[2])
    b.location = center
    geo.apply_transform(b)
    return b


def profile(name, center, half, stops, depth=1.0, seg=128, rings=96, front=None):
    """Smooth body of revolution. stops = [(unit height -1..1, width)]."""
    zz, ww = np.array(stops).T
    fine = np.linspace(-1, 1, 201)
    w = np.interp(fine, zz, ww)
    k = np.exp(-np.linspace(-2, 2, 31) ** 2)
    w = np.convolve(np.pad(w, 15, mode="edge"), k / k.sum(), "valid")

    def shape(c):
        q = float(np.interp(c.z, fine, w))
        f = front(c) if front and c.y < 0 else 1.0
        return (q, q * depth * f, 1)
    return ellipsoid(name, center, (1, 1, half), shape, seg, rings)


def leaf(name, base, tip, width, normal=(0, -1, 0), bow=0.0, sharp=0.75, nu=9, nv=28, cup=0.10):
    """Feather / petal blade with "t" (along) and "e" (edge) attributes."""
    base, tip = Vector(base), Vector(tip)
    d = tip - base
    L = d.length
    d.normalize()
    nz = (Vector(normal) - d * Vector(normal).dot(d)).normalized()
    sx = d.cross(nz)
    vs, fs, at = [], [], []
    for j in range(nv + 1):
        t = j / nv
        wv = width * (math.sin(math.pi * min(1, t ** sharp)) ** 0.62) * (0.55 + 0.45 * t) if 0 < t < 1 else 0.0
        c = base + d * (L * t) + sx * (bow * L * math.sin(math.pi * t * 0.9))
        for i in range(nu):
            u = 2 * i / (nu - 1) - 1
            vs.append(tuple(c + sx * (u * wv) + nz * (cup * wv * (1 - u * u))))
            at.append((t, abs(u)))
    for j in range(nv):
        for i in range(nu - 1):
            a = j * nu + i
            fs.append((a, a + 1, a + nu + 1, a + nu))
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    me.polygons.foreach_set("use_smooth", [True] * len(fs))
    a = np.array(at, dtype=np.float32)
    for n, col in (("wt", 0), ("we", 1)):
        me.attributes.new(n, "FLOAT", "POINT").data.foreach_set("value", a[:, col])
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    return ob


def wing_mat(name="AngelWing"):
    """Translucent feather: peach-pink glow at the root, lilac veil, bright rim."""
    g = N(name)
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    c1 = g.mix(g.ramp(t, ((0.02, 0.0), (0.34, 1.0))), "#FFD9A6", "#F9B4DC")
    c2 = g.mix(g.ramp(t, ((0.25, 0.0), (0.62, 1.0))), c1, "#D9CBF8")
    c3 = g.mix(g.ramp(t, ((0.6, 0.0), (1.0, 1.0))), c2, "#E3F4FF")
    edge = g.math("MAXIMUM", g.ramp(e, ((0.80, 0.0), (1.0, 1.0))), g.ramp(t, ((0.93, 0.0), (1.0, 1.0))))
    vein = g.ramp(e, ((0.0, 0.35), (0.10, 0.0)))
    col = g.mix(g.math("MAXIMUM", edge, vein), c3, "#FFFFFF")
    glow = g.math("ADD", g.math("MULTIPLY", g.ramp(t, ((0.0, 1.0), (0.55, 0.0))), 0.55), g.math("MULTIPLY", edge, 0.45))
    b = g.add("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.35
    g.link(col, b.inputs["Base Color"])
    g.link(col, b.inputs["Emission Color"])
    g.link(g.math("ADD", glow, 0.10), b.inputs["Emission Strength"])
    tl = g.add("ShaderNodeBsdfTranslucent")
    g.link(col, tl.inputs["Color"])
    m1 = g.add("ShaderNodeMixShader")
    m1.inputs[0].default_value = 0.45
    g.link(b.outputs[0], m1.inputs[1])
    g.link(tl.outputs[0], m1.inputs[2])
    tr = g.add("ShaderNodeBsdfTransparent")
    m2 = g.add("ShaderNodeMixShader")
    al = g.math("ADD", g.math("MULTIPLY", edge, 0.25), g.ramp(t, ((0.0, 0.92), (0.7, 0.70))), clamp=True)
    g.link(al, m2.inputs[0])
    g.link(tr.outputs[0], m2.inputs[1])
    g.link(m1.outputs[0], m2.inputs[2])
    g.link(m2.outputs[0], g.out.inputs["Surface"])
    return g.m


def toes(name, center, r, n, spread, mat, rot=0.0, scale=(1, 1.2, 0.85), arc=0.25):
    """Row of rounded toes / fingers fanned in front of `center` (faces -Y)."""
    obs = []
    for i in range(n):
        u = i - (n - 1) / 2
        o = geo.uv_sphere(f"{name}{i}", r=1.0, seg=24, rings=14)
        off = Matrix.Rotation(rot, 3, "Z") @ Vector((u * spread, arc * r * u * u, 0))
        o.location = Vector(center) + off
        o.rotation_euler = (0, 0, rot + u * 0.12)
        o.scale = (r * scale[0], r * scale[1], r * scale[2])
        o.data.materials.append(mat)
        obs.append(o)
    return obs


def lin(h):
    return np.array(P.lin3(h))


def paint(ob, col, name="skin_col"):
    a = ob.data.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.c_[np.clip(col, 0, 1), np.ones(len(col))].astype(np.float32).ravel())


def cols(root, tip, var=0.06):
    r0, t0 = lin(root), lin(tip)

    def fn(p, n, rng):
        j = 1 + rng.normal(0, var, (len(p), 1))
        return np.clip(r0 * j, 0, 1), np.clip(t0 * (1 + (j - 1) * 0.5), 0, 1)
    return fn


def cheeks(face, p, soft=(0.45, 1.38), sx=1.18):
    s = face.s
    x, y, z = face.plate_coords(p)
    out = np.zeros(len(p))
    for side in (-1, 1):
        d = np.sqrt(((x - side * s.cheek_x) * sx) ** 2 + (y - s.cheek_y) ** 2)
        out = np.maximum(out, 1 - fur.smoothstep(s.cheek_r * soft[0], s.cheek_r * soft[1], d))
    return np.where(z > -0.5, out, 0.0)


def unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


# ---------------------------------------------------------------------------
# studio
# ---------------------------------------------------------------------------
def lights(center, size=1.0, key=430, fill=110, rim=900, top=260, world=0.42, key_col="#FFF6EC",
           fill_col="#CFE0FF", rim_l="#FFE3F4", rim_r="#FFE3F4", top_col="#FFEAF7",
           sky="#DDE6FA", ground="#EFE3F6", soft=0):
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
    if soft:                                                       # plush edge; outside the rim group, so the night layer stays as it is
        a("Soft", (-1.2, 3.4, 3.4), soft, 4.0, "#FFE9E2", 0.4)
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
