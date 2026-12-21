"""Render the LUMI world: the floating academy island above the clouds.

    python render_world.py keyart   [--creatures] [--res 1920x1080] [--spp 96]
    python render_world.py home     [--res 1080x2160]   # app home background
    python render_world.py iso      [--res 1600x1600]   # orthographic map view

Writes PNGs to art/renders/world and, for "home", a JSON file with the screen
positions of the creature spawn spots so the app can place its sprites.
"""
import argparse
import importlib
import json
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402
from mathutils import Vector  # noqa: E402

from lumi import materials as M  # noqa: E402
from lumi import scene, world  # noqa: E402

CREATURE_SCALE = 0.62
FACING = {"puff": 8, "misty": -10, "luna": 14, "stella": -18, "mushie": 22, "fluff": -14}


def setup(w, h, spp):
    scene.reset()
    M.reset_cache()
    scn = scene.configure_render(res=w, samples=spp, transparent=False, res_y=h)
    vs = scn.view_settings
    vs.view_transform = "Khronos PBR Neutral"
    vs.look = "None"
    vs.exposure = 0.0
    scn.cycles_curves.shape = "RIBBONS"
    cy = scn.cycles
    cy.max_bounces, cy.diffuse_bounces, cy.glossy_bounces, cy.transmission_bounces = 6, 3, 2, 4
    return scn


def add_creatures(hs=0.6):
    spots = world.spawn_points()
    for name, (x, y) in spots.items():
        mod = importlib.import_module(f"lumi.creatures.{name}")
        t = time.time()
        kw = {"props": True} if name == "mushie" else {}
        bd = mod.build(pose="idle", hair_scale=hs, **kw)
        bd.root.location = (x, y, 0.0)
        bd.root.scale = (CREATURE_SCALE,) * 3
        bd.root.rotation_euler = (0, 0, math.radians(FACING.get(name, 0)))
        print(f"  {name} {time.time() - t:.1f}s", flush=True)


def cam_persp(target, dist, yaw, pitch, lens):
    cam = scene.camera(loc=(0, -dist, 5), target=target, lens=lens)
    scene.set_camera(cam, target, dist, yaw, pitch)
    cam.data.clip_end = 500
    return cam


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("shot", choices=["keyart", "home", "iso"])
    ap.add_argument("--res", default=None)
    ap.add_argument("--spp", type=int, default=96)
    ap.add_argument("--creatures", action="store_true")
    ap.add_argument("--hs", type=float, default=0.6)
    ap.add_argument("--out", default=os.path.join(HERE, "..", "renders", "world"))
    ap.add_argument("--name", default=None)
    args = ap.parse_args()

    res = {"keyart": "1920x1080", "home": "1080x2160", "iso": "1600x1600"}[args.shot]
    w, h = (int(v) for v in (args.res or res).split("x"))
    setup(w, h, args.spp)
    t = time.time()
    world.sky()
    world.sun()
    world.build_island()
    world.build_sky_props(wide=args.shot == "home")
    print(f"world built {time.time() - t:.1f}s", flush=True)
    if args.creatures:
        add_creatures(args.hs)

    if args.shot == "keyart":
        cam = cam_persp((0.0, -0.6, 1.4), 50, 0, 15, 50)
    elif args.shot == "home":
        cam = cam_persp((0.0, -0.4, 3.2), 35, 0, 19, 30)
    else:
        cam = scene.camera(loc=(0, -40, 30), target=(0, 0, -1.5), lens=50)
        scene.set_camera(cam, (0, 0, -2.0), 60, 45, 30, ortho_scale=30)
        cam.data.clip_end = 500

    os.makedirs(args.out, exist_ok=True)
    stem = args.name or (args.shot + ("_creatures" if args.creatures else ""))
    path = os.path.abspath(os.path.join(args.out, f"{stem}.png"))
    t = time.time()
    scene.render_to(path)
    print(f"render {time.time() - t:.1f}s -> {path}", flush=True)

    # creature spawn spots in normalised screen space (y from top) + scale info
    scn = bpy.context.scene
    spots = {}
    for name, (x, y) in world.spawn_points().items():
        p = world_to_camera_view(scn, cam, Vector((x, y, 0)))
        q = world_to_camera_view(scn, cam, Vector((x, y, 1.0)))
        spots[name] = dict(x=round(p.x, 4), y=round(1 - p.y, 4),
                           unit_h=round(q.y - p.y, 4))      # screen-height fraction per world unit
    meta = dict(image=os.path.basename(path), width=w, height=h, creature_scale=CREATURE_SCALE,
                spawns=spots)
    json.dump(meta, open(path.replace(".png", ".json"), "w"), indent=1)


if __name__ == "__main__":
    main()
