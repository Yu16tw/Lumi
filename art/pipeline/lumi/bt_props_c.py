"""Builders: paths, water features, creature-themed spots and whimsical rides."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import world as W
from .bt_common import (LEAF, Body, G, MET, S, V, aurora_mat, bubble_mat, bush, cloth, face_cam, finial_star,
                        flame, floaters, gold, ground, lantern, leafy, petal_mat, plank_deck, ribbon, rock_ring, spin,
                        stone, wood, wood_dark)
from .building_types import builder, pal

TAU = math.tau
AX = Vector((1, 1, 0)).normalized()      # screen-horizontal
SIDE = Vector((1, -1, 0)).normalized()   # toward the camera
UP = Vector((0, 0, 1))


# ---------------------------------------------------------------- helpers
def axis_pivot(name, matrix):
    """Pivot whose local Z is matrix's Z: spin(..., axis=2) on the returned
    inner empty turns its children about that (tilted) axis."""
    outer = K.pivot(name + "Axis")
    outer.matrix_world = matrix
    inner = K.pivot(name)
    inner.parent = outer
    inner.matrix_parent_inverse = Matrix.Identity(4)
    inner.location = (0, 0, 0)
    return inner


def basis(x, y, z, loc):
    """4x4 from three column axes and a translation."""
    m = Matrix((Vector(x), Vector(y), Vector(z))).transposed().to_4x4()
    m.translation = Vector(loc)
    return m


CAM = basis(AX, UP, SIDE, (0, 0, 0))      # local XY plane faces the camera


def place(ob, m):
    ob.matrix_world = m @ ob.matrix_basis
    return ob


def gear(name, r, teeth, depth, mat, hole=0.0):
    """Flat gear in the XY plane, depth along +Z, soft bevels."""
    bm = bmesh.new()
    pts = []
    for i in range(teeth):
        a0 = TAU * i / teeth
        for f, rr in ((0.0, r * 0.84), (0.12, r * 0.84), (0.22, r), (0.42, r), (0.52, r * 0.84)):
            a = a0 + f * TAU / teeth
            pts.append((rr * math.cos(a), rr * math.sin(a)))
    vs = [bm.verts.new((x, y, 0)) for x, y in pts]
    f = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    me.materials.append(mat)
    K.soften(ob, bevel=min(0.01, depth * 0.3), segs=2, sub=0)
    for p in me.polygons:
        p.use_smooth = False
    hub = W.rcyl(name + "Hub", r * 0.32, depth * 1.6, depth * 0.3, (0, 0, -depth * 0.3), mat, segs=24)
    return [ob, hub]


def tufts(name, pts, bd, h=0.12, hex_="#8CC46A", blades=6, seed=1):
    """Grass tufts that sway (the living part of flat path tiles)."""
    rng = np.random.default_rng(seed)
    gm = V(hex_, 0.6)
    pivs = []
    for k, p in enumerate(pts):
        pv = K.pivot(f"{name}Piv{k}", p)
        parts = []
        for j in range(blades):
            a = TAU * j / blades + rng.uniform(-0.3, 0.3)
            hh = h * rng.uniform(0.7, 1.15)
            lean = rng.uniform(0.25, 0.5) * hh
            q = Vector(p)
            parts.append(K.smooth_tube(f"{name}{k}_{j}", [tuple(q), tuple(q + Vector((0.3 * lean * math.cos(a),
                                                                                     0.3 * lean * math.sin(a), hh * 0.6))),
                                                       tuple(q + Vector((lean * math.cos(a), lean * math.sin(a), hh)))],
                                       0.012, gm, res=2, taper=[1.0, 0.7, 0.1]))
        K.parent(parts, pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=7, axis=0, offset_step=0.29))
    bd.anims.append(K.sway(pivs, deg=4, axis=1, offset_step=0.41))
    return pivs


def tile_base(spec, seed, top_hex="#B9DC8A", flowers=True):
    objs, z0 = K.plinth(1, seed=seed, flowers=flowers, top_hex=top_hex)
    return z0


def rise(pivs, height, z0, wobble=0.03, spin_turns=0.0):
    """Pivots float upward in a loop, fading by scale (notes, bubbles, stars)."""
    base = [p.location.copy() for p in pivs]
    offs = [(i / len(pivs)) for i in range(len(pivs))]

    def anim(ph):
        for pv, b, o in zip(pivs, base, offs):
            t = (ph + o) % 1.0
            s = math.sin(math.pi * t) ** 0.7
            pv.location = (b.x + wobble * math.sin(TAU * (t + o)), b.y + wobble * 0.6 * math.cos(TAU * (t + o)),
                           z0 + height * t)
            pv.scale = (max(1e-3, s),) * 3
            if spin_turns:
                pv.rotation_euler = (0, 0, TAU * spin_turns * t)
    return anim


def note(name, loc, mat):
    """Music note: tilted head, stem and flag; returns its pivot."""
    pv = K.pivot(name, loc)
    x, y, z = loc
    head = geo.uv_sphere(name + "Head", r=0.028, seg=16, rings=8, loc=(x, y, z), scale=(1.25, 0.6, 0.85))
    head.data.materials.append(mat)
    stem_top = Vector((x, y, z)) + AX * 0.024 + Vector((0, 0, 0.1))
    stem = K.tube(name + "Stem", [tuple(Vector((x, y, z)) + AX * 0.025), tuple(stem_top)], 0.006, mat, res=1)
    flag = K.smooth_tube(name + "Flag", [tuple(stem_top), tuple(stem_top + AX * 0.04 + Vector((0, 0, -0.03))),
                                         tuple(stem_top + AX * 0.035 + Vector((0, 0, -0.06)))], 0.006, mat, res=1)
    K.parent([head, stem, flag], pv)
    return pv


def flow_flat(name, hex_="#C9EEF8", bands=8.0, alpha=0.7):
    """Flowing-water material whose bands slide along local Y (flat streams)."""
    m = K.flowing(name, hex_, bands=bands, alpha=alpha)
    m.node_tree.nodes[m["wave"]].bands_direction = "Y"
    return m


def strip(name, pts, width, mat, lift=0.0):
    """Flat ribbon mesh along a horizontal polyline (streams, sashes)."""
    verts, faces = [], []
    P = [Vector(p) for p in pts]
    for i, p in enumerate(P):
        d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)])
        d.z = 0
        d.normalize()
        nrm = Vector((-d.y, d.x, 0))
        verts += [tuple(p + nrm * width / 2 + Vector((0, 0, lift))), tuple(p - nrm * width / 2 + Vector((0, 0, lift)))]
    for i in range(len(P) - 1):
        a = 2 * i
        faces.append((a, a + 2, a + 3, a + 1))
    return W.mesh_from(name, verts, faces, mat)


def _obj(name):
    return bpy.data.objects[name]


ROT_SIDE = Matrix.Rotation(math.radians(-135), 4, "Z")   # local +Y -> SIDE, local +X -> -AX


def stream(name, local_pts, width, mat, lift=0.0):
    """Flat stream built along local Y, turned so it runs toward the camera
    (flow_flat bands then slide along the water)."""
    ob = strip(name, local_pts, width, mat, lift)
    ob.rotation_euler = (0, 0, math.radians(-135))
    return ob


def slab(name, x, y, z, loc, size, mat, bevel=0.012):
    """Box with its axes on (x, y, z), transform baked so modifiers and
    scatter see true sizes."""
    ob = K.box(name, (1, 1, 1), (0, 0, 0), mat, bevel=0.0, sub=0)
    ob.matrix_world = basis(x, y, z, loc) @ Matrix.Diagonal((*size, 1))
    geo.apply_transform(ob)
    return K.soften(ob, bevel=bevel, segs=2, sub=0)


# ============================================================ paths (1x1, walkable)
@builder("path_tile")
def path_tile(spec, bd, rng):
    kind = spec.get("params", {}).get("kind", "stones")
    wall, trim, roof, accent, glow_hex = pal(spec)
    corners = [(0.36, 0.36), (-0.36, -0.36), (0.34, -0.3), (-0.3, 0.34)]
    if kind == "stones":
        z0 = tile_base(spec, 401)
        sm = [stone(h) for h in ("#F2E8DA", "#ECE2F2", "#F6EBDD")]
        for k, u in enumerate((-0.33, -0.1, 0.13, 0.35)):
            p = SIDE * u + AX * (0.06 * math.sin(k * 2.1))
            r = 0.13 + 0.02 * (k % 2)
            st = W.rcyl(f"Stone{k}", r, 0.06, 0.025, (p.x, p.y, z0 - 0.02), sm[k % 3], bulge=0.01, segs=40)
            st.scale = (1.0, 0.82, 1.0)
            st.rotation_euler = (0, 0, rng.uniform(0, TAU))
            K.scatter(st, "moss", density=60, seed=402 + k, min_nz=0.4, noise_lo=0.62, scale=(0.4, 0.7))
        tufts("Tuft", [(x, y, z0) for x, y in corners], bd, seed=403)
    elif kind == "cobble":
        z0 = tile_base(spec, 411, flowers=False)
        cols = ["#E9E0F4", "#F1E8DC", "#E2DAEE", "#F4EDE4"]
        mats = [stone(h) for h in cols]
        k = 0
        for i in range(7):
            for j in range(7):
                x, y = -0.36 + 0.12 * i + 0.03 * (j % 2), -0.36 + 0.12 * j
                if rng.random() < 0.08 or abs(x) > 0.4 or abs(y) > 0.4:
                    continue
                r = rng.uniform(0.045, 0.055)
                K.blob(f"Cob{k}", [((x, y, z0), r, (1.1, 1.0, 0.5))], mats[int(rng.integers(0, 4))], res=0.01,
                       smooth=2)
                k += 1
        tufts("Tuft", [(0.4, 0.05, z0), (-0.05, -0.4, z0), (-0.4, 0.3, z0)], bd, h=0.1, seed=413)
    elif kind == "petal":
        z0 = tile_base(spec, 421)
        pm = [petal_mat(h) for h in ("#FBC4D8", "#FFE3EC", "#F7B2CB")]
        for k in range(46):
            u = rng.uniform(-0.42, 0.42)
            w = rng.normal(0, 0.11)
            p = SIDE * u + AX * w
            pt = geo.uv_sphere(f"Petal{k}", r=0.022, seg=10, rings=5, loc=(p.x, p.y, z0 + 0.006),
                               scale=(1.0, 0.65, 0.18))
            pt.rotation_euler = (0, 0, rng.uniform(0, TAU))
            pt.data.materials.append(pm[k % 3])
        obs, anim = floaters("Falling", (0, 0, z0 + 0.95), 0.32, -0.95, pm[0], k=7, r=0.022, seed=422, squash=0.25)
        bd.anims.append(anim)
        tufts("Tuft", [(0.38, 0.36, z0), (-0.36, -0.38, z0)], bd, seed=423)
    elif kind == "planks":
        z0 = tile_base(spec, 431, flowers=False)
        for sx in (-1, 1):
            for sy in (-1, 1):
                K.box(f"Post{sx}{sy}", (0.05, 0.05, 0.1), (0.38 * sx, 0.38 * sy, z0 + 0.03), wood_dark(), bevel=0.012)
        planks = plank_deck("Plank", -0.4, 0.4, -0.4, 0.4, z0 + 0.06, wood(), along="x", w=0.1, gap=0.012, rng=rng)
        for k, pl in enumerate(planks):
            for sx in (-1, 1):
                nl = geo.uv_sphere(f"Nail{k}{sx}", r=0.008, seg=8, rings=4,
                                   loc=(0.33 * sx, -0.4 + (k + 0.5) * 0.112, z0 + 0.085))
                nl.data.materials.append(MET("#B9A6C9", 0.4))
        K.scatter(planks[0], "moss", density=120, seed=432, min_nz=0.5, noise_lo=0.55, scale=(0.4, 0.7))
        tufts("Tuft", [(0.44, -0.1, z0), (-0.1, -0.44, z0), (-0.44, 0.44, z0)], bd, seed=433)
    elif kind == "star":
        z0 = ground(spec, seed=441)
        items, stars = [], []
        for k, (x, y, r) in enumerate(((0.0, 0.0, 0.11), (0.24, -0.22, 0.06), (-0.22, 0.24, 0.06),
                                       (0.26, 0.22, 0.045), (-0.25, -0.23, 0.045))):
            m = G(("#FFF0B0", "#FFE2F0", "#DDEBFF")[k % 3], 3.0, base="#FFF6DA", tag=f"Inlay{k % 3}")
            st = K.star_mesh(f"Inlay{k}", r, m, points=5, inner=0.48, depth=0.12)
            st.location = (x, y, z0 + 0.005)
            st.rotation_euler = (0, 0, math.radians(45))
            stars.append(st)
            items.append((st, m))
            ring = W.torus(f"InlayRing{k}", r * 1.25, 0.006, gold(), segs=40)
            ring.location = (x, y, z0 + 0.005)
        K.mark_emit(stars)
        uniq = {}
        for o, m in items:
            uniq.setdefault(m.name, (o, m))
        bd.anims.append(K.twinkle(list(uniq.values()), 3.0, amp=0.5))
        obs, anim = K.motes("TileMote", (0, 0, z0), 0.3, 0.4, k=5, r=0.01, hex_="#FFF1C4", strength=4.0)
        bd.anims.append(anim)
    elif kind == "steps":
        z0 = tile_base(spec, 451)
        sm = stone("#EEE8DC")
        for k in range(3):
            u = -0.25 + 0.25 * k
            p = SIDE * (-u)
            st = K.box(f"Step{k}", (0.62, 0.24, 0.05 + 0.04 * k), (p.x, p.y, z0 + 0.01 + 0.02 * k), sm, bevel=0.02,
                       rot=(0, 0, 45))
            K.scatter(st, "moss", density=160, seed=452 + k, min_nz=0.3, noise_lo=0.45, scale=(0.5, 0.85))
        tufts("Tuft", [(0.4, 0.38, z0), (-0.4, -0.38, z0), (0.36, -0.42, z0)], bd, seed=453)
        for i, p in enumerate(((0.4, 0.12, z0), (-0.12, -0.42, z0))):
            bush(f"Bush{i}", p, r=0.06, seed=455 + i)
    else:  # crystal
        z0 = ground(spec, seed=461)
        cm = G("#BFE6FF", 2.6, base="#E6F6FF", tag="PathCrys")
        cm2 = G("#E0D0FF", 2.6, base="#F0E8FF", tag="PathCrys2")
        crys = []
        for c, (x, y) in enumerate(((0.36, 0.3), (-0.34, -0.36), (0.33, -0.36), (-0.36, 0.3))):
            for j in range(3):
                a = TAU * j / 3 + c
                h = (0.16, 0.11, 0.09)[j]
                cl = W.lathe(f"Crys{c}{j}", [(0, 0), (0.024, 0.01), (0.024, h * 0.7), (0, h)], 6,
                             cm if (c + j) % 2 else cm2, (x + 0.03 * math.cos(a) * (j > 0), y + 0.03 * math.sin(a) * (j > 0),
                                                          z0 - 0.01))
                cl.rotation_euler = (0.3 * math.sin(a) * (j > 0), -0.3 * math.cos(a) * (j > 0), a)
                for p in cl.data.polygons:
                    p.use_smooth = False
                crys.append(cl)
        K.mark_emit(crys)
        bd.anims.append(K.breathe([cm], 2.6, amp=0.35))
        bd.anims.append(K.breathe([cm2], 2.6, amp=0.35, offset=math.pi))
        obs, anim = K.motes("CrysMote", (0, 0, z0), 0.35, 0.35, k=5, r=0.009, hex_="#DDF2FF", strength=4.0)
        bd.anims.append(anim)


@builder("bridge")
def cloud_bridge(spec, bd, rng):
    z0 = ground(spec, seed=471)
    # a little stream runs under the arch (toward the camera)
    fl = flow_flat("BBridgeFlow", "#BFE8F6", bands=7.0, alpha=0.78)
    stream("StreamBed", [(0, u, z0 + 0.004) for u in np.linspace(-0.95, 0.95, 12)], 0.5, S("#CFE6EE", 0.4))
    stream("Stream", [(0, u, z0 + 0.014) for u in np.linspace(-0.95, 0.95, 24)], 0.44, fl)
    bd.anims.append(lambda ph: K.set_wave_phase(fl, ph))
    for k, u in enumerate((-0.7, -0.35, 0.45, 0.75)):
        for sgn in (-1, 1):
            p = SIDE * u + AX * (0.27 * sgn)
            K.blob(f"Bank{k}{sgn}", [((p.x, p.y, z0), 0.06, (1.3, 1.0, 0.6))], stone("#E8E0EE"), res=0.012, smooth=2)
    # arched deck along AX
    span, rise_h = 0.82, 0.26
    deck_m = wood()
    planks = []
    for k in range(15):
        u = -span + 2 * span * k / 14
        z = z0 + 0.06 + rise_h * (1 - (u / span) ** 2)
        slope = -2 * rise_h * u / span ** 2
        p = AX * u
        pl = K.box(f"Deck{k}", (0.1, 0.5, 0.035), (0, 0, 0), deck_m, bevel=0.01)
        pl.matrix_world = Matrix.Translation((p.x, p.y, z)) @ Matrix.Rotation(math.radians(45), 4, "Z") @ \
            Matrix.Rotation(-math.atan(slope), 4, "Y")
        planks.append(pl)
    # cloud balustrades that drift and breathe
    clouds = []
    for sgn in (-1, 1):
        balls = []
        for k in range(9):
            u = -span * 0.92 + 2 * span * 0.92 * k / 8
            z = z0 + 0.18 + rise_h * (1 - (u / span) ** 2)
            p = AX * u + SIDE * (0.25 * sgn)
            balls.append(((p.x, p.y, z), 0.075 + 0.02 * (k % 2)))
        cl = K.blob(f"CloudRail{sgn}", balls, V("#FFFFFF", 0.9), res=0.016, smooth=4)
        clouds.append(cl)
        for e in (-1, 1):
            p = AX * (span * 0.98 * e) + SIDE * (0.25 * sgn)
            K.blob(f"RailEnd{sgn}{e}", [((p.x, p.y, z0 + 0.16), 0.11), ((p.x, p.y, z0 + 0.28), 0.08)],
                   V("#FFFFFF", 0.9), res=0.016, smooth=4)

    def drift(ph):
        for i, cl in enumerate(clouds):
            s = 1 + 0.025 * math.sin(TAU * ph + i * math.pi)
            cl.scale = (s, s, 1 + 0.04 * math.sin(TAU * ph + i * math.pi))
    bd.anims.append(drift)
    for i, (x, y) in enumerate(((0.75, 0.45), (-0.45, -0.75), (-0.8, 0.6))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=475 + i)


@builder("signpost")
def signpost(spec, bd, rng):
    z0 = ground(spec, seed=481)
    K.smooth_tube("Post", [(0, 0, z0 - 0.02), (0.01, 0, z0 + 0.6), (0, 0.01, z0 + 1.0)], 0.032, wood(),
                  taper=[1.3, 1.0, 0.9])
    cols = ["#F4B6C8", "#A6D8C2", "#9DB7EA", "#F8E4A8"]
    pivs = []
    for k, (deg, z) in enumerate(((-45, 0.86), (40, 0.7), (-140, 0.56), (140, 0.42))):
        a = math.radians(deg)
        d = Vector((math.cos(a), math.sin(a), 0))
        pv = K.pivot(f"SignPiv{k}", (0, 0, z0 + z))
        L = 0.36
        # arrow board: box + point, painted
        bm = S(cols[k], 0.6)
        board = K.box(f"Board{k}", (L, 0.03, 0.09), (0, 0, 0), bm, bevel=0.012)
        tip = K.box(f"Tip{k}", (0.07, 0.03, 0.07), (0, 0, 0), bm, bevel=0.012)
        m = Matrix.Translation((0, 0, z0 + z)) @ Matrix.Rotation(a, 4, "Z")
        board.matrix_world = m @ Matrix.Translation((L / 2 + 0.02, 0, 0))
        tip.matrix_world = m @ Matrix.Translation((L + 0.02, 0, 0)) @ Matrix.Rotation(math.radians(45), 4, "Y")
        dots = []
        for j in range(3):
            dt = geo.uv_sphere(f"Dot{k}{j}", r=0.012, seg=8, rings=4)
            dt.data.materials.append(S("#FFFFFF", 0.6))
            dt.matrix_world = m @ Matrix.Translation((0.1 + 0.08 * j, -0.018, 0))
            dt.scale = (1, 0.4, 1)
            dots.append(dt)
        K.parent([board, tip] + dots, pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=2.5, axis=2, offset_step=0.23))
    cloud = K.blob("TopCloud", [((0, 0, z0 + 1.05), 0.09), ((0.08, 0.02, z0 + 1.02), 0.07), ((-0.07, -0.02, z0 + 1.02),
                                                                                           0.065)],
                   V("#FFFFFF", 0.9), res=0.012, smooth=4)
    bd.anims.append(K.bob([cloud], amp=0.015))
    tufts("Tuft", [(0.06, -0.08, z0), (-0.3, 0.3, z0)], bd, seed=483)
    bush("Bush0", (0.3, -0.25, z0 + 0.03), r=0.07, seed=484)


@builder("garden_gate")
def garden_gate(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=491)
    pm = S("#FFF8F1", 0.62)
    posts = []
    for sgn in (-1, 1):
        p = AX * (0.3 * sgn)
        ob = K.box(f"GatePost{sgn}", (0.08, 0.08, 0.62), (p.x, p.y, z0 + 0.31), pm, bevel=0.02, rot=(0, 0, 45))
        cap = geo.uv_sphere(f"PostCap{sgn}", r=0.05, seg=16, rings=8, loc=(p.x, p.y, z0 + 0.66))
        cap.data.materials.append(S(trim, 0.55))
        K.scatter(ob, "leaves", density=420, seed=492 + sgn, min_nz=-0.5, max_nz=0.6, noise_lo=0.4, scale=(0.8, 1.1))
        posts.append(p)
        # picket fence runs out to the plot edge
        for k in range(3):
            q = AX * (sgn * (0.38 + 0.045 * k))
            K.box(f"Picket{sgn}{k}", (0.035, 0.025, 0.32), (q.x, q.y, z0 + 0.16), pm, bevel=0.01, rot=(0, 0, 45))
        rail = [tuple(AX * (0.33 * sgn) + Vector((0, 0, z0 + z))) for z in (0.1, 0.24)]
        for j, r in enumerate(rail):
            K.tube(f"FenceRail{sgn}{j}", [r, tuple(Vector(r) + AX * (0.13 * sgn))], 0.01, pm, res=2)
    # two swinging half gates hinged on the posts, ajar
    pivs = []
    for sgn in (-1, 1):
        hinge = AX * (0.26 * sgn)
        pv = K.pivot(f"GatePiv{sgn}", (hinge.x, hinge.y, z0))
        parts = []
        for k in range(4):
            q = AX * (sgn * (0.25 - 0.06 * k))
            h = 0.36 + 0.04 * math.sin(math.pi * (k + 0.5) / 4)
            parts.append(K.box(f"GatePicket{sgn}{k}", (0.035, 0.022, h), (q.x, q.y, z0 + 0.06 + h / 2), S(trim, 0.6),
                               bevel=0.01, rot=(0, 0, 45)))
        for z in (0.14, 0.34):
            a, b = AX * (0.26 * sgn), AX * (0.05 * sgn)
            parts.append(K.tube(f"GateRail{sgn}{z}", [(a.x, a.y, z0 + z), (b.x, b.y, z0 + z)], 0.01, S(trim, 0.6),
                                res=2))
        K.parent(parts, pv)
        pv.rotation_euler = (0, 0, math.radians(-38 * sgn))
        pivs.append(pv)
    base = [tuple(p.rotation_euler) for p in pivs]

    def swing(ph):
        for i, (pv, b) in enumerate(zip(pivs, base)):
            s = 1 if i else -1
            pv.rotation_euler = (b[0], b[1], b[2] + math.radians(10) * s * math.sin(TAU * ph))
    bd.anims.append(swing)
    # flower arch over the gate
    pts = [tuple(AX * (0.3 * math.cos(a)) + Vector((0, 0, z0 + 0.66 + 0.22 * math.sin(a)))) for a in
           np.linspace(0, math.pi, 16)]
    K.smooth_tube("ArchBar", pts, 0.02, pm)
    arch = leafy("ArchLeaves", [(p, 0.05) for p in pts[::2]], hex_="#9CCF6A", flowers=70, seed=495)
    apv = K.pivot("ArchPiv", (0, 0, z0 + 0.66))
    K.parent([arch], apv)
    bd.anims.append(K.sway([apv], deg=1.2, axis=0))
    tufts("Tuft", [(0.35, -0.38, z0), (-0.38, 0.35, z0)], bd, seed=497)


# ============================================================ water
def _pond_outline(n, rx, ry, seed, k=48):
    rng = np.random.default_rng(seed)
    ph = rng.uniform(0, TAU, 3)
    pts = []
    for i in range(k):
        a = TAU * i / k
        r = 1 + 0.06 * math.sin(2 * a + ph[0]) + 0.04 * math.sin(3 * a + ph[1]) + 0.03 * math.sin(5 * a + ph[2])
        pts.append((rx * r * math.cos(a), ry * r * math.sin(a)))
    return pts


def _disc(name, outline, z, mat, c=(0, 0)):
    verts = [(c[0], c[1], z)] + [(c[0] + x, c[1] + y, z) for x, y in outline]
    faces = [(0, i + 1, (i + 1) % len(outline) + 1) for i in range(len(outline))]
    ob = W.mesh_from(name, verts, faces, mat)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.02
    return ob


@builder("pond")
def pond(spec, bd, rng):
    kind = spec.get("params", {}).get("kind", "lily")
    z0 = ground(spec, seed=501)
    c = (0.02, 0.02)
    out = _pond_outline(2, 0.66, 0.58, seed=502)
    _disc("PondBed", [(x * 1.04, y * 1.04) for x, y in out], z0 + 0.002, S("#B9D7E2", 0.6), c)
    hexw = "#A8DCEB" if kind == "lily" else "#C9C2F0"
    wm = K.water(f"BPond{kind}", hexw, rings=8.0, strength=0.22)
    _disc("PondWater", out, z0 + 0.02, wm, c)
    bd.anims.append(lambda ph: K.set_wave_phase(wm, ph))
    # rock rim along the outline
    balls = []
    for i, (x, y) in enumerate(out[::3]):
        rr = 0.07 + 0.03 * ((i * 7) % 3) / 2
        balls.append(((c[0] + x * 1.06, c[1] + y * 1.06, z0 + 0.02), rr, (1.3, 1.0, 0.7)))
    rim = K.blob("PondRim", balls, stone("#E6DEEC"), res=0.014, smooth=3)
    K.scatter(rim, "moss", density=200, seed=503, min_nz=0.3, noise_lo=0.5, scale=(0.5, 0.85))
    if kind == "lily":
        pads, pmats = [], []
        lm = V("#8FCB78", 0.55)
        for k, (x, y, r) in enumerate(((0.25, -0.15, 0.12), (-0.2, 0.2, 0.1), (0.05, 0.3, 0.08), (-0.3, -0.18, 0.09),
                                       (0.32, 0.22, 0.07))):
            prof = [(0, 0), (r, 0), (r, 0.012), (0, 0.012)]
            pad = W.lathe(f"Pad{k}", prof, 40, lm, (c[0] + x, c[1] + y, z0 + 0.032))
            # notch: delete a wedge by scaling (cheap): a slim dark wedge on top
            pad.rotation_euler = (0, 0, rng.uniform(0, TAU))
            pads.append(pad)
        bd.anims.append(K.bob(pads, amp=0.006, offset_step=0.31))
        bloom_items = []
        for k, (x, y) in enumerate(((0.25, -0.15), (-0.2, 0.2), (0.32, 0.22))):
            m = G(("#FFC2DA", "#FFE0EC", "#F9B0CC")[k], 1.6, base="#FFE6F0", tag=f"Lotus{k}")
            petals = []
            for j in range(8):
                a = TAU * j / 8
                pt = geo.uv_sphere(f"Lotus{k}_{j}", r=0.035, seg=12, rings=6,
                                   loc=(c[0] + x + 0.03 * math.cos(a), c[1] + y + 0.03 * math.sin(a), z0 + 0.06),
                                   scale=(1.4, 0.6, 0.9))
                pt.rotation_euler = (0, -0.6, a)
                pt.data.materials.append(m)
                petals.append(pt)
            core = geo.uv_sphere(f"LotusCore{k}", r=0.02, seg=10, rings=6, loc=(c[0] + x, c[1] + y, z0 + 0.07))
            core.data.materials.append(G("#FFE9A0", 3.0, tag="LotusCore"))
            K.mark_emit(petals + [core])
            bloom_items.append((core, m))
        bd.anims.append(K.twinkle(bloom_items, 1.6, amp=0.4))
        # cattails swaying at the back edge
        pivs = []
        for k, (x, y) in enumerate(((-0.6, 0.45), (-0.5, 0.58), (0.55, 0.62), (-0.68, 0.25))):
            pv = K.pivot(f"ReedPiv{k}", (x, y, z0))
            h = 0.5 + 0.08 * (k % 2)
            stem = K.tube(f"Reed{k}", [(x, y, z0), (x + 0.02, y, z0 + h)], 0.008, V("#7DB563", 0.5), res=1)
            head = W.rcyl(f"ReedHead{k}", 0.022, 0.12, 0.018, (x + 0.02, y, z0 + h - 0.14), S("#A98068", 0.9), segs=16)
            K.parent([stem, head], pv)
            pivs.append(pv)
        bd.anims.append(K.sway(pivs, deg=4, axis=0, offset_step=0.3))
    else:
        # low mist clouds drifting over the water (a loop around the pond)
        mist = []
        for k in range(5):
            cl = K.blob(f"Mist{k}", [((0, 0, 0), 0.09), ((0.08, 0.02, 0.0), 0.07), ((-0.07, -0.03, 0.01), 0.06)],
                        V("#FFFFFF", 0.95), res=0.014, smooth=4)
            mist.append(cl)

        def drift(ph):
            for k, cl in enumerate(mist):
                a = TAU * (ph + k / 5)
                cl.location = (c[0] + 0.42 * math.cos(a), c[1] + 0.36 * math.sin(a), z0 + 0.1 + 0.03 * math.sin(2 * a))
                s = 0.8 + 0.2 * math.sin(a * 2 + k)
                cl.scale = (s, s, s * 0.8)
        bd.anims.append(drift)
        # cloud stepping stones + a little moon-white stone lantern
        for k, (x, y) in enumerate(((0.15, -0.1), (-0.15, 0.12))):
            K.blob(f"CloudStone{k}", [((x, y, z0 + 0.03), 0.08, (1.3, 1.0, 0.5))], V("#F4F0FF", 0.85), res=0.012,
                   smooth=3)
        for i, (x, y) in enumerate(((0.75, -0.62), (-0.7, 0.72))):
            bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=505 + i)
    for i, (x, y) in enumerate(((0.8, 0.7), (-0.82, -0.6))):
        bush(f"EdgeBush{i}", (x, y, z0 + 0.04), r=0.09, seed=507 + i)


@builder("waterfall")
def waterfall(spec, bd, rng):
    z0 = ground(spec, seed=511)
    # rocky cliff at the back corner
    rk = stone("#E2DAEA")
    cliff = K.blob("Cliff", [((-0.45, 0.45, z0 + 0.3), 0.42, (1.2, 1.0, 1.0)), ((-0.1, 0.6, z0 + 0.45), 0.34),
                             ((-0.65, 0.05, z0 + 0.35), 0.32), ((-0.4, 0.4, z0 + 0.78), 0.3),
                             ((-0.3, 0.4, z0 + 0.2), 0.26), ((-0.7, 0.55, z0 + 0.15), 0.3)], rk, res=0.03, smooth=4)
    K.scatter(cliff, "moss", density=420, seed=512, min_nz=0.25, noise_lo=0.42, scale=(0.6, 1.0))
    K.scatter(cliff, "flowers", density=60, seed=513, min_nz=0.6, noise_lo=0.5, scale=(0.6, 0.9))
    # pool in front
    pc = (0.25, -0.2)
    out = _pond_outline(2, 0.52, 0.44, seed=514)
    wm = K.water("BFallPool", "#A8DCEB", rings=9.0, strength=0.22)
    _disc("PoolBed", [(x * 1.05, y * 1.05) for x, y in out], z0 + 0.002, S("#B9D7E2", 0.6), pc)
    _disc("Pool", out, z0 + 0.02, wm, pc)
    rim = K.blob("PoolRim", [((pc[0] + x * 1.07, pc[1] + y * 1.07, z0 + 0.02), 0.07, (1.3, 1.0, 0.7)) for x, y in out[::3]
                             if not (x < -0.2 and y > 0.1)], rk, res=0.014, smooth=3)
    K.scatter(rim, "moss", density=160, seed=515, min_nz=0.3, noise_lo=0.5, scale=(0.5, 0.85))
    # the falling sheet: a curved strip from the cliff lip into the pool
    fl = K.flowing("BFall", "#D2F2FA", bands=12.0, alpha=0.8)
    verts, faces = [], []
    nu, nv = 8, 16
    top = Vector((-0.25, 0.3, z0 + 0.85))
    for j in range(nv + 1):
        t = j / nv
        for i in range(nu + 1):
            u = (i / nu - 0.5) * (0.3 + 0.12 * t)
            p = top + AX * u + SIDE * (0.2 * t + 0.2 * t * t) + Vector((0, 0, -0.84 * t ** 1.3))
            verts.append(tuple(p))
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            faces.append((a, a + 1, a + nu + 2, a + nu + 1))
    W.mesh_from("Fall", verts, faces, fl)
    K.smooth_tube("FallLip", [tuple(top + AX * -0.18 + Vector((0, 0, 0.02))), tuple(top + Vector((0, 0, 0.04))),
                              tuple(top + AX * 0.18 + Vector((0, 0, 0.02)))], 0.03, rk)
    bd.anims.append(lambda ph: (K.set_wave_phase(fl, 2 * ph), K.set_wave_phase(wm, ph)))
    base = top + SIDE * 0.4
    puffs, anim = K.smoke_puffs("Mist", (base.x, base.y, z0 + 0.03), k=5, height=0.35, r=0.07, drift=(0.08, -0.06),
                                mat=V("#FFFFFF", 0.95))
    bd.anims.append(anim)
    # ferns swaying beside the fall
    pivs = []
    for k, (x, y) in enumerate(((0.2, 0.45), (-0.62, -0.35), (0.62, 0.2))):
        pv = K.pivot(f"FernPiv{k}", (x, y, z0))
        fronds = []
        for j in range(6):
            a = TAU * j / 6 + k
            fronds.append(K.smooth_tube(f"Fern{k}{j}", [(x, y, z0), (x + 0.1 * math.cos(a), y + 0.1 * math.sin(a), z0 + 0.18),
                                                        (x + 0.2 * math.cos(a), y + 0.2 * math.sin(a), z0 + 0.12)], 0.02,
                                        V("#86C062", 0.55), res=2, taper=[0.5, 1.0, 0.2]))
        K.parent(fronds, pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=4, axis=0, offset_step=0.3))
    bush("Bush0", (0.78, -0.75, z0 + 0.04), r=0.1, seed=517)


@builder("basin")
def basin(spec, bd, rng):
    kind = spec.get("params", {}).get("kind", "dew")
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=521)
    sm = stone("#F1EAF6" if kind == "dew" else "#FBE9EF")
    W.lathe("Pedestal", [(0, 0), (0.2, 0), (0.2, 0.04), (0.1, 0.1), (0.07, 0.3), (0.1, 0.34), (0, 0.34)], 40, sm,
            (0, 0, z0))
    zb = z0 + 0.34
    prof = [(0, 0), (0.12, 0)] + [(0.12 + 0.18 * math.sin(a), 0.12 * (1 - math.cos(a))) for a in np.linspace(0.2, 1.5, 8)] + \
        [(0.3, 0.13), (0.28, 0.14), (0.26, 0.1), (0, 0.08)]
    W.lathe("Bowl", prof, 56, sm, (0, 0, zb))
    trim_r = W.torus("BowlTrim", 0.295, 0.012, gold(), segs=56)
    trim_r.location = (0, 0, zb + 0.13)
    wm = K.water(f"BBasin{kind}", "#B8E4F2" if kind == "dew" else "#F8C8DA", rings=10.0, strength=0.25)
    W.rcyl("BasinWater", 0.26, 0.02, 0.008, (0, 0, zb + 0.1), wm, segs=56)
    bd.anims.append(lambda ph: K.set_wave_phase(wm, ph))
    if kind == "dew":
        glass = K.frosted_glass("BDew", "#EAF8FF", rough=0.05, milk=0.04)
        for k in range(5):
            a = TAU * k / 5 + 0.3
            d = W.lathe(f"Dew{k}", [(0, 0), (0.03, 0.02), (0.022, 0.05), (0, 0.075)], 20, glass,
                        (0.295 * math.cos(a), 0.295 * math.sin(a), zb + 0.13))
        items, stars = [], []
        for k in range(4):
            m = G(("#CFE7FF", "#FFF1B8")[k % 2], 3.4, tag=f"Dew{k % 2}")
            st = K.star_mesh(f"DewStar{k}", 0.03, m, points=5, inner=0.5, depth=0.35)
            a = TAU * k / 4
            st.location = (0.14 * math.cos(a), 0.14 * math.sin(a), zb + 0.13)
            st.rotation_euler = (0, 0, a)
            stars.append(st)
            items.append((st, m))
        K.mark_emit(stars)
        bd.anims.append(K.twinkle(items[:2], 3.4, amp=0.5))
        bd.anims.append(K.bob(stars, amp=0.01, offset_step=0.25))
        leaf = K.blob("FloatLeaf", [((0.05, -0.08, zb + 0.115), 0.05, (1.6, 0.8, 0.15))], V("#9CCF6A", 0.55),
                      res=0.008, smooth=2)
        bd.anims.append(K.bob([leaf], amp=0.004))
    else:
        pearl_m = G("#FFC6DC", 2.6, base="#FFE6EF", tag="Pearl")
        pearl = geo.uv_sphere("Pearl", r=0.05, seg=24, rings=12, loc=(0, 0, zb + 0.12))
        pearl.data.materials.append(pearl_m)
        shell = W.lathe("PearlShell", [(0, 0), (0.09, 0.01), (0.1, 0.03), (0, 0.02)], 24, S("#FFF1F6", 0.5),
                        (0, 0, zb + 0.08))
        K.mark_emit(pearl)
        bd.anims.append(K.breathe([pearl_m], 2.6, amp=0.3))
        obs, anim = floaters("Bubble", (0, 0, zb + 0.12), 0.18, 0.7, bubble_mat(), k=7, r=0.035, seed=523)
        bd.anims.append(anim)
    tufts("Tuft", [(0.36, -0.34, z0), (-0.36, 0.34, z0)], bd, seed=525)


@builder("water_wheel")
def water_wheel(spec, bd, rng):
    from . import bt_house as H
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=531)
    s2 = dict(spec, params={"body": "square", "roof": "gable", "accents": ["windows", "door", "chimney"]})
    wall_m = S(wall, 0.66, sss=0.06)
    s2["_wall"], s2["_anims"] = wall_m, bd.anims
    body = H.make_body("square", 2, z0, wall_m, rng)
    trim_m = S(trim, 0.6)
    roof_m = S(H.P.mix_hex(roof, trim, 0.55), 0.62)
    top = H.make_roof("gable", body, roof_m, trim_m, accent, s2, rng)
    H.accents(s2, bd, body, rng, {"trim": trim_m, "frame": S(trim, 0.55)}, top, z0)
    glass = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([glass], 2.4, amp=0.25))
    # wheel on the +x wall, axle along x, 8 paddles: 1/8 turn per loop
    ax_c = Vector((body.c.x + body.hx + 0.14, body.c.y - 0.05, z0 + 0.36))
    m = basis((0, 1, 0), (0, 0, 1), (1, 0, 0), ax_c)
    pv = axis_pivot("WheelPiv", m)
    wm = wood()
    parts = []
    for side in (-1, 1):
        rim = W.torus(f"WheelRim{side}", 0.34, 0.018, wm, segs=56)
        rim.matrix_world = m @ Matrix.Translation((0, 0, 0.06 * side))
        parts.append(rim)
        for k in range(8):
            a = TAU * k / 8
            sp = K.tube(f"Spoke{side}{k}", [tuple(m @ Vector((0, 0, 0.06 * side))),
                                            tuple(m @ Vector((0.33 * math.cos(a), 0.33 * math.sin(a), 0.06 * side)))],
                        0.012, wm, res=2)
            parts.append(sp)
    for k in range(8):
        a = TAU * (k + 0.5) / 8
        pad = K.box(f"Paddle{k}", (0.12, 0.03, 0.16), (0, 0, 0), wood_dark(), bevel=0.01)
        pad.matrix_world = m @ Matrix.Translation((0.36 * math.cos(a), 0.36 * math.sin(a), 0)) @ \
            Matrix.Rotation(a, 4, "Z")
        parts.append(pad)
    hub = W.rcyl("Hub", 0.06, 0.22, 0.02, (0, 0, 0), gold(), segs=24)
    hub.matrix_world = m @ Matrix.Translation((0, 0, -0.11))
    parts.append(hub)
    K.parent(parts, pv)
    bd.anims.append(spin([pv], turns=1 / 8, axis=2))
    # flume pouring onto the wheel top, and the outflow stream toward the camera
    fl = K.flowing("BWheelFlow", "#CBEFF8", bands=10.0, alpha=0.7)
    K.box("Flume", (0.12, 0.8, 0.04), (ax_c.x, ax_c.y + 0.42, z0 + 0.86), wood_dark(), bevel=0.01)
    for sgn in (-1, 1):
        K.box(f"FlumeSide{sgn}", (0.02, 0.8, 0.06), (ax_c.x + 0.06 * sgn, ax_c.y + 0.42, z0 + 0.9), wood_dark(),
              bevel=0.006)
    K.tube("FlumeLeg", [(ax_c.x, ax_c.y + 0.72, z0), (ax_c.x, ax_c.y + 0.72, z0 + 0.84)], 0.02, wood_dark(), res=2)
    pour = [(ax_c.x, ax_c.y + 0.03, z0 + 0.87), (ax_c.x + 0.01, ax_c.y - 0.08, z0 + 0.8),
            (ax_c.x + 0.02, ax_c.y - 0.18, z0 + 0.62)]
    K.smooth_tube("Pour", pour, 0.04, fl, res=3, taper=[1.0, 1.1, 0.8])
    ff = flow_flat("BWheelStream", "#BFE8F6", bands=8.0, alpha=0.78)
    path = [tuple(Vector((ax_c.x, ax_c.y, z0 + 0.012)) + Vector((0.0, -t, 0.0)) + Vector((0.05 * math.sin(3 * t), 0, 0)))
            for t in np.linspace(-0.3, 0.95, 12)]
    strip("StreamBed", path, 0.36, S("#CFE6EE", 0.4), lift=-0.008)
    strip("Stream", path, 0.3, ff)
    bd.anims.append(lambda ph: (K.set_wave_phase(fl, 2 * ph), K.set_wave_phase(ff, ph)))
    obs, anim = floaters("Splash", (ax_c.x, ax_c.y - 0.2, z0 + 0.04), 0.08, 0.15, K.water("BSplash", "#DFF6FF"),
                         k=4, r=0.015, seed=533)
    bd.anims.append(anim)
    bush("Bush0", (-0.7, -0.75, z0 + 0.04), r=0.1, seed=535)
    bush("Bush1", (0.85, 0.75, z0 + 0.04), r=0.09, seed=536)


@builder("rain_planter")
def rain_planter(spec, bd, rng):
    z0 = ground(spec, seed=541)
    W.lathe("Pot", [(0, 0), (0.15, 0), (0.2, 0.2), (0.22, 0.22), (0.21, 0.25), (0, 0.23)], 40,
            S("#9DB7EA", 0.6), (0, 0, z0))
    W.rcyl("Soil", 0.19, 0.02, 0.008, (0, 0, z0 + 0.22), S("#8C6B5E", 0.95), segs=32)
    pivs = []
    cols = ["#F4B6C8", "#F8E4A8", "#C9B8F0", "#FFFFFF", "#A6D8C2"]
    for k in range(5):
        a = TAU * k / 5
        p = (0.09 * math.cos(a), 0.09 * math.sin(a), z0 + 0.23)
        pv = K.pivot(f"FlPiv{k}", p)
        h = 0.18 + 0.05 * (k % 2)
        stem = K.smooth_tube(f"FlStem{k}", [p, (p[0] * 1.3, p[1] * 1.3, p[2] + h * 0.6), (p[0] * 1.4, p[1] * 1.4, p[2] + h)],
                             0.008, V("#7DB563", 0.5), res=1)
        fl = W.flower_mesh(f"Flower{k}", cols[k], r=0.05)
        fl.location = (p[0] * 1.4, p[1] * 1.4, p[2] + h)
        fl.rotation_euler = (0.3 * math.cos(a), 0.3 * math.sin(a), a)
        K.parent([stem, fl], pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=4, axis=0, offset_step=0.27))
    # the little rain cloud bobs and drifts above, with looping drops
    cpv = K.pivot("CloudPiv", (0, 0, z0 + 0.95))
    cl = K.blob("RainCloud", [((0, 0, z0 + 0.95), 0.13), ((0.12, 0.03, z0 + 0.92), 0.1), ((-0.11, -0.03, z0 + 0.93), 0.1),
                              ((0.03, 0.08, z0 + 1.02), 0.09)], V("#EEF3FF", 0.9), res=0.016, smooth=4)
    K.parent([cl], cpv)
    drops = []
    dm = K.water("BRainDrop", "#BFE6F8", rings=4.0)
    for k in range(9):
        d = W.lathe(f"Drop{k}", [(0, 0), (0.012, 0.01), (0.008, 0.025), (0, 0.035)], 12, dm)
        drops.append(d)
    data = [(0.12 * math.cos(k * 2.4), 0.1 * math.sin(k * 2.4), k / 9) for k in range(9)]

    def rain(ph):
        cpv.location = (0.02 * math.sin(TAU * ph), 0.015 * math.cos(TAU * ph), z0 + 0.95 + 0.02 * math.sin(2 * TAU * ph))
        for d, (x, y, o) in zip(drops, data):
            t = (2 * ph + o) % 1.0
            d.location = (x + cpv.location.x, y + cpv.location.y, z0 + 0.85 - 0.6 * t)
            s = 1.0 if t < 0.85 else max(1e-3, (1 - t) / 0.15)
            d.scale = (s, s, s)
    bd.anims.append(rain)
    tufts("Tuft", [(0.32, -0.3, z0), (-0.33, 0.3, z0)], bd, seed=543)


@builder("brook_bridge")
def brook_bridge(spec, bd, rng):
    z0 = ground(spec, seed=551)
    ff = flow_flat("BBrook", "#BFE8F6", bands=9.0, alpha=0.8)
    path = [(0.1 * math.sin(2.2 * u), u, z0 + 0.014) for u in np.linspace(-0.98, 0.98, 30)]
    stream("BrookBed", path, 0.62, S("#C8E2EC", 0.45), lift=-0.01)
    stream("Brook", path, 0.56, ff)
    bd.anims.append(lambda ph: K.set_wave_phase(ff, ph))
    for k in range(14):
        u = -0.95 + 1.9 * k / 13
        for sgn in (-1, 1):
            p = ROT_SIDE @ Vector((0.1 * math.sin(2.2 * u) + 0.31 * sgn, u, 0))
            K.blob(f"BrookStone{k}{sgn}", [((p.x, p.y, z0), 0.04 + 0.015 * ((k + sgn) % 3), (1.3, 1.0, 0.7))],
                   stone(("#E8E0EE", "#F1E8DC")[k % 2]), res=0.01, smooth=2)
    # wooden bridge across the brook (along AX)
    wm = wood()
    for k in range(9):
        u = -0.5 + k * 0.125
        p = AX * u
        z = z0 + 0.1 + 0.06 * (1 - (u / 0.5) ** 2)
        K.box(f"Board{k}", (0.11, 0.42, 0.035), (p.x, p.y, z), wm, bevel=0.01, rot=(0, 0, 45))
    for sgn in (-1, 1):
        rail_pts, posts = [], []
        for k in range(5):
            u = -0.5 + k * 0.25
            p = AX * u + SIDE * (0.2 * sgn)
            z = z0 + 0.1 + 0.06 * (1 - (u / 0.5) ** 2)
            K.tube(f"RailPost{sgn}{k}", [(p.x, p.y, z), (p.x, p.y, z + 0.22)], 0.016, wood_dark(), res=2)
            rail_pts.append((p.x, p.y, z + 0.22))
        K.smooth_tube(f"Rail{sgn}", rail_pts, 0.016, wood_dark())
    # reeds and a lily pad drifting
    pivs = []
    for k, u in enumerate((-0.8, -0.6, 0.65, 0.85)):
        p = SIDE * u + AX * (0.38 * (1 if k % 2 else -1))
        pv = K.pivot(f"ReedPiv{k}", (p.x, p.y, z0))
        st = K.tube(f"Reed{k}", [(p.x, p.y, z0), (p.x + 0.02, p.y, z0 + 0.36)], 0.007, V("#7DB563", 0.5), res=1)
        hd = W.rcyl(f"ReedHead{k}", 0.018, 0.09, 0.014, (p.x + 0.02, p.y, z0 + 0.26), S("#A98068", 0.9), segs=12)
        K.parent([st, hd], pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=5, axis=0, offset_step=0.3))
    pad = W.lathe("Pad", [(0, 0), (0.07, 0), (0.07, 0.008), (0, 0.008)], 32, V("#8FCB78", 0.55))

    def drift(ph):
        u = -0.9 + 1.8 * ph
        p = ROT_SIDE @ Vector((0.1 * math.sin(2.2 * u) + 0.08, u, 0))
        pad.location = (p.x, p.y, z0 + 0.024)
        pad.rotation_euler = (0, 0, TAU * ph)
        s = math.sin(math.pi * ph) ** 0.3
        pad.scale = (max(1e-3, s),) * 3
    bd.anims.append(drift)
    for i, (x, y) in enumerate(((-0.75, -0.25), (0.25, 0.75), (0.8, 0.2))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=555 + i)


@builder("well")
def well(spec, bd, rng):
    z0 = ground(spec, seed=561)
    sm = stone("#ECE4F2")
    prof = [(0.2, 0), (0.3, 0), (0.31, 0.02), (0.31, 0.3), (0.29, 0.33), (0.24, 0.33), (0.22, 0.3), (0.22, 0.02)]
    ring = W.lathe("WellWall", prof, 56, sm, (0, 0, z0), closed=True)
    K.scatter(ring, "leaves", density=260, seed=562, min_nz=-0.4, max_nz=0.6, noise_lo=0.42, scale=(0.7, 1.0))
    W.rcyl("WellWater", 0.22, 0.02, 0.006, (0, 0, z0 + 0.12), K.water("BWell", "#7FA9DA", rings=6.0, strength=0.3),
           segs=40)
    items, stars = [], []
    for k in range(5):
        m = G(("#FFF1B8", "#CFE7FF", "#FFD6EE")[k % 3], 4.0, tag=f"Wish{k % 3}")
        st = K.star_mesh(f"Wish{k}", 0.028, m, points=5, inner=0.5, depth=0.4)
        face_cam(st)
        pv = K.pivot(f"WishPiv{k}", (0.1 * math.cos(k * 1.3), 0.1 * math.sin(k * 1.3), z0 + 0.14))
        st.location = pv.location
        K.parent([st], pv)
        stars.append(pv)
        items.append((st, m))
    K.mark_emit([o for o, m in items])
    bd.anims.append(rise(stars, 0.75, z0 + 0.14, wobble=0.04))
    uniq = {}
    for o, m in items:
        uniq.setdefault(m.name, (o, m))
    bd.anims.append(K.twinkle(list(uniq.values()), 4.0, amp=0.4))
    # posts, roof and crank with a swaying bucket. The frame runs along world
    # x so the iso camera sees the roof three-quarter on: one slope plus the
    # gable end, instead of a slope face-on that reads as a flat sign.
    wm = wood()
    XA, YA = Vector((1, 0, 0)), Vector((0, 1, 0))
    for sgn in (-1, 1):
        p = XA * (0.27 * sgn)
        K.box(f"WellPost{sgn}", (0.05, 0.05, 0.52), (p.x, p.y, z0 + 0.3 + 0.26), wm, bevel=0.012)
    K.tube("Axle", [tuple(XA * -0.3 + Vector((0, 0, z0 + 0.7))), tuple(XA * 0.34 + Vector((0, 0, z0 + 0.7)))], 0.018,
           wood_dark(), res=2)
    crank = XA * 0.34 + Vector((0, 0, z0 + 0.7))
    K.smooth_tube("Crank", [tuple(crank), tuple(crank + Vector((0, 0, -0.08))), tuple(crank + Vector((0, 0, -0.08)) + XA * 0.05)],
                  0.01, MET("#B9A6C9", 0.4))
    rm = S("#B9A6E6", 0.62)
    for sgn in (-1, 1):
        a = Vector((0, 0, z0 + 0.95))
        b = YA * (0.3 * sgn) + Vector((0, 0, z0 + 0.76))
        d = (b - a).normalized()
        slab(f"RoofSlab{sgn}", d, XA, d.cross(XA), (a + b) / 2 + d.cross(XA).normalized() * 0.018 * -sgn,
             ((b - a).length * 1.25, 0.66, 0.04), rm, bevel=0.012)
        # a row of rounded shingle tabs along each eave
        for i in range(7):
            q = b + d * 0.06 + XA * (-0.27 + 0.09 * i) + Vector((0, 0, -0.012))
            tab = geo.uv_sphere(f"Shingle{sgn}_{i}", r=0.045, seg=12, rings=6, loc=tuple(q), scale=(1.1, 0.6, 0.4))
            tab.data.materials.append(S(("#D9C9F2", "#F4D7E5")[i % 2], 0.6))
    K.tube("Ridge", [tuple(XA * -0.36 + Vector((0, 0, z0 + 0.96))), tuple(XA * 0.36 + Vector((0, 0, z0 + 0.96)))], 0.022,
           S("#9D88D6", 0.6), res=2)
    finial_star("WellStar", (0.0, 0.0, z0 + 1.03), bd=bd, r=0.045)
    pv = K.pivot("BucketPiv", (0, 0, z0 + 0.7))
    rope = K.tube("Rope", [(0, 0, z0 + 0.7), (0, 0, z0 + 0.5)], 0.005, S("#E8D4B0", 0.85), res=1)
    bucket = W.lathe("Bucket", [(0, 0), (0.05, 0), (0.06, 0.08), (0, 0.08)], 20, wood_dark(), (0, 0, z0 + 0.42))
    band = W.torus("BucketBand", 0.057, 0.006, MET("#B9A6C9", 0.4), segs=20)
    band.location = (0, 0, z0 + 0.46)
    K.parent([rope, bucket, band], pv)
    bd.anims.append(K.sway([pv], deg=6, axis=0))
    bd.anims.append(K.sway([pv], deg=3, axis=1, offset_step=0.0))


# ============================================================ creature themed
@builder("cushion")
def cushion(spec, bd, rng):
    z0 = ground(spec, seed=571)
    red = V("#F27C97", 0.75)
    body = K.blob("Strawberry", [((0, 0, z0 + 0.2), 0.32, (1.15, 1.1, 0.72)), ((0, 0, z0 + 0.08), 0.24, (1.0, 1.0, 0.5))],
                  red, res=0.02, smooth=5)
    seeds = []
    sm = S("#FFE8A0", 0.5)
    for k in range(40):
        u, v = rng.uniform(-0.5, 0.95), rng.uniform(0, TAU)
        r = 0.36 * math.cos(u * 0.9)
        p = (r * math.cos(v), r * math.sin(v), z0 + 0.2 + 0.22 * math.sin(u))
        sd = geo.uv_sphere(f"Seed{k}", r=0.012, seg=8, rings=4, loc=p, scale=(0.7, 0.7, 1.2))
        sd.data.materials.append(sm)
        seeds.append(sd)
    leaves = []
    for k in range(6):
        a = TAU * k / 6
        lf = K.blob(f"Calyx{k}", [((0.1, 0, 0), 0.07, (1.7, 0.8, 0.25))], V("#8CC46A", 0.6), res=0.01, smooth=2)
        lf.location = (0, 0, z0 + 0.42)
        lf.rotation_euler = (0, -0.25, a)
        leaves.append(lf)
    stem = K.smooth_tube("Stem", [(0, 0, z0 + 0.42), (0.01, 0, z0 + 0.5), (0.04, 0.01, z0 + 0.55)], 0.018, V("#7DB563"))
    pv = K.pivot("CushPiv", (0, 0, z0))
    K.parent([body] + seeds + leaves + [stem], pv)

    def squish(ph):
        s = math.sin(TAU * ph)
        pv.scale = (1 + 0.025 * s, 1 + 0.025 * s, 1 - 0.04 * s)
    bd.anims.append(squish)
    # strawberry-slice pillows and a few berries
    for k, (x, y) in enumerate(((0.32, -0.28), (-0.34, -0.2))):
        W.rcyl(f"Slice{k}", 0.08, 0.035, 0.012, (x, y, z0), S("#FFE2E8", 0.6), segs=32)
        W.rcyl(f"SliceRed{k}", 0.083, 0.03, 0.01, (x, y, z0 + 0.003), red, segs=32)
    tufts("Tuft", [(0.36, 0.3, z0), (-0.3, 0.36, z0)], bd, seed=573)


@builder("perch")
def perch(spec, bd, rng):
    z0 = ground(spec, seed=581)
    mm = MET("#D9E6FA", 0.35)
    W.lathe("PerchBase", [(0, 0), (0.18, 0), (0.17, 0.04), (0.06, 0.08), (0, 0.08)], 40, stone("#EEF2FA"), (0, 0, z0))
    arc = [(0.0, 0.0, z0 + 0.05), (0.0, 0.0, z0 + 0.6), (0.05, -0.05, z0 + 0.92), (0.2, -0.2, z0 + 1.02),
           (0.3, -0.3, z0 + 0.95)]
    K.smooth_tube("Hook", arc, 0.022, mm)
    tip = geo.uv_sphere("HookTip", r=0.03, seg=12, rings=6, loc=(0.3, -0.3, z0 + 0.95))
    tip.data.materials.append(gold())
    # perch bar with a tiny cushion
    K.tube("Bar", [tuple(AX * -0.22 + Vector((0, 0, z0 + 0.55))), tuple(AX * 0.22 + Vector((0, 0, z0 + 0.55)))], 0.018,
           wood(), res=2)
    K.blob("BarCushion", [(tuple(AX * 0.08 + Vector((0, 0, z0 + 0.58))), 0.05, (1.6, 1.0, 0.5))], V("#CFE0FF", 0.8),
           res=0.01, smooth=3)
    # star bell swinging from the hook
    pv = K.pivot("BellPiv", (0.3, -0.3, z0 + 0.94))
    rope = K.tube("BellRope", [(0.3, -0.3, z0 + 0.94), (0.3, -0.3, z0 + 0.8)], 0.004, S("#F8E4A8", 0.6), res=1)
    bell = W.lathe("Bell", [(0, 0.0), (0.09, 0.0), (0.085, 0.02), (0.065, 0.08), (0.05, 0.13), (0.02, 0.15), (0, 0.15)],
                   40, gold(), (0.3, -0.3, z0 + 0.64))
    sm = G("#FFF1B8", 4.0, base="#FFF8E0", tag="BellStar")
    clap = K.star_mesh("Clapper", 0.035, sm, points=5, inner=0.5, depth=0.4)
    clap.location = (0.3, -0.3, z0 + 0.62)
    face_cam(clap)
    ribbon_m = S("#9DB7EA", 0.6)
    bow = K.blob("Bow", [((0.3, -0.3, z0 + 0.8), 0.025), ((0.33, -0.33, z0 + 0.8), 0.03, (1.4, 0.6, 0.8)),
                         ((0.27, -0.27, z0 + 0.8), 0.03, (1.4, 0.6, 0.8))], ribbon_m, res=0.006, smooth=2)
    K.parent([rope, bell, clap, bow], pv)
    K.mark_emit(clap)
    bd.anims.append(K.sway([pv], deg=9, axis=0))
    bd.anims.append(K.breathe([sm], 4.0, amp=0.3, cycles=2))
    # little feathers drifting down + twinkling stars
    obs, anim = floaters("Feather", (0, 0, z0 + 0.9), 0.25, -0.8, V("#FFFFFF", 0.9), k=4, r=0.02, seed=583, squash=0.3)
    bd.anims.append(anim)
    from .bt_props_b import _stars_twinkle
    _stars_twinkle(bd, "PerchStar", (0, 0, z0 + 0.75), 0.36, 0.35, k=4, r=0.03)


@builder("moon_cradle")
def moon_cradle(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=591)
    pv = K.pivot("CradlePiv", (0, 0, z0 + 0.05))
    # boat-like crescent hull along AX
    hull_m = V("#D9D2F2", 0.75)
    verts, faces = [], []
    nu, nv = 24, 12
    for i in range(nu + 1):
        u = i / nu * 2 - 1
        half = 0.34 * math.sqrt(max(0.0, 1 - u * u)) ** 0.8
        lift = 0.28 * u ** 4
        for j in range(nv + 1):
            v = math.pi * j / nv
            p = AX * (0.62 * u) + SIDE * (-half * math.cos(v)) + Vector((0, 0, z0 + 0.36 + lift - half * 0.9 * math.sin(v)))
            verts.append(tuple(p))
    for i in range(nu):
        for j in range(nv):
            a = i * (nv + 1) + j
            faces.append((a, a + nv + 1, a + nv + 2, a + 1))
    hull = W.mesh_from("Hull", verts, faces, hull_m)
    sol = hull.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.04
    sd = hull.modifiers.new("sub", "SUBSURF")
    sd.levels = sd.render_levels = 1
    rim_m = G("#FFF0B8", 2.2, base="#FFF8E0", tag="CradleRim")
    rim_pts = [tuple(AX * (0.62 * u) + Vector((0, 0, z0 + 0.37 + 0.28 * u ** 4)) + SIDE * (0.34 * math.sqrt(max(0, 1 - u * u)) ** 0.8 * s))
               for s in (-1, 1) for u in (np.linspace(-0.98, 0.98, 20) if s < 0 else np.linspace(0.98, -0.98, 20))]
    rim = K.tube("CradleRim", rim_pts, 0.018, rim_m, res=2, closed=True)
    K.mark_emit(rim)
    blanket = K.blob("Blanket", [(tuple(AX * u + Vector((0, 0, z0 + 0.3))), 0.2, (1.2, 1.0, 0.45)) for u in (-0.2, 0.05, 0.3)],
                     V("#F4D7E5", 0.8), res=0.02, smooth=4)
    pillow = K.blob("Pillow", [(tuple(AX * -0.42 + Vector((0, 0, z0 + 0.36))), 0.12, (1.0, 1.4, 0.55))], V("#FFFFFF", 0.9),
                    res=0.014, smooth=3)
    K.parent([hull, rim, blanket, pillow], pv)

    def rock(ph):
        a = math.radians(6) * math.sin(TAU * ph)
        pv.rotation_euler = (a * 0.7071, -a * 0.7071, 0)
    bd.anims.append(rock)
    for sgn in (-1, 1):
        p = AX * (0.5 * sgn) + SIDE * 0.05
        K.blob(f"Rocker{sgn}", [((p.x, p.y, z0 + 0.03), 0.06, (1.0, 2.6, 0.5))], wood(), res=0.012, smooth=2)
    # crescent moon arch with a hanging star mobile
    cm = G("#FFF0B8", 3.0, base="#FFF8E0", tag="BigMoon")
    moon = W.crescent("MoonArch", 0.42, cm, thick=0.22)
    moon.location = tuple(AX * -0.5 + SIDE * -0.3 + Vector((0, 0, z0 + 1.15)))
    moon.rotation_euler = (0, math.radians(-20), math.radians(45))
    K.mark_emit(moon)
    K.smooth_tube("MoonPole", [tuple(AX * -0.62 + SIDE * -0.36 + Vector((0, 0, z0))),
                               tuple(AX * -0.62 + SIDE * -0.36 + Vector((0, 0, z0 + 0.8))),
                               tuple(AX * -0.55 + SIDE * -0.32 + Vector((0, 0, z0 + 0.95)))], 0.025, MET("#8C86C9", 0.4))
    tip = AX * -0.2 + SIDE * -0.25 + Vector((0, 0, z0 + 1.2))
    mob = K.pivot("MobilePiv", tuple(tip))
    items, parts = [], []
    for k in range(4):
        a = TAU * k / 4
        q = tip + Vector((0.14 * math.cos(a), 0.14 * math.sin(a), -0.2 - 0.06 * (k % 2)))
        parts.append(K.tube(f"MobString{k}", [tuple(tip), tuple(q)], 0.003, S("#F8E4A8", 0.6), res=1))
        m = G(("#FFF1B8", "#CFE7FF")[k % 2], 3.6, tag=f"Mob{k % 2}")
        st = K.star_mesh(f"MobStar{k}", 0.045, m, points=5, inner=0.5, depth=0.4)
        st.location = q
        face_cam(st)
        parts.append(st)
        items.append((st, m))
    K.mark_emit([o for o, m in items])
    K.parent(parts, mob)
    bd.anims.append(spin([mob], turns=0.5, axis=2))
    bd.anims.append(K.twinkle(items[:2], 3.6, amp=0.4))
    bd.anims.append(K.breathe([cm], 3.0, amp=0.15))
    bd.anims.append(K.breathe([rim_m], 2.2, amp=0.2, offset=1.0))
    obs, anim = floaters("Dream", (0.1, 0.05, z0 + 0.55), 0.15, 0.6, G("#E4DEFF", 1.6, tag="Dream"), k=4, r=0.018, seed=593,
                         emit=True)
    bd.anims.append(anim)
    for i, (x, y) in enumerate(((0.75, -0.7), (0.7, 0.75), (-0.8, -0.3))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=595 + i)


@builder("toadstool_ring")
def toadstool_ring(spec, bd, rng):
    z0 = ground(spec, seed=601)
    stem_m = S("#FFF6EC", 0.6)
    gm = G("#FFB8D4", 2.4, base="#FFE6F0", tag="Spore")
    caps = [("#F27C97", "#C2456A"), ("#C9B8F0", "#8E7AC8"), ("#F8E4A8", "#D9B860"), ("#F4B6C8", "#D07A98")]
    gills = []
    k = 0
    for i in range(8):
        a = TAU * i / 8 + 0.2
        R = 0.6
        x, y = R * math.cos(a), R * math.sin(a)
        h = (0.22, 0.34, 0.18, 0.42, 0.26, 0.3, 0.2, 0.36)[i]
        r = 0.1 + 0.25 * h
        W.lathe(f"TStem{i}", [(0, 0), (r * 0.5, 0), (r * 0.38, h * 0.3), (r * 0.32, h), (0, h)], 24, stem_m, (x, y, z0))
        cap = M.mushroom_cap(f"BTCap{i % 4}", caps[i % 4][0], caps[i % 4][1], "#FFF6EC")
        W.lathe(f"TCap{i}", [(0, 0), (r, -0.02), (r * 1.02, 0.02), (r * 0.85, r * 0.45), (r * 0.45, r * 0.72), (0, r * 0.78)],
                40, cap, (x, y, z0 + h - 0.02))
        g = W.lathe(f"TGill{i}", [(r * 0.3, 0), (r * 0.98, -0.015), (0.0, 0.02)], 40, gm, (x, y, z0 + h - 0.025))
        gills.append(g)
    K.mark_emit(gills)
    bd.anims.append(K.breathe([gm], 2.4, amp=0.35))
    # mossy stump in the middle with a tiny teacup
    stump = W.rcyl("Stump", 0.17, 0.16, 0.03, (0, 0, z0), S("#C9A184", 0.85, bump=0.8), segs=32)
    K.scatter(stump, "moss", density=150, seed=603, min_nz=0.5, noise_lo=0.5, scale=(0.5, 0.8))
    W.rcyl("StumpTop", 0.15, 0.01, 0.004, (0, 0, z0 + 0.16), S("#E8CBA8", 0.8), segs=32)
    W.lathe("Cup", [(0, 0), (0.03, 0), (0.04, 0.045), (0.036, 0.045), (0, 0.01)], 20, S("#FFFFFF", 0.4), (0.04, 0, z0 + 0.17))
    obs, anim = K.motes("Spore", (0, 0, z0 + 0.1), 0.7, 0.7, k=10, r=0.012, hex_="#FFD0E4", strength=4.5)
    bd.anims.append(anim)
    tufts("Tuft", [(0.85 * math.cos(a), 0.85 * math.sin(a), z0) for a in (0.9, 2.6, 4.3, 5.6)], bd, seed=605)


@builder("dew_shrine")
def dew_shrine(spec, bd, rng):
    z0 = ground(spec, seed=611)
    sm = stone("#ECE6F6")
    W.rcyl("Dais", 0.62, 0.1, 0.03, (0, 0, z0), sm, segs=64)
    W.rcyl("Dais2", 0.44, 0.1, 0.03, (0, 0, z0 + 0.1), sm, segs=64)
    for k in range(3):
        p = SIDE * (0.66 + 0.1 * k)
        K.box(f"Step{k}", (0.36, 0.12, 0.1 - 0.035 * k), (p.x, p.y, z0 + 0.05 - 0.017 * k), sm, bevel=0.015,
              rot=(0, 0, 45))
    # stone lotus pedestal
    zp = z0 + 0.2
    pet_m = S("#F4EEFF", 0.6)
    for k in range(10):
        a = TAU * k / 10
        pt = K.blob(f"LotusPetal{k}", [((0.12, 0, 0.06), 0.09, (1.5, 0.9, 0.5))], pet_m, res=0.012, smooth=3)
        pt.location = (0, 0, zp)
        pt.rotation_euler = (0, -0.45, a)
    # the giant floating dewdrop: frosted shell + glowing aurora core
    dpv = K.pivot("DropPiv", (0, 0, zp + 0.35))
    shell_m = K.frosted_glass("BDewShell", "#E8E6FF", rough=0.08, milk=0.05)
    prof = [(0, 0)] + [(0.24 * math.sin(math.pi * t) ** 0.85 * (1 - 0.55 * t), 0.62 * t) for t in np.linspace(0.04, 0.96, 14)] + \
        [(0, 0.62)]
    shell = W.lathe("Drop", prof, 48, shell_m, (0, 0, zp + 0.1))
    core_m = aurora_mat("BDewCore", colors=("#B9D8FF", "#D6C2FF", "#FFD0EC"), strength=3.4)
    core = W.lathe("DropCore", [(0, 0)] + [(r * 0.55, z * 0.7 + 0.06) for r, z in prof[1:-1]] + [(0, 0.5)], 32, core_m,
                   (0, 0, zp + 0.1))
    K.mark_emit(core)
    K.parent([shell, core], dpv)

    def float_(ph):
        dpv.location = (0, 0, zp + 0.35 + 0.04 * math.sin(TAU * ph))
    bd.anims.append(float_)
    # little dewdrops orbiting (one turn per loop)
    opv = K.pivot("OrbitPiv", (0, 0, zp))
    glass = K.frosted_glass("BDew", "#EAF8FF", rough=0.05, milk=0.04)
    drops = []
    for k in range(5):
        a = TAU * k / 5
        d = W.lathe(f"MiniDrop{k}", [(0, 0), (0.03, 0.02), (0.022, 0.05), (0, 0.075)], 20, glass,
                    (0.4 * math.cos(a), 0.4 * math.sin(a), zp + 0.3 + 0.06 * math.sin(5 * a + 0.5)))
        drops.append(d)
    K.parent(drops, opv)
    bd.anims.append(spin([opv], turns=1 / 5, axis=2))
    # four slim pillars with leafy garland canopy
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        x, y = 0.54 * math.cos(a), 0.54 * math.sin(a)
        if k == 3:
            continue          # keep the camera side open
        W.rcyl(f"Pillar{k}", 0.04, 1.05, 0.015, (x, y, z0 + 0.1), S("#F7F2FF", 0.6), segs=20)
        lantern(f"PLamp{k}", (x, y, z0 + 1.15), bd, hex_="#E4D8FF", s=0.9)
        if k < 2:
            a2 = a + math.pi / 2
            q = Vector((0.54 * math.cos(a2), 0.54 * math.sin(a2), 0))
            pts = [Vector((x, y, 0)).lerp(q, t) + Vector((0, 0, z0 + 1.05 - 0.14 * math.sin(math.pi * t)))
                   for t in np.linspace(0, 1, 9)]
            K.smooth_tube(f"GarlandVine{k}", [tuple(p) for p in pts], 0.008, V("#7DB563", 0.5), res=1)
            leafy(f"Garland{k}", [(tuple(p), 0.04) for p in pts[1:-1]], hex_="#A6D8A0", flowers=40, seed=617 + k)
    puffs, anim = K.smoke_puffs("Mist", (0.0, 0.0, z0 + 0.15), k=6, height=0.4, r=0.08, drift=(0.15, -0.1),
                                mat=V("#FFFFFF", 0.95))
    bd.anims.append(anim)
    obs, anim2 = K.motes("ShrineMote", (0, 0, z0 + 0.3), 0.5, 0.8, k=8, r=0.012, hex_="#E4DEFF", strength=5.0)
    bd.anims.append(anim2)
    for i, (x, y) in enumerate(((0.8, 0.6), (-0.6, 0.8), (-0.8, -0.55))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=615 + i)


@builder("slide_hill")
def slide_hill(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=621)
    # the hill sits on the left; the chute runs down to screen-right so the
    # iso camera sees it in profile (a chute aimed at the camera reads flat)
    hc = Vector((-0.3, -0.2, z0))
    hill = K.blob("Hill", [(tuple(hc), 0.62, (1.1, 1.1, 1.0)), ((-0.1, 0.35, z0), 0.42, (1.0, 1.0, 0.7)),
                           ((-0.62, 0.22, z0), 0.4, (1.0, 1.0, 0.65))], V("#BCE29A", 0.6), res=0.03, smooth=4)
    K.scatter(hill, "moss", density=200, seed=622, min_nz=0.3, noise_lo=0.5, scale=(0.7, 1.1))
    K.scatter(hill, "flowers", density=60, seed=623, min_nz=0.4, noise_lo=0.55, scale=(0.7, 1.1))
    top = hc + Vector((0, 0, 0.6))
    for k, (x, y, r) in enumerate(((0.08, -0.62, 0.07), (-0.72, -0.62, 0.06), (0.45, 0.78, 0.05))):
        K.blob(f"HillRock{k}", [((x, y, z0 + 0.03), r, (1.3, 1.0, 0.7))], stone("#F3EAE0"), res=0.012, smooth=3)
    path = [top + AX * 0.05 + Vector((0, 0, 0.02)), top + AX * 0.35 + Vector((0, 0, -0.1)),
            top + AX * 0.7 + Vector((0, 0, -0.38)), top + AX * 0.98 + SIDE * 0.08 + Vector((0, 0, -0.53)),
            top + AX * 1.14 + SIDE * 0.12 + Vector((0, 0, -0.55))]
    chute_m = S("#F4B6C8", 0.45, coat=0.4)
    K.smooth_tube("ChuteL", [tuple(p + SIDE * 0.12) for p in path], 0.03, chute_m)
    K.smooth_tube("ChuteR", [tuple(p - SIDE * 0.12) for p in path], 0.03, chute_m)
    bed = strip("ChuteBed", [tuple(p) for p in path], 0.24, S("#FFE4EC", 0.4))
    sol = bed.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.02
    sd = bed.modifiers.new("sub", "SUBSURF")
    sd.levels = sd.render_levels = 2
    end = path[-1]
    K.blob("LandingCloud", [((end.x + 0.1, end.y + 0.1, z0 + 0.05), 0.13, (1.4, 1.2, 0.6))], V("#FFFFFF", 0.9),
           res=0.016, smooth=4)
    # steps climbing the left flank of the hill
    for k in range(4):
        dd = 0.62 - 0.12 * k
        hz = 0.6 * math.sqrt(max(0.0, 1 - (dd / 0.68) ** 2))
        p = hc - AX * dd + Vector((0, 0, hz + 0.02))
        K.box(f"HillStep{k}", (0.16, 0.12, 0.04), tuple(p), wood(), bevel=0.012, rot=(0, 0, 45))
    K.tube("FlagPole", [tuple(top + Vector((-0.08, 0.08, -0.04))), tuple(top + Vector((-0.08, 0.08, 0.5)))], 0.012,
           MET("#FFF8F1", 0.4), res=2)
    fm = basis(AX, -SIDE, UP, top + Vector((-0.08, 0.08, 0.48)))
    flag_ob, fanim = cloth("Flag", 0.26, 0.16, S(accent, 0.6), fm, nx=12, ny=6, amp=0.03, cycles=1)
    bd.anims.append(fanim)
    pivs = []
    for k, (x, y) in enumerate(((0.35, -0.4), (-0.78, 0.55), (0.1, 0.78), (0.78, 0.0))):
        pv = K.pivot(f"FlPiv{k}", (x, y, z0))
        h = 0.2
        stem = K.smooth_tube(f"FlStem{k}", [(x, y, z0), (x + 0.01, y, z0 + h * 0.6), (x + 0.02, y, z0 + h)], 0.008,
                             V("#7DB563", 0.5), res=1)
        fl = W.flower_mesh(f"Bloom{k}", ("#F4B6C8", "#F8E4A8", "#FFFFFF", "#C9B8F0")[k], r=0.06)
        fl.location = (x + 0.02, y, z0 + h)
        K.parent([stem, fl], pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=6, axis=0, offset_step=0.3))


@builder("mini_tower")
def mini_tower(spec, bd, rng):
    from .bt_house import house
    s2 = dict(spec, params={"body": "tall_round", "roof": "cone", "accents": ["windows", "door", "star_finial"]})
    house(s2, bd, rng)
    # a ring of little stars counted around the roof
    z0 = 0.12
    ring = K.pivot("CountPiv", (0.08, 0.1, z0 + 0.95))
    items = []
    for k in range(6):
        a = TAU * k / 6
        m = G(("#FFF1B8", "#CFE7FF")[k % 2], 4.0, tag=f"Count{k % 2}")
        st = K.star_mesh(f"Count{k}", 0.035, m, points=5, inner=0.5, depth=0.4)
        st.location = (0.08 + 0.32 * math.cos(a), 0.1 + 0.32 * math.sin(a), z0 + 0.95 + 0.04 * math.sin(3 * a))
        face_cam(st)
        items.append((st, m))
    K.mark_emit([o for o, m in items])
    K.parent([o for o, m in items], ring)
    bd.anims.append(spin([ring], turns=1 / 3, axis=2))
    bd.anims.append(K.twinkle(items[:2], 4.0, amp=0.45))


@builder("plaza")
def plaza(spec, bd, rng):
    z0 = ground(spec, seed=631)
    # central star mosaic (twinkles), six creature pillars round the edge
    items, emit = [], []
    sm = G("#FFF0B0", 3.0, base="#FFF6DA", tag="PlazaStar")
    big = K.star_mesh("Mosaic", 0.34, sm, points=6, inner=0.55, depth=0.06)
    big.location = (0, 0, z0 + 0.004)
    ring = W.torus("MosaicRing", 0.46, 0.012, gold(), segs=72)
    ring.location = (0, 0, z0 + 0.005)
    emit.append(big)
    bd.anims.append(K.breathe([sm], 3.0, amp=0.3))
    creatures = [("#F7B6C8", "Puff"), ("#DCEBFF", "Stella"), ("#C6B2F0", "Luna"), ("#FFFFFF", "Mushie"),
                 ("#FFE4EC", "Fluff"), ("#B9C6FF", "Misty")]
    tops = []
    for k, (col, nm) in enumerate(creatures):
        a = TAU * k / 6 + math.pi / 6
        x, y = 1.12 * math.cos(a), 1.12 * math.sin(a)
        W.rcyl(f"Pillar{nm}", 0.08, 0.62, 0.02, (x, y, z0), S("#FFF8F1", 0.6), segs=24)
        W.rcyl(f"PillarCap{nm}", 0.11, 0.05, 0.015, (x, y, z0 + 0.62), S("#E6D7F4", 0.6), segs=24)
        m = G(col, 2.6, base=col, tag=f"Orb{nm}")
        orb = geo.uv_sphere(f"Orb{nm}", r=0.085, seg=24, rings=12, loc=(x, y, z0 + 0.76))
        orb.data.materials.append(m)
        emit.append(orb)
        items.append((orb, m))
        tops.append(Vector((x, y, z0 + 0.66)))
        tile = W.rcyl(f"Pad{nm}", 0.16, 0.012, 0.004, (0.72 * math.cos(a), 0.72 * math.sin(a), z0 + 0.003),
                      S(col if col != "#FFFFFF" else "#F2EEF8", 0.6), segs=32)
    bd.anims.append(K.twinkle(items, 2.6, amp=0.3))
    bd.anims.append(K.bob([o for o, m in items], amp=0.02, offset_step=0.17))
    K.mark_emit(emit)
    # bunting between neighbouring pillars (the back half only, camera side stays clear)
    flags, fl_anims = [], []
    cols = ["#F4B6C8", "#F8E4A8", "#A6D8C2", "#C9B8F0", "#9DB7EA"]
    for k in range(6):
        a, b = tops[k], tops[(k + 1) % 6]
        mid_dir = ((a + b) / 2).normalized()
        if mid_dir.dot(SIDE) > 0.3:
            continue
        pts = [a.lerp(b, t) + Vector((0, 0, -0.1 * math.sin(math.pi * t))) for t in np.linspace(0, 1, 9)]
        K.smooth_tube(f"String{k}", [tuple(p) for p in pts], 0.004, S("#FFF8F1", 0.6), res=1)
        pv = K.pivot(f"BuntPiv{k}", tuple((a + b) / 2))
        tri = []
        for j in range(1, 8):
            p = pts[j]
            t = K.star_mesh(f"Pennant{k}{j}", 0.035, S(cols[(j + k) % 5], 0.6), points=3, inner=0.5, depth=0.2)
            t.location = p + Vector((0, 0, -0.035))
            t.rotation_euler = (math.radians(90), math.radians(90), math.atan2(b.y - a.y, b.x - a.x))
            tri.append(t)
        K.parent(tri, pv)
        flags.append(pv)
    bd.anims.append(K.sway(flags, deg=4, axis=0, offset_step=0.25))
    obs, anim = K.motes("PlazaMote", (0, 0, z0), 0.9, 0.8, k=10, r=0.014, hex_="#FFF1C4", strength=4.5)
    bd.anims.append(anim)
    for i, a in enumerate((0.0, 2.1, 4.2)):
        bush(f"Bush{i}", (1.3 * math.cos(a + 0.5), 1.3 * math.sin(a + 0.5), z0 + 0.04), r=0.1, seed=635 + i)


# ============================================================ whimsical
@builder("teacups")
def teacups(spec, bd, rng):
    z0 = ground(spec, seed=641)
    base = K.blob("BaseCloud", [((0, 0, z0 + 0.05), 0.2, (1.6, 1.4, 0.45)), ((0.15, -0.1, z0 + 0.06), 0.14),
                                ((-0.16, 0.08, z0 + 0.06), 0.14)], V("#FFFFFF", 0.9), res=0.02, smooth=4)
    cups = [((0.12, -0.12, 0.38), "#F4B6C8", 0.16), ((-0.18, 0.12, 0.62), "#A6D8C2", 0.13), ((0.16, 0.2, 0.86), "#C9B8F0",
                                                                                              0.11)]
    pivs = []
    for k, ((x, y, z), col, r) in enumerate(cups):
        pv = K.pivot(f"CupPiv{k}", (x, y, z0 + z))
        cm = S(col, 0.45, coat=0.3)
        cup = W.lathe(f"Cup{k}", [(0, 0), (r * 0.55, 0), (r * 0.85, r * 0.3), (r, r * 0.8), (r * 0.95, r * 0.82),
                                  (r * 0.8, r * 0.45), (0, r * 0.15)], 40, cm, (x, y, z0 + z))
        saucer = W.lathe(f"Saucer{k}", [(0, 0), (r * 1.3, 0.01), (r * 1.4, 0.03), (r * 1.3, 0.035), (0, 0.015)], 40,
                         S("#FFFFFF", 0.4), (x, y, z0 + z - 0.02))
        handle = W.torus(f"Handle{k}", r * 0.3, r * 0.07, cm, segs=24)
        hp = Vector((x, y, z0 + z + r * 0.45)) + AX * (r * 1.0)
        handle.location = hp
        handle.rotation_euler = (math.radians(90), 0, math.radians(45))
        tea = W.rcyl(f"Tea{k}", r * 0.88, 0.01, 0.004, (x, y, z0 + z + r * 0.68), S("#E2B48E", 0.3), segs=32)
        trim = W.torus(f"CupTrim{k}", r * 0.97, 0.006, gold(), segs=40)
        trim.location = (x, y, z0 + z + r * 0.8)
        cl = K.blob(f"CupCloud{k}", [((x, y, z0 + z - 0.06), r * 0.9, (1.5, 1.3, 0.4))], V("#FFFFFF", 0.9), res=0.014,
                    smooth=3)
        K.parent([cup, saucer, handle, tea, trim, cl], pv)
        pivs.append(pv)
    bd.anims.append(K.bob(pivs, amp=0.03, offset_step=0.33))
    bd.anims.append(K.sway(pivs, deg=3, axis=1, offset_step=0.29))
    puffs, anim = K.smoke_puffs("Steam", (0.12, -0.12, z0 + 0.48), k=4, height=0.3, r=0.03, drift=(0.02, 0.01),
                                mat=V("#FFFFFF", 0.95))
    bd.anims.append(anim)
    tufts("Tuft", [(0.36, -0.34, z0), (-0.36, 0.34, z0)], bd, seed=643)


@builder("book_arch")
def book_arch(spec, bd, rng):
    z0 = ground(spec, seed=651)
    spine = Vector((0, 0, z0 + 1.35))
    cover_m = S("#B9A6E6", 0.6)
    page_m = S("#FFF8EC", 0.75)
    inward = {}
    for sgn in (-1, 1):
        foot = AX * (0.66 * sgn) + Vector((0, 0, z0 + 0.02))
        d = foot - spine
        L = d.length
        dn = d.normalized()
        z = dn.cross(SIDE)
        out = z if z.dot(AX * sgn + UP) > 0 else -z
        inward[sgn] = -out
        mid = (spine + foot) / 2
        cover = slab(f"Cover{sgn}", dn, SIDE, z, mid, (L, 0.9, 0.05), cover_m, bevel=0.012)
        slab(f"Pages{sgn}", dn, SIDE, z, mid - out * 0.07 + dn * 0.02, (L * 0.95, 0.84, 0.1), page_m, bevel=0.01)
        K.scatter(cover, "leaves", density=220, seed=652 + sgn, min_nz=-0.9, max_nz=0.9, noise_lo=0.5,
                  scale=(0.8, 1.1), z_max=z0 + 0.6)
        for k in range(3):
            slab(f"Corner{sgn}{k}", dn, SIDE, z, spine + dn * (L * (0.3 + 0.3 * k)) + out * 0.03, (0.04, 0.92, 0.02),
                 gold(), bevel=0.005)
    # glowing runes floating off the pages
    rm = G("#D9C6FF", 3.0, base="#EFE6FF", tag="Rune")
    runes = []
    # they drift out of the doorway towards the visitor and over the open pages, where the camera sees them
    spots = ((0.0, 0.92, 0.50), (-0.13, 0.70, 0.54), (0.15, 0.66, 0.50), (-0.27, 0.42, 0.52), (0.03, 0.44, 0.58), (0.30, 0.38, 0.52),
             (-0.36, 1.46, 0.30), (0.36, 1.52, 0.28), (0.02, 1.62, 0.44))
    for k, (dx, dz, ds) in enumerate(spots):
        p = AX * dx + SIDE * ds + Vector((0, 0, z0 + dz))
        st = K.star_mesh(f"Rune{k}", 0.060 + 0.013 * (k % 3), rm, points=4 + (k % 3), inner=0.45, depth=0.3)
        pv = K.pivot(f"RunePiv{k}", tuple(p))
        st.location = p
        face_cam(st)
        K.parent([st], pv)
        runes.append(pv)
    K.mark_emit([c for pv in runes for c in pv.children])
    bd.anims.append(K.bob(runes, amp=0.04, offset_step=0.21))
    bd.anims.append(K.breathe([rm], 3.0, amp=0.3))
    # loose pages fluttering at the spine
    pivs = []
    for k in range(3):
        pv = axis_pivot(f"LoosePiv{k}", basis(AX, UP, SIDE, spine + Vector((0, 0, 0.02))))
        pg = slab(f"Loose{k}", UP, AX, -SIDE, (0, 0, 0), (0.42, 0.006, 0.7), page_m, bevel=0.002)
        pg.matrix_world = Matrix.Translation(spine + Vector((0, 0, 0.02))) @ \
            Matrix.Rotation(math.radians(-25 + 25 * k), 4, SIDE) @ Matrix.Translation((0, 0, 0.21))
        K.parent([pg], pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=9, axis=2, offset_step=0.33))
    ribbon_m = S("#F4B6C8", 0.6)
    rb, ranim = cloth("Bookmark", 0.06, 0.5, ribbon_m, basis(AX, -SIDE, UP, spine + SIDE * 0.3), nx=3, ny=10, amp=0.03,
                      pinned="top")
    bd.anims.append(ranim)
    for i, (x, y) in enumerate(((0.75, -0.6), (-0.6, 0.75), (0.7, 0.7))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=655 + i)


@builder("windmill")
def windmill(spec, bd, rng):
    from . import bt_house as H
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=661)
    s2 = dict(spec, params={"body": "tall_round", "roof": "cone", "accents": ["windows", "door"]})
    wall_m = S(wall, 0.66, sss=0.06)
    s2["_wall"], s2["_anims"] = wall_m, bd.anims
    body = H.make_body("tall_round", 2, z0, wall_m, rng)
    trim_m = S(trim, 0.6)
    top = H.make_roof("cone", body, S(H.P.mix_hex(roof, trim, 0.55), 0.62), trim_m, accent, s2, rng)
    H.accents(s2, bd, body, rng, {"trim": trim_m, "frame": S(trim, 0.55)}, top, z0)
    glass = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([glass], 2.4, amp=0.25))
    # sails on a hub facing the camera: 4 sails -> 1/4 turn per loop
    zh = body.H * 0.82
    p, rot, n = body.frame(-45, zh, 0.12)
    m = Matrix.Translation(p) @ rot
    pv = axis_pivot("SailPiv", m)
    parts = [W.rcyl("HubCap", 0.07, 0.1, 0.03, (0, 0, 0), gold(), segs=24)]
    parts[0].matrix_world = m @ Matrix.Translation((0, 0, -0.02))
    sail_m = S("#FFF8F1", 0.7)
    for k in range(4):
        a = TAU * k / 4 + math.pi / 4
        R = Matrix.Rotation(a, 4, "Z")
        arm = K.box(f"SailArm{k}", (0.78, 0.035, 0.035), (0, 0, 0), wood_dark(), bevel=0.01)
        arm.matrix_world = m @ R @ Matrix.Translation((0.39, 0, 0.04))
        parts.append(arm)
        sail = K.box(f"Sail{k}", (0.56, 0.2, 0.012), (0, 0, 0), sail_m, bevel=0.004)
        sail.matrix_world = m @ R @ Matrix.Translation((0.46, 0.12, 0.05))
        parts.append(sail)
        for j in range(4):
            lat = K.box(f"Lattice{k}{j}", (0.012, 0.2, 0.02), (0, 0, 0), wood(), bevel=0.003)
            lat.matrix_world = m @ R @ Matrix.Translation((0.22 + 0.16 * j, 0.12, 0.06))
            parts.append(lat)
    K.parent(parts, pv)
    bd.anims.append(spin([pv], turns=0.25, axis=2))
    # clockwork gears on the side wall
    for k, (sl, z, r, t, turns) in enumerate(((10, 0.55, 0.12, 10, 0.1), (28, 0.76, 0.08, 8, -0.125))):
        gp, grot, gn = body.frame(sl, z, 0.0)
        gm = Matrix.Translation(gp) @ grot
        gpv = axis_pivot(f"GearPiv{k}", gm)
        gparts = gear(f"Gear{k}", r, t, 0.03, gold())
        for o in gparts:
            place(o, gm)
        K.parent(gparts, gpv)
        bd.anims.append(spin([gpv], turns=turns, axis=2))
    for i, (x, y) in enumerate(((0.75, -0.55), (-0.65, -0.7), (0.7, 0.75))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=665 + i)


@builder("rainbow_slide")
def rainbow_slide(spec, bd, rng):
    z0 = ground(spec, seed=671)
    # cloud-topped tower with a ladder at the back
    tower = Vector((-0.45, 0.4, 0))
    for sx in (-1, 1):
        for sy in (-1, 1):
            K.tube(f"Leg{sx}{sy}", [(tower.x + 0.18 * sx, tower.y + 0.18 * sy, z0),
                                    (tower.x + 0.18 * sx, tower.y + 0.18 * sy, z0 + 0.82)], 0.022, S("#FFF8F1", 0.6), res=2)
    K.box("Deck", (0.46, 0.46, 0.05), (tower.x, tower.y, z0 + 0.82), wood(), bevel=0.015)
    K.blob("TopCloud", [((tower.x + 0.15 * math.cos(a), tower.y + 0.15 * math.sin(a), z0 + 0.92), 0.09) for a in
                        np.linspace(0, TAU, 7)[:-1] if math.cos(a - 5.5) < 0.6], V("#FFFFFF", 0.9), res=0.016, smooth=4)
    for k in range(6):
        z = z0 + 0.12 + 0.13 * k
        a = Vector((tower.x - 0.28, tower.y + 0.1, z))
        K.tube(f"Rung{k}", [tuple(a - AX * 0.12), tuple(a + AX * 0.12)], 0.01, wood_dark(), res=1)
    for sgn in (-1, 1):
        a = Vector((tower.x - 0.28, tower.y + 0.1, 0)) + AX * (0.12 * sgn)
        K.tube(f"LadderRail{sgn}", [(a.x, a.y, z0), (a.x, a.y, z0 + 0.86)], 0.014, wood_dark(), res=2)
    # rainbow chute: parallel coloured tubes following an S-curve to the front
    path = [Vector((tower.x + 0.2, tower.y - 0.2, z0 + 0.86)), Vector((0.05, -0.05, z0 + 0.62)),
            Vector((0.42, -0.1, z0 + 0.34)), Vector((0.6, -0.45, z0 + 0.12)), Vector((0.62, -0.72, z0 + 0.08))]
    cols = ["#F7A8B8", "#FBC99A", "#F8E4A8", "#A6D8C2", "#9DB7EA", "#C9B8F0"]
    from mathutils.geometry import interpolate_bezier
    dense = []
    for i in range(len(path) - 1):
        a, b = path[i], path[i + 1]
        h1 = a + (b - a) * 0.35
        h2 = b - (b - a) * 0.35
        seg = interpolate_bezier(a, h1, h2, b, 8)
        dense += list(seg[:-1])
    dense.append(path[-1])
    for k, col in enumerate(cols):
        off = (k - 2.5) * 0.045
        pts = []
        for i, p in enumerate(dense):
            d = dense[min(i + 1, len(dense) - 1)] - dense[max(i - 1, 0)]
            d.z = 0
            side = Vector((-d.y, d.x, 0)).normalized()
            pts.append(tuple(p + side * off + Vector((0, 0, 0.02 * abs(k - 2.5) ** 1.5))))
        K.smooth_tube(f"Band{k}", pts, 0.026, S(col, 0.5, coat=0.3), res=3)
    K.blob("Landing", [((0.66, -0.8, z0 + 0.05), 0.13, (1.4, 1.2, 0.55))], V("#FFFFFF", 0.9), res=0.016, smooth=4)
    # flag on the tower and sparkles along the slide
    K.tube("FlagPole", [(tower.x + 0.18, tower.y + 0.18, z0 + 0.82), (tower.x + 0.18, tower.y + 0.18, z0 + 1.35)], 0.01,
           MET("#FFF8F1", 0.4), res=2)
    fm = basis(AX, -SIDE, UP, (tower.x + 0.18, tower.y + 0.18, z0 + 1.33))
    flag_ob, fanim = cloth("Flag", 0.24, 0.14, S("#F7A8B8", 0.6), fm, nx=12, ny=6, amp=0.03)
    bd.anims.append(fanim)
    obs, anim = K.motes("SlideMote", (0.3, -0.2, z0 + 0.2), 0.4, 0.8, k=8, r=0.012, hex_="#FFF6D0", strength=3.0)
    bd.anims.append(anim)
    for i, (x, y) in enumerate(((0.75, 0.55), (-0.8, -0.6))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=675 + i)


@builder("bubble_machine")
def bubble_machine(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=681)
    bm = S("#BFE6D2", 0.5, coat=0.3)
    W.rcyl("MBody", 0.24, 0.42, 0.06, (0, 0.05, z0), bm, bulge=0.02, segs=48)
    W.lathe("Funnel", [(0.05, 0), (0.08, 0.1), (0.14, 0.2), (0.15, 0.22), (0.13, 0.21), (0.05, 0.06)], 32,
            S("#F8E4A8", 0.5), (-0.05, 0.1, z0 + 0.42))
    for k in range(3):
        W.torus(f"Band{k}", 0.245, 0.01, gold(), segs=48).location = (0, 0.05, z0 + 0.1 + 0.12 * k)
    # wand nozzle toward the camera with a ring
    nz = Vector((0, 0.05, z0 + 0.28)) + SIDE * 0.24
    K.smooth_tube("Nozzle", [tuple(nz - SIDE * 0.05), tuple(nz + SIDE * 0.08), tuple(nz + SIDE * 0.12 + Vector((0, 0, 0.06)))],
                  0.03, S("#F4B6C8", 0.5))
    ring = W.torus("WandRing", 0.07, 0.012, S("#F4B6C8", 0.5), segs=32)
    ring.location = nz + SIDE * 0.14 + Vector((0, 0, 0.12))
    ring.rotation_euler = (math.radians(90), 0, math.radians(45))
    film = W.rcyl("Film", 0.065, 0.002, 0.001, (0, 0, 0), bubble_mat(), segs=32)
    film.location = ring.location
    film.rotation_euler = (math.radians(90), 0, math.radians(45))
    # gear on the +x side, crank on top
    p, rot, n = Body("round", (0, 0.05, 0), z0, 0.42, R=0.25).frame(-8, 0.25, 0.0)
    gm = Matrix.Translation(p) @ rot
    gpv = axis_pivot("GearPiv", gm)
    gparts = gear("Gear", 0.1, 10, 0.03, gold())
    for o in gparts:
        place(o, gm)
    K.parent(gparts, gpv)
    bd.anims.append(spin([gpv], turns=0.1, axis=2))
    # bubbles out of the ring, drifting up and away
    obs, anim = floaters("Bubble", tuple(ring.location), 0.12, 0.85, bubble_mat(), k=8, r=0.04, seed=683)
    bd.anims.append(anim)
    for k, (x, y) in enumerate(((-0.3, -0.25), (0.3, 0.3))):
        bush(f"Bush{k}", (x, y, z0 + 0.03), r=0.07, seed=685 + k)


@builder("balloon_dock")
def balloon_dock(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=691)
    # round wooden dock
    W.rcyl("Dock", 0.8, 0.08, 0.03, (0, 0, z0), wood(), segs=64)
    for k in range(16):
        a = TAU * k / 16
        K.box(f"DockPlank{k}", (0.78, 0.012, 0.012), (0.39 * math.cos(a), 0.39 * math.sin(a), z0 + 0.081), wood_dark(),
              bevel=0.003, rot=(0, 0, math.degrees(a)))
    for k in range(6):
        a = TAU * k / 6 + 0.3
        x, y = 0.95 * math.cos(a), 0.95 * math.sin(a)
        W.rcyl(f"Bollard{k}", 0.05, 0.22, 0.02, (x, y, z0), wood_dark(), segs=20)
    for k, (x, y) in enumerate(((0.6, -0.75), (0.85, -0.45))):
        K.blob(f"Sandbag{k}", [((x, y, z0 + 0.05), 0.07, (1.3, 1.0, 0.8))], V("#E8D4B0", 0.6), res=0.01, smooth=2)
    pv = K.pivot("BalloonPiv", (0, 0, z0 + 0.2))
    parts = []
    # wicker basket
    zb = z0 + 0.12
    parts.append(W.lathe("Basket", [(0, 0), (0.24, 0), (0.28, 0.32), (0.3, 0.34), (0.28, 0.35), (0.25, 0.33), (0, 0.04)], 40,
                         S("#E2C9A8", 0.85, bump=1.0), (0, 0, zb)))
    rim = W.torus("BasketRim", 0.29, 0.025, S("#C9A184", 0.8), segs=40)
    rim.location = (0, 0, zb + 0.34)
    parts.append(rim)
    # envelope with stripes
    ze = z0 + 1.45
    segs = 16
    prof = [(0.12, -0.55), (0.22, -0.45), (0.38, -0.3), (0.55, -0.12), (0.7, 0.08), (0.78, 0.25), (0.76, 0.4),
            (0.66, 0.52), (0.48, 0.6), (0.26, 0.64), (0.0, 0.66)]
    env = W.lathe("Envelope", prof, segs * 4, None, (0, 0, ze))
    env.data.materials.append(S("#FCE1D3", 0.6))
    env.data.materials.append(S("#F4B6C8", 0.6))
    env.data.materials.append(S("#FFF6EC", 0.6))
    for p in env.data.polygons:
        k = int(((math.atan2(p.center.y, p.center.x) + TAU) % TAU) / (TAU / segs))
        p.material_index = 2 if p.center.z > 0.5 else k % 2
    K.soften(env, bevel=0, sub=1)
    parts.append(env)
    band = W.torus("EnvBand", 0.785, 0.02, gold(), segs=64)
    band.location = (0, 0, ze + 0.25)
    parts.append(band)
    for k in range(8):
        a = TAU * k / 8
        parts.append(K.tube(f"Rope{k}", [(0.27 * math.cos(a), 0.27 * math.sin(a), zb + 0.34),
                                         (0.21 * math.cos(a), 0.21 * math.sin(a), ze - 0.46)], 0.005, S("#E8D4B0", 0.85),
                            res=1))
    # burner flame (warm glow)
    W.rcyl("Burner", 0.06, 0.06, 0.02, (0, 0, ze - 0.62), MET("#B9A6C9", 0.4), segs=20)
    f, fm = flame("Flame", (0, 0, ze - 0.58), s=1.6, bd=bd)
    glow_in = W.torus("MouthGlow", 0.13, 0.02, None, segs=32)
    glow_in.location = (0, 0, ze - 0.54)
    gm = G("#FFC98A", 2.0, base="#FFE4C0", tag="BalloonIn")
    glow_in.data.materials.append(gm)
    K.mark_emit(glow_in)
    parts += [_obj("Burner"), f, glow_in]
    K.parent(parts, pv)
    bd.anims.append(K.bob([pv], amp=0.05))
    bd.anims.append(K.breathe([gm], 2.0, amp=0.4, cycles=2))
    # tether ropes from the bollards
    for k in (0, 2, 4):
        a = TAU * k / 6 + 0.3
        K.tube(f"Tether{k}", [(0.95 * math.cos(a), 0.95 * math.sin(a), z0 + 0.2), (0.28 * math.cos(a), 0.28 * math.sin(a),
                                                                                   zb + 0.3)], 0.006,
               S("#E8D4B0", 0.85), res=1)
    fp = basis(AX, -SIDE, UP, (1.1, -0.2, z0 + 0.9))
    K.tube("FlagPole", [(1.1, -0.2, z0), (1.1, -0.2, z0 + 0.92)], 0.014, wood_dark(), res=2)
    flag_ob, fanim = cloth("Flag", 0.3, 0.18, S("#F4B6C8", 0.6), fp, nx=12, ny=6, amp=0.035)
    bd.anims.append(fanim)
    lantern("DockLamp", (-0.95, -0.6, z0), bd, s=1.4)
    for i, (x, y) in enumerate(((1.2, 0.9), (-1.2, 0.6), (-0.4, -1.2))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.12, seed=695 + i)


@builder("music_box")
def music_box(spec, bd, rng):
    z0 = ground(spec, seed=701)
    bm = S("#C9B8F0", 0.5, coat=0.3)
    K.box("Box", (0.5, 0.4, 0.22), (0, 0.04, z0 + 0.13), bm, bevel=0.03, rot=(0, 0, 45))
    for z in (0.04, 0.23):
        K.box(f"BoxTrim{z}", (0.52, 0.42, 0.02), (0, 0.04, z0 + z), gold(), bevel=0.008, rot=(0, 0, 45))
    K.box("Velvet", (0.44, 0.34, 0.01), (0, 0.04, z0 + 0.245), V("#F4D7E5", 0.7), bevel=0.004, rot=(0, 0, 45))
    # open lid hinged at the back edge, with a mirror
    hinge = Vector((0, 0.04, z0 + 0.24)) - SIDE * 0.2
    lid = K.box("Lid", (0.5, 0.04, 0.4), (0, 0, 0), bm, bevel=0.02)
    mir = K.box("Mirror", (0.38, 0.01, 0.28), (0, 0, 0), K.frosted_glass("BMirror", "#F2F0FF", rough=0.02, milk=0.0),
                bevel=0.003)
    lm = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(45), 4, "Z") @ Matrix.Rotation(math.radians(-12), 4, "X")
    lid.matrix_world = lm @ Matrix.Translation((0, 0.02, 0.2))
    mir.matrix_world = lm @ Matrix.Translation((0, -0.004, 0.2))
    # spinning dancer star on a pedestal: one turn per loop
    sm = G("#FFF1B8", 3.6, base="#FFF8E0", tag="Dancer")
    pv = K.pivot("DancerPiv", (0, 0.04, z0 + 0.25))
    ped = W.rcyl("Pedestal", 0.05, 0.06, 0.01, (0, 0.04, z0 + 0.25), gold(), segs=24)
    star = K.star_mesh("DancerStar", 0.1, sm, points=5, inner=0.5, depth=0.35)
    star.location = (0, 0.04, z0 + 0.42)
    star.rotation_euler = (math.radians(90), 0, 0)
    skirt = W.lathe("Skirt", [(0, 0), (0.06, -0.01), (0.04, 0.03), (0, 0.04)], 24, S("#F4B6C8", 0.6), (0, 0.04, z0 + 0.31))
    K.mark_emit(star)
    K.parent([ped, star, skirt], pv)
    bd.anims.append(spin([pv], turns=1.0, axis=2))
    bd.anims.append(K.breathe([sm], 3.6, amp=0.25, cycles=2))
    # winding key on the side
    km = Matrix.Translation(Vector((0, 0.04, z0 + 0.12)) + AX * 0.26) @ basis(-SIDE, UP, AX, (0, 0, 0))
    kpv = axis_pivot("KeyPiv", km)
    key_parts = [K.tube("KeyShaft", [tuple(km @ Vector((0, 0, 0))), tuple(km @ Vector((0, 0, 0.08)))], 0.012, gold(), res=2)]
    for sgn in (-1, 1):
        lobe = W.torus(f"KeyLobe{sgn}", 0.03, 0.01, gold(), segs=20)
        lobe.matrix_world = km @ Matrix.Translation((0.035 * sgn, 0, 0.09)) @ Matrix.Rotation(math.radians(90), 4, "X")
        key_parts.append(lobe)
    K.parent(key_parts, kpv)
    bd.anims.append(spin([kpv], turns=0.5, axis=2))
    nm = G("#E6DAFF", 2.4, tag="Note")
    notes = [note(f"Note{k}", (0.15 * math.cos(k * 2.2), 0.04 + 0.12 * math.sin(k * 2.2), z0 + 0.3), nm) for k in range(4)]
    K.mark_emit([c for pv in notes for c in pv.children])
    bd.anims.append(rise(notes, 0.75, z0 + 0.32, wobble=0.06))
    tufts("Tuft", [(0.36, -0.34, z0), (-0.36, 0.34, z0)], bd, seed=703)


@builder("carousel")
def carousel(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=711)
    R = 1.05
    W.rcyl("Base", R + 0.08, 0.1, 0.03, (0, 0, z0), S("#F3E9DC", 0.7), segs=72)
    top = K.pivot("TopPiv", (0, 0, z0))
    parts = []
    plat = W.lathe("Platform", [(0, 0), (R, 0), (R, 0.06), (0, 0.06)], 72, None, (0, 0, z0 + 0.1))
    plat.data.materials.append(S("#FFF1F4", 0.6))
    plat.data.materials.append(S("#F4B6C8", 0.6))
    for p in plat.data.polygons:
        k = int(((math.atan2(p.center.y, p.center.x) + TAU) % TAU) / (TAU / 12))
        p.material_index = k % 2
    parts.append(plat)
    parts.append(W.rcyl("Pole", 0.09, 1.55, 0.02, (0, 0, z0 + 0.16), gold(), segs=32))
    parts.append(W.rcyl("Core", 0.28, 0.5, 0.04, (0, 0, z0 + 0.16), S("#FFF8F1", 0.6), segs=48))
    # striped canopy (12 stripes) with scalloped edge and warm bulbs
    can = W.lathe("Canopy", [(0, 0.55), (0.2, 0.5), (0.7, 0.24), (R + 0.12, 0.0), (R + 0.14, -0.03)], 72, None,
                  (0, 0, z0 + 1.55))
    can.data.materials.append(S("#F4B6C8", 0.6))
    can.data.materials.append(S("#FFF8F1", 0.6))
    for p in can.data.polygons:
        k = int(((math.atan2(p.center.y, p.center.x) + TAU) % TAU) / (TAU / 12))
        p.material_index = k % 2
    K.soften(can, bevel=0, sub=1)
    parts.append(can)
    bm = G(glow_hex, 4.0, tag="CarBulb")
    bulbs = []
    for k in range(24):
        a = TAU * (k + 0.5) / 24
        sc = geo.uv_sphere(f"Scallop{k}", r=0.07, seg=12, rings=6, loc=((R + 0.12) * math.cos(a), (R + 0.12) * math.sin(a),
                                                                       z0 + 1.52))
        sc.data.materials.append(S("#F4B6C8" if k % 2 else "#FFF8F1", 0.6))
        parts.append(sc)
        if k % 2 == 0:
            # hangs below and outside the scallops, so the canopy never hides it
            b = geo.uv_sphere(f"CarBulb{k}", r=0.045, seg=16, rings=8, loc=((R + 0.15) * math.cos(a),
                                                                             (R + 0.15) * math.sin(a), z0 + 1.425))
            b.data.materials.append(bm)
            bulbs.append(b)
    # a glowing ring around the core lights the platform from the middle
    halo = geo.torus("CoreHalo", 0.29, 0.022, (0, 0, z0 + 0.6)) if hasattr(geo, "torus") else K.tube(
        "CoreHalo", [(0.295 * math.cos(TAU * i / 48), 0.295 * math.sin(TAU * i / 48), z0 + 0.6) for i in range(49)], 0.022, bm, res=3)
    if not halo.data.materials:
        halo.data.materials.append(bm)
    bulbs.append(halo)
    parts += bulbs
    finial = geo.uv_sphere("Finial", r=0.06, seg=16, rings=8, loc=(0, 0, z0 + 2.12))
    finial.data.materials.append(gold())
    parts.append(finial)
    K.mark_emit(bulbs)
    bd.anims.append(K.breathe([bm], 4.0, amp=0.3, cycles=2))
    K.parent(parts, top)
    # six identical cloud seats; their bob depends on world angle so the loop
    # (top turns 1/6) stays seamless
    seats = []
    sm = G("#FFE3A0", 2.6, tag="CarStar")
    bd.anims.append(K.breathe([sm], 2.6, amp=0.25, cycles=1))
    for k in range(6):
        a = TAU * k / 6
        sp = K.pivot(f"SeatPiv{k}", (0.72 * math.cos(a), 0.72 * math.sin(a), z0))
        x, y = 0.72 * math.cos(a), 0.72 * math.sin(a)
        rod = K.tube(f"Rod{k}", [(x, y, z0 + 0.1), (x, y, z0 + 1.5)], 0.014, gold(), res=2)
        seat = K.blob(f"CloudSeat{k}", [((x, y, z0 + 0.55), 0.13), ((x + 0.08 * math.cos(a + 1.6), y + 0.08 * math.sin(a + 1.6),
                                                                      z0 + 0.6), 0.1),
                                        ((x - 0.08 * math.cos(a + 1.6), y - 0.08 * math.sin(a + 1.6), z0 + 0.6), 0.1)],
                      V("#FFFFFF", 0.9), res=0.018, smooth=4)
        st = K.star_mesh(f"SeatStar{k}", 0.065, sm, points=5, inner=0.5, depth=0.4)
        K.mark_emit([st])
        st.location = (x, y, z0 + 0.74)
        st.rotation_euler = (math.radians(90), 0, a + math.pi / 2)
        K.parent([seat, st], sp)
        K.parent([sp, rod], top)
        seats.append((sp, a))

    def turn(ph):
        top.rotation_euler = (0, 0, TAU * ph / 6)
        for sp, a in seats:
            wa = a + TAU * ph / 6
            sp.location = (0.72 * math.cos(a), 0.72 * math.sin(a), z0 + 0.08 * math.cos(3 * wa))
    bd.anims.append(turn)
    for i, a in enumerate((0.4, 2.5, 4.4)):
        bush(f"Bush{i}", (1.35 * math.cos(a), 1.35 * math.sin(a), z0 + 0.04), r=0.12, seed=715 + i)


@builder("kite_stand")
def kite_stand(spec, bd, rng):
    z0 = ground(spec, seed=721)
    wm = wood()
    for sgn in (-1, 1):
        p = AX * (0.12 * sgn)
        K.tube(f"StandLeg{sgn}", [(p.x, p.y, z0), (0, 0, z0 + 0.42)], 0.02, wm, res=2)
    reel = W.rcyl("Reel", 0.06, 0.06, 0.015, (0, 0, 0), S("#F8E4A8", 0.6), segs=24)
    reel.matrix_world = basis(AX, UP, SIDE, (0, 0, z0 + 0.42)) @ Matrix.Translation((0, 0, -0.03))
    # the kite flies up and back, string to the reel
    kp = Vector((-0.1, 0.12, z0 + 0.86))
    pv = K.pivot("KitePiv", tuple(kp))
    kite = K.star_mesh("Kite", 0.17, S("#9DB7EA", 0.6), points=4, inner=0.62, depth=0.12)
    kite.location = kp
    face_cam(kite)
    star = K.star_mesh("KiteStar", 0.06, S("#F8E4A8", 0.5), points=5, inner=0.5, depth=0.3)
    star.location = kp + SIDE * 0.02
    face_cam(star)

    def tail_path(t):
        return kp + Vector((0.02 * math.sin(3 * t), 0, -0.15 - 0.4 * t)) + AX * (0.05 * t)
    tail, tanim = ribbon("KiteTail", tail_path, 0.02, S("#F4B6C8", 0.6), n=20, amp=0.03, cycles=1)
    bows = []
    for k in range(3):
        b = K.blob(f"TailBow{k}", [((0, 0, 0), 0.02, (1.6, 0.6, 0.8))], S(("#F8E4A8", "#A6D8C2", "#C9B8F0")[k], 0.6),
                   res=0.006, smooth=2)
        b.location = tail_path(0.25 + 0.3 * k)
        bows.append(b)
    K.parent([kite, star, tail] + bows, pv)
    bd.anims.append(tanim)
    string = K.tube("String", [(0, 0, z0 + 0.42), tuple(kp + Vector((0, 0, -0.12)))], 0.0025, S("#FFF8F1", 0.6), res=1)

    def flutter(ph):
        pv.rotation_euler = (math.radians(5) * math.sin(TAU * ph), math.radians(4) * math.sin(TAU * (2 * ph) + 0.5), 0)
        pv.location = kp + Vector((0.02 * math.sin(TAU * ph), 0, 0.03 * math.sin(TAU * ph + 1.0)))
    bd.anims.append(flutter)
    tufts("Tuft", [(0.32, -0.3, z0), (-0.3, -0.34, z0), (0.3, 0.32, z0)], bd, seed=723)
    bush("Bush0", (0.3, 0.05, z0 + 0.03), r=0.07, seed=724)
