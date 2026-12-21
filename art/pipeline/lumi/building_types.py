"""Builders for the LUMI island buildings, keyed by `base_mesh` in the catalog.

Each builder takes the catalog entry and returns a `Built` whose `animate`
poses the scene for a loop phase in [0, 1). Builders only use the shared kit
in `buildings.py`, so materials, scatter and lighting stay consistent.
"""
import math
import zlib

import bpy
import numpy as np
from mathutils import Vector

from . import buildings as K
from . import geo
from . import materials as M
from . import palette as P
from . import world as W

TAU = math.tau
BUILDERS = {}


def builder(name):
    def deco(fn):
        BUILDERS[name] = fn
        return fn
    return deco


def build(spec):
    fn = BUILDERS[spec["base_mesh"]]
    bd = K.Built(spec)
    fn(spec, bd, np.random.default_rng(zlib.crc32(spec["id"].encode())))
    return bd


# ---------------------------------------------------------------------------
# palettes: (wall, trim, roof, accent, glow)
# ---------------------------------------------------------------------------
PALETTES = {
    "cream":      ("#FFF1E0", "#D9C9F2", "#FFF8F1", "#F4CDBB", "#FFD58A"),
    "strawberry": ("#FFE6EC", "#F4B6C8", "#FFF4F6", "#E98BA6", "#FFD3A8"),
    "mint":       ("#E6F4EA", "#A6D8C2", "#F4FBF5", "#F8E4A8", "#FFE4A0"),
    "lavender":   ("#EEE6FA", "#B9A6E6", "#F7F2FF", "#F4D7E5", "#FFE1B0"),
    "sky":        ("#E3EEF9", "#9DB7EA", "#F3F8FF", "#F8E4A8", "#FFE9B8"),
    "peach":      ("#FCE7DC", "#F0B49C", "#FFF4EC", "#A6D8C2", "#FFD69A"),
    "vanilla":    ("#FFF5D9", "#F2CF7A", "#FFFBEF", "#C9B8F0", "#FFE09A"),
    "moon":       ("#E4E1F5", "#8C86C9", "#F1EFFF", "#F8E4A8", "#FFF0B8"),
}


def pal(spec):
    return PALETTES.get(spec.get("palette_variant", "cream"), PALETTES["cream"])


# ---------------------------------------------------------------------------
# 奶油雲屋 cloud cottage (2x2): chimney smoke, breathing warm windows
# ---------------------------------------------------------------------------
@builder("cloud_cottage")
def cloud_cottage(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    n = spec["footprint_w"]
    _, z0 = K.plinth(n, seed=11, top_hex="#B9DC8A")
    cx, cy = 0.08, 0.12
    R, H = 0.6 * n / 2, 0.9 * n / 2
    wall_m = K.stucco("BWall", wall, sss=0.06)
    trim_m = K.stucco("BTrim", trim, rough=0.6)
    base = W.rcyl("Footing", R + 0.06, 0.12, 0.05, (cx, cy, z0 - 0.02), K.stucco("BFooting", "#E9DCCB"),
                  segs=64)
    K.scatter(base, "moss", density=90, seed=4, min_nz=-0.2, max_nz=0.9, noise_lo=0.48, scale=(0.6, 1.0))
    body = W.rcyl("Body", R, H, 0.09, (cx, cy, z0), wall_m, bulge=0.03, segs=72)
    K.scatter(body, "leaves", density=160, seed=5, min_nz=-0.35, max_nz=0.35, z_max=z0 + 0.42,
              noise_lo=0.56, scale=(0.8, 1.3))
    band = W.torus("Band", R + 0.012, 0.03, trim_m, segs=72, tsegs=10)
    band.location = (cx, cy, z0 + H - 0.05)
    # puffy cloud roof
    zr = z0 + H - 0.02
    balls = []
    for i in range(10):
        a = TAU * i / 10 + 0.2
        balls.append(((cx + math.cos(a) * R * 0.98, cy + math.sin(a) * R * 0.98, zr + 0.04),
                      0.2 + 0.03 * math.sin(i * 1.7)))
    for i in range(7):
        a = TAU * i / 7 + 0.5
        balls.append(((cx + math.cos(a) * R * 0.55, cy + math.sin(a) * R * 0.55, zr + 0.24), 0.22))
    balls += [((cx, cy, zr + 0.42), 0.25), ((cx - 0.12, cy + 0.08, zr + 0.5), 0.17)]
    roof_m = K.velvet("BCloudRoof", roof, rough=0.9, sheen=0.85)
    cloud = K.blob("CloudRoof", balls, roof_m, res=0.035, smooth=5)
    K.scatter(cloud, "flowers", density=9, seed=7, min_nz=0.55, noise_lo=0.6, scale=(0.8, 1.1))
    # chimney + smoke
    chx, chy = cx + 0.3, cy + 0.2
    ch = W.rcyl("Chimney", 0.085, 0.36, 0.03, (chx, chy, zr + 0.2), K.stucco("BChimney", accent, rough=0.7),
                segs=32)
    W.rcyl("ChimneyCap", 0.11, 0.06, 0.02, (chx, chy, zr + 0.56), trim_m, segs=32)
    puffs, anim = K.smoke_puffs("Smoke", (chx, chy, zr + 0.6), k=5, height=0.8, r=0.1)
    bd.anims.append(anim)
    # windows (front-left and front-right walls) with warm breathing glow
    glass = K.glow("BWindowGlow", glow_hex, strength=2.4, base_hex="#FFE7B5")
    fr = K.stucco("BFrame", trim, rough=0.55)
    wins = []
    for i, (deg, z, w, h) in enumerate(((-96, 0.52, 0.11, 0.13), (6, 0.54, 0.11, 0.13),
                                        (-140, 0.6, 0.08, 0.09))):
        wins += W.window(f"Win{i}", (cx, cy, z0), math.radians(deg), z * n / 2, R, w * n / 2, h * n / 2,
                         fr, glass)
    K.mark_emit([o for o in wins if "Glass" in o.name])
    bd.anims.append(K.breathe([glass], 2.4, amp=0.25))
    # door facing the camera-left
    door_m = K.stucco("BDoor", "#A6D8C2" if accent != "#A6D8C2" else "#F4B6C8", rough=0.6)
    th = math.radians(-46)
    door = W.rounded_box("Door", (1, 1, 1), door_m, bevel=0.35)
    W.place_on_wall(door, (cx, cy, z0), th, 0.25, R, 0.28, 0.5, 0.1, push=-0.02)
    dtop = geo.uv_sphere("DoorTop", r=1.0, seg=32, rings=16)
    dtop.data.materials.append(door_m)
    W.place_on_wall(dtop, (cx, cy, z0), th, 0.5, R, 0.14, 0.12, 0.05, push=0.0)
    arch = W.torus("DoorArch", 1.0, 0.09, fr, segs=40, tsegs=8)
    W.place_on_wall(arch, (cx, cy, z0), th, 0.49, R, 0.16, 0.14, 0.9, push=0.01)
    knob = geo.uv_sphere("Knob", r=0.018, seg=12, rings=6)
    knob.data.materials.append(K.metal("BGold", "#F4CE6E", rough=0.3))
    W.place_on_wall(knob, (cx, cy, z0), th + 0.12, 0.22, R, 1, 1, 1, push=0.07)
    # little wall lantern by the door
    lamp_m = K.glow("BLamp", "#FFE3A0", strength=4.0)
    lamp = geo.uv_sphere("WallLamp", r=0.045, seg=16, rings=8)
    lamp.data.materials.append(lamp_m)
    W.place_on_wall(lamp, (cx, cy, z0), th - 0.42, 0.46, R, 1, 1, 1, push=0.07)
    K.mark_emit(lamp)
    bd.anims.append(K.breathe([lamp_m], 4.0, amp=0.18, offset=1.3, cycles=2))
    # path stones from the door to the plinth edge
    d = Vector((math.cos(th), math.sin(th), 0))
    for i in range(3):
        p = Vector((cx, cy, 0)) + d * (R + 0.18 + 0.2 * i)
        W.rcyl(f"Step{i}", 0.085 - 0.006 * i, 0.04, 0.018, (p.x, p.y, z0 - 0.015),
               K.stucco("BStep", "#F1E6D8", rough=0.75), segs=24)
    # flower bushes hugging the walls
    for i, deg in enumerate((-100, 10, 60)):
        a = math.radians(deg)
        p = (cx + math.cos(a) * (R + 0.08), cy + math.sin(a) * (R + 0.08), z0 + 0.05)
        bush = K.blob(f"Bush{i}", [(p, 0.11), ((p[0] + 0.07, p[1], p[2] + 0.02), 0.08),
                                   ((p[0] - 0.05, p[1] + 0.05, p[2] + 0.04), 0.08)],
                      K.velvet("BBush", "#93C863"), res=0.02, smooth=3)
        K.scatter(bush, "flowers", density=55, seed=20 + i, min_nz=0.0, noise_lo=0.35, scale=(0.6, 0.9))


# ---------------------------------------------------------------------------
# 星露噴泉 starry dew fountain (2x2): ripples, flowing water, water stars, motes
# ---------------------------------------------------------------------------
@builder("star_fountain")
def star_fountain(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    n = spec["footprint_w"]
    _, z0 = K.plinth(n, seed=21, round_=True, top_hex="#B7DB86", flowers=True)
    # paving with mossy gaps
    disc = W.rcyl("PaveBed", 0.8 * n / 2, 0.05, 0.02, (0, 0, z0 - 0.02), K.velvet("BGapMoss", "#8FBF63"),
                  segs=72)
    K.scatter(disc, "moss", density=600, seed=3, min_nz=0.8, noise_lo=0.2, scale=(0.4, 0.7))
    tile_m = [K.stucco(f"BTile{i}", h, rough=0.74) for i, h in enumerate(("#F2E8DA", "#ECE2F2", "#F6EBDD"))]
    k = 0
    for ring, cnt in ((0.5, 14), (0.66, 18), (0.8, 22)):
        rr = ring * n / 2
        for i in range(cnt):
            a = TAU * (i + 0.5 * (cnt % 2)) / cnt + rng.uniform(-0.03, 0.03)
            K.box(f"Tile{k}", (0.15 * n / 2, rr * TAU / cnt * 0.86, 0.045),
                  (math.cos(a) * rr, math.sin(a) * rr, z0 + 0.012), tile_m[k % 3], bevel=0.014,
                  rot=(0, 0, math.degrees(a)))
            k += 1
    # basin
    stone = K.stucco("BFStone", "#EFE5F5", rough=0.66, shade_hex="#A99AC9")
    S = 0.62 * n / 2
    prof = [(0, 0.0), (S, 0.0), (S + 0.04, 0.04), (S + 0.04, 0.26)] + W.arc(S - 0.02, 0.26, 0.06, 0, 180, 8)[1:] + \
        [(S - 0.08, 0.2), (0.0, 0.2)]
    W.lathe("Basin", prof, 72, stone, (0, 0, z0))
    trim_ring = W.torus("BasinTrim", S + 0.045, 0.022, K.metal("BFGold", "#F2D48A", rough=0.35), segs=72)
    trim_ring.location = (0, 0, z0 + 0.15)
    wmat = K.water("BWater", "#A8E2F0", rings=9.0, strength=0.22)
    W.rcyl("Water", S - 0.06, 0.03, 0.012, (0, 0, z0 + 0.22), wmat, segs=72)
    # column, middle bowl and its water
    W.rcyl("Column", 0.1, 0.5, 0.04, (0, 0, z0 + 0.2), stone, bulge=-0.02, segs=36)
    bz = z0 + 0.62
    bowl_prof = [(0, 0), (0.12, 0.0)] + W.arc(0.26, 0.12, 0.08, -70, 90, 7) + [(0.2, 0.18), (0.0, 0.17)]
    W.lathe("Bowl", bowl_prof, 56, stone, (0, 0, bz - 0.08))
    W.rcyl("BowlWater", 0.235, 0.02, 0.008, (0, 0, bz + 0.07), wmat, segs=56)
    W.rcyl("Spire", 0.05, 0.22, 0.02, (0, 0, bz + 0.05), stone, segs=24)
    # falling water sheet from the bowl lip to the basin
    flow = K.flowing("BFlow", "#CBEFF8", bands=10.0, alpha=0.62)
    for j in range(8):
        a = TAU * j / 8 + 0.2
        pts = []
        for i in range(7):
            t = i / 6
            r = 0.3 + 0.24 * t ** 1.4
            z = bz + 0.12 + 0.05 * math.sin(math.pi * t * 0.7) - (bz + 0.1 - (z0 + 0.24)) * t ** 1.6
            pts.append((r * math.cos(a), r * math.sin(a), z))
        K.smooth_tube(f"Stream{j}", pts, 0.022, flow, res=3, taper=[0.8, 1.0, 1.0, 1.1, 1.2, 1.3, 1.5])
    # crowning star crystal: rotates one point (72 deg) per loop, bobs
    star_m = K.glow("BStarCore", "#FFE9A8", strength=5.0, base_hex="#FFF3CC")
    star = K.star_mesh("CrownStar", 0.19, star_m, points=5, inner=0.5, depth=0.34)
    star.rotation_euler = (math.radians(90), 0, math.radians(45))
    sp = K.pivot("StarPivot", (0, 0, bz + 0.42))
    star.location = (0, 0, bz + 0.42)
    K.parent([star], sp)
    K.mark_emit(star)
    def crown(ph):
        sp.rotation_euler = (0, 0, TAU / 5 * ph)
        sp.location = (0, 0, bz + 0.42 + 0.03 * math.sin(TAU * ph))
    bd.anims.append(crown)
    bd.anims.append(K.breathe([star_m], 5.0, amp=0.2))
    # water stars floating in the basin (emissive) + rising motes
    stars, mats = [], []
    for i in range(6):
        a = TAU * i / 6 + 0.4
        rr = S * (0.5 + 0.28 * (i % 2))
        m = K.glow(f"BWStar{i}", "#FFF0B0" if i % 2 else "#CDEFFF", strength=3.2, base_hex="#FFF8E0")
        s = K.star_mesh(f"WaterStar{i}", 0.05, m, points=5, inner=0.52, depth=0.4)
        s.location = (math.cos(a) * rr, math.sin(a) * rr, z0 + 0.25)
        s.rotation_euler = (0, 0, a)
        stars.append(s)
        mats.append((s, m))
    K.mark_emit(stars)
    bd.anims.append(K.bob(stars, amp=0.012, offset_step=0.29))
    bd.anims.append(K.twinkle(mats, 3.2, amp=0.55))
    obs, anim = K.motes("Mote", (0, 0, z0 + 0.25), S * 0.8, 0.9, k=10, hex_="#E9F7FF", strength=5.0)
    bd.anims.append(anim)

    def ripple(ph):
        K.set_wave_phase(wmat, ph)
        K.set_wave_phase(flow, ph * 2)
    bd.anims.append(ripple)
    # potted flowers on the plaza edge
    for i, deg in enumerate((200, 250, 20)):
        a = math.radians(deg)
        p = (math.cos(a) * 0.84 * n / 2, math.sin(a) * 0.84 * n / 2)
        W.rcyl(f"Pot{i}", 0.07, 0.1, 0.02, (p[0], p[1], z0), K.stucco("BPot", "#F0B49C", rough=0.72), segs=24)
        bush = K.blob(f"PotBush{i}", [((p[0], p[1], z0 + 0.14), 0.08), ((p[0] + 0.04, p[1], z0 + 0.17), 0.06)],
                      K.velvet("BBush", "#93C863"), res=0.016, smooth=3)
        K.scatter(bush, "flowers", density=90, seed=30 + i, min_nz=0.1, noise_lo=0.3, scale=(0.55, 0.85))


# ---------------------------------------------------------------------------
# 魔法玻璃溫室 magic glass greenhouse (3x3): fairy lights, swaying vines
# ---------------------------------------------------------------------------
def _vault_glass(name, L, R, zw, mat, segs=20):
    verts, faces = [], []
    for j, x in enumerate((-L / 2, L / 2)):
        for i in range(segs + 1):
            a = math.pi * i / segs
            verts.append((x, R * math.cos(a), zw + R * math.sin(a)))
    for i in range(segs):
        faces.append((i, i + 1, segs + 1 + i + 1, segs + 1 + i))
    # gable ends (fans)
    for j, x in enumerate((-L / 2, L / 2)):
        c = len(verts)
        verts.append((x, 0, zw))
        for i in range(segs):
            a0, a1 = j * (segs + 1) + i, j * (segs + 1) + i + 1
            faces.append((c, a0, a1) if j else (c, a1, a0))
    ob = W.mesh_from(name, verts, faces, mat, smooth=True)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.012
    return ob


@builder("glass_greenhouse")
def glass_greenhouse(spec, bd, rng):
    wall, trim, roof, accent, glow_hex = pal(spec)
    n = spec["footprint_w"]
    _, z0 = K.plinth(n, seed=41, top_hex="#B5DA84")
    L, D = 2.05, 1.5
    zb, zw = z0 + 0.2, z0 + 0.92
    R = D / 2
    frame = K.metal("BIron", "#F8F2EA", rough=0.42)
    stone = K.stucco("BGHStone", "#F1E4D4", rough=0.72)
    glass = K.frosted_glass("BFrost", "#E2F5EC", rough=0.2, milk=0.16)
    # stone floor + low wall
    K.box("Floor", (L, D, 0.06), (0, 0, z0 + 0.02), K.stucco("BGHFloor", "#E8DCEB", rough=0.75), bevel=0.02)
    lw = []
    for i, (sx, sy, x, y) in enumerate(((L + 0.08, 0.1, 0, -D / 2), (L + 0.08, 0.1, 0, D / 2),
                                        (0.1, D, -L / 2, 0), (0.1, D, L / 2, 0))):
        if i == 0:     # leave a gap for the door in the front wall
            for k, xx in enumerate((-L / 4 - 0.12, L / 4 + 0.12)):
                lw.append(K.box(f"LowWallF{k}", (L / 2 - 0.2, sy, 0.2), (xx, y, z0 + 0.1), stone, bevel=0.03))
            continue
        lw.append(K.box(f"LowWall{i}", (sx, sy, 0.2), (x, y, z0 + 0.1), stone, bevel=0.03))
    for o in lw:
        K.scatter(o, "moss", density=120, seed=50 + len(o.name), min_nz=-0.3, noise_lo=0.5, scale=(0.5, 0.9))
    # glass walls (front split around the door) and vault
    panes = []
    panes.append(K.box("PaneB", (L, 0.012, zw - zb), (0, D / 2, (zb + zw) / 2), glass, bevel=0, sub=0))
    panes.append(K.box("PaneL", (0.012, D, zw - zb), (-L / 2, 0, (zb + zw) / 2), glass, bevel=0, sub=0))
    panes.append(K.box("PaneR", (0.012, D, zw - zb), (L / 2, 0, (zb + zw) / 2), glass, bevel=0, sub=0))
    for k, xx in enumerate((-L / 4 - 0.12, L / 4 + 0.12)):
        panes.append(K.box(f"PaneF{k}", (L / 2 - 0.2, 0.012, zw - zb), (xx, -D / 2, (zb + zw) / 2), glass,
                           bevel=0, sub=0))
    panes.append(_vault_glass("Vault", L, R, zw, glass))
    # iron frame: posts, rails, arches, ridge
    xs = np.linspace(-L / 2, L / 2, 7)
    for i, x in enumerate(xs):
        for y in (-D / 2, D / 2):
            if abs(x) < 0.2 and y < 0:
                continue
            K.tube(f"Post{i}{y > 0}", [(x, y, zb - 0.02), (x, y, zw)], 0.018, frame)
        K.tube(f"Arch{i}", [(x, R * math.cos(a), zw + R * math.sin(a)) for a in np.linspace(0, math.pi, 22)],
               0.02, frame)
    for y in (-D / 2, D / 2):
        K.tube(f"Rail{y > 0}", [(-L / 2, y, zw), (L / 2, y, zw)], 0.022, frame)
        K.tube(f"RailLow{y > 0}", [(-L / 2, y, zb), (L / 2, y, zb)], 0.016, frame)
    for x in (-L / 2, L / 2):
        K.tube(f"RailS{x > 0}", [(x, -D / 2, zw), (x, D / 2, zw)], 0.02, frame)
        K.tube(f"Mull{x > 0}", [(x, 0, zb), (x, 0, zw + R)], 0.016, frame)
    for a in (0.55, 1.05, math.pi / 2, 2.1, 2.6):
        K.tube(f"Purlin{a:.2f}", [(-L / 2, R * math.cos(a), zw + R * math.sin(a)),
                                 (L / 2, R * math.cos(a), zw + R * math.sin(a))], 0.014, frame)
    # cupola lantern on the ridge with a glowing finial star
    ztop = zw + R
    W.rcyl("CupolaBase", 0.2, 0.08, 0.03, (0, 0, ztop - 0.03), frame, segs=32)
    cup_glass = W.rcyl("CupolaGlass", 0.16, 0.22, 0.04, (0, 0, ztop + 0.04), glass, segs=32)
    dome = W.lathe("CupolaDome", [(0, 0)] + [(0.2 * math.cos(a), 0.17 * math.sin(a)) for a in
                                           np.linspace(0, math.pi / 2, 8)][::-1][:-1] + [(0, 0.17)],
                   32, K.stucco("BDome", "#A6D8C2", rough=0.55), (0, 0, ztop + 0.25))
    for i in range(6):
        a = TAU * i / 6
        K.tube(f"CupRib{i}", [(0.165 * math.cos(a), 0.165 * math.sin(a), ztop + 0.04),
                              (0.165 * math.cos(a), 0.165 * math.sin(a), ztop + 0.26)], 0.012, frame)
    fin_m = K.glow("BFinial", "#FFE8A6", strength=4.0, base_hex="#FFF2C8")
    fin = K.star_mesh("Finial", 0.07, fin_m, points=5, inner=0.5, depth=0.4)
    fin.location = (0, 0, ztop + 0.52)
    fin.rotation_euler = (math.radians(90), 0, math.radians(45))
    K.mark_emit(fin)
    cup_light_m = K.glow("BCupLight", "#FFE4A8", strength=3.0)
    cl = geo.uv_sphere("CupolaLight", r=0.07, seg=16, rings=8, loc=(0, 0, ztop + 0.14))
    cl.data.materials.append(cup_light_m)
    K.mark_emit(cl)
    bd.anims.append(K.breathe([fin_m, cup_light_m], 3.6, amp=0.2))
    # door: arched glass door in the front wall
    door_m = K.stucco("BGHDoor", "#A6D8C2", rough=0.55)
    for x in (-0.2, 0.2):
        K.tube(f"DoorPost{x > 0}", [(x, -D / 2 - 0.01, z0 + 0.04), (x, -D / 2 - 0.01, zw - 0.05)], 0.024, door_m)
    K.tube("DoorArch", [(0.2 * math.cos(a), -D / 2 - 0.01, zw - 0.05 + 0.2 * math.sin(a))
                        for a in np.linspace(0, math.pi, 14)], 0.024, door_m)
    panes.append(K.box("DoorGlass", (0.38, 0.012, zw - z0 - 0.12), (0, -D / 2 + 0.03, (z0 + zw) / 2),
                       glass, bevel=0, sub=0))
    # interior: glowing blossom tree, potted plants, hanging fairy lights, vines
    trunk_m = K.stucco("BTrunk", "#C08A78", rough=0.8)
    K.smooth_tube("Trunk", [(0.15, 0.1, z0 + 0.05), (0.12, 0.12, z0 + 0.35), (0.18, 0.08, z0 + 0.62)], 0.05,
                  trunk_m, taper=[1.4, 1.0, 0.7])
    canopy = K.blob("Canopy", [((0.18, 0.1, z0 + 0.78), 0.26), ((0.38, 0.12, z0 + 0.7), 0.18),
                               ((-0.02, 0.14, z0 + 0.72), 0.17), ((0.2, 0.25, z0 + 0.92), 0.16)],
                    K.velvet("BCanopy", "#F6C3D6", sheen=0.8), res=0.03, smooth=4)
    K.scatter(canopy, "flowers", density=40, seed=61, min_nz=-0.2, noise_lo=0.3, scale=(0.8, 1.1))
    blos_m = K.glow("BBlossomGlow", "#FFC2E0", strength=2.6, base_hex="#FFE0EE")
    blossoms = []
    for i in range(9):
        a = TAU * i / 9
        p = Vector((0.18, 0.12, z0 + 0.8)) + Vector((math.cos(a) * 0.27, math.sin(a) * 0.2, 0.08 * math.sin(3 * a)))
        b = geo.uv_sphere(f"Blossom{i}", r=0.03, seg=12, rings=6, loc=tuple(p))
        b.data.materials.append(blos_m)
        blossoms.append(b)
    K.mark_emit(blossoms)
    bd.anims.append(K.breathe([blos_m], 2.6, amp=0.3, offset=2.0))
    pot_m = K.stucco("BGHPot", "#F0B49C", rough=0.72)
    leafy = K.velvet("BGHLeaf", "#8EC660")
    for i, (x, y, s) in enumerate(((-0.7, 0.35, 1.0), (-0.45, -0.4, 0.8), (0.75, -0.35, 0.9), (0.7, 0.4, 1.1),
                                   (-0.8, -0.1, 0.7))):
        W.rcyl(f"GHPot{i}", 0.08 * s, 0.12 * s, 0.02, (x, y, z0 + 0.05), pot_m, segs=24)
        pl = K.blob(f"GHPlant{i}", [((x, y, z0 + 0.22 * s), 0.11 * s), ((x + 0.06, y, z0 + 0.28 * s), 0.08 * s),
                                    ((x - 0.05, y + 0.04, z0 + 0.3 * s), 0.08 * s)], leafy, res=0.02, smooth=3)
        K.scatter(pl, "flowers", density=40, seed=70 + i, min_nz=0.0, noise_lo=0.45, scale=(0.6, 0.9))
    # fairy light strings along three arches
    bulbs, bmats = [], []
    wire = K.metal("BWire", "#B9A6C9", rough=0.5)
    for j, x in enumerate((xs[1], xs[3], xs[5])):
        pts = []
        for i in range(11):
            t = i / 10
            a = math.pi * (0.12 + 0.76 * t)
            sag = 0.06 * math.sin(math.pi * (t * 4 % 1))
            pts.append((x + 0.02, R * 0.92 * math.cos(a), zw + R * 0.92 * math.sin(a) - sag))
        K.tube(f"Wire{j}", pts, 0.004, wire, res=2)
        for i in range(1, 10):
            m = K.glow(f"BBulb{(i + j) % 3}", ("#FFE3A0", "#FFD0E4", "#D9E8FF")[(i + j) % 3], strength=5.0)
            b = geo.uv_sphere(f"Bulb{j}_{i}", r=0.018, seg=10, rings=6, loc=pts[i])
            b.location.z -= 0.02
            b.data.materials.append(m)
            bulbs.append(b)
            bmats.append((b, m))
    K.mark_emit(bulbs)
    uniq = {}
    for b, m in bmats:
        uniq.setdefault(m.name, (b, m))
    bd.anims.append(K.twinkle(list(uniq.values()), 5.0, amp=0.45))
    # hanging vines from the purlins: stems + leaves, swaying on pivots
    vine_piv = []
    vine_m = K.velvet("BVine", "#8CC45C", sheen=0.5)
    for i in range(7):
        x = -0.85 + i * 0.28 + rng.uniform(-0.05, 0.05)
        a = (1.05, 2.1)[i % 2]
        top = Vector((x, R * 0.9 * math.cos(a), zw + R * 0.9 * math.sin(a)))
        pv = K.pivot(f"VinePivot{i}", tuple(top))
        ln = rng.uniform(0.28, 0.48)
        pts = [tuple(top + Vector((0.02 * math.sin(k * 1.3), 0, -ln * k / 6))) for k in range(7)]
        stem = K.smooth_tube(f"VineStem{i}", pts, 0.006, vine_m, res=2)
        leaves = []
        for k in range(1, 7):
            p = Vector(pts[k])
            lf = K.blob(f"VineLeaf{i}_{k}", [((p.x + (0.025 if k % 2 else -0.025), p.y, p.z), 0.03,
                                             (1.0, 0.7, 0.3))], vine_m, res=0.008, smooth=2)
            leaves.append(lf)
        K.parent([stem] + leaves, pv)
        vine_piv.append(pv)
    bd.anims.append(K.sway(vine_piv, deg=7.0, axis=0, offset_step=0.21))
    obs, anim = K.motes("GHMote", (0.15, 0.1, z0 + 0.3), 0.6, 0.9, k=8, hex_="#FFF2C6", strength=4.5, seed=9)
    bd.anims.append(anim)
    # outside: flower boxes along the front, ivy on the low walls
    for i, x in enumerate((-0.75, 0.75)):
        bx = K.box(f"FlowerBox{i}", (0.42, 0.12, 0.1), (x, -D / 2 - 0.13, z0 + 0.05),
                   K.stucco("BBox", "#F4CDBB", rough=0.7), bevel=0.02)
        bush = K.blob(f"BoxBush{i}", [((x - 0.12, -D / 2 - 0.13, z0 + 0.13), 0.07),
                                      ((x, -D / 2 - 0.13, z0 + 0.14), 0.08),
                                      ((x + 0.12, -D / 2 - 0.13, z0 + 0.13), 0.07)],
                      K.velvet("BBush", "#93C863"), res=0.016, smooth=3)
        K.scatter(bush, "flowers", density=120, seed=80 + i, min_nz=0.0, noise_lo=0.3, scale=(0.6, 0.85))


# more builders live in their own modules (they register on import)
from . import bt_house  # noqa: E402,F401
from . import bt_props_a  # noqa: E402,F401
from . import bt_props_b  # noqa: E402,F401
from . import bt_props_c  # noqa: E402,F401
