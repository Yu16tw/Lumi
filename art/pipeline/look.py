"""Fast look test: python look.py luna --yaw 20 --res 480 --spp 40 --out x.png"""
import argparse, importlib, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import render_sets as RS
from lumi import creatures, scene, ultra as U
ap = argparse.ArgumentParser()
ap.add_argument("c"); ap.add_argument("--yaw", type=float); ap.add_argument("--pitch", type=float)
ap.add_argument("--res", type=int, default=480); ap.add_argument("--spp", type=int, default=40)
ap.add_argument("--hs", type=float, default=1.0); ap.add_argument("--size", type=float)
ap.add_argument("--pose", default="idle"); ap.add_argument("--expr"); ap.add_argument("--out", required=True)
a = ap.parse_args()
mod = creatures.load(a.c)
sh = getattr(mod, "SHOT", dict(yaw=20, pitch=0, size=2.2))
a.yaw, a.pitch, a.size = (sh[k] if v is None else v for k, v in (("yaw", a.yaw), ("pitch", a.pitch), ("size", a.size)))
RS.setup(a.res, a.spp); t = time.time()
bd = mod.build(pose=a.pose, expr=a.expr, hair_scale=a.hs); print("build", time.time() - t)
U.lights(bd.center, **mod.LIGHT)
cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
scene.set_camera(cam, tuple(bd.center), 12, a.yaw, a.pitch, ortho_scale=a.size)
t = time.time(); scene.render_to(os.path.abspath(a.out)); print("render", time.time() - t)
