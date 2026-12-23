"""Reference fit: makes a friend match its owner's picture.

Two things are taken from the reference (art/references/creatures_v2):

* shape   a smooth warp in the picture plane that moves every part of the model
          (skin, coat, eyes, ornaments) onto the outline and landmarks of the
          reference;
* colour  every point of every hair gets the colour the reference shows at that
          spot, so patches, feather marks and colour transitions are the same.
          The side that the picture does not show is mirrored from the visible
          side, and the back keeps the friend's own procedural coat, matched in
          tone.

Everything is computed in the IDLE pose, so all poses, expressions, views and
clips carry the same coat and the same proportions. The data comes from
art/pipeline/fit_ref.py and is stored in art/references/creatures_v2/fit/<id>.npz.
"""
import math
import os

import bpy
import cv2
import numpy as np
from mathutils import Matrix, Vector
from scipy.ndimage import gaussian_filter, map_coordinates, maximum_filter
from scipy.spatial import cKDTree

from . import candy
from . import face as F

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
DIR = os.path.join(ROOT, "art", "references", "creatures_v2", "fit")


MODE = "hero"          # "hero": the angle of the picture, with its light. "round": even light for walking and turning


def light(mod):
    """Studio of a friend for the current mode."""
    L = dict(mod.LIGHT)
    if available(mod.__name__.split(".")[-1]) and MODE == "hero":
        for k, f in dict(rim=0.38, top=0.5, key=0.74, fill=0.74, world=0.74).items():      # the picture already carries its light
            L[k] = L[k] * f
    if candy.on():
        L.update(candy.LIGHT, soft=candy.LIGHT["key"] * 0.55)
    return L


def ss(a, b, x):
    t = np.clip((x - a) / (b - a + 1e-12), 0, 1)
    return t * t * (3 - 2 * t)


def axes(yaw, pitch):
    """Camera axes: right, up, towards the camera."""
    y, p = math.radians(yaw), math.radians(pitch)
    r = np.array([math.cos(y), math.sin(y), 0.0])
    b = np.array([math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)])
    return r, np.cross(b, r), b


def world_points(o):
    """(N,3) world positions of a mesh, curve or hair object and a writer for new ones."""
    M = np.array(o.matrix_world)
    if o.type == "MESH":
        n = len(o.data.vertices)
        v = np.empty(n * 3)
        o.data.vertices.foreach_get("co", v)
        put = lambda q: (o.data.vertices.foreach_set("co", q.ravel()), o.data.update())
    elif o.type == "CURVES":
        n = len(o.data.points)
        v = np.empty(n * 3, dtype=np.float32)
        o.data.position_data.foreach_get("vector", v)
        put = lambda q: (o.data.position_data.foreach_set("vector", q.astype(np.float32).ravel()), o.data.update_tag())
    elif o.type == "CURVE":
        pts = [p for s in o.data.splines for p in (s.points if len(s.points) else s.bezier_points)]
        v = np.array([p.co[:3] for p in pts], float).ravel()

        def put(q):
            for p, c in zip(pts, q):
                p.co = (*c, 1) if len(p.co) == 4 else c
    else:
        return None, None
    v = v.reshape(-1, 3).astype(float)
    if not len(v):
        return None, None
    Mi = np.linalg.inv(M)
    return v @ M[:3, :3].T + M[:3, 3], lambda q: put(q @ Mi[:3, :3].T + Mi[:3, 3])


class Refit:
    def __init__(self, fid, shape=True, colour=True):
        d = np.load(os.path.join(DIR, fid + ".npz"))
        self.id = fid
        self.r, self.u, self.b = axes(float(d["yaw"]), float(d["pitch"]))
        self.c = d["center"].astype(float)
        self.lo, self.step = d["lo"].astype(float), float(d["step"])                       # warp field grid (view units)
        self.field = d["field"].astype(float) if shape else np.zeros_like(d["field"], float)
        self.k, self.o = float(d["scale"]), d["origin"].astype(float)                      # view units per pixel, pixel of the centre
        lut = np.arange(256) / 255.0
        lut = np.where(lut <= 0.04045, lut / 12.92, ((lut + 0.055) / 1.055) ** 2.4).astype(np.float32)
        self.img = lut[cv2.imdecode(d["fur"], 1)[..., ::-1]]                               # linear colour, ornaments painted out
        self.raw = lut[cv2.imdecode(d["raw"], 1)[..., ::-1]]                               # linear colour of the picture itself
        self.gain = d["gain"].astype(np.float32)
        self.a = cv2.imdecode(d["alpha"], 0).astype(np.float32) / 255.0
        self.shape, self.colour = shape, colour
        self.off = d["off"].astype(float) if "off" in d.files else np.zeros(2)
        self.f = float(d["f"]) if "f" in d.files else 1.0                                  # upscale factor of the stored picture
        self.places, self.reliefs = [], []
        self.dd = {"eyes": d["eyes"]} if "eyes" in d.files else {}
        self.know = cv2.imdecode(d["know"], 0).astype(np.float32) / 255 if "know" in d.files else None
        self.know0 = self.know
        if self.know is not None and MODE == "hero" and "hide" in d.files:
            # the coat right behind an ornament takes the painted-out picture, not the nearest strand in 3D (grey wing on a cream belly)
            h_ = cv2.imdecode(d["hide"], 0).astype(np.float32) / 255
            self.know = np.maximum(self.know, cv2.resize(h_, self.know.shape[::-1], interpolation=cv2.INTER_LINEAR))
        self.dd.update({k: d[k] for k in d.files if k.startswith("relc_")})
        self.lut = lut
        self.mode, self.face_pic = MODE, False
        self.d = {k: d[k] for k in d.files if k.startswith("rel_")}
        self.pic = lut[cv2.imdecode(d["pic"], 1)[..., ::-1]] if "pic" in d.files else self.img     # coat with the mouth of the picture
        self.bare = cv2.imdecode(d["bare"], 0).astype(np.float32) / 255 if "bare" in d.files else None

        self.tone = None
        if candy.on():
            candy.load(self)
            candy.finish.tone = self.tone
        for im in {id(q): q for q in (self.img, self.pic)}.values():
            if self.tone is None:                             # plush lids stay plain
                self.eyelid_fur(im)

    def eyelid_fur(self, img):
        """Behind the painted-out eyes: the fur around each eye, mirrored inwards, on top of the
        smooth local colour. Closed and half-closed lids then look like part of the face."""
        sy, sx = img.shape[0] / self.a.shape[0], img.shape[1] / self.a.shape[1]
        for ex, ey, rx, ry, an in self.dd.get("eyes", ()):
            A, B = 1.32 * rx, 1.32 * ry
            r = max(A, B) + 2
            x0, x1 = (int(np.clip((ex + d) * sx, 0, img.shape[1])) for d in (-r, r))
            y0, y1 = (int(np.clip((ey + d) * sy, 0, img.shape[0])) for d in (-r, r))
            if x1 - x0 < 8 or y1 - y0 < 8:
                continue
            Y, X = np.mgrid[y0:y1, x0:x1].astype(np.float32)
            dx, dy = (X + 0.5) / sx - 0.5 - ex, (Y + 0.5) / sy - 0.5 - ey
            ca, sa = math.cos(an), math.sin(an)
            u, v = (dx * ca + dy * sa) / A, (-dx * sa + dy * ca) / B
            rho = np.hypot(u, v) + 1e-5
            k = (2 - rho) / rho                                       # mirrored at the rim
            mx, my = ex + (u * A * ca - v * B * sa) * k, ey + (u * A * sa + v * B * ca) * k
            tex = cv2.remap(img, ((mx + 0.5) * sx - 0.5).astype(np.float32), ((my + 0.5) * sy - 0.5).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
            low = cv2.GaussianBlur(tex, (0, 0), max(2.0, 0.22 * min(A, B) * sx))
            det = np.clip((tex + 0.004) / (low + 0.004), 0.55, 1.7)
            w = (ss(0.12, 0.45, rho) * ss(1.0, 0.88, rho))[..., None]
            img[y0:y1, x0:x1] = img[y0:y1, x0:x1] * (1 + (det - 1) * w).astype(img.dtype)

    def lid(self, o):
        """Half-closed lid: colour of the fur around the eye, a little shade towards its edge."""
        P = world_points(o)[0]
        U, V, _ = self.uvw(P)
        t = (V - V.min()) / max(1e-6, V.max() - V.min())
        c = np.clip(self.sample(self.img, U, V), 0, 1) * (0.72 + 0.28 * ss(0.0, 0.55, t))[:, None]
        n = len(P)
        for nme, val in (("ref_col", np.c_[c, np.ones(n)]), ("ref_w", np.ones((n, 4)))):
            at = o.data.color_attributes.get(nme) or o.data.color_attributes.new(nme, "FLOAT_COLOR", "POINT")
            at.data.foreach_set("color", val.astype(np.float32).ravel())
        self.picture_material(o)

    def lid_patch(self, side, skins, lift=0.002):
        """Fine picture of the closed lid, resting on the skin under the lash line."""
        ex, ey, rx, ry, an = self.dd["eyes"][0 if side < 0 else 1]
        A, B = 1.30 * rx, 1.30 * ry
        r = int(max(A, B)) + 2
        x0, y0 = int(ex) - r, int(ey) - r
        Y, X = np.mgrid[y0:y0 + 2 * r, x0:x0 + 2 * r].astype(np.float32)
        ca, sa = math.cos(an), math.sin(an)
        dx, dy = X - ex, Y - ey
        rho = np.hypot((dx * ca + dy * sa) / A, (-dx * sa + dy * ca) / B)
        key = f"lid{side}"
        self.d[f"rel_{key}"] = cv2.imencode(".png", (ss(1.0, 0.70, rho) * 255).astype(np.uint8))[1]
        self.d[f"rel_{key}_at"] = np.array([x0, y0])
        sy, sx = self.img.shape[0] / self.a.shape[0], self.img.shape[1] / self.a.shape[1]
        c = cv2.remap(self.img, (X + 0.5) * sx - 0.5, (Y + 0.5) * sy - 0.5, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        c = np.clip(c, 0, 1)
        s = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
        self.dd[f"relc_{key}"] = cv2.imencode(".png", (s[..., ::-1] * 255 + 0.5).astype(np.uint8))[1]
        return self.relief(key, lift=lift, bulge=0.010, step=1.0, skins=skins)

    # ---- view plane
    def uvw(self, P):
        q = P - self.c
        return q @ self.r, q @ self.u, q @ self.b

    def warp(self, P):
        U, V, _ = self.uvw(P)
        g = np.stack([(V - self.lo[1]) / self.step, (U - self.lo[0]) / self.step])
        dU, dV = (map_coordinates(self.field[..., i], g, order=1, mode="nearest") for i in (0, 1))
        return P + dU[:, None] * self.r + dV[:, None] * self.u

    def pix(self, U, V):
        return self.o[0] + U / self.k, self.o[1] - V / self.k

    def sample(self, img, U, V, order=1):
        x, y = self.pix(U, V)
        sx, sy = img.shape[1] / self.a.shape[1], img.shape[0] / self.a.shape[0]
        gx, gy = (x + 0.5) * sx - 0.5, (y + 0.5) * sy - 0.5
        if order != 1:
            g = np.stack([gy, gx])
            if img.ndim == 2:
                return map_coordinates(img, g, order=order, mode="nearest")
            return np.stack([map_coordinates(img[..., i], g, order=order, mode="nearest") for i in range(img.shape[2])], -1)
        # millions of strand points: OpenCV looks them up in blocks of 1024 x n
        n, w = gx.size, 1024
        m = -(-n // w) * w
        mx, my = (np.pad(q.ravel().astype(np.float32), (0, m - n)).reshape(-1, w) for q in (gx, gy))
        im = img if img.dtype == np.float32 else img.astype(np.float32)
        out = np.concatenate([cv2.remap(im, mx[k:k + 8192], my[k:k + 8192], cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE) for k in range(0, len(mx), 8192)])
        return out.reshape(-1, *img.shape[2:])[:n].reshape(*np.shape(gx), *img.shape[2:]).astype(np.float64)

    def paint(self, U, V, raw=False):
        return self.sample(self.raw if raw else self.pic if self.face_pic else self.img, U, V) * self.sample(self.gain, U, V)

    # ---- the whole friend
    def apply(self, objs, skins, hair, lights=()):
        """objs: everything that has to move. skins: meshes under a coat."""
        W = {}
        if self.shape:
            rigid = {}
            for g, spec in self.places:                     # ornaments keep their own shape: moved and scaled as one piece
                for o in g:
                    rigid[o.name] = None
                pts = [world_points(o) for o in g]
                pts = [(o, P, put) for o, (P, put) in zip(g, pts) if P is not None]
                Q = np.concatenate([P for o, P, _ in pts if "Halo" not in o.name])
                U, V, _ = self.uvw(Q)
                m = np.array([(U.min() + U.max()) / 2, (V.min() + V.max()) / 2])
                pc = self.c + m[0] * self.r + m[1] * self.u
                if spec is None:                                         # follow the warp of the coat around it
                    e = max(U.max() - U.min(), V.max() - V.min()) / 2 + 0.02
                    ring = np.array([pc] + [pc + e * (math.cos(a) * self.r + math.sin(a) * self.u) for a in np.linspace(0, 2 * np.pi, 12, endpoint=False)])
                    w = self.warp(ring)
                    sh, k = w[0] - ring[0], np.linalg.norm(w[1:] - w[1:].mean(0), axis=1).mean() / e
                else:                                                    # exact spot and width in the picture
                    x, y, width = spec[:3]
                    f = self.f
                    t = self.c + (x * f + self.off[0] - self.o[0]) * self.k * self.r - (y * f + self.off[1] - self.o[1]) * self.k * self.u
                    sh = (t - pc) - ((t - pc) @ self.b) * self.b
                    k = width * f * self.k / (U.max() - U.min()) if width else 1.0
                    if len(spec) > 3:                                    # width and height
                        kv = spec[3] * f * self.k / (V.max() - V.min())
                        S_ = k * np.outer(self.r, self.r) + kv * np.outer(self.u, self.u) + (k + kv) / 2 * np.outer(self.b, self.b)
                        k = S_
                pd = pc + (np.median(Q @ self.b) - pc @ self.b) * self.b
                for o, P, put in pts:
                    q = pd + ((P - pd) @ k if isinstance(k, np.ndarray) else (P - pd) * k) + sh
                    put(q)
                    W[o.name] = q
                for o in g:
                    if o.type == "LIGHT":
                        o.matrix_world.translation = Vector(pd + (np.array(o.matrix_world.translation) - pd) * (k if np.isscalar(k) else 1.0) + sh)
            for o in objs:
                if o.name in rigid:
                    continue
                P, put = world_points(o)
                if P is not None:
                    q = self.warp(P)
                    put(q)
                    W[o.name] = q
            for o in lights:
                if o.name not in rigid:
                    o.matrix_world.translation = Vector(self.warp(np.array(o.matrix_world.translation)[None])[0])
            bpy.context.view_layer.update()
        if not self.colour:
            return
        self.build_depth(objs, W)
        e = [world_points(o)[0].mean(0) for o in objs if o.name.split(".")[0] in ("Eye_1", "Eye_-1")]
        self.mid = np.mean(e, axis=0) - self.b * 0.3 if e else self.c
        self.skins, self.hair, self.skin0 = [o.name for o in skins], [o.name for o in hair], {}
        for o in skins:
            self.paint_skin(o)
        for o in hair:
            self.paint_hair(o)
            if "Fz" not in o.name:
                self.clear(o)

    def repaint(self, gain):
        """New tone map on the finished model (tone matching without rebuilding)."""
        self.gain = gain.astype(np.float32)
        for n in self.skins + self.hair:                            # some coats went with the ornaments they belonged to
            o = bpy.data.objects.get(n)
            if o is not None:
                (self.paint_skin if n in self.skins else self.paint_hair)(o)

    def build_depth(self, objs, W):
        """Coarse depth picture + normals, to know what the reference really shows."""
        self.cell = 0.016
        n = int(5.0 / self.cell)
        z = np.full(n * n, -9.0)
        self.zh = np.full(n * n, -9.0)                             # with the coat, for things that lie on the fur
        pos, nrm = [], []
        # ornaments that the picture itself replaces do not hide the coat: its colour there is the painted-out picture
        orn = {g.name for _, _, gone, _ in self.reliefs for g in gone} | {g.name for gs, _ in self.places for g in gs} if self.mode == "hero" else set()
        for o in objs:
            if o.type not in ("MESH", "CURVES") or "Halo" in o.name or "Dust" in o.name:
                continue
            P = W[o.name] if o.name in W else world_points(o)[0]
            if P is None:
                continue
            U, V, D = self.uvw(P)
            i = np.clip(((U + 2.5) / self.cell).astype(int), 0, n - 1) + n * np.clip(((V + 2.5) / self.cell).astype(int), 0, n - 1)
            np.maximum.at(self.zh, i, D)
            if o.type == "MESH" and len(P) > 400 and o.name not in orn:
                np.maximum.at(z, i, D)
                nn = np.empty(len(P) * 3)
                o.data.vertices.foreach_get("normal", nn)
                N = nn.reshape(-1, 3) @ np.linalg.inv(np.array(o.matrix_world)[:3, :3])
                pos.append(P)
                nrm.append(N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9))
        self.z, self.n = z, n
        self.zpos, self.znrm = np.concatenate(pos), np.concatenate(nrm)
        self.tree = cKDTree(self.zpos)

    def seen(self, P, N, tol=0.075):
        U, V, D = self.uvw(P)
        i = np.clip(((U + 2.5) / self.cell).astype(int), 0, self.n - 1) + self.n * np.clip(((V + 2.5) / self.cell).astype(int), 0, self.n - 1)
        a, b = (-0.22, 0.12) if self.mode == "hero" else (0.12, 0.42)
        return ss(a, b, N @ self.b) * ss(-tol * 1.6, -tol, D - self.z[i])

    def mirror(self, o):
        """Reflection through the friend's own middle plane (head or body pivot)."""
        p = o
        while p.parent is not None and not any(k in p.name for k in ("HeadPivot", "Pivot")):
            p = p.parent
        M = np.array(p.matrix_world)
        R = np.diag([-1.0, 1, 1, 1])
        return M @ R @ np.linalg.inv(M)

    def colours(self, o, P, N, proc, root=None, raw=False):
        """Colour of the points P (N,3). `proc` = the friend's own colours there."""
        if self.tone is not None:
            proc = self.tone.pattern(proc)
        k = P.shape[0] // N.shape[0]
        R0 = P[::k] if root is None else root
        U, V, _ = self.uvw(P)
        w = np.repeat(self.seen(R0, N), k)[:, None]
        c = self.paint(U, V, raw)
        if raw:
            w = w * ss(0.35, 0.75, self.sample(self.a, U, V))[:, None]
        kn = self.know0 if o.get("strict") else self.know
        if kn is not None and not raw:                            # neighbours and ornaments in front: that colour is not this coat's
            w = w * self.sample(kn, U, V)[:, None]
        M = self.mirror(o)
        Pm, Rm, Nm = (P @ M[:3, :3].T + M[:3, 3]), (R0 @ M[:3, :3].T + M[:3, 3]), N @ M[:3, :3].T
        Um, Vm, _ = self.uvw(Pm)
        wm = np.repeat(self.seen(Rm, Nm), k)[:, None]
        cm = self.paint(Um, Vm, raw)
        if raw:
            wm = wm * ss(0.35, 0.75, self.sample(self.a, Um, Vm))[:, None]
        if self.know is not None and not raw:
            wm = wm * self.sample(kn, Um, Vm)[:, None]
        if o.get("strict"):                                       # limb of one colour: ignore pixels that belong to something else
            L_ = np.array([0.2126, 0.7152, 0.0722])
            ref = math.log(float((proc @ L_).mean()) + 0.01)
            med = min(ref + 0.4, math.log(float(np.percentile((c @ L_)[w[:, 0] > 0.6], 35)) + 0.01)) if (w > 0.6).sum() > 50 else ref
            sat = lambda q: (q.max(1) - q.min(1)) / (q.max(1) + 0.02)
            ok_ = lambda q: (ss(0.75, 0.40, np.log(q @ L_ + 0.01) - med) * ss(0.80, 0.55, sat(q)))[:, None]
            w, wm = w * ok_(c), wm * ok_(cm)
        if self.mode != "hero":                                   # take the one-sided sunlight out: both sides get the same broad tone
            c, cm = self.even(P, R0, Rm, M, c, w, cm, wm, k)
        # tone of the hidden coat follows the visible coat of the same part
        tot = (w + (1 - w) * wm)
        s = tot.sum()
        g = np.ones(3)
        if s > 200:
            g = np.clip(((c * w + cm * wm * (1 - w)).sum(0) / s) / ((proc * tot).sum(0) / s + 1e-4), 0.45, 2.2)
        proc = proc * g
        # hidden parts next to visible ones continue their colour (3D in-paint), further away the own coat takes over
        wr = tot.reshape(len(R0), k).mean(1)
        near = np.zeros((len(R0), 1))
        fillc = np.zeros((len(R0), 3))
        ok = np.flatnonzero(wr > 0.6)
        if len(ok) > 50:
            ok = np.random.default_rng(3).choice(ok, min(len(ok), 9000), replace=False)
            mean = ((c * w + cm * wm * (1 - w)) / np.maximum(tot, 1e-6)).reshape(len(R0), k, 3)[ok].mean(1)
            un = np.flatnonzero(wr < 0.98)
            d, i = cKDTree(R0[ok]).query(R0[un], k=10, workers=-1)
            q = 1 / (d + 0.02) ** 2
            fillc[un] = (mean[i] * q[..., None]).sum(1) / q.sum(1, keepdims=True)
            near[un, 0] = np.exp(-(d[:, 0] / 0.26) ** 2)
        near, fillc = np.repeat(near, k, 0), np.repeat(fillc, k, 0)
        detail = np.clip(proc / (proc.mean(0) + 1e-4), *((0.6, 1.5) if self.tone is None else (0.85, 1.15)))                          # keeps the feather / patch pattern alive
        cont = fillc * (1 - 0.45 + 0.45 * detail)
        if self.mode == "hero":                                   # hidden strands continue what is next to them
            rest = cont * near + (1 - near) * (cm * wm + (1 - wm) * proc)
        else:
            rest = proc if self.tone is None else candy.far(proc)
            rest = cm * wm + (1 - wm) * (rest * (1 - near) + cont * near)
        return np.clip(c * w + (1 - w) * rest, 0.004, 0.97)

    def even(self, P, R0, Rm, M, c, w, cm, wm, k):
        a, b = np.flatnonzero(w[::k, 0] > 0.6), np.flatnonzero(wm[::k, 0] > 0.6)
        if len(a) < 60:
            return c, cm
        rng = np.random.default_rng(4)
        a = rng.choice(a, min(len(a), 5000), replace=False)
        src = R0[a]
        col = np.log(c.reshape(len(R0), k, 3)[a].mean(1) + 0.01)
        mir = src @ M[:3, :3].T + M[:3, 3]
        T, S = cKDTree(src), cKDTree(np.concatenate([src, mir]))
        both = np.concatenate([col, col])

        def lo(tree, val, q, n):
            d, i = tree.query(q, k=n)
            g = np.exp(-(d / 0.20) ** 2) + 1e-6
            return (val[i] * g[..., None]).sum(1) / g.sum(1, keepdims=True)

        def ratio(q):                                             # broad tone of both sides together / broad tone of the visible side
            r = np.clip(lo(S, both, q, 90) - lo(T, col, q, 45), -1.0, 1.0)
            return np.repeat(np.exp(r), k, 0)
        # where one side is bleached by the sun of the picture, the shaded side has the pattern: use it on both
        L_ = np.array([0.2126, 0.7152, 0.0722])
        bright = (lo(T, col, R0, 45) - lo(T, col, Rm, 45)) @ L_
        q = np.repeat(ss(0.10, 0.45, bright), k)[:, None] * wm
        c2, m2 = c * ratio(R0), cm * ratio(Rm)
        return c2 * (1 - q) + m2 * q, m2

    def clear(self, o):
        """Shrinks strands that would cover bare parts of the picture (beak, nose, eyes)."""
        if self.bare is None:
            return
        P, put = world_points(o)
        m = len(o.data.curves)
        k = len(P) // m
        U, V, _ = self.uvw(P)
        x = self.sample(self.bare, U, V, order=1).reshape(m, k)
        N = self.znrm[self.tree.query(P[::k])[1]]
        hit = (x[:, 1:].max(1) > 0.5) & (N @ self.b > 0.0) & (self.seen(P[::k], N) > 0.3)
        if hit.any():
            Q = P.reshape(m, k, 3)
            Q[hit] = Q[hit][:, :1] + (Q[hit] - Q[hit][:, :1]) * 0.05 - N[hit][:, None] * 0.02
            put(Q.reshape(-1, 3))

    # ---- ornaments lifted straight out of the picture
    def relief(self, key, lift=0.03, bulge=0.05, glow=0.93, group=None, depth=None, step=2.2, skins=None):
        """Raised, softly rounded copy of an ornament of the picture. Returns the object."""
        x0, y0 = self.d[f"rel_{key}_at"]
        al = cv2.imdecode(self.d[f"rel_{key}"], 0).astype(np.float32) / 255
        h, w = al.shape
        nx, ny = max(12, int(w / step)), max(12, int(h / step))
        gx, gy = np.meshgrid(np.linspace(0, w - 1, nx), np.linspace(0, h - 1, ny))
        a = map_coordinates(al, [gy.ravel(), gx.ravel()], order=1)
        dist = cv2.distanceTransform((al > 0.5).astype(np.uint8), cv2.DIST_L2, 5)
        dist = cv2.GaussianBlur(dist, (0, 0), max(1.0, 0.01 * max(h, w)))
        hgt = np.sqrt(map_coordinates(dist / (dist.max() + 1e-6), [gy.ravel(), gx.ravel()], order=1))
        X, Y = x0 + gx.ravel(), y0 + gy.ravel()
        U, V = (X - self.o[0]) * self.k, -(Y - self.o[1]) * self.k
        if f"relc_{key}" in self.dd:
            s_ = self.lut[cv2.imdecode(self.dd[f"relc_{key}"], 1)[..., ::-1]]
            c = np.stack([map_coordinates(s_[..., i], [gy.ravel(), gx.ravel()], order=1) for i in range(3)], -1)
        else:
            c = np.clip(self.sample(self.raw, U, V), 0, 1)
        if skins:                                                  # follows the skin: muzzle, brow
            from mathutils.bvhtree import BVHTree
            vs, fs, n0 = [], [], 0
            for o in skins:
                q = world_points(o)[0]
                vs += q.tolist()
                fs += [tuple(i + n0 for i in f.vertices) for f in o.data.polygons]
                n0 += len(q)
            T = BVHTree.FromPolygons(vs, fs)
            q = self.c + U[:, None] * self.r + V[:, None] * self.u + 6 * self.b
            z = np.full(len(U), np.nan)
            for i in np.flatnonzero(a > 0.005):
                h = T.ray_cast(Vector(q[i]), Vector(-self.b))
                if h[0] is not None:
                    z[i] = (np.array(h[0]) - self.c) @ self.b
            bad = np.isnan(z)
            if bad.any() and not bad.all():                          # beyond the modelled part: continue its edge
                z[bad] = z[~bad][cKDTree(np.c_[U, V][~bad]).query(np.c_[U, V][bad])[1]]
            hgt = hgt * np.clip(a * 1.3, 0, 1)
        elif depth is None:                                          # rests on whatever is behind it
            i = np.clip(((U + 2.5) / self.cell).astype(int), 0, self.n - 1) + self.n * np.clip(((V + 2.5) / self.cell).astype(int), 0, self.n - 1)
            # draped over the coat: a smooth sheet through the tips of the fur
            G = self.zh.reshape(self.n, self.n)
            j0, j1 = (np.clip(int((q + 2.5) / self.cell) + e, 0, self.n - 1) for q, e in ((V.min(), -8), (V.max(), 9)))
            i0, i1 = (np.clip(int((q + 2.5) / self.cell) + e, 0, self.n - 1) for q, e in ((U.min(), -8), (U.max(), 9)))
            S_ = G[j0:j1, i0:i1].copy()
            bad = S_ < -5
            if bad.all():
                z = np.full(len(U), 0.4)
            else:
                if bad.any():
                    jj, ii = np.nonzero(~bad)
                    S_[bad] = S_[~bad][cKDTree(np.c_[jj, ii]).query(np.argwhere(bad), workers=-1)[1]]
                S_ = gaussian_filter(maximum_filter(S_, 3), 2.2, mode="nearest")
                z = map_coordinates(S_, [(V + 2.5) / self.cell - j0 - 0.5, (U + 2.5) / self.cell - i0 - 0.5], order=1, mode="nearest")
        else:
            z = np.full(len(U), depth)
        P = self.c + U[:, None] * self.r + V[:, None] * self.u + (z + lift + bulge * hgt)[:, None] * self.b
        idx = np.arange(nx * ny).reshape(ny, nx)
        q = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4)
        q = q[(a[q] > 0.02).any(1)]
        me = bpy.data.meshes.new("Rel_" + key)
        me.from_pydata(P.tolist(), [], q.tolist())
        me.polygons.foreach_set("use_smooth", [True] * len(q))
        for nme, val in (("ref_col", np.c_[c, np.ones(len(P))]), ("ref_w", np.c_[a, a, a, np.ones(len(P))])):
            me.color_attributes.new(nme, "FLOAT_COLOR", "POINT").data.foreach_set("color", val.astype(np.float32).ravel())
        m = bpy.data.materials.new("Relief_" + key)
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        ac, aw = nt.nodes.new("ShaderNodeAttribute"), nt.nodes.new("ShaderNodeAttribute")
        ac.attribute_name, aw.attribute_name = "ref_col", "ref_w"
        nt.links.new(ac.outputs["Color"], b.inputs["Emission Color"])
        dim = nt.nodes.new("ShaderNodeMix")
        dim.data_type, dim.blend_type = "RGBA", "MULTIPLY"
        dim.inputs["Factor"].default_value, dim.inputs["B"].default_value = 1.0, (0.12, 0.12, 0.12, 1)
        nt.links.new(ac.outputs["Color"], dim.inputs["A"])
        nt.links.new(dim.outputs["Result"], b.inputs["Base Color"])
        b.inputs["Emission Strength"].default_value = glow
        b.inputs["Roughness"].default_value = 0.55
        b.inputs["Specular IOR Level"].default_value = 0.2
        ramp = nt.nodes.new("ShaderNodeMapRange")
        soft = float((al[al > 0.02] < 0.9).mean()) > 0.35                # faces melt into the coat, ornaments have a clean edge
        ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = (0.02, 0.92) if soft else (0.25, 0.75)
        nt.links.new(aw.outputs["Fac"], ramp.inputs["Value"])
        nt.links.new(ramp.outputs[0], b.inputs["Alpha"])
        me.materials.append(m)
        o = bpy.data.objects.new("Rel_" + key, me)
        bpy.context.scene.collection.objects.link(o)
        if not group:
            return [o]
        # night: only the bright, magical part of the ornament shines. It is a second
        # skin just above the first one, in the light group of the emissive layer.
        lum = c @ np.array([0.2126, 0.7152, 0.0722])
        m_ = ss(float(np.percentile(lum[a > 0.5], 35)), float(np.percentile(lum[a > 0.5], 80)), lum) * a
        if key in ("pearl", "gem", "frost", "tailflower", "star", "moonA", "moonB", "wingL", "wingR", "bflyL", "bflyR"):          # shines as a whole; a jar or a lantern only where its light is
            m_ = (0.62 + 0.38 * m_) * a
        me2 = me.copy()
        me2.name = "RelGlow_" + key
        q2 = P + 0.0015 * self.b
        me2.vertices.foreach_set("co", q2.ravel())
        me2.color_attributes["ref_w"].data.foreach_set("color", np.c_[m_, m_, m_, np.ones(len(P))].astype(np.float32).ravel())
        m2 = m.copy()
        r_ = next(n for n in m2.node_tree.nodes if n.type == "MAP_RANGE")
        r_.inputs["From Min"].default_value, r_.inputs["From Max"].default_value = 0.0, 1.0
        me2.materials.clear()
        me2.materials.append(m2)
        o2 = bpy.data.objects.new("RelGlow_" + key, me2)
        bpy.context.scene.collection.objects.link(o2)
        o2.lightgroup = group
        o2["pulse"] = key
        F._camera_only(o2)
        return [o, o2]

    def paint_hair(self, o):
        cv = o.data
        n, m = len(cv.points), len(cv.curves)
        if not m:
            return
        k = n // m
        P = world_points(o)[0]
        N = self.znrm[self.tree.query(P[::k])[1]]
        a = np.empty(m * 4, dtype=np.float32)
        cv.attributes["root_col"].data.foreach_get("color", a)
        r = a.reshape(-1, 4)[:, None, :3].copy()
        cv.attributes["tip_col"].data.foreach_get("color", a)
        t = a.reshape(-1, 4)[:, None, :3].copy()
        f = (np.linspace(0, 1, k) ** 0.85)[None, :, None]
        proc = (r * (1 - f) + t * f).reshape(-1, 3)
        keep = o.get("own_colour", False)
        c = proc if keep else self.colours(o, P, N, proc, raw="Fz" in o.name)          # fuzz on hands and feet sees the picture itself
        at = cv.attributes.get("pt_col") or cv.attributes.new("pt_col", "FLOAT_COLOR", "POINT")
        at.data.foreach_set("color", np.c_[c, np.ones(n)].astype(np.float32).ravel())

    def paint_skin(self, o):
        at = o.data.color_attributes.get("skin_col")
        if at is None:
            return
        n = len(o.data.vertices)
        P = world_points(o)[0]
        a = np.empty(n * 4, dtype=np.float32)
        at.data.foreach_get("color", a)
        a = self.skin0.setdefault(o.name, a.copy())
        nn = np.empty(n * 3)
        o.data.vertices.foreach_get("normal", nn)
        N = nn.reshape(-1, 3) @ np.linalg.inv(np.array(o.matrix_world)[:3, :3])
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
        c = self.colours(o, P, N, a.reshape(-1, 4)[:, :3].astype(float))
        at.data.foreach_set("color", np.c_[c, np.ones(n)].astype(np.float32).ravel())
        for s in o.material_slots:                                # skin between short hairs is as bright as the hair
            nt = s.material.node_tree
            b = next((x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"), None)
            if b and not s.material.get("fitted"):
                a_ = nt.nodes.new("ShaderNodeAttribute")
                a_.attribute_name = "skin_col"
                nt.links.new(a_.outputs["Color"], b.inputs["Emission Color"])
                b.inputs["Emission Strength"].default_value = 0.42 if self.mode == "hero" else 0.26
                s.material["fitted"] = True

    # ---- ornaments: the picture itself projected onto the visible side
    def decal(self, o, strength=1.0, facing=(0.05, 0.30), tol=0.05):
        """Adds the reference picture to an ornament's material where it is visible."""
        P = world_points(o)[0]
        n = len(P)
        nn = np.empty(n * 3)
        o.data.vertices.foreach_get("normal", nn)
        N = nn.reshape(-1, 3) @ np.linalg.inv(np.array(o.matrix_world)[:3, :3])
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
        name = o.name.split(".")[0]
        if self.mode != "hero" and name in ("Eye_1", "Eye_-1"):      # walking views: both eyes use the better-seen one
            other = bpy.data.objects.get("Eye_-1" if name == "Eye_1" else "Eye_1")
            c0, c1 = world_points(other)[0].mean(0), P.mean(0)
            t0, t1 = ((np.asarray(q) - self.mid) @ np.array([self.b[0], self.b[1], 0]) for q in (c0, c1))
            if t0 > t1:
                M = self.mirror(o)
                P, N = P @ M[:3, :3].T + M[:3, 3], N @ M[:3, :3].T
        U, V, D = self.uvw(P)
        f = np.abs(N @ self.b) if o.get("two_sided") else N @ self.b
        i = np.clip(((U + 2.5) / self.cell).astype(int), 0, self.n - 1) + self.n * np.clip(((V + 2.5) / self.cell).astype(int), 0, self.n - 1)
        w = ss(*facing, f) * ss(-tol * 1.6, -tol, D - self.z[i]) * strength
        if not name.startswith("Eye_"):
            w = w * ss(0.4, 0.8, self.sample(self.a, U, V))
        if name.startswith("Eye_") and "eyes" in self.dd:              # stay inside the eye of the picture
            ex, ey, rx, ry, an = self.dd["eyes"][0 if (P.mean(0) - self.mid) @ self.r < 0 else 1]
            x, y = self.pix(U, V)
            ca, sa = math.cos(an), math.sin(an)
            qx, qy = ((x - ex) * ca + (y - ey) * sa) / rx, (-(x - ex) * sa + (y - ey) * ca) / ry
            q = np.maximum(np.hypot(qx, qy) / 0.955, 1.0)
            qx, qy = qx / q * rx, qy / q * ry
            x, y = ex + qx * ca - qy * sa, ey + qx * sa + qy * ca
            U, V = (x - self.o[0]) * self.k, -(y - self.o[1]) * self.k
        c = np.clip(self.sample(self.raw, U, V), 0, 1)
        for nme, val in (("ref_col", np.c_[c, np.ones(n)]), ("ref_w", np.c_[w, w, w, np.ones(n)])):
            at = o.data.color_attributes.get(nme) or o.data.color_attributes.new(nme, "FLOAT_COLOR", "POINT")
            at.data.foreach_set("color", val.astype(np.float32).ravel())
        self.picture_material(o)

    def picture_material(self, o):
        """Mixes the attributes ref_col / ref_w into the materials of `o`."""
        for s in o.material_slots:
            m = s.material.copy()
            s.material = m
            nt = m.node_tree
            for b in [x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"]:
                st = b.inputs["Emission Strength"]                    # shows the picture as it is, plus a little studio light
                mx = nt.nodes.new("ShaderNodeMix")
                fw = nt.nodes.new("ShaderNodeAttribute")
                fw.attribute_name = "ref_w"
                if st.links:
                    nt.links.new(st.links[0].from_socket, mx.inputs[2])
                else:
                    mx.inputs[2].default_value = st.default_value
                mx.inputs[3].default_value = 0.84
                nt.links.new(fw.outputs["Fac"], mx.inputs[0])
                nt.links.new(mx.outputs[0], st)
                for sock in ("Base Color", "Emission Color"):
                    i_ = b.inputs[sock]
                    mix = nt.nodes.new("ShaderNodeMix")
                    mix.data_type = "RGBA"
                    aw, ac = nt.nodes.new("ShaderNodeAttribute"), nt.nodes.new("ShaderNodeAttribute")
                    aw.attribute_name, ac.attribute_name = "ref_w", "ref_col"
                    if i_.links:
                        nt.links.new(i_.links[0].from_socket, mix.inputs["A"])
                    else:
                        mix.inputs["A"].default_value = i_.default_value
                    dim = nt.nodes.new("ShaderNodeMix")
                    dim.data_type, dim.blend_type = "RGBA", "MULTIPLY"
                    dim.inputs["Factor"].default_value = 1.0
                    dim.inputs["B"].default_value = (0.22, 0.22, 0.22, 1) if sock == "Base Color" else (1, 1, 1, 1)
                    nt.links.new(ac.outputs["Color"], dim.inputs["A"])
                    nt.links.new(dim.outputs["Result"], mix.inputs["B"])
                    nt.links.new(aw.outputs["Fac"], mix.inputs["Factor"])
                    nt.links.new(mix.outputs["Result"], i_)


def available(fid):
    return os.path.exists(os.path.join(DIR, fid + ".npz")) and not os.environ.get("LUMI_NOFIT")
