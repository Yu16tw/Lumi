"""What lies around the island: the rock of its cliffs, far mountains above the clouds,
floating rocks, trees and stones of the shore, clouds. Cycles, same sky, sun and tone
mapping as buildings and ground.

    python render_scenery.py [name,name|all] [--look]

-> app/assets/scenery/*.webp (transparent, premultiplied edges)
"""
import argparse
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import render_ground as G  # noqa: E402
from lumi import buildings as K, geo, palette as P  # noqa: E402

OUT = os.path.join(G.ROOT, "app", "assets", "scenery")
RAW = os.path.join(os.path.dirname(G.RAW), "scenery")
N = G.N


# ---------------------------------------------------------------------- helpers
def free_noise(x, y, seed, scale=1.0, octaves=5, ridge=False):
    """Noise without a period (the period of 4 units is far outside when scaled)."""
    s, w, t = 0, 0.5, 0
    for o in range(octaves):
        k = G.pnoise(np.asarray(x) * scale * 2 ** o / 8 + 1.37 * o, np.asarray(y) * scale * 2 ** o / 8 + 2.11 * o, 32, seed + o)
        k = 1 - np.abs(2 * k - 1) if ridge else k
        s, t = s + w * k, t + w
        w *= 0.5
    return s / t


def sheet(name, v, c, shape, mat):
    ny, nx = shape
    i = np.arange(nx * ny).reshape(ny, nx)
    f = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.reshape(-1, 3).tolist(), [], f.tolist())
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([c.reshape(-1, 3), np.ones((nx * ny, 1))], 1).astype(np.float32).ravel())
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    return ob


def lerp3(stops, t):
    """Colour ramp over t: [(0, '#..'), (1, '#..')]"""
    t = np.asarray(t)
    out = np.zeros(t.shape + (3,))
    xs = [s[0] for s in stops]
    cs = np.array([P.lin(s[1])[:3] for s in stops])
    for k in range(3):
        out[..., k] = np.interp(t, xs, cs[:, k])
    return out


def camera(width, height, res_x, middle_z=0.0, pitch=30.0):
    """The direction the island is seen from."""
    cd = bpy.data.cameras.new("Cam")
    cd.type, cd.ortho_scale = "ORTHO", max(width, height)
    ob = bpy.data.objects.new("Cam", cd)
    geo.link(ob)
    a, b = math.radians(45), math.radians(pitch)
    d = np.array([math.cos(b) * math.sin(a), -math.cos(b) * math.cos(a), math.sin(b)]) * 40
    ob.location = (d[0], d[1], d[2] + middle_z)
    ob.rotation_euler = (math.pi / 2 - b, 0, a)
    scn = bpy.context.scene
    scn.camera = ob
    scn.render.resolution_x, scn.render.resolution_y = res_x, round(res_x * height / width)


# ---------------------------------------------------------------------- cliff: 4 units wide without a seam, 2 high
CLIFF_H = 2.0


def cliff():
    """Weathered rock like that of the floating stones: bent layers of uneven thickness,
    broken into blocks, deep clefts, cushions of moss and hanging green."""
    nx, nz = 1000, 500
    x, z = np.meshgrid(np.linspace(-0.4, N + 0.4, nx), np.linspace(0.06, -CLIFF_H - 0.06, nz))
    per = lambda sx, sz, seed, oct_=4: G.fbm(x, z * sz + seed * 0.37, sx, seed, oct_)
    ridge = lambda n, sz, seed: 1 - np.abs(2 * G.pnoise(x, z * sz + seed * 0.31, n, seed) - 1)
    d = -z + 0.42 * (per(3, 0.8, 11) - 0.5) + 0.10 * (per(10, 1.0, 12) - 0.5)
    # layers: borders at uneven depths, soft steps between them
    edges = np.array([0.0, 0.22, 0.52, 0.66, 1.02, 1.36, 1.55, 1.95, 2.4])
    R = G.rnd(14)
    k = np.clip(np.searchsorted(edges, d) - 1, 0, len(edges) - 2)
    f = (d - edges[k]) / (edges[k + 1] - edges[k])
    tone, out = np.array([0.20, 0.75, 0.05, 0.55, 0.95, 0.30, 0.70, 0.15, 0.5]), np.array([0.10, 0.17, 0.05, 0.20, 0.12, 0.06, 0.18, 0.10, 0.1])
    bulge = out[k] * np.clip(np.minimum(f * 3.4, (1 - f) * 2.4), 0, 1) ** 0.75
    big = 0.42 * ridge(3, 0.35, 15) * ridge(5, 0.5, 16)                      # buttresses that run down
    rough = 0.16 * ridge(12, 1.0, 17) + 0.08 * per(20, 1.0, 18) + 0.03 * per(60, 1.0, 19, 2)
    cleft = np.clip(1 - np.abs(G.pnoise(x, z * 0.22 + 5, 9, 20) - 0.5) / 0.05, 0, 1) * np.clip(per(5, 0.6, 21) * 2.4 - 0.9, 0, 1)
    y = -(bulge + big + rough - 0.16 * cleft)
    c = lerp3([(0, "#E8C4A0"), (0.35, "#DDB392"), (0.7, "#CCA08E"), (1, "#EFD5B8")], np.clip(tone[k] + 0.5 * (per(14, 1.0, 22) - 0.5), 0, 1))
    c = c * (0.76 + 0.30 * per(24, 1.0, 23) + 0.20 * big / 0.42)[..., None] * (1 - 0.40 * cleft)[..., None]
    up = np.clip(np.gradient(y, axis=0) * 60, 0, 1)                          # moss lies where the rock looks up
    moss = np.clip((per(6, 1.0, 24) - 0.40) * 5, 0, 1) * np.clip(1.25 - d * 0.75, 0, 1) * (0.25 + 0.75 * up)
    c = c * (1 - moss[..., None]) + lerp3([(0, "#86B665"), (1, "#BBDC8A")], per(30, 1.0, 25)) * moss[..., None]
    sheet("Cliff", np.stack([x, y, z], -1), c, x.shape, G.paint("CliffM", rough=0.84, bump=0.55, grain=14))
    H, V, R = G.Heap(), G.Heap(), G.rnd(26)
    bv, bf = G.leaf_blade(1, 0.62, 0.35)
    front = lambda px, pz: float(y[int(np.clip((0.06 - pz) / (CLIFF_H + 0.12) * nz, 0, nz - 1)), int(np.clip((px % N + 0.4) / (N + 0.8) * nx, 0, nx - 1))])
    for _ in range(90):
        px, pz, s = R.random() * N, -R.random() ** 1.5 * 1.7, 0.030 + 0.045 * R.random()
        yy, col = front(px, pz), ["#A6CF78", "#93C067", "#BFE08D"][R.integers(3)]
        for q in (px - N, px, px + N):
            for m in range(4):
                H.add(G.BALL3[0], G.BALL3[1], col, (q + (m - 1.5) * s * 0.9, yy - 0.01, pz + 0.012 * (m % 2)), 0, (s, s * 0.8, s * 0.62))
    for _ in range(34):
        px, l, g = R.random() * N, 0.18 + 0.62 * R.random() ** 1.4, ["#8CC06B", "#A8D37F", "#7BB062"]
        for q in (px - N, px, px + N):
            for i in range(int(l / 0.034)):
                t = i * 0.034
                sx, yy = 0.035 * math.sin(t * 6 + px * 9), front(px, -t) - 0.05
                a = (i % 2) * math.pi + 0.5 * math.sin(i * 1.7)
                V.add(bv, bf, g[i % 3], (q + sx, yy, -t), a, (0.075, 0.075, -0.075))
                if i % 7 == 6 and px * 10 % 1 > 0.6:
                    V.add(G.BALL2[0], G.BALL2[1], "#F7C3D6", (q + sx + 0.02, yy - 0.03, -t), 0, (0.018, 0.014, 0.018))
    H.build("Moss", G.paint("MossM", rough=0.8, bump=0.3, sheen=0.4))
    V.build("Vines", G.paint("VineM", rough=0.6, bump=0.0, sss=0.1))


def cliff_camera(res):
    m = 64
    cd = bpy.data.cameras.new("Front")
    cd.type, cd.ortho_scale = "ORTHO", N * (res + 2 * m) / res
    ob = bpy.data.objects.new("Front", cd)
    geo.link(ob)
    ob.location, ob.rotation_euler = (N / 2, -20, -CLIFF_H / 2), (math.pi / 2, 0, 0)
    scn = bpy.context.scene
    scn.camera = ob
    scn.render.resolution_x, scn.render.resolution_y = res + 2 * m, round(res * CLIFF_H / N)
    return m


# ---------------------------------------------------------------------- mountains above the clouds
def peak(seed, height, tips, snow, rock):
    def f():
        n = 420
        x, y = np.meshgrid(np.linspace(-3.2, 3.2, n), np.linspace(3.2, -3.2, n))
        h = np.zeros_like(x)
        for px, py, ph, w in tips:
            r = np.hypot(x - px, y - py)
            a = np.arctan2(y - py, x - px)
            w2 = w * (1 + 0.16 * np.sin(a * 3 + seed) + 0.10 * np.sin(a * 7 + seed * 2))
            h = np.maximum(h, ph * np.clip(1 - r / w2, 0, 1) ** 1.28)
        rid = free_noise(x, y, seed, 1.0, 6, ridge=True)
        fine = free_noise(x, y, seed + 40, 3.0, 4)
        h = h * (0.66 + 0.55 * rid) + 0.10 * (fine - 0.5) * np.clip(h, 0, 1)
        h *= height
        gx, gy = np.gradient(h, 6.4 / (n - 1))
        steep = np.hypot(gx, gy)
        c = lerp3([(0, rock[0]), (0.5, rock[1]), (1, rock[2])], np.clip(h / height + 0.25 * (fine - 0.5), 0, 1))
        s = np.clip((h / height - snow + 0.34 * (rid - 0.5)) * 9, 0, 1) * np.clip(1.75 - steep * 0.42, 0.05, 1)
        c = c * (1 - s[..., None]) + np.array(P.lin("#FFFFFF")[:3]) * s[..., None]
        green = np.clip((0.40 - h / height) * 4, 0, 1) * np.clip(1.5 - steep * 0.5, 0, 1)
        c = c * (1 - 0.55 * green[..., None]) + lerp3([(0, "#A9CFA6"), (1, "#CFE6BE")], fine) * 0.55 * green[..., None]
        ob = sheet("Peak", np.stack([x, y, h], -1), c, x.shape, G.paint("PeakM", rough=0.85, bump=0.35, grain=8, sss=0.03))
        import bmesh                                                  # nothing but the mountain: the plain around it goes
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 0.10 * height], context="VERTS")
        bm.to_mesh(ob.data)
        bm.free()
        camera(5.6, 4.4, 768, middle_z=height * 0.42, pitch=20)
    return f


# ---------------------------------------------------------------------- floating rocks
def floating(seed, tree, falls=False):
    def f():
        R = G.rnd(seed)
        n_a, n_t = 180, 120
        a, t = np.meshgrid(np.linspace(0, 2 * math.pi, n_a), np.linspace(0, 1, n_t))
        ca, sa = np.cos(a), np.sin(a)
        wob = 1 + 0.16 * np.sin(a * 3 + seed) + 0.09 * np.sin(a * 5 + seed * 1.7)
        r = 0.95 * wob * (1 - t ** 1.5) ** 0.85 * (1 + 0.20 * (free_noise(ca * 2 + 9, sa * 2 + t * 5, seed, 3, 5, True) - 0.5) * np.clip(t * 8, 0, 1))
        z = -1.55 * t ** 0.9 + 0.08 * np.sin(t * 30 + 2 * np.sin(a * 2)) * np.clip(t * 6, 0, 1) * (1 - t)
        c = lerp3([(0, "#E3BE9C"), (0.35, "#CFA28C"), (0.7, "#B08FA4"), (1, "#9A86B4")], np.clip(t + 0.2 * (free_noise(a * 2, t * 9, seed + 5, 3) - 0.5), 0, 1))
        c = c * (0.85 + 0.3 * free_noise(a * 3, t * 14, seed + 6, 4))[..., None]
        sheet("Rock", np.stack([r * ca, r * sa, z], -1), c, a.shape, G.paint("RockM", rough=0.8, bump=0.5, grain=12))
        # grass on top
        q = np.linspace(0, 1, 40)
        a2, q2 = np.meshgrid(np.linspace(0, 2 * math.pi, n_a), q)
        w2 = 1 + 0.16 * np.sin(a2 * 3 + seed) + 0.09 * np.sin(a2 * 5 + seed * 1.7)
        rr = 0.99 * w2 * q2
        zz = 0.10 * (1 - q2 ** 4) + 0.05 * (free_noise(rr * np.cos(a2) * 2, rr * np.sin(a2) * 2, seed + 8, 2) - 0.5) - 0.06 * q2 ** 12
        cg = lerp3([(0, "#A8D37C"), (1, "#CBE89E")], free_noise(rr * np.cos(a2) * 5, rr * np.sin(a2) * 5, seed + 9, 2))
        sheet("Lawn", np.stack([rr * np.cos(a2), rr * np.sin(a2), zz], -1)[::-1], cg[::-1], a2.shape, G.paint("LawnM", rough=0.75, bump=0.3, sheen=0.3))
        F = G.Heap()
        for _ in range(120):
            b, l = R.random() * 6.283, 0.06 + 0.10 * R.random()
            w = 0.985 * (1 + 0.16 * math.sin(b * 3 + seed) + 0.09 * math.sin(b * 5 + seed * 1.7))
            F.add(G.BALL2[0], G.BALL2[1], ["#A9D47C", "#BBDF8E", "#9CCB74"][R.integers(3)], (w * math.cos(b), w * math.sin(b), -l * 0.4), 0, (0.035, 0.035, l * 0.8))
        fv, ff, sh = G.petal_flower()
        for _ in range(9):
            b, w = R.random() * 6.283, 0.35 + 0.5 * R.random()
            F.add(fv, ff, ["#F9B8CF", "#FFFFFF", "#D3BCF5", "#FFE08A"][R.integers(4)], (w * math.cos(b), w * math.sin(b), 0.14), b, (0.05,) * 3, shade=sh)
        F.build("Fringe", G.paint("FringeM", rough=0.7, bump=0.1, sheen=0.4))
        if tree:
            TREES[tree]((0.05, 0.10, 0.08), 0.78)
        camera(2.7, 3.1, 384, middle_z=-0.18)
    return f


# ---------------------------------------------------------------------- trees and stones of the shore
def round_tree(cols, trunk="#A98068", dots=None):
    def t(at=(0, 0, 0), s=1.0):
        R, H, W = G.rnd(int(sum(map(ord, cols[0])))), G.Heap(), G.Heap()
        W.add(G.BALL3[0], G.BALL3[1], trunk, (at[0], at[1], at[2] + 0.30 * s), 0, (0.055 * s, 0.055 * s, 0.34 * s))
        for x, y, z, r in ((0, 0, 0.98, 0.34), (0.24, 0.05, 0.80, 0.26), (-0.23, -0.04, 0.82, 0.27), (0.04, -0.23, 0.76, 0.25), (-0.03, 0.22, 0.84, 0.25), (0.02, 0, 1.22, 0.22)):
            H.add(G.BALL3[0], G.BALL3[1], cols[R.integers(len(cols))], (at[0] + x * s, at[1] + y * s, at[2] + z * s), 0, (r * s, r * s, r * 0.9 * s))
        for _ in range(520):                                          # leaves: small balls all over the crown
            x, y, z, r = ((0, 0, 0.98, 0.35), (0.24, 0.05, 0.80, 0.27), (-0.23, -0.04, 0.82, 0.28), (0.04, -0.23, 0.76, 0.26), (-0.03, 0.22, 0.84, 0.26), (0.02, 0, 1.22, 0.23))[R.integers(6)]
            v = R.normal(size=3)
            v /= np.linalg.norm(v)
            k = 0.030 + 0.022 * R.random()
            H.add(G.BALL2[0], G.BALL2[1], cols[R.integers(len(cols))], (at[0] + (x + v[0] * r) * s, at[1] + (y + v[1] * r) * s, at[2] + (z + v[2] * r * 0.9) * s), 0, (k * s, k * s, k * 0.8 * s))
        if dots:
            for _ in range(26):
                v = R.normal(size=3)
                v /= np.linalg.norm(v)
                H.add(G.BALL2[0], G.BALL2[1], dots, (at[0] + v[0] * 0.40 * s, at[1] + v[1] * 0.40 * s, at[2] + (0.92 + abs(v[2]) * 0.40) * s), 0, (0.035 * s,) * 3)
        W.build("Trunk", G.paint("TrunkM", rough=0.8, bump=0.5))
        H.build("Crown", G.paint("CrownM", rough=0.75, bump=0.15, sheen=0.4, sss=0.12))
    return t


def pine_tree(at=(0, 0, 0), s=1.0):
    R, H, W = G.rnd(77), G.Heap(), G.Heap()
    W.add(G.BALL3[0], G.BALL3[1], "#9C7564", (at[0], at[1], at[2] + 0.18 * s), 0, (0.05 * s, 0.05 * s, 0.22 * s))
    for lv in range(5):
        z, r = 0.32 + lv * 0.24, 0.40 - lv * 0.072
        for k in range(150 - lv * 20):
            b, q = R.random() * 6.283, R.random() ** 0.5
            H.add(G.BALL2[0], G.BALL2[1], ["#7FB08C", "#95C29B", "#6C9F80", "#AED2A9"][R.integers(4)],
                  (at[0] + r * q * math.cos(b) * s, at[1] + r * q * math.sin(b) * s, at[2] + (z + 0.24 * (1 - q)) * s), b, (0.055 * s, 0.026 * s, 0.024 * s), tilt=0.3)
    W.build("Trunk", G.paint("TrunkM", rough=0.8, bump=0.5))
    H.build("Needles", G.paint("NeedleM", rough=0.75, bump=0.1, sheen=0.3))


TREES = dict(green=round_tree(["#9CCB74", "#B4DC8C", "#8ABF6B", "#C6E8A0"]), pink=round_tree(["#F9C3D5", "#F5AFC8", "#FFD9E4", "#F7B9CE"], dots="#FFFFFF"),
             gold=round_tree(["#F4CE7E", "#EDB968", "#FBE1A0", "#E9A65E"]), pine=pine_tree)


def on_shore(kind):
    def f():
        if kind in TREES:
            TREES[kind]()
            camera(1.55, 2.05, 288, middle_z=0.70)
            return
        R, H = G.rnd(sum(map(ord, kind))), G.Heap()
        if kind == "shrub":
            for x, y, r in ((0, 0, 0.24), (0.25, 0.06, 0.18), (-0.22, 0.02, 0.19), (0.05, -0.20, 0.17)):
                H.add(G.BALL3[0], G.BALL3[1], "#9CCB74", (x, y, r * 0.55), 0, (r, r, r * 0.85))
                for _ in range(120):
                    v = R.normal(size=3)
                    v /= np.linalg.norm(v)
                    H.add(G.BALL2[0], G.BALL2[1], ["#A8D680", "#8FC36E", "#C3E79B", "#B4DC8C"][R.integers(4)], (x + v[0] * r, y + v[1] * r, r * 0.55 + abs(v[2]) * r * 0.85), 0, (0.030, 0.030, 0.024))
            fv, ff, sh = G.petal_flower()
            for _ in range(12):
                b, r = R.random() * 6.283, 0.30 * R.random()
                H.add(fv, ff, ["#F9B8CF", "#FFFFFF", "#D3BCF5"][R.integers(3)], (r * math.cos(b), r * math.sin(b), 0.33), b, (0.05,) * 3, tilt=0.4, shade=sh)
            H.build("Shrub", G.paint("ShrubM", rough=0.75, bump=0.1, sheen=0.4, sss=0.1))
            camera(1.15, 0.9, 224, middle_z=0.16)
        else:                                                          # boulder: a few weathered rocks with moss
            for x, y, sx, sy, sz in ((0, 0, 0.36, 0.30, 0.30), (0.34, -0.06, 0.20, 0.18, 0.17), (-0.27, 0.14, 0.17, 0.16, 0.13)):
                v = G.BALL3[0]
                k = 1 + 0.32 * (free_noise(v[:, 0] * 2 + x * 9 + 5, v[:, 1] * 2 + v[:, 2] * 3 + 5, 90, 3, 4, True) - 0.5)
                H.add(v * k[:, None], G.BALL3[1], ["#DDBFA6", "#CFAE9A", "#E6CDB6"][R.integers(3)], (x, y, sz * 0.45), R.random() * 6, (sx, sy, sz), shade=0.86 + 0.2 * np.clip(v[:, 2], -1, 1))
                H.add(v * k[:, None], G.BALL3[1], "#A9D07C", (x, y, sz * 0.62), 0.4, (sx * 0.80, sy * 0.80, sz * 0.86))
            H.build("Boulder", G.paint("BoulderM", rough=0.8, bump=0.5, grain=10))
            camera(1.15, 0.9, 224, middle_z=0.12)
    return f


# ---------------------------------------------------------------------- clouds
def cloud(seed, wide, rows):
    def f():
        R, H = G.rnd(seed), G.Heap()
        v = G.ico(4)
        for i in range(rows):
            u = i / (rows - 1) * 2 - 1
            r = (0.50 + 0.28 * R.random()) * math.sqrt(max(0.10, 1 - u * u)) + 0.10
            for _ in range(3):
                x, y = u * wide + 0.12 * R.normal(), 0.30 * R.normal()
                k = 1 + 0.10 * (free_noise(v[0][:, 0] * 3 + i + 5, v[0][:, 1] * 3 + v[0][:, 2] * 4 + 9, seed, 3, 4) - 0.5) * 2
                H.add(v[0] * k[:, None], v[1], "#FFFFFF", (x / math.sqrt(2) - y, x / math.sqrt(2) + y, r * 0.45 + 0.05 * R.random()), 0, (r, r, r * 0.72))
        H.build("Cloud", G.paint("CloudM", rough=0.95, bump=0.05, sheen=0.6, sss=0.45))
        camera(2 * wide + 1.7, 1.95, 640, middle_z=0.30, pitch=20)
    return f


THINGS = {
    "cliff": cliff,
    "peak_a": peak(31, 2.5, [(0, 0, 1.0, 2.6), (1.1, -0.9, 0.62, 1.7), (-1.2, 0.8, 0.55, 1.6)], 0.58, ("#A9AED6", "#8D93C6", "#B9B4DC")),
    "peak_b": peak(47, 2.0, [(-0.5, -0.3, 0.95, 2.2), (0.9, 0.7, 0.80, 2.0), (0.4, -1.4, 0.45, 1.3)], 0.60, ("#BFA9D6", "#9F8FC8", "#CDBBE2")),
    "peak_c": peak(59, 1.5, [(0.2, 0.1, 0.9, 2.5), (-1.3, -0.6, 0.7, 1.7), (1.4, 0.5, 0.6, 1.6)], 0.66, ("#9DB9D4", "#86A3CB", "#B4C6E2")),
    "rock_a": floating(3, "pink"), "rock_b": floating(8, "green"), "rock_c": floating(12, None), "rock_d": floating(21, "pine"),
    **{k: on_shore(k) for k in ("green", "pink", "gold", "pine", "shrub", "boulder")},
    "cloud_a": cloud(5, 1.9, 7), "cloud_b": cloud(9, 1.2, 5),
}
SOFT_FOOT = {"peak_a", "peak_b", "peak_c"}          # disappears in the clouds below


def render(name, look):
    from PIL import Image
    t = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K.reset()
    K.setup_render(256, 24 if look else 128)
    K.lights()
    scn = bpy.context.scene
    if name == "cliff":
        THINGS[name]()
        cliff_camera(1024)
        scn.render.film_transparent = False
    else:
        THINGS[name]()
        scn.render.film_transparent = True
    scn.render.resolution_percentage = 50 if look else 100
    os.makedirs(RAW, exist_ok=True)
    scn.render.filepath = os.path.join(RAW, name + ".png")
    bpy.ops.render.render(write_still=True)
    finish(name, look)
    print(f"[{name}] {time.time() - t:.1f}s", flush=True)


def finish(name, look):
    """The raw picture -> the file for the app."""
    from PIL import Image
    im, m = Image.open(os.path.join(RAW, name + ".png")).convert("RGBA"), 64
    out = os.path.join(RAW, "look") if look else OUT
    os.makedirs(out, exist_ok=True)
    a = np.asarray(im).astype(np.float32) / 255
    if name == "cliff":
        m = m // 2 if look else m
        n = a.shape[1] - 2 * m
        core, k = a[:, m:m + n, :3].copy(), np.linspace(0.5, 0, m)[None, :, None]
        core[:, :m] = core[:, :m] * (1 - k) + a[:, m + n:m + n + m, :3] * k
        core[:, -m:] = core[:, -m:] * (1 - k[:, ::-1]) + a[:, :m, :3] * k[:, ::-1]
        Image.fromarray((core * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(os.path.join(out, name + ".webp"), "WEBP", quality=92, method=6)
    else:
        if name in SOFT_FOOT:
            h = a.shape[0]
            y = np.linspace(0, 1, h)[:, None]
            x = np.abs(np.linspace(-1, 1, a.shape[1]))[None]
            a[..., 3] *= np.clip((0.84 - y - 0.10 * x ** 2) / 0.30, 0, 1) ** 1.2
        if name.startswith("cloud"):                                   # airy: whiter, soft edges, thinner towards the bottom
            from PIL import ImageFilter
            al = np.asarray(Image.fromarray((a[..., 3] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(im.width / 130))).astype(np.float32) / 255
            y = np.linspace(0, 1, a.shape[0])[:, None]
            rows = np.nonzero(a[..., 3].max(1) > 0.5)[0]
            lo, hi = rows[0] / a.shape[0], rows[-1] / a.shape[0]
            k = np.clip((y - lo) / (hi - lo), 0, 1)
            a[..., 3] = al * np.clip(1.22 - 0.95 * k ** 2.2, 0, 1)
            grey = a[..., :3].mean(-1, keepdims=True)
            a[..., :3] = np.clip((0.35 * a[..., :3] + 0.65 * grey) * np.array([0.995, 0.99, 1.02]) * 1.03 + 0.05, 0, 1)
        import export_ultra
        im = export_ultra.bleed(Image.fromarray((a * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGBA"))
        im.save(os.path.join(out, name + ".webp"), "WEBP", quality=94, method=6, alpha_quality=100, exact=True)


def overview(folder, path):
    from PIL import Image, ImageDraw
    W = Image.new("RGB", (4 * 400, 5 * 330), "#CFE0F4")
    d = ImageDraw.Draw(W)
    for i, n in enumerate(THINGS):
        p = os.path.join(folder, n + ".webp")
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA")
            im.thumbnail((390, 300))
            W.paste(im, ((i % 4) * 400 + 5, (i // 4) * 330 + 5), im)
            d.text(((i % 4) * 400 + 8, (i // 4) * 330 + 310), n, fill="#5B4560")
    W.save(path, optimize=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="?", default="all")
    ap.add_argument("--look", action="store_true")
    ap.add_argument("--finish", action="store_true", help="only write the app files again from the raw pictures")
    a = ap.parse_args()
    for n in THINGS if a.names == "all" else a.names.split(","):
        (finish if a.finish else render)(n, a.look)
    overview(os.path.join(RAW, "look") if a.look else OUT, os.path.join(RAW, "look", "overview.png") if a.look else os.path.join(G.ROOT, "art", "renders", "scenery_overview.png"))
