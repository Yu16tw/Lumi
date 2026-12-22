"""LUMI creature renderer v2 (look v2): resumable full set for one creature.

    python render_ultra.py luna [turn,poses,expr,anim,move] [--only a,b] [--quick]

Raw 8-bit PNG frames (plus emit_*.png night layers) go to
<raw>/creatures/<id>/, outside git. export_ultra.py turns them into app assets.
Every finished file is written atomically and skipped on the next run, so the
batch can be stopped at any time.

One ortho camera per creature is locked in art/renders/<cast>/<id>/frame_v2.json; views,
poses, clips and the 16-frame loops all use it.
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
from mathutils import Matrix, Vector  # noqa: E402

import render_buildings as RB  # noqa: E402
import render_moves as RM  # noqa: E402
import render_sets as RS  # noqa: E402
from lumi import creatures, refit as R, scene, ultra as U  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.environ.get("LUMI_RAW", os.path.abspath(os.path.join(ROOT, "..", "lumi_raw")))
N = 16
FPS = {"idle": 10, "happy": 14, "sleep": 7, "move": 16, "interact": 14}
EMIT = {"stella", "luna", "misty", *creatures.FRIENDS10}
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
        self.own = getattr(creatures.load(name), "idle", None) if clip == "idle" else None      # every friend has its own idle
        J = dict(getattr(bd, "joints", {}), head=bd.parts.get("head"))
        self.joints = {k: (o, o.location.copy(), o.rotation_euler.copy(), o.scale.copy()) for k, o in J.items() if o is not None}
        self.glows = [(o, o.data.energy) for o in bpy.data.objects if o.type == "LIGHT" and o.lightgroup == U.RIM_GROUP]
        pulse = dict(pearl="LumOrb", gem="FioGem", frost="FioMark", tailflower="FioTail", star=("NoaStar", "YulStar", "NoaSt", "YulSt"), jar="Ver", lantern="Dor", bflyL="Chi", bflyR="Chi")
        self.pulses = [(o, pulse[o["pulse"]]) for o in bpy.data.objects if o.get("pulse") in pulse]
        self.halos = [(o, o.scale.copy()) for o in bpy.data.objects if "Halo" in o.name]

    # ---- vocabulary of the personal idles (offsets on top of the rest pose)
    def rot(self, k, x=0.0, y=0.0, z=0.0):
        if k in self.joints:
            o, _, r, _ = self.joints[k]
            o.rotation_euler = (o.rotation_euler.x + math.radians(x), o.rotation_euler.y + math.radians(y), o.rotation_euler.z + math.radians(z))

    def move(self, k, x=0.0, y=0.0, z=0.0):
        if k in self.joints:
            o, l, _, _ = self.joints[k]
            o.location = l + Vector((x, y, z))

    def size(self, k, s):
        if k in self.joints:
            o, _, _, s0 = self.joints[k]
            o.scale = s0 * s

    def glow(self, prefix, k):
        for o, e in self.glows:
            if o.name.startswith(prefix):
                o.data.energy = e * k
        for o, s in self.halos:
            if o.name.startswith(prefix):
                o.scale = s * (0.80 + 0.20 * k)
        for o, keys in self.pulses:                      # ornaments taken from the picture breathe with their light
            if prefix.startswith(keys):
                b = next(n for n in o.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                b.inputs["Emission Strength"].default_value = 0.72 + 0.28 * k

    def blink(self, shut, side=None):
        for s, (op, cl) in getattr(self.bd, "eyes", {}).items():
            if side in (None, s):
                for o in op:
                    o.hide_render = shut
                for o in cl:
                    o.hide_render = not shut

    def show(self, prefix, n):
        """Show the first n parts of a trail."""
        for i, o in enumerate(getattr(self.bd, "trail", [])):
            o.hide_render = not (n[0] <= i < n[1])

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
        if self.own:                                     # personal idle: only the breath is shared
            self.piv.rotation_euler = (self.r0.x + 0.35 * m["pitch"], self.r0.y + 0.35 * m["roll"], self.r0.z)
            for o, l, r, s in self.joints.values():
                o.location, o.rotation_euler, o.scale = l, r, s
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
        if self.own:
            self.blink(False)
            self.own(self, ph, i)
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


def friend_frame(mod):
    """Tight camera for a friend: every pose from every camera angle that is used.
    The stage camera may look past the origin (tails, props); the island camera
    always looks at the origin because the friend turns round it."""
    P, idle = [], None
    for pose in mod.POSES:
        RS.setup(64, 1)
        bd = mod.build(pose=pose, hair_scale=0.03)
        B_update()
        pts = []
        for o in bd.meshes + bd.hair + bd.extra:
            if o is None or o.name not in bpy.data.objects or "Halo" in o.name or "Fly" in o.name:
                continue
            M_ = np.array(o.matrix_world)
            if o.type == "MESH" and len(o.data.vertices):
                v = np.empty(len(o.data.vertices) * 3)
                o.data.vertices.foreach_get("co", v)
                v = v.reshape(-1, 3)
            elif o.type == "CURVES":
                v = np.empty(len(o.data.points) * 3, dtype=np.float32)
                o.data.position_data.foreach_get("vector", v)
                v = v.reshape(-1, 3)
            else:
                v = np.array([c[:] for c in o.bound_box])
            pts.append(v @ M_[:3, :3].T + M_[:3, 3])
        q = np.concatenate(pts)
        q = q[np.random.default_rng(0).choice(len(q), min(len(q), 60000), replace=False)]
        if pose == "idle":
            idle = q
        jump = 0.40 if pose == "happy" else 0.0
        P.append(np.r_[q, q + [0, 0, jump]] if jump else q)
    A = np.concatenate(P)
    lo, hi = A.min(0), A.max(0)
    c = np.array([(idle[:, 0].min() + idle[:, 0].max()) / 2, (idle[:, 1].min() + idle[:, 1].max()) / 2, (lo[2] + hi[2]) / 2])

    def need(c, yaws, pitch):
        d, out = A - c, 0.0
        for y in yaws:
            a, p = math.radians(y), math.radians(pitch)
            u = d[:, 0] * math.cos(a) + d[:, 1] * math.sin(a)
            w = -d[:, 0] * math.sin(a) + d[:, 1] * math.cos(a)
            v = d[:, 2] * math.cos(p) + w * math.sin(p)
            out = max(out, np.abs(u).max(), np.abs(v).max())
        return 2 * out
    size = max(need(c, list(RS.VIEWS.values()), SHOT_PITCH), need(c, [mod.SHOT["yaw"]], mod.SHOT["pitch"])) * 1.05
    c2 = np.array([0, 0, c[2]])
    move = need(c2, [RM.CAM_YAW - d for d in RM.DIRS.values()], RM.CAM_PITCH) * 1.11
    return dict(size=round(float(size), 4), center=c.round(4).tolist(), move_size=round(float(move), 4), move_center=c2.round(4).tolist(), lo=lo.round(4).tolist(), hi=hi.round(4).tolist())


def get_frame(mod, name):
    p = os.path.join(creatures.renders(name), "frame_v2.json")
    if os.path.exists(p):
        fr = json.load(open(p))
        if fr.get("look") == 2:
            return fr
    fr = friend_frame(mod) if creatures.group(name) == "friends10" else RS.frame_for(mod, name)
    # room for jumps, stretch and swaying tips on every side
    if "move_size" not in fr:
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
    mod = creatures.load(name)
    res, spp = (160, 16) if a.quick else (a.res, a.spp)
    out = os.path.join(RAW, "_quick" if a.quick else "creatures", name)
    only = set(filter(None, a.only.split(",")))
    jobs = a.jobs.split(",")
    fr = get_frame(mod, name)
    size, center = fr["size"], Vector(fr["center"])
    emit = name in EMIT
    yaw0 = getattr(mod, "SHOT", {}).get("yaw", SHOT_YAW)              # friends keep the angle of their reference
    friend = creatures.group(name) == "friends10"
    pitch0 = mod.SHOT["pitch"] if friend else SHOT_PITCH
    msize, mcenter = fr.get("move_size", size * 1.12), Vector(fr.get("move_center", list(center)))
    log = []

    def stage(yaw, pitch, r=res, osize=size, target=center, light_yaw=0.0):
        U.lights(center, **R.light(mod))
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
        mode = kw.pop("mode", "hero")

        def b():
            R.MODE = mode                                  # light and ornaments of the picture, or even light for the other sides
            configure(r, spp, emit).render.use_persistent_data = not kw.pop("anim", False)      # moving hair: keep only one copy in memory
            if a.quick:
                kw["hair_scale"] = 0.15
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
        go([(f"turn_{v}.png", setv(y)) for v, y in RS.VIEWS.items() if not (friend and v == "three_quarter")], builder("idle", mode="round"),
           lambda: stage(0, SHOT_PITCH))
        if friend:                                       # the three-quarter view is the view of the owner's picture
            go([("turn_three_quarter.png", lambda bd, cam: None)], builder("idle"), lambda: stage(yaw0, pitch0))
        # the card is shown large, so it gets its own 1024 px three-quarter view
        lit[0] = 0.0
        cy = yaw0 if friend else -20
        go([("card_src.png", (lambda bd, cam: None) if friend else setv(cy))], builder("idle", r=1024 if not a.quick else 256),
           lambda: stage(cy, pitch0))
    if "poses" in jobs:
        for p in RS.POSES:
            go([(f"pose_{p}.png", lambda bd, cam: None)], builder(p), lambda: stage(yaw0, pitch0))
    if "expr" in jobs:
        tz, cs = getattr(mod, "CLOSEUP", None) or RS.CLOSEUP[name]
        dflt = mod.EXPR_DEFAULT["idle"]
        for lab, e in [("default", dflt)] + [(e, e) for e in RS.EXPRESSIONS]:
            go([(f"expr_{lab}.png", lambda bd, cam: None)], builder("idle", e),
               lambda: stage(yaw0 if friend else -8, pitch0 if friend else 4, osize=cs, target=Vector((0, 0, tz))))
    if "anim" in jobs:
        def stage_clip():                             # also notes where the feet are in the picture
            cam, eo = stage(yaw0, pitch0)
            B_update()
            json.dump(dict(res=res, size=size, anchor_px=RM.anchor_px(cam, res)), open(os.path.join(out, "stage.json"), "w"))
            return cam, eo
        for clip in ("idle", "happy", "sleep"):
            def mk(i):
                return lambda act, cam: act.pose(i)
            go([(f"anim_{clip}_{i:02d}.png", mk(i)) for i in range(N)],
               lambda c=clip: Actor(builder(c, anim=True)(), name, c), stage_clip)
    if "move" in jobs:
        mode = RM.MODE[name]
        meta = dict(creature=name, mode=mode, frames=N, fps=FPS["move"], res=res, directions=list(RM.DIRS), clips={})
        for clip, d in [("move", d) for d in RM.DIRS] + [("interact", "fl")]:
            stem = f"{mode}_{d}" if clip == "move" else "interact"
            meta["clips"][stem] = dict(frames=N, fps=FPS[clip], loop=True)

            def bld(c=clip, d=d):
                bd = builder("interact" if c == "interact" else "walk" if "walk" in mod.POSES else "idle", anim=True, mode="round")()
                act = Actor(bd, name, c, mode)
                bd.root.rotation_euler = (0, 0, math.radians(RM.DIRS[d]))
                return act

            def prep():
                cam, eo = stage(RM.CAM_YAW, RM.CAM_PITCH, osize=msize, target=mcenter + Vector((0, 0, 0.12 if msize != size * 1.12 else 0.12)), light_yaw=RM.CAM_YAW)
                B_update()
                meta["anchor_px"] = RM.anchor_px(cam, res)
                meta["px_per_unit"] = round(res / msize, 3)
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
