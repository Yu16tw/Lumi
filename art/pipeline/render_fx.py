"""Interaction FX sprites (transparent PNG): heart, sparkle star, sleepy Z.

    python render_fx.py [--out DIR]
"""
import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402

from lumi import materials as M  # noqa: E402
from lumi import geo, scene, world  # noqa: E402
from lumi.creatures import base as B  # noqa: E402


def setup(res=256, spp=64):
    scene.reset()
    M.reset_cache()
    scn = scene.configure_render(res=res, samples=spp)
    vs = scn.view_settings
    vs.view_transform = "Khronos PBR Neutral"
    vs.look = "None"
    vs.exposure = 0.0
    scene.world()
    scene.studio_lights(center=(0, 0, 0))
    cam = scene.camera(loc=(0, -10, 0), target=(0, 0, 0), lens=70)
    scene.set_camera(cam, (0, 0, 0), 12, 0, 0, ortho_scale=2.3)
    return cam


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(HERE, "..", "renders", "fx"))
    args = ap.parse_args()
    out = os.path.abspath(args.out)
    os.makedirs(out, exist_ok=True)

    setup()
    import numpy as np
    ts = np.linspace(0, 2 * np.pi, 160)[:-1]
    pts = np.c_[16 * (0.62 * np.sin(ts) ** 3 + 0.38 * np.sin(ts)),
                13 * np.cos(ts) - 5 * np.cos(2 * ts) - 2 * np.cos(3 * ts) - np.cos(4 * ts)] / 17.0
    cusp = (np.abs(pts[:, 0]) < 0.25) & (pts[:, 1] > 0)
    for _ in range(40):                     # round only the top dip so the bevel can't spike
        sm = 0.25 * np.roll(pts, 1, 0) + 0.5 * pts + 0.25 * np.roll(pts, -1, 0)
        pts[cusp] = sm[cusp]
    cu = bpy.data.curves.new("Heart", "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = 0.16
    cu.bevel_depth = 0.12
    cu.bevel_resolution = 6
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for pt, (a, b_) in zip(sp.points, pts):
        pt.co = (a * 0.8, b_ * 0.8, 0, 1)
    sp.use_cyclic_u = True
    cu.materials.append(M.principled("FxHeart", "#F59AB5", rough=0.28, sss=0.3, coat=0.8,
                                     emission="#F7A9C2", emission_strength=0.45))
    hob = bpy.data.objects.new("Heart", cu)
    bpy.context.scene.collection.objects.link(hob)
    hob.rotation_euler = (math.radians(90), 0, 0)
    hob.location = (0, 0, 0.12)
    scene.render_to(os.path.join(out, "heart.png"))

    setup()
    gold = M.principled("FxStar", "#F8E4A8", rough=0.3, coat=0.7, emission="#FFF1C4", emission_strength=1.6)
    st = world.puffy_star("Sparkle", 1.05, gold, points=4, inner=0.2, depth=0.3)
    st.modifiers["sub"].levels = st.modifiers["sub"].render_levels = 1
    st.rotation_euler = (math.radians(90), 0, 0)
    scene.render_to(os.path.join(out, "sparkle.png"))

    setup()
    gold = M.principled("FxStarB", "#FFD4E4", rough=0.3, coat=0.7, emission="#FFE3EE", emission_strength=1.2)
    st = world.puffy_star("Star5", 0.95, gold, points=5, inner=0.5, depth=0.4)
    st.rotation_euler = (math.radians(90), 0, 0)
    scene.render_to(os.path.join(out, "star.png"))

    setup()
    cu = bpy.data.curves.new("Z", "FONT")
    cu.body = "Z"
    cu.size = 1.7
    cu.extrude = 0.16
    cu.bevel_depth = 0.07
    cu.bevel_resolution = 4
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    try:
        cu.font = bpy.data.fonts.load("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", check_existing=True)
    except Exception:
        pass
    cu.materials.append(M.principled("FxZ", "#B9A6EE", rough=0.3, sss=0.2, coat=0.6,
                                     emission="#CDBEF6", emission_strength=0.8))
    ob = bpy.data.objects.new("Z", cu)
    bpy.context.scene.collection.objects.link(ob)
    ob.rotation_euler = (math.radians(90), math.radians(-10), 0)
    scene.render_to(os.path.join(out, "zzz.png"))


if __name__ == "__main__":
    main()
