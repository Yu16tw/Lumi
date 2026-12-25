#!/usr/bin/env python3
"""Makes every sound of LUMI from the scripts in this folder, then checks them.

    python art/audio/make_audio.py          # synthesise everything and check it
    python art/audio/make_audio.py --check  # only check what is there

Needs numpy, scipy (voices) and ffmpeg. Sound files are never committed: run
this on the machine that builds the app, then `sync_assets.py --audio`.
"""
import json
import os
import re
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "art", "pipeline"))
import import_bgm as BGM  # noqa: E402
sys.path.insert(0, HERE)
import compose_bgm  # noqa: E402
import compose_screens  # noqa: E402

APP = os.path.join(ROOT, "app")
AUDIO = os.path.join(APP, "assets", "audio")


def path_of(file):
    if file.startswith("android_raw/"):
        return os.path.join(APP, "android", "app", "src", "main", "res", "raw", os.path.basename(file))
    return os.path.join(APP, file)


def make():
    def run(script, *args):
        subprocess.run([sys.executable, os.path.join(HERE, script), *args], check=True)

    run("compose_bgm.py")        # fails by itself if a loop point is not clean
    run("compose_screens.py")
    run("compose_motifs.py")
    run("compose_ambience.py")
    run("compose_sfx.py")
    run("compose_ui_buttons.py")  # fails by itself if a click is harsh or uneven
    run("voices.py", os.path.join(AUDIO, "creatures"))


def check():
    """Every file of the manifest: there, right loudness or peak, clean ends and loop points."""
    files = json.load(open(os.path.join(HERE, "audio_manifest.json"), encoding="utf-8"))["files"]
    bad = []
    stems = {os.path.basename(f["file"]) for f in files if re.search(r"bgm_[a-z]+_(main|bed|pulse)\.ogg$", f["file"])}
    # the layers of the music are judged together (docs/music_box_score.md, section 5)
    for piece in compose_bgm.PIECES:
        report, ok = compose_bgm.check_piece(piece, os.path.join(AUDIO, "bgm"))
        if ok:
            all_ = report["all"]
            print(f"bgm_{piece:23} {all_['samples'] / BGM.SR:7.2f}s {all_['lufs']:6.1f} LUFS  peak {all_['true_peak']:5.1f}  loop OK")
        else:
            bad.append(f"bgm_{piece}: {report}")
    for piece in compose_screens.PIECES:
        stems.add(compose_screens.file_of(piece))
        report, ok = compose_screens.check_piece(piece, os.path.join(AUDIO, "bgm"))
        if ok:
            print(f"bgm_{piece:23} {report['samples'] / BGM.SR:7.2f}s {report['lufs']:6.1f} LUFS  peak {report['true_peak']:5.1f}  loop OK")
        else:
            bad.append(f"bgm_{piece}: {report}")
    for f in files:
        p, name = path_of(f["file"]), os.path.basename(f["file"])
        if name in stems:
            continue
        if not os.path.isfile(p):
            bad.append(f"{name}: missing")
            continue
        if f["loop"]:
            target = -18.0 if f["category"] == "bgm" else -24.0
            r = BGM.check(p, target)
            if not r["ok"] or abs(r["lufs"] - target) > 0.5:
                bad.append(f"{name}: {r}")
            print(f"{name:28} {r['seconds']:7.2f}s {r['lufs']:6.1f} LUFS  peak {r['true_peak']:5.1f}  seam {r['seam']}")
            continue
        x = _decode(p)
        peak = 20 * np.log10(np.abs(x).max() + 1e-12)
        edge = max(np.abs(x[:32]).max(), np.abs(x[-32:]).max())
        power = np.abs(np.fft.rfft(x[:, 0])) ** 2
        high = power[np.fft.rfftfreq(len(x), 1 / BGM.SR) > 8000].sum() / power.sum()
        seconds = len(x) / BGM.SR
        if f["category"] == "motif":
            # 2-4 seconds, its own level (Nimo is asleep and quieter)
            target = -13.0 if name == "motif_nimo.ogg" else -9.0
            peak += 20 * np.log10(np.sqrt(2))        # a mono file, upmixed by _decode, reads 3 dB low
            if not (abs(peak - target) <= 1.0 and edge < 0.05 and high < 0.05 and 2.0 <= seconds <= 4.0):
                bad.append(f"{name}: peak {peak:.1f} edge {edge:.3f} above 8 kHz {high:.3f} {seconds:.2f}s")
            continue
        # not clipped, not too quiet, no click at either end, nothing shrill, short
        if not (-12 <= peak <= -4 and edge < 0.05 and high < 0.05 and 0.08 <= seconds <= 2.6):
            bad.append(f"{name}: peak {peak:.1f} edge {edge:.3f} above 8 kHz {high:.3f} {seconds:.2f}s")
    print(f"{len(files) - len(bad)}/{len(files)} sounds pass")
    for b in bad:
        print("BAD", b)
    return not bad


def _decode(p):
    raw, _ = BGM.ffmpeg("-v", "error", "-i", p, "-ac", "2", "-ar", str(BGM.SR), "-f", "f32le", "-")
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


if __name__ == "__main__":
    if "--check" not in sys.argv:
        make()
    sys.exit(0 if check() else 1)
