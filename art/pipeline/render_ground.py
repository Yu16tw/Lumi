"""Ground of the island: seamless textures for the terrains and paths, faces of the
terraces, the steps, and small decorations. Cycles, with the sky, sun and tone mapping
of the hundred buildings.

    python render_ground.py [name,name|all] [--look] [--overview]

Textures cover 4 x 4 cells and repeat without a seam: everything that crosses a border
is there again on the other side. Seen straight from above; +x of the grid goes to the
right of the picture and +y down, so the game only has to lay them into the diamond.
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

import render_buildings as RB  # noqa: E402
from lumi import buildings as K, geo, materials as M, palette as P  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "app", "assets", "ground")
RAW = os.path.join(os.environ.get("LUMI_RAW", os.path.join(ROOT, "..", "lumi_raw")), "ground")
N = 4.0                          # cells per texture side
TEX, SPR = 512, 224              # pixels: 128 per cell; decoration sprites
MARGIN = 32                      # pixels rendered twice and blended, so that no seam is left
RISE = 0.51                      # height of a terrace in cells (20 of 39.2 px)


# ---------------------------------------------------------------------- seamless helpers
def rnd(seed):
    return np.random.default_rng(seed)


def pnoise(x, y, cells, seed):
    """Smooth noise 0..1 that repeats every N units; `cells` waves per texture."""
    g = rnd(seed).random((cells, cells))
    u, v = np.asarray(x) / N * cells, np.asarray(y) / N * cells
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, h = u - i, v - j
    f, h = f * f * (3 - 2 * f), h * h * (3 - 2 * h)
    a = lambda p, q: g[p % cells, q % cells]
    return (a(i, j) * (1 - f) + a(i + 1, j) * f) * (1 - h) + (a(i, j + 1) * (1 - f) + a(i + 1, j + 1) * f) * h


def fbm(x, y, cells, seed, octaves=4):
    s, w, t = 0, 0.5, 0
    for o in range(octaves):
        s, t = s + w * pnoise(x, y, cells * 2 ** o, seed + o), t + w
        w *= 0.5
    return s / t


def poisson(n, r, seed, tries=30):
    """Points on the torus that keep a distance."""
    R, pts = rnd(seed), []
    for _ in range(n * tries):
        p = R.random(2) * N
        if all(np.hypot(*(np.abs(p - q) - N * (np.abs(p - q) > N / 2))) > r for q in pts):
            pts.append(p)
            if len(pts) >= n:
                break
    return np.array(pts)


def wrapped(p, reach):
    """The point and its copies that still reach into the picture."""
    for dx in (-N, 0, N):
        for dy in (-N, 0, N):
            q = (p[0] + dx, p[1] + dy)
            if -reach < q[0] < N + reach and -reach < q[1] < N + reach:
                yield q


class Heap:
    """Many small things in one mesh, each with its own colour."""

    def __init__(self):
        self.v, self.f, self.c, self.n = [], [], [], 0

    def add(self, verts, faces, color, at=(0, 0, 0), rot=0.0, scale=(1, 1, 1), tilt=0.0, shade=None):
        v = np.asarray(verts, float) * scale
        if tilt:
            c, s = math.cos(tilt), math.sin(tilt)
            v = v @ np.array([[1, 0, 0], [0, c, s], [0, -s, c]])
        c, s = math.cos(rot), math.sin(rot)
        v = v @ np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]]) + at
        self.v.append(v)
        self.f += [tuple(i + self.n for i in f) for f in faces]
        col = np.tile(np.array(P.lin(color)[:3]) if isinstance(color, str) else np.asarray(color, float)[:3], (len(v), 1))
        self.c.append(col if shade is None else col * np.asarray(shade)[:, None])
        self.n += len(v)

    def build(self, name, mat, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata(np.concatenate(self.v).tolist(), [], self.f)
        me.update()
        a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        c = np.concatenate(self.c)
        a.data.foreach_set("color", np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32).ravel())
        me.materials.append(mat)
        if smooth:
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        ob = bpy.data.objects.new(name, me)
        geo.link(ob)
        return ob


def paint(name, rough=0.7, bump=0.25, grain=26.0, sheen=0.2, sss=0.03, emit=0.0, coat=0.0, alpha=1.0, trans=0.0):
    """Clay whose colour comes from the mesh."""
    m, nt, out = M._new(name)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Col"
    nt.links.new(at.outputs["Color"], b.inputs["Base Color"])
    if bump:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nz = K._node(nt, "ShaderNodeTexNoise", Scale=grain, Detail=4.0)
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        bp = K._node(nt, "ShaderNodeBump", Strength=bump, Distance=0.02)
        nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.35
    b.inputs["Sheen Weight"].default_value = sheen
    b.inputs["Subsurface Weight"].default_value = sss
    b.inputs["Subsurface Radius"].default_value = (0.6, 0.4, 0.3)
    b.inputs["Subsurface Scale"].default_value = 0.05
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.2
    b.inputs["Transmission Weight"].default_value = trans
    if emit:
        nt.links.new(at.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = emit
    b.inputs["Alpha"].default_value = alpha
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    return m


def mixc(a, b, t):
    a, b = np.array(P.lin(a)[:3]), np.array(P.lin(b)[:3])
    t = np.asarray(t)[..., None]
    return a * (1 - t) + b * t


def base(name, colors, height=None, mat=None, n=240, z=0.0):
    """The ground itself: a fine sheet with periodic colour and height."""
    e = np.linspace(-0.6, N + 0.6, n)
    x, y = np.meshgrid(e, e)
    h = height(x, y) if height else np.zeros_like(x)
    c = colors(x, y)
    v = np.stack([x, -y, h + z], -1).reshape(-1, 3)
    i = np.arange(n * n).reshape(n, n)
    f = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], f.tolist())
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([c.reshape(-1, 3), np.ones((n * n, 1))], 1).astype(np.float32).ravel())
    me.materials.append(mat or paint(name + "M"))
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    return ob


# ---------------------------------------------------------------------- shapes
def ico(sub=2):
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    v, f = [tuple(p.co) for p in bm.verts], [tuple(p.index for p in q.verts) for q in bm.faces]
    bm.free()
    return np.array(v), f


BALL2, BALL3 = ico(2), ico(3)


def slab(poly, h, bevel, steps=3):
    """A convex stone with a rounded edge. poly: points in order (x, y)."""
    P0 = np.asarray(poly, float)
    c = P0.mean(0)
    rings = [np.c_[P0, np.zeros(len(P0))]]
    size = np.linalg.norm(P0 - c, axis=1).mean()
    for k in range(steps + 1):
        a = k / steps * math.pi / 2
        inset = bevel * (1 - math.cos(a))
        rings.append(np.c_[c + (P0 - c) * (1 - inset / size), np.full(len(P0), h - bevel * (1 - math.sin(a)))])
    v = np.concatenate(rings + [np.array([[c[0], c[1], h + 0.004]])])
    n, f = len(P0), []
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            f.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    top, mid = (len(rings) - 1) * n, len(v) - 1
    f += [(top + i, top + (i + 1) % n, mid) for i in range(n)]
    return v, f


def rounded(w, h, r, k=4):
    """Rounded rectangle around the origin, counter-clockwise."""
    out = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(k + 1):
            a = math.radians(a0 + 90 * i / k)
            out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return np.array(out)


def petal_flower(n=5, wide=0.62):
    v, f, shade = [], [], []
    for i in range(n):
        a = i * 2 * math.pi / n
        bv, bf = BALL2
        q = bv * (0.52, wide * 0.52, 0.16) + (0.55, 0, 0.10)
        c, s = math.cos(a), math.sin(a)
        q = q @ np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]])
        f += [tuple(k + len(v) for k in t) for t in bf]
        v += q.tolist()
        shade += (0.80 + 0.25 * np.clip(np.linalg.norm(q[:, :2], axis=1), 0, 1)).tolist()
    return np.array(v), f, shade


def leaf_blade(l=1.0, w=0.3, bend=0.35):
    t = np.linspace(0, 1, 6)
    half = w * np.sin(np.pi * np.clip(t * 0.92 + 0.06, 0, 1)) / 2
    z = bend * l * np.sin(t * math.pi * 0.62)
    x = l * t
    v = np.concatenate([np.c_[x, half, z], np.c_[x, -half, z], np.c_[x, 0 * x, z + 0.02]])
    f = []
    for i in range(5):
        f += [(i, i + 1, 12 + i + 1, 12 + i), (12 + i, 12 + i + 1, 6 + i + 1, 6 + i)]
    return v, f


def maple():
    """Five-pointed autumn leaf, slightly cupped."""
    tips = [(0, 1.0), (62, 0.86), (-62, 0.86), (122, 0.55), (-122, 0.55)]
    pts = []
    order = sorted(tips, key=lambda t: t[0])
    for i, (a, r) in enumerate(order):
        b, q = order[(i + 1) % 5]
        b = b + 360 if b < a else b
        pts += [(a - 9, r * 0.62), (a, r), (a + 9, r * 0.62), ((a + b) / 2, 0.30)]
    v = [(0, 0, 0.05)] + [(r * math.sin(math.radians(a)), r * math.cos(math.radians(a)), 0.05 + 0.10 * r * r) for a, r in pts]
    n = len(pts)
    return np.array(v), [(0, (i + 1) % n + 1, i + 1) for i in range(n)]


def voronoi(pts, gap):
    """Stones of a crazy paving: cells of the points on the torus, shrunk by a joint."""
    from scipy.spatial import Voronoi
    n = len(pts)
    al = np.concatenate([pts + (dx, dy) for dx in (-N, 0, N) for dy in (-N, 0, N)])
    vo = Voronoi(al)
    for i, p in enumerate(al):
        if not (-0.9 < p[0] < N + 0.9 and -0.9 < p[1] < N + 0.9):
            continue
        reg = vo.regions[vo.point_region[i]]
        if not reg or -1 in reg:
            continue
        q = vo.vertices[reg]
        c = q.mean(0)
        a = np.argsort(np.arctan2(q[:, 1] - c[1], q[:, 0] - c[0]))
        q = q[a]
        d = np.linalg.norm(q - c, axis=1, keepdims=True)
        q = c + (q - c) * np.clip(1 - gap / d, 0.2, 1)
        for _ in range(2):                        # rounder corners
            q = np.stack([q * 0.78 + np.roll(q, -1, 0) * 0.22, q * 0.22 + np.roll(q, -1, 0) * 0.78], 1).reshape(-1, 2)
        yield i % n, q


# ---------------------------------------------------------------------- terrains
def tufts(count, seed, greens, size=0.10, blades=5, r=0.06):
    h, R = Heap(), rnd(seed)
    bv, bf = leaf_blade()
    for p in poisson(count, r, seed):
        c0, a0, s0 = R.integers(len(greens)), R.random() * 6.28, size * (0.6 + 0.6 * R.random())
        T = [(a0 + b * 6.28 / blades + R.normal() * 0.25, s0 * (0.7 + 0.5 * R.random())) for b in range(blades)]
        for q in wrapped(p, 0.3):
            for a, s in T:
                h.add(bv, bf, greens[c0], (q[0], -q[1], 0.0), a, (s, s, s))
    return h


GREENS = ["#A9D47C", "#BBDF8E", "#9CCB74", "#C9E69C"]


def lawn(light="#C3E398", dark="#A3D07C", seed=3, bumps=0.05):
    base("Lawn", lambda x, y: mixc(dark, light, fbm(x, y, 3, seed)), lambda x, y: bumps * fbm(x, y, 4, seed + 9))


def grass():
    lawn()
    tufts(620, 5, GREENS).build("Tufts", paint("Blade", rough=0.6, bump=0))
    clover = Heap()
    for p in poisson(38, 0.28, 8):
        R = rnd(int(p[0] * 1e4))
        for q in wrapped(p, 0.2):
            for k in range(3):
                a = k * 2.09 + p[0] * 5
                clover.add(BALL2[0], BALL2[1], "#8FC773", (q[0] + 0.045 * math.cos(a), -q[1] + 0.045 * math.sin(a), 0.055), a, (0.045, 0.036, 0.012))
    clover.build("Clover", paint("CloverM", bump=0))


def flowers():
    lawn("#C6E59B", "#A6D280", 4)
    tufts(520, 15, GREENS).build("Tufts", paint("Blade", rough=0.6, bump=0))
    fv, ff, sh = petal_flower()
    h, heart, R = Heap(), Heap(), rnd(21)
    cols = ["#FFFFFF", "#FFF3F6", "#F9B8CF", "#F6A3C0", "#D9C2F5", "#FFE3A0", "#BFD8F8"]
    for p in poisson(120, 0.20, 22):
        s, a, c = 0.052 + 0.034 * R.random(), R.random() * 6.28, cols[R.integers(len(cols))]
        for q in wrapped(p, 0.2):
            h.add(fv, ff, c, (q[0], -q[1], 0.075), a, (s, s, s), shade=sh)
            heart.add(BALL2[0], BALL2[1], "#F7C75A" if c != "#FFE3A0" else "#E99A4A", (q[0], -q[1], 0.075 + s * 0.22), 0, (s * 0.30, s * 0.30, s * 0.20))
    h.build("Petals", paint("Petal", rough=0.55, sheen=0.4, bump=0, sss=0.12))
    heart.build("Hearts", paint("Heart", bump=0))


def cloud():
    base("Mist", lambda x, y: mixc("#DCE6F7", "#F5F1FB", fbm(x, y, 3, 2)))
    h, R = Heap(), rnd(31)
    for k, (n, r, lo, hi) in enumerate(((46, 0.42, 0.34, 0.52), (90, 0.24, 0.18, 0.30))):
        for p in poisson(n, r, 32 + k):
            s = lo + (hi - lo) * R.random()
            z, c = -0.10 + 0.05 * R.random() + 0.05 * k, ["#FFFFFF", "#FBF8FF", "#F4F7FF", "#FFF7F8"][R.integers(4)]
            deep = np.clip((BALL3[0][:, 2] + 0.15) / 0.85, 0, 1)[:, None] ** 1.3             # lilac-blue between the puffs
            tint = np.array(P.lin("#B9C6EC")[:3]) * (1 - deep) + np.array(P.lin(c)[:3]) * deep
            for q in wrapped(p, 0.7):
                h.add(BALL3[0], BALL3[1], c, (q[0], -q[1], z), 0, (s, s, s * 0.62))
                h.c[-1] = tint
    h.build("Puffs", paint("Puff", rough=0.9, bump=0.12, grain=9, sheen=0.5, sss=0.35))


def snow():
    base("Snow", lambda x, y: mixc("#D0DEF4", "#FFFFFF", np.clip(fbm(x, y, 4, 41) * 2.2 - 0.62, 0, 1)),
         lambda x, y: 0.62 * fbm(x, y, 4, 41) + 0.05 * fbm(x, y, 12, 47), paint("SnowM", rough=0.55, bump=0.30, grain=60, sheen=0.5, sss=0.3))
    h, R = Heap(), rnd(42)
    for p in poisson(90, 0.2, 43):
        s = 0.012 + 0.014 * R.random()
        for q in wrapped(p, 0.1):
            h.add(BALL2[0], BALL2[1], "#FFFFFF", (q[0], -q[1], 0.62 * fbm(q[0], q[1], 4, 41) + 0.05), 0, (s, s, s))
    h.build("Glint", paint("GlintM", rough=0.1, bump=0, coat=1.0))


def grid_slabs(nx, ny, gap, h, cols, seed, bevel=0.028, r=0.045, jitter=0.0, offset=0.0, z=0.0, mat=None, name="Slabs"):
    H, R = Heap(), rnd(seed)
    w, d = N / nx, N / ny
    for j in range(ny):
        for i in range(nx):
            c, up, a = cols[R.integers(len(cols))], h * (0.86 + 0.28 * R.random()), R.normal() * jitter
            v, f = slab(rounded(w - gap, d - gap, r), up, bevel)
            sh = 0.94 + 0.10 * R.random()
            for q in wrapped(((i + 0.5 + offset * (j % 2)) * w, (j + 0.5) * d), max(w, d)):
                H.add(v, f, c, (q[0], -q[1], z), a, shade=np.full(len(v), sh))
    return H.build(name, mat or paint(name + "M", rough=0.62, bump=0.35))


def plaza():
    base("Joint", lambda x, y: mixc("#CFA97C", "#DDBB90", fbm(x, y, 6, 51)))
    grid_slabs(8, 8, 0.035, 0.07, ["#F6DDB2", "#F3D3A0", "#FAE7C6", "#EFCB98", "#F7DDB9"], 52)
    h = Heap()
    for i in range(4):                                             # a small star tile in every cell
        for j in range(4):
            for q in wrapped((i + 0.5, j + 0.5), 0.3):
                v, f = slab(np.array([(0.15 * (1 if k % 2 == 0 else 0.62) * math.cos(k * math.pi / 4), 0.15 * (1 if k % 2 == 0 else 0.62) * math.sin(k * math.pi / 4)) for k in range(8)]), 0.100, 0.018)
                h.add(v, f, "#E3A85C", (q[0], -q[1], 0))
    h.build("StarTile", paint("StarTileM", rough=0.45, bump=0.15, coat=0.3))
    tufts(26, 53, GREENS, size=0.055, blades=4, r=0.3).build("Weeds", paint("Blade2", bump=0))


def moss():
    base("MossBed", lambda x, y: mixc("#6FA06A", "#93BF7E", fbm(x, y, 4, 61)), lambda x, y: 0.08 * fbm(x, y, 5, 62))
    h, R = Heap(), rnd(63)
    cols = ["#7FB26F", "#93C27F", "#6EA468", "#A7CE8B", "#86B978"]
    for k, (n, r, lo, hi) in enumerate(((120, 0.22, 0.12, 0.22), (420, 0.10, 0.04, 0.10))):
        for p in poisson(n, r, 64 + k):
            s, c = lo + (hi - lo) * R.random(), cols[R.integers(5)]
            for q in wrapped(p, 0.4):
                h.add(BALL2[0], BALL2[1], c, (q[0], -q[1], 0.03), R.random() * 6, (s, s * 0.9, s * 0.45))
    h.build("Cushions", paint("Cushion", rough=0.95, bump=0.8, grain=85, sheen=0.8))
    cap = Heap()
    for p in poisson(9, 0.7, 67):
        s = 0.055 + 0.03 * R.random()
        for q in wrapped(p, 0.2):
            cap.add(BALL3[0], BALL3[1], "#E9A39A", (q[0], -q[1], 0.14), 0, (s, s, s * 0.6))
            for a in range(3):
                cap.add(BALL2[0], BALL2[1], "#FFF6EA", (q[0] + s * 0.45 * math.cos(a * 2.1), -q[1] + s * 0.45 * math.sin(a * 2.1), 0.14 + s * 0.50), 0, (s * 0.17, s * 0.17, s * 0.09))
    cap.build("Caps", paint("CapM", rough=0.5, bump=0))


def water():
    """Bed of the shallow spring; light and ripples are added by the game."""
    base("Bed", lambda x, y: mixc("#7CC7DC", "#A9E2EA", fbm(x, y, 3, 71)), lambda x, y: 0.10 * fbm(x, y, 4, 72))
    h, R = Heap(), rnd(73)
    for p in poisson(70, 0.22, 74):
        s, c = 0.05 + 0.09 * R.random(), ["#8FCFDD", "#B7E3E4", "#A7D6DF", "#C6E8E2"][R.integers(4)]
        for q in wrapped(p, 0.3):
            h.add(BALL3[0], BALL3[1], c, (q[0], -q[1], 0.03), R.random() * 6, (s, s * 0.8, s * 0.4))
    h.build("Pebbles", paint("PebbleM", rough=0.5, bump=0.1))


def ripples():
    """Net of light on the water: thin bright lines, black elsewhere (numbers only)."""
    from scipy.ndimage import gaussian_filter
    e = (np.arange(TEX) + 0.5) / TEX * N
    x, y = np.meshgrid(e, e)
    wx, wy = x + 0.34 * (fbm(x, y, 4, 81) - 0.5), y + 0.34 * (fbm(x, y, 4, 82) - 0.5)
    pts = poisson(58, 0.36, 83)
    d = np.sort(np.stack([np.hypot(np.abs((wx - p[0] + N / 2) % N - N / 2), np.abs((wy - p[1] + N / 2) % N - N / 2)) for p in pts]), 0)
    line = np.exp(-((d[1] - d[0]) / 0.045) ** 2) * (0.45 + 0.55 * fbm(x, y, 5, 84))
    line = gaussian_filter(line, 1.0, mode="wrap") + 0.35 * gaussian_filter(line, 5, mode="wrap")
    a = np.clip(line / line.max() * 1.15, 0, 1)
    return np.dstack([np.full_like(a, 1.0), np.full_like(a, 1.0), np.full_like(a, 1.0), a])


# ---------------------------------------------------------------------- paths
def paving(count, r, gap, h, cols, seed, bevel=0.035, z=0.0, name="Stones", mat=None):
    H, R = Heap(), rnd(seed)
    pts = poisson(count, r, seed)
    col = [cols[R.integers(len(cols))] for _ in pts]
    up = h * (0.8 + 0.4 * R.random(len(pts)))
    for i, q in voronoi(pts, gap):
        v, f = slab(np.c_[q[:, 0], -q[:, 1]][::-1], up[i], bevel)
        H.add(v, f, col[i], (0, 0, z))
    return H.build(name, mat or paint(name + "M", rough=0.62, bump=0.35))


def p_stone():
    base("Sand", lambda x, y: mixc("#D8C6A6", "#E6D8BC", fbm(x, y, 6, 101)))
    paving(70, 0.38, 0.030, 0.085, ["#FBF4E6", "#F4EAD6", "#FFFAF0", "#EFE3CC", "#F6EFE4"], 102)
    tufts(40, 103, GREENS, size=0.05, blades=4, r=0.25).build("Weeds", paint("Blade3", bump=0))


def p_cobble():
    base("Soil", lambda x, y: mixc("#B79F86", "#CDB79B", fbm(x, y, 6, 111)))
    H, R = Heap(), rnd(112)
    cols = ["#E4DCEB", "#D3CBE0", "#F0E8EC", "#C9C6DA", "#EADCD6", "#DAD9E6"]
    for p in poisson(330, 0.172, 113):
        s, c, a, e = 0.088 + 0.018 * R.random(), cols[R.integers(6)], R.random() * 6.28, 0.82 + 0.3 * R.random()
        for q in wrapped(p, 0.2):
            H.add(BALL3[0], BALL3[1], c, (q[0], -q[1], 0.02), a, (s * e, s, s * 0.62))
    H.build("Cobbles", paint("CobbleM", rough=0.5, bump=0.25, coat=0.15))
    fv, ff, sh = petal_flower()
    h = Heap()
    for p in poisson(46, 0.4, 114):
        c = ["#FFFFFF", "#F9B8CF", "#D9C2F5", "#FFE3A0"][R.integers(4)]
        for q in wrapped(p, 0.2):
            h.add(fv, ff, c, (q[0], -q[1], 0.075), R.random() * 6, (0.045,) * 3, shade=sh)
    h.build("Petals", paint("Petal", bump=0, sss=0.12))
    tufts(110, 115, GREENS, size=0.05, blades=4, r=0.16).build("Weeds", paint("Blade4", bump=0))


def p_boardwalk():
    base("Dark", lambda x, y: mixc("#7A5A48", "#8A6750", fbm(x, y, 4, 121)))
    H, nails, R = Heap(), Heap(), rnd(122)
    cols = ["#DDB083", "#D2A276", "#E6BE93", "#C99A70", "#DAAA80"]
    for i in range(20):                                             # boards across the way (+x)
        w = N / 20
        for j in range(2):
            c, up = cols[R.integers(5)], 0.075 + 0.014 * R.random()
            v, f = slab(rounded(w - 0.020, N / 2 - 0.022, 0.022), up, 0.014)
            grain = 0.93 + 0.12 * R.random()
            for q in wrapped(((i + 0.5) * w, (j + 0.5 + (i % 2) * 0.5) * N / 2), 2.2):
                H.add(v, f, c, (q[0], -q[1], 0), R.normal() * 0.004, shade=np.full(len(v), grain))
                for s in (-1, 1):
                    nails.add(BALL2[0], BALL2[1], "#8D6F62", (q[0], -q[1] + s * (N / 4 - 0.10), up), 0, (0.013, 0.013, 0.008))
    m = paint("BoardM", rough=0.6, bump=0.0, sheen=0.1)
    nt = m.node_tree                                               # long wood grain
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (34, 1.6, 8)
    nz = K._node(nt, "ShaderNodeTexNoise", Scale=1.0, Detail=6.0)
    bp = K._node(nt, "ShaderNodeBump", Strength=0.55, Distance=0.02)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    H.build("Boards", m)
    nails.build("Nails", paint("NailM", rough=0.35, bump=0, coat=0.5))


def p_cloud_brick():
    base("Cream", lambda x, y: mixc("#F3DDE4", "#FBEFF0", fbm(x, y, 5, 131)))
    H, R = Heap(), rnd(132)
    cols = ["#FFF9FA", "#FCE3EA", "#FFFFFF", "#F9D6E2", "#FDEFF3"]
    for j in range(12):
        for i in range(8):
            w, d, c = N / 8, N / 12, cols[R.integers(5)]
            v, f = slab(rounded(w - 0.022, d - 0.022, 0.10, 5), 0.15, 0.11, 5)
            for q in wrapped(((i + 0.5 + 0.5 * (j % 2)) * w, (j + 0.5) * d), 0.6):
                H.add(v, f, c, (q[0], -q[1], 0))
    H.build("Pillows", paint("PillowM", rough=0.85, bump=0.12, grain=12, sheen=0.7, sss=0.3))


def stars_on(z, seed, count, cols, lo, hi, emit=3.0):
    H, R = Heap(), rnd(seed)
    for p in poisson(count, 0.16, seed):
        s, c, a = lo + (hi - lo) * R.random() ** 2, cols[R.integers(len(cols))], R.random() * 6.28
        pts = np.array([((s if k % 2 == 0 else s * 0.42) * math.cos(k * math.pi / 5), (s if k % 2 == 0 else s * 0.42) * math.sin(k * math.pi / 5)) for k in range(10)])
        v, f = slab(pts, s * 0.34, s * 0.12)
        for q in wrapped(p, 0.2):
            H.add(v, f, c, (q[0], -q[1], z), a)
    ob = H.build("Stars", paint(f"StarM{seed}", rough=0.3, bump=0, emit=emit))
    K.mark_emit(ob)
    return ob


def p_stardust():
    base("Night", lambda x, y: mixc("#8E83CC", "#C3A9E6", fbm(x, y, 3, 141)), lambda x, y: 0.02 * fbm(x, y, 5, 142), paint("NightM", rough=0.32, bump=0.10, coat=0.6))
    ob = base("Flow", lambda x, y: mixc("#000000", "#BFA8FF", np.clip(fbm(x, y, 4, 143) * 2.6 - 1.25, 0, 1) ** 2), lambda x, y: 0.02 * fbm(x, y, 5, 142), paint("FlowM", bump=0, emit=0.7, alpha=0.35), z=0.012)
    K.mark_emit(ob)
    stars_on(0.02, 144, 150, ["#FFF3C4", "#FFE9A8", "#E8DCFF", "#CFF2FF"], 0.022, 0.075, 2.6)


def p_moss():
    moss()
    paving(48, 0.46, 0.105, 0.16, ["#CDD3C4", "#BFC9B8", "#DADCCB", "#B5C2AE"], 152, 0.05)


def p_snow_pine():
    base("Trodden", lambda x, y: mixc("#D3E1F2", "#F7FBFF", fbm(x, y, 5, 161)), lambda x, y: 0.06 * fbm(x, y, 9, 162), paint("TroddenM", rough=0.55, bump=0.4, grain=45, sheen=0.4, sss=0.25))
    paving(40, 0.50, 0.13, 0.12, ["#C7D3E2", "#D6DEEA", "#BECCDF"], 163, 0.05)
    H, R = Heap(), rnd(164)
    v, f = slab(rounded(0.17, 0.011, 0.005, 2), 0.010, 0.004, 2)
    for p in poisson(420, 0.06, 165):
        a, c = R.random() * 3.14, ["#5F8F72", "#74A383", "#4F7F68", "#8A7A58"][R.integers(4)]
        for q in wrapped(p, 0.2):
            H.add(v, f, c, (q[0], -q[1], 0.115), a)
    H.build("Needles", paint("NeedleM", bump=0))
    cone = Heap()
    for p in poisson(10, 0.8, 166):
        for q in wrapped(p, 0.2):
            for k in range(5):
                s = 0.055 * (1 - k * 0.15)
                cone.add(BALL2[0], BALL2[1], "#A67C5B", (q[0] + (k - 2) * 0.024, -q[1], 0.15), 0, (0.022, s, s))
    cone.build("Cones", paint("ConeM", rough=0.8))


def p_maple():
    base("Earth", lambda x, y: mixc("#A98A72", "#C2A488", fbm(x, y, 6, 171)))
    grid_slabs(4, 8, 0.045, 0.10, ["#E9D9C6", "#DCC9B4", "#F1E4D2", "#D6C3B0"], 172, bevel=0.035, r=0.05, offset=0.5)
    mv, mf = maple()
    H, R = Heap(), rnd(173)
    for p in poisson(74, 0.30, 174):
        s, a, c = 0.10 + 0.045 * R.random(), R.random() * 6.28, ["#E2703A", "#D9502F", "#F0A03C", "#C94430", "#EDBB4E"][R.integers(5)]
        for q in wrapped(p, 0.2):
            H.add(mv, mf, c, (q[0], -q[1], 0.12), a, (s, s, s))
    H.build("Leaves", paint("LeafM", rough=0.55, bump=0.1, sss=0.1))


def p_sakura():
    base("Pinkish", lambda x, y: mixc("#D9A5B2", "#E8BFC8", fbm(x, y, 6, 181)))
    H, R = Heap(), rnd(182)
    cols = ["#F8CBD6", "#F4BAC9", "#FBDCE3", "#F1ADC0", "#FCE7EA"]
    w = N / 8                                                         # herringbone pairs
    for i in range(16):
        for j in range(16):
            if (i + j) % 4 not in (0, 2):
                continue
            hor = (i + j) % 4 == 0
            c, up = cols[R.integers(5)], 0.075 + 0.012 * R.random()
            v, f = slab(rounded(w - 0.018 if hor else w / 2 - 0.018, w / 2 - 0.018 if hor else w - 0.018, 0.03), up, 0.02)
            at = ((i + (1.0 if hor else 0.5)) * w / 2, (j + (0.5 if hor else 1.0)) * w / 2)
            for q in wrapped(at, 0.5):
                H.add(v, f, c, (q[0], -q[1], 0))
    H.build("Bricks", paint("BrickM", rough=0.6, bump=0.3))
    h = Heap()
    for p in poisson(110, 0.22, 184):
        s, a = 0.042 + 0.02 * R.random(), R.random() * 6.28
        c = ["#FFEAF1", "#FFD3E2", "#FFFFFF"][R.integers(3)]
        for q in wrapped(p, 0.1):
            h.add(BALL2[0], BALL2[1], c, (q[0], -q[1], 0.09), a, (s, s * 0.7, s * 0.22), tilt=0.2)
    h.build("Petals", paint("Petal2", bump=0, sss=0.2))


def p_glass():
    base("Deep", lambda x, y: mixc("#86A6E8", "#BCD8FB", fbm(x, y, 3, 191)), None, paint("DeepM", rough=0.25, bump=0, coat=1.0))
    ob = base("Milky", lambda x, y: mixc("#000000", "#9FC4FF", np.clip(fbm(x, y, 4, 192) * 2.4 - 1.0, 0, 1) ** 2), None, paint("MilkyM", bump=0, emit=0.55, alpha=0.4), z=0.01)
    K.mark_emit(ob)
    stars_on(0.012, 193, 120, ["#FFFFFF", "#DFF3FF", "#FFF3C4", "#E6DAFF"], 0.016, 0.055, 2.4)
    grid_slabs(4, 4, 0.05, 0.10, ["#DCEBFF"], 194, bevel=0.03, r=0.07, z=0.02, name="Panes", mat=paint("PaneM", rough=0.05, bump=0, coat=1.0, sheen=0, alpha=0.30))


TEXTURES = dict(grass=grass, cloud=cloud, water=water, flowers=flowers, snow=snow, plaza=plaza, moss=moss,
                path_stone=p_stone, path_cobble=p_cobble, path_boardwalk=p_boardwalk, path_cloud_brick=p_cloud_brick, path_stardust=p_stardust,
                path_moss=p_moss, path_snow_pine=p_snow_pine, path_maple=p_maple, path_sakura=p_sakura, path_glass=p_glass)
TONE = dict(grass="#BCE093", flowers="#BFE098", cloud="#F3F5FE", snow="#EEF4FE", water="#9ADCEB", plaza="#F4D6A6", moss="#86B77A",
            path_stone="#F3EADB", path_cobble="#DAD0DC", path_boardwalk="#D9AC80", path_cloud_brick="#FBEAF0", path_moss="#A9BF98",
            path_snow_pine="#DDE7F3", path_maple="#E3CDB6", path_glass="#A9C8F6", path_sakura="#F3C0CD", face_cloud="#EAF0FC", face_snow="#CBD8EC", face_stone="#EAD0A6")
# white things need less light, or their shape burns out (brightness is set again by TONE)
EXPOSE = dict(snow=-1.1, cloud=-1.1, path_cloud_brick=-0.6, path_snow_pine=-0.8, path_stone=-0.45, face_cloud=-0.6, face_snow=-0.3,
              puff_a=-0.45, puff_b=-0.45, drift=-0.4, stairs_snow=-0.35, stairs_cloud=-0.35, stairs_stone=-0.2)
GLOWING = {"path_stardust", "path_glass"}


# ---------------------------------------------------------------------- terrace faces: 4 cells wide, RISE high
def face_earth():
    base_wall("#C79B7B", "#A97F68")
    lumps(["#D3AA8A", "#B88C72", "#C99F80", "#E0BE9C"], 60, 201)
    fringe(["#A9D47C", "#BBDF8E", "#9CCB74"], 202)


def face_snow():
    base_wall("#A9BEDA", "#8AA3C8")
    lumps(["#BFD0E6", "#A6BBD8", "#D3E0F0"], 60, 211)
    fringe(["#FFFFFF", "#F2F8FF"], 212, blade=False)


def face_stone():
    base_wall("#B99878", "#A58468")
    H, R = Heap(), rnd(221)
    rows = 3
    for j in range(rows):
        for i in range(10):
            w, h = N / 10, RISE / rows
            v, f = slab(rounded(w - 0.02, h - 0.018, 0.03), 0.07, 0.025)
            x = ((i + 0.5 + 0.5 * (j % 2)) * w) % N
            for q in (x - N, x, x + N):
                H.add(v @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]), f, ["#F0D6AE", "#E8C99C", "#F6E2C0"][R.integers(3)], (q, 0.02, -(j + 0.5) * h))
    H.build("Blocks", paint("BlockM", rough=0.62, bump=0.35))


def face_cloud():
    base_wall("#DDE7F8", "#C6D3EE")
    H, R = Heap(), rnd(231)
    for k in range(64):
        x, z, s = R.random() * N, -R.random() * RISE, 0.11 + 0.10 * R.random()
        for q in (x - N, x, x + N):
            H.add(BALL3[0], BALL3[1], ["#FFFFFF", "#F6F6FF", "#EDF3FF"][R.integers(3)], (q, 0.02, z), 0, (s, s * 0.5, s * 0.8))
    H.build("WallPuffs", paint("WallPuffM", rough=0.9, bump=0.1, sheen=0.5, sss=0.35))


def base_wall(a, b):
    n = 160
    x, z = np.meshgrid(np.linspace(-0.6, N + 0.6, n), np.linspace(0.05, -RISE - 0.05, 40))
    c = mixc(b, a, fbm(x, z + 9, 6, 199) * 0.6 + 0.4 * (z + RISE) / RISE)
    i = np.arange(x.size).reshape(x.shape)
    f = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    h = Heap()
    h.v, h.f, h.c, h.n = [np.stack([x, 0 * x, z], -1).reshape(-1, 3)], [tuple(t) for t in f.tolist()], [c.reshape(-1, 3)], x.size
    h.build("Wall", paint("WallM", rough=0.8, bump=0.5, grain=14))


def lumps(cols, n, seed):
    H, R = Heap(), rnd(seed)
    for _ in range(n):
        x, z, s, c = R.random() * N, -0.08 - R.random() * (RISE - 0.06), 0.06 + 0.10 * R.random(), cols[R.integers(len(cols))]
        for q in (x - N, x, x + N):
            H.add(BALL3[0], BALL3[1], c, (q, 0.0, z), 0, (s * 1.3, s * 0.45, s * 0.8))
    H.build("Lumps", paint("LumpM", rough=0.75, bump=0.45, grain=18))


def fringe(cols, seed, blade=True):
    H, R = Heap(), rnd(seed)
    for _ in range(150 if blade else 70):
        x, c = R.random() * N, cols[R.integers(len(cols))]
        l = 0.07 + 0.08 * R.random()
        for q in (x - N, x, x + N):
            if blade:
                H.add(BALL2[0], BALL2[1], c, (q, -0.05, 0.02 - l * 0.55), 0, (0.030 + 0.02 * R.random(), 0.02, l * 0.75))
            else:
                H.add(BALL3[0], BALL3[1], c, (q, -0.04, 0.03 - l * 0.35), 0, (0.10 + 0.05 * R.random(), 0.05, l * 0.72))
    H.build("Fringe", paint("FringeM", rough=0.7, bump=0.1, sheen=0.4, sss=0.1 if blade else 0.3))


FACES = dict(face_earth=face_earth, face_snow=face_snow, face_stone=face_stone, face_cloud=face_cloud)


# ---------------------------------------------------------------------- sprites in the camera of the island
def steps(cols, cap):
    """Three steps up a terrace; the high side is towards -x. One cell, centre at 0."""
    d = 0.55 / 3
    for k in range(3):
        h = RISE * (3 - k) / 4
        v, f = slab(rounded(d + 0.015, 0.80, 0.035), h, 0.028)
        H = Heap()
        H.add(v, f, cols[k % len(cols)], (-0.5 + d * (k + 0.5), 0, 0))
        H.build(f"Step{k}", paint(f"StepM{k}", rough=0.62, bump=0.35))
    H = Heap()
    for s in (-1, 1):                                              # low cheeks beside the steps
        v, f = slab(rounded(0.56, 0.09, 0.03), RISE * 0.62, 0.03)
        H.add(v, f, cap, (-0.22, s * 0.44, 0))
        H.add(BALL3[0], BALL3[1], cap, (-0.43, s * 0.44, RISE * 0.80), 0, (0.075, 0.075, 0.075))
    H.build("Cheeks", paint("CheekM", rough=0.6, bump=0.3))


def bunch(kind):
    def f():
        R = rnd(sum(map(ord, kind)))
        if kind.startswith("bloom"):
            cols = dict(bloom_pink=["#F9B8CF", "#FFFFFF"], bloom_violet=["#D3BCF5", "#F2E8FF"], bloom_gold=["#FFE08A", "#FFF6D8"])[kind]
            fv, ff, sh = petal_flower()
            stem, h, heart = Heap(), Heap(), Heap()
            bv, bf = leaf_blade(1, 0.26, 0.7)
            for k in range(9):
                stem.add(bv, bf, GREENS[k % 4], (0, 0, 0), k * 0.7, (0.20, 0.20, 0.24))
            for k in range(6):
                a, r, z = k * 1.05 + R.random(), 0.05 + 0.13 * R.random(), 0.16 + 0.12 * R.random()
                at = (r * math.cos(a), r * math.sin(a), z)
                stem.add(BALL2[0], BALL2[1], "#8FC36E", (at[0], at[1], z / 2), 0, (0.010, 0.010, z / 2))
                h.add(fv, ff, cols[k % 2], at, a, (0.085,) * 3, tilt=0.35, shade=sh)
                heart.add(BALL2[0], BALL2[1], "#F3B94E", (at[0], at[1], z + 0.022), 0, (0.026, 0.026, 0.018))
            stem.build("Stems", paint("StemM", bump=0))
            h.build("Blooms", paint("BloomM", bump=0, sss=0.15, sheen=0.3))
            heart.build("Heart", paint("HeartM", bump=0))
        elif kind == "tuft":
            H = Heap()
            bv, bf = leaf_blade(1, 0.20, 1.0)
            for k in range(16):
                s = 0.20 + 0.12 * R.random()
                H.add(bv, bf, GREENS[R.integers(4)], (0.03 * R.normal(), 0.03 * R.normal(), 0), k * 0.41, (s * 0.7, s, s * 1.1))
            H.build("Tuft", paint("TuftM", bump=0))
        elif kind == "mushrooms":
            cap, st = Heap(), Heap()
            for x, y, s in ((0, 0, 1.0), (0.17, 0.07, 0.62), (-0.13, -0.10, 0.5)):
                st.add(BALL3[0], BALL3[1], "#FFF1E0", (x, y, 0.09 * s), 0, (0.045 * s, 0.045 * s, 0.11 * s))
                cap.add(BALL3[0], BALL3[1], "#E58E86", (x, y, 0.20 * s), 0, (0.13 * s, 0.13 * s, 0.085 * s))
                for k in range(5):
                    a = k * 1.26 + s
                    cap.add(BALL2[0], BALL2[1], "#FFF7EC", (x + 0.085 * s * math.cos(a), y + 0.085 * s * math.sin(a), 0.255 * s), 0, (0.020 * s, 0.020 * s, 0.012 * s))
            cap.build("Cap", paint("CapM2", rough=0.45, bump=0, coat=0.2))
            st.build("Stalk", paint("StalkM", bump=0.1))
        elif kind == "stones":
            H = Heap()
            for x, y, s in ((0, 0, 0.13), (0.17, -0.05, 0.085), (-0.10, 0.13, 0.07)):
                H.add(BALL3[0], BALL3[1], ["#E4DCEB", "#EADCD6", "#D3CBE0"][R.integers(3)], (x, y, s * 0.35), R.random() * 6, (s * 1.15, s, s * 0.7))
            H.build("Stones", paint("StonesM", rough=0.55, bump=0.3))
        elif kind == "drift":
            H = Heap()
            for x, y, s in ((0, 0, 0.20), (0.19, 0.03, 0.14), (-0.18, -0.02, 0.13)):
                H.add(BALL3[0], BALL3[1], "#FFFFFF", (x, y, 0), 0, (s, s * 0.8, s * 0.55))
            H.build("Drift", paint("DriftM", rough=0.6, bump=0.25, sheen=0.5, sss=0.35))
        elif kind in ("puff_a", "puff_b"):
            H = Heap()
            for x, y, z, s in (((0, 0, 0.05, 0.19), (0.18, 0.02, 0.03, 0.14), (-0.17, 0, 0.03, 0.13), (0.06, -0.10, 0.02, 0.12)) if kind == "puff_a" else ((0, 0, 0.04, 0.15), (0.14, 0.05, 0.02, 0.11), (-0.11, -0.04, 0.02, 0.10))):
                H.add(BALL3[0], BALL3[1], "#FFFFFF", (x, y, z), 0, (s, s, s * 0.72))
            H.build("PuffS", paint("PuffSM", rough=0.95, bump=0.08, sheen=0.6, sss=0.4))
        elif kind == "lily":
            pad, h = Heap(), Heap()
            for x, y, s in ((0, 0, 0.17), (0.20, 0.10, 0.11)):
                pad.add(BALL3[0], BALL3[1], "#8CCB8F", (x, y, 0.0), 0, (s, s, 0.014))
            for ring, (n, r, t) in enumerate(((8, 0.095, 0.5), (6, 0.06, 0.95))):
                for k in range(n):
                    a = k * 2 * math.pi / n + ring * 0.3
                    h.add(BALL2[0] * (1, 0.45, 0.22) + (0.8, 0, 0), BALL2[1], ["#FBC9DA", "#FFEAF1"][ring], (0, 0, 0.03 + ring * 0.02), a, (r, r, r), shade=None)
            h.add(BALL2[0], BALL2[1], "#FFDF7E", (0, 0, 0.065), 0, (0.03, 0.03, 0.025))
            pad.build("Pad", paint("PadM", rough=0.4, bump=0.15, coat=0.4))
            h.build("Lily", paint("LilyM", bump=0, sss=0.2))
        elif kind == "reeds":
            H, c = Heap(), Heap()
            bv, bf = leaf_blade(1, 0.10, 1.9)
            for k in range(12):
                s = 0.20 + 0.10 * R.random()
                H.add(bv, bf, ["#8FBF86", "#A5CE95", "#7DB07A"][k % 3], (0.05 * R.normal(), 0.05 * R.normal(), 0), k * 0.52, (s * 0.35, s, s * 1.3))
            for k in range(3):
                x, y, z = 0.06 * R.normal(), 0.06 * R.normal(), 0.34 + 0.08 * R.random()
                H.add(BALL2[0], BALL2[1], "#8FBF86", (x, y, z / 2), 0, (0.008, 0.008, z / 2))
                c.add(BALL3[0], BALL3[1], "#A9775A", (x, y, z), 0, (0.026, 0.026, 0.075))
            H.build("Reed", paint("ReedM", bump=0))
            c.build("Cat", paint("CatM", rough=0.9))
    return f


SPRITES = {k: bunch(k) for k in ("bloom_pink", "bloom_violet", "bloom_gold", "tuft", "mushrooms", "stones", "drift", "puff_a", "puff_b", "lily", "reeds")}
STAIRS = dict(stairs_stone=lambda: steps(["#FBF4E6", "#F1E6D0", "#F6EDDC"], "#EFE1C6"), stairs_snow=lambda: steps(["#F3F8FF", "#E2ECF9", "#EDF4FE"], "#FFFFFF"),
              stairs_cloud=lambda: steps(["#FFFFFF", "#F7F1FB", "#FBF8FF"], "#FFFFFF"))


# ---------------------------------------------------------------------- render
def top_camera(res):
    cd = bpy.data.cameras.new("Top")
    cd.type, cd.ortho_scale = "ORTHO", N * res / (res - 2 * MARGIN)
    ob = bpy.data.objects.new("Top", cd)
    geo.link(ob)
    ob.location = (N / 2, -N / 2, 20)
    bpy.context.scene.camera = ob


def front_camera(res):
    cd = bpy.data.cameras.new("Front")
    cd.type, cd.ortho_scale = "ORTHO", N * res / (res - 2 * MARGIN)
    ob = bpy.data.objects.new("Front", cd)
    geo.link(ob)
    ob.location, ob.rotation_euler = (N / 2, -20, -RISE / 2), (math.pi / 2, 0, 0)
    scn = bpy.context.scene
    scn.camera = ob
    scn.render.resolution_y = round((res - 2 * MARGIN) * RISE / N)


def closed(a, both):
    """Cuts the margin off; near a border the two pictures of the same place melt together."""
    m = MARGIN
    for ax in (0, 1) if both else (1,):
        a = np.moveaxis(a, ax, 0)
        n = len(a) - 2 * m
        core = a[m:m + n].copy()
        t = np.linspace(0.5, 0, m).reshape(-1, *[1] * (a.ndim - 1))
        core[:m] = core[:m] * (1 - t) + a[m + n:m + n + m] * t            # left edge with what follows after the right one
        core[-m:] = core[-m:] * (1 - t[::-1]) + a[:m] * t[::-1]
        a = np.moveaxis(core, 0, ax)
    return a


def toned(rgb, name):
    if name not in TONE:
        return rgb
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    gain = np.clip(np.array(P.lin(TONE[name])[:3]) / lin.mean((0, 1)), 0.72, 3.0)
    lin = lin * gain
    lin = np.where(lin > 0.9, 1 - 0.1 * np.exp(-(lin - 0.9) / 0.1), lin)           # soft shoulder instead of clipping
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 0) ** (1 / 2.4) - 0.055)


def render(name, look=False):
    from PIL import Image
    t = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K.reset()
    flat = name in TEXTURES
    res = (256 if look else TEX) + 2 * MARGIN if flat or name in FACES else SPR * 2
    K.setup_render(res, 24 if look else (128 if flat or name in FACES else 160))
    K.lights()
    scn = bpy.context.scene
    scn.view_settings.exposure = EXPOSE.get(name, 0.0)
    fo = RB.emit_output(scn) if name in GLOWING else None
    if flat:
        TEXTURES[name]()
        top_camera(res)
        scn.render.film_transparent = False
    elif name in FACES:
        FACES[name]()
        front_camera(res)
        scn.render.film_transparent = False
    else:
        (SPRITES.get(name) or STAIRS[name])()
        K.iso_camera(1, res)
    os.makedirs(RAW, exist_ok=True)
    png = os.path.join(RAW, name + ".png")
    scn.render.filepath = png
    if fo:
        fo.directory, fo.file_name = RAW + os.sep, name + "_"
    bpy.ops.render.render(write_still=True)
    im = Image.open(png).convert("RGBA")
    out = os.path.join(RAW, "look") if look else OUT
    os.makedirs(out, exist_ok=True)
    if name in SPRITES or name in STAIRS:
        a = np.asarray(im).astype(np.float32) / 255                 # premultiplied, so that no dark rim appears
        a[..., :3] *= a[..., 3:]
        a = a.reshape(SPR, 2, SPR, 2, 4).mean((1, 3))
        a[..., :3] = np.where(a[..., 3:] > 1e-3, a[..., :3] / np.maximum(a[..., 3:], 1e-3), a[..., :3])
        im = Image.fromarray((a * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGBA")
        im.save(os.path.join(out, name + ".webp"), "WEBP", quality=95, method=6, alpha_quality=100)
    else:
        a = closed(np.asarray(im.convert("RGB")).astype(np.float32) / 255, flat)
        Image.fromarray((toned(a, name).clip(0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, name + ".webp"), "WEBP", quality=93, method=6)
    if fo:
        lay = closed(RB.emit_layer(RB.read_exr_rgb(os.path.join(RAW, name + "_glow.exr"))), True)
        g = Image.fromarray((np.clip(lay, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        g.save(os.path.join(out, name + "_glow.webp"), "WEBP", quality=93, method=6, alpha_quality=100)
    print(f"[{name}] {time.time() - t:.1f}s", flush=True)


def seam(name, folder):
    """Difference across the border compared with the inside: about 1 = no seam."""
    from PIL import Image
    a = np.asarray(Image.open(os.path.join(folder, name + ".webp")).convert("RGB")).astype(float)
    d = lambda p, q: np.abs(p - q).mean()
    inside = np.mean([d(a[:, i], a[:, i + 1]) for i in range(10, a.shape[1] - 10, 7)])
    s = [d(a[:, -1], a[:, 0]) / max(inside, 1.0)]
    if name in TEXTURES:
        s.append(d(a[-1], a[0]) / max(1.0, np.mean([d(a[i], a[i + 1]) for i in range(10, a.shape[0] - 10, 7)])))
    return max(s)


def overview(folder, path):
    from PIL import Image, ImageDraw, ImageFont
    F = lambda n: ImageFont.truetype("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc", n)
    names = list(TEXTURES) + list(FACES) + list(SPRITES) + list(STAIRS)
    W = Image.new("RGB", (6 * 330 + 20, 7 * 250 + 40), "#FFF6EC")
    d = ImageDraw.Draw(W)
    for i, n in enumerate(names):
        p = os.path.join(folder, n + ".webp")
        if not os.path.exists(p):
            continue
        x, y = 20 + (i % 6) * 330, 20 + (i // 6) * 250
        im = Image.open(p).convert("RGBA")
        if n in TEXTURES:                                            # as diamond, repeated, the way the game shows it
            im = im.resize((256, 256), Image.LANCZOS)
            t = Image.new("RGBA", (512, 512))
            for a in (0, 256):
                for b in (0, 256):
                    t.paste(im, (a, b))
            t = t.rotate(-45, expand=True, resample=Image.BICUBIC).resize((420, 210), Image.LANCZOS).crop((60, 5, 370, 205))
            W.paste(t, (x, y), t)
        else:
            im.thumbnail((310, 200))
            bg = Image.new("RGBA", im.size, "#BFE093")
            bg.alpha_composite(im)
            W.paste(bg.convert("RGB"), (x, y))
        d.text((x, y + 204), n + (f"  接縫 {seam(n, folder):.2f}" if n in TEXTURES or n in FACES else ""), font=F(19), fill="#5B4560")
    W.save(path, optimize=True)
    print("overview", path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="?", default="all")
    ap.add_argument("--look", action="store_true")
    ap.add_argument("--overview", action="store_true")
    a = ap.parse_args()
    every = [*TEXTURES, *FACES, *SPRITES, *STAIRS]
    folder = os.path.join(RAW, "look") if a.look else OUT
    if not a.overview:
        for n in every if a.names == "all" else a.names.split(","):
            render(n, a.look)
        if not a.look:
            from PIL import Image
            Image.fromarray((ripples() * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ripples.webp"), "WEBP", quality=90, method=6, alpha_quality=95)
    overview(folder, os.path.join(folder, "overview.png") if a.look else os.path.join(ROOT, "art", "renders", "ground_overview.png"))


if __name__ == "__main__":
    main()
