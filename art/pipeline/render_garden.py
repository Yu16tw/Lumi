"""Ground of the "same gift box" look: plush lawn, garden instead of the square slab, path stones.

    python render_garden.py house strawberry_cloud_cottage --out DIR     body mask, shade, garden (sprite camera of the building)
    python render_garden.py kit --out DIR                                stones, moss cushions, daisies (one atlas)
    python render_garden.py lawn --out DIR [--cells 4.4 --size 2200 1800 --at 0.5 0.42]

The pictures of the buildings are never rendered again: `mask_00.png` and on say which part of an
existing frame is ground, `shade.png` adds contact shadow at the foot and under the eaves.
See docs/plan_art_unification_dreamy.md, sections 3 to 5.
"""
import argparse
import json
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402
from PIL import Image  # noqa: E402
from scipy.ndimage import gaussian_filter, map_coordinates  # noqa: E402
from scipy.spatial import ConvexHull, cKDTree  # noqa: E402

import buildings_catalog as CAT  # noqa: E402
from lumi import bt_common as T  # noqa: E402
from lumi import building_types as BT  # noqa: E402
from lumi import buildings as K  # noqa: E402
from lumi import fur, geo, palette as P  # noqa: E402

GRASS = ("#A9D197", "#B6DA9D", "#CBE1A8", "#AFD8B6")          # deep, lime, butter, mint
PASTEL = ("#EFE4DA", "#E9D3DB", "#D8D0EA", "#EFDDC4", "#CFDCEC", "#E9D0C6")
MOSS = ("#A2CE90", "#B8DB9F", "#92C48A", "#B0D9BB")
WATER = ("PondWater", "PondBed")
PAVED = ("path_tile", "plaza")                                 # the paving is the building itself: it stays
TURNED = {"glowmote_jar": -90}
S45 = math.sqrt(0.5)


def lin(h):
    return np.array(P.lin3(h))


_noise = {}


def field(x, y, size, seed):
    """Smooth noise 0..1 that depends on the place on the island only."""
    if seed not in _noise:
        g = gaussian_filter(np.random.default_rng(seed).random((256, 256)), 1.1, mode="wrap")
        _noise[seed] = (g - g.min()) / (g.max() - g.min())
    return map_coordinates(_noise[seed], [np.ravel(y) / size + 128, np.ravel(x) / size + 128], order=3, mode="wrap").reshape(np.shape(x))


def green(x, y):
    """Colour of the lawn at a place: large patches that never stop at a zone border."""
    ss = fur.smoothstep
    c = np.tile(lin(GRASS[1]), (len(x), 1))
    for hx, size, seed, k in ((GRASS[0], 1.2, 3, 0.75), (GRASS[2], 1.5, 4, 0.75), (GRASS[3], 1.7, 5, 0.70)):
        w = (ss(0.50, 0.78, field(x, y, size, seed)) * k)[:, None]
        c = c * (1 - w) + lin(hx) * w
    return c


def cushions(x, y):
    """Gentle hand-made unevenness of the plush."""
    return 0.030 * field(x, y, 0.16, 7) + 0.012 * field(x, y, 0.05, 8)


def sheet(name, X, Y, Z, keep=None):
    ny, nx = X.shape
    i = np.arange(nx * ny).reshape(ny, nx)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    if keep is not None:
        q = q[keep.ravel()[q].all(1)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.c_[X.ravel(), Y.ravel(), Z.ravel()].tolist(), [], q.tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(q))
    if me.polygons and me.polygons[0].normal.z < 0:
        me.flip_normals()
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    return ob


def plush(ob, density, length=0.026, seed=1, thin=None):
    """Short, soft grass like the pile of a blanket."""
    n = len(ob.data.vertices)
    co = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    c = green(co[:, 0], co[:, 1])
    at = ob.data.color_attributes.new("skin_col", "FLOAT_COLOR", "POINT")
    at.data.foreach_set("color", np.c_[c * 0.80, np.ones(n)].astype(np.float32).ravel())
    from lumi import ultra as U
    ob.data.materials.append(U.velvet("LawnSkin", "#FFFFFF", attr="skin_col", grain=0.15, sss=0.1, rough=0.9))
    area = sum(p.area for p in ob.data.polygons)

    def col(p, nrm, rng):
        g = green(p[:, 0], p[:, 1]) * (1 + rng.normal(0, 0.035, (len(p), 1)))
        return g * 0.86, np.clip(g * 1.10, 0, 1)
    swirl = lambda p, nrm: np.c_[np.cos(6.3 * field(p[:, 0], p[:, 1], 0.5, 9)), np.sin(6.3 * field(p[:, 0], p[:, 1], 0.5, 9)), np.zeros(len(p))]
    mat = fur.fur_material("LawnPile", roughness=0.6, radial=0.95, coat=0.0, sheen=0.92, ambient=0.05)
    g = fur.Groom(count=int(area * density), length=length, length_var=0.25, segments=4, radius_root=0.0052, radius_tip=0.0032, lift=0.72, bend=0.35, comb=swirl,
                  frizz=0.05, clump=0.35, clump_size=0.045, clump2=0, color_fn=col, density=thin, seed=seed)
    return fur.grow(ob, g, ob.name + "Pile", mat)


def frame_camera(size, cells, at):
    """Camera of the whole trial picture; the footprint centre of the house lies at `at`."""
    cam, _ = K.iso_camera(1, 1000)
    w, h = size
    scn = bpy.context.scene
    scn.render.resolution_x, scn.render.resolution_y = w, h
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.ortho_scale = cells * math.sqrt(2)
    cam.data.shift_x, cam.data.shift_y = 0.5 - at[0], (at[1] - 0.5) * h / w
    return cam


def start(res, spp):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K.reset()
    K.setup_render(res, spp)
    K.lights()
    scn = bpy.context.scene
    scn.cycles.max_bounces, scn.cycles.transparent_max_bounces = 6, 8
    return scn


def render(path):
    t = time.time()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"  {os.path.basename(path)} {time.time() - t:.1f}s", flush=True)


# ---------------------------------------------------------------- the house
def outline(obs, z0):
    """Where the building touches the ground: hull of everything near the foot."""
    pts = []
    dg = bpy.context.evaluated_depsgraph_get()
    for o in obs:
        if o.type not in ("MESH", "CURVE"):                           # posts and legs are often curves
            continue
        e = o.evaluated_get(dg)
        me = e.to_mesh()
        n = len(me.vertices)
        if not n:
            e.to_mesh_clear()
            continue
        v = np.empty(n * 3)
        me.vertices.foreach_get("co", v)
        e.to_mesh_clear()
        v = v.reshape(-1, 3) @ np.array(o.matrix_world)[:3, :3].T + np.array(o.matrix_world)[:3, 3]
        pts.append(v[(v[:, 2] < z0 + 0.10)][:, :2])
    p = np.concatenate(pts)
    h = p[ConvexHull(p).vertices]
    return np.concatenate([a + (b - a) * np.linspace(0, 1, 24, endpoint=False)[:, None] for a, b in zip(h, np.roll(h, -1, 0))]), h


def low_things(obs, z0):
    """What lies flat on the ground (cobbles, paving, petals) and points on it: grass must not cover it."""
    pts, low, dg = [], [], bpy.context.evaluated_depsgraph_get()
    for o in obs:
        if o.type != "MESH" or o.name.startswith(WATER):
            continue
        n = len(o.evaluated_get(dg).data.vertices)
        if not n:
            continue
        v = np.empty(n * 3)
        o.evaluated_get(dg).data.vertices.foreach_get("co", v)
        m = np.array(o.matrix_world)
        v = v.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
        if z0 - 0.03 < v[:, 2].max() < z0 + 0.075:
            lo, hi = v[:, :2].min(0), v[:, :2].max(0)
            a = [np.linspace(p, q, max(2, int((q - p) / 0.02) + 1)) for p, q in zip(lo, hi)]
            q = np.stack(np.meshgrid(*a), -1).reshape(-1, 2)          # filled: a big paver has vertices only at its rim
            h = v[:, :2][ConvexHull(v[:, :2]).vertices] if n > 3 and min(hi - lo) > 1e-4 else None
            low.append(o)
            pts += [v[:, :2]] + ([q[inside(h, q[:, 0], q[:, 1])]] if h is not None else [])
    return np.concatenate(pts) if pts else None, low


def inside(h, x, y):
    ok = np.ones(np.shape(x), bool)
    for a, b in zip(h, np.roll(h, -1, 0)):
        ok &= (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]) >= 0
    return ok


def house(bid, out, spp, frames=None):
    spec = dict(next(s for s in CAT.entries() if s["id"] == bid))
    n, res = spec["footprint_w"], spec["resolution_px"]              # masks have the size of the building's own pictures
    dense = spec["footprint_w"] < 2                                  # a small thing gets small bushes
    scn = start(res, spp)
    cam, meta = K.iso_camera(n, res)
    bd = BT.build(spec)
    bd.animate(0.0)
    bpy.context.view_layer.update()
    if bid in TURNED:                                                 # its picture is older than the model: same lamp, other way round
        pv = bpy.data.objects.new("Turned", None)
        scn.collection.objects.link(pv)
        for o in [o for o in scn.objects if o.parent is None and o.name.startswith(("LampPost", "Jar"))]:
            o.parent = pv
        pv.rotation_euler = (0, 0, math.radians(TURNED[bid]))
        bpy.context.view_layer.update()
    paved = spec["base_mesh"] in PAVED
    ground = [o for o in bpy.data.objects if o.name.startswith("Plinth" if paved else ("Plinth", "Paver", "Step"))
              and not (o.name.startswith("Step") and max(o.dimensions) > 0.25)]    # wide steps belong to the building
    body = [o for o in bpy.data.objects if o.type in ("MESH", "CURVE", "CURVES") and o not in ground and not o.hide_render and o.name in scn.objects
            and not any(c.name.startswith("Scatter_") for c in o.users_collection)]
    z0 = 0.12
    flat, low = low_things(body, z0)
    ring, hull = outline([o for o in body if not o.name.startswith(("Smoke",))], z0)
    if n > 1 and not spec["is_walkable"]:                             # a thin foot (a trunk) on a big plot: a round bed, not a strip
        reach = min(float(np.ptp(hull @ np.array([math.cos(t), math.sin(t)]))) for t in np.linspace(0, math.pi, 24, endpoint=False))
        if reach < 0.36 * n:
            t = np.linspace(0, math.tau, 200, endpoint=False)
            q = np.r_[hull, hull.mean(0) + 0.24 * n * np.c_[np.cos(t), np.sin(t)]]
            hull = q[ConvexHull(q).vertices]
            ring = np.concatenate([a + (b - a) * np.linspace(0, 1, 24, endpoint=False)[:, None] for a, b in zip(hull, np.roll(hull, -1, 0))])
    # 1. which pixels are ground (and grew on it), for every picture of the animation: smoke, flags and wheels
    #    pass in front of the ground. Only the alpha counts, so the light does not bounce.
    for o in ground:
        o.is_holdout = True
        for m in [m for m in o.modifiers if m.type == "NODES"]:       # its moss may lean over a paver or a wall: no holes there
            o.modifiers.remove(m)
    count = frames or spec["frame_count"]
    scn.cycles.samples, bounces, scn.cycles.max_bounces = 24, scn.cycles.max_bounces, 0
    for i in range(count):
        bd.animate(i / spec["frame_count"])
        bpy.context.view_layer.update()
        path = os.path.join(out, f"mask_{i:02d}.png")
        render(path)
        if bid in TURNED:                                             # above the slab everything in the picture is the lamp
            im = np.array(Image.open(path).convert("RGBA"))
            im[:int(res * 0.485), :, 3] = 255
            Image.fromarray(im).save(path)
    scn.cycles.max_bounces = bounces
    bd.animate(0.0)
    bpy.context.view_layer.update()
    # 2. contact shadow: how much sky each spot of the body sees. Pictures of the body stay as they are
    for o in ground:
        o.is_holdout = False
    clay = bpy.data.materials.new("AO")
    clay.use_nodes = True
    nt = clay.node_tree
    nt.nodes.clear()
    ao, em, ou = nt.nodes.new("ShaderNodeAmbientOcclusion"), nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
    ao.samples, ao.inputs["Distance"].default_value = 16, 0.42
    nt.links.new(ao.outputs["AO"], em.inputs["Strength"])
    nt.links.new(em.outputs[0], ou.inputs["Surface"])
    scn.view_layers[0].material_override = clay
    vt, scn.view_settings.view_transform = scn.view_settings.view_transform, "Raw"
    render(os.path.join(out, "shade.png"))
    scn.view_layers[0].material_override, scn.view_settings.view_transform = None, vt
    # 3. garden: a mound that carries the building and runs out into the lawn
    for o in ground:
        bpy.data.objects.remove(o)
    tree = cKDTree(ring)
    R = 1.55 * n / 2
    g = np.arange(-R, R, 0.012)
    X, Y = np.meshgrid(g, g)
    d = tree.query(np.c_[X.ravel(), Y.ravel()])[0].reshape(X.shape)
    d[inside(hull, X, Y)] = 0
    a = np.arctan2(Y, X)
    wide = 0.20 if paved else 0.30 + 0.24 * (field(np.cos(a) * 1.1, np.sin(a) * 1.1, 0.5, 21) - 0.5) * 2
    k = fur.smoothstep(1.0, 0.0, d / np.maximum(wide, 0.12))
    Z = z0 * k + cushions(X, Y) - 0.012
    thin = None
    if flat is not None:                                              # the lawn sinks under flat things and leaves them open
        near = cKDTree(flat)
        Z -= 0.045 * fur.smoothstep(0.035, 0.006, near.query(np.c_[X.ravel(), Y.ravel()])[0].reshape(X.shape))
        thin = lambda p, *_: fur.smoothstep(0.0, 0.010, near.query(p[:, :2])[0])
    wet = [o for o in body if o.name.startswith(WATER)]             # a pond lies in the ground: no lawn on the water
    dry = np.ones(X.shape, bool)
    if wet:
        dry = ~inside(outline(wet, z0)[1], X, Y)
        Z = np.where(dry, Z, 0.0)
    mound = sheet("Mound", X, Y, Z, (d < wide + 0.16) & dry)
    plush(mound, 34000, 0.011 if bid in ("petal_path", "cobble_path") else 0.026, seed=2, thin=thin)   # short, or petals and cobbles drown
    rng = np.random.default_rng(spec["seed"] if "seed" in spec else 11)
    door = np.array([S45, -S45])
    top = lambda x, y: float(map_coordinates(Z, [[(y + R) / 0.012], [(x + R) / 0.012]], order=1, mode="nearest")[0])
    # planting: full at the corners, thin at the sides, open at the door
    c = hull.mean(0)
    greens, balls = MOSS, 0
    for i in range(46):
        th = math.tau * (i + rng.uniform(-0.3, 0.3)) / 46
        u = np.array([math.cos(th), math.sin(th)])
        front = float(u @ door)
        if spec["base_mesh"] == "path_tile":                          # paths continue on all sides
            break
        gap = 0.62 if spec["base_mesh"].endswith(("arch", "gate")) else 0.955
        if front > gap or (spec["is_walkable"] and front < -gap):      # arches and bridges are open on both sides
            continue
        full = 0.35 + 0.65 * max(0.0, math.sin(3 * th + 0.8)) ** 0.7
        if rng.random() > 0.55 + 0.45 * full:
            continue
        j = np.argmax((ring - c) @ u / (np.linalg.norm(ring - c, axis=1) + 1e-9))
        r = (rng.uniform(0.045, 0.075) + 0.060 * full) * (0.62 if dense else 1.0)
        p = ring[j] + u * (r * 0.75 + rng.uniform(0, 0.05))
        z = top(*p)
        bl = [((p[0], p[1], z + r * 0.55), r)]
        for _ in range(4):
            q = p + rng.normal(0, r * 0.75, 2)
            rr = r * rng.uniform(0.45, 0.75)
            bl.append(((q[0], q[1], z + rr * 0.6 + rng.uniform(0, r * 0.4)), rr))
        T.leafy(f"Bush{i}", bl, hex_=greens[int(rng.integers(4))], flowers=int(130 + 160 * full), seed=i + 5, res=0.013)
        balls += 1
    K.scatter(mound, "flowers", density=34, seed=6, min_nz=0.6, noise_lo=0.56, noise_scale=1.7, scale=(0.45, 0.75))
    for o in body:
        o.visible_camera = False
    for o in low:                                                     # no black gaps between pavers
        o.visible_shadow = o.visible_diffuse = o.visible_glossy = False
    scn.cycles.samples = spp
    ortho = cam.data.ortho_scale
    grow = 1.30                                                      # the garden may be wider than the picture of the building
    cam.data.ortho_scale = ortho * grow
    cam.data.shift_y /= grow
    scn.render.resolution_x = scn.render.resolution_y = int(res * grow * 1.5)
    render(os.path.join(out, "garden_under.png"))
    for o in body:
        o.visible_camera = True
        o.is_holdout = True
    # the part in front of the building has the same light: only its outline is new
    scn.cycles.samples, scn.cycles.max_bounces = 24, 0
    path = os.path.join(out, "garden_front.png")
    render(path)
    a = np.asarray(Image.open(path).convert("RGBA"))[..., 3]
    im = np.array(Image.open(os.path.join(out, "garden_under.png")).convert("RGBA"))
    im[..., 3] = np.minimum(a, im[..., 3])
    Image.fromarray(im).save(path)
    side = scn.render.resolution_x
    json.dump(dict(id=bid, footprint=[n, n], tile_w_px=meta["tile_w_px"] * 1.5, resolution_px=side,
                   anchor_px=[side / 2, (0.5 + (meta["anchor_px"][1] / res - 0.5) / grow) * side], bushes=balls,
                   door=[float(v) for v in door * (max((ring - c) @ door)) + c]), open(os.path.join(out, "garden.json"), "w"), indent=1)


# ---------------------------------------------------------------- the path
CELL = 0.62


def pebble(name, r, hx, rng, thick):
    """Rounded stone like a sugared almond."""
    nth, nr = 56, 14
    ph = rng.uniform(0, 6.3, 3)
    ext = rng.uniform(0.78, 1.0)
    v, f = [], []
    for i in range(nr + 1):
        t = i / nr * math.pi * 0.62
        s, h = math.sin(min(t, math.pi / 2)) ** 0.88, math.cos(t)
        for j in range(nth):
            a = math.tau * j / nth
            w = 1 + 0.07 * math.sin(2 * a + ph[0]) + 0.05 * math.sin(3 * a + ph[1]) + 0.02 * math.sin(5 * a + ph[2])
            v.append((r * s * w * math.cos(a), r * s * w * ext * math.sin(a), thick * (0.55 + 0.45 * np.sign(h) * abs(h) ** 0.9 if h > 0 else 0.55 + 1.6 * h)))
    for i in range(nr):
        for j in range(nth):
            q = (j + 1) % nth
            f.append((i * nth + j, (i + 1) * nth + j, (i + 1) * nth + q, i * nth + q))
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.polygons.foreach_set("use_smooth", [True] * len(f))
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    ob.rotation_euler = (math.radians(rng.uniform(-2.5, 2.5)), math.radians(rng.uniform(-2.5, 2.5)), rng.uniform(0, 6.3))
    ob.data.materials.append(K.stucco("Peb" + hx, hx, rough=0.62, var=0.10, bump=0.3, sheen=0.35, sss=0.10, shade_hex="#B79CCB"))
    return ob


def cushion(name, at, r, k, hx, rng):
    """Little heap of soft moss domes, joined into one mesh."""
    v, f = [], []
    for i in range(k):
        q = np.asarray(at) + (rng.normal(0, r * 0.55, 2) if i else 0)
        s = r * (rng.uniform(0.40, 0.70) if i else 0.75)
        n0, nu, nv = len(v), 18, 7
        for a in range(nv + 1):
            t = a / nv * math.pi * 0.55
            v += [(q[0] + s * math.sin(t) * math.cos(math.tau * j / nu), q[1] + s * math.sin(t) * math.sin(math.tau * j / nu), s * 0.80 * math.cos(t)) for j in range(nu)]
        f += [(n0 + a * nu + j, n0 + (a + 1) * nu + j, n0 + (a + 1) * nu + (j + 1) % nu, n0 + a * nu + (j + 1) % nu) for a in range(nv) for j in range(nu)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    me.polygons.foreach_set("use_smooth", [True] * len(f))
    ob = bpy.data.objects.new(name, me)
    geo.link(ob)
    ob.data.materials.append(K.velvet("Moss" + hx, hx))
    return ob


def kit(out, spp):
    """24 stones, 8 moss cushions and 6 flower clumps, each with its own shadow, in one picture."""
    cols, rows = 8, 5
    scn = start(100, spp)
    rng = np.random.default_rng(42)
    cam, _ = K.iso_camera(1, 1000)
    ppu = 495 / math.sqrt(2)
    items = [("stone", r) for r in [0.205] * 6 + [0.135] * 10 + [0.080] * 8] + [("moss", r) for r in (0.10, 0.085, 0.07, 0.06, 0.06, 0.05, 0.05, 0.04)] + [("bloom", 0.07)] * 6
    right, down = np.array([S45, S45]), np.array([S45, -S45])          # screen axes on the ground
    names = []
    for i, (kind, r) in enumerate(items):
        gx, gy = (i % cols - (cols - 1) / 2) * CELL, (i // cols - (rows - 1) / 2) * CELL * 1.5
        at = right * gx + down * gy
        moss_n = 0
        if kind == "stone":
            o = pebble(f"S{i}", r, PASTEL[i % 6], rng, 0.045 + 0.16 * r)
            o.location = (at[0], at[1], 0)
            moss_n = 9 if r > 0.15 else 7 if r > 0.1 else 5
        elif kind == "moss":
            o = cushion(f"M{i}", at, r, 9, MOSS[i % 4], rng)
            if i % 2:
                K.scatter(o, "flowers", density=60, seed=i, min_nz=0.3, noise_lo=0.2, scale=(0.45, 0.7))
        else:
            base = cushion(f"B{i}", at, r, 7, MOSS[i % 4], rng)
            K.scatter(base, "flowers", density=260, seed=i, min_nz=0.3, noise_lo=0.05, scale=(0.5, 0.8))
        for m in range(moss_n):                                      # collar: the stone lies in the moss, not on it
            a = rng.uniform(0, 6.3)
            q = at + np.array([math.cos(a), math.sin(a)]) * r * 0.98
            cushion(f"C{i}_{m}", q, rng.uniform(0.026, 0.046), 4, MOSS[m % 4], rng)
        names.append(dict(kind=kind, r=r))
    me = bpy.data.meshes.new("Catch")
    me.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new("Catch", me)
    geo.link(ob)
    ob.is_shadow_catcher = True
    cw, ch = int(CELL * ppu), int(CELL * 1.5 * ppu * math.sin(math.radians(30)))
    scn.render.resolution_x, scn.render.resolution_y = cw * cols, ch * rows
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.ortho_scale, cam.data.shift_y = cw * cols / ppu, 0
    render(os.path.join(out, "kit.png"))
    json.dump(dict(cols=cols, rows=rows, cell=[cw, ch], tile_w_px=495, items=names), open(os.path.join(out, "kit.json"), "w"), indent=1)


def lawn(out, spp, cells, size, at):
    scn = start(100, spp)
    frame_camera(size, cells, at)
    w = cells * math.sqrt(2)
    u = np.arange(-w * at[0] - 0.2, w * (1 - at[0]) + 0.2, 0.016)
    h = w * size[1] / size[0] * 2
    v = np.arange(-h * at[1] - 0.4, h * (1 - at[1]) + 0.4, 0.016)
    U_, V_ = np.meshgrid(u, v)
    X, Y = (U_ + V_) * S45, (U_ - V_) * S45
    ob = sheet("Lawn", X, Y, cushions(X, Y) - 0.012)
    plush(ob, 34000, seed=2)
    render(os.path.join(out, "lawn.png"))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("what", choices=("house", "kit", "lawn"))
    ap.add_argument("id", nargs="?")
    ap.add_argument("--out", required=True)
    ap.add_argument("--spp", type=int, default=64)
    ap.add_argument("--cells", type=float, default=2200 / 495)
    ap.add_argument("--size", type=int, nargs=2, default=(2200, 1800))
    ap.add_argument("--at", type=float, nargs=2, default=(0.56, 0.44))
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    if a.what == "house":
        house(a.id, a.out, a.spp)
    elif a.what == "kit":
        kit(a.out, a.spp)
    else:
        lawn(a.out, a.spp, a.cells, a.size, a.at)
