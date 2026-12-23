#!/usr/bin/env python3
"""Puts your own free music into LUMI, ready to loop.

    python art/pipeline/import_bgm.py dawn=morning.mp3 dusk=sunset.wav night=stars.mp3
    python art/pipeline/import_bgm.py night=stars.mp3 --start 12 --length 95 --source "Pixabay, <title> by <artist>" --license "Pixabay Content License"
    python art/pipeline/import_bgm.py --check

Works on your own computer and needs only Python 3 with numpy, and ffmpeg.
For every piece it
  1. trims the silence at both ends (or takes --start / --length),
  2. looks for the place near the end that sounds most like the beginning,
  3. blends the end into the beginning with an equal-power crossfade, so it loops without a gap,
  4. brings it to -18 LUFS with a true peak below -1.5 dB,
  5. writes app/assets/audio/bgm/bgm_<time>.ogg (44.1 kHz stereo Vorbis),
  6. reads the result back and checks length, loudness, peak, silence and the seam,
  7. marks the piece as ready in app/assets/data/audio_manifest.json and notes source and licence.

The sound files stay on your computer: app/assets/audio/ is in .gitignore, and this
tool refuses to go on if it is not. Only the manifest and the credits go into git.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys

import numpy as np

SR = 44100
TIMES = {"dawn": "清晨", "day": "白天", "dusk": "黃昏", "night": "星空"}
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join("app", "assets", "audio", "bgm")
MANIFESTS = (os.path.join("app", "assets", "data", "audio_manifest.json"), os.path.join("art", "audio", "audio_manifest.json"))
CREDITS = os.path.join("art", "audio", "bgm_credits.json")


class Problem(Exception):
    pass


def ffmpeg(*args, data=None):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin" if data is None else "-y", *args], input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode:
        raise Problem("ffmpeg: " + r.stderr.decode("utf-8", "replace").strip().split("\n")[-1])
    return r.stdout, r.stderr.decode("utf-8", "replace")


def load(path):
    if not os.path.isfile(path):
        raise Problem(f"找不到檔案：{path}")
    raw, _ = ffmpeg("-v", "error", "-i", path, "-vn", "-ac", "2", "-ar", str(SR), "-f", "f32le", "-")
    x = np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)
    if len(x) < SR:
        raise Problem("這個檔案沒有聲音，或短於 1 秒")
    return x


RAW = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-"]


def loudness(x):
    """Integrated loudness (LUFS) and true peak (dBTP), measured by ffmpeg's EBU R128 meter."""
    _, log = ffmpeg(*RAW, "-af", "ebur128=peak=true:framelog=quiet", "-f", "null", "-", data=x.astype(np.float32).tobytes())
    tail = log[log.rindex("Summary:"):]
    return float(re.search(r"I:\s*(-?[\d.]+|-inf) LUFS", tail).group(1)), float(re.search(r"Peak:\s*(-?[\d.]+|-inf) dBFS", tail).group(1))


def trim(x, db=-50.0):
    env = np.abs(x).max(1)
    if env.max() < 1e-4:
        raise Problem("整個檔案都是靜音")
    on = np.flatnonzero(env > env.max() * 10 ** (db / 20))
    return x[max(0, on[0] - int(0.005 * SR)): on[-1] + int(0.05 * SR)]


def features(x, hop):
    """Coarse spectrum over time (24 log bands), what the ear would compare."""
    mono, win = x.mean(1), 4096
    n = max(1, (len(mono) - win) // hop)
    f = np.lib.stride_tricks.sliding_window_view(mono, win)[::hop][:n]
    s = np.abs(np.fft.rfft(f * np.hanning(win), axis=1))
    edges = np.unique(np.geomspace(2, s.shape[1] - 1, 25).astype(int))
    return np.log1p(np.stack([s[:, a:b].mean(1) for a, b in zip(edges[:-1], edges[1:])], 1) * 20)


def best_end(x, fade, search=0.30):
    """Start of the tail that sounds most like the head: there the two are blended."""
    hop = 1024
    k = max(4, int(fade * SR / hop))
    F = features(x, hop)
    if len(F) < 3 * k:
        return len(x) - int(fade * SR)
    head = F[:k] - F[:k].mean(0)
    lo, hi = max(k, int(len(F) * (1 - search))), len(F) - k
    best, at = -9.0, hi
    for i in range(lo, hi + 1):
        t = F[i:i + k] - F[i:i + k].mean(0)
        c = (head * t).sum() / (np.linalg.norm(head) * np.linalg.norm(t) + 1e-9)
        c -= 0.4 * abs(F[i:i + k].mean() - F[:k].mean())                  # similar loudness as well
        c += 0.03 * (i - lo) / max(1, hi - lo)                             # when in doubt keep more of the piece
        if c > best:
            best, at = c, i
    return min(at * hop, len(x) - int(fade * SR))


def loop(x, fade, end):
    """x[end:end+fade] melts into the head; the last sample then runs on into the first."""
    n = int(fade * SR)
    t = np.linspace(0, np.pi / 2, n)[:, None]
    y = x[:end].copy()
    y[:n] = x[:n] * np.sin(t) + x[end:end + n] * np.cos(t)
    return y


def level(x, target, peak):
    """Gain to the target, with a gentle limiter only if the peaks would stick out."""
    for _ in range(4):
        lufs, tp = loudness(x)
        if not np.isfinite(lufs):
            raise Problem("聲音太小，量不到響度")
        g = target - lufs
        x = x * 10 ** (g / 20)
        if tp + g > peak:
            ceil = 10 ** ((peak - 0.4) / 20)
            # three copies, so that the limiter also treats the seam like any other place
            raw, _ = ffmpeg(*RAW, "-af", f"alimiter=limit={ceil:.5f}:attack=6:release=120:level=false:latency=true", "-f", "f32le", "-", data=np.concatenate([x, x, x]).astype(np.float32).tobytes())
            y = np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)
            x = y[len(x):2 * len(x)]
        if abs(g) < 0.1:
            break
    return x


def seam(x):
    """Jump from the last to the first sample, compared with ordinary steps of the piece."""
    step = np.abs(np.diff(x[: 20 * SR], axis=0)).max(1)
    return float(np.abs(x[0] - x[-1]).max() / (np.percentile(step, 99.5) + 1e-9))


def check(path, target):
    x = load(path)
    lufs, tp = loudness(x)
    quiet = np.abs(x).max(1)
    block = quiet[: len(quiet) // SR * SR].reshape(-1, SR).max(1)
    r = dict(seconds=round(len(x) / SR, 2), lufs=round(lufs, 1), true_peak=round(tp, 1), seam=round(seam(x), 2), silent_seconds=int((block < 1e-3).sum()), mb=round(os.path.getsize(path) / 1e6, 2))
    r["ok"] = bool(abs(lufs - target) <= 1.0 and tp <= -0.8 and r["seam"] <= 3.0 and r["silent_seconds"] == 0 and r["seconds"] >= 20)
    return r


def ignored(root, path):
    try:
        return subprocess.run(["git", "check-ignore", "-q", path], cwd=root).returncode == 0
    except FileNotFoundError:
        return True


def update_json(path, change):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    change(data)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    os.replace(tmp, path)


def bring_in(root, time, src, a):
    x = trim(load(src))
    if a.start or a.length:
        x = x[int(a.start * SR): int((a.start + a.length) * SR) if a.length else None]
    fade = min(a.fade, len(x) / SR / 5)
    if len(x) < 20 * SR:
        raise Problem("裁切後不到 20 秒，太短，循環會很明顯")
    if a.max and len(x) > a.max * SR:
        x = x[: int(a.max * SR)]
    y = level(loop(x, fade, best_end(x, fade)), a.lufs, a.peak)
    rel = os.path.join(OUT, f"bgm_{time}.ogg")
    out = os.path.join(root, rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if not ignored(root, rel):
        raise Problem(f"{rel} 沒有被 .gitignore 排除，為了不把音檔推上倉庫，先停在這裡")
    tmp = out[:-4] + ".part.ogg"
    ffmpeg("-v", "error", *RAW, "-c:a", "libvorbis", "-q:a", str(a.quality), "-ar", str(SR), "-map_metadata", "-1", "-y", tmp, data=y.astype(np.float32).tobytes())
    r = check(tmp, a.lufs)
    if not r["ok"] and not a.force:
        os.remove(tmp)
        raise Problem(f"成品沒有通過檢查：{r}（確定要用就加 --force）")
    os.replace(tmp, out)

    def ready(m):
        # your own piece replaces the synthesised layers of that time of day: the app
        # plays bgm_<time>.ogg when it is there, so it only has to be listed
        name = f"assets/audio/bgm/bgm_{time}.ogg"
        mine = [f for f in m["files"] if f["file"] == name]
        if not mine:
            art = "total" in m
            mine = [dict(file=name, category="bgm", loop=True, **(dict(plugin="art/pipeline/import_bgm.py", status="ready") if art else dict(ready=True)))]
            m["files"].insert(0, mine[0])
        for f in mine:
            if "status" in f:
                f.update(status="ready", source=a.source or "（請補上曲名與作者）", license=a.license or "（請補上授權）")
                m.update(total=len(m["files"]), ready=sum(x["status"] == "ready" for x in m["files"]))
            else:
                f["ready"] = True
    for m in MANIFESTS:
        if os.path.exists(os.path.join(root, m)):
            update_json(os.path.join(root, m), ready)
    cp = os.path.join(root, CREDITS)
    if not os.path.exists(cp):
        os.makedirs(os.path.dirname(cp), exist_ok=True)
        with open(cp, "w") as f:
            f.write("{}")
    update_json(cp, lambda c: c.update({f"bgm_{time}": dict(source=a.source or "（請補上曲名與作者）", license=a.license or "（請補上授權）", seconds=r["seconds"], lufs=r["lufs"])}))
    return r


def main():
    ap = argparse.ArgumentParser(description="把自己的免費純音樂放進 LUMI，自動裁切、-18 LUFS、無縫循環、轉成 .ogg")
    ap.add_argument("pieces", nargs="*", metavar="時段=檔案", help="時段：" + "、".join(f"{k}（{v}）" for k, v in TIMES.items()))
    ap.add_argument("--start", type=float, default=0, help="從第幾秒開始")
    ap.add_argument("--length", type=float, default=0, help="取多少秒")
    ap.add_argument("--max", type=float, default=150, help="最長幾秒（預設 150，讓 APK 不會太大；0 = 不限制）")
    ap.add_argument("--fade", type=float, default=4.0, help="首尾交疊幾秒（預設 4）")
    ap.add_argument("--lufs", type=float, default=-18.0)
    ap.add_argument("--peak", type=float, default=-1.5)
    ap.add_argument("--quality", type=float, default=5, help="Vorbis 品質 0-10（預設 5，約 160 kbps）")
    ap.add_argument("--source", default="", help="曲名、作者、網址")
    ap.add_argument("--license", default="", help="授權名稱")
    ap.add_argument("--force", action="store_true", help="檢查沒過也照樣放進去")
    ap.add_argument("--check", action="store_true", help="只檢查已經放進去的音樂")
    ap.add_argument("--root", default=ROOT, help=argparse.SUPPRESS)
    a = ap.parse_args()
    if not shutil.which("ffmpeg"):
        sys.exit("需要 ffmpeg：Windows 用 winget install ffmpeg，macOS 用 brew install ffmpeg，Linux 用 apt install ffmpeg")
    bad = 0
    if a.check:
        for t in TIMES:
            p = os.path.join(a.root, OUT, f"bgm_{t}.ogg")
            if os.path.exists(p):
                r = check(p, a.lufs)
                bad += not r["ok"]
                print(("OK  " if r["ok"] else "BAD ") + t, r)
            else:
                print("--  " + t + "（還沒有）")
        sys.exit(1 if bad else 0)
    if not a.pieces:
        ap.error("請給至少一首，例如 night=stars.mp3")
    for q in a.pieces:
        t, _, src = q.partition("=")
        if t not in TIMES or not src:
            ap.error(f"看不懂「{q}」，格式是 時段=檔案，時段可以是 {'、'.join(TIMES)}")
        try:
            r = bring_in(a.root, t, src, a)
            print(f"OK  {TIMES[t]} bgm_{t}.ogg  {r}")
        except Problem as e:
            bad += 1
            print(f"BAD {TIMES[t]}：{e}", file=sys.stderr)
    if not bad:
        print("完成。接著執行 python3 art/pipeline/sync_assets.py，再重新打包 App 就聽得到了。")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
