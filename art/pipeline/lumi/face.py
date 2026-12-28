"""LUMI face system: eyes, highlights, lids, brows, nose, mouths, blush.

A face is laid out in a 2D frame projected onto the head surface, so every
expression of a creature shares exactly the same eye position, size and
spacing (character consistency rule, ART_BIBLE section 5).
"""
import math
from dataclasses import dataclass, field

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import geo
from . import materials as M
from . import palette as P


@dataclass
class FaceSpec:
    head_center: tuple
    direction: tuple = (0, -1, 0)      # face looks towards -Y by default
    eye_sep: float = 0.32              # half distance between eye centres
    eye_y: float = 0.05
    eye_r: float = 0.16
    eye_sx: float = 1.0                # eye width multiplier
    eye_sy: float = 1.12               # eye height multiplier (slightly tall ovals)
    eye_depth: float = 0.55            # flattening of the eye ball
    eye_embed: float = 0.35            # how deep the eye sinks into the face
    eye_tilt: float = 0.0              # degrees, outer corners up (+)
    eye_toe: float = 0.35              # 0 = eyes face straight forward, 1 = follow surface
    nose_y: float = -0.12
    nose_size: float = 0.035
    nose: bool = True
    mouth_y: float = -0.22
    mouth_w: float = 0.075
    brow_y: float = 0.29
    brow_len: float = 0.1
    brows: bool = True
    cheek_x: float = 0.40
    cheek_y: float = -0.17
    cheek_r: float = 0.11
    plate_a: float = 0.62              # face plate ellipse half width
    plate_b: float = 0.5               # half height
    plate_cy: float = -0.04            # plate centre offset (y)
    lashes: bool = False
    star_highlight: bool = False
    iris: str = "#6E9BD4"
    iris_light: str = "#BFD9F2"
    pupil_r: float = 0.52              # pupil radius (fraction of eye)
    iris_r: float = 0.86               # iris outer radius (rest is the dark ring)
    ring: str = P.INK                  # limbal ring / outline colour
    pupil: str = "#1D1424"
    highlights: tuple = ((-0.36, 0.40, 0.30), (0.34, -0.36, 0.13))
    plate_bare: bool = False           # True = smooth skin face (no fur on plate)
    plate_edge: float = 0.82           # where plate fur starts (ellipse units)
    plate_soft: float = 0.45
    lid_col: str = None                # eyelid colour (defaults to skin)
    mouth_scale: float = 1.0
    mouth_h: float = 1.0
    teeth: bool = True
    skin: str = P.CREAM
    brow: str = P.INK_SOFT
    nose_col: str = "#F2A0B4"
    line_w: float = 0.0085             # stroke radius for lines
    scale: float = 1.0
    name: str = "face"


# ---------------------------------------------------------------------------
# Expression presets (the shared emotional vocabulary of LUMI)
# ---------------------------------------------------------------------------
EXPRESSIONS = {
    "neutral":   dict(eyes="open", mouth="smile", brows="neutral", blush=0.6),
    "happy":     dict(eyes="happy", mouth="open", brows="happy", blush=1.0),
    "joy":       dict(eyes="open", mouth="grin", brows="happy", blush=1.0, sparkle=True),
    "sleepy":    dict(eyes="half", lid=0.55, mouth="small_o", brows="relaxed", blush=0.6),
    "sleep":     dict(eyes="sleep", mouth="cat", brows="relaxed", blush=0.7),
    "surprised": dict(eyes="wide", mouth="o", brows="up", blush=0.5),
    "shy":       dict(eyes="open", look=(-0.18, -0.12), mouth="wavy", brows="worried", blush=1.4),
    "sad":       dict(eyes="half", lid=0.3, lid_tilt=-14, mouth="frown", brows="worried", blush=0.4, tear=True),
    "curious":   dict(eyes="open", look=(0.14, 0.06), mouth="cat", brows="curious", blush=0.6),
    "love":      dict(eyes="happy", mouth="cat", brows="happy", blush=1.5),
    "calm":      dict(eyes="half", lid=0.38, mouth="smile", brows="relaxed", blush=0.6),
}


class Face:
    def __init__(self, spec: FaceSpec, surface: geo.Surface, parent=None):
        self.s = spec
        self.surf = surface
        self.parent = parent
        hc = Vector(spec.head_center)
        d = Vector(spec.direction).normalized()
        loc, nrm = surface.cast(hc, d)
        if loc is None:
            raise RuntimeError("face: ray missed the head")
        self.frame = geo.Frame(loc, d)
        self.objs = []
        self.features = []     # (center, clear_radius, short_radius) for fur masks
        self.cheeks = []
        self.mat_ink = M.ink("Ink")
        self.mat_brow = M.principled(f"Brow_{spec.name}", spec.brow, rough=0.5)
        self.mat_skin = M.skin(f"Skin_{spec.name}", spec.skin)

    # ---- helpers -----------------------------------------------------------
    def _add(self, ob):
        if self.parent is not None:
            ob.parent = self.parent
        self.objs.append(ob)
        return ob

    def on_face(self, x, y, off=0.0):
        s = self.s.scale
        p = self.frame.p(x * s, y * s)
        loc, nrm = self.surf.onto(p, self.frame.n)
        if loc is None:
            return p, self.frame.n
        return loc + nrm * off, nrm

    def stroke(self, name, pts2d, radius, mat, off=0.004, taper=True, cyclic=False,
               radii=None):
        pts = [self.on_face(x, y, off)[0] for x, y in pts2d]
        cu = bpy.data.curves.new(name, "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = radius * self.s.scale
        cu.bevel_resolution = 4
        cu.use_fill_caps = True
        sp = cu.splines.new("BEZIER")
        sp.bezier_points.add(len(pts) - 1)
        n = len(pts)
        for i, (bp, p) in enumerate(zip(sp.bezier_points, pts)):
            bp.co = p
            bp.handle_left_type = bp.handle_right_type = "AUTO"
            if radii is not None:
                bp.radius = radii[i]
            elif taper:
                t = i / max(n - 1, 1)
                bp.radius = 0.35 + 0.65 * math.sin(math.pi * t) ** 0.6
        sp.use_cyclic_u = cyclic
        cu.materials.append(mat)
        ob = bpy.data.objects.new(name, cu)
        geo.link(ob)
        ob.visible_shadow = False
        return self._add(ob)

    def patch(self, name, outline2d, mat, off=0.003, rings=4):
        """Filled shape conforming to the face surface (mouths, tongues...)."""
        o = np.array(outline2d)
        c = o.mean(axis=0)
        verts, faces = [], []
        verts.append(self.on_face(c[0], c[1], off)[0])
        n = len(o)
        for r in range(1, rings + 1):
            k = r / rings
            for p in o:
                q = c + (p - c) * k
                verts.append(self.on_face(q[0], q[1], off)[0])
        for i in range(n):
            faces.append((0, 1 + i, 1 + (i + 1) % n))
        for r in range(1, rings):
            a0 = 1 + (r - 1) * n
            b0 = 1 + r * n
            for i in range(n):
                j = (i + 1) % n
                faces.append((a0 + i, b0 + i, b0 + j, a0 + j))
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        geo.link(ob)
        ob.visible_shadow = False
        return self._add(ob)

    # ---- eyes --------------------------------------------------------------
    def eye_matrix(self, side, look=(0, 0)):
        s = self.s
        sc = s.scale
        x = side * s.eye_sep
        loc, nrm = self.on_face(x, s.eye_y)
        n = (self.frame.n * (1 - s.eye_toe) + nrm * s.eye_toe).normalized()
        # aim the eye slightly by `look` (rotates iris; highlights stay put)
        up = self.frame.u
        right = up.cross(n).normalized()
        up = n.cross(right).normalized()
        tilt = math.radians(s.eye_tilt) * side
        R = Matrix.Rotation(tilt, 3, n)
        right, up = R @ right, R @ up
        r = s.eye_r * sc
        center = loc - n * (s.eye_depth * r * s.eye_embed)
        rot = Matrix((right, up, n)).transposed()
        if look != (0, 0):
            lr = Matrix.Rotation(look[0], 3, up) @ Matrix.Rotation(-look[1], 3, right)
            rot_look = lr @ rot
        else:
            rot_look = rot
        S = Matrix.Diagonal((r * s.eye_sx, r * s.eye_sy, r * s.eye_depth))
        return center, rot, rot_look, S, r

    def eyes(self, state="open", lid=0.0, lid_tilt=0.0, look=(0, 0), sparkle=False):
        s = self.s
        mat_eye = M.eye(f"Eye_{s.name}", s.iris, s.iris_light, pupil=s.pupil, ring=s.ring,
                        pupil_r=s.pupil_r, iris_r=s.iris_r)
        mat_hi = M.emissive("Highlight", P.SPARKLE, strength=6.0)
        for side in (-1, 1):
            center, rot, rot_look, S, r = self.eye_matrix(side, look)
            self.features.append((center, r * max(s.eye_sx, s.eye_sy) * 1.08, r * 2.6))
            if state in ("happy", "sleep"):
                self._closed_eye(side, state)
                continue
            if state == "wide":
                S = S @ Matrix.Diagonal((1.06, 1.1, 1.0))
            ob = geo.uv_sphere(f"Eye_{side}", r=1.0, seg=48, rings=24)
            ob.matrix_world = Matrix.Translation(center) @ (rot_look @ S).to_4x4()
            ob.data.materials.append(mat_eye)
            self._add(ob)
            # highlights live in the un-rotated eye frame (they follow the light)
            hl = [tuple(h) for h in s.highlights]
            if sparkle:
                hl.append((0.10, 0.48, 0.09))
                hl.append((-0.42, -0.22, 0.07))
            for i, (hx, hy, hs) in enumerate(hl):
                hz = math.sqrt(max(0.0, 1 - hx * hx - hy * hy))
                local = Vector((hx, hy, hz * 1.02))
                p = Matrix.Translation(center) @ (rot @ S).to_4x4() @ local
                if s.star_highlight:
                    h = star_mesh(f"Hi_{side}_{i}", r * hs * 1.6, points=4, inner=0.28)
                else:
                    h = geo.uv_sphere(f"Hi_{side}_{i}", r=1.0, seg=16, rings=8)
                    h.scale = (r * hs, r * hs * 1.05, r * hs * 0.25)
                h.location = p
                h.rotation_euler = rot.to_euler()
                if h.data.materials:
                    h.data.materials[0] = mat_hi
                else:
                    h.data.materials.append(mat_hi)
                _camera_only(h)
                self._add(h)
            if state in ("half",) or lid > 0:
                self._lid(side, center, rot, S, max(lid, 0.45 if state == "half" else lid),
                          lid_tilt)
            elif s.lashes:
                self._lash_line(side, center, rot, S, cover=0.0, tilt=0)

    def _lid(self, side, center, rot, S, cover, tilt):
        """Upper lid that covers `cover` (0..1) of the eye height."""
        s = self.s
        h = 1.0 - 2.0 * cover            # cut height in unit-sphere coords
        k = math.tan(math.radians(tilt)) * side
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1.06)
        no = Vector((-k, 1.0, 0.0)).normalized()
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, h, 0), plane_no=no, clear_inner=True)
        me = bpy.data.meshes.new(f"Lid_{side}")
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(M.skin(f"Lid_{s.name}", s.lid_col or s.skin))
        ob = bpy.data.objects.new(f"Lid_{side}", me)
        geo.link(ob)
        ob.matrix_world = Matrix.Translation(center) @ (rot @ S).to_4x4()
        self._add(ob)
        self._lash_line(side, center, rot, S, cover=cover, tilt=tilt)

    def _lash_line(self, side, center, rot, S, cover, tilt):
        s = self.s
        h = 1.0 - 2.0 * cover
        k = math.tan(math.radians(tilt)) * side
        pts = []
        M4 = Matrix.Translation(center) @ (rot @ S).to_4x4()
        xs = np.linspace(-0.98, 0.98, 15)
        for x in xs:
            y = h + k * x if cover > 0 else math.sqrt(max(0, 1 - x * x)) * 0.98
            rr = 1 - x * x - y * y
            if rr < 0:
                continue
            z = math.sqrt(rr) * 1.07
            pts.append(M4 @ Vector((x, y, z)))
        if len(pts) < 3:
            return
        if cover <= 0:
            # only the upper arc of the eye outline, outer side heavier
            pts = [p for p in pts]
        cu = bpy.data.curves.new(f"Lash_{side}", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = s.line_w * s.scale * (1.1 if s.lashes else 0.8)
        cu.bevel_resolution = 3
        cu.use_fill_caps = True
        sp = cu.splines.new("POLY")
        sp.points.add(len(pts) - 1)
        n = len(pts)
        for i, (pt, p) in enumerate(zip(sp.points, pts)):
            pt.co = (p.x, p.y, p.z, 1)
            t = i / (n - 1)
            outer = t if side > 0 else 1 - t
            pt.radius = 0.4 + 0.9 * outer ** 1.5
        cu.materials.append(self.mat_ink)
        ob = bpy.data.objects.new(f"Lash_{side}", cu)
        geo.link(ob)
        ob.visible_shadow = False
        self._add(ob)
        if s.lashes:
            # two little flicks at the outer corner
            last = pts[-1] if side > 0 else pts[0]
            out_dir = (rot @ Vector((side * 1.0, 0.6, 0.15))).normalized()
            for j, (dx, ln) in enumerate(((0.0, 0.55), (-0.35, 0.4))):
                d = (rot @ Vector((side * 1.0, 0.55 + dx, 0.2))).normalized()
                a = last
                b = last + d * self.s.eye_r * self.s.scale * ln
                cu2 = bpy.data.curves.new(f"Flick_{side}_{j}", "CURVE")
                cu2.dimensions = "3D"
                cu2.bevel_depth = s.line_w * s.scale * 0.9
                cu2.use_fill_caps = True
                sp2 = cu2.splines.new("POLY")
                sp2.points.add(1)
                sp2.points[0].co = (a.x, a.y, a.z, 1); sp2.points[0].radius = 1.0
                sp2.points[1].co = (b.x, b.y, b.z, 1); sp2.points[1].radius = 0.15
                cu2.materials.append(self.mat_ink)
                o2 = bpy.data.objects.new(f"Flick_{side}_{j}", cu2)
                geo.link(o2)
                o2.visible_shadow = False
                self._add(o2)

    def _closed_eye(self, side, state):
        s = self.s
        x0 = side * s.eye_sep
        w = s.eye_r * s.eye_sx * 0.95
        pts = []
        for t in np.linspace(-1, 1, 9):
            if state == "happy":        # ^ ^  (cheeks pushed up)
                y = s.eye_y - 0.02 + 0.55 * s.eye_r * (1 - t * t) ** 0.9 - 0.25 * s.eye_r
            else:                         # sleeping: soft downward curve
                y = s.eye_y - 0.25 * s.eye_r - 0.38 * s.eye_r * (1 - t * t)
            pts.append((x0 + t * w, y))
        self.stroke(f"Closed_{side}", pts, max(s.line_w, 0.0064) * 1.25, self.mat_ink, off=0.004)   # thinner lines fade out at 48 samples
        if state == "sleep" and s.lashes:
            for j, t in enumerate((0.55, 0.85)):
                xx = x0 + side * t * w
                yy = s.eye_y - 0.25 * s.eye_r - 0.38 * s.eye_r * (1 - t * t)
                self.stroke(f"SLash_{side}_{j}", [(xx, yy), (xx + side * 0.03, yy - 0.04)],
                            s.line_w * 0.7, self.mat_ink, off=0.004)

    # ---- brows -------------------------------------------------------------
    def brows(self, mood="neutral"):
        s = self.s
        if not s.brows or mood == "none":
            return
        # (inner lift, outer lift, arch, extra y)
        cfg = {
            "neutral": (0.0, 0.0, 0.012, 0.0),
            "happy": (0.015, 0.0, 0.03, 0.03),
            "relaxed": (-0.01, -0.012, 0.006, -0.01),
            "up": (0.03, 0.01, 0.03, 0.07),
            "worried": (0.05, -0.03, 0.0, 0.02),
            "curious": (0.0, 0.0, 0.03, 0.03),
        }[mood]
        inner, outer, arch, dy = cfg
        for side in (-1, 1):
            lift = 0
            if mood == "curious":
                inner_, outer_ = (0.04, 0.02) if side > 0 else (-0.005, -0.01)
            else:
                inner_, outer_ = inner, outer
            xi = side * (s.eye_sep - s.brow_len * 0.45)
            xo = side * (s.eye_sep + s.brow_len * 0.55)
            pts = []
            for t in np.linspace(0, 1, 5):
                x = xi + (xo - xi) * t
                y = s.brow_y + dy + inner_ * (1 - t) + outer_ * t + arch * math.sin(math.pi * t)
                pts.append((x, y))
            self.stroke(f"Brow_{side}", pts, s.line_w * 1.15, self.mat_brow, off=0.006)

    # ---- nose & mouth -------------------------------------------------------
    def nose(self):
        s = self.s
        if not s.nose:
            return
        loc, nrm = self.on_face(0, s.nose_y)
        r = s.nose_size * s.scale
        ob = geo.uv_sphere("Nose", r=1.0, seg=24, rings=12)
        n = (self.frame.n * 0.5 + nrm * 0.5).normalized()
        right = self.frame.u.cross(n).normalized()
        up = n.cross(right).normalized()
        rot = Matrix((right, up, n)).transposed()
        ob.matrix_world = Matrix.Translation(loc + n * r * 0.1) @ (rot @ Matrix.Diagonal((r * 1.35, r * 0.95, r * 0.7))).to_4x4()
        # make it a soft rounded triangle: squash bottom
        for v in ob.data.vertices:
            if v.co.y < 0:
                v.co.x *= 1 + v.co.y * 0.55
        ob.data.materials.append(M.glossy_bit(f"Nose_{s.name}", s.nose_col, rough=0.25))
        self.features.append((loc, r * 1.6, r * 3.5))
        self._add(ob)

    def mouth(self, kind="smile"):
        s = self.s
        w = s.mouth_w
        y0 = s.mouth_y
        lw = s.line_w
        w = w * s.mouth_scale
        mid = self.on_face(0, y0)[0]
        mat_in = M.principled("MouthIn", P.MOUTH_IN, rough=0.6, sss=0.3)
        mat_tg = M.principled("Tongue", P.TONGUE, rough=0.45, sss=0.4, coat=0.3)
        mat_th = M.principled("Tooth", P.TOOTH, rough=0.3)
        clear = w * 1.6
        if kind == "smile":
            pts = [(-w, y0 + 0.25 * w), (-0.5 * w, y0 - 0.18 * w), (0, y0 - 0.28 * w),
                   (0.5 * w, y0 - 0.18 * w), (w, y0 + 0.25 * w)]
            self.stroke("Mouth", pts, lw, self.mat_ink)
        elif kind == "cat":
            pts = [(-w * 1.05, y0 + 0.2 * w), (-0.55 * w, y0 - 0.25 * w), (0, y0 + 0.05 * w),
                   (0.55 * w, y0 - 0.25 * w), (w * 1.05, y0 + 0.2 * w)]
            self.stroke("Mouth", pts, lw, self.mat_ink)
        elif kind == "wavy":
            pts = [(-w, y0), (-0.5 * w, y0 + 0.12 * w), (0, y0 - 0.02 * w), (0.5 * w, y0 - 0.14 * w),
                   (w, y0)]
            self.stroke("Mouth", pts, lw * 0.9, self.mat_ink)
        elif kind == "frown":
            pts = [(-w * 0.8, y0 - 0.18 * w), (0, y0 + 0.08 * w), (w * 0.8, y0 - 0.18 * w)]
            self.stroke("Mouth", pts, lw * 0.9, self.mat_ink)
        elif kind in ("open", "grin"):
            ww = w * (1.25 if kind == "grin" else 1.0)
            hh = ww * (1.05 if kind == "grin" else 0.9) * s.mouth_h
            top = [(x, y0 + 0.12 * ww * (x / ww) ** 2 + 0.05 * ww) for x in np.linspace(-ww, ww, 13)]
            bot = [(x, y0 + 0.05 * ww - hh * (1 - (x / ww) ** 2) ** 0.75) for x in np.linspace(ww, -ww, 13)[1:-1]]
            outline = top + bot
            self.patch("Mouth", outline, mat_in, off=0.003)
            # tongue: a mound rising from the bottom of the mouth
            tw = ww * 0.62
            tb = [(x, y0 + 0.05 * ww - hh * 0.97 * (1 - (x / ww) ** 2) ** 0.75) for x in np.linspace(tw, -tw, 9)]
            tt = [(x, y0 + 0.05 * ww - hh * 0.98 + hh * 0.55 * (1 - (x / tw) ** 2) ** 0.6) for x in np.linspace(-tw, tw, 9)[1:-1]]
            self.patch("Tongue", tb + tt, mat_tg, off=0.0045)
            if kind == "grin" or (kind == "open" and s.teeth):
                tw_ = ww * 0.74
                th = [(x, y0 + 0.12 * ww * (x / ww) ** 2 + 0.03 * ww) for x in np.linspace(-tw_, tw_, 11)]
                th2 = [(x, y0 + 0.12 * ww * (x / ww) ** 2 + 0.03 * ww - hh * 0.24 * (1 - (x / tw_) ** 2) ** 0.35)
                       for x in np.linspace(tw_, -tw_, 11)[1:-1]]
                self.patch("Teeth", th + th2, mat_th, off=0.0062)
            lip = M.principled("Lip", "#C4506A", rough=0.4, sss=0.3)
            self.stroke("MouthLine", top + bot + [top[0]], lw * 0.42, lip, off=0.0035,
                        taper=False)
            clear = ww * 1.5
        elif kind in ("o", "small_o"):
            k = 0.55 if kind == "o" else 0.32
            rx, ry = w * k, w * k * 1.25
            outline = [(rx * math.cos(a), y0 - ry * 0.4 + ry * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 20)[:-1]]
            self.patch("Mouth", outline, mat_in, off=0.003)
            self.stroke("MouthLine", outline + [outline[0]], lw * 0.5, self.mat_ink, taper=False)
        self.features.append((mid, clear, clear * 2.2))

    # ---- extras --------------------------------------------------------------
    def tear(self, side=1):
        s = self.s
        loc, nrm = self.on_face(side * (s.eye_sep + s.eye_r * 0.7), s.eye_y - s.eye_r * 0.9, 0.01)
        ob = geo.uv_sphere("Tear", r=1.0, seg=24, rings=12)
        r = s.eye_r * 0.22 * s.scale
        ob.matrix_world = Matrix.Translation(loc) @ Matrix.Diagonal((r, r * 0.6, r * 1.4, 1))
        for v in ob.data.vertices:
            if v.co.z > 0:
                v.co.x *= 1 - v.co.z * 0.8
                v.co.y *= 1 - v.co.z * 0.8
        ob.data.materials.append(M.principled("TearMat", "#BFE3FF", rough=0.02, coat=1.0, spec=0.8,
                                              emission="#D8F0FF", emission_strength=0.6))
        self._add(ob)

    def build(self, expr):
        e = dict(EXPRESSIONS[expr]) if isinstance(expr, str) else dict(expr)
        self.eyes(e.get("eyes", "open"), lid=e.get("lid", 0.0), lid_tilt=e.get("lid_tilt", 0.0),
                  look=e.get("look", (0, 0)), sparkle=e.get("sparkle", False))
        self.brows(e.get("brows", "neutral"))
        self.nose()
        self.mouth(e.get("mouth", "smile"))
        if e.get("tear"):
            self.tear(1)
        self.blush = e.get("blush", 0.6)
        self.expr = e
        return self

    # ---- fur interaction ------------------------------------------------------
    def plate_coords(self, pos):
        f = self.frame
        d = pos - np.array(f.o)
        x = d @ np.array(f.r)
        y = d @ np.array(f.u)
        z = d @ np.array(f.n)
        return x, y, z

    def plate(self, pos):
        """0 inside the face plate -> 1 outside (smooth)."""
        s = self.s
        x, y, z = self.plate_coords(pos)
        e = np.sqrt((x / (s.plate_a * s.scale)) ** 2 + ((y - s.plate_cy * s.scale) / (s.plate_b * s.scale)) ** 2)
        front = z > -0.45 * s.scale
        v = np.clip((e - s.plate_edge) / s.plate_soft, 0, 1)
        v = v * v * (3 - 2 * v)
        return np.where(front, v, 1.0)

    def cheek(self, pos):
        s = self.s
        x, y, z = self.plate_coords(pos)
        out = np.zeros(len(pos))
        for side in (-1, 1):
            d = np.sqrt((x - side * s.cheek_x * s.scale) ** 2 + ((y - s.cheek_y * s.scale) * 1.25) ** 2)
            out = np.maximum(out, np.clip(1 - d / (s.cheek_r * s.scale * 1.6), 0, 1) ** 1.5)
        return np.where(z > -0.3 * s.scale, out, 0.0)

    def clear_mask(self, pos):
        """density 0 at features, 1 elsewhere"""
        m = np.ones(len(pos))
        for c, rc, rs in self.features:
            d = np.linalg.norm(pos - np.array(c), axis=1)
            m *= np.clip((d - rc * 0.92) / (rc * 0.2), 0, 1)
        return m

    def short_mask(self, pos):
        """length factor near features (short velvet around eyes/mouth)."""
        m = np.ones(len(pos))
        for c, rc, rs in self.features:
            d = np.linalg.norm(pos - np.array(c), axis=1)
            t = np.clip((d - rc) / (rs - rc + 1e-9), 0, 1)
            m = np.minimum(m, 0.25 + 0.75 * t * t)
        return m


def _camera_only(ob):
    ob.visible_shadow = False
    ob.visible_diffuse = False
    ob.visible_glossy = False
    ob.visible_transmission = False
    ob.visible_volume_scatter = False


def star_mesh(name, r, points=5, inner=0.45, depth=0.25, roundness=0.0):
    """Flat-ish rounded star (used for highlights, sparkles, Stella's body FX)."""
    bm = bmesh.new()
    ring = []
    n = points * 2
    for i in range(n):
        a = math.pi / 2 + i * math.pi / points
        rr = r if i % 2 == 0 else r * inner
        ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, 0)))
    top = bm.verts.new((0, 0, r * depth))
    bot = bm.verts.new((0, 0, -r * depth * 0.3))
    for i in range(n):
        a, b = ring[i], ring[(i + 1) % n]
        bm.faces.new((top, a, b))
        bm.faces.new((bot, b, a))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    return ob
