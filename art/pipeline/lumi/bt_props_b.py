"""Builders: observatory, rest spots and lighting."""
import math

import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import palette as P
from . import world as W
from .bt_common import (GOLD, LEAF, Body, G, MET, S, V, aurora_mat, book, bush, cloth, door, face_cam, finial_star,
                        flame, floaters, gold, ground, lantern, leafy, plank_deck, ribbon, rock_ring, spin, steps_from,
                        stone, window, wood, wood_dark)
from .building_types import builder, pal

TAU = math.tau
AX = Vector((1, 1, 0)).normalized()      # screen-horizontal
SIDE = Vector((1, -1, 0)).normalized()   # toward the camera


def _stars_twinkle(bd, name, center, radius, height, k=6, r=0.04, seed=5):
    rng = np.random.default_rng(seed)
    stars, items = [], []
    for i in range(k):
        m = G(("#FFF1B8", "#CFE7FF", "#FFD6EE")[i % 3], 4.0, tag=f"{name}{i % 3}")
        st = K.star_mesh(f"{name}{i}", r * rng.uniform(0.7, 1.2), m, points=5, inner=0.48, depth=0.35)
        a = rng.uniform(0, TAU)
        st.location = (center[0] + radius * math.cos(a), center[1] + radius * math.sin(a),
                       center[2] + rng.uniform(0, height))
        face_cam(st)
        stars.append(st)
        items.append((st, m))
    K.mark_emit(stars)
    uniq = {}
    for st, m in items:
        uniq.setdefault(m.name, (st, m))
    bd.anims.append(K.twinkle(list(uniq.values()), 4.0, amp=0.55))
    bd.anims.append(K.bob(stars, amp=0.02, offset_step=0.27))
    return stars


def _brass_telescope(name, base, length, r, pitch_deg, yaw_deg):
    """Telescope tube with rings, eyepiece and lens cap, on a pivot."""
    pv = K.pivot(name + "Piv", base)
    br = MET("#E8C27A", 0.3)
    tube_m = S("#9DB7EA", 0.45, coat=0.3)
    parts = [W.rcyl(name + "Tube", r, length, 0.02, (0, 0, 0), tube_m, taper=-0.25, segs=32)]
    for k, z in enumerate((0.05, length * 0.5, length - 0.04)):
        t = W.torus(f"{name}Ring{k}", r * (1.05 + 0.25 * z / length), 0.012, br, segs=32)
        t.location = (0, 0, z)
        parts.append(t)
    parts.append(W.rcyl(name + "Eye", r * 0.45, 0.12, 0.01, (0, 0, -0.1), br, segs=20))
    lens = W.rcyl(name + "Lens", r * 1.2, 0.012, 0.004, (0, 0, length), S("#DDF0FF", 0.12, coat=0.6), segs=32)
    parts.append(lens)
    xf = Matrix.Translation(base) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Z") @ \
        Matrix.Rotation(math.radians(pitch_deg), 4, "Y")
    for o in parts:
        o.matrix_world = xf @ o.matrix_basis
    K.parent(parts, pv)
    return pv, lens


# ============================================================ observatory
@builder("observatory")
def observatory(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=201)
    R, H = 1.05, 0.95
    W.rcyl("Body", R, H, 0.08, (0, 0.05, z0), S(wall, 0.64, sss=0.05), segs=96)
    body = Body("round", (0, 0.05, 0), z0, H, R=R)
    trim_m = S(trim, 0.55)
    glass = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([glass], 2.4, amp=0.25))
    for i, sl in enumerate((-110, -10, 25, -150)):
        window(body, f"Win{i}", sl, 0.45, 0.1, 0.12, trim_m, glass)
    door(body, "Door", -55, "#A6D8C2", trim_m, w=0.3, h=0.52)
    steps_from(body, -55, z0)
    band = W.torus("Band", R + 0.01, 0.04, trim_m, segs=96)
    band.location = (0, 0.05, z0 + H)
    # rotating dome with a glowing slit and the big telescope
    dome_piv = K.pivot("DomePiv", (0, 0.05, z0 + H))
    Rd = R * 1.02
    verts, faces = [], []
    segs, rings = 96, 16
    for j in range(rings + 1):
        phi = j / rings * math.pi / 2
        for i in range(segs):
            th = TAU * i / segs
            verts.append((Rd * math.cos(phi) * math.cos(th), 0.05 + Rd * math.cos(phi) * math.sin(th),
                          z0 + H + Rd * 0.9 * math.sin(phi)))
    slit_c, slit_w = math.radians(-45), 0.17
    for j in range(rings):
        for i in range(segs):
            th = TAU * (i + 0.5) / segs
            d = (th - slit_c + math.pi) % TAU - math.pi
            if abs(d) < slit_w and j >= 2:
                continue
            a, b = j * segs + i, j * segs + (i + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    dome = W.mesh_from("Dome", verts, faces, S("#E4E1F5", 0.5, coat=0.15, shade_hex="#8C86C9"))
    sol = dome.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.04
    for k in range(12):
        a = TAU * k / 12
        if abs((a - slit_c + math.pi) % TAU - math.pi) < slit_w + 0.12:
            continue
        pts = [(Rd * 1.01 * math.cos(p) * math.cos(a), 0.05 + Rd * 1.01 * math.cos(p) * math.sin(a),
                z0 + H + Rd * 0.91 * math.sin(p)) for p in np.linspace(0, 1.45, 10)]
        K.tube(f"DomeRib{k}", pts, 0.014, trim_m, res=2)
    inner = G("#FFE6B0", 2.2, base="#FFF1D2", tag="Slit")
    din = W.lathe("DomeInner", [(Rd * 0.9 * math.cos(p), Rd * 0.8 * math.sin(p)) for p in
                                np.linspace(0, math.pi / 2, 10)], 48, inner, (0, 0.05, z0 + H))
    K.mark_emit(din)
    tpv, lens = _brass_telescope("Scope", Vector((0, 0.05, z0 + H + 0.35)), 1.15, 0.12, 50, -45)
    K.parent([dome, tpv] + [o for o in _objs("DomeRib")], dome_piv)

    def turn(ph):
        dome_piv.rotation_euler = (0, 0, math.radians(14) * math.sin(TAU * ph))
    bd.anims.append(turn)
    bd.anims.append(K.breathe([inner], 2.2, amp=0.2))
    _stars_twinkle(bd, "ObsStar", (0.2, 0.0, z0 + H + 1.3), 1.0, 0.5, k=7, r=0.06)
    for i, (x, y) in enumerate(((1.15, -1.0), (-1.1, -1.0), (1.2, 0.7))):
        bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.12, seed=205 + i)


def _obj(name):
    import bpy
    return bpy.data.objects[name]


def _objs(prefix):
    import bpy
    return [o for o in bpy.data.objects if o.name.startswith(prefix)]


@builder("telescope_deck")
def telescope_deck(spec, bd, rng):
    z0 = ground(spec, seed=211)
    zd = z0 + 0.14
    for sx in (-1, 1):
        for sy in (-1, 1):
            K.box(f"Leg{sx}{sy}", (0.08, 0.08, 0.16), (0.68 * sx, 0.68 * sy, z0 + 0.07), wood_dark(), bevel=0.02)
    plank_deck("Plank", -0.78, 0.78, -0.78, 0.78, zd, wood(), along="x", rng=rng)
    rm = wood_dark()
    for k, (a, b) in enumerate((((-0.78, 0.78), (0.78, 0.78)), ((-0.78, -0.78), (-0.78, 0.78)))):
        p, q = Vector((*a, zd + 0.3)), Vector((*b, zd + 0.3))
        K.tube(f"Rail{k}", [tuple(p), tuple(q)], 0.018, rm, res=2)
        for i in range(6):
            r = p.lerp(q, i / 5)
            K.tube(f"Baluster{k}{i}", [(r.x, r.y, zd), tuple(r)], 0.012, rm, res=2)
    # tripod + brass telescope that sweeps the sky
    base = Vector((0.12, 0.1, zd + 0.55))
    br = MET("#E8C27A", 0.3)
    for k in range(3):
        a = TAU * k / 3 + 0.4
        K.tube(f"Tripod{k}", [tuple(base), (base.x + 0.25 * math.cos(a), base.y + 0.25 * math.sin(a), zd)], 0.014, br,
               res=2)
    tpv, lens = _brass_telescope("Scope", base, 0.6, 0.065, 60, -30)

    def sweep(ph):
        tpv.rotation_euler = (0, 0, math.radians(20) * math.sin(TAU * ph))
    bd.anims.append(sweep)
    # chart table with a star map
    K.box("Table", (0.3, 0.22, 0.03), (-0.45, -0.3, zd + 0.33), wood(), bevel=0.01, rot=(0, 0, 45))
    K.tube("TableLeg", [(-0.45, -0.3, zd), (-0.45, -0.3, zd + 0.32)], 0.02, wood_dark(), res=2)
    K.box("Map", (0.24, 0.17, 0.006), (-0.45, -0.3, zd + 0.35), S("#EAF0FF", 0.8), bevel=0.002, rot=(0, 0, 40))
    # lamp post at the corner
    lp = Vector((0.66, -0.66, zd))
    K.tube("LampPost", [tuple(lp), tuple(lp + Vector((0, 0, 0.6)))], 0.02, MET("#8C86C9", 0.45), res=2)
    lantern("DeckLamp", (lp.x, lp.y, zd + 0.6), bd, s=1.0)
    _stars_twinkle(bd, "DeckStar", (0.3, 0.2, zd + 1.0), 0.6, 0.3, k=4)
    bush("Bush0", (-0.8, 0.85, z0 + 0.05), r=0.1, seed=214)


@builder("orrery")
def orrery(spec, bd, rng):
    z0 = ground(spec, seed=221)
    st = stone("#F3EAE0")
    W.lathe("Pedestal", [(0, 0), (0.42, 0), (0.42, 0.06), (0.3, 0.12), (0.16, 0.2), (0.12, 0.45), (0.2, 0.5),
                         (0.22, 0.54), (0, 0.54)], 64, st, (0, 0.05, z0))
    zc = z0 + 0.95
    K.tube("Axis", [(0, 0.05, z0 + 0.54), (0, 0.05, zc)], 0.02, gold(), res=3)
    sun_m = G("#FFD58A", 5.0, base="#FFE9B8", tag="Sun")
    sun = geo.uv_sphere("Sun", r=0.13, seg=32, rings=16, loc=(0, 0.05, zc))
    sun.data.materials.append(sun_m)
    K.mark_emit(sun)
    bd.anims.append(K.breathe([sun_m], 5.0, amp=0.15))
    planets = [(0.32, 0.045, "#9DB7EA", 3, 1 / 3, False), (0.5, 0.06, "#F4B6C8", 2, -0.5, True),
               (0.68, 0.05, "#A6D8C2", 4, 0.25, False), (0.84, 0.065, "#C9B8F0", 2, 0.5, True)]
    for k, (r, pr, col, cnt, turns, ringed) in enumerate(planets):
        zk = zc - 0.02 * k
        orbit = W.torus(f"Orbit{k}", r, 0.006, gold(), segs=96)
        orbit.location = (0, 0.05, zk)
        pv = K.pivot(f"OrbPiv{k}", (0, 0.05, zc))
        pm = G(col, 1.2, base=col, tag=f"Pl{k}") if k % 2 else S(col, 0.5, coat=0.2)
        parts = []
        for j in range(cnt):
            a = TAU * j / cnt + k * 0.7
            x, y = r * math.cos(a), 0.05 + r * math.sin(a)
            parts.append(K.tube(f"Arm{k}{j}", [(0, 0.05, zk), (x, y, zk)], 0.006, gold(), res=1))
            pl = geo.uv_sphere(f"Planet{k}{j}", r=pr, seg=24, rings=12, loc=(x, y, zk))
            pl.data.materials.append(pm)
            parts.append(pl)
            if ringed:
                ring = W.torus(f"PlRing{k}{j}", pr * 1.7, 0.008, gold(), segs=40)
                ring.location = (x, y, zk)
                ring.rotation_euler = (math.radians(25), 0, a)
                parts.append(ring)
            if k % 2:
                K.mark_emit(pl)
        K.parent(parts, pv)
        bd.anims.append(spin([pv], turns=turns, axis=2))
    obs, anim = K.motes("OrrMote", (0, 0.05, z0 + 0.6), 0.6, 0.7, k=8, hex_="#FFF1C4", strength=4.0)
    bd.anims.append(anim)
    for i, (x, y) in enumerate(((0.75, -0.7), (-0.75, -0.55), (0.7, 0.7))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=225 + i)


@builder("dial")
def dial(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=231)
    st = stone("#EEEAF8")
    W.lathe("Pillar", [(0, 0), (0.2, 0), (0.2, 0.05), (0.11, 0.1), (0.09, 0.42), (0.14, 0.46), (0, 0.46)], 48, st,
            (0, 0, z0))
    plate = W.rcyl("Plate", 0.3, 0.04, 0.012, (0, 0, z0 + 0.46), S("#F8F4FF", 0.5), segs=64)
    plate.rotation_euler = (math.radians(-12), math.radians(12), 0)
    rune_m = G("#CFE0FF", 2.4, base="#E8F0FF", tag="Rune")
    ring = W.torus("RuneRing", 0.26, 0.01, rune_m, segs=64)
    ring.location = (0, 0, z0 + 0.505)
    ring.rotation_euler = plate.rotation_euler
    K.mark_emit(ring)
    for k in range(12):
        a = TAU * k / 12
        tk = K.star_mesh(f"Numeral{k}", 0.018, rune_m if k % 3 == 0 else S("#8C86C9", 0.5), points=4, inner=0.4,
                         depth=0.2)
        tk.location = (0.21 * math.cos(a), 0.21 * math.sin(a), z0 + 0.51 + 0.04 * math.sin(a))
        if k % 3 == 0:
            K.mark_emit(tk)
    cm = G("#FFF0B8", 2.6, base="#FFF7DA", tag="Gnomon")
    gn = W.crescent("Gnomon", 0.16, cm, thick=0.3)
    gn.location = (0, 0, z0 + 0.66)
    gn.rotation_euler = (0, math.radians(-15), math.radians(45))
    K.mark_emit(gn)
    bd.anims.append(K.breathe([rune_m], 2.4, amp=0.35))
    bd.anims.append(K.breathe([cm], 2.6, amp=0.2, offset=1.5))
    moon = geo.uv_sphere("LittleMoon", r=0.05, seg=24, rings=12, loc=(0.15, -0.15, z0 + 0.95))
    moon.data.materials.append(G("#FFF6DA", 2.0, base="#FFFBEF", tag="Moon"))
    K.mark_emit(moon)
    bd.anims.append(K.bob([moon], amp=0.03))
    rock_ring("Stones", (0, 0, 0), 0.34, 7, z0, r=0.06, seed=232)


@builder("vane")
def vane(spec, bd, rng):
    z0 = ground(spec, seed=241)
    pm = MET("#8C86C9", 0.4)
    K.tube("Pole", [(0, 0, z0), (0, 0, z0 + 0.95)], 0.022, pm, res=3)
    W.lathe("PoleBase", [(0, 0), (0.12, 0), (0.1, 0.06), (0.04, 0.1), (0, 0.1)], 32, stone(), (0, 0, z0))
    # compass cross with letter knobs
    for k in range(4):
        a = TAU * k / 4
        K.tube(f"Cross{k}", [(0, 0, z0 + 0.75), (0.2 * math.cos(a), 0.2 * math.sin(a), z0 + 0.75)], 0.008, gold(), res=2)
        kn = geo.uv_sphere(f"Knob{k}", r=0.025, seg=12, rings=6, loc=(0.2 * math.cos(a), 0.2 * math.sin(a), z0 + 0.75))
        kn.data.materials.append(S(("#F4B6C8", "#A6D8C2", "#F8E4A8", "#C9B8F0")[k], 0.5))
    pv = K.pivot("VanePiv", (0, 0, z0 + 0.95))
    arrow = K.tube("Arrow", [(-0.26, 0, z0 + 0.95), (0.22, 0, z0 + 0.95)], 0.01, gold(), res=2)
    tail = K.star_mesh("Fletch", 0.06, gold(), points=4, inner=0.4, depth=0.25)
    tail.location = (-0.27, 0, z0 + 0.95)
    tail.rotation_euler = (math.radians(90), 0, 0)
    cm = G("#FFF1B8", 4.0, base="#FFF8E0", tag="Comet")
    comet = K.star_mesh("Comet", 0.08, cm, points=5, inner=0.5, depth=0.4)
    comet.location = (0.27, 0, z0 + 0.95)
    comet.rotation_euler = (math.radians(90), 0, 0)
    am = aurora_mat("BCometTail", colors=("#FFF1B8", "#CFE7FF", "#FFD6EE"), strength=3.0)
    tail_pts = []

    def path(t):
        return Vector((0.27 - 0.5 * t, 0.06 * math.sin(math.pi * t), z0 + 0.92 + 0.03 * t))
    tail_ob, tail_anim = ribbon("CometTail", path, 0.08, am, n=20, amp=0.01)
    K.mark_emit([comet, tail_ob])
    K.parent([arrow, tail, comet, tail_ob], pv)
    bd.anims.append(tail_anim)
    bd.anims.append(K.sway([pv], deg=35, axis=2))
    bd.anims.append(K.breathe([cm], 4.0, amp=0.2))
    bush("Bush0", (0.25, -0.25, z0 + 0.03), r=0.08, seed=243)
    bush("Bush1", (-0.28, 0.2, z0 + 0.03), r=0.07, seed=244)


@builder("globe")
def globe(spec, bd, rng):
    z0 = ground(spec, seed=251)
    W.lathe("Stand", [(0, 0), (0.2, 0), (0.2, 0.04), (0.1, 0.1), (0.05, 0.3), (0.08, 0.34), (0, 0.34)], 48,
            stone("#EEEAF8"), (0, 0, z0))
    zc = z0 + 0.66
    core_m = S("#4F4A8E", 0.5, coat=0.2, shade_hex="#2C2A5A")
    core = geo.uv_sphere("StarGlobe", r=0.17, seg=40, rings=20, loc=(0, 0, zc))
    core.data.materials.append(core_m)
    dots = []
    dm = G("#FFF1B8", 4.0, tag="GlobeDot")
    # 4-fold symmetric star field: the quarter-turn loop is seamless
    quad = [(rng.uniform(-0.9, 0.9), rng.uniform(0, TAU / 4), 0.008 + 0.006 * (k % 3)) for k in range(7)]
    for q in range(4):
        for k, (u, v, r) in enumerate(quad):
            v2 = v + q * TAU / 4
            p = Vector((math.sqrt(1 - u * u) * math.cos(v2), math.sqrt(1 - u * u) * math.sin(v2), u)) * 0.172
            d = geo.uv_sphere(f"GDot{q}_{k}", r=r, seg=8, rings=4, loc=tuple(p + Vector((0, 0, zc))))
            d.data.materials.append(dm)
            dots.append(d)
    K.mark_emit(dots)
    gp = K.pivot("GlobePiv", (0, 0, zc))
    K.parent([core] + dots, gp)
    bd.anims.append(spin([gp], turns=0.25, axis=2))
    bd.anims.append(K.breathe([dm], 4.0, amp=0.4, cycles=2))
    rings = []
    for k, (r, tilt) in enumerate(((0.25, 0), (0.28, 60), (0.31, -50))):
        rg = W.torus(f"Armil{k}", r, 0.012, gold(), segs=64)
        rg.location = (0, 0, zc)
        rg.rotation_euler = (math.radians(tilt), math.radians(20 * k), 0)
        rings.append(rg)
    K.tube("Meridian", [(0.33 * math.cos(a), 0, zc + 0.33 * math.sin(a)) for a in np.linspace(-1.2, 1.2 + math.pi, 30)],
           0.01, gold(), res=2)
    _stars_twinkle(bd, "GlobeStar", (0, 0, zc + 0.1), 0.38, 0.35, k=5, r=0.03)


@builder("hourglass")
def hourglass(spec, bd, rng):
    z0 = ground(spec, seed=261)
    g = gold()
    for k, z in enumerate((0.0, 0.84)):
        W.rcyl(f"Cap{k}", 0.26, 0.06, 0.02, (0, 0, z0 + z), S("#C9B8F0", 0.55), segs=48)
        t = W.torus(f"CapTrim{k}", 0.26, 0.014, g, segs=48)
        t.location = (0, 0, z0 + z + 0.03)
    for k in range(3):
        a = TAU * k / 3 + 0.3
        K.tube(f"Post{k}", [(0.21 * math.cos(a), 0.21 * math.sin(a), z0 + 0.06),
                            (0.21 * math.cos(a), 0.21 * math.sin(a), z0 + 0.84)], 0.015, g, res=3)
    glass = K.frosted_glass("BHourGlass", "#EEF4FF", rough=0.1, milk=0.06)
    prof = [(0.03, 0)] + [(0.035 + 0.13 * math.sin(math.pi * t) ** 0.8, 0.39 * t) for t in np.linspace(0.05, 1, 10)]
    W.lathe("BulbLow", [(0, 0.06)] + [(r, z + 0.06) for r, z in prof[::-1]][::-1], 40, glass, (0, 0, z0))
    up = [(r, 0.84 - z) for r, z in prof]
    W.lathe("BulbUp", up + [(0, 0.84)], 40, glass, (0, 0, z0))
    sand_m = G("#FFE9A8", 1.6, base="#FFF0C8", tag="Sand")
    W.lathe("SandLow", [(0, 0.07), (0.13, 0.07), (0.1, 0.12), (0.03, 0.17), (0, 0.18)], 32, sand_m, (0, 0, z0))
    W.lathe("SandUp", [(0, 0.5), (0.12, 0.6), (0.1, 0.66), (0, 0.67)], 32, sand_m, (0, 0, z0))
    K.mark_emit([_obj("SandLow"), _obj("SandUp")])
    # falling star sand grains through the neck
    grains = []
    for k in range(8):
        gr = geo.uv_sphere(f"Grain{k}", r=0.009, seg=8, rings=4)
        gr.data.materials.append(sand_m)
        grains.append(gr)
    K.mark_emit(grains)

    def fall(ph):
        for k, gr in enumerate(grains):
            t = (ph * 2 + k / len(grains)) % 1.0
            gr.location = (0.004 * math.sin(k), 0, z0 + 0.48 - 0.3 * t)
    bd.anims.append(fall)
    bd.anims.append(K.breathe([sand_m], 1.6, amp=0.3))
    _stars_twinkle(bd, "HgStar", (0, 0, z0 + 0.5), 0.34, 0.5, k=5, r=0.03)


@builder("meteor_net")
def meteor_net(spec, bd, rng):
    z0 = ground(spec, seed=271)
    wm = wood()
    tops = []
    for sgn in (-1, 1):
        p = AX * (0.72 * sgn)
        K.smooth_tube(f"Pole{sgn}", [(p.x, p.y, z0), (p.x, p.y, z0 + 0.8), (p.x - AX.x * 0.05 * sgn, p.y - AX.y * 0.05 * sgn,
                                                                        z0 + 1.3)], 0.035, wm)
        tops.append(Vector((p.x - AX.x * 0.05 * sgn, p.y - AX.y * 0.05 * sgn, z0 + 1.25)))
        orb = geo.uv_sphere(f"PoleStar{sgn}", r=0.04, seg=16, rings=8, loc=(tops[-1].x, tops[-1].y, z0 + 1.33))
        orb.data.materials.append(gold())
    # sagging net (grid of cords) between the poles
    net_piv = K.pivot("NetPiv", tuple((tops[0] + tops[1]) / 2))
    cords = []
    nm = S("#FFF4E6", 0.8)
    rows, cols_ = 5, 9
    pts = {}
    for i in range(cols_ + 1):
        u = i / cols_
        for j in range(rows + 1):
            v = j / rows
            p = tops[0].lerp(tops[1], u) + SIDE * (0.32 * (v - 0.5)) + Vector((0, 0, -0.5 * math.sin(math.pi * u)
                                                                                 * (0.6 + 0.4 * math.sin(math.pi * v))))
            pts[i, j] = tuple(p)
    for j in range(rows + 1):
        cords.append(K.tube(f"NetRow{j}", [pts[i, j] for i in range(cols_ + 1)], 0.005, nm, res=1))
    for i in range(cols_ + 1):
        cords.append(K.tube(f"NetCol{i}", [pts[i, j] for j in range(rows + 1)], 0.005, nm, res=1))
    stars = []
    items = []
    for k, (i, j) in enumerate(((3, 2), (5, 3), (6, 2), (4, 4))):
        m = G(("#FFF1B8", "#FFD6EE", "#CFE7FF", "#FFF1B8")[k], 4.0, tag=f"Caught{k}")
        st = K.star_mesh(f"Caught{k}", 0.07, m, points=5, inner=0.48, depth=0.4)
        st.location = Vector(pts[i, j]) + Vector((0, 0, 0.06))
        face_cam(st)
        stars.append(st)
        items.append((st, m))
    K.mark_emit(stars)
    K.parent(cords + stars, net_piv)
    bd.anims.append(K.sway([net_piv], deg=3, axis=0))
    bd.anims.append(K.twinkle(items, 4.0, amp=0.5))
    for sgn in (-1, 1):
        for k in range(2):
            a = TAU * (k + 0.5) / 2
            K.tube(f"Guy{sgn}{k}", [tuple(tops[(sgn + 1) // 2] + Vector((0, 0, -0.4))),
                                    tuple(AX * (0.72 * sgn) + SIDE * (0.3 * (1 if k else -1)) + Vector((0, 0, z0)))],
                   0.004, nm, res=1)
    # a basket of collected stars
    bp = Vector((0.2, -0.45, z0))
    W.lathe("StarBasket", [(0, 0), (0.1, 0), (0.14, 0.12), (0.13, 0.13), (0, 0.03)], 24, S("#E2C9A8", 0.85, bump=0.9),
            tuple(bp))
    sm = G("#FFF1B8", 3.0, tag="Basket")
    bs = []
    for k in range(3):
        st = K.star_mesh(f"BasketStar{k}", 0.04, sm, points=5, inner=0.5, depth=0.4)
        st.location = (bp.x + 0.04 * math.cos(k * 2), bp.y + 0.04 * math.sin(k * 2), z0 + 0.14)
        face_cam(st)
        bs.append(st)
    K.mark_emit(bs)
    bd.anims.append(K.breathe([sm], 3.0, amp=0.3))
    for i, (x, y) in enumerate(((-0.4, -0.6), (0.62, 0.35))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=275 + i)


# ============================================================ rest
@builder("bench")
def bench(spec, bd, rng):
    kind = spec.get("params", {}).get("kind", "cloud")
    z0 = ground(spec, seed=281)
    rot = 45
    if kind == "cloud":
        wm = wood()
        for sgn in (-1, 1):
            p = AX * (0.3 * sgn)
            K.smooth_tube(f"Leg{sgn}", [(p.x, p.y, z0), (p.x, p.y, z0 + 0.22), (p.x - SIDE.x * 0.02, p.y - SIDE.y * 0.02,
                                                                             z0 + 0.3)], 0.025, MET("#F8F2EA", 0.45))
            K.smooth_tube(f"Arm{sgn}", [(p.x + SIDE.x * 0.1, p.y + SIDE.y * 0.1, z0 + 0.22),
                                        (p.x, p.y, z0 + 0.36), (p.x - SIDE.x * 0.12, p.y - SIDE.y * 0.12, z0 + 0.4)],
                          0.02, MET("#F8F2EA", 0.45))
        for k in range(4):
            off = SIDE * (0.09 - 0.06 * k)
            K.box(f"Slat{k}", (0.72, 0.05, 0.03), (off.x, off.y, z0 + 0.23), wm, bevel=0.01, rot=(0, 0, rot))
        for k in range(3):
            off = -SIDE * 0.13
            K.box(f"Back{k}", (0.72, 0.03, 0.05), (off.x, off.y, z0 + 0.34 + 0.08 * k), wm, bevel=0.01,
                  rot=(0, 0, rot))
        cush = K.blob("CloudCushion", [((AX.x * u, AX.y * u, z0 + 0.3), 0.11) for u in (-0.2, 0, 0.2)] +
                      [((AX.x * u - SIDE.x * 0.1, AX.y * u - SIDE.y * 0.1, z0 + 0.42), 0.09) for u in (-0.12, 0.12)],
                      V("#FFFFFF", sheen=0.9), res=0.02, smooth=4)

        def breathe_c(ph):
            s = 1 + 0.03 * math.sin(TAU * ph)
            cush.scale = (s, s, 1 + 0.05 * math.sin(TAU * ph))
        bd.anims.append(breathe_c)
        bush("Bush0", tuple(AX * 0.42 - SIDE * 0.18 + Vector((0, 0, z0 + 0.04))), r=0.09, seed=283)
        bush("Bush1", tuple(-AX * 0.42 - SIDE * 0.15 + Vector((0, 0, z0 + 0.04))), r=0.08, seed=284)
    else:  # reading nook: puffy armchair, side table, lamp, books
        cm = V("#C9B8F0", sheen=0.75)
        K.blob("ChairSeat", [((0, 0.05, z0 + 0.16), 0.2, (1.1, 1.0, 0.6))], cm, res=0.02, smooth=4)
        K.blob("ChairBack", [((-0.12, 0.17, z0 + 0.34), 0.18, (0.9, 0.5, 1.1))], cm, res=0.02, smooth=4)
        for sgn in (-1, 1):
            K.blob(f"ChairArm{sgn}", [((0.14 * sgn - 0.05, 0.14 * sgn * -1 + 0.05, z0 + 0.25), 0.08, (1.2, 0.8, 0.9))], cm,
                   res=0.015, smooth=3)
        K.blob("Pillow", [((0.02, 0.06, z0 + 0.3), 0.07, (1.0, 0.5, 0.9))], V("#F8E4A8", 0.7), res=0.012, smooth=3)
        tp = Vector((0.28, -0.25, z0))
        W.lathe("SideTable", [(0, 0), (0.08, 0), (0.03, 0.04), (0.025, 0.3), (0.13, 0.31), (0.13, 0.34), (0, 0.34)], 32,
                wood(), tuple(tp))
        for k in range(3):
            book(f"TBook{k}", (tp.x, tp.y, z0 + 0.36 + 0.03 * k), (0, 0, 20 * k), ("#F4B6C8", "#9DB7EA", "#A6D8C2")[k],
                 s=0.6)
        lantern("NookLamp", (tp.x + 0.03, tp.y + 0.05, z0 + 0.44), bd, s=0.8)
        # open book on the seat with a fluttering page
        pm = S("#FFF8EC", 0.8)
        bp = Vector((0.05, 0.0, z0 + 0.3))
        for sgn in (-1, 1):
            K.box(f"OpenPg{sgn}", (0.07, 0.1, 0.006), tuple(bp + AX * (0.036 * sgn)), pm, bevel=0.002, rot=(0, 0, 45))
        pv = K.pivot("NPagePiv", tuple(bp))
        pg = K.box("NFlutter", (0.065, 0.095, 0.004), tuple(bp + AX * 0.033 + Vector((0, 0, 0.004))), pm, bevel=0.001,
                   rot=(0, 0, 45))
        K.parent([pg], pv)

        def flutter(ph):
            pv.rotation_euler = (math.radians(60) * (0.5 - 0.5 * math.cos(TAU * ph)) * 0.7,
                                 -math.radians(60) * (0.5 - 0.5 * math.cos(TAU * ph)) * 0.7, 0)
        bd.anims.append(flutter)
        K.blob("Rug", [((0.05, -0.05, z0 + 0.0), 0.3, (1.2, 1.0, 0.05))], V("#F4CDBB", 0.6), res=0.02, smooth=2)


@builder("hammock")
def hammock(spec, bd, rng):
    z0 = ground(spec, seed=291)
    anchors = []
    for sgn in (-1, 1):
        p = AX * (0.7 * sgn) + SIDE * 0.1
        K.smooth_tube(f"Trunk{sgn}", [(p.x, p.y, z0 - 0.02), (p.x + 0.02, p.y, z0 + 0.5), (p.x, p.y + 0.02, z0 + 0.95)],
                      0.07, S("#B08A74", 0.85, shade_hex="#6E5148", bump=0.8), taper=[1.4, 1.0, 0.8])
        cl = leafy(f"Canopy{sgn}", [((p.x, p.y, z0 + 1.1), 0.3), ((p.x + 0.15, p.y, z0 + 1.0), 0.2),
                                    ((p.x - 0.12, p.y + 0.1, z0 + 1.05), 0.2)], hex_="#9CCF6A", flowers=15,
                   seed=292 + sgn)
        pv = K.pivot(f"CanPiv{sgn}", (p.x, p.y, z0 + 0.8))
        K.parent([cl], pv)
        bd.anims.append(K.sway([pv], deg=1.5, axis=0, offset_step=0.3))
        anchors.append(Vector((p.x, p.y, z0 + 0.62)))
    # striped hammock: cloth mesh hung between the trunks, swinging
    hp = K.pivot("HamPiv", tuple((anchors[0] + anchors[1]) / 2))
    nx, ny = 18, 6
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            pos = anchors[0].lerp(anchors[1], 0.12 + 0.76 * u) + SIDE * (0.22 * (v - 0.5) * math.sin(math.pi * u) ** 0.5)
            pos.z -= 0.28 * math.sin(math.pi * u) + 0.06 * math.sin(math.pi * v) * math.sin(math.pi * u)
            verts.append(tuple(pos))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    ham = W.mesh_from("Hammock", verts, faces, None)
    m1, m2 = V("#A6D8C2", 0.5), V("#FFF8F1", 0.5)
    ham.data.materials.append(m1)
    ham.data.materials.append(m2)
    for k, p in enumerate(ham.data.polygons):
        p.material_index = (k % nx) // 2 % 2
    sol = ham.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.012
    sd = ham.modifiers.new("sub", "SUBSURF")
    sd.levels = sd.render_levels = 1
    ropes = []
    for sgn, a in ((-1, anchors[0]), (1, anchors[1])):
        end = Vector(verts[0 if sgn < 0 else nx])
        for v in (0, ny):
            e = Vector(verts[v * (nx + 1) + (0 if sgn < 0 else nx)])
            ropes.append(K.tube(f"Rope{sgn}{v}", [tuple(a), tuple(e)], 0.005, S("#E8D4B0", 0.85), res=1))
    pillow = K.blob("HamPillow", [(tuple(anchors[0].lerp(anchors[1], 0.3) + Vector((0, 0, -0.2))), 0.06, (1.2, 0.8, 0.5))],
                    V("#F8E4A8", 0.7), res=0.012, smooth=3)
    K.parent([ham, pillow] + ropes, hp)
    bd.anims.append(K.sway([hp], deg=4, axis=0))
    for i, (x, y) in enumerate(((0.3, -0.75), (-0.5, 0.7))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=296 + i)


@builder("picnic")
def picnic(spec, bd, rng):
    z0 = ground(spec, seed=301)
    # checkered blanket: cloth with two materials, gentle ripple
    nx, ny = 12, 12
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            verts.append((-0.34 + 0.68 * i / nx, -0.34 + 0.68 * j / ny, 0))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    bl = W.mesh_from("Blanket", verts, faces, None)
    bl.data.materials.append(V("#F4B6C8", 0.5))
    bl.data.materials.append(V("#FFF8F1", 0.5))
    for k, p in enumerate(bl.data.polygons):
        i, j = k % nx, k // nx
        p.material_index = ((i // 2) + (j // 2)) % 2
    bl.location = (0, 0, z0 + 0.01)
    bl.rotation_euler = (0, 0, math.radians(12))
    sol = bl.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.008
    me = bl.data

    def ripple(ph):
        for j in range(ny + 1):
            for i in range(nx + 1):
                x, y = -0.34 + 0.68 * i / nx, -0.34 + 0.68 * j / ny
                edge = max(abs(x), abs(y)) / 0.34
                z = 0.012 * edge ** 3 * math.sin(TAU * ph + 6 * x + 4 * y)
                me.vertices[j * (nx + 1) + i].co = (x, y, z)
        me.update()
    bd.anims.append(ripple)
    # wicker basket with a lid and handle
    bp = Vector((-0.12, 0.12, z0 + 0.02))
    W.lathe("Basket", [(0, 0), (0.1, 0), (0.12, 0.1), (0.125, 0.11), (0, 0.11)], 32, S("#E2C9A8", 0.85, bump=1.0),
            tuple(bp))
    K.smooth_tube("BasketHandle", [tuple(bp + Vector((-0.1, 0, 0.1))), tuple(bp + Vector((0, 0, 0.24))),
                                   tuple(bp + Vector((0.1, 0, 0.1)))], 0.01, S("#D2B48E", 0.85))
    K.blob("BasketCloth", [(tuple(bp + Vector((0.02, -0.02, 0.12))), 0.06, (1.4, 1.0, 0.4))], V("#F4B6C8", 0.5),
           res=0.012, smooth=2)
    # plates with little cakes, cups
    for k, (x, y) in enumerate(((0.12, -0.1), (0.2, 0.12), (-0.05, -0.2))):
        W.rcyl(f"Plate{k}", 0.065, 0.012, 0.004, (x, y, z0 + 0.02), S("#FFFFFF", 0.4), segs=32)
        if k < 2:
            W.rcyl(f"Cake{k}", 0.035, 0.04, 0.01, (x, y, z0 + 0.03), S("#FFF1DC", 0.7), segs=24)
            W.rcyl(f"Icing{k}", 0.037, 0.012, 0.006, (x, y, z0 + 0.065), S(("#F4B6C8", "#C9B8F0")[k], 0.5), segs=24)
            b = geo.uv_sphere(f"Cherry{k}", r=0.012, seg=10, rings=6, loc=(x, y, z0 + 0.085))
            b.data.materials.append(S("#E9506F", 0.35, coat=0.3))
        else:
            W.lathe("Cup", [(0, 0), (0.025, 0), (0.035, 0.045), (0.032, 0.045), (0, 0.01)], 20, S("#FFFFFF", 0.4),
                    (x, y, z0 + 0.03))
    pet = S("#FFE99A", 0.5)
    obs, anim = floaters("Flutter", (0, 0, z0 + 0.15), 0.3, 0.35, pet, k=4, r=0.012, seed=31)
    bd.anims.append(anim)


@builder("swing")
def swing(spec, bd, rng):
    z0 = ground(spec, seed=311)
    wm = wood()
    for sgn in (-1, 1):
        top = AX * (0.33 * sgn) + Vector((0, 0, z0 + 1.0))
        for s2 in (-1, 1):
            foot = AX * (0.36 * sgn) + SIDE * (0.22 * s2) + Vector((0, 0, z0))
            K.tube(f"Leg{sgn}{s2}", [tuple(foot), tuple(top)], 0.025, wm, res=3)
    K.tube("Beam", [tuple(AX * -0.42 + Vector((0, 0, z0 + 1.0))), tuple(AX * 0.42 + Vector((0, 0, z0 + 1.0)))], 0.03,
           wood_dark(), res=3)
    pv = K.pivot("SwingPiv", (0, 0, z0 + 0.99))
    parts = []
    for sgn in (-1, 1):
        a = AX * (0.15 * sgn)
        parts.append(K.tube(f"Rope{sgn}", [(a.x, a.y, z0 + 0.99), (a.x, a.y, z0 + 0.32)], 0.006, S("#E8D4B0", 0.85),
                            res=1))
        flw = leafy(f"RopeFlowers{sgn}", [((a.x, a.y, z0 + 0.95), 0.03)], hex_=LEAF, flowers=200, seed=312 + sgn)
        parts.append(flw)
    seat = K.blob("CloudSeat", [((AX.x * u, AX.y * u, z0 + 0.3), 0.08) for u in (-0.12, 0, 0.12)], V("#FFFFFF", 0.9),
                  res=0.015, smooth=4)
    parts.append(seat)
    parts.append(K.box("SeatBoard", (0.34, 0.12, 0.025), (0, 0, z0 + 0.27), S(pal(spec)[1], 0.6), bevel=0.01,
                       rot=(0, 0, 45)))
    K.parent(parts, pv)

    def swing_anim(ph):
        a = math.radians(16) * math.sin(TAU * ph)
        pv.rotation_euler = (a * 0.7071, -a * 0.7071, 0)  # about the beam axis (1, -1)
    bd.anims.append(swing_anim)
    bush("Bush0", tuple(AX * 0.45 - SIDE * 0.3 + Vector((0, 0, z0 + 0.03))), r=0.07, seed=314)


@builder("hot_spring")
def hot_spring(spec, bd, rng):
    z0 = ground(spec, seed=321)
    R = 0.6
    W.rcyl("PoolBed", R + 0.05, 0.06, 0.02, (0, 0.05, z0 - 0.03), stone("#DCD3E6"), segs=64)
    wm = K.water("BSpring", "#C9D8F8", rings=8.0, strength=0.2)
    W.rcyl("Spring", R, 0.04, 0.012, (0, 0.05, z0 + 0.03), wm, segs=72)
    rock_ring("Rocks", (0, 0.05, 0), R + 0.07, 14, z0, r=0.13, hex_="#E4DCEC", seed=322)
    puffs, anim = K.smoke_puffs("Steam", (0.1, 0.0, z0 + 0.1), k=6, height=0.75, r=0.1, drift=(0.05, 0.02),
                                mat=V("#FFFFFF", 0.95))
    bd.anims.append(anim)
    puffs2, anim2 = K.smoke_puffs("Steam2", (-0.2, 0.25, z0 + 0.1), k=5, height=0.6, r=0.08, drift=(-0.04, 0.03),
                                  mat=V("#FFFFFF", 0.95))
    bd.anims.append(anim2)
    bd.anims.append(lambda ph: K.set_wave_phase(wm, ph))
    # stone lantern (glows) + towel + bucket
    lp = Vector((0.75, -0.6, z0))
    st = stone("#EEE6DE")
    W.rcyl("SLBase", 0.08, 0.06, 0.02, tuple(lp), st, segs=6)
    W.rcyl("SLPost", 0.04, 0.24, 0.01, tuple(lp + Vector((0, 0, 0.06))), st, segs=6)
    lg = G("#FFD9A0", 3.0, base="#FFE9C8", tag="SL")
    W.rcyl("SLLight", 0.07, 0.1, 0.02, tuple(lp + Vector((0, 0, 0.3))), lg, segs=6)
    W.lathe("SLRoof", [(0.13, 0), (0.1, 0.04), (0.03, 0.08), (0, 0.1)], 6, st, tuple(lp + Vector((0, 0, 0.4))))
    K.mark_emit(_obj("SLLight"))
    bd.anims.append(K.breathe([lg], 3.0, amp=0.2, cycles=2))
    K.blob("Towel", [((-0.55, -0.55, z0 + 0.13), 0.08, (1.3, 0.8, 0.35))], V("#F4B6C8", 0.6), res=0.012, smooth=3)
    W.lathe("Bucket", [(0, 0), (0.06, 0), (0.075, 0.1), (0, 0.1)], 20, wood(), (-0.75, 0.2, z0))
    duck = geo.uv_sphere("RubberStar", r=0.04, seg=16, rings=8, loc=(0.15, 0.25, z0 + 0.06), scale=(1, 1, 0.6))
    duck.data.materials.append(S("#F8E4A8", 0.4, coat=0.3))
    bd.anims.append(K.bob([duck], amp=0.008))
    for i, (x, y) in enumerate(((0.8, 0.55), (-0.75, -0.75))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=325 + i)


@builder("nap_pod")
def nap_pod(spec, bd, rng):
    z0 = ground(spec, seed=331)
    mm = MET("#D9D2F2", 0.45)
    K.smooth_tube("Stand", [(-0.3, 0.25, z0), (-0.32, 0.25, z0 + 0.6), (-0.2, 0.15, z0 + 1.08), (0.02, 0.0, z0 + 1.12)],
                  0.03, mm)
    W.rcyl("StandBase", 0.14, 0.04, 0.015, (-0.3, 0.25, z0), mm, segs=32)
    pv = K.pivot("PodPiv", (0.02, 0.0, z0 + 1.1))
    hang = K.tube("PodHang", [(0.02, 0.0, z0 + 1.1), (0.02, 0.0, z0 + 0.85)], 0.008, mm, res=2)
    # cocoon: egg with an opening toward the camera
    verts, faces = [], []
    segs, rings = 48, 18
    for j in range(rings + 1):
        v = j / rings
        z = 0.55 * (1 - v)
        r = 0.24 * math.sin(math.pi * (0.06 + 0.94 * v)) ** 0.8 * (1 - 0.2 * v)
        for i in range(segs):
            th = TAU * i / segs
            verts.append((0.02 + r * math.cos(th), r * math.sin(th), z0 + 0.3 + z))
    cut = math.radians(-45)
    for j in range(rings):
        for i in range(segs):
            th = TAU * (i + 0.5) / segs
            d = (th - cut + math.pi) % TAU - math.pi
            if abs(d) < 0.7 and 4 < j < rings - 4:
                continue
            a, b = j * segs + i, j * segs + (i + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    pod = W.mesh_from("Pod", verts, faces, V("#C9B8F0", 0.8))
    sol = pod.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.03
    sd = pod.modifiers.new("sub", "SUBSURF")
    sd.levels = sd.render_levels = 1
    inner_m = G("#FFE6B8", 1.4, base="#FFF4E0", tag="PodIn")
    glowb = geo.uv_sphere("PodGlow", r=0.12, seg=24, rings=12, loc=(0.02, 0.02, z0 + 0.6))
    glowb.data.materials.append(inner_m)
    pillow = K.blob("PodPillow", [((0.0, 0.03, z0 + 0.48), 0.1, (1.2, 1.0, 0.5))], V("#F8E4A8", 0.7), res=0.015, smooth=3)
    bulbs = []
    bm = G("#FFF1B8", 4.0, tag="PodBulb")
    for k in range(7):
        t = k / 6
        th = cut - 0.7 + 1.4 * t
        b = geo.uv_sphere(f"PodBulb{k}", r=0.012, seg=8, rings=4,
                          loc=(0.02 + 0.2 * math.cos(th), 0.2 * math.sin(th), z0 + 0.6 + 0.2 * math.sin(math.pi * t)))
        b.data.materials.append(bm)
        bulbs.append(b)
    K.mark_emit([glowb] + bulbs)
    K.parent([hang, pod, glowb, pillow] + bulbs, pv)
    bd.anims.append(K.sway([pv], deg=4, axis=0))
    bd.anims.append(K.breathe([inner_m], 1.4, amp=0.3))
    bd.anims.append(K.breathe([bm], 4.0, amp=0.4, cycles=2, offset=0.7))
    bush("Bush0", (0.3, -0.3, z0 + 0.03), r=0.08, seed=333)


@builder("cart")
def cart(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=341)
    body_m = S("#FFF1F4", 0.6)
    K.box("CartBody", (1.0, 0.5, 0.42), (0, 0.05, z0 + 0.38), body_m, bevel=0.05, rot=(0, 0, 45))
    K.box("Counter", (1.08, 0.58, 0.05), (0, 0.05, z0 + 0.62), S(trim, 0.55), bevel=0.02, rot=(0, 0, 45))
    for k in range(5):
        u = -0.4 + 0.2 * k
        p = AX * u + SIDE * 0.222
        K.box(f"Stripe{k}", (0.09, 0.01, 0.4), (p.x, p.y, z0 + 0.38), S(accent if k % 2 else "#FFFFFF", 0.6),
              bevel=0.004, rot=(0, 0, 45))
    for sgn in (-1, 1):
        wp = AX * (0.35 * sgn) + SIDE * 0.27 + Vector((0, 0, z0 + 0.17))
        wh = W.torus(f"Wheel{sgn}", 0.13, 0.025, wood_dark(), segs=40)
        wh.location = wp
        wh.rotation_euler = (math.radians(90), 0, math.radians(45))
        hub = geo.uv_sphere(f"Hub{sgn}", r=0.03, seg=12, rings=6, loc=tuple(wp + SIDE * 0.01))
        hub.data.materials.append(gold())
        for k in range(6):
            a = TAU * k / 6
            d = AX * (0.11 * math.cos(a)) + Vector((0, 0, 0.11 * math.sin(a)))
            K.tube(f"Spoke{sgn}{k}", [tuple(wp), tuple(wp + d)], 0.008, wood_dark(), res=1)
    # cakes on display
    for k in range(4):
        p = AX * (-0.33 + 0.22 * k) + SIDE * 0.08 + Vector((0, 0, z0 + 0.645))
        W.rcyl(f"Plate{k}", 0.07, 0.012, 0.004, tuple(p), S("#FFFFFF", 0.4), segs=24)
        W.rcyl(f"Cake{k}", 0.05, 0.07, 0.015, tuple(p + Vector((0, 0, 0.012))), S(("#FFE4EC", "#F8E4A8", "#E4F4EA",
                                                                                    "#EEE6FA")[k], 0.7), segs=24)
        W.rcyl(f"Cream{k}", 0.052, 0.02, 0.01, tuple(p + Vector((0, 0, 0.075))), S("#FFFFFF", 0.6), segs=24)
        st = geo.uv_sphere(f"Berry{k}", r=0.015, seg=10, rings=6, loc=tuple(p + Vector((0, 0, 0.105))))
        st.data.materials.append(S("#E9506F", 0.35, coat=0.3))
    # striped parasol that turns slowly
    pole_p = AX * 0.05 - SIDE * 0.14
    K.tube("ParasolPole", [(pole_p.x, pole_p.y, z0 + 0.6), (pole_p.x, pole_p.y, z0 + 1.32)], 0.014, gold(), res=2)
    pv = K.pivot("ParasolPiv", (pole_p.x, pole_p.y, z0 + 1.3))
    segs = 16
    prof = [(0, 0.2), (0.12, 0.17), (0.4, 0.06), (0.62, -0.04), (0.64, -0.06)]
    para = W.lathe("Parasol", prof, segs, None, (pole_p.x, pole_p.y, z0 + 1.12))
    para.data.materials.append(S(accent, 0.6))
    para.data.materials.append(S("#FFFFFF", 0.6))
    for p in para.data.polygons:
        k = int(((math.atan2(p.center.y, p.center.x) + TAU) % TAU) / (TAU / segs))
        p.material_index = k % 2
    K.soften(para, bevel=0, sub=1)
    sc = []
    for k in range(segs):
        a = TAU * (k + 0.5) / segs
        s = geo.uv_sphere(f"Fringe{k}", r=0.04, seg=10, rings=6, loc=(pole_p.x + 0.62 * math.cos(a),
                                                                       pole_p.y + 0.62 * math.sin(a), z0 + 1.05))
        s.data.materials.append(S(accent if k % 2 else "#FFFFFF", 0.6))
        sc.append(s)
    K.parent([para] + sc, pv)
    bd.anims.append(spin([pv], turns=2 / segs, axis=2))
    # string of bulbs along the counter
    bm = G(glow_hex, 4.0, tag="CartBulb")
    bulbs = []
    for k in range(7):
        u = -0.45 + 0.15 * k
        p = AX * u + SIDE * 0.28 + Vector((0, 0, z0 + 0.6 - 0.03 * math.sin(math.pi * k / 6)))
        b = geo.uv_sphere(f"CBulb{k}", r=0.03, seg=14, rings=6, loc=tuple(p))
        b.data.materials.append(bm)
        bulbs.append(b)
    K.mark_emit(bulbs)
    bd.anims.append(K.breathe([bm], 4.0, amp=0.35, cycles=2))
    lp = AX * 0.47 + SIDE * 0.06
    lantern("CartLamp", (lp.x, lp.y, z0 + 0.645), bd, hex_=glow_hex, s=1.2)
    gp = AX * -0.66 + SIDE * 0.42
    lantern("GroundLamp", (gp.x, gp.y, z0 + 0.02), None, hex_=glow_hex, s=1.6)
    for i, (x, y) in enumerate(((0.75, 0.5), (-0.7, -0.6))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=345 + i)


@builder("firepit")
def firepit(spec, bd, rng):
    z0 = ground(spec, seed=351)
    rock_ring("PitStones", (0, 0, 0), 0.22, 10, z0, r=0.07, hex_="#E2D8D0", seed=352, moss=False)
    W.rcyl("Ash", 0.18, 0.02, 0.01, (0, 0, z0), S("#8E7F86", 0.95), segs=32)
    logs = []
    for k in range(4):
        a = TAU * k / 4 + 0.4
        logs.append(K.smooth_tube(f"Log{k}", [(0.18 * math.cos(a), 0.18 * math.sin(a), z0 + 0.02),
                                              (0.02 * math.cos(a), 0.02 * math.sin(a), z0 + 0.12)], 0.028,
                                  S("#A98068", 0.85, bump=0.8)))
    emb = G("#FF9E6E", 3.0, base="#C87A5E", tag="Ember")
    W.rcyl("Embers", 0.1, 0.03, 0.012, (0, 0, z0 + 0.01), emb, segs=24)
    K.mark_emit(_obj("Embers"))
    for k in range(4):
        a = TAU * k / 4
        flame(f"Flame{k}", (0.04 * math.cos(a), 0.04 * math.sin(a), z0 + 0.06), s=1.6 - 0.25 * k, bd=bd, offset=k * 0.23)
    flame("FlameCore", (0, 0, z0 + 0.08), s=2.0, bd=bd, offset=0.6)
    obs, anim = K.motes("Spark", (0, 0, z0 + 0.15), 0.12, 0.6, k=8, r=0.01, hex_="#FFC98A", strength=6.0)
    bd.anims.append(anim)
    bd.anims.append(K.breathe([emb], 3.0, amp=0.3, cycles=3))
    for k in range(3):
        a = TAU * k / 3 + 1.0
        W.rcyl(f"Seat{k}", 0.075, 0.14, 0.02, (0.34 * math.cos(a), 0.34 * math.sin(a), z0), wood(), segs=24)
        K.blob(f"SeatCushion{k}", [((0.34 * math.cos(a), 0.34 * math.sin(a), z0 + 0.16), 0.065, (1, 1, 0.4))],
               V(("#F4B6C8", "#A6D8C2", "#C9B8F0")[k], 0.8), res=0.012, smooth=3)


# ============================================================ lighting
def _lamp_post(z0, h, hex_="#8C86C9", curve=False):
    pm = MET(hex_, 0.42)
    W.lathe("LampBase", [(0, 0), (0.12, 0), (0.12, 0.04), (0.07, 0.08), (0.04, 0.14), (0, 0.14)], 32,
            stone("#EEEAF8"), (0, 0, z0))
    if curve:
        pts = [(0, 0, z0 + 0.1), (0, 0, z0 + h * 0.8), (0.02, 0.02, z0 + h), (0.1, 0.1, z0 + h + 0.04),
               (0.17, 0.17, z0 + h - 0.02)]
        K.smooth_tube("LampPost", pts, 0.022, pm)
        return Vector((0.17, 0.17, z0 + h - 0.04)), pm
    K.tube("LampPost", [(0, 0, z0 + 0.1), (0, 0, z0 + h)], 0.024, pm, res=3)
    for k, z in enumerate((0.3, h - 0.05)):
        t = W.torus(f"PostRing{k}", 0.03, 0.01, pm, segs=20)
        t.location = (0, 0, z0 + z)
    return Vector((0, 0, z0 + h)), pm


@builder("lamp")
def lamp(spec, bd, rng):
    head = spec.get("params", {}).get("head", "star")
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=361)
    h = 0.92
    gm = G(glow_hex, 3.6, base="#FFF2D2", tag="Head")
    gbase = 3.6
    emit = []
    if head == "crescent":
        top, pm = _lamp_post(z0, h, curve=True)
        cm = G("#FFF0B8", 3.6, base="#FFF8E0", tag="Cres")
        pv = K.pivot("HeadPiv", tuple(top))
        cr = W.crescent("MoonHead", 0.13, cm, thick=0.3)
        cr.location = top + Vector((0, 0, -0.17))
        cr.rotation_euler = (0, 0, math.radians(45))
        K.tube("Hook", [tuple(top), tuple(top + Vector((0, 0, -0.05)))], 0.006, pm, res=1)
        st = K.star_mesh("HangStar", 0.03, cm, points=5, inner=0.5, depth=0.4)
        st.location = top + Vector((0.05, -0.05, -0.22))
        face_cam(st)
        K.parent([cr, st], pv)
        emit += [cr, st]
        bd.anims.append(K.sway([pv], deg=4, axis=0))
        gm = cm
    elif head in ("star", "moon_lantern"):
        top, pm = _lamp_post(z0, h, curve=True)
        parts, pv = lantern("Lantern", (top.x, top.y, top.z - 0.28), bd, hex_=glow_hex, s=1.4, hang=0.06)
        sm = G("#FFF0B8", 3.0, tag="LanStar")
        st = K.star_mesh("LanternStar", 0.05 if head == "star" else 0.04, sm, points=5, inner=0.5, depth=0.35)
        st.location = (top.x, top.y, top.z - 0.07)
        face_cam(st)
        emit.append(st)
        if head == "moon_lantern":
            cm = G("#FFF0B8", 2.6, base="#FFF8E0", tag="LCres")
            cr = W.crescent("LanternMoon", 0.06, cm, thick=0.3)
            cr.location = (top.x + 0.03, top.y - 0.03, top.z - 0.2)
            cr.rotation_euler = (0, 0, math.radians(45))
            emit.append(cr)
            K.parent([cr], pv)
            # sleepy "z" puffs drifting up
            obs, anim = floaters("Dream", (top.x, top.y, top.z - 0.1), 0.05, 0.35, G("#E4DEFF", 1.5, tag="Dream"), k=3,
                                 r=0.015, seed=4, emit=True)
            bd.anims.append(anim)
        K.parent([st], pv)
        bd.anims.append(K.breathe([sm], 3.0, amp=0.25))
        gm = None
    elif head == "jar":
        top, pm = _lamp_post(z0, h, curve=True)
        jp = Vector((top.x, top.y, top.z - 0.32))
        pv = K.pivot("JarPiv", tuple(top))
        glass = K.frosted_glass("BJar", "#EFFFF6", rough=0.1, milk=0.1)
        jar = W.lathe("Jar", [(0, 0), (0.08, 0), (0.1, 0.04), (0.1, 0.18), (0.06, 0.22), (0.06, 0.25), (0, 0.25)], 32,
                      glass, tuple(jp))
        lid = W.rcyl("JarLid", 0.068, 0.03, 0.01, tuple(jp + Vector((0, 0, 0.24))), MET("#E8C27A", 0.35), segs=24)
        hook = K.tube("JarHook", [tuple(top), tuple(jp + Vector((0, 0, 0.27)))], 0.005, pm, res=1)
        obs, anim = floaters("JarMote", (jp.x, jp.y, jp.z + 0.03), 0.06, 0.16, G("#E8FFB8", 6.0, tag="JarMote"), k=7,
                             r=0.014, seed=7, emit=True)
        K.parent([jar, lid, hook] + obs, pv)
        bd.anims.append(anim)
        bd.anims.append(K.sway([pv], deg=3, axis=0))
        core = geo.uv_sphere("JarCore", r=0.04, seg=16, rings=8, loc=tuple(jp + Vector((0, 0, 0.1))))
        core.data.materials.append(gm)
        K.parent([core], pv)
        emit.append(core)
    elif head == "crystal":
        top, pm = _lamp_post(z0, h - 0.1)
        cm = G("#BFE6FF", 2.8, base="#E6F6FF", tag="Crys")
        W.lathe("Cradle", [(0.03, 0), (0.1, 0.04), (0.12, 0.08), (0.1, 0.09), (0.03, 0.04)], 24, gold(), tuple(top))
        for k in range(5):
            a = TAU * k / 5
            tilt = 0.0 if k == 0 else 0.35
            cl = W.lathe(f"Crystal{k}", [(0, 0), (0.035, 0.02), (0.035, 0.18), (0, 0.27)], 6, cm,
                         (top.x + (0.0 if k == 0 else 0.04 * math.cos(a)), top.y + (0.0 if k == 0 else 0.04 * math.sin(a)),
                          top.z + 0.06))
            cl.rotation_euler = (tilt * math.sin(a), -tilt * math.cos(a), a)
            cl.scale = (1, 1, 1.4 if k == 0 else 0.8)
            for p in cl.data.polygons:
                p.use_smooth = False
            emit.append(cl)
        gm, gbase = cm, 2.8
    elif head == "mushroom":
        stem_m = S("#FFF6EC", 0.6)
        W.lathe("MushStem", [(0, 0), (0.09, 0), (0.07, 0.1), (0.055, 0.5), (0.065, 0.62), (0, 0.62)], 32, stem_m,
                (0, 0, z0))
        cap_m = M.mushroom_cap("BLampCap", "#F27C97", "#C2456A", "#FFF6EC")
        W.lathe("MushCap", [(0, 0), (0.3, -0.02), (0.31, 0.02), (0.26, 0.12), (0.15, 0.2), (0, 0.23)], 48, cap_m,
                (0, 0, z0 + 0.58))
        gills = W.lathe("Gills", [(0.05, 0), (0.29, -0.015), (0.0, 0.03)], 48, G("#FFE6B0", 3.0, base="#FFF1D2",
                                                                               tag="Gill"), (0, 0, z0 + 0.575))
        emit.append(gills)
        gm, gbase = _mat(gills), 3.0
        for k in range(3):
            a = TAU * k / 3 + 0.5
            W.lathe(f"MiniMush{k}", [(0, 0), (0.02, 0), (0.02, 0.06), (0.06, 0.06), (0.05, 0.09), (0, 0.1)], 16,
                    S(("#F4B6C8", "#C9B8F0", "#F8E4A8")[k], 0.6), (0.22 * math.cos(a), 0.22 * math.sin(a), z0))
    elif head == "paper":
        top, pm = _lamp_post(z0, h + 0.05)
        K.tube("Crossbar", [tuple(top + AX * -0.25 + Vector((0, 0, -0.04))), tuple(top + AX * 0.25 + Vector((0, 0, -0.04)))],
               0.012, wood_dark(), res=2)
        pivs = []
        cols = ["#FFC9B0", "#FFE4A0", "#F9C6DA"]
        for k, u in enumerate((-0.22, 0.0, 0.22)):
            hp = top + AX * u + Vector((0, 0, -0.04))
            pv = K.pivot(f"PaperPiv{k}", tuple(hp))
            pm2 = G(cols[k], 2.4, base=cols[k], tag=f"Paper{k}")
            lz = hp.z - (0.2 if k != 1 else 0.28)
            pap = W.lathe(f"Paper{k}", [(0.02, 0), (0.08, 0.03), (0.095, 0.09), (0.08, 0.15), (0.02, 0.18)], 24, pm2,
                          (hp.x, hp.y, lz - 0.09))
            ribs = []
            for j in range(4):
                rg = W.torus(f"PaperRib{k}{j}", (0.08, 0.095, 0.09, 0.075)[j], 0.004, wood_dark(), segs=24)
                rg.location = (hp.x, hp.y, lz - 0.09 + (0.03, 0.08, 0.1, 0.15)[j])
                ribs.append(rg)
            cord = K.tube(f"PaperCord{k}", [tuple(hp), (hp.x, hp.y, lz + 0.09)], 0.004, wood_dark(), res=1)
            K.parent([pap, cord] + ribs, pv)
            pivs.append(pv)
            emit.append(pap)
            bd.anims.append(K.breathe([pm2], 2.4, amp=0.2, offset=k))
        bd.anims.append(K.sway(pivs, deg=6, axis=0, offset_step=0.3))
        gm = None
    elif head == "orb":
        top, pm = _lamp_post(z0, h - 0.12)
        W.lathe("OrbCup", [(0.03, 0), (0.09, 0.03), (0.1, 0.06), (0.03, 0.03)], 24, gold(), tuple(top))
        glass = K.frosted_glass("BOrbGlass", "#F2EEFF", rough=0.08, milk=0.05)
        oc = Vector((top.x, top.y, top.z + 0.17))
        orb = geo.uv_sphere("OrbGlass", r=0.14, seg=40, rings=20, loc=tuple(oc))
        orb.data.materials.append(glass)
        am = aurora_mat("BOrbAurora", strength=3.4)
        for k in range(2):
            def path(t, k=k):
                a = TAU * t
                return Vector((oc.x + 0.09 * math.cos(a), oc.y + 0.09 * math.sin(a), oc.z - 0.05 + 0.03 * math.sin(3 * a + k)))
            rb, anim = ribbon(f"OrbAurora{k}", path, 0.07, am, n=36, amp=0.015, cycles=1)
            emit.append(rb)
            bd.anims.append(anim)
        core = geo.uv_sphere("OrbCore", r=0.03, seg=12, rings=6, loc=tuple(oc))
        core.data.materials.append(gm)
        emit.append(core)
    K.mark_emit(emit)
    if gm is not None:
        bd.anims.append(K.breathe([gm], gbase, amp=0.25, cycles=1))
    for i, (x, y) in enumerate(((0.22, -0.25), (-0.25, 0.2))):
        bush(f"Bush{i}", (x, y, z0 + 0.03), r=0.07, seed=365 + i)


def _mat(ob):
    return ob.data.materials[0]


@builder("light_arch")
def light_arch(spec, bd, rng):
    z0 = ground(spec, seed=371)
    pm = S("#FFF8F1", 0.6)
    for sgn in (-1, 1):
        p = AX * (0.34 * sgn)
        K.box(f"Post{sgn}", (0.07, 0.07, 0.8), (p.x, p.y, z0 + 0.4), pm, bevel=0.02, rot=(0, 0, 45))
        K.scatter(_obj(f"Post{sgn}"), "leaves", density=300, seed=372 + sgn, min_nz=-0.4, max_nz=0.4, noise_lo=0.45,
                  scale=(0.8, 1.1))
    pts = [tuple(AX * (0.34 * math.cos(a)) + Vector((0, 0, z0 + 0.8 + 0.3 * math.sin(a)))) for a in np.linspace(0, math.pi, 20)]
    K.smooth_tube("Arch", pts, 0.035, pm)
    bulbs, items = [], []
    cols = ["#FFE3A0", "#FFD0E4", "#D9E8FF"]
    for k in range(13):
        a = math.pi * (k + 0.5) / 13
        p = AX * (0.34 * math.cos(a)) + Vector((0, 0, z0 + 0.8 + 0.3 * math.sin(a))) + SIDE * 0.045
        m = G(cols[k % 3], 5.0, tag=f"Arch{k % 3}")
        b = geo.uv_sphere(f"ABulb{k}", r=0.027, seg=14, rings=6, loc=tuple(p))
        b.data.materials.append(m)
        bulbs.append(b)
        items.append((b, m))
    for sgn in (-1, 1):
        for k in range(4):
            p = AX * (0.34 * sgn) + SIDE * 0.045 + Vector((0, 0, z0 + 0.2 + 0.17 * k))
            m = G(cols[(k + 1) % 3], 5.0, tag=f"Arch{(k + 1) % 3}")
            b = geo.uv_sphere(f"PBulb{sgn}{k}", r=0.024, seg=14, rings=6, loc=tuple(p))
            b.data.materials.append(m)
            bulbs.append(b)
    K.mark_emit(bulbs)
    uniq = {}
    for b, m in items:
        uniq.setdefault(m.name, (b, m))
    bd.anims.append(K.twinkle(list(uniq.values()), 5.0, amp=0.45))
    K.tube("Wire", [tuple(Vector(p) + SIDE * 0.04 + Vector((0, 0, 0.015))) for p in pts], 0.004, MET("#B9A6C9", 0.5),
           res=1)
    bush("Bush0", tuple(AX * 0.38 - SIDE * 0.2 + Vector((0, 0, z0 + 0.03))), r=0.08, seed=375)
    bush("Bush1", tuple(-AX * 0.38 - SIDE * 0.2 + Vector((0, 0, z0 + 0.03))), r=0.07, seed=376)


@builder("candles")
def candles(spec, bd, rng):
    z0 = ground(spec, seed=381)
    st = stone("#F2E8DA")
    W.rcyl("Tier0", 0.36, 0.08, 0.02, (0, 0, z0), st, segs=48)
    W.rcyl("Tier1", 0.24, 0.08, 0.02, (0.02, 0.04, z0 + 0.08), st, segs=48)
    wax = S("#FFF6E8", 0.55, sss=0.3)
    spots = [(0.0, 0.04, 0.16, 0.34), (0.15, -0.05, 0.16, 0.22), (-0.12, 0.12, 0.16, 0.26), (0.26, -0.18, 0.08, 0.16),
             (-0.25, -0.15, 0.08, 0.2), (0.05, -0.27, 0.08, 0.12), (-0.05, 0.3, 0.08, 0.14)]
    for k, (x, y, zb, h) in enumerate(spots):
        r = 0.04 if h > 0.2 else 0.032
        W.rcyl(f"Candle{k}", r, h, 0.012, (x, y, z0 + zb), wax, segs=24)
        for j in range(2):
            a = rng.uniform(0, TAU)
            K.blob(f"Drip{k}{j}", [((x + r * math.cos(a), y + r * math.sin(a), z0 + zb + h - 0.03), 0.012, (0.8, 0.8, 2.2))],
                   wax, res=0.004, smooth=2)
        K.tube(f"Wick{k}", [(x, y, z0 + zb + h), (x, y, z0 + zb + h + 0.02)], 0.003, S("#5E4B6E", 0.8), res=1)
        flame(f"Flame{k}", (x, y, z0 + zb + h + 0.02), s=0.6, bd=bd, offset=k * 0.17)
    holder = W.torus("Holder", 0.05, 0.01, gold(), segs=24)
    holder.location = (0.0, 0.04, z0 + 0.17)
    obs, anim = K.motes("CandleMote", (0, 0, z0 + 0.4), 0.2, 0.4, k=5, r=0.008, hex_="#FFE1A8", strength=5.0)
    bd.anims.append(anim)
    for i, (x, y) in enumerate(((0.3, 0.25), (-0.3, -0.3))):
        bush(f"Bush{i}", (x, y, z0 + 0.03), r=0.06, seed=385 + i)


@builder("lighthouse")
def lighthouse(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=391)
    rock_ring("BaseRocks", (0, 0.05, 0), 0.5, 10, z0, r=0.12, hex_="#E4DCEC", seed=392)
    H = 1.55
    W.rcyl("Tower", 0.4, H, 0.04, (0, 0.05, z0), S("#FFFFFF", 0.62), taper=0.32, segs=64)
    for k in range(3):
        z = 0.25 + 0.45 * k
        r = 0.4 * (1 - 0.32 * z / H) + 0.006
        W.rcyl(f"Stripe{k}", r, 0.16, 0.02, (0, 0.05, z0 + z), S(accent if accent != "#F8E4A8" else "#9DB7EA", 0.6),
               taper=0.03, segs=64)
    body = Body("round", (0, 0.05, 0), z0, H, R=0.36)
    glass_w = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([glass_w], 2.4, amp=0.25))
    for i, (sl, z) in enumerate(((-60, 0.55), (10, 0.95))):
        b2 = Body("round", (0, 0.05, 0), z0, H, R=0.4 * (1 - 0.32 * z / H))
        window(b2, f"Win{i}", sl, z, 0.06, 0.08, S(trim, 0.55), glass_w)
    door(Body("round", (0, 0.05, 0), z0, H, R=0.4), "Door", -45, "#9DB7EA", S(trim, 0.55), w=0.2, h=0.34)
    zg = z0 + H
    W.rcyl("Gallery", 0.36, 0.05, 0.015, (0, 0.05, zg), S(trim, 0.55), segs=48)
    K.tube("GalleryRail", [(0.34 * math.cos(a), 0.05 + 0.34 * math.sin(a), zg + 0.14) for a in np.linspace(0, TAU, 40)],
           0.01, MET("#8C86C9", 0.45), res=2, closed=True)
    for k in range(16):
        a = TAU * k / 16
        K.tube(f"GalPost{k}", [(0.34 * math.cos(a), 0.05 + 0.34 * math.sin(a), zg + 0.04),
                               (0.34 * math.cos(a), 0.05 + 0.34 * math.sin(a), zg + 0.14)], 0.006, MET("#8C86C9", 0.45),
               res=1)
    glass = K.frosted_glass("BLampRoom", "#F4FBFF", rough=0.06, milk=0.04)
    W.rcyl("LampRoom", 0.22, 0.3, 0.02, (0, 0.05, zg + 0.05), glass, segs=32)
    lamp_m = G("#FFF1C4", 6.0, base="#FFF8E0", tag="Beacon")
    core = geo.uv_sphere("Beacon", r=0.09, seg=24, rings=12, loc=(0, 0.05, zg + 0.2))
    core.data.materials.append(lamp_m)
    W.lathe("Cap", [(0.27, 0), (0.24, 0.06), (0.12, 0.2), (0.03, 0.26), (0, 0.27)], 32, S(accent, 0.6),
            (0, 0.05, zg + 0.34))
    ball = geo.uv_sphere("CapBall", r=0.035, seg=12, rings=6, loc=(0, 0.05, zg + 0.63))
    ball.data.materials.append(gold())
    # rotating beam: two soft emissive cones
    beam_m = aurora_mat("BBeam", colors=("#FFF4C8", "#FFF8E0", "#FFFFFF"), strength=2.0)
    bp = K.pivot("BeamPiv", (0, 0.05, zg + 0.2))
    beams = []
    for sgn in (-1, 1):
        cone = W.lathe(f"Beam{sgn}", [(0.0, 0.0), (0.06, 0.0), (0.2, 0.9), (0.0, 0.9)], 24, beam_m, (0, 0, 0))
        cone.matrix_world = Matrix.Translation((0, 0.05, zg + 0.2)) @ Matrix.Rotation(math.radians(90 * sgn), 4, "Y")
        beams.append(cone)
    K.parent(beams, bp)
    K.mark_emit([core] + beams)
    bd.anims.append(spin([bp], turns=0.5, axis=2))
    bd.anims.append(K.breathe([lamp_m], 6.0, amp=0.15, cycles=2))
    for i, (x, y) in enumerate(((0.75, -0.6), (-0.7, -0.55), (0.6, 0.7))):
        bush(f"Bush{i}", (x, y, z0 + 0.04), r=0.1, seed=395 + i)
