"""Remove the grey-black outline of the clouds (plan E1). Needs only Pillow.

    python3 fix_cloud_rim.py                   # fix cloud_a / cloud_b in place
    python3 fix_cloud_rim.py --check           # only print the numbers
    python3 fix_cloud_rim.py x.webp --out DIR  # other files, written elsewhere

Pixels darker than THRESHOLD, grown by 1 px, get their colour again from the
good pixels around them, ring by ring. The alpha channel is never changed.
Running it again on a fixed file does nothing.
"""
import argparse
import os
import sys

from PIL import Image, ImageChops, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SCENERY = os.path.abspath(os.path.join(HERE, "..", "..", "app", "assets", "scenery"))
CLOUDS = [os.path.join(SCENERY, n + ".webp") for n in ("cloud_a", "cloud_b")]
THRESHOLD = 225                # plan says 205; at 205 the rim stays 20 below the body, the target is 15
MAX_GAP = 15                   # plan E1: body minus see-through rim
NEIGHBOURS = ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1))


def luminance(p):
    return 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]


def _pixels(im):
    b = im.tobytes()
    return [(b[i], b[i + 1], b[i + 2]) for i in range(0, len(b), len(im.mode))]


def measure(im):
    """Mean luminance of the cloud body and of its see-through rim."""
    im = im.convert("RGBA")
    lum = [luminance(p) for p in _pixels(im)]
    al = im.getchannel("A")
    a = al.tobytes()
    # the outermost ring: visible pixels that touch a fully transparent one
    near_clear = al.point(lambda v: 255 if v == 0 else 0).filter(ImageFilter.MaxFilter(3)).tobytes()

    def mean(keep):
        v = [lum[i] for i in range(len(a)) if keep(i)]
        return sum(v) / len(v) if v else float("nan")
    return dict(outer=mean(lambda i: a[i] > 0 and near_clear[i]),
                rim=mean(lambda i: 0 < a[i] < 128),
                body=mean(lambda i: a[i] >= 250),
                dark=sum(1 for i in range(len(a)) if a[i] > 0 and lum[i] < THRESHOLD))


def fix(im, threshold=THRESHOLD):
    """The same picture with the dark rim recoloured; alpha untouched."""
    im = im.convert("RGBA")
    w, h = im.size
    rgb = _pixels(im)
    mask = Image.new("L", im.size)
    mask.putdata([255 if luminance(p) < threshold else 0 for p in rgb])
    bad = mask.filter(ImageFilter.MaxFilter(3)).tobytes()
    known = [not v for v in bad]
    if not any(known):
        raise ValueError("no pixel is bright enough to fill from")

    def around(i):
        x, y = i % w, i // w
        for dx, dy in NEIGHBOURS:
            u, v = x + dx, y + dy
            if 0 <= u < w and 0 <= v < h:
                yield v * w + u

    front = [i for i in range(w * h) if not known[i] and any(known[j] for j in around(i))]
    while front:
        new = {}
        for i in front:                               # one ring at a time, from finished rings only
            src = [rgb[j] for j in around(i) if known[j]]
            new[i] = tuple(round(sum(p[c] for p in src) / len(src)) for c in range(3))
        for i, p in new.items():
            rgb[i], known[i] = p, True
        front = list({j for i in new for j in around(i) if not known[j]})
    out = Image.new("RGB", im.size)
    out.putdata(rgb)
    out.putalpha(im.getchannel("A"))
    return out


def report(label, m):
    print(f"  {label}: outer ring {m['outer']:6.1f}  alpha<128 {m['rim']:6.1f}  body {m['body']:6.1f}"
          f"  gap(body-rim) {m['body'] - m['rim']:6.1f}  dark pixels {m['dark']}")


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*")
    ap.add_argument("--out", help="write here instead of in place")
    ap.add_argument("--check", action="store_true", help="measure only")
    a = ap.parse_args(argv)
    failed = False
    for path in a.files or CLOUDS:
        im = Image.open(path).convert("RGBA")
        before = measure(im)
        print(os.path.basename(path))
        report("before", before)
        if a.check:
            continue
        if before["body"] - before["rim"] <= MAX_GAP:
            print("  already clean, not rewritten")
            continue
        dst = os.path.join(a.out, os.path.basename(path)) if a.out else path
        os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
        tmp = dst + ".part"
        fix(im).save(tmp, "WEBP", quality=94, method=6, alpha_quality=100, exact=True)
        saved = Image.open(tmp).convert("RGBA")
        same = ImageChops.difference(saved.getchannel("A"), im.getchannel("A")).getbbox() is None
        after = measure(saved)
        report("after ", after)
        print(f"  alpha unchanged: {same}")
        if not same or after["body"] - after["rim"] > MAX_GAP:
            os.remove(tmp)
            print("  FAILED (alpha changed or rim still darker than the body by more than MAX_GAP), file left alone")
            failed = True
            continue
        os.replace(tmp, dst)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
