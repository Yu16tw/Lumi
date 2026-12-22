"""Island movement loops for the six creatures (walk or float, 4 iso directions)
plus an `interact` loop, rendered in the same studio as the rest of the set.

    python render_moves.py puff [--quick]

Output: app/assets/creatures/<c>/island/{walk|float}_{fl,fr,bl,br}_XX.webp,
        interact_XX.webp and island.json (frames, fps, foot anchor in pixels).
The game plays these while a creature moves, so it never slides on idle frames.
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
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import render_sets as RS  # noqa: E402
from lumi import creatures, scene  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
MODE = {"puff": "walk", "mushie": "walk", "fluff": "walk", "luna": "walk", "stella": "float", "misty": "float",
        "lumia": "walk", "puffy": "walk", "fiona": "walk", "noah": "walk", "milulu": "float", "yulian": "walk", "nimo": "float", "vera": "walk", "doris": "walk", "chichiro": "walk"}
# facing in world: fl = toward -Y (screen left-down), fr = +X, bl = -X, br = +Y
DIRS = {"fl": 0.0, "fr": 90.0, "bl": -90.0, "br": 180.0}
# the buildings are seen from 30 degrees; from there a friend with a big head only shows its
# forehead, so the friends are taken from a lower angle and look at the player
CAM_YAW, CAM_PITCH = 45.0, 15.0
FRAMES, FPS = 10, 12
# creatures that sit with their paws forward get them tucked under the body to walk
WALK_PAWS = {"puff": (0.3, -0.5, 0.07), "luna": (0.26, -0.42, 0.06), "fluff": (0.24, -0.36, 0.06)}


def paws_of(bd):
    paws = [o for o in bpy.data.objects if "Paw" in o.name and "_bean" not in o.name and o.type == "MESH"]
    for p in paws:   # beans follow their paw when it steps
        for b in [o for o in bpy.data.objects if o.name.startswith(p.name + "_bean")]:
            mw = b.matrix_world.copy()
            b.parent = p
            b.matrix_parent_inverse = p.matrix_world.inverted()
            b.matrix_world = mw
    return sorted(paws, key=lambda o: o.matrix_world.translation.x)


def wings_of():
    return [o for o in bpy.data.objects if "Wing" in o.name and o.parent is not None
            and "Wing" not in o.parent.name]


def turn_lights(deg):
    R = Matrix.Rotation(math.radians(deg), 4, "Z")
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            o.matrix_world = R @ o.matrix_world


def anchor_px(cam, res):
    scn = bpy.context.scene
    co = world_to_camera_view(scn, cam, Vector((0, 0, 0)))
    return [round(co.x * res, 2), round((1 - co.y) * res, 2)]


def pose_frame(clip, t, bd, piv, base, paws, paw_base, wings, wing_base, mode):
    ph = 2 * math.pi * t
    br, bs = base
    if clip == "move" and mode == "walk":
        hop = abs(math.sin(ph))                       # two little steps per loop
        h = 0.12 * hop
        sz = 1 + 0.05 * hop - 0.08 * (1 - hop) ** 6
        sxy = 1 / math.sqrt(sz)
        lean = math.radians(3 + 2 * math.cos(2 * ph))
        roll = math.radians(3.5) * math.sin(ph)
        piv.rotation_euler = (br.x + lean, br.y + roll, br.z)
        for k, p in enumerate(paws):
            sgn = 1 if k % 2 == 0 else -1
            l0, r0 = paw_base[k]
            fwd = sgn * math.sin(ph)
            p.location = (l0.x, l0.y - 0.09 * fwd, l0.z + 0.05 * max(0.0, sgn * math.cos(ph)))
            p.rotation_euler = (r0.x - math.radians(18) * fwd, r0.y, r0.z)
    elif clip == "move":                              # float: glide, bob, gentle bank
        h = 0.16 + 0.06 * math.sin(ph)
        sz = 1 + 0.025 * math.sin(ph + 0.8)
        sxy = 1 / math.sqrt(sz)
        piv.rotation_euler = (br.x + math.radians(8), br.y + math.radians(4) * math.sin(ph), br.z)
        for k, w in enumerate(wings):
            r0 = wing_base[k]
            s = 1 if w.matrix_world.translation.x > 0 else -1
            w.rotation_euler = (r0.x, r0.y + s * math.radians(16) * math.sin(2 * ph), r0.z)
    else:                                             # interact: happy wiggle toward the player
        h = 0.06 * max(0.0, math.sin(ph)) ** 2
        sz = 1 + 0.045 * math.sin(2 * ph)
        sxy = 1 / math.sqrt(sz)
        piv.rotation_euler = (br.x - math.radians(4), br.y + math.radians(7) * math.sin(ph), br.z)
        for k, p in enumerate(paws):
            l0, r0 = paw_base[k]
            p.rotation_euler = (r0.x - math.radians(18) * max(0.0, math.sin(ph + k * 0.6)), r0.y, r0.z)
        for k, w in enumerate(wings):
            r0 = wing_base[k]
            s = 1 if w.matrix_world.translation.x > 0 else -1
            w.rotation_euler = (r0.x, r0.y + s * math.radians(10) * math.sin(2 * ph), r0.z)
    piv.scale = (bs.x * sxy, bs.y * sxy, bs.z * sz)
    bd.root.location.z = h


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("creature")
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("--only", default="", help="move,interact")
    args = ap.parse_args()
    name = args.creature
    mode = MODE[name]
    mod = creatures.load(name)
    fr = json.load(open(os.path.join(creatures.renders(name), "frame.json")))
    size, center = fr["size"], Vector(fr["center"])
    res, spp = (128, 8) if args.quick else (384, 32)
    out = os.path.join(ROOT, "app", "assets", "creatures", name, "island")
    if args.quick:
        out = os.path.join(ROOT, "..", "lumi_raw", "_quick_moves", name)
    os.makedirs(out, exist_ok=True)
    jobs = [("move", d) for d in DIRS] + [("interact", "fl")]
    only = set(filter(None, args.only.split(",")))
    meta = dict(creature=name, mode=mode, frames=FRAMES, fps=FPS, res=res, directions=list(DIRS),
                clips={})
    tlog = []
    for clip, d in jobs:
        if only and clip not in only:
            continue
        stem = f"{mode}_{d}" if clip == "move" else "interact"
        paths = [os.path.join(out, f"{stem}_{i:02d}.webp") for i in range(FRAMES)]
        meta["clips"][stem] = dict(frames=FRAMES, fps=FPS, loop=True)
        if all(os.path.exists(p) for p in paths) and not args.quick:
            continue
        RS.setup(res, spp)
        bd = RS.build(mod, "interact" if clip == "interact" else "idle")
        scene.world()
        scene.studio_lights(center=tuple(center))
        turn_lights(CAM_YAW)
        cam = scene.camera(loc=(0, -10, 1), target=tuple(center), lens=70)
        target = center + Vector((0, 0, 0.12))
        scene.set_camera(cam, tuple(target), 14, CAM_YAW, CAM_PITCH, ortho_scale=size * 1.18)
        piv = bd.parts["body"]
        base = (piv.rotation_euler.copy(), piv.scale.copy())
        paws = paws_of(bd)
        if clip == "move" and mode == "walk" and name in WALK_PAWS:
            from mathutils import Euler
            px, py, pz = WALK_PAWS[name]
            for k, p in enumerate(paws):
                side = -1 if k == 0 else 1
                R = Euler((0, 0, math.radians(side * 10))).to_matrix().to_4x4()
                p.matrix_world = Matrix.Translation((side * px, py, pz)) @ R
        paw_base = [(p.location.copy(), p.rotation_euler.copy()) for p in paws]
        bd.root.rotation_euler = (0, 0, math.radians(DIRS[d]))
        wings = wings_of()
        wing_base = [w.rotation_euler.copy() for w in wings]
        meta["anchor_px"] = anchor_px(cam, res)
        meta["px_per_unit"] = round(res / (size * 1.18), 3)
        for i, p in enumerate(paths):
            if os.path.exists(p) and not args.quick:
                continue
            t0 = time.time()
            pose_frame(clip, i / FRAMES, bd, piv, base, paws, paw_base, wings, wing_base, mode)
            png = os.path.join(ROOT, "..", "lumi_raw", f"_move_{name}.png")
            scene.render_to(png)
            RS.bloom(png, RS.BLOOM.get(name))
            from PIL import Image
            Image.open(png).convert("RGBA").save(p, "WEBP", quality=95, method=6, alpha_quality=100)
            tlog.append(time.time() - t0)
            print(f"  {name} {stem} {i + 1}/{FRAMES} {tlog[-1]:.1f}s", flush=True)
    with open(os.path.join(out, "island.json"), "w") as f:
        json.dump(meta, f, indent=1)
    if tlog:
        print(f"[{name}] {len(tlog)} frames, mean {np.mean(tlog):.1f}s", flush=True)


if __name__ == "__main__":
    main()
