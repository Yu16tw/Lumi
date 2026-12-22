"""Writes the similarity table of the ten friends into docs/QC.md.

    python fit_table.py            measures <lumi_raw>/fit/<id>_final.png (else _fit.png)

Outline overlap (IoU) compares everything the owner's picture shows of the friend,
props included; what the picture crops or something else covers is left out, because
nobody can tell what is there. Colour is the mean CIE Lab distance (delta E 76) of
all pixels both show, after a light blur of 2 px that evens out single hairs.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import cv2  # noqa: E402
import numpy as np  # noqa: E402

import fit_ref as F  # noqa: E402
from friend_sheet import NAMES  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def measure(c):
    for kind in ("final", "fit"):
        p = os.path.join(F.TMP, f"{c}_{kind}.png")
        if os.path.exists(p):
            break
    R, ra = F.load_render(p)
    if max(R.shape[:2]) > 640:                         # one size for all, so that the numbers can be compared
        R, ra = (cv2.resize(q, (640, 640), interpolation=cv2.INTER_AREA) for q in (R * ra[..., None], ra))
        R = R / np.maximum(ra[..., None], 1e-4)
    z = F.ZOOM if kind == "final" else 1.0               # the sheets are framed a little wider
    I, ia = F.aligned(c, 640, z)
    shown, seen = F.whole(c, 640, z)
    m, q = (ra > 0.5) & seen, (shown > 0.5) & seen
    both = (ra > 0.5) & (ia > 0.5)
    lab = [cv2.cvtColor(cv2.GaussianBlur(F.to_srgb(np.clip(v, 0, 1)).astype(np.float32), (0, 0), 2), cv2.COLOR_RGB2LAB) for v in (R, I)]
    de = np.linalg.norm(lab[0] - lab[1], axis=-1)[both]
    return dict(kind=kind, iou=round(float((m & q).sum() / (m | q).sum()), 3), lab=round(float(de.mean()), 1), lab90=round(float(np.percentile(de, 90)), 1))


def main():
    rows = {c: measure(c) for c in NAMES}
    t = "| 角色 | 輪廓重疊 IoU | 平均 Lab 色差 | 90% 像素在此以內 |\n|---|---|---|---|\n"
    t += "".join(f"| {NAMES[c]} | {r['iou']:.3f} | {r['lab']} | {r['lab90']} |\n" for c, r in rows.items())
    v = list(rows.values())
    t += f"| **平均** | **{np.mean([r['iou'] for r in v]):.3f}** | **{np.mean([r['lab'] for r in v]):.1f}** | |\n"
    p = os.path.join(ROOT, "docs", "QC.md")
    s = open(p).read()
    s = re.sub(r"<!-- fit-table -->\n(\n?\| 角色 \|.*?\n\n)?", lambda m: "<!-- fit-table -->\n\n" + t + "\n", s, count=1, flags=re.S)
    open(p, "w").write(s)
    json.dump(rows, open(os.path.join(ROOT, "art", "renders", "friends10", "fit_scores.json"), "w"), indent=1)
    print(t, {r["kind"] for r in v}, "min IoU", min(r["iou"] for r in v))


if __name__ == "__main__":
    main()
