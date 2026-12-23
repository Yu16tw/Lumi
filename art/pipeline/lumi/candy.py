"""Plush look of the friends ("same gift box" as the buildings), docs/plan_art_unification_dreamy.md section 2.

Off unless LUMI_CANDY names a strength (light, mid, strong); with it off, nothing in the
pipeline changes. The skeleton, the shapes, the poses and the ornaments are never touched.

The brown shadows of the old look are part of the reference picture that lumi/refit.py puts
on every hair, so the colour is changed where that picture is loaded:
    picture()   whole pictures: photo strands smoothed away, tones lifted, shadows mauve
    colour()    single colours: the coat the picture does not show, beaks, claws, feathers
The other functions scale the grooming, the fur material, the eyes and the studio.
"""
import os

import cv2
import numpy as np

LEVELS = dict(
    # floor: added to the darkest tone of the coat (FLOOR)
    #            length  photo strands  tips gather  thin  wander  jitter  frizz  length_var  locks  spread  root     tip      flyaways
    light=dict(floor=-0.10, length=0.92, keep=0.65, gather=0.70, thin=0.40, wander=0.60, jitter=0.45, frizz=0.045, length_var=0.28, locks=0.80, spread=1.20, root=1.25, tip=0.0006, fly=0.3),
    mid=dict(floor=0.0, length=0.72, keep=0.22, gather=0.55, thin=0.25, wander=0.40, jitter=0.25, frizz=0.020, length_var=0.15, locks=0.60, spread=1.50, root=1.53, tip=0.0009, fly=0.0),
    strong=dict(floor=0.08, length=0.52, keep=0.04, gather=0.42, thin=0.15, wander=0.25, jitter=0.12, frizz=0.010, length_var=0.10, locks=0.45, spread=1.75, root=1.80, tip=0.0012, fly=0.0),
)
LEVEL = os.environ.get("LUMI_CANDY", "")
if LEVEL and LEVEL not in LEVELS:
    raise SystemExit(f"LUMI_CANDY={LEVEL}: use one of {', '.join(LEVELS)}")

# darkest tone (OKLab L) of a coat; panda patches and the starry hat may stay deeper
FLOOR = dict(puffy=0.46, noah=0.52)
# materials without fur that belong to the animal itself: soft clay in the colours of the coat
CLAY = dict(lumia=("LumBeak", "LumClaw", "LumHand", "LumFeather", "LumArmSkin"),
            vera=("VerBeak", "VerClaw", "VerFeather"), puffy=("PufPad",))
# parts of the picture that are the animal, not an ornament
BODY = ("beak", "muzzle", "crest", "hand", "foot", "paw", "ear", "tail", "nose", "lid")
HALF = ((-0.26, -0.18, 0.15, 0.9), (0.32, -0.52, 0.08, 1.0))             # under a half-closed lid
HIGHLIGHTS = ((-0.30, 0.36, 0.25, 1.10), (0.34, -0.36, 0.11, 1.0))      # one big light upper left, a small one lower right

CALM = 0.45                          # contrast that is left in the feather and patch pattern the picture does not show
HUE = 0.75                           # share of the picture's coat hue in the coat it does not show
FAR = (-0.045, -0.006, -0.003)        # OKLab shift of the coat seen only from other sides: the even light turns it salmon and flat
PLUME = (-0.050, -0.022, 0.002)       # same for feather blades
VIVID = dict(fiona=dict(limit=0.17, tint=0.45))      # coats whose colour is who they are: orange stays orange
TOP, GAMMA, CHROMA, LIMIT, TINT = 0.955, 0.90, 1.30, 0.115, 0.038
_M1 = np.array([[.4122214708, .5363325363, .0514459929], [.2119034982, .6806995451, .1073969566], [.0883024619, .2817188376, .6299787005]])
_M2 = np.array([[.2104542553, .793617785, -.0040720468], [1.9779984951, -2.428592205, .4505937099], [.0259040371, .7827717662, -.808675766]])
_I1, _I2 = np.linalg.inv(_M1), np.linalg.inv(_M2)


def on():
    return LEVELS.get(LEVEL)


# ---------------------------------------------------------------- colour
def lab(rgb):
    return np.cbrt(np.maximum(rgb, 0) @ _M1.T) @ _M2.T


def unlab(o):
    return np.clip(((o @ _I2.T) ** 3) @ _I1.T, 0, 1)


def _guided(guide, p, m, r, eps):
    """Edge-keeping blur of p inside the mask m."""
    b = lambda x: cv2.blur(x, (2 * r + 1, 2 * r + 1))
    n = b(m) + 1e-6
    mg, mp = b(guide * m) / n, b(p * m) / n
    a = (b(guide * p * m) / n - mg * mp) / (b(guide * guide * m) / n - mg * mg + eps)
    return (b(a * m) * guide + b((mp - a * mg) * m)) / n


class Tone:
    """Tone curve of one friend: measured once on its coat, used for everything that belongs to it."""

    def __init__(self, fid, coat, alpha):
        L = lab(coat[alpha > 0.5].astype(np.float64))[:, 0]
        self.lo, self.hi = np.percentile(L, 2), np.percentile(L, 98)
        self.hue, self.vivid = np.zeros(2), VIVID.get(fid, {})
        self.floor = FLOOR.get(fid, 0.56) + (on() or {}).get("floor", 0.0)

    def curve(self, o):
        t = np.clip((o[..., 0] - self.lo) / (self.hi - self.lo), 0, 1)
        a, b = o[..., 1] * CHROMA, o[..., 2] * CHROMA
        c = np.hypot(a, b)
        limit = self.vivid.get("limit", LIMIT)
        k = limit * np.tanh(c / limit) / np.maximum(c, 1e-6)
        s = (1 - t) ** 1.6 * TINT / 0.05 * self.vivid.get("tint", 1.0)      # shadows drift to mauve and dusty rose
        return np.stack([self.floor + (TOP - self.floor) * t ** GAMMA, a * k * (1 - 0.35 * s) + 0.030 * s, b * k * (1 - 0.75 * s) - 0.012 * s], -1)

    def colour(self, rgb):
        """Linear colours without neighbours (N,3)."""
        return unlab(self.curve(lab(np.asarray(rgb, float))))

    def pattern(self, rgb):
        """Colours of the unseen coat: same pattern, softer marks, the hue of the coat in the picture."""
        c = self.colour(rgb)
        return self.near(c.mean(0)) + (c - c.mean(0)) * CALM

    def near(self, c):
        """One linear colour, most of its hue taken from the coat in the picture."""
        o = lab(np.asarray(c, float)[None])
        o[0, 1:] += (self.hue - o[0, 1:]) * HUE
        return unlab(o)[0]

    def picture(self, rgb, alpha):
        """Linear picture (H,W,3): strands of the photo smoothed away, then the curve."""
        o, m = lab(rgb.astype(np.float64)), (alpha > 0.02).astype(np.float64)
        s, r = np.empty_like(o), max(2, rgb.shape[0] // 90)
        for i in range(3):
            base = _guided(o[..., 0], o[..., i], m, r, 0.004)
            s[..., i] = base + on()["keep"] * (o[..., i] - base)
        return unlab(self.curve(s))


def cloth(fit, rgb, d=(0.02, -0.032, 0.055)):
    """Dyed cloth in the even light: the patches closer together, as dusty as the cloth in the picture. d: OKLab step."""
    if not on() or not fit or fit.mode == "hero":
        return rgb
    o = lab(np.asarray(rgb, float))
    m = o.mean(0)
    return unlab(m + (o - m) * 0.6 + np.array(d))


def far(rgb, d=FAR):
    return unlab(lab(np.asarray(rgb, float)) + np.array(d))


def ornament(rgb):
    """Metal, petals and glass keep their depth; only the blackest tones are lifted."""
    o = lab(rgb.astype(np.float64))
    o[..., 0] = 0.30 + 0.68 * o[..., 0]
    o[..., 1:] *= 1.15
    return unlab(o)


def eye(rgb, y):
    """Iris of the picture, plum instead of black, with a lit crescent below. y: -1 top .. 1 bottom."""
    o = lab(rgb.astype(np.float64))
    dark = np.clip(1 - o[..., 0] / 0.45, 0, 1)
    glow = np.clip((y - 0.15) / 0.55, 0, 1) * np.clip(np.hypot(o[..., 1], o[..., 2]) / 0.06, 0, 1)
    o[..., 0] = 0.16 + 0.86 * o[..., 0] + 0.10 * glow
    o[..., 1] = o[..., 1] * 1.15 + 0.020 * dark
    o[..., 2] = o[..., 2] * 1.15 - 0.016 * dark
    return unlab(o)


def is_body(key):
    return key.startswith(BODY)


def under_lids(fit, img):
    """The painted-out eyes of a panda were filled with the light coat: fill them from the dark patch
    right around each eye, so that a closed lid is a part of the patch."""
    raw = fit.raw if fit.raw.shape == img.shape else cv2.resize(fit.raw, img.shape[1::-1], interpolation=cv2.INTER_AREA)
    sy, sx = img.shape[0] / fit.a.shape[0], img.shape[1] / fit.a.shape[1]
    Y, X = np.mgrid[:img.shape[0], :img.shape[1]].astype(np.float32)
    for ex, ey, rx, ry, _ in fit.dd.get("eyes", ()):
        rho = np.hypot((X / sx - ex) / rx, (Y / sy - ey) / ry)
        ring = ((rho > 1.20) & (rho < 1.42)).astype(np.float32)
        ring *= raw.mean(-1) <= np.median(raw.mean(-1)[ring > 0]) * 1.6            # the patch, not the coat beside it
        s = 0.6 * rx * sx
        fill = cv2.GaussianBlur(raw * ring[..., None], (0, 0), s) / (cv2.GaussianBlur(ring, (0, 0), s)[..., None] + 1e-6)
        k = np.clip((1.32 - rho) / 0.12, 0, 1)[..., None]
        new = raw * (1 - k) + fill * k
        w = np.clip((1.75 - rho) / 0.12, 0, 1)[..., None]
        img[:] = img * (1 - w) + new * w


def load(fit):
    """Regrades the pictures of a Refit right after they were read."""
    h, w = fit.a.shape
    size = lambda im, like: im if im.shape[:2] == like.shape[:2] else cv2.resize(im, like.shape[1::-1], interpolation=cv2.INTER_LINEAR)
    same = fit.pic is fit.img
    if fit.id in PATCHED:
        for im in (fit.img,) if same else (fit.img, fit.pic):
            under_lids(fit, im)
    fit.tone = Tone(fit.id, fit.img, size(fit.a, fit.img))
    fit.img = fit.tone.picture(fit.img, np.ones(fit.img.shape[:2])).astype(np.float32)
    fit.pic = fit.img if same else fit.tone.picture(fit.pic, np.ones(fit.pic.shape[:2])).astype(np.float32)
    # the picture itself: animal, ornaments and eyes each in their own way
    raw = fit.raw
    out = fit.tone.picture(raw, size(fit.a, raw))
    sy, sx = raw.shape[0] / h, raw.shape[1] / w
    orn = np.zeros((h, w), np.float32)
    for k in [k for k in fit.d if k.startswith("rel_") and not k.endswith("_at")]:
        if is_body(k[4:]) or k.startswith("rel_eye"):
            continue
        x, y = (int(v) for v in fit.d[k + "_at"])
        al = cv2.imdecode(fit.d[k], 0).astype(np.float32) / 255
        x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + al.shape[1], w), min(y + al.shape[0], h)
        orn[y0:y1, x0:x1] = np.maximum(orn[y0:y1, x0:x1], al[y0 - y:y1 - y, x0 - x:x1 - x])
    q = 0.7 * size(orn, raw)[..., None]
    out = out * (1 - q) + ornament(raw) * q
    Y, X = np.mgrid[:raw.shape[0], :raw.shape[1]].astype(np.float32)
    for ex, ey, rx, ry, an in () if fit.id in ASLEEP else fit.dd.get("eyes", ()):
        dx, dy = X / sx - ex, Y / sy - ey
        u, v = (dx * np.cos(an) + dy * np.sin(an)) / rx, (-dx * np.sin(an) + dy * np.cos(an)) / ry
        k = np.clip((1.10 - np.hypot(u, v)) / 0.14, 0, 1)[..., None]
        if k.any():
            out = out * (1 - k) + eye(raw, v) * k
    seen = (size(fit.a, raw) > 0.9) & (q[..., 0] < 0.05)
    fit.tone.hue = np.median(lab(out[seen]), 0)[1:]
    fit.raw = out.astype(np.float32)
    for k in [k for k in fit.dd if k.startswith("relc_")]:
        c = fit.lut[cv2.imdecode(fit.dd[k], 1)[..., ::-1]]
        name = k[5:]
        yy = np.linspace(-1, 1, c.shape[0])[:, None] * np.ones((1, c.shape[1]))
        g = eye(c, yy) if name.startswith("eye") else fit.tone.picture(c, np.ones(c.shape[:2])) if is_body(name) else 0.7 * ornament(c) + 0.3 * fit.tone.picture(c, np.ones(c.shape[:2]))
        s = np.where(g <= 0.0031308, g * 12.92, 1.055 * np.maximum(g, 1e-9) ** (1 / 2.4) - 0.055)
        fit.dd[k] = cv2.imencode(".png", (np.clip(s, 0, 1)[..., ::-1] * 255 + 0.5).astype(np.uint8))[1]
    fit.gain = np.ones_like(fit.gain) * np.array(BALANCES.get(fit.id, BALANCE), np.float32)                               # it matched the photo under the old studio; the new light does its own shading


def shut_eyes(fit):
    """A pose with closed eyes: the coat grows over the place where the picture shows open ones."""
    if fit.bare is None or fit.id in ASLEEP:
        return
    Y, X = np.mgrid[:fit.bare.shape[0], :fit.bare.shape[1]].astype(np.float32)
    sy, sx = fit.bare.shape[0] / fit.a.shape[0], fit.bare.shape[1] / fit.a.shape[1]
    for ex, ey, rx, ry, _ in fit.dd.get("eyes", ()):
        fit.bare[np.hypot((X / sx - ex) / rx, (Y / sy - ey) / ry) < 1.45] = 0


# ---------------------------------------------------------------- grooming, materials, studio
def tufts(kw):
    """Arguments of ultra.tufts: fewer, wider, shorter locks with round ends."""
    c = on()
    kw["count"] = max(1, int(kw["count"] * c["locks"]))
    kw["strands"] = int(round(kw["strands"] * c["spread"] ** 2 * 0.55))
    kw["length"] *= c["length"]
    kw["spread"] *= c["spread"]
    kw["radius"] *= c["root"]
    kw["tip_gather"] = min(kw["tip_gather"], c["gather"])
    kw["thin"] = min(kw["thin"], c["thin"])
    kw["wander"] *= c["wander"]
    kw["jitter"] *= c["jitter"]
    kw["curl"] *= 0.5
    return kw


def groom(g):
    """Copy of a fur.Groom for the undercoat."""
    from dataclasses import replace
    c = on()
    return replace(g, length=g.length * c["length"], length_var=min(g.length_var, c["length_var"]), frizz=min(g.frizz, c["frizz"]),
                   radius_root=g.radius_root * c["root"], radius_tip=max(g.radius_tip, c["tip"]), curl_amp=g.curl_amp * 0.3)


FUR = dict(sheen=0.85, roughness=0.55, radial=0.95, ambient=0.46, coat=0.0)
STRAND = (0.98, 1.02)
GLOW = 0.60                          # night layer: on the paler coat the old strength burns out
BALANCE = (0.79, 0.945, 1.03)      # the plush material under this light turns pastels salmon; measured on lumia, taken out of the picture
BALANCES = dict(fiona=(0.90, 0.945, 0.90), nimo=(0.88, 0.955, 0.92), chichiro=(0.79, 0.965, 0.95))    # less blue and pink, or they lose their own colour
PATCHED = ("puffy",)                  # dark patches around the eyes
ASLEEP = ("nimo",)                    # the picture itself shows closed eyes: they stay as they are
LIGHT = dict(key=330, fill=300, world=1.15, key_col="#FFF0DC", fill_col="#DDD0F6", sky="#EFE6FA", ground="#F6E0EC", rim_l="#FFE6EE", rim_r="#F3E4FF", top_col="#FFF0F0")


def down(rg, name, blades, colours, own=False):
    """Feather blades seen from behind: short plush along each blade instead of a bare flat leaf.
    colours(t, blade number) -> root, tip colours (N,3). own: blades next to parts of another
    colour (the tail above the orange feet) keep these colours instead of continuing the neighbours."""
    import bpy
    from scipy.spatial import cKDTree
    from . import geo
    vs, fs, tt, ax, no = [], [], [], [], []
    for i, b in enumerate(blades):
        n = len(b.data.vertices)
        co, t = np.empty(n * 3), np.empty(n, np.float32)
        b.data.vertices.foreach_get("co", co)
        b.data.attributes["wt"].data.foreach_get("value", t)
        co, base = co.reshape(-1, 3), sum(map(len, vs))
        quads = [tuple(base + v for v in f.vertices) for f in b.data.polygons]
        nz = np.mean([f.normal[:] for f in b.data.polygons], 0)
        fs += quads if nz @ (co.mean(0)) > 0 else [q[::-1] for q in quads]      # plush on the outer side
        d = co[-1] - co[0]
        vs.append(co)
        tt.append(t)
        ax.append(np.tile(d / np.linalg.norm(d), (n, 1)))
        no.append(np.full(n, i))
    co, tt, ax, no = np.concatenate(vs), np.concatenate(tt), np.concatenate(ax), np.concatenate(no)
    me = bpy.data.meshes.new(name + "Blades")
    me.from_pydata(co.tolist(), [], fs)
    ob = bpy.data.objects.new(name + "Blades", me)
    geo.link(ob)
    tree = cKDTree(co)
    axis = co[no.searchsorted(no)]                                      # root of the blade of every vertex

    def comb(p, n):
        i = tree.query(p)[1]
        side = p - axis[i]
        side -= ax[i] * (side * ax[i]).sum(1, keepdims=True)           # barbs lean away from the shaft
        return ax[i] + side * 9.0

    def col(p, n, rng):
        i = tree.query(p)[1]
        r, t = colours(tt[i], no[i])
        return tuple(np.clip(far(finish.tone.pattern(q)) * np.array(BALANCE), 0.004, 0.97) for q in (r, t)) if own else (r, t)
    out = rg.coat(ob, name, col, comb, 0.060, under=1500 * len(blades), locks=14 * len(blades), strands=30, spread=0.014, lift=0.22)
    for o in out:
        o["own_colour"] = own
    bpy.data.objects.remove(ob)
    return out


def finish(fid):
    """Clay parts: colours through the friend's curve, matt and soft."""
    import bpy
    tone = finish.tone
    if tone is None:
        return
    for m in bpy.data.materials:
        if not m.use_nodes or not m.name.startswith(CLAY.get(fid, ("\0",))) or m.get("candy"):
            continue
        m["candy"] = True
        mixes = [i for n in m.node_tree.nodes if n.type == "MIX" and n.data_type == "RGBA" and n.blend_type == "MIX" for i in n.inputs if i.type == "RGBA" and not i.links]
        mean = np.mean([tone.colour(np.array(i.default_value[:3])[None])[0] for i in mixes], 0) if len(mixes) > 2 else None

        def put(sock):
            v = sock.default_value
            c = tone.colour(np.array(v[:3])[None])[0]
            v[:3] = c if mean is None else np.clip(far(tone.near(mean) + (c - mean) * CALM, PLUME), 0, 1)
        for i in mixes:
            put(i)
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                if not n.inputs["Base Color"].links:
                    put(n.inputs["Base Color"])
                if not n.inputs["Roughness"].links:
                    n.inputs["Roughness"].default_value = max(0.55, n.inputs["Roughness"].default_value)
                if mean is not None:                                   # feathers: felt, not plastic
                    n.inputs["Roughness"].default_value = 0.85 if not n.inputs["Roughness"].links else n.inputs["Roughness"].default_value
                    n.inputs["Specular IOR Level"].default_value = 0.15
                    n.inputs["Sheen Weight"].default_value = 0.5
                n.inputs["Coat Weight"].default_value = 0.0
                n.inputs["Subsurface Weight"].default_value = max(0.35, n.inputs["Subsurface Weight"].default_value)


finish.tone = None
