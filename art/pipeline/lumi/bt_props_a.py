"""Builders: cloud homes, academy props and the garden."""
import math

import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import palette as P
from . import world as W
from .bt_common import (GOLD, LEAF, Body, G, MET, S, V, book, bush, chimney, cloth, door, face_cam, finial_star,
                        floaters, flower_box, gold, ground, lantern, leafy, petal_mat, plank_deck, rock_ring, spin,
                        steps_from, stone, window, wood, wood_dark)
from .building_types import builder, pal

TAU = math.tau


def _win_glow(spec, bd):
    glow_hex = pal(spec)[4]
    g = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([g], 2.4, amp=0.25))
    return g


# ============================================================ cloud homes
@builder("teapot_house")
def teapot_house(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=31)
    c = Vector((0.05, 0.1, 0))
    R, H = 0.62, 0.78
    wall_m = S(wall, 0.55, sss=0.06, coat=0.1)
    prof = [(0, 0), (R * 0.72, 0), (R * 0.92, 0.08)] + \
        [(R * (0.92 + 0.1 * math.sin(math.pi * t)), 0.08 + (H - 0.16) * t) for t in np.linspace(0.05, 1, 9)] + \
        [(R * 0.8, H), (R * 0.6, H + 0.04), (0, H + 0.04)]
    W.lathe("Pot", prof, 72, wall_m, (c.x, c.y, z0))
    body = Body("round", (c.x, c.y, 0), z0, H, R=R * 0.98)
    trim_m = S(trim, 0.55)
    for z in (0.1, H - 0.05):
        t = W.torus(f"PotBand{z}", R * (0.95 if z < 0.2 else 0.82), 0.025, gold(), segs=72)
        t.location = (c.x, c.y, z0 + z)
    # lid + knob
    W.lathe("Lid", [(0, 0), (R * 0.66, 0), (R * 0.62, 0.06)] + [(R * 0.6 * math.cos(a), 0.06 + 0.24 * math.sin(a))
                                                              for a in np.linspace(0.1, math.pi / 2, 9)],
            64, S(accent, 0.55), (c.x, c.y, z0 + H + 0.02))
    knob = geo.uv_sphere("LidKnob", r=0.07, seg=24, rings=12, loc=(c.x, c.y, z0 + H + 0.33))
    knob.data.materials.append(gold())
    # spout on the left, handle on the right
    a = math.radians(-160)
    base = c + Vector((math.cos(a), math.sin(a), 0)) * R * 0.9
    sp_pts = [(base.x, base.y, z0 + 0.25), (base.x - 0.12, base.y - 0.06, z0 + 0.34),
              (base.x - 0.22, base.y - 0.1, z0 + 0.52), (base.x - 0.26, base.y - 0.12, z0 + 0.66)]
    K.smooth_tube("Spout", sp_pts, 0.07, wall_m, taper=[1.5, 1.1, 0.85, 0.75])
    tip = Vector(sp_pts[-1])
    puffs, anim = K.smoke_puffs("Steam", (tip.x, tip.y, tip.z + 0.04), k=5, height=0.6, r=0.07, drift=(-0.08, 0.02))
    bd.anims.append(anim)
    a2 = math.radians(25)
    hb = c + Vector((math.cos(a2), math.sin(a2), 0)) * R * 0.95
    h_pts = [(hb.x, hb.y, z0 + 0.62)] + [(hb.x + 0.22 * math.sin(t) * math.cos(a2), hb.y + 0.22 * math.sin(t) *
                                          math.sin(a2), z0 + 0.4 + 0.22 * math.cos(t)) for t in
                                         np.linspace(0.3, math.pi - 0.3, 7)] + [(hb.x, hb.y, z0 + 0.18)]
    K.smooth_tube("Handle", h_pts, 0.05, S(accent, 0.55))
    glass = _win_glow(spec, bd)
    for i, sl in enumerate((-105, 12)):
        window(body, f"Win{i}", sl, 0.45, 0.1, 0.12, trim_m, glass)
    door(body, "Door", -48, "#A6D8C2", trim_m, w=0.26, h=0.42)
    steps_from(body, -48, z0)
    lantern("PotLamp", (c.x + 0.56, c.y - 0.62, z0), bd, s=1.1)
    for i, (x, y) in enumerate(((-0.55, -0.55), (0.62, 0.3))):
        bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.1, seed=30 + i)
    # sugar-cube stepping path and a little cup planter
    cup = W.lathe("CupPlanter", [(0, 0), (0.08, 0), (0.12, 0.1), (0.12, 0.12), (0, 0.12)], 32, S("#FFF4F6", 0.5),
                  (c.x - 0.7, c.y + 0.35, z0))
    leafy("CupPlant", [((c.x - 0.7, c.y + 0.35, z0 + 0.17), 0.08)], flowers=90, seed=33)


def ribbed_dome(name, R, H, ribs, amp, mat, loc, segs=96, rings=18, lean=0.0):
    verts, faces = [], []
    for j in range(rings + 1):
        v = j / rings
        phi = v * math.pi / 2
        for i in range(segs):
            th = TAU * i / segs
            rr = R * math.cos(phi) * (1 + amp * abs(math.sin(ribs * th / 2)) * (1 - v * 0.7))
            verts.append((rr * math.cos(th) + lean * v, rr * math.sin(th), H * math.sin(phi)))
    for j in range(rings):
        for i in range(segs):
            a, b = j * segs + i, j * segs + (i + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    ob = W.mesh_from(name, verts, faces, mat)
    ob.location = loc
    return ob


@builder("shell_house")
def shell_house(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=37)
    c = Vector((0.05, 0.1, 0))
    R, H = 0.58, 0.5
    wall_m = S(wall, 0.6, sss=0.06)
    W.rcyl("Body", R, H, 0.08, (c.x, c.y, z0), wall_m, bulge=0.03, segs=72)
    body = Body("round", (c.x, c.y, 0), z0, H, R=R)
    shell_m = S(P.mix_hex(wall, "#FFF4F6", 0.4), 0.45, sss=0.1, coat=0.25, shade_hex="#C7A6D8")
    ribbed_dome("Shell", R * 1.2, 0.72, 18, 0.07, shell_m, (c.x, c.y, z0 + H - 0.05))
    lip = W.torus("ShellLip", R * 1.16, 0.045, S(trim, 0.5), segs=96)
    lip.location = (c.x, c.y, z0 + H - 0.04)
    # spiral conch finial
    pts = [(c.x + 0.08 * (1 - t) * math.cos(TAU * 2.2 * t), c.y + 0.08 * (1 - t) * math.sin(TAU * 2.2 * t),
            z0 + H + 0.64 + 0.3 * t) for t in np.linspace(0, 1, 16)]
    K.smooth_tube("Conch", pts, 0.06, shell_m, taper=list(np.linspace(1.4, 0.2, 16)))
    trim_m = S(trim, 0.55)
    glass = _win_glow(spec, bd)
    for i, sl in enumerate((-110, 15)):
        window(body, f"Win{i}", sl, 0.3, 0.09, 0.1, trim_m, glass)
    door(body, "Door", -45, "#A6D8C2", trim_m, w=0.24, h=0.38)
    steps_from(body, -45, z0)
    # pearl lamp: an open clam on a coral post, pearl shimmers
    p = c + Vector((0.72, -0.45, 0))
    K.smooth_tube("Coral", [(p.x, p.y, z0), (p.x + 0.03, p.y, z0 + 0.22), (p.x - 0.02, p.y, z0 + 0.42)], 0.03,
                  S("#F4B6C8", 0.6), taper=[1.3, 1.0, 0.8])
    for k, ang in enumerate((0, 55)):
        half = ribbed_dome(f"Clam{k}", 0.11, 0.06, 10, 0.12, shell_m, (p.x - 0.02, p.y, z0 + 0.44), segs=48, rings=8)
        half.rotation_euler = (math.radians(180 - ang) if k else 0, 0, math.radians(45))
        if not k:
            half.scale = (1, 1, -1)
    pearl_m = G("#FFF4FA", 2.6, base="#F6ECFF", tag="Pearl")
    pearl = geo.uv_sphere("Pearl", r=0.05, seg=24, rings=12, loc=(p.x - 0.02, p.y, z0 + 0.48))
    pearl.data.materials.append(pearl_m)
    K.mark_emit(pearl)
    bd.anims.append(K.breathe([pearl_m], 2.6, amp=0.35))
    bd.anims.append(K.bob([pearl], amp=0.01))
    # starfish and small shells on the ground
    for k in range(3):
        a = rng.uniform(0, TAU)
        sf = K.star_mesh(f"Starfish{k}", 0.05, S(("#F4CDBB", "#F8E4A8", "#F4B6C8")[k], 0.6), points=5, inner=0.45,
                         depth=0.25)
        sf.location = (c.x - 0.55 + 0.25 * k, c.y - 0.75 + 0.1 * k, z0 + 0.01)
        sf.rotation_euler = (0, 0, a)
    bush("Bush0", (c.x + 0.62, c.y + 0.38, z0 + 0.05), r=0.1, seed=38)


@builder("tent")
def tent(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=41)
    c = Vector((0.02, 0.06, 0))
    R, H = 0.36, 0.78
    segs = 12
    prof = [(0, 0), (R, 0), (R * 0.98, 0.04)] + [(R * (1 - t) ** 1.15, 0.04 + (H - 0.04) * t)
                                                 for t in np.linspace(0.08, 1, 10)]
    ob = W.lathe("Tent", prof, segs, None, (c.x, c.y, z0))
    m1, m2 = V(wall, sheen=0.5), V("#FFF8F1", sheen=0.5)
    ob.data.materials.append(m1)
    ob.data.materials.append(m2)
    for p in ob.data.polygons:
        ctr = p.center
        k = int(((math.atan2(ctr.y, ctr.x) + TAU) % TAU) / (TAU / segs))
        p.material_index = k % 2
        p.use_smooth = False
    K.soften(ob, bevel=0.01, segs=2, sub=1)
    # door flap: dark opening + rolled flap
    th = math.radians(-45)
    n = Vector((math.cos(th), math.sin(th), 0))
    t = Vector((-n.y, n.x, 0))
    o = c + n * (R * 0.62)
    v = [tuple(o - t * 0.13 + Vector((0, 0, z0 + 0.02))), tuple(o + t * 0.13 + Vector((0, 0, z0 + 0.02))),
         tuple(o + n * 0.02 + Vector((0, 0, z0 + 0.42)))]
    W.mesh_from("Opening", v, [(0, 1, 2)], S("#6E5C8F", 0.9))
    K.smooth_tube("Flap", [tuple(o + t * 0.14 + n * 0.03 + Vector((0, 0, z0 + 0.04))),
                           tuple(o + t * 0.1 + n * 0.05 + Vector((0, 0, z0 + 0.25))),
                           tuple(o + n * 0.05 + Vector((0, 0, z0 + 0.42)))], 0.035, m2)
    # pole, pennant
    top = (c.x, c.y, z0 + H)
    K.tube("Pole", [top, (c.x, c.y, z0 + H + 0.3)], 0.012, gold())
    base = Matrix.Translation((c.x, c.y, z0 + H + 0.29)) @ Matrix.Rotation(math.radians(-50), 4, "Z")
    flag_v = []
    ob2, anim = cloth("Pennant", 0.24, 0.12, V(accent, sheen=0.5), base, nx=10, ny=4, amp=0.035, k=1.4)
    bd.anims.append(anim)
    # cloud puffs hugging the base
    puffs = []
    for k in range(7):
        a = TAU * k / 7 + 0.3
        puffs.append(((c.x + math.cos(a) * R * 1.05, c.y + math.sin(a) * R * 1.05, z0 + 0.03), 0.09))
    K.blob("TentClouds", puffs, V("#FFFFFF", sheen=0.9), res=0.02, smooth=4)
    # lantern on a crook by the door
    lp = c + n * 0.5 + t * 0.22
    K.smooth_tube("Crook", [(lp.x, lp.y, z0), (lp.x, lp.y, z0 + 0.45), (lp.x + 0.04, lp.y - 0.04, z0 + 0.52),
                            (lp.x + 0.08, lp.y - 0.08, z0 + 0.48)], 0.012, wood_dark())
    lantern("TentLamp", (lp.x + 0.08, lp.y - 0.08, z0 + 0.26), bd, s=0.9, hang=0.04)
    bush("Bush0", (c.x - 0.3, c.y + 0.3, z0 + 0.03), r=0.08, seed=42)


@builder("twin_villa")
def twin_villa(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=45)
    trim_m = S(trim, 0.55)
    glass = _win_glow(spec, bd)
    towers = []
    for k, (x, y, H) in enumerate(((-0.62, -0.55, 1.15), (0.62, 0.62, 1.4))):
        R = 0.48
        W.rcyl(f"Tower{k}", R, H, 0.08, (x, y, z0), S(wall, 0.64, sss=0.06), bulge=0.02, segs=72)
        b = Body("round", (x, y, 0), z0, H, R=R)
        W.shingle_roof(f"Roof{k}", R * 1.24, R * 1.3, S(P.mix_hex(roof, trim, 0.55), 0.62), rows=5, lip=0.07,
                       loc=(x, y, z0 + H - 0.03))
        ring = W.torus(f"Eave{k}", R * 1.14, 0.03, trim_m, segs=72)
        ring.location = (x, y, z0 + H - 0.01)
        for i, sl in enumerate((-110, 15)):
            window(b, f"Win{k}{i}", sl, 0.45, 0.1, 0.12, trim_m, glass)
            window(b, f"WinU{k}{i}", sl + 20, H - 0.3, 0.08, 0.09, trim_m, glass)
        finial_star(f"Star{k}", (x, y, z0 + H + R * 1.3 + 0.12), bd=bd, r=0.07)
        towers.append(b)
        K.scatter(_last(f"Tower{k}"), "leaves", density=150, seed=50 + k, min_nz=-0.35, max_nz=0.35,
                  z_max=z0 + 0.45, noise_lo=0.55, scale=(0.8, 1.2))
    door(towers[0], "Door0", -45, "#A6D8C2", trim_m, w=0.26, h=0.44)
    steps_from(towers[0], -45, z0)
    door(towers[1], "Door1", -60, "#F4B6C8", trim_m, w=0.24, h=0.42)
    chimney("Chimney", (0.85, 0.85, z0 + 1.32), accent, trim_m, bd, h=0.36)
    # sky bridge between the towers: arched deck + railings + cloud puffs underneath
    a, b = Vector((-0.62, -0.55, z0 + 0.78)), Vector((0.62, 0.62, z0 + 0.9))
    pts = [a.lerp(b, t) + Vector((0, 0, 0.12 * math.sin(math.pi * t))) for t in np.linspace(0, 1, 11)]
    K.smooth_tube("BridgeDeck", [tuple(p) for p in pts], 0.06, S("#F1E6D8", 0.7))
    side = Vector((1, -1, 0)).normalized()
    for sgn in (-1, 1):
        rail = [tuple(p + side * sgn * 0.07 + Vector((0, 0, 0.16))) for p in pts]
        K.smooth_tube(f"Rail{sgn}", rail, 0.012, trim_m, res=2)
        for i in range(1, 10, 2):
            K.tube(f"Bal{sgn}{i}", [tuple(pts[i] + side * sgn * 0.07), rail[i]], 0.008, trim_m, res=2)
    under = [(tuple(p + Vector((0, 0, -0.1))), 0.09) for p in pts[2:-2:2]]
    cl = K.blob("BridgeCloud", under, V("#FFFFFF", sheen=0.9), res=0.02, smooth=4)
    bd.anims.append(K.bob([cl], amp=0.015))
    for i, (x, y) in enumerate(((0.75, -0.75), (-0.8, 0.5), (0.1, -1.0))):
        bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.12, seed=55 + i)


def _last(name):
    import bpy
    return bpy.data.objects[name]


@builder("treehouse")
def treehouse(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=61)
    bark = S("#B08A74", 0.85, shade_hex="#6E5148", bump=0.8)
    c = Vector((-0.12, 0.2, 0))
    K.smooth_tube("Trunk", [(c.x, c.y, z0 - 0.02), (c.x + 0.03, c.y, z0 + 0.5), (c.x - 0.02, c.y + 0.02, z0 + 1.0),
                            (c.x, c.y, z0 + 1.45)], 0.16, bark, taper=[1.6, 1.0, 0.85, 0.6])
    for k, (dx, dy) in enumerate(((0.28, -0.12), (-0.25, 0.2), (0.12, 0.3))):
        K.smooth_tube(f"Root{k}", [(c.x + dx * 0.3, c.y + dy * 0.3, z0 + 0.12), (c.x + dx * 0.8, c.y + dy * 0.8, z0 + 0.04),
                                   (c.x + dx, c.y + dy, z0)], 0.06, bark, taper=[1.0, 0.7, 0.4])
    # platform + little round house
    zp = z0 + 0.82
    W.rcyl("Platform", 0.55, 0.06, 0.02, (c.x + 0.1, c.y - 0.1, zp), wood(), segs=48)
    K.tube("PlatRail", [(c.x + 0.1 + 0.55 * math.cos(a), c.y - 0.1 + 0.55 * math.sin(a), zp + 0.16)
                        for a in np.linspace(-2.6, 0.9, 16)], 0.012, wood_dark(), res=2)
    for i, a in enumerate(np.linspace(-2.6, 0.9, 8)):
        K.tube(f"Post{i}", [(c.x + 0.1 + 0.55 * math.cos(a), c.y - 0.1 + 0.55 * math.sin(a), zp),
                            (c.x + 0.1 + 0.55 * math.cos(a), c.y - 0.1 + 0.55 * math.sin(a), zp + 0.16)], 0.01,
               wood_dark(), res=2)
    hc = Vector((c.x + 0.12, c.y - 0.05, 0))
    W.rcyl("Hut", 0.3, 0.36, 0.05, (hc.x, hc.y, zp + 0.05), S(wall, 0.62), segs=48)
    hb = Body("round", (hc.x, hc.y, 0), zp + 0.05, 0.36, R=0.3)
    W.shingle_roof("HutRoof", 0.38, 0.4, S(accent, 0.62), rows=4, lip=0.05, loc=(hc.x, hc.y, zp + 0.39))
    trim_m = S(trim, 0.55)
    glass = _win_glow(spec, bd)
    window(hb, "HutWin", 10, 0.2, 0.07, 0.08, trim_m, glass)
    door(hb, "HutDoor", -60, "#A6D8C2", trim_m, w=0.14, h=0.24)
    # canopy: several leafy clumps that sway gently on pivots
    clumps = []
    for k, (dx, dy, dz, r) in enumerate(((0, 0, 1.55, 0.42), (0.38, 0.15, 1.38, 0.3), (-0.35, 0.1, 1.42, 0.32),
                                          (0.05, 0.4, 1.4, 0.3), (-0.1, -0.3, 1.32, 0.26))):
        p = (c.x + dx, c.y + dy, z0 + dz)
        cl = leafy(f"Canopy{k}", [(p, r), ((p[0] + r * 0.4, p[1], p[2] + r * 0.3), r * 0.7)], hex_="#9CCF6A",
                   flowers=12, seed=62 + k)
        pv = K.pivot(f"CanPiv{k}", (c.x, c.y, z0 + 1.1))
        K.parent([cl], pv)
        clumps.append(pv)
    bd.anims.append(K.sway(clumps, deg=1.6, axis=0, offset_step=0.2))
    # rope ladder down to the ground (sways a little)
    lp = Vector((c.x + 0.45, c.y - 0.5, zp))
    lad = K.pivot("LadderPivot", tuple(lp))
    parts = []
    for sgn in (-1, 1):
        parts.append(K.tube(f"Rope{sgn}", [tuple(lp + Vector((sgn * 0.08, 0, 0))), tuple(lp + Vector((sgn * 0.08, 0,
                                                                                                    -zp + z0 + 0.05)))],
                            0.008, S("#E8D4B0", 0.85), res=2))
    for i in range(6):
        z = -0.1 - i * (zp - z0 - 0.15) / 6
        parts.append(K.box(f"Rung{i}", (0.2, 0.03, 0.02), tuple(lp + Vector((0, 0, z))), wood(), bevel=0.008))
    K.parent(parts, lad)
    bd.anims.append(K.sway([lad], deg=3, axis=0))
    # hanging lanterns on the branches
    for k, (dx, dy) in enumerate(((0.45, 0.1), (-0.38, -0.05))):
        lantern(f"TreeLamp{k}", (c.x + dx, c.y + dy, z0 + 1.0), bd, hang=0.12, s=0.9, offset=k)
    for i, (x, y) in enumerate(((0.65, 0.5), (-0.6, -0.45))):
        bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.11, seed=66 + i)


# ============================================================ academy
@builder("book_stack")
def book_stack(spec, bd, rng):
    z0 = ground(spec, seed=71)
    cols = ["#C9B8F0", "#F4B6C8", "#A6D8C2", "#9DB7EA", "#F8E4A8", "#F4CDBB"]
    z = z0
    for k in range(6):
        s = 2.4 - 0.18 * k
        rot = (0, 0, rng.uniform(-25, 25) + (k % 2) * 12)
        h = 0.035 * s
        book(f"Book{k}", (0.0 + rng.uniform(-0.03, 0.03), 0.04 + rng.uniform(-0.03, 0.03), z + h / 2), rot,
             cols[k % len(cols)], s=s)
        # gold corner tabs on the covers
        z += h + 0.004
    # open book on top: two pages fan out; one page flutters
    top = z + 0.02
    pm = S("#FFF8EC", 0.8)
    for sgn in (-1, 1):
        pg = K.box(f"OpenPage{sgn}", (0.19, 0.24, 0.012), (sgn * 0.1, 0.04, top), pm, bevel=0.004,
                   rot=(0, sgn * 8, 0))
    K.box("OpenCover", (0.42, 0.27, 0.014), (0, 0.04, top - 0.012), S("#9C84D6", 0.6), bevel=0.005)
    pv = K.pivot("PagePivot", (0, 0.04, top + 0.005))
    page = K.box("FlutterPage", (0.18, 0.23, 0.006), (0.09, 0.04, top + 0.008), pm, bevel=0.002)
    K.parent([page], pv)

    def flutter(ph):
        pv.rotation_euler = (0, -math.radians(70) * (0.5 - 0.5 * math.cos(TAU * ph)), 0)
    bd.anims.append(flutter)
    # glowing runes floating over the book
    rune_m = G("#CFE7FF", 3.0, base="#EAF4FF", tag="Rune")
    runes = []
    for k in range(5):
        r = K.star_mesh(f"Rune{k}", 0.025, rune_m, points=4 + k % 2, inner=0.4, depth=0.2)
        r.location = (-0.12 + 0.06 * k, 0.04, top + 0.12 + 0.04 * math.sin(k))
        face_cam(r)
        runes.append(r)
    K.mark_emit(runes)
    bd.anims.append(K.bob(runes, amp=0.025, offset_step=0.2))
    bd.anims.append(K.breathe([rune_m], 3.0, amp=0.3))
    # floating bookmark ribbon
    base = Matrix.Translation((0.14, -0.06, top + 0.3)) @ Matrix.Rotation(math.radians(-45), 4, "Z")
    rib, anim = cloth("Bookmark", 0.05, 0.28, V("#E98BA6", sheen=0.5), base, nx=3, ny=10, amp=0.03, k=1.0,
                      pinned="top")
    bd.anims.append(anim)
    tassel = finial_star("BookStar", (0.165, -0.085, top + 0.34), bd=bd, r=0.045)
    bush("Bush0", (0.3, -0.25, z0 + 0.03), r=0.07, seed=72)
    bush("Bush1", (-0.28, 0.25, z0 + 0.03), r=0.07, seed=73)


@builder("lectern")
def lectern(spec, bd, rng):
    z0 = ground(spec, seed=75)
    st = stone("#EEF0F8")
    W.lathe("LecternBase", [(0, 0), (0.2, 0), (0.2, 0.05), (0.12, 0.1), (0.08, 0.16), (0.07, 0.5), (0.1, 0.56),
                            (0, 0.56)], 48, st, (0, 0, z0))
    K.box("Desk", (0.36, 0.28, 0.04), (0, 0, z0 + 0.6), st, bevel=0.015, rot=(-22, 0, 45))
    pm = S("#FFF8EC", 0.8)
    for sgn in (-1, 1):
        K.box(f"LPage{sgn}", (0.15, 0.22, 0.012), (sgn * 0.055, -sgn * 0.055, z0 + 0.635), pm, bevel=0.003,
              rot=(-22, 0, 45))
    pv = K.pivot("LPagePivot", (0, 0, z0 + 0.64))
    page = K.box("LFlutter", (0.14, 0.21, 0.005), (0.05, -0.05, z0 + 0.645), pm, bevel=0.002, rot=(-22, 0, 45))
    K.parent([page], pv)

    def flutter(ph):
        pv.rotation_euler = (math.radians(-22) * 0, 0, 0)
        pv.rotation_euler = (0, -math.radians(55) * (0.5 - 0.5 * math.cos(TAU * ph)), math.radians(45))
    bd.anims.append(flutter)
    # floating crystal orb in a gold ring cradle
    orb_m = G("#BFE6FF", 2.8, base="#E6F6FF", tag="Orb")
    orb = geo.uv_sphere("Orb", r=0.11, seg=32, rings=16, loc=(0, 0.02, z0 + 0.92))
    orb.data.materials.append(orb_m)
    K.mark_emit(orb)
    ring = W.torus("OrbRing", 0.15, 0.012, gold(), segs=48)
    ring.location = (0, 0.02, z0 + 0.92)
    ring.rotation_euler = (math.radians(70), 0, math.radians(45))
    bd.anims.append(K.bob([orb, ring], amp=0.025, offset_step=0.0))
    bd.anims.append(spin([ring], turns=0.5, axis=2))
    bd.anims.append(K.breathe([orb_m], 2.8, amp=0.3))
    # crystal shards at the foot
    cm = G("#D9C9F2", 1.6, base="#EDE4FF", tag="Shard")
    shards = []
    for k in range(5):
        a = TAU * k / 5 + 0.3
        sh = W.lathe(f"Shard{k}", [(0, 0), (0.03, 0.0), (0.028, 0.08), (0, 0.13)], 6, cm,
                     (0.25 * math.cos(a), 0.25 * math.sin(a), z0))
        sh.rotation_euler = (0.3 * math.sin(a), 0.3 * math.cos(a), a)
        sh.scale = (1, 1, rng.uniform(0.8, 1.4))
        shards.append(sh)
    K.mark_emit(shards)
    bd.anims.append(K.breathe([cm], 1.6, amp=0.4, offset=1.0))


@builder("pavilion")
def pavilion(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    tea = spec.get("params", {}).get("kind") == "tea"
    z0 = ground(spec, seed=81)
    R = 0.72
    W.rcyl("Floor", R + 0.08, 0.1, 0.03, (0, 0, z0), stone("#F3EAE0"), segs=64)
    for k in range(2):
        W.rcyl(f"Step{k}", R + 0.2 - 0.06 * k, 0.05, 0.015, (0, 0, z0 - 0.04 + 0.05 * k), stone("#EDE3D6"), segs=64)
    zf = z0 + 0.1
    col_m = S("#FFF8F1", 0.6)
    for k in range(6):
        a = TAU * k / 6 + math.radians(15)
        x, y = R * math.cos(a), R * math.sin(a)
        W.rcyl(f"Col{k}", 0.04, 0.78, 0.012, (x, y, zf), col_m, segs=20)
        K.tube(f"Vine{k}", [(x + 0.045 * math.cos(t * 5), y + 0.045 * math.sin(t * 5), zf + 0.75 * t / 1.0)
                             for t in np.linspace(0, 1, 18)], 0.01, V(LEAF), res=2)
    zr = zf + 0.78
    ring = W.torus("RoofRing", R + 0.02, 0.05, S(trim, 0.55), segs=72)
    ring.location = (0, 0, zr)
    # striped bell canopy: a convex dome with a flared eave, 12 alternating
    # panels and raised ribs so it reads as a roof, not a flat disc
    R1, H = R * 1.3, 0.66
    prof = [(0, -0.02), (R1 * 0.9, -0.04), (R1 * 1.02, -0.05), (R1 * 1.03, -0.02)]
    for th in np.linspace(0.08, 1.0, 14):
        a = th * math.pi / 2
        prof.append((max(0.0, R1 * math.cos(a) ** 0.85 * (1 - 0.1 * math.sin(a))), H * math.sin(a) ** 0.9))
    prof[-1] = (0, H)
    stripe = ("#F4D7E5", "#FFF4E8") if tea else ("#D9C9F2", "#FFF4E8")
    can = W.lathe("Canopy", prof, 72, S(stripe[0], 0.62), (0, 0, zr))
    can.data.materials.append(S(stripe[1], 0.62))
    for pg in can.data.polygons:
        c = pg.center
        k = int(((math.atan2(c.y, c.x) + math.radians(15)) % TAU) / (TAU / 12))
        pg.material_index = k % 2
    for k in range(12):
        a = TAU * k / 12 - math.radians(15)
        rib = []
        for th in np.linspace(0.0, 0.97, 12):
            q = th * math.pi / 2
            rr = R1 * math.cos(q) ** 0.85 * (1 - 0.1 * math.sin(q)) + 0.012
            rib.append((rr * math.cos(a), rr * math.sin(a), zr + H * math.sin(q) ** 0.9 + 0.006))
        K.smooth_tube(f"Rib{k}", rib, 0.014, S(trim, 0.5))
    W.lathe("Cupola", [(0, 0), (0.1, 0), (0.12, 0.05), (0.06, 0.12), (0, 0.13)], 32, S(trim, 0.5), (0, 0, zr + H - 0.04))
    for k in range(18):
        a = TAU * k / 18
        sc = geo.uv_sphere(f"Scallop{k}", r=0.085, seg=16, rings=8,
                           loc=(R * 1.25 * math.cos(a), R * 1.25 * math.sin(a), zr - 0.07), scale=(1, 1, 0.55))
        sc.data.materials.append(S(accent if k % 2 else trim, 0.6))
    finial_star("Top", (0, 0, zr + H + 0.12), bd=bd, r=0.07)
    # hanging lanterns under the eaves (front side)
    for k, a in enumerate((-110, -45, 20)):
        a = math.radians(a)
        lantern(f"EaveLamp{k}", (R * 1.0 * math.cos(a), R * 1.0 * math.sin(a), zr - 0.34), bd, hang=0.12, s=0.8,
                offset=k * 0.9)
    if tea:
        W.lathe("Table", [(0, 0), (0.08, 0), (0.04, 0.05), (0.035, 0.3), (0.26, 0.32), (0.26, 0.35), (0, 0.35)], 40,
                S("#FFF4EC", 0.6), (0, 0, zf))
        pot = W.lathe("TeaPot", [(0, 0), (0.07, 0), (0.1, 0.05), (0.09, 0.1), (0.05, 0.13), (0, 0.14)], 32,
                      S("#F4B6C8", 0.5, coat=0.2), (0, 0, zf + 0.35))
        K.smooth_tube("TeaSpout", [(-0.08, 0, zf + 0.41), (-0.13, 0, zf + 0.46), (-0.15, 0, zf + 0.5)], 0.015,
                      S("#F4B6C8", 0.5))
        puffs, anim = K.smoke_puffs("TeaSteam", (-0.15, 0, zf + 0.52), k=4, height=0.35, r=0.04)
        bd.anims.append(anim)
        for k in range(3):
            a = TAU * k / 3 + 0.6
            W.lathe(f"Cup{k}", [(0, 0), (0.03, 0), (0.045, 0.05), (0.04, 0.05), (0, 0.01)], 24, S("#FFFFFF", 0.4),
                    (0.17 * math.cos(a), 0.17 * math.sin(a), zf + 0.35))
            sc = W.rcyl(f"Saucer{k}", 0.055, 0.01, 0.004, (0.17 * math.cos(a), 0.17 * math.sin(a), zf + 0.348),
                        S("#C9B8F0", 0.5), segs=24)
        for k in range(3):
            a = TAU * k / 3 + 1.1
            K.blob(f"Cushion{k}", [((0.48 * math.cos(a), 0.48 * math.sin(a), zf + 0.08), 0.12, (1, 1, 0.55))],
                   V(("#F4B6C8", "#C9B8F0", "#A6D8C2")[k], 0.8), res=0.02, smooth=3)
    else:
        # music: a small harp and floating notes
        hp = Vector((0.05, 0.1, zf))
        K.smooth_tube("HarpNeck", [(hp.x - 0.15, hp.y, hp.z + 0.05), (hp.x - 0.14, hp.y, hp.z + 0.5),
                                   (hp.x + 0.02, hp.y, hp.z + 0.58), (hp.x + 0.15, hp.y, hp.z + 0.45)], 0.025, gold())
        K.smooth_tube("HarpBody", [(hp.x - 0.15, hp.y, hp.z + 0.05), (hp.x + 0.05, hp.y, hp.z + 0.15),
                                   (hp.x + 0.15, hp.y, hp.z + 0.45)], 0.04, S("#F4CDBB", 0.6))
        for i in range(6):
            t = (i + 1) / 7
            K.tube(f"String{i}", [(hp.x - 0.14 + 0.29 * t * 0.95, hp.y, hp.z + 0.06 + 0.1 * t),
                                  (hp.x - 0.14 + 0.29 * t * 0.95, hp.y, hp.z + 0.52 - 0.06 * t)], 0.003,
                   MET("#FFF4D6", 0.3), res=1)
        note_m = G("#FFE0F2", 3.0, base="#FFF0F8", tag="Note")
        notes = []
        for k in range(5):
            a = TAU * k / 5
            p = Vector((0.45 * math.cos(a), 0.45 * math.sin(a), zf + 0.55 + 0.08 * (k % 2)))
            head = geo.uv_sphere(f"NoteHead{k}", r=0.03, seg=16, rings=8, loc=tuple(p), scale=(1.2, 1, 0.8))
            head.data.materials.append(note_m)
            stem = K.tube(f"NoteStem{k}", [tuple(p + Vector((0.03, 0, 0))), tuple(p + Vector((0.03, 0, 0.11)))], 0.007,
                          note_m, res=2)
            pv = K.pivot(f"NotePiv{k}", tuple(p))
            K.parent([head, stem], pv)
            notes.append(pv)
            K.mark_emit([head, stem])
        bd.anims.append(K.bob(notes, amp=0.04, offset_step=0.2))
        bd.anims.append(K.breathe([note_m], 3.0, amp=0.3))
    for i, a in enumerate((60, 150, 220)):
        a = math.radians(a)
        bush(f"Bush{i}", (0.85 * math.cos(a) * 1.05, 0.85 * math.sin(a) * 1.05, z0 + 0.03), r=0.1, seed=85 + i)


@builder("gate_arch")
def gate_arch(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    z0 = ground(spec, seed=91)
    st = stone("#F4ECE2")
    # the arch spans the screen-horizontal axis (world +x+y)
    ax = Vector((1, 1, 0)).normalized()
    pillars = []
    for sgn in (-1, 1):
        p = ax * (0.62 * sgn)
        pl = K.box(f"Pillar{sgn}", (0.26, 0.26, 1.15), (p.x, p.y, z0 + 0.575), st, bevel=0.04, rot=(0, 0, 45))
        K.box(f"PillarCap{sgn}", (0.34, 0.34, 0.08), (p.x, p.y, z0 + 1.19), S(trim, 0.6), bevel=0.03, rot=(0, 0, 45))
        orb = geo.uv_sphere(f"PillarOrb{sgn}", r=0.08, seg=24, rings=12, loc=(p.x, p.y, z0 + 1.32))
        orb.data.materials.append(gold())
        pillars.append(pl)
        K.scatter(pl, "leaves", density=160, seed=92 + sgn, min_nz=-0.35, max_nz=0.35, z_max=z0 + 0.7, noise_lo=0.5,
                  scale=(0.8, 1.2))
    pts = [tuple(ax * (0.62 * math.cos(a)) + Vector((0, 0, z0 + 1.05 + 0.42 * math.sin(a))))
           for a in np.linspace(0, math.pi, 24)]
    K.smooth_tube("Arch", pts, 0.08, st)
    K.smooth_tube("ArchTrim", [tuple(Vector(p) + Vector((0.06, -0.06, 0))) for p in pts], 0.03, S(trim, 0.55), res=3)
    # crest at the keystone
    cm = G("#FFE7A8", 3.0, base="#FFF4D2", tag="Crest")
    crest_c = Vector((0.05, -0.05, z0 + 1.5))
    disc = W.rcyl("CrestDisc", 0.17, 0.05, 0.015, (0, 0, 0), S("#9DB7EA", 0.55), segs=48)
    disc.matrix_world = Matrix.Translation(crest_c) @ Matrix.Rotation(math.radians(90), 4, "X") @ \
        Matrix.Rotation(math.radians(-45), 4, "Y")
    disc.matrix_world = Matrix.Translation(crest_c) @ Matrix.Rotation(math.radians(45), 4, "Z") @ \
        Matrix.Rotation(math.radians(90), 4, "X")
    star = K.star_mesh("CrestStar", 0.11, cm, points=5, inner=0.5, depth=0.3)
    star.location = crest_c + Vector((0.03, -0.03, 0))
    face_cam(star)
    K.mark_emit(star)
    ring = W.torus("CrestRing", 0.17, 0.02, gold(), segs=48)
    ring.location = crest_c + Vector((0.025, -0.025, 0))
    ring.rotation_euler = (math.radians(90), 0, math.radians(45))
    bd.anims.append(K.breathe([cm], 3.0, amp=0.25))
    # banners hanging from the arch
    for k, sgn in enumerate((-1, 1)):
        p = ax * (0.34 * sgn) + Vector((0.08, -0.08, z0 + 1.22))
        base = Matrix.Translation(p) @ Matrix.Rotation(math.radians(45), 4, "Z") @ Matrix.Translation((-0.08, 0, 0))
        ob, anim = cloth(f"Banner{k}", 0.16, 0.44, V((accent, "#C9B8F0")[k], sheen=0.5), base, nx=5, ny=10, amp=0.02,
                         k=1.0, pinned="top")
        bd.anims.append(anim)
    # open gate leaves
    gm = MET("#FFF4E6", 0.45)
    for sgn in (-1, 1):
        hinge = ax * (0.48 * sgn)
        pv = K.pivot(f"GatePiv{sgn}", (hinge.x, hinge.y, z0))
        bars = []
        for i in range(5):
            u = 0.04 + i * 0.08
            q = hinge - ax * sgn * u
            bars.append(K.tube(f"GateBar{sgn}{i}", [(q.x, q.y, z0 + 0.02), (q.x, q.y, z0 + 0.62 - 0.04 * abs(i - 2))],
                               0.012, gm, res=2))
        for z in (0.12, 0.5):
            bars.append(K.tube(f"GateRail{sgn}{z}", [(hinge.x, hinge.y, z0 + z),
                                                     tuple((hinge - ax * sgn * 0.36) + Vector((0, 0, z0 + z)))],
                               0.01, gm, res=2))
        K.parent(bars, pv)
        pv.rotation_euler = (0, 0, math.radians(-70 * sgn))
    for i, (x, y) in enumerate(((0.55, -0.6), (-0.6, 0.55), (0.75, 0.25))):
        bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.1, seed=95 + i)


# ============================================================ garden
def _tulip(name, p, h, col, piv_list):
    stem_m = V("#7FBF5E", sheen=0.4)
    pv = K.pivot(name + "Piv", p)
    stem = K.smooth_tube(name + "Stem", [p, (p[0] + 0.01, p[1], p[2] + h * 0.5), (p[0], p[1], p[2] + h)], 0.008, stem_m,
                         res=2)
    head = W.lathe(name + "Head", [(0, 0), (0.025, 0.0), (0.035, 0.03), (0.032, 0.06), (0.022, 0.075), (0.026, 0.08),
                                   (0, 0.05)], 16, S(col, 0.55, sss=0.2), (p[0], p[1], p[2] + h - 0.01))
    leaf = K.blob(name + "Leaf", [((p[0] + 0.02, p[1], p[2] + h * 0.25), 0.03, (0.5, 0.25, 1.6))], stem_m, res=0.008,
                  smooth=2)
    K.parent([stem, head, leaf], pv)
    piv_list.append(pv)


def _sunflower(name, p, h, piv_list):
    stem_m = V("#7FBF5E", sheen=0.4)
    pv = K.pivot(name + "Piv", p)
    stem = K.smooth_tube(name + "Stem", [p, (p[0], p[1], p[2] + h * 0.6), (p[0] + 0.02, p[1] - 0.02, p[2] + h)], 0.014,
                         stem_m, res=2)
    hc = Vector((p[0] + 0.03, p[1] - 0.03, p[2] + h + 0.02))
    disc = W.rcyl(name + "Disc", 0.06, 0.025, 0.01, (0, 0, 0), S("#A0765E", 0.9, bump=0.9), segs=24)
    rot = Matrix.Rotation(math.radians(45), 4, "Z") @ Matrix.Rotation(math.radians(70), 4, "X")
    disc.matrix_world = Matrix.Translation(hc) @ rot
    parts = [stem, disc]
    pm = S("#FFD866", 0.6, sss=0.1)
    for k in range(12):
        a = TAU * k / 12
        pt = geo.uv_sphere(f"{name}Petal{k}", r=1.0, seg=12, rings=6)
        pt.data.materials.append(pm)
        pt.matrix_world = Matrix.Translation(hc) @ rot @ Matrix.Rotation(a, 4, "Z") @ \
            Matrix.Translation((0.085, 0, 0.012)) @ Matrix.Diagonal((0.04, 0.016, 0.006, 1))
        parts.append(pt)
    for k, z in enumerate((0.3, 0.55)):
        parts.append(K.blob(f"{name}Leaf{k}", [((p[0] + (0.05 if k else -0.05), p[1], p[2] + h * z), 0.04,
                                                (1.4, 0.5, 0.25))], stem_m, res=0.01, smooth=2))
    K.parent(parts, pv)
    piv_list.append(pv)


@builder("flower_bed")
def flower_bed(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    plant = spec.get("params", {}).get("plant", "tulip")
    n = spec["footprint_w"]
    z0 = ground(spec, seed=101 + n)
    L = 0.78 * n - (0.1 if n == 1 else 0.25)
    D = 0.62 * n - (0.08 if n == 1 else 0.2)
    frame_m = wood() if plant in ("veggie", "herb") else stone("#F2E8DA")
    for k, (sx, sy, x, y) in enumerate(((L, 0.07, 0, -D / 2), (L, 0.07, 0, D / 2), (0.07, D, -L / 2, 0),
                                        (0.07, D, L / 2, 0))):
        K.box(f"Edge{k}", (sx + 0.07, sy, 0.14), (x, y, z0 + 0.06), frame_m, bevel=0.025)
    soil = K.box("Soil", (L, D, 0.08), (0, 0, z0 + 0.06), V("#9C7A68", sheen=0.3), bevel=0.02)
    K.scatter(soil, "moss", density=60, seed=7, min_nz=0.8, noise_lo=0.55, scale=(0.5, 0.8))
    zt = z0 + 0.1
    piv = []
    if plant == "tulip":
        cols = ["#F48FB1", "#FFD866", "#F4B6C8", "#C9B8F0", "#FF9E9E"]
        for i in range(4):
            for j in range(3):
                x = -L / 2 + L * (i + 0.5) / 4 + rng.uniform(-0.02, 0.02)
                y = -D / 2 + D * (j + 0.5) / 3 + rng.uniform(-0.02, 0.02)
                _tulip(f"Tulip{i}{j}", (x, y, zt), rng.uniform(0.2, 0.3), cols[(i + j) % len(cols)], piv)
        bd.anims.append(K.sway(piv, deg=5, axis=0, offset_step=0.13))
    elif plant == "herb":
        for i in range(4):
            x = -L / 2 + L * (i + 0.5) / 4
            col = ("#8CC45C", "#A6D18A", "#7FB36A", "#9CCF6A")[i]
            p = (x, 0, zt + 0.08)
            pv = K.pivot(f"HerbPiv{i}", (x, 0, zt))
            clump = leafy(f"Herb{i}", [(p, 0.1), ((x + 0.04, 0.05, zt + 0.14), 0.07), ((x - 0.03, -0.05, zt + 0.12),
                                                                                       0.07)], hex_=col)
            parts = [clump]
            if i % 2 == 0:
                for k in range(4):
                    q = (x + rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), zt + 0.12)
                    parts.append(K.tube(f"Lav{i}{k}", [q, (q[0], q[1], q[2] + 0.18)], 0.006, V("#7FBF5E"), res=2))
                    sp = K.blob(f"LavHead{i}{k}", [((q[0], q[1], q[2] + 0.2), 0.02, (0.6, 0.6, 2.0))],
                                V("#B9A6E6", 0.6), res=0.006, smooth=2)
                    parts.append(sp)
            K.parent(parts, pv)
            piv.append(pv)
        bd.anims.append(K.sway(piv, deg=3, axis=0, offset_step=0.21))
        # little name tags
        for i in range(2):
            x = -L / 2 + L * (2 * i + 0.5) / 4
            K.tube(f"TagStick{i}", [(x, -D / 2 + 0.06, zt), (x, -D / 2 + 0.06, zt + 0.12)], 0.006, wood_dark(), res=2)
            K.box(f"Tag{i}", (0.07, 0.01, 0.04), (x, -D / 2 + 0.055, zt + 0.13), S("#FFF6EA", 0.7), bevel=0.004,
                  rot=(0, 0, 45))
    elif plant == "sunflower":
        for i in range(3):
            for j in range(2):
                x = -L / 2 + L * (i + 0.5) / 3 + rng.uniform(-0.04, 0.04)
                y = -D / 2 + D * (j + 0.5) / 2 + rng.uniform(-0.04, 0.04)
                _sunflower(f"Sun{i}{j}", (x, y, zt), rng.uniform(0.55, 0.85), piv)
        bd.anims.append(K.sway(piv, deg=3, axis=0, offset_step=0.17))
        pol = S("#FFE99A", 0.5)
        obs, anim = floaters("Pollen", (0, 0, zt + 0.5), L / 2, 0.6, pol, k=10, r=0.012, seed=9)
        bd.anims.append(anim)
    else:  # veggie rows + scarecrow
        for i in range(3):
            y = -D / 2 + D * (i + 0.5) / 3
            for k in range(4):
                x = -L / 2 + L * (k + 0.5) / 4
                if i == 0:      # cabbages
                    leafy(f"Cabbage{i}{k}", [((x, y, zt + 0.05), 0.07), ((x, y, zt + 0.09), 0.05)], hex_="#B5DB8C")
                elif i == 1:    # carrots: orange shoulder + leafy tuft
                    W.lathe(f"Carrot{i}{k}", [(0, 0), (0.03, 0.02), (0.025, 0.05), (0, 0.06)], 16, S("#F4A26B", 0.6),
                            (x, y, zt))
                    pv = K.pivot(f"Tuft{i}{k}", (x, y, zt + 0.05))
                    t = leafy(f"Leafy{i}{k}", [((x, y, zt + 0.1), 0.035, (0.7, 0.7, 1.6))], hex_="#7FBF5E")
                    K.parent([t], pv)
                    piv.append(pv)
                else:           # strawberries in leaves
                    leafy(f"StrawLeaf{i}{k}", [((x, y, zt + 0.04), 0.06, (1.2, 1.2, 0.6))], hex_="#8CC45C")
                    b = geo.uv_sphere(f"Berry{i}{k}", r=0.025, seg=12, rings=8, loc=(x + 0.04, y - 0.04, zt + 0.03),
                                      scale=(1, 1, 1.2))
                    b.data.materials.append(S("#F27C97", 0.5))
        bd.anims.append(K.sway(piv, deg=6, axis=0, offset_step=0.19))
        # scarecrow
        sc = Vector((L / 2 + 0.12, D / 2 - 0.1, zt))
        K.tube("ScPole", [tuple(sc), tuple(sc + Vector((0, 0, 0.7)))], 0.015, wood_dark(), res=2)
        head = geo.uv_sphere("ScHead", r=0.07, seg=20, rings=10, loc=tuple(sc + Vector((0, 0, 0.72))))
        head.data.materials.append(S("#F8E4C8", 0.8))
        W.lathe("ScHat", [(0, 0), (0.12, 0), (0.12, 0.01), (0.06, 0.02), (0.055, 0.09), (0, 0.1)], 24,
                S("#C9B8F0", 0.7), tuple(sc + Vector((0, 0, 0.77))))
        K.blob("ScShirt", [(tuple(sc + Vector((0, 0, 0.5))), 0.09, (0.9, 0.7, 1.2))], V("#9DB7EA", 0.5), res=0.015,
               smooth=2)
        for sgn in (-1, 1):
            pv = K.pivot(f"ScArm{sgn}", tuple(sc + Vector((0, 0, 0.56))))
            arm = K.smooth_tube(f"ScArmTube{sgn}", [tuple(sc + Vector((0, 0, 0.56))),
                                                    tuple(sc + Vector((0.16 * sgn, -0.16 * sgn, 0.58)))], 0.025,
                                V("#9DB7EA", 0.5))
            K.parent([arm], pv)
            if sgn > 0:
                bd.anims.append(K.sway([pv], deg=12, axis=0))
    for i, (x, y) in enumerate(((L / 2 + 0.06, -D / 2 - 0.08), (-L / 2 - 0.05, D / 2 + 0.05))):
        bush(f"Bush{i}", (x, y, z0 + 0.03), r=0.06 * (1 + 0.3 * (n - 1)), seed=110 + i)


@builder("flower_arch")
def flower_arch(spec, bd, rng):
    z0 = ground(spec, seed=121)
    ax = Vector((1, 1, 0)).normalized()
    side = Vector((1, -1, 0)).normalized()
    wm = S("#FFF8F1", 0.6)
    arches = []
    for sgn in (-1, 1):
        off = side * (0.12 * sgn)
        pts = [tuple(off + ax * (0.3 * math.cos(a)) + Vector((0, 0, z0 + 0.62 + 0.3 * math.sin(a))))
               for a in np.linspace(0, math.pi, 18)]
        pts = [tuple(off + ax * 0.3 + Vector((0, 0, z0)))] + pts + [tuple(off - ax * 0.3 + Vector((0, 0, z0)))]
        arches.append(pts)
        K.tube(f"ArchRod{sgn}", pts, 0.016, wm, res=3)
    for k in range(1, len(arches[0]) - 1, 2):
        K.tube(f"Cross{k}", [arches[0][k], arches[1][k]], 0.01, wm, res=2)
    # foliage and roses along the arch
    leaves = []
    roses = []
    rose_cols = ["#F48FB1", "#FFB7C9", "#FFFFFF", "#E98BA6"]
    for k in range(1, len(arches[0]) - 1):
        p = (Vector(arches[0][k]) + Vector(arches[1][k])) / 2
        leaves.append((tuple(p), 0.075 + 0.02 * math.sin(k)))
        if k % 2 == 0:
            for j in range(2):
                q = p + side * (0.11 * (1 if j else -1)) + Vector((0, 0, 0.02))
                r = W.lathe(f"Rose{k}{j}", [(0, 0), (0.03, 0.005), (0.035, 0.025), (0.02, 0.04), (0.012, 0.03),
                                            (0, 0.02)], 16, S(rose_cols[(k + j) % 4], 0.6, sss=0.2), tuple(q))
                r.rotation_euler = (rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 0)
                roses.append(r)
    leafy("ArchLeaves", leaves, hex_="#8CC45C", flowers=60, seed=122)
    bd.anims.append(K.bob(roses, amp=0.005, offset_step=0.17))
    pet = petal_mat("#FFC2D4")
    obs, anim = floaters("FallPetal", (0, 0, z0 + 0.95), 0.32, -0.9, pet, k=8, r=0.016, seed=12, squash=0.3)
    bd.anims.append(anim)
    for i, sgn in enumerate((-1, 1)):
        bush(f"Bush{i}", tuple(ax * (0.36 * sgn) + side * 0.15 + Vector((0, 0, z0 + 0.04))), r=0.08, seed=124 + i)


@builder("tree")
def tree(spec, bd, rng):
    kind = spec.get("params", {}).get("kind", "berry")
    n = spec["footprint_w"]
    z0 = ground(spec, seed=131 + n)
    piv = []
    if kind == "berry":
        p = (0.0, 0.05, z0 + 0.2)
        pv = K.pivot("BushPiv", (0, 0.05, z0))
        bsh = leafy("BerryBush", [(p, 0.26), ((0.15, 0.0, z0 + 0.28), 0.18), ((-0.14, 0.12, z0 + 0.3), 0.18),
                                  ((0.02, 0.1, z0 + 0.42), 0.16)], hex_="#86C062")
        berries = []
        for k in range(16):
            a = rng.uniform(-2.4, 0.9)
            t = rng.uniform(0.2, 1.2)
            q = (0.28 * math.cos(a) * math.cos(t * 0.6), 0.05 + 0.28 * math.sin(a) * math.cos(t * 0.6), z0 + 0.15 + 0.25 * t)
            b = geo.uv_sphere(f"Berry{k}", r=0.03, seg=14, rings=8, loc=q)
            b.data.materials.append(S(("#E9506F", "#9C6BD6", "#F27C97")[k % 3], 0.35, coat=0.3))
            berries.append(b)
        K.parent([bsh] + berries, pv)
        piv.append(pv)
        W.lathe("Basket", [(0, 0), (0.09, 0), (0.12, 0.08), (0.11, 0.09), (0, 0.02)], 24, wood(), (0.3, -0.28, z0))
        for k in range(5):
            b = geo.uv_sphere(f"BasketBerry{k}", r=0.025, seg=12, rings=6,
                              loc=(0.3 + 0.04 * math.cos(k * 1.3), -0.28 + 0.04 * math.sin(k * 1.3), z0 + 0.08))
            b.data.materials.append(S("#E9506F", 0.35, coat=0.3))
        bd.anims.append(K.sway(piv, deg=2.0, axis=0))
    elif kind == "topiary":
        W.lathe("Pot", [(0, 0), (0.14, 0), (0.18, 0.18), (0.2, 0.2), (0.19, 0.22), (0, 0.2)], 40,
                S("#F4CDBB", 0.65), (0, 0, z0))
        pv = K.pivot("TopPiv", (0, 0, z0 + 0.22))
        stem = K.tube("TopStem", [(0, 0, z0 + 0.2), (0, 0, z0 + 0.75)], 0.02, S("#B08A74", 0.85), res=2)
        balls = [leafy(f"Topi{k}", [((0, 0, z0 + z), r)], hex_="#A6D8A0") for k, (z, r) in
                 enumerate(((0.42, 0.15), (0.68, 0.18), (0.92, 0.12)))]
        for k, b in enumerate(balls):
            K.scatter(b, "flowers", density=25, seed=135 + k, min_nz=-0.2, noise_lo=0.55, scale=(0.6, 0.9))
        ribbon = W.torus("TopRibbon", 0.024, 0.012, S("#F4B6C8", 0.6), segs=20)
        ribbon.location = (0, 0, z0 + 0.25)
        K.parent([stem] + balls, pv)
        bd.anims.append(K.sway([pv], deg=2.0, axis=0))
    else:
        bark = S("#B08A74", 0.85, shade_hex="#6E5148", bump=0.8) if kind == "blossom" else None
        if kind == "candy":
            bark = S("#FFF1F4", 0.6)
        K.smooth_tube("Trunk", [(0, 0, z0 - 0.02), (0.04, 0.02, z0 + 0.5), (-0.03, 0.0, z0 + 0.95)], 0.1, bark,
                      taper=[1.5, 1.0, 0.7])
        if kind == "candy":
            for k in range(6):
                pts = [(0.1 * math.cos(TAU * (t * 1.5 + k / 6)), 0.1 * math.sin(TAU * (t * 1.5 + k / 6)), z0 + 0.95 * t)
                       for t in np.linspace(0, 1, 20)]
                K.tube(f"CandyStripe{k}", pts, 0.012, S("#F4B6C8", 0.6), res=2)
        for k, (dx, dy, dz) in enumerate(((0.35, 0.1, 0.9), (-0.3, 0.15, 0.95), (0.05, -0.3, 0.88))):
            K.smooth_tube(f"Branch{k}", [(0, 0, z0 + 0.7), (dx * 0.5, dy * 0.5, z0 + dz - 0.05), (dx, dy, z0 + dz)], 0.04,
                          bark, taper=[1.0, 0.8, 0.5])
        cols = ["#F6C3D6", "#FAD4E2", "#F0B3CA"] if kind == "blossom" else ["#FFC6DD", "#D9C9F2", "#CFE6FF"]
        for k, (dx, dy, dz, r) in enumerate(((0, 0, 1.25, 0.42), (0.42, 0.12, 1.1, 0.32), (-0.38, 0.18, 1.15, 0.34),
                                              (0.08, -0.38, 1.05, 0.3), (0.0, 0.35, 1.2, 0.3))):
            p = (dx, dy, z0 + dz)
            cl = K.blob(f"Canopy{k}", [(p, r), ((dx + r * 0.4, dy, z0 + dz + r * 0.3), r * 0.7),
                                       ((dx - r * 0.3, dy + r * 0.3, z0 + dz + r * 0.25), r * 0.65)],
                        V(cols[k % 3], sheen=0.85), res=0.03, smooth=4)
            if kind == "blossom":
                K.scatter(cl, "flowers", density=40, seed=140 + k, min_nz=-0.3, noise_lo=0.3, scale=(0.8, 1.1))
            pv = K.pivot(f"CanPiv{k}", (0, 0, z0 + 0.8))
            K.parent([cl], pv)
            piv.append(pv)
        bd.anims.append(K.sway(piv, deg=1.5, axis=0, offset_step=0.2))
        if kind == "blossom":
            obs, anim = floaters("Petal", (0, 0, z0 + 1.2), 0.6, -1.1, petal_mat("#FFC2D4"), k=14, r=0.02, seed=14,
                                 squash=0.3)
        else:
            obs, anim = floaters("Sparkle", (0, 0, z0 + 0.9), 0.6, 0.7, S("#FFFFFF", 0.3, sheen=0.9), k=10, r=0.015,
                                 seed=15)
        bd.anims.append(anim)
        for i, (x, y) in enumerate(((0.6, -0.55), (-0.62, 0.5))):
            bush(f"Bush{i}", (x, y, z0 + 0.05), r=0.12, seed=145 + i)


@builder("planter_stand")
def planter_stand(spec, bd, rng):
    z0 = ground(spec, seed=151)
    ax = Vector((1, 1, 0)).normalized()
    wm = wood()
    for sgn in (-1, 1):
        p = ax * (0.34 * sgn)
        K.box(f"Post{sgn}", (0.06, 0.06, 0.95), (p.x, p.y, z0 + 0.475), wm, bevel=0.015, rot=(0, 0, 45))
        K.box(f"Foot{sgn}", (0.2, 0.07, 0.05), (p.x, p.y, z0 + 0.025), wm, bevel=0.015, rot=(0, 0, -45))
    K.box("Beam", (0.86, 0.07, 0.07), (0, 0, z0 + 0.95), wm, bevel=0.02, rot=(0, 0, 45))
    cols = ["#F4B6C8", "#C9B8F0", "#F8E4A8"]
    pivs = []
    for k, u in enumerate((-0.2, 0.0, 0.2)):
        top = ax * u + Vector((0, 0, z0 + 0.92))
        pv = K.pivot(f"BasketPiv{k}", tuple(top))
        zb = z0 + 0.5 + 0.08 * (k % 2)
        parts = []
        for j in range(3):
            a = TAU * j / 3
            parts.append(K.tube(f"Chain{k}{j}", [tuple(top), (top.x + 0.09 * math.cos(a), top.y + 0.09 * math.sin(a), zb + 0.1)],
                                0.004, MET("#D9C9F2", 0.5), res=1))
        parts.append(W.lathe(f"Basket{k}", [(0, 0), (0.06, 0), (0.1, 0.06), (0.11, 0.1), (0, 0.08)], 24,
                             S("#E2C9A8", 0.85, bump=0.9), (top.x, top.y, zb)))
        fl = leafy(f"BasketPlant{k}", [((top.x, top.y, zb + 0.12), 0.08), ((top.x + 0.05, top.y, zb + 0.14), 0.05)],
                   hex_="#8CC45C", flowers=120, seed=152 + k)
        parts.append(fl)
        for j in range(3):
            a = TAU * j / 3 + 0.5
            vine = K.smooth_tube(f"Trail{k}{j}", [(top.x + 0.1 * math.cos(a), top.y + 0.1 * math.sin(a), zb + 0.08),
                                                  (top.x + 0.12 * math.cos(a), top.y + 0.12 * math.sin(a), zb - 0.05),
                                                  (top.x + 0.11 * math.cos(a), top.y + 0.11 * math.sin(a), zb - 0.15)],
                                 0.008, V("#7FBF5E"), res=2)
            parts.append(vine)
        K.parent(parts, pv)
        pivs.append(pv)
    bd.anims.append(K.sway(pivs, deg=5, axis=0, offset_step=0.3))
    bush("Bush0", (0.32, -0.3, z0 + 0.03), r=0.08, seed=158)
