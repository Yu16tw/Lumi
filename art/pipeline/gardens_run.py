"""Masks, shade and gardens of all buildings, one after the other; may be stopped and started again.

  LUMI_PY=... python gardens_run.py [--ids a b c] [--spp 48] [--raw DIR] [--push BRANCH]

Every building is one Blender run of `render_garden.py house`. The pictures are packed as webp into
`art/renders/gardens/<id>/`; a building with a `garden.json` there is done. Nothing in `app/` changes.
A file `stop` in the raw folder ends the run before the next building.
"""
import argparse
import os
import shutil
import subprocess
import sys
import time

from PIL import Image

import buildings_catalog as CAT

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "art", "renders", "gardens")


def pack(raw, out):
    os.makedirs(out, exist_ok=True)
    for f in sorted(os.listdir(raw)):
        if not f.endswith(".png"):
            continue
        im, to = Image.open(os.path.join(raw, f)).convert("RGBA"), os.path.join(out, f[:-4] + ".webp")
        if f.startswith("mask"):
            im.getchannel("A").save(to, lossless=True)
        elif f.startswith("shade"):
            im.getchannel("R").save(to, quality=90)
        else:
            im.save(to, quality=90, method=6)
    shutil.copy(os.path.join(raw, "garden.json"), out)               # last: marks the building as done


def push(done, branch):
    git = lambda *a: subprocess.run(["git", "-C", ROOT, *a])
    git("add", "art/renders/gardens")
    trailer = os.environ.get("LUMI_COMMIT_TRAILER", "")
    git("commit", "-q", "-m", f"Gardens and masks of {len(done)} buildings: {done[0]} to {done[-1]}" + ("\n\n" + trailer if trailer else ""),
        "--", "art/renders/gardens")
    for wait in (0, 5, 20, 60):
        time.sleep(wait)
        if git("push", "-q", "origin", f"HEAD:{branch}").returncode == 0:
            return
    print("push failed, the commit stays here", flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ids", nargs="*")
    ap.add_argument("--spp", type=int, default=48)
    ap.add_argument("--raw", required=True)
    ap.add_argument("--push")
    ap.add_argument("--every", type=int, default=5)
    a = ap.parse_args()
    ids, new, bad = a.ids or [e["id"] for e in CAT.entries()], [], []
    for k, b in enumerate(ids):
        if os.path.exists(os.path.join(a.raw, "stop")):
            break
        if os.path.exists(os.path.join(OUT, b, "garden.json")):
            continue
        raw, t = os.path.join(a.raw, b), time.time()
        os.makedirs(raw, exist_ok=True)
        with open(os.path.join(a.raw, b + ".log"), "w") as log:
            code = subprocess.run([os.environ.get("LUMI_PY", sys.executable), os.path.join(HERE, "render_garden.py"), "house", b,
                                   "--out", raw, "--spp", str(a.spp)], stdout=log, stderr=subprocess.STDOUT).returncode
        if code or not os.path.exists(os.path.join(raw, "garden.json")):
            bad.append(b)
            print(f"{time.strftime('%H:%M:%S')} {b} FAILED ({code})", flush=True)
            continue
        pack(raw, os.path.join(OUT, b))
        new.append(b)
        print(f"{time.strftime('%H:%M:%S')} {k + 1}/{len(ids)} {b} {time.time() - t:.0f}s", flush=True)
        if a.push and len(new) >= a.every:
            push(new, a.push)
            new = []
    if a.push and new:
        push(new, a.push)
    print("failed: " + (" ".join(bad) or "none"), flush=True)
    return bool(bad)


if __name__ == "__main__":
    sys.exit(main())
