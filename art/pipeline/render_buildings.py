"""Render LUMI island buildings as seamless-loop transparent WebP sequences.

    python render_buildings.py demo                 # the three review-gate demos
    python render_buildings.py all                  # resumable batch (skips finished frames)
    python render_buildings.py cream_cloud_house --quick
    python render_buildings.py cream_cloud_house,shell_house --look-version 2

Per building, into app/assets/world/buildings/<id>/:
    base_XX.webp   Cycles beauty frame (Khronos PBR Neutral, film transparent)
    emit_XX.webp   night glow layer: the "emit" light group (emissive surfaces
                   plus the light they spill), RGB = colour, A = intensity
    meta.json      frames, fps, anchor / tile size in pixels, emissive flag
Raw PNG/EXR stay in the scratch render dir; previews and QC go to
art/renders/buildings/<id>/.

--look-version 2 re-renders finished buildings whose meta.json is older. Frames
go to <raw>/<id>/v2/stage first; still blocks reuse frame 0; app/assets is
replaced only when the whole building passes QC. It needs the new materials
(lumi/buildings.py: LOOK_VERSION = 2).
"""
import argparse
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import building_stage as BS  # noqa: E402
import buildings_catalog as CAT  # noqa: E402
import qc_look  # noqa: E402
from lumi import building_types as BT  # noqa: E402
from lumi import buildings as K  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
ASSETS = os.path.join(ROOT, "app", "assets", "world", "buildings")
PREVIEW = os.path.join(ROOT, "art", "renders", "buildings")
RAW = os.environ.get("LUMI_RAW", os.path.join(ROOT, "..", "lumi_raw", "buildings"))
DEMO = ["starry_fountain", "cream_cloud_house", "magic_greenhouse"]


# ---------------------------------------------------------------------------
# colour: Khronos PBR Neutral (same curve Blender's view transform uses)
# ---------------------------------------------------------------------------
def pbr_neutral(c):
    c = c.copy()
    x = c.min(-1, keepdims=True)
    offset = np.where(x < 0.08, x - 6.25 * x * x, 0.04)
    c = c - offset
    peak = c.max(-1, keepdims=True)
    start, d = 0.8 - 0.04, 1 - (0.8 - 0.04)
    new_peak = 1 - d * d / (peak + d - start)
    comp = peak >= start
    scaled = c * np.where(comp, new_peak / np.maximum(peak, 1e-6), 1.0)
    g = 1 - 1 / (0.15 * (peak - new_peak) + 1)
    out = np.where(comp, scaled * (1 - g) + new_peak * g, c)
    return np.clip(out, 0, 1)


def srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 0), 1 / 2.4) - 0.055)


def emit_output(scn):
    """Compositor: pass the beauty through and write the "emit" light group
    (linear, half float EXR) next to it on every render."""
    ng = bpy.data.node_groups.new("LumiComp", "CompositorNodeTree")
    scn.compositing_node_group = ng
    scn.render.use_compositing = True
    rl = ng.nodes.new("CompositorNodeRLayers")
    rl.scene = scn
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    go = ng.nodes.new("NodeGroupOutput")
    ng.links.new(rl.outputs["Image"], go.inputs[0])
    fo = ng.nodes.new("CompositorNodeOutputFile")
    fo.file_output_items.new("RGBA", "glow")
    fo.save_as_render = False
    for it in fo.file_output_items:
        it.save_as_render = False
    fo.format.media_type = "IMAGE"
    fo.format.file_format = "OPEN_EXR"
    fo.format.color_depth = "16"
    fo.format.color_mode = "RGB"
    ng.links.new(rl.outputs[f"Combined_{K.EMIT_GROUP}"], fo.inputs[0])
    return fo


def read_exr_rgb(path):
    import OpenEXR
    with OpenEXR.File(path, separate_channels=True) as f:
        ch = f.channels()
        return np.stack([ch[c].pixels.astype(np.float32) for c in "RGB"], -1)


def emit_layer(rgb_lin):
    """Linear light-group RGB -> straight-alpha RGBA mask (sRGB)."""
    from scipy import ndimage
    rgb = np.stack([ndimage.median_filter(rgb_lin[..., i], size=3) for i in range(3)], -1)
    rgb = np.stack([ndimage.gaussian_filter(rgb[..., i], 0.6) for i in range(3)], -1)
    val = srgb(pbr_neutral(np.maximum(rgb, 0)))
    a = np.clip(val.max(-1), 0, 1)
    a = np.where(a < 0.02, 0, a)
    col = val / np.maximum(a[..., None], 1e-4)
    return np.concatenate([np.clip(col, 0, 1), a[..., None]], -1)


def save_webp(arr01, path):
    from PIL import Image
    im = Image.fromarray((np.clip(arr01, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    im.save(path, "WEBP", quality=95, method=6, alpha_quality=100)


def load_rgba(path):
    from PIL import Image
    return np.asarray(Image.open(path).convert("RGBA")).astype(np.float32) / 255.0


# ---------------------------------------------------------------------------
# render
# ---------------------------------------------------------------------------
def frame_paths(bid, i, folder=None):
    a = folder or os.path.join(ASSETS, bid)
    return os.path.join(a, f"base_{i:02d}.webp"), os.path.join(a, f"emit_{i:02d}.webp")


def is_done(spec):
    for i in range(spec["frame_count"]):
        b, e = frame_paths(spec["id"], i)
        if not os.path.exists(b) or (spec["has_emissive"] and not os.path.exists(e)):
            return False
    return os.path.exists(os.path.join(ASSETS, spec["id"], "meta.json"))


def settings(spec):
    """Full-quality resolution, samples and frame count."""
    return spec["resolution_px"], (256 if spec["footprint_w"] >= 3 else 192), spec["frame_count"]


def render_building(spec, quick=False, extra=False, log=None, stage=None, raw_dir=None, look_version=1):
    bid = spec["id"]
    n = spec["footprint_w"]
    look = quick == "look"   # design check: half size, 1 frame, low samples
    res, spp, frames = settings(spec)
    if quick:
        res, spp, frames = max(128, res // (2 if look else 4)), (24 if look else 12), (1 if look else 3)
    out_a = (stage or os.path.join(ASSETS, bid)) if not quick else os.path.join(RAW, "_look" if look else "_quick", bid)
    raw = raw_dir or os.path.join(RAW, bid)
    os.makedirs(out_a, exist_ok=True)
    os.makedirs(raw, exist_ok=True)
    todo = [i for i in range(frames) if quick or not all(
        os.path.exists(p) for p in frame_paths(bid, i, out_a)[: 2 if spec["has_emissive"] else 1])
        or (stage and not os.path.exists(os.path.join(raw, f"base_{i:02d}.png")))]
    if extra and not os.path.exists(os.path.join(raw, "loop_check.png")):
        todo.append(frames)
    if not todo and os.path.exists(os.path.join(out_a, "meta.json")):
        print(f"[{bid}] complete, skip", flush=True)
        return None
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    K.reset()
    K.setup_render(res, spp)
    K.lights()
    cam, meta = K.iso_camera(n, res)
    bd = BT.build(spec)
    t_build = time.time() - t0
    print(f"[{bid}] {n}x{n} {res}px {spp}spp {frames}f build {t_build:.1f}s todo {todo}", flush=True)
    scn = bpy.context.scene
    fo = emit_output(scn) if spec["has_emissive"] else None
    times = []
    for i in todo:
        t = time.time()
        bd.animate((i % frames) / frames)
        png = os.path.join(raw, f"base_{i:02d}.png" if i < frames else "loop_check.png")
        scn.render.filepath = png
        if fo is not None:
            fo.directory = raw + os.sep
            fo.file_name = f"emit_{i:02d}_"
        bpy.ops.render.render(write_still=True)
        if i == frames:
            print(f"  loop-check frame {time.time() - t:.1f}s", flush=True)
            continue
        base_w, emit_w = frame_paths(bid, i, out_a)
        save_webp(load_rgba(png), base_w)
        if fo is not None:
            exr = os.path.join(raw, f"emit_{i:02d}_glow.exr")
            save_webp(emit_layer(read_exr_rgb(exr)), emit_w)
            os.remove(exr)
        dt = time.time() - t
        times.append(dt)
        print(f"  frame {i + 1}/{frames} {dt:.1f}s", flush=True)
    meta.update(id=bid, frames=frames, fps=spec["fps"], resolution_px=res, footprint=[n, n],
                has_emissive=spec["has_emissive"], emissive_color=spec["emissive_color"],
                samples=spp, loop=True, look_version=look_version)
    with open(os.path.join(out_a, "meta.json"), "w") as f:
        json.dump(meta, f, indent=1)
    if log is not None and times:
        log[bid] = dict(res=res, spp=spp, frames=frames, build_s=round(t_build, 1),
                        frame_s=round(float(np.mean(times)), 1), total_s=round(time.time() - t0, 1))
    return times


# ---------------------------------------------------------------------------
# QC (numpy): seamless loop, emissive mask, edge fringes
# ---------------------------------------------------------------------------
def qc(spec, folder=None, raw_dir=None):
    from scipy import ndimage
    bid = spec["id"]
    folder = folder or os.path.join(ASSETS, bid)
    N = spec["frame_count"]
    base = [load_rgba(os.path.join(folder, f"base_{i:02d}.webp")) for i in range(N)]
    res = base[0].shape[0]
    pm = [np.concatenate([b[..., :3] * b[..., 3:], b[..., 3:]], -1) for b in base]
    d = [float(np.abs(pm[i + 1] - pm[i]).mean()) for i in range(N - 1)]
    wrap = float(np.abs(pm[0] - pm[-1]).mean())
    med = float(np.median(d))
    r = dict(id=bid, frames=N, res=res, step_median=med, step_max=max(d), wrap=wrap)
    r["loop_seamless"] = wrap <= 1.6 * max(d) + 1e-4 and wrap <= 2.5 * med + 2e-4
    chk = os.path.join(raw_dir or os.path.join(RAW, bid), "loop_check.png")
    if os.path.exists(chk):
        c = load_rgba(chk)
        r["frameN_vs_frame0"] = float(np.abs(np.concatenate([c[..., :3] * c[..., 3:], c[..., 3:]], -1) - pm[0]).mean())
        r["loop_identity"] = r["frameN_vs_frame0"] < 0.002
    a = base[0][..., 3]
    r["transparent_frac"] = float((a < 0.01).mean())
    r["corners_clear"] = bool(max(a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]) < 0.01)
    # edge fringe: semi-transparent rim pixels vs the opaque colour just inside
    bad, tot = 0, 0
    for b in base[:: max(1, N // 4)]:
        al = b[..., 3]
        edge = (al > 0.06) & (al < 0.94)
        solid = al > 0.97
        lum = b[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
        w = ndimage.uniform_filter(solid.astype(np.float32), 7)
        inner = ndimage.uniform_filter(lum * solid, 7) / np.maximum(w, 1e-4)
        has = edge & (w > 0.05)
        dark = has & (lum < inner * 0.45) & (inner > 0.25)
        white = has & (lum > np.minimum(inner + 0.4, 0.995)) & (inner < 0.55)
        bad += int(dark.sum() + white.sum())
        tot += int(has.sum())
    r["edge_pixels"] = tot
    r["edge_fringe_frac"] = bad / max(tot, 1)
    r["edges_clean"] = r["edge_fringe_frac"] < 0.01
    if spec["has_emissive"]:
        em = [load_rgba(os.path.join(folder, f"emit_{i:02d}.webp")) for i in range(N)]
        ea = np.stack([e[..., 3] for e in em])
        cover = (ea[0] > 0.15) & (a > 0.02)
        r["emit_peak"] = float(ea.max())
        r["emit_cover_frac"] = float(cover.sum() / max((a > 0.02).sum(), 1))
        # glow detached from any geometry; the 1-2 px bloom halo around tiny sparkles is allowed
        halo = max(2, round(2 * res / 512))
        body = ndimage.binary_dilation(a > 0.02, iterations=halo)
        r["emit_outside_frac"] = float(((ea[0] > 0.15) & ~body).sum() / max((ea[0] > 0.15).sum(), 1))
        r["emit_breath"] = float(ea.reshape(N, -1).mean(1).std())
        ed = [float(np.abs(em[i + 1][..., 3] - em[i][..., 3]).mean()) for i in range(N - 1)]
        r["emit_wrap_ok"] = float(np.abs(em[0][..., 3] - em[-1][..., 3]).mean()) <= 1.6 * max(ed) + 1e-4
        r["emissive_ok"] = (r["emit_peak"] > 0.5 and 0.002 < r["emit_cover_frac"] < 0.6
                            and r["emit_outside_frac"] < 0.02 and r["emit_wrap_ok"])
    r["pass"] = all(r.get(k, True) for k in ("loop_seamless", "loop_identity", "corners_clear", "edges_clean",
                                             "emissive_ok")) and 12 <= N <= 16
    return r


# ---------------------------------------------------------------------------
# previews: day / night loops on an island tile, plus a comparison sheet
# ---------------------------------------------------------------------------
def night_composite(b, e, res):
    """Mirror of app/shaders/day_night_emissive.frag (starry setting)."""
    from scipy import ndimage
    a = b[..., 3:]
    rgb = b[..., :3] * a * np.array([0.30, 0.32, 0.52])
    glow = e[..., :3] * e[..., 3:]
    bloom = np.stack([ndimage.gaussian_filter(glow[..., i], res * 0.012) for i in range(3)], -1)
    bloom2 = np.stack([ndimage.gaussian_filter(glow[..., i], res * 0.035) for i in range(3)], -1)
    add = glow * 1.25 + bloom * 0.9 + bloom2 * 0.6
    out_rgb = rgb + add
    out_a = np.clip(np.maximum(a[..., 0], np.clip(add.max(-1) * 1.2, 0, 1)), 0, 1)[..., None]
    return np.concatenate([out_rgb, out_a], -1)


def tile_bg(res, n, meta, night=False):
    """A soft grass diamond under the footprint on a pastel/night backdrop."""
    from PIL import Image, ImageDraw, ImageFilter
    bg = (32, 30, 58) if night else (255, 244, 232)
    im = Image.new("RGB", (res, res), bg)
    dr = ImageDraw.Draw(im)
    cx, cy = meta["anchor_px"]
    tw, th = meta["tile_w_px"] * n / 2 * 1.08, meta["tile_h_px"] * n / 2 * 1.08
    grass = (58, 88, 70) if night else (190, 222, 150)
    dr.polygon([(cx, cy - th), (cx + tw, cy), (cx, cy + th), (cx - tw, cy)], fill=grass)
    sh = Image.new("L", (res, res), 0)
    ImageDraw.Draw(sh).ellipse([cx - tw * 0.6, cy - th * 0.45, cx + tw * 0.6, cy + th * 0.5], fill=90)
    sh = sh.filter(ImageFilter.GaussianBlur(res * 0.03))
    arr = np.asarray(im).astype(np.float32) / 255
    arr *= 1 - np.asarray(sh)[..., None] / 255 * 0.35
    return arr


def over(dst, src_premul_rgb, src_a):
    return src_premul_rgb + dst * (1 - src_a)


def previews(spec, folder=None):
    from PIL import Image
    bid = spec["id"]
    folder = folder or os.path.join(ASSETS, bid)
    meta = json.load(open(os.path.join(folder, "meta.json")))
    N, res, n = meta["frames"], meta["resolution_px"], spec["footprint_w"]
    out = os.path.join(PREVIEW, bid)
    os.makedirs(out, exist_ok=True)
    day_bg, night_bg = tile_bg(res, n, meta), tile_bg(res, n, meta, night=True)
    day, night = [], []
    for i in range(N):
        b = load_rgba(os.path.join(folder, f"base_{i:02d}.webp"))
        day.append(over(day_bg, b[..., :3] * b[..., 3:], b[..., 3:]))
        if spec["has_emissive"]:
            e = load_rgba(os.path.join(folder, f"emit_{i:02d}.webp"))
            nc = night_composite(b, e, res)
            night.append(np.clip(over(night_bg, nc[..., :3], nc[..., 3:]), 0, 1))
    sz = min(res, 640)

    def frames_to(imgs, path, fmt):
        ims = [Image.fromarray((np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((sz, sz), Image.LANCZOS)
               for x in imgs]
        kw = dict(save_all=True, append_images=ims[1:], duration=int(1000 / meta["fps"]), loop=0)
        if fmt == "WEBP":
            ims[0].save(path, "WEBP", quality=90, method=4, **kw)
        else:
            ims[0].save(path, "GIF", optimize=True, disposal=2, **kw)
        return ims

    frames_to(day, os.path.join(out, "preview_day.webp"), "WEBP")
    frames_to(day, os.path.join(out, "preview_day.gif"), "GIF")
    if night:
        frames_to(night, os.path.join(out, "preview_night.webp"), "WEBP")
        frames_to(night, os.path.join(out, "preview_night.gif"), "GIF")
    # comparison sheet: day | night | emit mask, plus a frame strip
    cols = 3 if night else 1
    cw = 520
    sheet = Image.new("RGB", (cw * cols, cw + cw // 4 + 10), (255, 248, 240))
    pick = [Image.fromarray((np.clip(day[0], 0, 1) * 255).astype(np.uint8)).resize((cw, cw), Image.LANCZOS)]
    if night:
        pick.append(Image.fromarray((np.clip(night[0], 0, 1) * 255).astype(np.uint8)).resize((cw, cw), Image.LANCZOS))
        e = load_rgba(os.path.join(folder, "emit_00.webp"))
        m = np.concatenate([e[..., :3] * e[..., 3:], np.ones_like(e[..., 3:])], -1)
        m[..., :3] += np.array([0.08, 0.07, 0.12]) * (1 - e[..., 3:])
        pick.append(Image.fromarray((np.clip(m[..., :3], 0, 1) * 255).astype(np.uint8)).resize((cw, cw), Image.LANCZOS))
    for k, p in enumerate(pick):
        sheet.paste(p, (k * cw, 0))
    strip = cw * cols // N
    for i in range(N):
        t = Image.fromarray((np.clip(day[i], 0, 1) * 255).astype(np.uint8)).resize((strip, strip), Image.LANCZOS)
        sheet.paste(t, (i * strip, cw + 10))
    sheet.save(os.path.join(out, "compare_day_night.png"))
    return out


# ---------------------------------------------------------------------------
# look version >= 2: staged re-render, swapped in only when the building passes
# ---------------------------------------------------------------------------
def rerender(spec, version, extra=False, reuse=True, strict_look=False, log=None):
    bid = spec["id"]
    final = os.path.join(ASSETS, bid)
    stage = os.path.join(RAW, bid, f"v{version}", "stage")
    raw = os.path.join(RAW, bid, f"v{version}", "raw")
    BS.recover(final)
    res, spp, frames = settings(spec)
    key = BS.stamp(dict(spec=spec, res=res, spp=spp, frames=frames, look=version))
    BS.prepare(stage, raw, key)
    render_building(spec, extra=extra, log=log, stage=stage, raw_dir=raw, look_version=version)
    reused = None
    if reuse:
        from PIL import Image
        pngs = [np.asarray(Image.open(os.path.join(raw, f"base_{i:02d}.png")).convert("RGBA")) for i in range(frames)]
        out, share, masks = BS.reuse_static(pngs)
        paths = [frame_paths(bid, i, stage)[0] for i in range(frames)]
        for a, p in zip(out, paths):                      # encoded once more from the raw picture
            save_webp(a.astype(np.float32) / 255, p)
        reused = dict(share=round(share, 3), mean_error=round(BS.reused_error(paths, masks), 3))
        print(f"[{bid}] still blocks reused {share:.0%}, mean error after encoding {reused['mean_error']:.2f}/255",
              flush=True)
    r = qc(spec, folder=stage, raw_dir=raw)
    r["look_version"] = version
    r["reuse"] = reused
    if reused and reused["mean_error"] > 1:
        r["pass"] = False
    old = os.path.join(final, "base_00.webp")
    r["look"] = qc_look.check(os.path.join(stage, "base_00.webp"), old if os.path.exists(old) else None)
    print(qc_look.line(bid, r["look"]), flush=True)
    if strict_look and not r["look"]["ok"]:
        r["pass"] = False
    out = os.path.join(PREVIEW, bid)
    if not r["pass"]:
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, "qc_failed.json"), "w") as f:
            json.dump(r, f, indent=1)
        print(f"[{bid}] QC FAIL, app pictures unchanged; new ones stay in {stage}", flush=True)
        return r
    BS.replace(stage, final, BS.frame_names(frames, spec["has_emissive"]))
    try:
        previews(spec)
    except Exception as ex:                       # the building is already in; only the preview sheet is missing
        print(f"[{bid}] previews failed: {ex}", flush=True)
    if os.path.exists(os.path.join(out, "qc_failed.json")):
        os.remove(os.path.join(out, "qc_failed.json"))
    print(f"[{bid}] QC PASS, replaced", flush=True)
    return r


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", help="comma separated ids, 'demo' or 'all'")
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("--look", action="store_true", help="half-size single-frame design check")
    ap.add_argument("--extra", action="store_true", help="render frame N too and prove it equals frame 0")
    ap.add_argument("--qc-only", action="store_true")
    ap.add_argument("--look-version", type=int, default=1, help="re-render buildings older than this")
    ap.add_argument("--no-reuse", action="store_true", help="look >= 2: do not reuse still blocks of frame 0")
    ap.add_argument("--strict-look", action="store_true", help="look >= 2: qc_look ranges must pass too")
    ap.add_argument("--allow-old-materials", action="store_true")
    ap.add_argument("--dry-run", action="store_true", help="only list what would be rendered")
    args = ap.parse_args()
    cat = CAT.by_id()
    ids = DEMO if args.ids == "demo" else (list(cat) if args.ids == "all" else args.ids.split(","))
    os.makedirs(PREVIEW, exist_ok=True)
    tpath = os.path.join(PREVIEW, "_timing.json")
    log = json.load(open(tpath)) if os.path.exists(tpath) else {}
    qpath = os.path.join(PREVIEW, "_qc.json")
    qlog = json.load(open(qpath)) if os.path.exists(qpath) else {}
    version = args.look_version
    preview_only = args.quick or args.look
    materials = getattr(K, "LOOK_VERSION", 1)
    if not (preview_only or args.qc_only or args.dry_run or args.allow_old_materials) and version > materials:
        ap.error(f"materials are look {materials}; rendering them as look {version} would mark old looks as new "
                 "(set LOOK_VERSION in lumi/buildings.py, or --allow-old-materials)")
    failed = []
    for bid in ids:
        spec = cat[bid]
        if spec["base_mesh"] not in BT.BUILDERS:
            print(f"[{bid}] no builder for {spec['base_mesh']} yet", flush=True)
            continue
        have = BS.look_of(os.path.join(ASSETS, bid))
        if not preview_only and have > version:
            print(f"[{bid}] already look {have}, never downgraded", flush=True)
            continue
        current = is_done(spec) and have >= version and qlog.get(bid, {}).get("pass")
        if args.dry_run:
            print(f"[{bid}] look {have} -> {version}: {'skip' if current and not preview_only else 'render'}", flush=True)
            continue
        if version > 1 and not preview_only and not args.qc_only:
            if is_done(spec) and have >= version:
                if current:
                    continue
            else:
                try:
                    r = rerender(spec, version, extra=args.extra, reuse=not args.no_reuse,
                                 strict_look=args.strict_look, log=log)
                except Exception as ex:
                    import traceback
                    traceback.print_exc()
                    print(f"[{bid}] FAILED {ex}", flush=True)
                    failed.append(bid)
                    continue
                json.dump(log, open(tpath, "w"), indent=1)
                if r["pass"]:
                    qlog[bid] = r
                    json.dump(qlog, open(qpath, "w"), indent=1)
                else:
                    failed.append(bid)
                continue
        elif not args.qc_only:
            if not preview_only and is_done(spec) and qlog.get(bid, {}).get("pass"):
                continue  # finished and already verified in an earlier run
            try:
                render_building(spec, quick="look" if args.look else args.quick, extra=args.extra,
                                log=None if preview_only else log, look_version=version)
            except Exception as ex:  # keep the batch going; the failure is logged
                import traceback
                traceback.print_exc()
                print(f"[{bid}] FAILED {ex}", flush=True)
                continue
            json.dump(log, open(tpath, "w"), indent=1)
        if args.quick or args.look:
            continue
        if is_done(spec):
            r = qc(spec)
            qlog[bid] = r
            json.dump(qlog, open(qpath, "w"), indent=1)
            previews(spec)
            print(f"[{bid}] QC {'PASS' if r['pass'] else 'FAIL'} "
                  + " ".join(f"{k}={v:.4f}" if isinstance(v, float) else f"{k}={v}" for k, v in r.items()
                             if k not in ("id",)), flush=True)
    if failed:
        print("not replaced:", ",".join(failed), flush=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
