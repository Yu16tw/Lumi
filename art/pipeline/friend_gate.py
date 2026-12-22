"""Gate views of one friend in a single process: the angle of its reference,
front / side / back, and four expressions. python friend_gate.py lumia OUT_DIR"""
import os
import resource
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import render_sets as RS  # noqa: E402
import render_moves as RM  # noqa: E402
from lumi import creatures, scene, ultra as U  # noqa: E402

name, out = sys.argv[1], os.path.abspath(sys.argv[2])
only = sys.argv[3].split(",") if len(sys.argv) > 3 else []
os.makedirs(out, exist_ok=True)
mod = creatures.load(name)
sh = mod.SHOT


def views(items, pose="idle", expr=None):
    items = [i for i in items if not only or i[0] in only]
    if not items:
        return
    RS.setup(items[0][3], items[0][4])
    bd = mod.build(pose=pose, expr=expr)
    U.lights(bd.center, **mod.LIGHT)
    bpy.context.view_layer.update()                    # lights need their matrices before the rig is turned
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    lit = sh["yaw"]
    for n, yaw, pitch, res, spp in items:
        t = time.time()
        RM.turn_lights(yaw - lit)                  # the studio turns with the camera
        lit = yaw
        RS.res(res, spp)
        scene.set_camera(cam, tuple(bd.center), 12, yaw, pitch, ortho_scale=sh["size"] * (1.0 if n == "ref" else 1.10))
        scene.render_to(os.path.join(out, n + ".png"))
        print(f"{name} {n} {time.time() - t:.0f}s peak {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e6:.1f}GB", flush=True)


views([("ref", sh["yaw"], sh["pitch"], 720, 40), ("front", 0, 6, 340, 16), ("side", 90, 6, 340, 16), ("back", 180, 6, 340, 16)])
for e in ("love", "sleep", "surprised", "shy"):
    views([("e_" + e, sh["yaw"], sh["pitch"], 300, 16)], "sleep" if e == "sleep" else "idle", mod.EXPR_DEFAULT["sleep"] if e == "sleep" else e)
