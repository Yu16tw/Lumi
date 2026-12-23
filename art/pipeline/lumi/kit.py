"""Modelling tools for the ten LUMI friends: materials, tubes, soft limbs, ears,
plume tails and the coat groomer. NO ornaments live here: every friend models
its own accessories inside its own file, so no two friends share a prop."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector
from scipy.spatial import cKDTree

from . import candy
from . import face as F
from . import fur, geo
from . import refit as R
from . import ultra as U
from .creatures import base as B

_m = {}


def mat(name, col, metal=0.0, rough=0.4, emit=0.0, ecol=None, trans=0.0, ior=1.45, sss=0.0, coat=0.0, alpha=1.0, spec=0.5):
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
    i["Specular IOR Level"].default_value = spec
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


def gem_mat(name, core, edge, glow=0.8, rim="#FFFFFF"):
    """Clear lit crystal: bright heart, deep colour towards the rim, thin light edge."""
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    lw = g.add("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.5
    f = lw.outputs["Facing"]
    c = g.ramp(f, ((0.0, core), (0.62, edge), (0.90, edge), (1.0, rim)), "LINEAR")
    b = g.add("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.06
    b.inputs["Coat Weight"].default_value = 1.0
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    g.link(g.ramp(f, ((0.0, glow), (0.7, glow * 0.45), (1.0, glow)), "LINEAR"), b.inputs["Emission Strength"])
    tr = g.add("ShaderNodeBsdfTransparent")
    mx = g.add("ShaderNodeMixShader")
    mx.inputs[0].default_value = 0.88
    g.link(tr.outputs[0], mx.inputs[1])
    g.link(b.outputs[0], mx.inputs[2])
    g.link(mx.outputs[0], g.out.inputs["Surface"])
    _m[name] = g.m
    return g.m


def blade_mat(name, root, tip, glow=0.12, alpha=0.86, vein=0.30, edge=1.0):
    """Petal / glass feather with veins and a bright rim (uses U.leaf attrs)."""
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    c = g.mix(g.ramp(t, ((0.0, 0.0), (1.0, 1.0))), root, tip)
    w = g.math("SINE", g.math("ADD", g.math("MULTIPLY", t, 46.0), g.math("MULTIPLY", e, -16.0)))
    vein_ = g.math("MULTIPLY", g.ramp(w, ((0.72, 0.0), (1.0, 1.0))), vein)
    rim = g.math("MULTIPLY", g.math("MAXIMUM", g.ramp(e, ((0.82, 0.0), (1.0, 0.85))), g.ramp(e, ((0.0, 0.5), (0.08, 0.0)))), edge)
    c = g.mix(g.math("MAXIMUM", vein_, rim), c, "#FFFFFF")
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
         density=None, length_fn=None, curl=0.08, leaf=0.9, thin=0.60, wander=0.30, gather=0.80, bend=0.5, fly=0, hs=1.0, seed=1, r=0.0017):
    """Undercoat + hand-groomed tufts + optional flyaways as one coat."""
    lf = lift_fn or (lambda p, n: np.full(len(p), lift))
    out = [fur.grow(ob, fur.Groom(count=int(under * 1.2 * hs), length=length * 0.62, length_var=0.45, lift_fn=lf, bend=bend, comb=comb, frizz=0.07,
                                  curl_amp=0.012, clump=0.18, clump_size=0.022, clump2=0, segments=6, radius_root=r * 1.08, radius_tip=0.0003,
                                  density=density, length_fn=length_fn, color_fn=colors, seed=seed), name + "Under", material)]
    if locks:
        out.append(U.tufts(ob, name + "Tufts", material, count=int(locks * max(hs, .1)), strands=max(6, int(strands * hs)), length=length, spread=spread,
                           comb=comb, color_fn=colors, density=density, length_fn=length_fn, lift_fn=lf, bend=bend, radius=r, tip_gather=gather,
                           jitter=0.08, thin=thin, wander=wander, curl=curl, leaf=leaf, segments=8, seed=seed + 1))
    if fly and candy.on():
        fly *= candy.on()["fly"]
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


# --------------------------------------------------------------------------- bookkeeping
def pin(ob, shot, center, px, py, lift=0.0):
    """Point and normal of `ob` under pixel (px, py) of the 1000 px model view."""
    r, u, b = (Vector(v) for v in R.axes(shot["yaw"], shot["pitch"]))
    s = shot["size"] / 1000
    q = Vector(center) + r * ((px - 500) * s) + u * ((500 - py) * s)
    S = geo.Surface(ob)
    loc, n = S.cast(q + b * 5, -b)
    if loc is None:                                     # just beside the part: closest point of it
        w = [S.nearest(q + b * t) for t in np.linspace(-0.8, 0.8, 33)]
        loc, n = min(w, key=lambda e: (e[0] - q - b * (e[0] - q).dot(b)).length)
        loc = q + b * (loc - q).dot(b)
    return loc + n * lift, n


def flat(x):
    for o in x:
        if isinstance(o, (list, tuple)):
            yield from flat(o)
        elif o is not None:
            yield o


def blink_eyes(face, head, eye):
    """Second, closed pair of eyes (hidden) -> ({side: (open parts, closed parts)}, objects)."""
    alt = U.Face2(face.s, geo.Surface(head), **eye)
    lw, face.s.line_w = face.s.line_w, max(face.s.line_w, 0.0050) * 1.45       # still readable at 48 px
    alt.eyes("sleep")
    face.s.line_w = lw
    for o in alt.objs:
        o.hide_render = True
    key = lambda o: o.name.split(".")[0].split("_")
    parts = ("Eye", "Cornea", "Hi", "Rim", "LashLine", "Lash", "Lid", "LidLash")
    return {s: ([o for o in face.objs if key(o)[0] in parts and key(o)[1] == str(s)], [o for o in alt.objs if key(o)[1] == str(s)]) for s in (-1, 1)}, alt.objs


class Fitted:
    """Ties a friend to its owner's picture (lumi/refit.py)."""

    def fit_init(self, fid, expr, default, poses):
        self.fit = R.Refit(fid) if R.available(fid) else None
        self.decals, self.idle, self.idle_expr, self.expr = [], poses["idle"], default["idle"], expr
        self.shut = bool(candy.on()) and fid not in candy.ASLEEP and F.EXPRESSIONS.get(expr, {}).get("eyes") in ("happy", "sleep")
        if self.fit and self.shut:
            candy.shut_eyes(self.fit)

    def hero(self):
        return bool(self.fit) and self.fit.mode == "hero"

    def fur_args(self, base, own):
        """Fur material settings: fitted coats read one colour per hair point."""
        if not self.fit:
            return {**base, **own}
        out = {**base, **own, **dict(sheen=0.62, ambient=0.50 if self.fit.mode == "hero" else 0.30, coat=0.02, point=True)}
        return {**out, **candy.FUR} if candy.on() else out

    def face_fit(self, face, ob, eye_pic, muzzle_lift):
        self.skin_ob = ob
        if self.fit and self.fit.mode == "hero" and self.expr == self.idle_expr and "rel_muzzle" in self.fit.d:
            self.fit.face_pic = True                        # the everyday face comes from the picture, other faces are modelled
            for o in [o for o in face.objs if o.name.split(".")[0].split("_")[0].rstrip("-1") in ("Mouth", "MouthLine", "Tongue", "Teeth", "LipTop", "Nose", "Nostril")]:
                face.objs.remove(o)
                bpy.data.objects.remove(o)
            self.relief("muzzle", "head", lift=muzzle_lift, bulge=0.012, skins=[ob])
        self.eye_reliefs = []
        if self.hero() and self.expr == self.idle_expr:
            for side in (-1, 1):                            # eyes with lids and lashes, straight from the picture
                if f"rel_eye{side}" in self.fit.d:
                    for o in [o for o in face.objs if o.name.split(".")[0].split("_")[0] in ("Eye", "Cornea", "Hi", "Rim", "LashLine", "Lash", "Lid", "LidLash", "Closed", "SLash") and f"_{side}" in o.name.split(".")[0]]:
                        face.objs.remove(o)
                        bpy.data.objects.remove(o)
                    self.eye_reliefs.append(side)
                    self.relief(f"eye{side}", "head", lift=muzzle_lift + 0.012, bulge=0.030, skins=[ob])
        if self.fit and eye_pic:                            # iris, pupil and light spots come from the picture
            for o in [o for o in face.objs if o.name.split("_")[0] in (("Cornea",) if candy.on() else ("Hi", "Cornea")) + (("Rim", "LashLine") if self.fit.mode == "hero" else ())]:
                face.objs.remove(o)
                bpy.data.objects.remove(o)
            self.decal([o for o in face.objs if o.name.startswith("Eye_")], facing=(-0.1, 0.12), tol=0.12)

    def fit_apply(self, bd, hp, piv, root, parts=None):
        """Idle pose -> warp, colours, ornaments. Every other pose inherits the result."""
        parts = parts if parts is not None else [q for p in self.on.values() for q in p]
        iz = self.idle
        hp.rotation_euler = [math.radians(a) for a in iz.get("head", (0, 0, 0))]
        piv.rotation_euler = [math.radians(a) for a in iz.get("tilt", (0, 0, 0))]
        piv.scale = iz.get("sq", (1, 1, 1))
        B.update()
        everything = [o for o in {o.name: o for o in bd.meshes + bd.hair + bd.extra + parts}.values() if o.name in bpy.data.objects]
        lit = [o for o in bpy.data.objects if o.type == "LIGHT" and o.lightgroup == U.RIM_GROUP]
        self.fit.apply(everything, bd.meshes, bd.hair, lit)
        bd.fit = self.fit
        for o, kw in self.decals:
            if o.name in bpy.data.objects:
                self.fit.decal(o, **kw)
        for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Lid_")]:
            self.fit.lid(o)
        if self.fit.mode == "hero" and "eyes" in self.fit.dd and not self.shut:
            for side in (-1, 1):                        # closed eyes: lids with the fur of the picture under the lash line
                lash = [o for o in bpy.data.objects if o.name.split(".")[0] == f"Closed_{side}"]
                if not lash:
                    continue
                off = Vector(0.016 * self.fit.b)
                for o in [o for o in bpy.data.objects if o.name.startswith((f"Closed_{side}", f"SLash_{side}_"))]:
                    o.matrix_world = Matrix.Translation(off) @ o.matrix_world
                patch = self.fit.lid_patch(side, [self.skin_ob])
                if candy.on():
                    patch += self.lid_plush(side, patch[0])
                for o in patch:
                    B.parent_keep(o, hp)
                    bd.extra.append(o)
                    o.hide_render = lash[0].hide_render
                    if o.hide_render:                   # belongs to the blink
                        bd.eyes.setdefault(side, ([], []))[1].append(o)
        if self.fit.mode == "hero":                     # seen from the angle of the picture: ornaments lifted out of the picture
            for key, where, gone, kw in self.fit.reliefs:
                p = where if not isinstance(where, str) else {"head": hp, "body": piv, "root": root}.get(where) or bd.joints[where]
                for o in self.fit.relief(key, **kw):
                    B.parent_keep(o, p)
                    bd.extra.append(o)
                    if key in ("eye-1", "eye1"):
                        bd.eyes.setdefault(int(key[3:]), ([], []))[0].append(o)
            for g in {g.name: g for _, _, gone, _ in self.fit.reliefs for g in gone}.values():     # last: one ornament may rest on another
                for l in (bd.meshes, bd.extra, bd.hair):
                    if g in l:
                        l.remove(g)
                bpy.data.objects.remove(g)
            B.update()

    def lid_plush(self, side, patch):
        """Short coat of a blinking eye, in the colour of the fur around it; ends above the lash line."""
        n = len(patch.data.vertices)
        co, w = np.empty(n * 3), np.empty(n * 4, np.float32)
        patch.data.vertices.foreach_get("co", co)
        patch.data.color_attributes["ref_w"].data.foreach_get("color", w)
        tree, w, c = cKDTree(co.reshape(-1, 3)), w.reshape(-1, 4)[:, 0], co.reshape(-1, 3).mean(0)
        lash = np.concatenate([R.world_points(o)[0] for o in bpy.data.objects if o.name.split(".")[0] == f"Closed_{side}"])
        ink = cKDTree(lash)
        away = lambda p, nr: U.unit(p - c) * 0.6 + np.array([0, 0, -0.5])
        g = fur.Groom(count=16000, length=0.045, segments=5, lift=0.30, comb=away, color_fn=U.cols("#FFFFFF", "#FFFFFF"), seed=self.seed() if isinstance(self, Rig) else 7 + side, clump=0.1, clump2=0,
                      density=lambda p, nr: (w[tree.query(p)[1]] > 0.15) * fur.smoothstep(0.004, 0.012, ink.query(p)[0]), length_fn=lambda p, nr: 0.35 + 0.65 * fur.smoothstep(0.01, 0.05, ink.query(p)[0]))
        h = fur.grow(patch, g, f"LidPlush{side}", self.fur if isinstance(self, Rig) else self.furm)
        self.fit.paint_hair(h)
        return [h]

    def tuck_feet(self, bd, feet):
        """Walking and turning views look from other sides than the picture: slide every foot
        back until its heel is under the lower edge of the coat, so that no gap opens."""
        mine = {q.name for f in feet for q in f.children_recursive}
        coat = [R.world_points(o)[0] for o in bd.hair if o.name in bpy.data.objects and o.name not in mine]
        coat = np.concatenate([q for q in coat if q is not None])
        c = np.median(coat[coat[:, 2] < 0.5], axis=0)[:2] if (coat[:, 2] < 0.5).any() else np.zeros(2)
        for f in feet:
            Q = [R.world_points(o)[0] for o in f.children_recursive if o.type in ("MESH", "CURVES")]
            Q = [q for q in Q if q is not None and len(q)]
            if not Q:
                continue
            Q = np.concatenate(Q)
            d = Q[:, :2].mean(0) - c
            d /= np.linalg.norm(d) + 1e-9
            q = coat[:, :2] - Q[:, :2].mean(0)
            low = (coat[:, 2] < np.percentile(Q[:, 2], 95) + 0.03) & (np.abs(q @ np.array([-d[1], d[0]])) < 0.09)
            if low.sum() < 200:
                continue
            edge = np.percentile((coat[low, :2] - c) @ d, 97)
            heel = np.percentile((Q[:, :2] - c) @ d, 12)
            s = min(0.0, edge + 0.02 - heel)
            f.location = f.location + f.parent.matrix_world.to_3x3().inverted() @ Vector((*(d * max(s, -0.30)), 0)) if f.parent else f.location + Vector((*(d * max(s, -0.30)), 0))
            print(f"   {f.name}: moved back {-s:.3f}")
        B.update()

    def decal(self, *obs, **kw):
        """Ornament parts that take their picture from the reference on the visible side."""
        self.decals += [(o, kw) for o in flat(obs) if o.type == "MESH"]
        return obs

    def relief(self, key, where, *gone, **kw):
        """Hero views: ornament `key` of the picture as a raised relief; `gone` = modelled parts it stands in for."""
        if self.fit and "rel_" + key in self.fit.d:
            self.fit.reliefs.append((key, where, list(flat(gone)), kw))

    def place(self, *obs, at=None):
        """Ornament that keeps its shape. at = (x, y, width) in picture pixels."""
        obs = list(flat(obs))
        if self.fit:
            self.fit.places.append((list(obs), at))
        return obs


class Rig(Fitted):
    """One friend under construction: which part hangs on which pivot, the coat
    material, seeds, and the joints that move late (ears, tail, pendants)."""

    def __init__(self, fid, pose, poses, expr, default, seed, hs, **furkw):
        reset()
        self.id, self.t, self.pose, self.pz, self.idle = fid, fid.capitalize(), pose, poses[pose], poses["idle"]
        self.expr = expr if expr is not None else default[pose]
        self.hs, self._seed = hs, seed
        self.root = B.pivot(self.t, (0, 0, 0))
        self.bd = B.Build(fid, self.root)
        self.bd.joints = {}
        self.fit_init(fid, self.expr, default, poses)
        self.fur = fur.fur_material(self.t + "Fur", **self.fur_args(dict(sheen=0.42, roughness=0.36, radial=0.80, coat=0.04, ambient=0.055, tip_power=0.85), furkw))
        self.on = {"head": [], "body": [], "root": [], "feet": []}
        self.soft, self.rng = [], np.random.default_rng(seed)

    def seed(self):
        self._seed += 7
        return self._seed

    def reg(self, obs, mesh=False):
        for o in obs:
            if o.type == "CURVES":
                self.bd.hair.append(o)
            elif o.type in ("MESH", "CURVE"):
                (self.bd.meshes if mesh else self.bd.extra).append(o)

    def add(self, where, *obs, mesh=False):
        obs = list(flat(obs))
        self.reg(obs, mesh)
        self.on[where] += obs
        return obs

    def joint(self, name, loc, obs, where="body", axis=None, amp=0.0, to=None):
        """Pivot that carries `obs`. `to` = matrix: parts were built at the origin
        and the finished group is then moved there."""
        obs = list(flat(obs))
        p = B.pivot(self.t + name, (0, 0, 0) if to is not None else loc)
        B.attach(obs, p)
        if to is not None:
            p.matrix_world = to
            B.update()
        self.reg(obs)
        self.on[where].append(p)
        self.bd.joints[name] = p
        if axis:
            self.soft.append((p, axis, amp))
        return p

    def coat(self, ob, name, colors, comb, length, **kw):
        return coat(ob, self.t + name, kw.pop("material", self.fur), colors, comb, length, hs=self.hs, seed=self.seed(), **kw)

    def skin(self, ob, colors, material=None, sss=0.4, radius=(0.8, 0.45, 0.35), grain=0.22):
        """Paint the skin under the coat with the root colours of the coat."""
        co, nr, _ = geo.mesh_arrays(ob)
        U.paint(ob, colors(co, nr, np.random.default_rng(1))[0])
        ob.data.materials.append(material or U.velvet(self.t + "Skin", "#FFFFFF", attr="skin_col", grain=grain, sss=sss, sss_radius=radius))
        return ob

    # ---- head
    def head(self, center, R, shape, face, eye_pic=False, muzzle_lift=0.022, **eye):
        self.H, self.R = Vector(center), R
        ob = U.ellipsoid(self.t + "Head", self.H, R, shape, *((288, 176) if self.fit else (128, 64)))
        if self.fit and eye_pic and self.fit.mode == "hero" and "eye_depth" in face:
            face = {**face, "eye_depth": face["eye_depth"] * 0.5}             # the bulge is already in the picture; a flat ball keeps the outline exact
        if self.fit:
            face = {"lid_arch": 0.22, **face}                                 # soft arched lids instead of a straight cut
        if candy.on():
            face = {**face, "highlights": candy.HIGHLIGHTS}
        arch = face.pop("lid_arch", None)
        spec = F.FaceSpec(head_center=tuple(self.H), direction=(0, -1, 0), name=self.id, **face)
        if arch is not None:
            spec.lid_arch = arch
        self.face = U.Face2(spec, geo.Surface(ob), **{**dict(hi_tint="#FFFFFF", fibre=0.6, iris_glow=0.16, nose_k=0.17), **eye}).build(self.expr)
        self.bd.face = self.face
        self.headm = ob
        self.face_fit(self.face, ob, eye_pic, muzzle_lift)
        self.bd.eyes, self.bd.trail = {}, []
        if self.eye_reliefs or any(o.name.startswith("Eye_") for o in self.face.objs):          # hidden closed eyes for blinks and winks
            self.bd.eyes, shut = blink_eyes(self.face, ob, eye)
            self.on["head"] += shut
        return ob, self.face

    def head_coat(self, col, length, front=0.30, cheek=0.5, spots=(), under=300000, locks=2700, strands=52, spread=0.020, flow=None, lift=0.22,
                  side_lift=0.22, cheek_z=(0.18, -0.07), density=None, len_fn=None, droop=0.35, edge=(0.35, 1.0), **kw):
        """Coat that is short velvet round the features and long at the rim.
        spots = [(point, r0, r1)] keeps the fur away from ornaments."""
        fc, H, R, face = np.array(self.H + Vector((0, -self.R[1] - 0.17, -0.11))), self.H, self.R, self.face

        def under_col(p, n, rng):                       # bare spots (blinks, closed eyes) match the tips of the coat
            r, t = col(p, n, rng)
            return r * 0.30 + t * 0.70, t
        self.skin(self.headm, under_col)

        def hflow(p, n):
            v = U.unit(p - fc)
            v[:, 1] = np.maximum(v[:, 1], 0.05)
            v[:, 2] -= droop * fur.smoothstep(H.z + 0.08, H.z - 0.22, p[:, 2])
            return v

        def hlen(p, n):
            x, y, z = face.plate_coords(p)
            e = fur.smoothstep(edge[0], edge[1], np.sqrt((x / (R[0] * 0.89)) ** 2 + ((y + 0.05) / (R[2] * 0.85)) ** 2))
            ck = fur.smoothstep(R[0] * 0.61, R[0] * 0.93, np.abs(p[:, 0] - H.x)) * fur.smoothstep(H.z + cheek_z[0], H.z + cheek_z[1], p[:, 2])
            k = (front + (1 - front) * e) * face.short_mask(p) * (1 + cheek * ck)
            return k * len_fn(p, n) if len_fn else k

        def dens(p, n):
            k = face.clear_mask(p)
            for q, a, b in spots:
                k = k * fur.smoothstep(a, b, np.linalg.norm(p - np.array(q), axis=1))
            return k * density(p, n) if density else k
        return self.coat(self.headm, "HeadFur", col, flow or hflow, length, under=under, locks=locks, strands=strands, spread=spread, density=dens, length_fn=hlen,
                         lift_fn=lambda p, n: lift + side_lift * fur.smoothstep(R[0] * 0.54, R[0] * 0.93, np.abs(p[:, 0] - H.x)) + 0.12 * fur.smoothstep(-0.2, 0.5, n[:, 1]), **kw)

    def surf(self, ob):
        return geo.Surface(ob)

    def finish(self, head_at, body_at=(0, 0, 0.25), center=(0, 0, 1.05), nod=3.0, feet_follow=("happy",)):
        pz, bd = self.pz, self.bd
        piv = B.pivot(self.t + "Pivot", body_at, self.root)
        hp = B.pivot(self.t + "HeadPivot", head_at, piv)
        for o in self.on["head"]:
            B.parent_keep(o, hp)
        for o in self.on["body"]:
            B.parent_keep(o, piv)
        for o in self.on["feet"]:
            B.parent_keep(o, piv if self.pose in feet_follow else self.root)
        B.update()
        if self.fit:                                        # the fit is made in the idle pose; every other pose inherits it
            self.fit_apply(bd, hp, piv, self.root)
            if candy.on():
                candy.finish(self.id)
            if not self.hero():
                self.tuck_feet(bd, self.on["feet"])
        hp.rotation_euler = [math.radians(a) for a in pz.get("head", (0, 0, 0))]
        piv.rotation_euler = [math.radians(a) for a in pz.get("tilt", (0, 0, 0))]
        piv.scale = pz.get("sq", (1, 1, 1))
        self.root.location.z = pz.get("h", 0.0)
        piv.location.z += pz.get("lift", 0.0)
        self.soft.append((hp, "x", nod))
        bd.parts = {"body": piv, "head": hp}
        bd.soft, bd.feet = self.soft, self.on["feet"]
        bd.center = Vector(center) + Vector((0, 0, pz.get("h", 0.0)))
        bd.pose = self.pose
        return bd


# --------------------------------------------------------------------------- anatomy
def axes(aim, back):
    """Rotation with local Y along `aim` and local Z towards `back`."""
    y = Vector(aim).normalized()
    z = (Vector(back) - y * Vector(back).dot(y)).normalized()
    return Matrix((y.cross(z), y, z)).transposed().to_4x4()


def paw(name, at, aim, back, r, n, material, long=0.62, fan=0.30, curl=0.35, thick=0.62, finger=None, out=0.72, claw=None, claw_len=0.5):
    """Little hand or foot: palm + n separate rounded fingers. aim = direction of
    the fingers, back = direction of the back of the hand."""
    M_ = Matrix.Translation(at) @ axes(aim, back)
    f = finger or 0.92 / n
    obs = [U.ellipsoid(name + "Palm", (0, 0, 0), (r, r * 0.92, r * thick), seg=40, rings=24)]
    for i in range(n):
        u = (i - (n - 1) / 2) / max(1, (n - 1) / 2) if n > 1 else 0
        L = r * long * (1 - 0.16 * u * u)
        o = U.ellipsoid(f"{name}Fg{i}", (0, L * 0.75, 0), (r * f, L, r * f * 1.05), seg=28, rings=18)
        T = Matrix.Translation((u * r * (0.98 - f), r * out * (1 - 0.13 * u * u), 0)) @ Matrix.Rotation(-u * fan, 4, "Z") @ Matrix.Rotation(-curl, 4, "X")
        o.data.transform(T)
        obs.append(o)
        if claw:
            c = U.ellipsoid(f"{name}Cl{i}", (0, L * 1.72 + r * claw_len * 0.35, -r * f * 0.25), (r * f * 0.48, r * claw_len, r * f * 0.5),
                            lambda c: (1 - 0.7 * max(0, c.y), 1, 1 - 0.6 * max(0, c.y)), seg=16, rings=12)
            c.data.transform(T)
            c.data.materials.append(claw)
            obs.append(c)
    for o in obs:
        if not o.data.materials:
            o.data.materials.append(material)
    return put(obs, M_)


def fuzz(rg, obs, color, length=0.014, dens=52000, lift=0.45, r=0.0014, comb=None):
    """Very short velvet fuzz on paws and skin parts."""
    out = []
    for o in obs:
        co, _, tri = geo.mesh_arrays(o)
        a = 0.5 * np.linalg.norm(np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]]), axis=1).sum()
        out.append(fur.grow(o, fur.Groom(count=max(40, int(dens * a * 6 * rg.hs)), length=length, length_var=0.4, lift=lift, bend=0.4, frizz=0.1, clump=0.1, clump_size=0.02, segments=4,
                                         clump2=0, radius_root=r, radius_tip=0.0003, comb=comb, color_fn=color, seed=rg.seed()), o.name + "Fz", rg.fur))
    return out


def round_ear(name, r, thick, cup, outer, inner, material, tall=1.0, inset=0.74, low=0.0):
    """Round cupped ear facing -Y; the root sits at the origin, colours painted
    (outer rim / inner bowl)."""
    o = geo.uv_sphere(name, r=1.0, seg=72, rings=48)
    cols = []
    a, b = U.lin(outer), U.lin(inner)
    for v in o.data.vertices:
        x, y, z = v.co
        q = math.sqrt(x * x + z * z)
        yy = y * thick * (1.0 + 0.25 * (1 - q))
        k = 0.0
        if y < 0:
            k = max(0.0, 1 - (q / inset) ** 2.6)
            yy += cup * k ** 0.6
        cols.append(a * (1 - min(1, k * 2.4)) + b * min(1, k * 2.4))
        v.co = (x * r * (1 - 0.10 * max(0, -z)), yy - 0.10 * r * x * x, (z * tall + 0.82 * tall - low) * r)
    o.data.update()
    U.paint(o, np.array(cols))
    o.data.materials.append(material)
    return o


def sweep(name, C, W, material, H=None, nu=72, nv=80, up=(0, 0, 1), dent=None, close=True, start=0.0):
    """Tube with an elliptic cross-section along the smooth path `C`. W / H are the
    half widths at the path points; dent(u, v) -> relative radius (folds)."""
    from scipy.interpolate import PchipInterpolator, CubicSpline
    C = np.array(C, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    s /= s[-1]
    t = np.linspace(0, 1, nv)
    P_ = CubicSpline(s, C)(t)
    w = PchipInterpolator(s, W)(t)
    h = PchipInterpolator(s, H if H is not None else W)(t)
    T = U.unit(np.gradient(P_, axis=0))
    X = np.cross(np.array(up, float), T[0])
    X = X / (np.linalg.norm(X) + 1e-9)
    vs, at = [], []
    for j in range(nv):
        X = X - T[j] * (X @ T[j])
        X = X / np.linalg.norm(X)
        Y = np.cross(T[j], X)
        for i in range(nu):
            a = 2 * math.pi * i / nu
            k = dent(a, t[j]) if dent else 1.0
            vs.append(P_[j] + (X * math.cos(a) * w[j] + Y * math.sin(a) * h[j]) * k)
            at.append((t[j], a))
    fs = [(j * nu + i, j * nu + (i + 1) % nu, (j + 1) * nu + (i + 1) % nu, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu)]
    if close:
        vs.append(P_[-1] + T[-1] * min(w[-1], h[-1]) * 0.6)
        at.append((1.0, 0.0))
        n0 = (nv - 1) * nu
        fs += [(n0 + i, n0 + (i + 1) % nu, len(vs) - 1) for i in range(nu)]
    return surface(name, vs, fs, at, material)


def surface(name, vs, fs, at, material, thick=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in vs], [], fs)
    me.polygons.foreach_set("use_smooth", [True] * len(fs))
    at = np.array(at, dtype=np.float32)
    for n, c in (("wt", 0), ("we", 1)):
        me.attributes.new(n, "FLOAT", "POINT").data.foreach_set("value", at[:, c])
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    geo.link(o)
    if thick:
        m = o.modifiers.new("Solid", "SOLIDIFY")
        m.thickness, m.offset = thick, 0
    return o


def sheet(name, fn, material, nu=60, nv=30, thick=0.0, cyclic=False):
    """Cloth: fn(u 0..1, v 0..1) -> xyz."""
    vs, at = [], []
    for j in range(nv + 1):
        for i in range(nu + (0 if cyclic else 1)):
            vs.append(fn(i / nu, j / nv))
            at.append((j / nv, i / nu))
    w = nu if cyclic else nu + 1
    fs = [(j * w + i, j * w + (i + 1) % w, (j + 1) * w + (i + 1) % w, (j + 1) * w + i) for j in range(nv) for i in range(nu)]
    return surface(name, vs, fs, at, material, thick)


def whisker(name, a, b, material, bow=0.06, r=0.0016):
    a, b = Vector(a), Vector(b)
    m = (a + b) / 2 + Vector((0, 0, -bow * (b - a).length))
    return tube(name, [a, a.lerp(m, 0.6), m.lerp(b, 0.3), b], r, material, radii=[1.0, 0.8, 0.55, 0.12])


def petal(name, base, tip, width, normal=(0, -1, 0), a=0.70, b=0.40, cup=0.12, bow=0.0, nu=11, nv=22, curl=0.0):
    """Rounded blade (petal, butterfly or fairy wing lobe). a / b shape the root
    and the tip: small b = broad round tip. curl bends the tip along the normal."""
    base, tip = Vector(base), Vector(tip)
    d = tip - base
    L = d.length
    d.normalize()
    n = (Vector(normal) - d * Vector(normal).dot(d)).normalized()
    s = d.cross(n)
    top = (a / (a + b)) ** a * (b / (a + b)) ** b
    vs, at = [], []
    for j in range(nv + 1):
        t = 0.5 - 0.5 * math.cos(math.pi * j / nv)
        w = width * (t ** a) * ((1 - t) ** b) / top
        c = base + d * (L * t) + s * (bow * L * math.sin(math.pi * t)) + n * (curl * L * t * t)
        for i in range(nu):
            u = 2 * i / (nu - 1) - 1
            vs.append(c + s * (u * w) + n * (cup * w * (1 - u * u)))
            at.append((t, max(abs(u), 0.0 if t < 0.9 else (t - 0.9) * 9.7)))
    fs = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv) for i in range(nu - 1)]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in vs], [], fs)
    me.polygons.foreach_set("use_smooth", [True] * len(fs))
    at = np.array(at, dtype=np.float32)
    for q, c in (("wt", 0), ("we", 1)):
        me.attributes.new(q, "FLOAT", "POINT").data.foreach_set("value", at[:, c])
    o = bpy.data.objects.new(name, me)
    geo.link(o)
    return o


def cells(ob, size, seed=3):
    """Evenly spaced feather cells on a surface: fn(p) -> (cell id, 0 middle .. 1 rim)."""
    from scipy.spatial import cKDTree
    rng = np.random.default_rng(seed)
    co, nr, tri = geo.mesh_arrays(ob)
    a = 0.5 * np.linalg.norm(np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]]), axis=1).sum()
    p, _, _ = geo.sample_surface(co, nr, tri, int(a / size ** 2 * 9), rng)
    keep, tree = [], cKDTree(p)
    dead = np.zeros(len(p), bool)
    for i in range(len(p)):
        if not dead[i]:
            keep.append(i)
            dead[tree.query_ball_point(p[i], size * 0.9)] = True
    tree = cKDTree(p[keep])

    def fn(q):
        d, i = tree.query(q)
        return i, np.clip(d / (size * 0.75), 0, 1)
    fn.n, fn.points = len(keep), p[keep]
    return fn


# --------------------------------------------------------------------------- light and glass
def halo(name, loc, r, col, strength=1.0, power=2.4, alpha=0.75):
    """Soft glow around a light: a ball whose opacity falls from the middle to
    nothing at the rim, so it looks the same from every side."""
    if name not in _m or _m[name].name not in bpy.data.materials:
        g = U.N(name)
        lw = g.add("ShaderNodeLayerWeight")
        lw.inputs["Blend"].default_value = 0.5
        k = g.math("MULTIPLY", g.math("POWER", g.math("SUBTRACT", 1.0, lw.outputs["Facing"]), power), alpha, clamp=True)
        em = g.add("ShaderNodeEmission")
        em.inputs["Color"].default_value = (*U.lin(col), 1)
        em.inputs["Strength"].default_value = strength
        tr = g.add("ShaderNodeBsdfTransparent")
        geom = g.add("ShaderNodeNewGeometry")
        k = g.math("MULTIPLY", k, g.math("SUBTRACT", 1.0, geom.outputs["Backfacing"]))
        mx = g.add("ShaderNodeMixShader")
        g.link(k, mx.inputs[0])
        g.link(tr.outputs[0], mx.inputs[1])
        g.link(em.outputs[0], mx.inputs[2])
        g.link(mx.outputs[0], g.out.inputs["Surface"])
        _m[name] = g.m
    o = geo.uv_sphere(name, r=r, seg=48, rings=32, loc=tuple(loc))
    o.data.materials.append(_m[name])
    F._camera_only(o)
    o.lightgroup = U.RIM_GROUP
    return o


def lamp(name, loc, power, col, size=0.05):
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy, ld.color, ld.shadow_soft_size = power, tuple(U.lin(col)), size
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    geo.link(o)
    o.lightgroup = U.RIM_GROUP
    return o


def film(name, root, tip, vein="#FFFFFF", glitter="#FFFFFF", alpha=0.55, rim=0.9, glow=0.18, sparkle=0.5, scale=60.0, iris=None):
    """Fairy-wing glass: translucent film with bright rim, glitter specks and an
    optional rainbow sheen. Uses the wt / we attributes (length / edge)."""
    if name in _m and _m[name].name in bpy.data.materials:
        return _m[name]
    g = U.N(name)
    t = g.add("ShaderNodeAttribute", attribute_name="wt").outputs["Fac"]
    e = g.add("ShaderNodeAttribute", attribute_name="we").outputs["Fac"]
    c = g.mix(g.ramp(t, ((0.0, 0.0), (1.0, 1.0))), root, tip)
    tc = g.add("ShaderNodeTexCoord")
    if iris:
        nz = g.add("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 3.0
        g.link(tc.outputs["Object"], nz.inputs["Vector"])
        c = g.mix(g.ramp(nz.outputs["Fac"], ((0.42, 0.0), (0.62, 0.75))), c, iris)
    vo = g.add("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = scale
    g.link(tc.outputs["Object"], vo.inputs["Vector"])
    sp = g.math("MULTIPLY", g.ramp(vo.outputs["Distance"], ((0.10, 1.0), (0.22, 0.0))), sparkle)
    edge = g.math("MULTIPLY", g.ramp(e, ((0.86, 0.0), (0.97, 1.0))), rim)
    c = g.mix(edge, c, vein)
    c = g.mix(sp, c, glitter)
    b = g.add("ShaderNodeBsdfPrincipled")
    b.inputs["Roughness"].default_value = 0.18
    b.inputs["Coat Weight"].default_value = 0.6
    g.link(c, b.inputs["Base Color"])
    g.link(c, b.inputs["Emission Color"])
    g.link(g.math("ADD", g.math("MULTIPLY", g.math("ADD", sp, edge), 0.75), glow), b.inputs["Emission Strength"])
    tl = g.add("ShaderNodeBsdfTranslucent")
    g.link(c, tl.inputs["Color"])
    m1 = g.add("ShaderNodeMixShader")
    m1.inputs[0].default_value = 0.5
    g.link(b.outputs[0], m1.inputs[1])
    g.link(tl.outputs[0], m1.inputs[2])
    tr = g.add("ShaderNodeBsdfTransparent")
    m2 = g.add("ShaderNodeMixShader")
    g.link(g.math("ADD", g.math("MAXIMUM", edge, sp), alpha, clamp=True), m2.inputs[0])
    g.link(tr.outputs[0], m2.inputs[1])
    g.link(m1.outputs[0], m2.inputs[2])
    g.link(m2.outputs[0], g.out.inputs["Surface"])
    _m[name] = g.m
    return g.m


def dust(rg, ob, n, off, material, r=(0.0022, 0.0050), keep=None):
    """Fairy dust: tiny glowing specks floating at the tips of the coat."""
    co, nr, _ = geo.mesh_arrays(ob)
    out = []
    for k in rg.rng.choice(len(co), n, replace=False):
        if nr[k][1] > 0.6 or co[k][2] < 0.12 or (keep and not keep(co[k])):
            continue
        o = geo.uv_sphere(f"{ob.name}Dust{len(out)}", r=rg.rng.uniform(*r), seg=8, rings=6, loc=tuple(co[k] + nr[k] * off))
        o.data.materials.append(material)
        o.visible_shadow = False
        out.append(o)
    return out
