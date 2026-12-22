"""Fits a friend to its owner's picture (see lumi/refit.py).

python fit_ref.py view  <id>     model without the fit, seen from the angle of the picture -> <tmp>/<id>_model.png
python fit_ref.py grid  <id>     model and picture side by side with a pixel grid (for the landmarks)
python fit_ref.py solve <id>     landmarks + outlines -> warp field, painted-out coat colours -> fit/<id>.npz
python fit_ref.py tone  <id>     renders the fitted friend and evens out the remaining colour difference
python fit_ref.py score <id>     outline overlap and colour distance to the picture

fit/<id>.json holds the hand-made part: "pairs" [model x, y, picture x, y] in
pixels (model view is 1000 px), "cut" = outlines of neighbours to remove,
"hide" = outlines of eyes and ornaments that must not colour the coat.
"""
import glob
import json
import math
import os
import sys
import time

import cv2
import numpy as np
from scipy.interpolate import RBFInterpolator
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
REFS = os.path.join(ROOT, "art", "references", "creatures_v2")
FIT = os.path.join(REFS, "fit")
TMP = os.environ.get("LUMI_FIT_TMP", os.path.join(ROOT, "..", "lumi_raw", "fit"))
V = 1000                                   # pixels of the model view
ZOOM = 1.12                                # a little air round the friend on the comparison sheet
to_lin = lambda s: np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)
to_srgb = lambda l: np.where(l <= 0.0031308, l * 12.92, 1.055 * np.clip(l, 0, None) ** (1 / 2.4) - 0.055)


def ref_path(c):
    return glob.glob(os.path.join(REFS, c + "_reference.*"))[0]


def picture(c):
    im = cv2.cvtColor(cv2.imread(ref_path(c)), cv2.COLOR_BGR2RGB)
    a = cv2.imread(os.path.join(FIT, c + "_matte.png"), 0)
    p = os.path.join(FIT, c + ".json")
    sp = json.load(open(p)) if os.path.exists(p) else {}
    up = os.path.join(FIT, c + "_x4.webp")                       # small pictures: locally upscaled copy, landmarks stay in original pixels
    if os.path.exists(up):
        im = cv2.cvtColor(cv2.imread(up), cv2.COLOR_BGR2RGB)
        a = cv2.resize(a, (im.shape[1], im.shape[0]), interpolation=cv2.INTER_CUBIC)
    f = im.shape[1] / cv2.imread(os.path.join(FIT, c + "_matte.png"), 0).shape[1]
    L, T, R_, B_ = (round(v * f) for v in sp.get("pad", (0, 0, 0, 0)))              # room for parts the picture crops
    if f != 1 or L or T or R_ or B_:
        im = cv2.copyMakeBorder(im, T, B_, L, R_, cv2.BORDER_REFLECT if sp.get("reflect") else cv2.BORDER_REPLICATE)
        a = cv2.copyMakeBorder(a, T, B_, L, R_, cv2.BORDER_CONSTANT, value=0)

        def mul(s):                                            # original pixels -> pixels of the working picture
            if s and isinstance(s[0], list):
                return [mul(v) for v in s]
            if len(s) == 5:
                return [s[0] * f + L, s[1] * f + T, s[2] * f, s[3] * f, s[4]]
            return [s[0] * f + L, s[1] * f + T]
        for k in ("cut", "hide", "keep", "nocontour"):
            sp[k] = [mul(s) for s in sp.get(k, [])]
        sp["bare"] = [mul(s) for s in sp.get("bare", [])]
        sp["paint"] = [{**q, "shape": mul(q["shape"])} for q in sp.get("paint", [])]
        sp["face"] = [mul(s) for s in sp.get("face", [])]
        sp["relief"] = {k: {a_: ([mul(s) for s in v] if a_ in ("shape", "sure", "not", "out") else v) for a_, v in (r if isinstance(r, dict) else dict(shape=r)).items()} for k, r in sp.get("relief", {}).items()}
        sp["pairs"] = [[q[0], q[1], q[2] * f + L, q[3] * f + T] for q in sp.get("pairs", [])]
        sp["eyes"] = {s: mul((e + [0])[:5]) for s, e in sp.get("eyes", {}).items()}
        for k in ("nose",):
            if k in sp:
                sp[k] = mul(sp[k])
        sp["mouth"] = [mul(q) for q in sp.get("mouth", [])]
        sp["off"] = [L, T]
        sp["f"] = f
    return im, a, sp


def pack(lin):
    s = (np.clip(to_srgb(np.clip(lin, 0, 1)), 0, 1) * 255 + 0.5).astype(np.uint8)
    return cv2.imencode(".webp", cv2.cvtColor(s, cv2.COLOR_RGB2BGR), [cv2.IMWRITE_WEBP_QUALITY, 97])[1]


def camera(c, size=None):
    from lumi import creatures
    sh = creatures.load(c).SHOT
    return sh["yaw"], sh["pitch"], size or sh["size"]


def shoot(c, out, res=V, spp=6, hs=0.15, fit=False, pose="idle", expr=None, yaw=None, light=True):
    """Renders the friend from the angle of its picture and returns (centre, size)."""
    if not fit:
        os.environ["LUMI_NOFIT"] = "1"
    else:
        os.environ.pop("LUMI_NOFIT", None)
    import bpy
    import render_sets as RS
    from lumi import creatures, refit as R, scene, ultra as U
    R.MODE = "hero"
    mod = creatures.load(c)
    y, p, size = camera(c)
    RS.setup(res, spp)
    bd = mod.build(pose=pose, expr=expr, hair_scale=hs)
    U.lights(bd.center, **R.light(mod))
    bpy.context.view_layer.update()
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    scene.set_camera(cam, tuple(bd.center), 12, y, p, ortho_scale=size)
    scene.render_to(os.path.abspath(out))
    global FACE
    FACE = face_marks(bd, y, p, size)
    return list(bd.center), size


def face_marks(bd, yaw, pitch, size):
    """Eye rims, nose and mouth corners of the model in pixels of the model view."""
    from lumi import refit as R
    r, u, _ = R.axes(yaw, pitch)
    f, s = bd.face, bd.face.s
    M = np.array(bd.parts["head"].matrix_world @ bd.parts["head"].matrix_basis.inverted())      # rest -> idle turn of the head
    hp = bd.parts["head"]
    T = np.array(hp.matrix_world @ (hp.parent.matrix_world @ hp.matrix_parent_inverse @ __import__("mathutils").Matrix.Translation(hp.location)).inverted())
    c = np.array(bd.center)

    def px(q):
        q = T[:3, :3] @ np.array(q) + T[:3, 3] - c
        return [round(float(V / 2 + q @ r / size * V), 2), round(float(V / 2 - q @ u / size * V), 2)]
    k = math.sqrt(max(0.05, 1 - min(0.95, s.eye_embed) ** 2)) * s.eye_r * s.scale * getattr(s, "rim_k", 1.0)
    out = {}
    for side in (-1, 1):
        out[f"eye{side}"] = [px(f.on_face(side * s.eye_sep + math.cos(t) * k * s.eye_sx, s.eye_y + math.sin(t) * k * s.eye_sy, 0.0)[0]) for t in np.linspace(0, 2 * np.pi, 16, endpoint=False)]
    out["nose"] = px(f.on_face(0, s.nose_y if s.nose else -0.165, 0.0)[0])
    out["mouth"] = [px(f.on_face(x * s.mouth_w * s.mouth_scale, s.mouth_y, 0.0)[0]) for x in (-1, 0, 1)]
    return out


def view(c):
    os.makedirs(TMP, exist_ok=True)
    t = time.time()
    ce, size = shoot(c, os.path.join(TMP, c + "_model.png"))
    y, p, _ = camera(c)
    json.dump(dict(center=ce, size=size, yaw=y, pitch=p, face=FACE), open(os.path.join(TMP, c + "_view.json"), "w"))
    print(c, "view", round(time.time() - t), "s")
    grid(c)


def ticks(im, step=100):
    im = im.copy()
    h, w = im.shape[:2]
    for x in range(0, w, step):
        cv2.line(im, (x, 0), (x, h), (255, 255, 255), 1)
        cv2.putText(im, str(x), (x + 2, 14), 0, 0.45, (255, 255, 0), 1, cv2.LINE_AA)
    for y in range(0, h, step):
        cv2.line(im, (0, y), (w, y), (255, 255, 255), 1)
        cv2.putText(im, str(y), (2, y + 14), 0, 0.45, (255, 255, 0), 1, cv2.LINE_AA)
    return im


def grid(c, crop=None):
    """Side by side at the same scale; the picture gets a grid in its own pixels."""
    im, a, sp = picture(c)
    f0 = sp.get("f", 1)
    m = cv2.imread(os.path.join(TMP, c + "_model.png"), cv2.IMREAD_UNCHANGED)
    k = m[..., 3:] / 255.0
    m = (cv2.cvtColor(m[..., :3], cv2.COLOR_BGR2RGB) * k + np.array([120, 140, 120]) * (1 - k)).astype(np.uint8)
    h, w = im.shape[:2]
    q = V / max(h, w)
    f = a[..., None] / 255.0
    r = cv2.resize((im * (0.35 + 0.65 * f)).astype(np.uint8), (round(w * q), round(h * q)), interpolation=cv2.INTER_CUBIC)
    q *= f0
    st = max(20, int(round(100 / q / 10) * 10))                 # grid step in original picture pixels
    for x in range(0, round(w / f0), st):
        cv2.line(r, (round(x * q), 0), (round(x * q), V), (255, 255, 255), 1)
        cv2.putText(r, str(x), (round(x * q) + 2, 14), 0, 0.45, (255, 255, 0), 1, cv2.LINE_AA)
    for y in range(0, round(h / f0), st):
        cv2.line(r, (0, round(y * q)), (V, round(y * q)), (255, 255, 255), 1)
        cv2.putText(r, str(y), (2, round(y * q) + 14), 0, 0.45, (255, 255, 0), 1, cv2.LINE_AA)
    r = cv2.copyMakeBorder(r, 0, V - r.shape[0], 0, V - r.shape[1], cv2.BORDER_CONSTANT)
    out = np.hstack([ticks(m), r])
    cv2.imwrite(os.path.join(TMP, c + "_grid.png"), cv2.cvtColor(out, cv2.COLOR_RGB2BGR))


def polys(sh, shape, smooth=False):
    m = np.zeros(shape[:2], np.uint8)
    for s in sh:
        if smooth and isinstance(s[0], list):                       # rounded corners
            q = np.array(s, float)
            for _ in range(3):
                n_ = np.roll(q, -1, 0)
                q = np.stack([q * 0.75 + n_ * 0.25, q * 0.25 + n_ * 0.75], 1).reshape(-1, 2)
            s = q.tolist()
        if len(s) == 5 and not isinstance(s[0], list):          # ellipse x, y, rx, ry, angle
            cv2.ellipse(m, (round(s[0]), round(s[1])), (round(s[2]), round(s[3])), s[4], 0, 360, 255, -1)
        else:
            cv2.fillPoly(m, [np.array(s, np.int32)], 255)
    return m


def outline(mask, step):
    """Points on the outer contours with outward normals."""
    cs, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    P, N = [], []
    for k in cs:
        k = k[:, 0].astype(float)
        if len(k) < 60:
            continue
        s = np.stack([np.convolve(np.pad(k[:, i], 9, mode="wrap"), np.ones(19) / 19, "valid") for i in (0, 1)], 1)
        t = np.roll(s, -6, 0) - np.roll(s, 6, 0)
        n = np.stack([t[:, 1], -t[:, 0]], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        area = 0.5 * np.sum(s[:, 0] * np.roll(s[:, 1], -1) - np.roll(s[:, 0], -1) * s[:, 1])
        if area < 0:
            n = -n
        P.append(s[::step])
        N.append(n[::step])
    return np.concatenate(P), np.concatenate(N)


def fill(img, mask, soft=2.0):
    """Paints masked pixels with the surrounding coat (push-pull), keeps the rest."""
    w = (mask == 0).astype(np.float32)
    lv = [(img.astype(np.float32) * w[..., None], w)]
    while min(lv[-1][1].shape) > 4:
        a, b = lv[-1]
        lv.append((cv2.resize(a, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA), cv2.resize(b, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA)))
    a, b = lv[-1]
    c = a / np.maximum(b, 1e-6)[..., None]
    for a, b in lv[-2::-1]:
        up = cv2.resize(c, (b.shape[1], b.shape[0]), interpolation=cv2.INTER_LINEAR)
        k = np.clip(b * 1.0, 0, 1)[..., None]
        c = a / np.maximum(b, 1e-6)[..., None] * k + up * (1 - k)
    return c


def segment(im, sh):
    """Alpha mask of one ornament: hand-drawn outline, refined by GrabCut unless exact=True."""
    m = polys(sh["shape"], im.shape, sh.get("smooth"))
    r = max(3, round(0.012 * max(im.shape[:2])))
    ys, xs = np.nonzero(m)
    x0, x1, y0, y1 = max(0, xs.min() - 3 * r), min(im.shape[1], xs.max() + 3 * r), max(0, ys.min() - 3 * r), min(im.shape[0], ys.max() + 3 * r)
    sub, k = im[y0:y1, x0:x1], m[y0:y1, x0:x1]
    if not sh.get("exact"):
        g = np.full(k.shape, cv2.GC_BGD, np.uint8)
        g[k > 0] = cv2.GC_PR_FGD
        core = cv2.erode(k, np.ones((2 * r + 1, 2 * r + 1), np.uint8))
        g[core > 0] = cv2.GC_FGD if sh.get("core") else cv2.GC_PR_FGD
        for s in sh.get("sure", []):
            q = polys([s], im.shape)[y0:y1, x0:x1]
            g[q > 0] = cv2.GC_FGD
        for s in sh.get("not", []):
            q = polys([s], im.shape)[y0:y1, x0:x1]
            g[q > 0] = cv2.GC_BGD
        cv2.grabCut(cv2.cvtColor(sub, cv2.COLOR_RGB2BGR), g, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
        k = ((g == cv2.GC_FGD) | (g == cv2.GC_PR_FGD)).astype(np.uint8) * 255
        k = cv2.morphologyEx(k, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    for s in sh.get("out", []):                                     # something else is in front here
        k = np.where(polys([s], im.shape)[y0:y1, x0:x1] > 0, 0, k).astype(np.uint8)
    return cv2.GaussianBlur(k, (0, 0), sh.get("soft", 1.2)), int(x0), int(y0)


def solve(c, contour=True):
    im, a, sp = picture(c)
    h, w = im.shape[:2]
    vw = json.load(open(os.path.join(TMP, c + "_view.json")))
    cut = polys(sp.get("cut", []), im.shape)
    a = a.copy()
    a[cut > 0] = 0
    px = vw["size"] / V
    PR = [q[:4] for q in sp["pairs"]]
    mk, f0 = vw.get("face", {}), sp.get("f", 1)
    for side, e in sp.get("eyes", {}).items():                                          # exact eye openings of the picture: x, y, rx, ry, angle
        a_ = math.radians(e[4] if len(e) > 4 else 0)
        for t, q in zip(np.linspace(0, 2 * np.pi, 16, endpoint=False), mk["eye" + side]):
            x, y = e[2] * math.cos(t), -e[3] * math.sin(t)
            PR.append([*q, e[0] + x * math.cos(a_) - y * math.sin(a_), e[1] + x * math.sin(a_) + y * math.cos(a_)])
    if "nose" in sp:
        PR.append([*mk["nose"], *sp["nose"]])
    for q, t in zip(mk.get("mouth", []), sp.get("mouth", [])):
        PR.append([*q, *t])
    PR = np.array(PR, float)
    uv = np.c_[(PR[:, 0] - V / 2) * px, -(PR[:, 1] - V / 2) * px]                       # landmarks on the model
    rp = PR[:, 2:4]
    A = np.c_[uv - uv.mean(0)].ravel()                                                  # similarity without rotation
    R = (np.c_[rp[:, 0], -rp[:, 1]] - np.array([rp[:, 0].mean(), -rp[:, 1].mean()])).ravel()
    k = sp.get("scale") or float((A @ R) / (R @ R))                                      # view units per picture pixel
    o = np.array([rp[:, 0].mean() - uv[:, 0].mean() / k, rp[:, 1].mean() + uv[:, 1].mean() / k])
    to_uv = lambda p: np.c_[(p[:, 0] - o[0]) * k, -(p[:, 1] - o[1]) * k]
    src, dst = [uv], [to_uv(rp)]
    sm = [np.full(len(uv), 0.0)]
    ring = np.array([(math.cos(t) * 2.4, math.sin(t) * 2.4) for t in np.linspace(0, 2 * np.pi, 16, endpoint=False)])
    res0 = np.linalg.norm(dst[0] - uv, axis=1)
    print(c, "scale %.5f origin %s  landmark offset mean %.3f max %.3f" % (k, o.round(1), res0.mean(), res0.max()))
    for i in np.argsort(-res0)[:6]:
        print("      pair", PR[i].round(0).tolist(), (dst[0][i] - uv[i]).round(3))

    def field(s, d, smooth):
        s_, d_ = np.concatenate([*s, ring]), np.concatenate([*[q - p for p, q in zip(s, d)], ring * 0])
        return RBFInterpolator(s_, d_, kernel="thin_plate_spline", smoothing=np.r_[np.concatenate(smooth) + 1e-5, np.full(16, 1e-3)], neighbors=None)
    f = field(src, dst, sm)
    if contour:
        m = cv2.imread(os.path.join(TMP, c + "_model.png"), cv2.IMREAD_UNCHANGED)[..., 3]
        mp, mn = outline(((m > 110) * 255).astype(np.uint8), 9)
        mu = np.c_[(mp[:, 0] - V / 2) * px, -(mp[:, 1] - V / 2) * px]
        mn = mn * [1, -1]
        st = max(1, round(9 * px / k))
        nc = polys(sp.get("nocontour", []), im.shape)                                    # outline of something in front of the friend
        rq, rn = outline(((a > 110) * 255).astype(np.uint8), st)
        n_ = round(0.03 * max(h, w)) | 1                                                 # the outline next to a neighbour is not ours
        near = cv2.dilate(cut, np.ones((n_, n_), np.uint8)) if cut.any() else None
        ok = (rq[:, 0] > 3) & (rq[:, 1] > 3) & (rq[:, 0] < w - 4) & (rq[:, 1] < h - 4)      # not where the picture itself is cropped
        ok &= nc[np.clip(rq[:, 1].astype(int), 0, h - 1), np.clip(rq[:, 0].astype(int), 0, w - 1)] == 0
        if near is not None:
            ok &= near[np.clip(rq[:, 1].astype(int), 0, h - 1), np.clip(rq[:, 0].astype(int), 0, w - 1)] == 0
        rq, rn = rq[ok], rn[ok] * [1, -1]
        ru = to_uv(rq)
        T = cKDTree(ru)
        for it, reach in enumerate((0.16, 0.12, 0.08, 0.06)):
            q = mu + f(mu)
            d, i = T.query(q, k=12, distance_upper_bound=reach)
            i[~np.isfinite(d)] = 0
            ag = np.where(np.isfinite(d), np.einsum("nki,ni->nk", rn[i], mn), -1)
            sc = np.where(ag > 0.75, d, 9)
            j = sc.argmin(1)
            good = sc[np.arange(len(sc)), j] < 9
            tgt = ru[i[np.arange(len(sc)), j]]
            f = field([uv, mu[good]], [dst[0], tgt[good]], [np.full(len(uv), 0.0005), np.full(good.sum(), sp.get("contour_smooth", 0.02))])
        print("   outline points matched %d / %d, mean gap %.4f" % (good.sum(), len(mu), np.linalg.norm(mu[good] + f(mu[good]) - tgt[good], axis=1).mean()))
    lo, step, n = np.array([-2.5, -2.5]), 0.04, 126
    gx, gy = np.meshgrid(lo[0] + step * np.arange(n), lo[1] + step * np.arange(n))
    F = f(np.c_[gx.ravel(), gy.ravel()]).reshape(n, n, 2)
    # beyond the friend the field fades out instead of growing
    amp = np.linalg.norm(F, axis=-1)
    F *= np.minimum(1, sp.get("max_shift", 0.30) / np.maximum(amp, 1e-6))[..., None]

    raw = to_lin(im / 255.0).astype(np.float32)
    er = max(2, round(0.012 / k))
    hole = cv2.erode((a > 235).astype(np.uint8), np.ones((er, er), np.uint8)) == 0
    raw = fill(raw, (hole * 255).astype(np.uint8))
    def paint(img):                                                                       # parts the picture hides behind something: given colour
        for q in sp.get("paint", []):
            m = cv2.GaussianBlur(polys([q["shape"]], im.shape), (0, 0), q.get("soft", 3) * sp.get("f", 1)).astype(np.float32)[..., None] / 255
            h_ = q["color"].lstrip("#")
            col = to_lin(np.array([int(h_[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0).astype(np.float32)
            img = img * (1 - m) + col * m
        return img
    hide, face = polys(sp.get("hide", []), im.shape), polys(sp.get("face", []), im.shape)
    n_ = max(3, round(0.007 * max(h, w))) | 1                                              # a little more than the drawn outline
    hide = cv2.dilate(hide, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (n_, n_)))
    pic = paint(fill(raw, ((hide > 0) * 255).astype(np.uint8)) if hide.any() else raw)            # coat with the mouth of the picture
    both = np.maximum(hide, face)
    r_ = max(3, round(0.012 * max(h, w)))                                                # where the picture really shows this friend's coat
    know = cv2.dilate((a > 128).astype(np.uint8), np.ones((r_, r_), np.uint8))
    know[(cut > 0) | (hide > 0)] = 0
    for q in sp.get("paint", []):
        know[polys([q["shape"]], im.shape) > 0] = 1
    know = cv2.GaussianBlur(know * 255, (0, 0), 0.0015 * max(h, w) + 0.5)
    fur = paint(fill(raw, ((both > 0) * 255).astype(np.uint8))) if face.any() else pic
    if sp.get("eyes"):
        ey = np.array([[*sp["eyes"][s][:4], math.radians(sp["eyes"][s][4] if len(sp["eyes"][s]) > 4 else 0)] for s in ("-1", "1")])
    bare = sp.get("bare", []) + ([sp["relief"]["muzzle"]["shape"][0]] if "muzzle" in sp.get("relief", {}) else [])
    extra = dict(know=cv2.imencode(".png", know)[1], **(dict(eyes=ey) if sp.get("eyes") else {}), pic=pack(pic), bare=cv2.imencode(".png", polys(bare, im.shape))[1])
    for key, sh in sp.get("relief", {}).items():
        al, x0, y0 = segment(im, sh if isinstance(sh, dict) else dict(shape=sh))
        if isinstance(sh, dict) and sh.get("inset"):                      # hand-drawn outlines that caught a little background
            n = max(1, round(sh["inset"] * sp.get("f", 1)))
            al = cv2.GaussianBlur(cv2.erode(al, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * n + 1, 2 * n + 1))), (0, 0), 0.8 * sp.get("f", 1))
        if not (isinstance(sh, dict) and sh.get("own")):
          al = (al.astype(np.float32) * np.clip(a[y0:y0 + al.shape[0], x0:x0 + al.shape[1]] / 235.0, 0, 1)).astype(np.uint8)
        if isinstance(sh, dict) and sh.get("own"):                       # not part of the cut-out: colours come from inside its own outline only
            h2, w2 = al.shape
            L, T, R_, B_ = (round(v * sp.get("f", 1)) for v in sp.get("pad", (0, 0, 0, 0)))
            ok = np.zeros(im.shape[:2], np.uint8)
            ok[T:h - B_, L:w - R_] = 1
            ok[:] = 1 if sp.get("reflect") else ok                          # cropped cloth goes on with its own pattern
            ok = ok * (cut == 0)
            sub = to_lin(im[y0:y0 + h2, x0:x0 + w2] / 255.0).astype(np.float32)
            good = (cv2.erode((al > 200).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & (ok[y0:y0 + h2, x0:x0 + w2] > 0)
            extra["relc_" + key] = pack(fill(sub, ((~good) * 255).astype(np.uint8)))
        extra["rel_" + key], extra["rel_" + key + "_at"] = cv2.imencode(".png", al)[1], np.array([x0, y0])
    old = os.path.join(FIT, c + ".npz")
    gain = np.ones((64, max(8, round(64 * w / h)), 3), np.float32)
    if os.path.exists(old) and not sp.get("fresh"):
        g = np.load(old)["gain"]
        gain = g if g.shape == gain.shape else gain
    np.savez_compressed(old, yaw=vw["yaw"], pitch=vw["pitch"], center=np.array(vw["center"]), lo=lo, step=step, field=F.astype(np.float32), scale=k, origin=o, f=sp.get("f", 1.0), off=np.array(sp.get("off", [0, 0]), float),
                        fur=pack(fur), raw=pack(raw), gain=gain, alpha=cv2.imencode(".png", a)[1],
                        **extra, hide=cv2.imencode(".png", cv2.resize(cv2.dilate(hide, np.ones((3, 3), np.uint8)), (w // 2, h // 2)))[1])
    print("   ->", os.path.relpath(old, ROOT), os.path.getsize(old) // 1024, "KB")


def aligned(c, res, zoom=1.0):
    """The picture resampled into the camera of the model: (linear rgb, alpha)."""
    d = np.load(os.path.join(FIT, c + ".npz"))
    vw = json.load(open(os.path.join(TMP, c + "_view.json")))
    im, _, _ = picture(c)
    s = vw["size"] * zoom / res
    y, x = np.mgrid[0:res, 0:res]
    U, W = (x + 0.5 - res / 2) * s, -(y + 0.5 - res / 2) * s
    k, o = float(d["scale"]), d["origin"]
    X, Y = (o[0] + U / k).astype(np.float32), (o[1] - W / k).astype(np.float32)
    up = s / k                                                          # picture pixels per model pixel
    lin = to_lin(im / 255.0).astype(np.float32)
    al = cv2.imdecode(d["alpha"], 0).astype(np.float32) / 255
    if up > 1:
        lin, al = (cv2.GaussianBlur(q, (0, 0), up * 0.45) for q in (lin, al))
    return (cv2.remap(lin, X, Y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT),
            cv2.remap(al, X, Y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT))


def hidden(c, res):
    """Ornament mask of the picture in the camera of the model."""
    d = np.load(os.path.join(FIT, c + ".npz"))
    vw = json.load(open(os.path.join(TMP, c + "_view.json")))
    h = cv2.imdecode(d["hide"], 0).astype(np.float32) / 255
    s, k, o = vw["size"] / res, float(d["scale"]), d["origin"]
    y, x = np.mgrid[0:res, 0:res]
    X, Y = (o[0] + (x + 0.5 - res / 2) * s / k) / 2, (o[1] + (y + 0.5 - res / 2) * s / k) / 2
    return cv2.dilate(cv2.remap(h, X.astype(np.float32), Y.astype(np.float32), cv2.INTER_LINEAR), np.ones((3, 3), np.uint8))


def whole(c, res, zoom=1.0):
    """Everything of the friend that the picture shows, in the camera of the model:
    the cut-out plus the props that are kept apart from it (staff, basket, hat ...).
    Second mask: where the picture can tell at all - inside its border, and not
    where something else stands in front."""
    d = np.load(os.path.join(FIT, c + ".npz"))
    vw = json.load(open(os.path.join(TMP, c + "_view.json")))
    im, _, sp = picture(c)                                              # outlines in pixels of the working picture
    al = cv2.imdecode(d["alpha"], 0)
    h, w = al.shape
    for key, sh in sp.get("relief", {}).items():
        if isinstance(sh, dict) and sh.get("own") and "rel_" + key in d.files:
            r = cv2.imdecode(d["rel_" + key], 0)
            x0, y0 = d["rel_" + key + "_at"]
            al[y0:y0 + r.shape[0], x0:x0 + r.shape[1]] = np.maximum(al[y0:y0 + r.shape[0], x0:x0 + r.shape[1]], r)
    L, T, R_, B_ = (round(v * sp.get("f", 1)) for v in sp.get("pad", (0, 0, 0, 0)))
    seen = np.zeros((h, w), np.uint8)
    seen[T + 1:h - B_ - 1, L + 1:w - R_ - 1] = 255
    if sp.get("cut"):
        seen[polys(sp["cut"], (h, w)) > 0] = 0
    s, k, o = vw["size"] * zoom / res, float(d["scale"]), d["origin"]
    y, x = np.mgrid[0:res, 0:res]
    X, Y = (o[0] + (x + 0.5 - res / 2) * s / k).astype(np.float32), (o[1] + (y + 0.5 - res / 2) * s / k).astype(np.float32)
    get = lambda q: cv2.remap(q.astype(np.float32) / 255, X, Y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    return get(al), get(seen) > 0.5


def load_render(p):
    m = cv2.cvtColor(cv2.imread(p, cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA) / 255.0
    return to_lin(m[..., :3]).astype(np.float32), m[..., 3].astype(np.float32)


def score(c, p, quiet=False):
    R, ra = load_render(p)
    I, ia = aligned(c, R.shape[0])
    both = (ra > 0.5) & (ia > 0.5)
    all_, seen = whole(c, R.shape[0])
    m, q = (ra > 0.5) & seen, (all_ > 0.5) & seen
    iou = (m & q).sum() / (m | q).sum()
    lab = [cv2.cvtColor(cv2.GaussianBlur(to_srgb(np.clip(q, 0, 1)).astype(np.float32), (0, 0), 2), cv2.COLOR_RGB2LAB) for q in (R, I)]
    de = np.linalg.norm(lab[0] - lab[1], axis=-1)
    print(f"{c}: outline overlap {iou:.3f}, colour distance mean {de[both].mean():.1f}, 90% {np.percentile(de[both], 90):.1f}")
    return iou, de[both].mean()


def tone(c, p, sig=0.030, k=0.85):
    """One correction step: gain map *= blurred picture / blurred render."""
    R, ra = load_render(p)
    n = R.shape[0]
    I, ia = aligned(c, n)
    m = ((ra > 0.9) & (ia > 0.9)).astype(np.float32) * (1 - 0.97 * hidden(c, n))             # eyes and ornaments do not steer the coat
    s = sig * n
    b = lambda q: cv2.GaussianBlur(q * (m[..., None] if q.ndim == 3 else m), (0, 0), s)
    den = np.maximum(cv2.GaussianBlur(m, (0, 0), s), 1e-3)[..., None]
    A, B = b(I) / den, b(R) / den
    lum = np.array([0.2126, 0.7152, 0.0722], np.float32)
    la, lb = (A @ lum)[..., None] + 0.004, (B @ lum)[..., None] + 0.004
    q = np.clip(la / lb, 0.5, 2.0) ** k * np.clip((A + 0.020) / (la + 0.016) / ((B + 0.020) / (lb + 0.016)), 0.75, 1.33) ** (k * 0.75)       # mostly brightness, gently hue
    q = fill(q, ((cv2.GaussianBlur(m, (0, 0), s * 0.5) < 0.12) * 255).astype(np.uint8))
    d = dict(np.load(os.path.join(FIT, c + ".npz")))
    vw = json.load(open(os.path.join(TMP, c + "_view.json")))
    g = d["gain"]
    gh, gw = g.shape[:2]
    H, W = cv2.imdecode(d["alpha"], 0).shape
    y, x = np.mgrid[0:gh, 0:gw]
    X, Y = (x + 0.5) * W / gw, (y + 0.5) * H / gh
    U, Z = (X - d["origin"][0]) * float(d["scale"]), -(Y - d["origin"][1]) * float(d["scale"])
    mx, my = (U / vw["size"] + 0.5) * n, (0.5 - Z / vw["size"]) * n
    q = cv2.remap(q.astype(np.float32), mx.astype(np.float32), my.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    g = g * q
    gl = (g @ lum)[..., None]
    d["gain"] = (np.clip(gl, 0.45, 2.2) * np.clip(g / gl, 0.72, 1.38)).astype(np.float32)
    np.savez_compressed(os.path.join(FIT, c + ".npz"), **d)
    print("   gain mean", (d["gain"] @ lum).mean().round(2), "range", d["gain"].min().round(2), d["gain"].max().round(2))


def final(c, res=900, spp=64, hs=1.0):
    """Best quality hero view with its night layer, then art/renders/_compare_<id>.png."""
    os.environ.pop("LUMI_NOFIT", None)
    import bpy
    import render_buildings as RB
    import render_ultra as RU
    from lumi import creatures, refit as R, scene, ultra as U
    R.MODE = "hero"
    mod = creatures.load(c)
    y, p, size = camera(c)
    RU.configure(res, spp, True)
    bd = mod.build(pose="idle", hair_scale=hs)
    U.lights(bd.center, **R.light(mod))
    bpy.context.view_layer.update()
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    scene.set_camera(cam, tuple(bd.center), 12, y, p, ortho_scale=size * ZOOM)
    RU.shot(os.path.join(TMP, c + "_final.png"), RB.emit_output(bpy.context.scene))
    compare(c)


def auto(c, rounds=3, hs=0.6, res=640):
    """Tone matching and preview in one go: the model is built once."""
    os.environ.pop("LUMI_NOFIT", None)
    import bpy
    import render_sets as RS
    from lumi import creatures, refit as R, scene, ultra as U
    t = time.time()
    R.MODE = "hero"
    mod = creatures.load(c)
    y, p, size = camera(c)
    RS.setup(420, 12)
    bpy.context.scene.render.use_persistent_data = False
    bd = mod.build(pose="idle", hair_scale=hs)
    U.lights(bd.center, **R.light(mod))
    bpy.context.view_layer.update()
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    scene.set_camera(cam, tuple(bd.center), 12, y, p, ortho_scale=size)
    f = os.path.join(TMP, c + "_fit.png")
    for i in range(rounds):
        scene.render_to(f)
        score(c, f)
        tone(c, f)
        bd.fit.repaint(np.load(os.path.join(FIT, c + ".npz"))["gain"])
    RS.res(res, 20)
    scene.render_to(f)
    score(c, f)
    sbs(c, f, os.path.join(TMP, c + "_sbs.png"))
    print(round(time.time() - t), "s")


def blend(c, hs=0.30):
    """Tidy .blend of the fitted friend: named parts, camera, studio, 30 % of the coat (full coat: hair_scale=1.0)."""
    os.environ.pop("LUMI_NOFIT", None)
    import bpy
    import render_sets as RS
    from lumi import creatures, refit as R, scene, ultra as U
    R.MODE = "hero"
    mod = creatures.load(c)
    y, p, size = camera(c)
    RS.setup(1024, 256)
    bd = mod.build(pose="idle", hair_scale=hs)
    U.lights(bd.center, **R.light(mod))
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    scene.set_camera(cam, tuple(bd.center), 12, y, p, ortho_scale=size * ZOOM)
    for o in bpy.data.objects:                                   # only what the material reads
        if o.type == "CURVES":
            at = o.data.attributes
            n = len(o.data.points)
            v = np.empty(n * 4, np.float32)
            at["pt_col"].data.foreach_get("color", v)
            at.remove(at["pt_col"])
            at.new("pt_col", "BYTE_COLOR", "POINT").data.foreach_set("color", v)
            for k in ("root_col", "tip_col", "glow"):
                if at.get(k):
                    at.remove(at[k])
    bpy.context.scene["about"] = f"LUMI {c}: idle pose, seen from the angle of the reference. Rebuild with art/pipeline/lumi/creatures/friends10/{c}.py; full coat = hair_scale 1.0"
    bpy.ops.outliner.orphans_purge(do_recursive=True) if hasattr(bpy.ops.outliner, "orphans_purge") else None
    path = os.path.join(ROOT, "art", "models", c + ".blend")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("   ->", os.path.relpath(path, ROOT), round(os.path.getsize(path) / 1e6, 1), "MB")


def compare(c):
    """picture | day | night with glow | 48 px avatar | silhouette."""
    from PIL import Image, ImageDraw, ImageFont
    import compare_look as CL
    from friend_sheet import NAMES
    f = lambda s: ImageFont.truetype(CL.FONT, s)
    im = Image.open(os.path.join(TMP, c + "_final.png")).convert("RGBA")
    em = Image.open(os.path.join(TMP, "emit_" + c + "_final.png")).convert("RGBA")
    n = im.width
    I, ia = aligned(c, n, ZOOM)
    cut = Image.fromarray((np.dstack([to_srgb(np.clip(I, 0, 1)), ia]) * 255).clip(0, 255).astype(np.uint8), "RGBA")
    S, H = 760, 110
    W = Image.new("RGB", (S * 4 + 320, S + H + 60), (255, 248, 240))
    d = ImageDraw.Draw(W)
    d.text((30, 26), NAMES[c] + "：原圖與新版 3D 模型對照", font=f(48), fill=(74, 56, 80))
    day = CL.grad(S, S, (222, 236, 246), (246, 236, 224))

    def cell(k, bg, layer, label):
        bg = bg.convert("RGBA").resize((S, S))
        bg.alpha_composite(layer.resize((S, S), Image.LANCZOS))
        W.paste(bg.convert("RGB"), (k * S, H))
        d.text((k * S + 20, H + S + 10), label, font=f(30), fill=(74, 56, 80))
    cell(0, day, cut, "你的原圖（去背景）")
    cell(1, day, im, "新版 3D 模型　白天")
    bg = CL.grad(S, S, (22, 20, 56), (52, 44, 96))
    big = bg.convert("RGB").resize((n, n))
    out = CL.over(big, *CL.night(im, em))
    W.paste(out.convert("RGB").resize((S, S), Image.LANCZOS), (2 * S, H))
    d.text((2 * S + 20, H + S + 10), "新版　星空夜景＋發光層", font=f(30), fill=(74, 56, 80))
    al = im.getchannel("A")
    sil = Image.new("RGBA", im.size, (24, 20, 30, 255))
    sil.putalpha(al)
    cell(3, Image.new("RGB", (S, S), (240, 236, 230)), sil, "純黑剪影")
    bb = al.point(lambda v: 255 if v > 90 else 0).getbbox()
    s = max(bb[2] - bb[0], bb[3] - bb[1])
    x0, y0 = (bb[0] + bb[2] - s) // 2, (bb[1] + bb[3] - s) // 2
    for i, src in enumerate((cut, im)):
        a = src.crop((x0, y0, x0 + s, y0 + s)).resize((48, 48), Image.LANCZOS)
        t = Image.new("RGBA", (48, 48), (222, 232, 226, 255))
        t.alpha_composite(a)
        yy = H + 30 + i * 370
        W.paste(t.convert("RGB"), (4 * S + 30, yy))
        W.paste(t.convert("RGB").resize((240, 240), Image.LANCZOS), (4 * S + 30, yy + 62))
        d.text((4 * S + 92, yy + 8), "48px " + ("原圖" if i == 0 else "新版"), font=f(26), fill=(74, 56, 80))
    p = os.path.join(ROOT, "art", "renders", f"_compare_{c}.png")
    W.save(p, optimize=True)
    print("   ->", os.path.relpath(p, ROOT), W.size)


def before_after(c="lumia", old="fluff", tag="829affb"):
    """Gate sheet: creature of v1.2.0 | the owner's picture | new day | new night | 48 px avatar | silhouette."""
    import io
    import subprocess
    from PIL import Image, ImageDraw, ImageFont
    import compare_look as CL
    from friend_sheet import NAMES
    f = lambda s: ImageFont.truetype(CL.FONT, s)
    raw = subprocess.run(["git", "show", f"{tag}:app/assets/creatures/{old}/anim_idle_00.webp"], cwd=ROOT, capture_output=True, check=True).stdout
    was = Image.open(io.BytesIO(raw)).convert("RGBA")
    im = Image.open(os.path.join(TMP, c + "_final.png")).convert("RGBA")
    em = Image.open(os.path.join(TMP, "emit_" + c + "_final.png")).convert("RGBA")
    n = im.width
    I, ia = aligned(c, n, ZOOM)
    cut = Image.fromarray((np.dstack([to_srgb(np.clip(I, 0, 1)), ia]) * 255).clip(0, 255).astype(np.uint8), "RGBA")
    S, H, ink = 620, 110, (74, 56, 80)
    W = Image.new("RGB", (S * 5 + 330, S + H + 60), (255, 248, 240))
    d = ImageDraw.Draw(W)
    d.text((30, 26), f"改版前後：v1.2.0 舊生物 → {NAMES[c]}", font=f(46), fill=ink)
    day = CL.grad(S, S, (222, 236, 246), (246, 236, 224))

    def tight(q, m=0.04):
        x0, y0, x1, y1 = q.getchannel("A").point(lambda v: 255 if v > 60 else 0).getbbox()
        s = int(max(x1 - x0, y1 - y0) * (1 + 2 * m))
        x, y = (x0 + x1 - s) // 2, (y0 + y1 - s) // 2
        return q.crop((x, y, x + s, y + s))

    def cell(k, bg, layer, label):
        b = bg.convert("RGBA").resize((S, S))
        b.alpha_composite(tight(layer).resize((S, S), Image.LANCZOS))
        W.paste(b.convert("RGB"), (k * S, H))
        d.text((k * S + 18, H + S + 12), label, font=f(27), fill=ink)
    cell(0, day, was, "v1.2.0 舊生物")
    cell(1, day, cut, "你的原圖（去背景）")
    cell(2, day, im, "新版　白天")
    big = CL.grad(S, S, (22, 20, 56), (52, 44, 96)).convert("RGB").resize((n, n))
    W.paste(CL.over(big, *CL.night(im, em)).convert("RGB").resize((S, S), Image.LANCZOS), (3 * S, H))
    d.text((3 * S + 18, H + S + 12), "新版　星空夜景＋發光層", font=f(27), fill=ink)
    sil = Image.new("RGBA", im.size, (24, 20, 30, 255))
    sil.putalpha(im.getchannel("A"))
    cell(4, Image.new("RGB", (S, S), (240, 236, 230)), sil, "純黑剪影")
    for i, (src, lab) in enumerate(((was, "48px 舊版"), (im, "48px 新版"))):
        t = Image.new("RGBA", (48, 48), (222, 232, 226, 255))
        t.alpha_composite(tight(src, 0.0).resize((48, 48), Image.LANCZOS))
        yy = H + 10 + i * 320
        W.paste(t.convert("RGB"), (5 * S + 30, yy))
        W.paste(t.convert("RGB").resize((240, 240), Image.LANCZOS), (5 * S + 30, yy + 58))
        d.text((5 * S + 92, yy + 6), lab, font=f(26), fill=ink)
    p = os.path.join(ROOT, "art", "renders", "_compare_before_after.png")
    W.save(p, optimize=True)
    print("   ->", os.path.relpath(p, ROOT), W.size)


def turn(c, res=300, spp=16, hs=0.3, views=((0, 6), (90, 6), (180, 6), (-90, 6), (45, 20))):
    """Quick turnaround of the fitted friend."""
    os.environ.pop("LUMI_NOFIT", None)
    import bpy
    import render_moves as RM
    import render_sets as RS
    from lumi import creatures, refit as R, scene, ultra as U
    R.MODE = "round"
    mod = creatures.load(c)
    y0, _, size = camera(c)
    RS.setup(res, spp)
    bd = mod.build(pose="idle", hair_scale=hs)
    U.lights(bd.center, **R.light(mod))
    bpy.context.view_layer.update()
    cam = scene.camera(loc=(0, -10, 1), target=tuple(bd.center), lens=70)
    lit, out = y0, []
    for yaw, pitch in views:
        RM.turn_lights(yaw - lit)
        lit = yaw
        scene.set_camera(cam, tuple(bd.center), 12, yaw, pitch, ortho_scale=size * 1.12)
        p = os.path.join(TMP, f"{c}_t.png")
        scene.render_to(p)
        m = cv2.imread(p, cv2.IMREAD_UNCHANGED).astype(np.float32)
        a = m[..., 3:] / 255
        out.append((m[..., :3] * a + np.array([200, 219, 205]) * (1 - a)).astype(np.uint8))
    cv2.imwrite(os.path.join(TMP, c + "_turn.png"), np.hstack(out))


def sbs(c, p, out, res=1000):
    """Picture | model | half and half, all in the same frame."""
    R = cv2.cvtColor(cv2.imread(p, cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255
    R = cv2.resize(R, (res, res), interpolation=cv2.INTER_CUBIC if R.shape[0] < res else cv2.INTER_AREA).clip(0, 1)
    I, ia = aligned(c, res)
    I = to_srgb(np.clip(I, 0, 1))
    bg = np.array([0.80, 0.86, 0.80])
    pic = I * ia[..., None] + bg * (1 - ia[..., None])
    mod = R[..., :3] * R[..., 3:] + bg * (1 - R[..., 3:])
    im = (np.hstack([pic, mod]) * 255).astype(np.uint8)
    cv2.imwrite(out, cv2.cvtColor(im, cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    job, c = sys.argv[1], sys.argv[2]
    if job == "view":
        view(c)
    elif job == "grid":
        grid(c)
    elif job == "solve":
        solve(c)
    elif job == "tone":
        n = int(sys.argv[3]) if len(sys.argv) > 3 else 2
        hs = float(sys.argv[4]) if len(sys.argv) > 4 else 0.5
        p = os.path.join(TMP, c + "_fit.png")
        for i in range(n):
            shoot(c, p, res=420, spp=12, hs=hs, fit=True)
            score(c, p)
            tone(c, p)
    elif job == "final":
        final(c, *(int(v) for v in sys.argv[3:5]))
    elif job == "auto":
        auto(c, *(int(v) for v in sys.argv[3:4]))
    elif job == "blend":
        blend(c)
    elif job == "before":
        before_after(c)
    elif job == "compare":
        compare(c)
    elif job == "turn":
        turn(c)
    elif job == "shot":
        res, spp, hs = int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5])
        p = os.path.join(TMP, c + "_fit.png")
        t = time.time()
        shoot(c, p, res=res, spp=spp, hs=hs, fit=True)
        score(c, p)
        sbs(c, p, os.path.join(TMP, c + "_sbs.png"))
        print(round(time.time() - t), "s")
