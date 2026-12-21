"""LUMI production renderer: the full consistency set for one creature.

Run with the Blender-as-a-module Python (bpy 5.x):

    python render_sets.py <creature> [jobs] [--out DIR] [--quick]

jobs (comma separated, default all): turn, poses, expr, anim

Every image of a creature uses the same studio, the same orthographic camera
scale and the same ground line, so views, poses and animation frames line up
1:1 when swapped in the game.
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
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

from lumi import materials as M  # noqa: E402
from lumi import scene  # noqa: E402

POSES = ["idle", "happy", "sleep", "interact"]
VIEWS = {"front": 0, "three_quarter": -35, "side": -90, "back": 180}
EXPRESSIONS = ["happy", "surprised", "shy", "sad", "sleepy", "love", "curious"]

# head close-up framing for expression sheets: (target z, ortho size)
CLOSEUP = {
    "puff": (1.0, 2.55), "stella": (1.66, 2.9), "luna": (0.88, 3.0),
    "mushie": (1.84, 2.8), "fluff": (1.58, 2.75), "misty": (1.32, 2.5),
}

ANIM = {
    # name: (pose, frames)
    "idle": ("idle", 12),
    "happy": ("happy", 12),
    "sleep": ("sleep", 10),
}


def setup(res, spp):
    scene.reset()
    M.reset_cache()
    scene.configure_render(res=res, samples=spp)
    scn = bpy.context.scene
    vs = scn.view_settings
    vs.view_transform = "Khronos PBR Neutral"
    vs.look = "None"
    vs.exposure = 0.0
    scn.cycles_curves.shape = "RIBBONS"
    cy = scn.cycles
    cy.max_bounces, cy.transmission_bounces = 4, 2
    cy.diffuse_bounces, cy.glossy_bounces = 2, 2
    scn.render.use_persistent_data = True      # re-use hair BVH between views/frames
    return scn


def res(n, spp):
    scn = bpy.context.scene
    scn.render.resolution_x = scn.render.resolution_y = n
    scn.cycles.samples = spp


def stage(center):
    scene.world()
    scene.studio_lights(center=tuple(center))
    cam = scene.camera(loc=(0, -10, 1), target=tuple(center), lens=70)
    scene.shadow_catcher()
    return cam


def build(mod, pose, expr=None, hs=1.0, **kw):
    t = time.time()
    bd = mod.build(pose=pose, expr=expr, hair_scale=hs, **kw)
    print(f"  build {pose}/{expr} {time.time() - t:.1f}s", flush=True)
    return bd


def shoot(cam, path, target, size, yaw=0.0, pitch=6.0):
    if os.path.exists(path):
        print(f"  skip {os.path.basename(path)}", flush=True)
        return False
    scene.set_camera(cam, tuple(target), 12, yaw, pitch, ortho_scale=size)
    t = time.time()
    scene.render_to(path)
    print(f"  -> {os.path.relpath(path)} {time.time() - t:.1f}s", flush=True)
    return True


def frame_for(mod, name):
    """Common camera for every pose of a creature: union of all pose bounds."""
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    for pose in POSES:
        setup(64, 1)
        bd = build(mod, pose, hs=0.02)
        a, b = bd.bounds()
        lo, hi = np.minimum(lo, a), np.maximum(hi, b)
    ext = hi - lo
    size = float(max(ext[0], ext[1], ext[2] - 0.0)) * 1.1
    center = Vector((0.0, 0.0, float(lo[2] + hi[2]) / 2 - 0.02 * size))
    return dict(size=size, center=list(center), lo=lo.tolist(), hi=hi.tolist())


def bloom(path, mode):
    """Soft glow on emissive magic bits (post, so it also works on alpha)."""
    if not mode:
        return
    from PIL import Image, ImageFilter
    im = Image.open(path).convert("RGBA")
    a = np.asarray(im).astype(np.float32) / 255.0
    rgb, al = a[..., :3], a[..., 3:]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    if mode == "cyan":
        m = np.clip((g - r - 0.1) * 6, 0, 1) * np.clip((b - 0.82) * 8, 0, 1)
    else:
        m = np.clip((rgb.mean(-1) - 0.93) * 14, 0, 1)
    m = m * al[..., 0]
    glow_rgb = rgb * m[..., None]
    w = im.width
    out = np.zeros_like(a)
    for rad, k in ((w * 0.012, 0.9), (w * 0.035, 0.7)):
        layer = np.concatenate([glow_rgb, m[..., None]], -1)
        li = Image.fromarray((layer * 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(rad))
        out += np.asarray(li).astype(np.float32) / 255.0 * k
    rgb2 = rgb * al + out[..., :3]                      # premultiplied add
    al2 = np.clip(al + out[..., 3:] * 0.85, 0, 1)
    rgb2 = np.clip(rgb2 / np.maximum(al2, 1e-4), 0, 1)
    res_ = np.concatenate([rgb2, al2], -1)
    Image.fromarray((res_ * 255 + 0.5).astype(np.uint8), "RGBA").save(path)


BLOOM = {"misty": "cyan"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("creature")
    ap.add_argument("jobs", nargs="?", default="turn,poses,expr,anim")
    ap.add_argument("--out", default=os.path.join(HERE, "..", "renders"))
    ap.add_argument("--quick", action="store_true", help="low-res preview of every job")
    ap.add_argument("--only", default="", help="comma separated subset of items")
    args = ap.parse_args()

    name = args.creature
    mod = importlib.import_module(f"lumi.creatures.{name}")
    out = os.path.abspath(os.path.join(args.out, name))
    q = 0.4 if args.quick else 1.0
    R = lambda n: max(96, int(n * q))
    S = lambda s: max(8, int(s * (0.5 if args.quick else 1.0)))
    only = set(filter(None, args.only.split(",")))
    jobs = args.jobs.split(",")
    bl = BLOOM.get(name)

    fpath = os.path.join(out, "frame.json")
    if os.path.exists(fpath):
        fr = json.load(open(fpath))
    else:
        fr = frame_for(mod, name)
        os.makedirs(out, exist_ok=True)
        json.dump(fr, open(fpath, "w"), indent=1)
    size, center = fr["size"], Vector(fr["center"])
    print(f"[{name}] frame size {size:.2f} center {tuple(round(c, 2) for c in center)}", flush=True)

    if "turn" in jobs:
        d = os.path.join(out, "turnaround")
        os.makedirs(d, exist_ok=True)
        setup(R(768), S(48))
        bd = build(mod, "idle")
        cam = stage(center)
        for view, yaw in VIEWS.items():
            if only and view not in only:
                continue
            res(R(1024 if view == "three_quarter" else 768), S(48 if view == "three_quarter" else 40))
            p = os.path.join(d, f"{name}_{view}.png")
            if shoot(cam, p, center, size, yaw=yaw):
                bloom(p, bl)

    if "poses" in jobs:
        d = os.path.join(out, "poses")
        os.makedirs(d, exist_ok=True)
        for pose in POSES:
            if only and pose not in only:
                continue
            if os.path.exists(os.path.join(d, f"{name}_{pose}.png")):
                continue
            setup(R(768), S(40))
            bd = build(mod, pose, props=True) if name in ("mushie",) else build(mod, pose)
            cam = stage(center)
            p = os.path.join(d, f"{name}_{pose}.png")
            if shoot(cam, p, center, size, yaw=-25):
                bloom(p, bl)

    if "expr" in jobs:
        d = os.path.join(out, "expressions")
        os.makedirs(d, exist_ok=True)
        tz, cs = CLOSEUP[name]
        default = mod.EXPR_DEFAULT["idle"]
        exprs = [("default", default)] + [(e, e) for e in EXPRESSIONS if e != default]
        if default == "joy":
            exprs = [("default", "joy")] + [(e, e) for e in EXPRESSIONS]
        for label, e in exprs:
            if only and label not in only:
                continue
            if os.path.exists(os.path.join(d, f"{name}_expr_{label}.png")):
                continue
            setup(R(512), S(36))
            bd = build(mod, "idle", expr=e)
            cam = stage(center)
            p = os.path.join(d, f"{name}_expr_{label}.png")
            if shoot(cam, p, Vector((0, 0, tz)), cs, yaw=-8, pitch=4):
                bloom(p, bl)

    if "anim" in jobs:
        for clip, (pose, n) in ANIM.items():
            if only and clip not in only:
                continue
            d = os.path.join(out, "anim", clip)
            os.makedirs(d, exist_ok=True)
            setup(R(320), S(24))
            bd = build(mod, pose)
            cam = stage(center)
            scene.set_camera(cam, tuple(center), 12, -25, 6, ortho_scale=size)
            body = bd.parts["body"]
            base_s = Vector(body.scale)
            base_r = Vector(body.rotation_euler)
            base_h = bd.root.location.z
            for i in range(n):
                t = i / n
                s = math.sin(2 * math.pi * t)
                if clip == "idle":
                    sz, sxy, h = 1 + 0.028 * s, 1 - 0.012 * s, base_h
                    body.rotation_euler = (base_r.x, base_r.y + math.radians(1.6) * math.sin(2 * math.pi * t + 1.2), base_r.z)
                elif clip == "happy":
                    sz = 1 - 0.09 * math.cos(math.pi * t) ** 6 + 0.05 * math.sin(2 * math.pi * t) ** 2
                    sxy = 1 / math.sqrt(sz)
                    h = 0.42 * math.sin(math.pi * t)
                else:
                    sz, sxy, h = 1 + 0.04 * s, 1 + 0.016 * s, base_h
                body.scale = (base_s.x * sxy, base_s.y * sxy, base_s.z * sz)
                bd.root.location.z = h
                p = os.path.join(d, f"{name}_{clip}_{i:02d}.png")
                if os.path.exists(p):
                    continue
                scene.render_to(p)
                bloom(p, bl)
                print(f"  -> {clip} {i + 1}/{n}", flush=True)
            json.dump(dict(frames=n, fps=10 if clip != "sleep" else 6, loop=True),
                      open(os.path.join(d, "clip.json"), "w"))
    print(f"[{name}] done", flush=True)


if __name__ == "__main__":
    main()
