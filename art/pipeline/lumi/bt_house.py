"""The parametric house: 13 catalog buildings share it (body x roof x
accents from the catalog `params`), each with its own palette and accent
props, so no two read alike."""
import math

import numpy as np
from mathutils import Matrix, Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import palette as P
from . import world as W
from .bt_common import (GOLD, LEAF, Body, G, MET, S, V, aurora_mat, book, bush, chimney, cloth, door, envelope,
                        finial_star, flower_box, gold, ground, lantern, ribbon, steps_from, window)
from .building_types import builder, pal

TAU = math.tau


# ---------------------------------------------------------------- bodies
def make_body(kind, n, z0, wall_m, rng):
    s = n / 2
    if kind in ("round", "tall_round"):
        R = (0.6 if kind == "round" else 0.42) * s
        H = (0.9 if kind == "round" else 1.55) * s
        W.rcyl("Body", R, H, 0.09, (0.08, 0.1, z0), wall_m, bulge=0.03 if kind == "round" else 0.0,
               taper=0.0 if kind == "round" else 0.08, segs=72)
        return Body("round", (0.08, 0.1, 0), z0, H, R=R)
    if kind == "dome":
        R, Hd = 0.68 * s, 0.82 * s
        prof = [(0, 0), (R, 0)] + [(R * math.cos(a), Hd * math.sin(a)) for a in np.linspace(0.05, math.pi / 2, 14)]
        W.lathe("Body", prof, 72, wall_m, (0.06, 0.08, z0))
        # cream "pastry" seam rings around the dome
        for k, f in enumerate((0.18, 0.42)):
            r = R * math.sqrt(1 - f * f)
            ring = W.torus(f"Seam{k}", r + 0.01, 0.035, wall_m, segs=72, tsegs=10)
            ring.location = (0.06, 0.08, z0 + Hd * f)
        return Body("dome", (0.06, 0.08, 0), z0, Hd, R=R, dome_h=Hd)
    if kind == "octagon":
        R, H = 0.62 * s, 0.9 * s
        ob = W.rcyl("Body", R / math.cos(math.pi / 8), H, 0.04, (0.06, 0.08, z0), wall_m, segs=8)
        ob.rotation_euler = (0, 0, math.pi / 8)
        for p in ob.data.polygons:
            p.use_smooth = False
        K.soften(ob, bevel=0.02, segs=2, sub=0)
        b = Body("octagon", (0.06, 0.08, 0), z0, H, R=R)
        b.slots = [-90, 0, -135, 45]
        return b
    if kind == "square_tower":
        # solid shaft + open belfry (corner posts) under the roof
        hx = hy = 0.36 * s
        H = 1.75 * s
        Hs = H * 0.74
        K.box("Body", (2 * hx, 2 * hy, Hs), (0.04, 0.06, z0 + Hs / 2), wall_m, bevel=0.05, sub=1)
        for sx in (-1, 1):
            for sy in (-1, 1):
                K.box(f"BelfryPost{sx}{sy}", (0.1, 0.1, H - Hs), (0.04 + sx * (hx - 0.05), 0.06 + sy * (hy - 0.05),
                                                               z0 + (H + Hs) / 2), wall_m, bevel=0.03)
        for sx, sy, w, d in ((0, -1, 2 * hx, 0.1), (0, 1, 2 * hx, 0.1), (-1, 0, 0.1, 2 * hy), (1, 0, 0.1, 2 * hy)):
            K.box(f"BelfryLintel{sx}{sy}", (w + 0.02, d, 0.09), (0.04 + sx * (hx - 0.05), 0.06 + sy * (hy - 0.05),
                                                               z0 + H - 0.045), wall_m, bevel=0.03)
        K.box("BelfryFloor", (2 * hx + 0.06, 2 * hy + 0.06, 0.06), (0.04, 0.06, z0 + Hs), S("#F3E9DC", 0.72),
              bevel=0.025)
        q = S("#F3E9DC", 0.72)
        for cx, cy in ((hx, -hy), (hx, hy), (-hx, -hy)):
            for k in range(int(Hs / 0.16)):
                K.box(f"Quoin{cx > 0}{cy > 0}{k}", (0.09, 0.09, 0.11),
                      (0.04 + cx, 0.06 + cy, z0 + 0.07 + k * 0.16), q, bevel=0.025)
        b = Body("box", (0.04, 0.06, 0), z0, H, hx=hx, hy=hy)
        b.belfry = (z0 + Hs, z0 + H)
        return b
    elif kind == "long":
        hx, hy, H = 0.38 * n, 0.21 * n, 0.3 * n
    else:  # square
        hx, hy, H = 0.55 * s, 0.5 * s, 0.85 * s
    K.box("Body", (2 * hx, 2 * hy, H), (0.04, 0.06, z0 + H / 2), wall_m, bevel=0.05, sub=1)
    # corner quoins: soft stone blocks up the two visible corners
    q = S("#F3E9DC", 0.72)
    for cx, cy in ((hx, -hy), (hx, hy), (-hx, -hy)):
        for k in range(int(H / 0.16)):
            K.box(f"Quoin{cx > 0}{cy > 0}{k}", (0.09, 0.09, 0.11),
                  (0.04 + cx, 0.06 + cy, z0 + 0.07 + k * 0.16), q, bevel=0.025)
    return Body("box", (0.04, 0.06, 0), z0, H, hx=hx, hy=hy)


# ---------------------------------------------------------------- roofs
def make_roof(kind, body, roof_m, trim_m, accent, spec, rng):
    c = body.c
    zt = body.top
    if body.round:
        R = body.R
    else:
        R = max(body.hx, body.hy)
    if kind == "none":
        sky = W.lathe("Skylight", [(0.11, 0), (0.1, 0.06), (0.06, 0.1), (0, 0.11)], 32,
                      G("#FFE6B0", 2.0, base="#FFF4DA", tag="Sky"), (c.x, c.y, zt - 0.03))
        K.mark_emit(sky)
        return zt + 0.1
    if kind == "cone":
        if body.round:
            Hr = R * 1.25
            W.shingle_roof("Roof", R * 1.22, Hr, roof_m, rows=5, lip=0.07, loc=(c.x, c.y, zt - 0.03), segs=72)
            ring = W.torus("Eave", R * 1.14, 0.03, trim_m, segs=72)
            ring.location = (c.x, c.y, zt - 0.01)
            return zt + Hr * 0.95
        Hr = body.hx * 2.0
        rf = W.shingle_roof("Roof", body.hx * 1.62, Hr, roof_m, rows=5, lip=0.06, loc=(c.x, c.y, zt - 0.03), segs=4)
        rf.rotation_euler = (0, 0, math.pi / 4)
        return zt + Hr * 0.93
    if kind in ("dome", "starry_dome"):
        Rd, Hd = R * 1.08, R * 0.78
        prof = [(0, 0), (Rd, 0)] + [(Rd * math.cos(a), Hd * math.sin(a)) for a in np.linspace(0.04, math.pi / 2, 14)]
        if kind == "starry_dome":
            m = S("#5E5A9E", 0.55, sheen=0.4, shade_hex="#2C2A5A")
        else:
            m = roof_m
        dome = W.lathe("Dome", prof, 72, m, (c.x, c.y, zt - 0.02))
        ring = W.torus("DomeRing", Rd + 0.01, 0.035, trim_m, segs=72)
        ring.location = (c.x, c.y, zt)
        # ribs
        for k in range(8):
            a = TAU * k / 8 + 0.2
            pts = [(c.x + (Rd + 0.008) * math.cos(t) * math.cos(a), c.y + (Rd + 0.008) * math.cos(t) * math.sin(a),
                    zt - 0.02 + (Hd + 0.008) * math.sin(t)) for t in np.linspace(0.02, math.pi / 2 - 0.12, 10)]
            K.tube(f"Rib{k}", pts, 0.012, trim_m, res=2)
        if kind == "starry_dome":
            stars = []
            for k in range(22):
                a = rng.uniform(0, TAU)
                t = rng.uniform(0.15, 1.2)
                p = (c.x + (Rd + 0.01) * math.cos(t) * math.cos(a), c.y + (Rd + 0.01) * math.cos(t) * math.sin(a),
                     zt - 0.02 + (Hd + 0.01) * math.sin(t))
                m2 = G(("#FFF1B8", "#CFE7FF", "#FFD6EE")[k % 3], 4.0, tag=f"DS{k % 3}")
                st = K.star_mesh(f"DomeStar{k}", rng.uniform(0.025, 0.045), m2, points=5, inner=0.48, depth=0.3)
                st.location = p
                nrm = Vector(p) - Vector((c.x, c.y, zt - 0.02))
                st.rotation_euler = nrm.to_track_quat("Y", "Z").to_euler()
                stars.append((st, m2))
            K.mark_emit([s for s, _ in stars])
            uniq = {}
            for st, m2 in stars:
                uniq.setdefault(m2.name, (st, m2))
            spec["_anims"].append(K.twinkle(list(uniq.values()), 4.0, amp=0.55))
        return zt + Hd
    if kind == "onion":
        prof = [(0, 0), (R * 1.02, 0), (R * 1.12, R * 0.18), (R * 1.06, R * 0.42), (R * 0.78, R * 0.72),
                (R * 0.42, R * 0.98), (R * 0.16, R * 1.2), (R * 0.05, R * 1.36), (0, R * 1.42)]
        W.lathe("Onion", prof, 64, roof_m, (c.x, c.y, zt - 0.02))
        ring = W.torus("OnionRing", R * 1.03, 0.03, trim_m, segs=64)
        ring.location = (c.x, c.y, zt)
        for k in range(6):
            a = TAU * k / 6
            pts = [(c.x + r * 1.005 * math.cos(a), c.y + r * 1.005 * math.sin(a), zt - 0.02 + z) for r, z in prof[1:-1]]
            K.smooth_tube(f"OnionRib{k}", pts, 0.012, trim_m, res=2)
        return zt + R * 1.42
    if kind == "gable":
        hx, hy = body.hx, body.hy
        rise = hy * 0.95
        ang = math.atan2(rise, hy)
        sl = math.hypot(hy, rise) + 0.12
        for sgn in (-1, 1):
            cy = c.y + sgn * (hy / 2 + 0.04)
            K.box(f"Slope{sgn}", (2 * hx + 0.24, sl, 0.07), (c.x, cy, zt + rise / 2 - 0.02), roof_m, bevel=0.03,
                  rot=(-sgn * math.degrees(ang), 0, 0))
            # shingle rows: soft scallop tubes along the slope
            for k in range(1, 5):
                f = k / 5
                y = c.y + sgn * (hy + 0.08) * (1 - f)
                z = zt + rise * f + 0.02
                K.tube(f"Shingle{sgn}{k}", [(c.x - hx - 0.12, y, z), (c.x + hx + 0.12, y, z)], 0.022, roof_m, res=3)
        K.tube("Ridge", [(c.x - hx - 0.14, c.y, zt + rise + 0.02), (c.x + hx + 0.14, c.y, zt + rise + 0.02)], 0.04,
               trim_m, res=4)
        wall_m = bpy_mat(spec["_wall"])
        for sgn in (-1, 1):
            x = c.x + sgn * hx
            v = [(x, c.y - hy, zt - 0.01), (x, c.y + hy, zt - 0.01), (x, c.y, zt + rise)]
            v += [(x - sgn * 0.08, *q[1:]) for q in v]
            g = W.mesh_from(f"Gable{sgn}", v, [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], wall_m,
                            smooth=False)
            K.soften(g, bevel=0.015, segs=2, sub=0)
        return zt + rise
    if kind == "cloud":
        balls = []
        if body.round:
            for i in range(10):
                a = TAU * i / 10 + 0.2
                balls.append(((c.x + math.cos(a) * R * 0.98, c.y + math.sin(a) * R * 0.98, zt + 0.04), 0.2))
            balls.append(((c.x, c.y, zt + 0.3), 0.3))
        else:
            hx, hy = body.hx, body.hy
            for i in range(int(hx * 2 / 0.3) + 1):
                x = c.x - hx + i * 0.3
                for y in (c.y - hy * 0.8, c.y + hy * 0.8):
                    balls.append(((x + 0.05 * math.sin(i * 2.3), y, zt + 0.03), 0.19 + 0.05 * abs(math.sin(i * 1.7))))
                balls.append(((x + 0.12, c.y + 0.06 * math.sin(i), zt + 0.2 + 0.05 * abs(math.sin(i * 0.9))),
                              0.27 + 0.05 * math.sin(i * 1.3)))
                if i % 2:
                    balls.append(((x, c.y - 0.05, zt + 0.42), 0.2))
        cl = K.blob("CloudRoof", balls, V("#FFF8F1", sheen=0.85), res=0.035, smooth=5)
        K.scatter(cl, "flowers", density=8, seed=7, min_nz=0.55, noise_lo=0.6, scale=(0.8, 1.1))
        return zt + 0.5
    if kind == "mushroom":
        Rm = R * 1.45
        prof = [(0, -0.02), (Rm * 0.72, -0.02), (Rm, 0.02), (Rm * 1.01, 0.08), (Rm * 0.92, 0.22), (Rm * 0.7, 0.38),
                (Rm * 0.4, 0.5), (0, 0.55)]
        cap = W.lathe("MushCap", [(r, z * R * 1.6) for r, z in prof], 72,
                      M.mushroom_cap("BMushCap", P.mix_hex(accent, "#E98BA6", 0.5), P.mix_hex(accent, "#B9577A", 0.6),
                                     "#FFF6EC"), (c.x, c.y, zt - 0.04))
        cap.scale = (1, 1, 1)
        return zt + 0.55 * R * 1.6
    if kind == "strawberry":
        Rs = R * 1.18
        prof = [(0, 0), (Rs, 0)] + [(Rs * (1 - t) ** 0.8 * (1 + 0.12 * math.sin(math.pi * t)), Rs * 1.25 * t)
                                    for t in np.linspace(0.08, 1, 12)]
        berry = W.lathe("Berry", prof, 72, S("#F27C97", 0.55, sss=0.12, shade_hex="#C2456A"), (c.x, c.y, zt - 0.03))
        seeds = []
        for k in range(70):
            t = rng.uniform(0.08, 0.8)
            a = rng.uniform(0, TAU)
            r = Rs * (1 - t) ** 0.8 * (1 + 0.12 * math.sin(math.pi * t)) + 0.004
            p = (c.x + r * math.cos(a), c.y + r * math.sin(a), zt - 0.03 + Rs * 1.25 * t)
            sd = geo.uv_sphere(f"Seed{k}", r=0.014, seg=8, rings=5, loc=p, scale=(1, 0.6, 1.4))
            sd.rotation_euler = (0, 0, a)
            sd.data.materials.append(S("#FFE7A0", 0.5))
            seeds.append(sd)
        ztop = zt - 0.03 + Rs * 1.25
        leaf_m = V("#7FBF5E", sheen=0.4)
        for k in range(7):
            a = TAU * k / 7
            lf = K.blob(f"Calyx{k}", [((0.1, 0, 0), 0.09, (1.6, 0.6, 0.25))], leaf_m, res=0.015, smooth=2)
            lf.location = (c.x, c.y, ztop - 0.05)
            lf.rotation_euler = (0, math.radians(-12), a)
        K.smooth_tube("Stem", [(c.x, c.y, ztop - 0.04), (c.x + 0.02, c.y, ztop + 0.08), (c.x + 0.06, c.y + 0.01,
                                                                                         ztop + 0.14)],
                      0.022, leaf_m, taper=[1.2, 1.0, 0.8])
        return ztop + 0.1
    if kind == "hood":
        # Fluff-style fluffy hood: a soft cap that droops over the walls,
        # two round ear lumps and a pom-pom.
        Rh = R * 1.22
        prof = [(0, 0), (Rh, -0.06), (Rh * 1.04, 0.05)] + [(Rh * math.cos(a), Rh * 0.85 * math.sin(a) + 0.05)
                                                          for a in np.linspace(0.1, math.pi / 2, 12)]
        hood_m = V("#FFF7F3", sheen=0.9)
        W.lathe("Hood", prof, 72, hood_m, (c.x, c.y, zt - 0.06))
        brim = W.torus("HoodBrim", Rh * 0.98, 0.07, V("#F6C9D8", sheen=0.8), segs=72)
        brim.location = (c.x, c.y, zt - 0.06)
        ztop = zt - 0.01 + Rh * 0.85
        for sgn in (-1, 1):
            a = math.radians(-45 + sgn * 55)
            K.blob(f"Ear{sgn}", [((c.x + Rh * 0.5 * math.cos(a), c.y + Rh * 0.5 * math.sin(a), ztop + 0.02), 0.17,
                                  (0.75, 0.75, 1.35))], hood_m, res=0.02, smooth=3)
            K.blob(f"EarIn{sgn}", [((c.x + Rh * 0.5 * math.cos(a) + 0.06, c.y + Rh * 0.5 * math.sin(a) - 0.06,
                                     ztop + 0.04), 0.1, (0.5, 0.5, 1.1))], V("#F6C9D8", sheen=0.8), res=0.015,
                   smooth=3)
        pom = K.blob("PomPom", [((c.x, c.y, ztop + 0.08), 0.12)], V("#F4B6C8", sheen=0.95), res=0.02, smooth=3)
        spec["_anims"].append(K.bob([pom], amp=0.015))
        return ztop + 0.2
    return zt


def bpy_mat(m):
    return m


# ---------------------------------------------------------------- accents
def accents(spec, bd, body, rng, mats, roof_top, z0):
    wall, trim, roof, accent, glow_hex = pal(spec)
    acc = spec["params"].get("accents", [])
    trim_m, frame_m = mats["trim"], mats["frame"]
    glass = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    glows = [glass]
    win_slots = []
    if "windows" in acc:
        k = 3 if body.round else 2
        win_slots = body.window_slots(k)
    if "windows_row" in acc:
        if body.round:
            win_slots = body.window_slots(4)
        else:
            win_slots = [(-90, f * body.hx) for f in (-0.78, -0.45, 0.45, 0.78)] + [(0, 0.0)]
    if body.kind == "dome":
        zw = body.H * 0.36
    else:
        zw = min(body.H * 0.6, 0.55) if body.H < 1.2 else body.H * 0.4
    s = spec["footprint_w"] / 2
    for i, sl in enumerate(win_slots):
        w = 0.11 * s * (0.75 if body.kind == "box" and spec["footprint_w"] >= 3 else 1.0)
        window(body, f"Win{i}", sl, zw, w, w * 1.2, frame_m, glass)
        if "flower_boxes" in acc and (body.round or i < 3):
            flower_box(body, f"FBox{i}", sl, zw - w * 1.2 - 0.12, w * 2.2, seed=40 + i)
    if body.H > 1.4 and body.kind != "dome":
        # tall bodies: a second storey of windows
        for i, sl in enumerate(body.window_slots(2)):
            window(body, f"WinUp{i}", sl, body.H * 0.74, 0.08 * s, 0.1 * s, frame_m, glass)
    dslot = body.door_slot()
    if "door" in acc:
        door(body, "Door", dslot, accent if accent not in (wall,) else "#A6D8C2", frame_m,
             w=0.26 if spec["footprint_w"] == 2 else 0.32, h=0.46 if spec["footprint_w"] == 2 else 0.56)
        steps_from(body, dslot, z0)
    if "stairs" in acc:
        p, rot, n = body.frame(dslot, 0)
        for k in range(3):
            q = Vector((p.x, p.y, 0)) + n * (0.12 + 0.12 * k)
            K.box(f"Stair{k}", (0.5, 0.14, 0.06), (q.x, q.y, z0 + 0.09 - 0.03 * k), S("#F1E6D8", 0.75), bevel=0.02,
                  rot=(0, 0, math.degrees(math.atan2(n.y, n.x)) + 90))
    if "ivy" in acc or spec["geo_nodes_preset"] == "ivy_walls":
        bodies = [o for o in _objects("Body")]
        for o in bodies:
            K.scatter(o, "leaves", density=170, seed=5, min_nz=-0.35, max_nz=0.35, z_max=z0 + body.H * 0.5,
                      noise_lo=0.52, scale=(0.8, 1.3))
    if "chimney" in acc:
        if body.round:
            p = body.c + Vector((-body.R * 0.45, body.R * 0.4, 0))
        else:
            p = body.c + Vector((-body.hx * 0.5, body.hy * 0.3, 0))
        zb = body.top - 0.05
        if body.kind == "dome":
            zb = body.z0 + body.dome_h * math.sqrt(1 - 0.6 ** 2) - 0.04
        chimney("Chimney", (p.x, p.y, zb), accent, trim_m, bd, h=0.42)
    if "lanterns" in acc:
        for k, off in enumerate((-1, 1)):
            p, rot, n = body.frame(dslot, 0.42, 0.05)
            t = Vector(rot.col[0][:3])
            q = p + t * (off * 0.24) + n * 0.04
            K.tube(f"LanHook{k}", [tuple(p + t * (off * 0.24) + Vector((0, 0, 0.12))), tuple(q + Vector((0, 0, 0.12)))],
                   0.008, frame_m, res=2)
            lantern(f"Lantern{k}", (q.x, q.y, q.z - 0.14), bd, hang=0.06, offset=k * 1.3)
    if "star_finial" in acc:
        K.tube("FinialRod", [(body.c.x, body.c.y, roof_top - 0.05), (body.c.x, body.c.y, roof_top + 0.14)], 0.014,
               gold(), res=3)
        finial_star("Finial", (body.c.x, body.c.y, roof_top + 0.22), bd=bd)
    if "crescent_vane" in acc:
        K.tube("VaneRod", [(body.c.x, body.c.y, roof_top - 0.05), (body.c.x, body.c.y, roof_top + 0.36)], 0.013,
               gold(), res=3)
        pv = K.pivot("VanePivot", (body.c.x, body.c.y, roof_top + 0.3))
        cm = G("#FFF0B8", 3.0, base="#FFF7DA", tag="Cres")
        cr = W.crescent("Crescent", 0.11, cm, thick=0.25)
        cr.location = (body.c.x + 0.1, body.c.y, roof_top + 0.3)
        arrow = K.tube("VaneArrow", [(body.c.x - 0.16, body.c.y, roof_top + 0.3), (body.c.x + 0.02, body.c.y,
                                                                                  roof_top + 0.3)], 0.01, gold())
        tail = K.star_mesh("VaneTail", 0.05, gold(), points=4, inner=0.45, depth=0.3)
        tail.location = (body.c.x - 0.18, body.c.y, roof_top + 0.3)
        tail.rotation_euler = (math.radians(90), 0, 0)
        K.parent([cr, arrow, tail], pv)
        K.mark_emit(cr)

        def vane(ph):
            pv.rotation_euler = (0, 0, math.radians(35) * math.sin(TAU * ph))
        bd.anims.append(vane)
        bd.anims.append(K.breathe([cm], 3.0, amp=0.2))
    if "balcony" in acc and body.round:
        zb = body.z0 + body.H * 0.55
        for a0 in (-150,):
            arc = [(body.c.x + (body.R + 0.16) * math.cos(math.radians(a)),
                    body.c.y + (body.R + 0.16) * math.sin(math.radians(a))) for a in np.linspace(a0, a0 + 110, 14)]
            floor_pts = [(x, y, zb) for x, y in arc]
            K.tube("BalconyFloor", floor_pts, 0.06, trim_m, res=3)
            K.tube("BalconyRail", [(x, y, zb + 0.16) for x, y in arc], 0.014, frame_m, res=2)
            for k, (x, y) in enumerate(arc[::2]):
                K.tube(f"Baluster{k}", [(x, y, zb), (x, y, zb + 0.16)], 0.01, frame_m, res=2)
            bush("BalconyPlant", (arc[3][0], arc[3][1], zb + 0.08), r=0.06, seed=12)
    if "bell" in acc:
        # open belfry window with a swinging bell (square tower)
        z_lo, z_hi = getattr(body, "belfry", (body.top - 0.4, body.top))
        top = Vector((body.c.x, body.c.y, z_hi - 0.1))
        bell_piv = K.pivot("BellPivot", tuple(top))
        prof = [(0, 0.0), (0.05, -0.005), (0.1, -0.05), (0.12, -0.16), (0.16, -0.22), (0.15, -0.24), (0, -0.24)]
        bell = W.lathe("Bell", prof, 40, gold(), tuple(top))
        clap = geo.uv_sphere("Clapper", r=0.03, seg=12, rings=6, loc=tuple(top + Vector((0, 0, -0.23))))
        clap.data.materials.append(MET("#C9A15A", 0.4))
        K.tube("BellBeam", [tuple(top - Vector((0, body.hy, 0))), tuple(top + Vector((0, body.hy, 0)))], 0.022,
               S(WOOD_DARK_(), 0.7))
        K.parent([bell, clap], bell_piv)
        bd.anims.append(K.sway([bell_piv], deg=14, axis=1))
    if "clock" in acc:
        slot = (-90, 0.0) if not body.round else -45
        zc = body.H * (0.62 if body.H > 1.4 else 0.7)
        face = W.rcyl("ClockFace", 0.15, 0.03, 0.012, (0, 0, 0), S("#FFF8EC", 0.5), segs=48)
        p, rot, n = body.frame(slot, zc, 0.02)
        face.matrix_world = Matrix.Translation(p) @ rot
        ring_m = G("#FFE4A6", 2.0, base=GOLD, tag="ClockRing")
        ring = W.torus("ClockRing", 0.155, 0.018, ring_m, segs=48)
        ring.matrix_world = Matrix.Translation(p + n * 0.03) @ rot
        K.mark_emit(ring)
        for k in range(12):
            a = TAU * k / 12
            tk = K.box(f"Tick{k}", (0.012, 0.03, 0.008), (0, 0, 0), S("#8C86C9", 0.5), bevel=0.003, sub=0)
            tk.matrix_world = Matrix.Translation(p + n * 0.035) @ rot @ Matrix.Rotation(a, 4, "Z") @ \
                Matrix.Translation((0, 0.11, 0))
        hp = K.pivot("HandPivot")
        hp.matrix_world = Matrix.Translation(p + n * 0.04) @ rot
        base_m = hp.matrix_world.copy()
        hand = K.box("HourHand", (0.014, 0.08, 0.008), (0, 0.035, 0), gold(), bevel=0.003, sub=0)
        hand2 = K.box("MinHand", (0.01, 0.11, 0.008), (0, 0.05, 0.004), gold(), bevel=0.003, sub=0)
        hand.parent = hp
        hand2.parent = hp

        def clock(ph):
            hp.matrix_world = base_m @ Matrix.Rotation(-TAU * ph, 4, "Z")
        bd.anims.append(clock)
        bd.anims.append(K.breathe([ring_m], 2.0, amp=0.25))
    if "banners" in acc:
        for k, sl in enumerate((body.window_slots(2) if body.round else [(-90, -body.hx * 0.55), (0, 0.0)])):
            p, rot, n = body.frame(sl, body.H * 0.92, 0.04)
            col = (accent, trim)[k % 2]
            m = V(col, sheen=0.5)
            base = Matrix.Translation(p + n * 0.02 - Vector(rot.col[0][:3]) * 0.09) @ rot
            ob, anim = cloth(f"Banner{k}", 0.18, 0.42, m, base, nx=6, ny=10, amp=0.02, k=1.2, pinned="top")
            bd.anims.append(anim)
            K.tube(f"BannerRod{k}", [tuple(p + n * 0.03 - Vector(rot.col[0][:3]) * 0.12),
                                     tuple(p + n * 0.03 + Vector(rot.col[0][:3]) * 0.12)], 0.012, gold(), res=2)
            st = K.star_mesh(f"BannerStar{k}", 0.04, G("#FFF0B8", 2.0, tag="BS"), points=5, inner=0.5, depth=0.3)
            K.mark_emit(st)
            sp = p + n * 0.045 + Vector((0, 0, -0.16))
            st.location = sp
            st.rotation_euler = n.to_track_quat("Y", "Z").to_euler()
    if "columns" in acc:
        col_m = S("#FBF5EC", 0.6)
        R = (body.R if body.round else max(body.hx, body.hy)) + 0.12
        for k, a in enumerate(range(-160, 50, 30)):
            x = body.c.x + R * math.cos(math.radians(a))
            y = body.c.y + R * math.sin(math.radians(a))
            W.rcyl(f"Column{k}", 0.05, body.H * 0.86, 0.015, (x, y, z0), col_m, segs=24)
            W.rcyl(f"ColCap{k}", 0.075, 0.05, 0.015, (x, y, z0 + body.H * 0.86), col_m, segs=24)
            W.rcyl(f"ColBase{k}", 0.075, 0.05, 0.015, (x, y, z0), col_m, segs=24)
        ring = W.torus("Entablature", R, 0.045, col_m, segs=72)
        ring.location = (body.c.x, body.c.y, z0 + body.H * 0.9)
    if "flask" in acc:
        p, rot, n = body.frame(body.window_slots(1)[0], 0.0, 0.32)
        x, y = p.x, p.y
        glass = K.frosted_glass("BFlaskGlass", "#E8FFF4", rough=0.1, milk=0.08)
        liq_m = G("#9FF0C8", 2.6, base="#CFFBE4", tag="Potion")
        W.lathe("FlaskBody", [(0, 0), (0.16, 0.0), (0.2, 0.08), (0.2, 0.18), (0.14, 0.27), (0.05, 0.31),
                              (0.05, 0.42), (0.065, 0.44), (0, 0.44)], 40, glass, (x, y, z0))
        W.lathe("Potion", [(0, 0.01), (0.15, 0.01), (0.185, 0.08), (0.185, 0.16), (0, 0.16)], 40, liq_m, (x, y, z0))
        cork = W.rcyl("Cork", 0.055, 0.06, 0.015, (x, y, z0 + 0.43), S(WOOD_(), 0.8), segs=20)
        K.mark_emit(_objects("Potion"))
        bubbles = []
        for k in range(7):
            b = geo.uv_sphere(f"PotBub{k}", r=0.018 + 0.006 * (k % 3), seg=12, rings=6)
            b.data.materials.append(G("#D8FFE9", 3.0, tag="Bub"))
            bubbles.append(b)
        K.mark_emit(bubbles)

        def bubbling(ph):
            for k, b in enumerate(bubbles):
                t = (ph + k / len(bubbles)) % 1.0
                b.location = (x + 0.06 * math.sin(TAU * (t + k * 0.3)), y + 0.04 * math.cos(TAU * k / 7),
                              z0 + 0.05 + 0.6 * t)
                sc = max(1e-3, math.sin(math.pi * t) * (0.6 + 0.6 * t))
                b.scale = (sc,) * 3
        bd.anims.append(bubbling)
        bd.anims.append(K.breathe([liq_m], 2.6, amp=0.25))
    if "flag" in acc:
        top = roof_top + 0.05
        K.tube("FlagPole", [(body.c.x, body.c.y, roof_top - 0.1), (body.c.x, body.c.y, top + 0.45)], 0.014, gold())
        ball = geo.uv_sphere("PoleBall", r=0.03, seg=12, rings=6, loc=(body.c.x, body.c.y, top + 0.47))
        ball.data.materials.append(gold())
        base = Matrix.Translation((body.c.x, body.c.y, top + 0.43)) @ Matrix.Rotation(math.radians(-60), 4, "Z")
        ob, anim = cloth("Flag", 0.34, 0.2, V(accent, sheen=0.5), base, nx=12, ny=6, amp=0.045, k=1.6)
        bd.anims.append(anim)
    if "mailbox" in acc:
        p, rot, n = body.frame(dslot, 0, 0.5)
        t = Vector(rot.col[0][:3])
        q = p + t * 0.32
        K.tube("MailPost", [(q.x, q.y, z0), (q.x, q.y, z0 + 0.3)], 0.02, S(WOOD_(), 0.8))
        mb = W.rounded_box("MailBox", (0.18, 0.1, 0.1), S("#E98BA6", 0.6), bevel=0.04, loc=(q.x, q.y, z0 + 0.35))
        mb.rotation_euler = (0, 0, math.atan2(n.y, n.x))
        flag = K.box("MailFlag", (0.012, 0.012, 0.09), (q.x, q.y + 0.06, z0 + 0.4), S("#F8E4A8", 0.6), bevel=0.003)
    if "letters" in acc or "mailbox" in acc:
        env = []
        for k in range(5):
            a = TAU * k / 5
            r = (body.R if body.round else body.hx) + 0.28
            loc = (body.c.x + r * math.cos(a), body.c.y + r * math.sin(a), body.top + 0.1 + 0.08 * (k % 2))
            env += envelope(f"Letter{k}", loc, (15 * math.sin(a), 10, math.degrees(a)), s=1.0,
                            seal=("#E98BA6", "#9DB7EA", "#F2CF7A")[k % 3])
        pv = K.pivot("LetterPivot", (body.c.x, body.c.y, 0))
        K.parent(env, pv)

        def orbit(ph):
            pv.rotation_euler = (0, 0, TAU / 5 * ph)
            pv.location = (0, 0, 0.03 * math.sin(TAU * ph))
        bd.anims.append(orbit)
    if "scrolls" in acc:
        p, rot, n = body.frame(dslot, 0, 0.3)
        t = Vector(rot.col[0][:3])
        for k in range(5):
            q = p + t * (0.28 + 0.07 * (k % 3)) + n * (0.05 * (k // 3))
            sc = W.rcyl(f"Scroll{k}", 0.03, 0.24, 0.01, (0, 0, 0), S("#FFF3DA", 0.7), segs=20)
            sc.location = (q.x, q.y, z0 + 0.04 + 0.06 * (k // 3))
            sc.rotation_euler = (math.radians(90), 0, math.atan2(n.y, n.x))
            tie = W.torus(f"ScrollTie{k}", 0.032, 0.006, S(("#E98BA6", "#9DB7EA")[k % 2], 0.6), segs=20)
            tie.location = sc.location
            tie.rotation_euler = sc.rotation_euler
    if "aurora" in acc:
        R = (body.R if body.round else body.hx) + 0.2
        am = aurora_mat("BAurora", strength=3.2)
        for k in range(2):
            zr = body.top + 0.05 + 0.18 * k

            def path(t, zr=zr, k=k):
                a = math.radians(-200 + 250 * t) + k * 0.6
                return Vector((body.c.x + (R + 0.1 * k) * math.cos(a), body.c.y + (R + 0.1 * k) * math.sin(a),
                               zr + 0.12 * math.sin(TAU * t)))
            ob, anim = ribbon(f"Aurora{k}", path, 0.26 - 0.06 * k, am, n=40, amp=0.05)
            K.mark_emit(ob)
            bd.anims.append(anim)
    if "yarn" in acc:
        p, rot, n = body.frame(dslot, 0, 0.36)
        t = Vector(rot.col[0][:3])
        cols = ["#F4B6C8", "#C9B8F0", "#A6D8C2"]
        balls = []
        for k in range(3):
            q = p + t * (0.22 + 0.13 * k) + n * (0.05 * (k % 2))
            r = 0.07 - 0.01 * k
            ball = geo.uv_sphere(f"Yarn{k}", r=r, seg=24, rings=12, loc=(q.x, q.y, z0 + r))
            ball.data.materials.append(V(cols[k], sheen=0.6))
            for j in range(4):
                w = W.torus(f"YarnWrap{k}{j}", r * 1.01, 0.005, V(P.mix_hex(cols[k], "#FFFFFF", 0.3), 0.6), segs=32)
                w.location = ball.location
                w.rotation_euler = (math.radians(90), 0, j * math.pi / 4)
                w.parent = None
            balls.append(ball)
        # a spool on a stand that spins
        q = p - t * 0.3
        K.tube("SpoolStand", [(q.x, q.y, z0), (q.x, q.y, z0 + 0.32)], 0.014, S(WOOD_(), 0.8))
        sp = K.pivot("SpoolPivot", (q.x, q.y, z0 + 0.22))
        spool = W.rcyl("Spool", 0.06, 0.14, 0.015, (q.x, q.y, z0 + 0.15), V("#F4B6C8", 0.6), segs=32)
        for zz in (0.15, 0.29):
            W.rcyl(f"SpoolEnd{zz}", 0.085, 0.015, 0.006, (q.x, q.y, z0 + zz - 0.007), S(WOOD_(), 0.7), segs=32)
        K.parent([spool] + _objects("SpoolEnd"), sp)
        bd.anims.append(lambda ph: setattr(sp, "rotation_euler", (0, 0, TAU / 4 * ph)))
    return glows


def WOOD_():
    return "#C9A184"


def WOOD_DARK_():
    return "#A98068"


def _objects(prefix):
    import bpy
    return [o for o in bpy.data.objects if o.name.startswith(prefix)]


@builder("house")
def house(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    prm = spec.get("params", {})
    n = spec["footprint_w"]
    z0 = ground(spec, seed=zlib_seed(spec))
    wall_m = S(wall, 0.66, sss=0.06)
    spec["_wall"] = wall_m
    spec["_anims"] = bd.anims
    body = make_body(prm.get("body", "round"), n, z0, wall_m, rng)
    trim_m = S(trim, 0.6)
    mats = {"trim": trim_m, "frame": S(trim, 0.55)}
    # soft footing with moss around the base
    if body.round:
        foot = W.rcyl("Footing", body.R + 0.06, 0.12, 0.05, (body.c.x, body.c.y, z0 - 0.02), S("#E9DCCB", 0.72),
                      segs=64)
    else:
        foot = K.box("Footing", (2 * body.hx + 0.12, 2 * body.hy + 0.12, 0.12), (body.c.x, body.c.y, z0 + 0.04),
                     S("#E9DCCB", 0.72), bevel=0.04)
    K.scatter(foot, "moss", density=90, seed=4, min_nz=-0.2, max_nz=0.9, noise_lo=0.48, scale=(0.6, 1.0))
    roof_kind = prm.get("roof", "cone")
    roof_m = S(roof, 0.62) if roof_kind not in ("cone", "gable") else S(P.mix_hex(roof, trim, 0.55), 0.62)
    top = make_roof(roof_kind, body, roof_m, trim_m, accent, spec, rng)
    accents(spec, bd, body, rng, mats, top, z0)
    glass = G(glow_hex, 2.4, base="#FFE7B5", tag="Win")
    bd.anims.append(K.breathe([glass], 2.4, amp=0.25))
    # bushes hugging the walls, away from the door
    for i, deg in enumerate((-120, 25, 75, -170)[: 2 + n // 2]):
        if body.round:
            a = math.radians(deg)
            r = body.R + 0.1
            p = (body.c.x + math.cos(a) * r, body.c.y + math.sin(a) * r, z0 + 0.05)
        else:
            p = (body.c.x + body.hx + 0.1, body.c.y + (i - 1) * body.hy * 0.8, z0 + 0.05) if i % 2 else \
                (body.c.x + (i - 1) * body.hx * 0.6 - 0.3, body.c.y - body.hy - 0.1, z0 + 0.05)
        bush(f"Bush{i}", p, r=0.1, seed=20 + i)
    spec.pop("_wall", None)
    spec.pop("_anims", None)


def zlib_seed(spec):
    import zlib
    return zlib.crc32(spec["id"].encode()) % 97 + 3
