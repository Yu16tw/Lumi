"""LUMI creature renderer v2 (look v2): resumable full set for one creature.

    python render_ultra.py luna [turn,poses,expr,anim,move] [--only a,b] [--quick]

Raw 8-bit PNG frames (plus emit_*.png night layers) go to
<raw>/creatures/<id>/, outside git. export_ultra.py turns them into app assets.
Every finished file is written atomically and skipped on the next run, so the
batch can be stopped at any time.

One ortho camera per creature is locked in art/renders/<id>/frame_v2.json; views,
poses, clips and the 16-frame loops all use it.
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
from mathutils import Matrix, Vector  # noqa: E402

import render_buildings as RB  # noqa: E402
import render_moves as RM  # noqa: E402
import render_sets as RS  # noqa: E402
from lumi import scene, ultra as U  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.environ.get("LUMI_RAW", os.path.abspath(os.path.join(ROOT, "..", "lumi_raw")))
N = 16
FPS = {"idle": 10, "happy": 14, "sleep": 7, "move": 16, "interact": 14}
EMIT = {"stella", "luna", "misty"}
LAG = 1.7 / N                    # fur, ears and tails arrive ~1.7 frames late
SHOT_YAW, SHOT_PITCH = -25.0, 6.0


def configure(res, spp, emit):
    scn = RS.setup(res, spp)
    cy = scn.cycles
    cy.adaptive_threshold = 0.01
    cy.adaptive_min_samples = 32
    cy.max_bounces, cy.transparent_max_bounces = 5, 12
    cy.transmission_bounces = 4
    scn.render.film_transparent = True
    if emit:
        U.use_emit_group()
    return scn


def motion(clip, ph, mode="walk"):
    """Body motion as periodic functions of the phase (radians)."""
    s, c = np.sin, np.cos
    z = np.zeros_like(ph)
    m = dict(h=z, sz=z + 1, roll=z, pitch=z, yaw=z)
    if clip == "idle":                       # one slow breath + a tiny sway
        m.update(sz=1 + 0.030 * s(ph), roll=np.radians(1.8) * s(ph + 1.2), pitch=np.radians(0.8) * c(ph))
    elif clip == "sleep":
        m.update(sz=1 + 0.042 * s(ph), pitch=np.radians(1.2) * s(ph - 0.5))
    elif clip == "happy":                    # squash, jump, stretch, land
        up = np.clip(s(ph), 0, None) ** 0.85
        crouch = np.clip(-s(ph), 0, None) ** 1.4
        m.update(h=0.40 * up, sz=1 + 0.045 * up * (1 - 0.6 * up) * 2 - 0.085 * crouch,
                 roll=np.radians(4) * s(ph) * c(ph))
    elif clip == "interact":
        m.update(h=0.07 * np.clip(s(2 * ph), 0, None) ** 1.5, sz=1 + 0.045 * s(2 * ph - 0.4),
                 roll=np.radians(7) * s(ph), pitch=np.radians(-4) + z)
    elif mode == "walk":
        hop = np.abs(s(ph))
        m.update(h=0.12 * hop ** 1.1, sz=1 + 0.055 * hop - 0.075 * (1 - hop) ** 4,
                 roll=np.radians(3.8) * s(ph), pitch=np.radians(7) + np.radians(2) * c(2 * ph))
    else:                                    # float
        m.update(h=0.16 + 0.06 * s(ph), sz=1 + 0.025 * s(ph + 0.8), roll=np.radians(4) * s(ph),
                 pitch=np.radians(8) + z)
    return m


def disp(clip, ph, mode):
    m = motion(clip, ph, mode)
    return np.stack([m["roll"] * 1.3, -m["pitch"] * 1.3, m["h"] + (m["sz"] - 1) * 1.4], -1)


def lagged(clip, mode, gain=3.4):
    """Tip offset (fraction of hair length): where the body was a moment ago."""
    lead = 2.0 if clip == "move" else 0.0
    base = np.array([[0, 0.05 * lead, 0]])

    def fn(phase):
        ph = 2 * np.pi * phase
        d = disp(clip, ph - 2 * np.pi * LAG, mode) - disp(clip, ph, mode)
        soft = np.stack([np.sin(ph), np.cos(ph), 0 * ph], -1) * 0.035       # faint breeze
        return np.tanh(d * gain) * 0.55 + soft + base
    return fn


class Actor:
    def __init__(self, bd, name, clip, mode="walk"):
        self.bd, self.clip, self.mode = bd, clip, mode
        self.piv = bd.parts["body"]
        self.r0, self.s0 = self.piv.rotation_euler.copy(), self.piv.scale.copy()
        self.h0 = bd.root.location.z
        self.sway = U.Sway(bd.hair)
        self.fn = lagged(clip, mode)
        self.soft = [(p, ax, amp, p.rotation_euler.copy()) for p, ax, amp in getattr(bd, "soft", [])]
        self.paws = getattr(bd, "feet", []) if clip in ("move", "interact") else []
        self.paw0 = [(p.location.copy(), p.rotation_euler.copy()) for p in self.paws]
        self.floaters = [(o, o.location.copy()) for o in getattr(bd, "floaters", [])]

    def pose(self, i):
        t = i / N
        ph = 2 * math.pi * t
        m = {k: float(np.asarray(v).reshape(-1)[0]) for k, v in motion(self.clip, np.array([ph]), self.mode).items()}
        sz = m["sz"]
        sxy = 1 / math.sqrt(sz)
        self.piv.rotation_euler = (self.r0.x + m["pitch"], self.r0.y + m["roll"], self.r0.z + m["yaw"])
        self.piv.scale = (self.s0.x * sxy, self.s0.y * sxy, self.s0.z * sz)
        self.bd.root.location.z = m["h"] + (0 if self.clip in ("happy", "move", "interact") else self.h0)
        tip = self.fn(np.array([t]))[0]
        for p, ax, amp, r0 in self.soft:                 # ears / arms / tails / wings
            r = r0.copy()
            r["xyz".index(ax)] += math.radians(amp) * (tip[2] * 2.2 + 0.35 * math.sin(ph - 1.1))
            p.rotation_euler = r
        for k, p in enumerate(self.paws):
            l0, r0 = self.paw0[k]
            sg = 1 if k % 2 == 0 else -1
            if self.clip == "move" and self.mode == "walk":
                fwd = sg * math.sin(ph)
                p.location = (l0.x, l0.y - 0.09 * fwd, l0.z + 0.05 * max(0.0, sg * math.cos(ph)))
                p.rotation_euler = (r0.x - math.radians(18) * fwd, r0.y, r0.z)
        for k, (o, l0) in enumerate(self.floaters):
            a = ph + k * 1.7
            o.location = l0 + Vector((0.03 * math.sin(a), 0, 0.045 * math.cos(a)))
        self.sway.apply(t, self.fn)
        B_update()


def B_update():
    bpy.context.view_layer.update()


def shot(path, emit_out):
    """Render beauty (and the night light group) atomically; returns seconds."""
    t = time.time()
    tmp = path[:-4] + ".part.png"
    if emit_out is not None:
        emit_out.directory = os.path.dirname(path)
        emit_out.file_name = "_e_" + os.path.basename(path)[:-4]
    scene.render_to(tmp)
    if emit_out is not None:
        from PIL import Image
        d = os.path.dirname(path)
        exr = [f for f in os.listdir(d) if f.startswith("_e_" + os.path.basename(path)[:-4]) and f.endswith(".exr")]
        lay = RB.emit_layer(RB.read_exr_rgb(os.path.join(d, exr[0])))
        Image.fromarray((np.clip(lay, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(
            os.path.join(d, "emit_" + os.path.basename(path)))
        for f in exr:
            os.remove(os.path.join(d, f))
    os.replace(tmp, path)
    return time.time() - t


def get_frame(mod, name):
    p = os.path.join(ROOT, "art", "renders", name, "frame_v2.json")
    if os.path.exists(p):
        fr = json.load(open(p))
        if fr.get("look") == 2:
            return fr
    fr = RS.frame_for(mod, name)
    # room for jumps, stretch and swaying tips on every side
    fr["size"] = round(fr["size"] * 1.05, 4)
    fr["look"] = 2
    json.dump(fr, open(p, "w"), indent=1)
    return fr


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("creature")
    ap.add_argument("jobs", nargs="?", default="turn,poses,expr,anim,move")
    ap.add_argument("--only", default="")
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("--res", type=int, default=512)
    ap.add_argument("--spp", type=int, default=256)
    a = ap.parse_args()
    name = a.creature
    mod = importlib.import_module(f"lumi.creatures.{name}")
    res, spp = (160, 16) if a.quick else (a.res, a.spp)
    out = os.path.join(RAW, "_quick" if a.quick else "creatures", name)
    only = set(filter(None, a.only.split(",")))
    jobs = a.jobs.split(",")
    fr = get_frame(mod, name)
    size, center = fr["size"], Vector(fr["center"])
    emit = name in EMIT
    log = []

    def stage(yaw, pitch, r=res, osize=size, target=center, light_yaw=0.0):
        U.lights(center, **mod.LIGHT)
        B_update()                       # matrix_world must exist before the rig is turned
        if light_yaw:
            RM.turn_lights(light_yaw)
        cam = scene.camera(loc=(0, -10, 1), target=tuple(center), lens=70)
        scene.set_camera(cam, tuple(target), 12, yaw, pitch, ortho_scale=osize)
        return cam, (RB.emit_output(bpy.context.scene) if emit else None)

    def go(items, build, prepare):
        """items: [(filename, fn-before-render)] sharing one built scene."""
        todo = [(f, fn) for f, fn in items if (not only or any(o in f for o in only))
                and not os.path.exists(os.path.join(out, f))]
        if not todo:
            return
        os.makedirs(out, exist_ok=True)
        ctx = build()
        cam, eo = prepare()
        for f, fn in todo:
            fn(ctx, cam)
            s = shot(os.path.join(out, f), eo)
            log.append(s)
            print(f"  {name} {f} {s:.1f}s", flush=True)

    def builder(pose, expr=None, r=res, **kw):
        def b():
            configure(r, spp, emit)
            return mod.build(pose=pose, expr=expr, **kw)
        return b

    if "turn" in jobs:
        lit = [0.0]

        def setv(yaw):
            def f(bd, cam):                        # turntable: the studio turns with the camera
                RM.turn_lights(yaw - lit[0])
                lit[0] = yaw
                scene.set_camera(cam, tuple(center), 12, yaw, SHOT_PITCH, ortho_scale=size)
            return f
        go([(f"turn_{v}.png", setv(y)) for v, y in RS.VIEWS.items()], builder("idle"),
           lambda: stage(0, SHOT_PITCH))
        # the card is shown large, so it gets its own 1024 px three-quarter view
        lit[0] = 0.0
        go([("card_src.png", setv(-20))], builder("idle", r=1024 if not a.quick else 256),
           lambda: stage(-20, SHOT_PITCH))
    if "poses" in jobs:
        for p in RS.POSES:
            go([(f"pose_{p}.png", lambda bd, cam: None)], builder(p), lambda: stage(SHOT_YAW, SHOT_PITCH))
    if "expr" in jobs:
        tz, cs = getattr(mod, "CLOSEUP", None) or RS.CLOSEUP[name]
        dflt = mod.EXPR_DEFAULT["idle"]
        for lab, e in [("default", dflt)] + [(e, e) for e in RS.EXPRESSIONS]:
            go([(f"expr_{lab}.png", lambda bd, cam: None)], builder("idle", e),
               lambda: stage(-8, 4, osize=cs, target=Vector((0, 0, tz))))
    if "anim" in jobs:
        for clip in ("idle", "happy", "sleep"):
            def mk(i):
                return lambda act, cam: act.pose(i)
            go([(f"anim_{clip}_{i:02d}.png", mk(i)) for i in range(N)],
               lambda c=clip: Actor(builder(c)(), name, c), lambda: stage(SHOT_YAW, SHOT_PITCH))
    if "move" in jobs:
        mode = RM.MODE[name]
        meta = dict(creature=name, mode=mode, frames=N, fps=FPS["move"], res=res, directions=list(RM.DIRS), clips={})
        for clip, d in [("move", d) for d in RM.DIRS] + [("interact", "fl")]:
            stem = f"{mode}_{d}" if clip == "move" else "interact"
            meta["clips"][stem] = dict(frames=N, fps=FPS[clip], loop=True)

            def bld(c=clip, d=d):
                bd = builder("interact" if c == "interact" else "walk" if "walk" in mod.POSES else "idle")()
                act = Actor(bd, name, c, mode)
                bd.root.rotation_euler = (0, 0, math.radians(RM.DIRS[d]))
                return act

            def prep():
                cam, eo = stage(RM.CAM_YAW, RM.CAM_PITCH, osize=size * 1.12,
                                target=center + Vector((0, 0, 0.12)), light_yaw=RM.CAM_YAW)
                B_update()
                meta["anchor_px"] = RM.anchor_px(cam, res)
                meta["px_per_unit"] = round(res / (size * 1.12), 3)
                json.dump(meta, open(os.path.join(out, "island.json"), "w"), indent=1)
                return cam, eo

            def mk2(i):
                return lambda act, cam: act.pose(i)
            go([(f"island_{stem}_{i:02d}.png", mk2(i)) for i in range(N)], bld, prep)
    if log:
        print(f"[{name}] {len(log)} renders, mean {np.mean(log):.1f}s", flush=True)
    print(f"[{name}] DONE", flush=True)


if __name__ == "__main__":
    main()
