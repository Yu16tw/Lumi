"""Post-process LUMI audio: trim, seamless loop, loudness, Vorbis .ogg, QC, manifest.

    python build_audio.py SRC_DIR OUT_DIR

Licensed source files stay outside the repo. A row whose source is not there
is listed as missing in the manifest; nothing is ever filled with silence.
Creative Claw results go to SRC_DIR/cc/<name>.(mp3|wav).
"""
import glob
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from scipy import signal

from spec import CC, ROWS, SW
from prompts import BGM, SFX
from recipes import make

SR = 44100
SRC, OUT = sys.argv[1], sys.argv[2]


def load(name, a=0.0, d=None, ch=2, af=None):
    path = name if os.path.isabs(name) else os.path.join(SRC, name)
    cmd = ["ffmpeg", "-v", "error", "-ss", str(a)] + (["-t", str(d)] if d else [])
    raw = subprocess.run(cmd + ["-i", path] + (["-af", af] if af else []) + ["-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"],
                         check=True, stdout=subprocess.PIPE).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, ch).astype(np.float64)


def filt(x, lo=None, hi=None, order=2):
    if lo:
        x = signal.sosfiltfilt(signal.butter(order, lo, "high", fs=SR, output="sos"), x, axis=0)
    if hi:
        x = signal.sosfiltfilt(signal.butter(order, hi, "low", fs=SR, output="sos"), x, axis=0)
    return x


def loop(x, fade=4.0):
    """Equal-power crossfade of the tail into the head: last sample runs on into the first."""
    n = int(fade * SR)
    t = np.linspace(0, np.pi / 2, n)[:, None]
    y = x[:-n].copy()
    y[:n] = x[:n] * np.sin(t) + x[-n:] * np.cos(t)
    return y


def trim(x, db=-48):
    env = np.abs(x).max(1)
    on = np.nonzero(env > env.max() * 10 ** (db / 20))[0]
    return x[max(on[0] - int(0.002 * SR), 0): on[-1] + int(0.01 * SR)]


def fades(x, a=0.002, b=0.03):
    x = x.copy()
    na, nb = max(int(a * SR), 1), max(int(b * SR), 1)
    x[:na] *= np.linspace(0, 1, na)[:, None]
    x[-nb:] *= (np.cos(np.linspace(0, np.pi, nb)) * 0.5 + 0.5)[:, None]
    return x


def stretch(x, k):
    return signal.resample(x, int(len(x) * k), axis=0)


def tail(x, sec=0.12, wet=0.18, seed=7):
    """A short soft room so very small sounds do not stop dead."""
    n = int(sec * SR)
    ir = np.random.default_rng(seed).normal(size=n) * np.exp(-np.linspace(0, 6, n))
    ir = filt(ir[:, None], 200, 3500)[:, 0]
    w = signal.fftconvolve(x[:, 0], ir / np.sqrt((ir ** 2).sum()))[:, None]
    y = np.zeros((len(x) + n, 1))
    y[:len(x)] = x
    return y + wet * np.pad(w, ((0, len(y) - len(w)), (0, 0)))


def rms(x):
    return x / np.sqrt((x ** 2).mean())


def swell(x, peak=0.4):
    n = len(x)
    p = int(n * peak)
    e = np.concatenate([np.sin(np.linspace(0, np.pi / 2, p)) ** 2, np.cos(np.linspace(0, np.pi / 2, n - p)) ** 2])
    return x * e[:, None]


page = lambda: trim(load("den_page.wav", ch=1))
D = "AudioPod denoise + "
MADE = {  # stem -> (builder, sources, processing note)
    "amb_sky_breeze": (lambda: loop(filt(load("wind.wav", 8, 64), 90, 5200)), "loop"),
    "amb_water_fountain": (lambda: loop(filt(load("fountain.wav", 2, 40), 120, 9000)), "loop"),
    "amb_garden_windchime": (lambda: loop(rms(filt(load("birds.wav", 10, 64), 1500, 7500)) * 0.35
                                          + rms(filt(load("wind.wav", 40, 64), 300, 6000))), "loop"),
    "amb_night_meadow": (lambda: loop(filt(load("twilight.wav", 36, 64), 180, 9000)), "loop"),
    "amb_cloud_mist": (lambda: loop(filt(load("wind.wav", 50, 60), 70, 650)), "loop"),
    "sfx_note_open_page": (lambda: filt(page(), 150, 5000), D),
    "sfx_ui_open_sheet": (lambda: filt(stretch(page(), 1.35), 120, 4500), D),
    "sfx_ui_close_sheet": (lambda: filt(page()[::-1], 120, 4000), D),
    "sfx_notice_skip": (lambda: tail(filt(page(), 200, 3000), 0.2, 0.3), D),
    "sfx_build_flip": (lambda: (lambda w, p: w + 0.35 * np.pad(p, ((int(.06 * SR), max(0, len(w) - len(p) - int(.06 * SR))), (0, 0)))[:len(w)])(
        swell(rms(filt(load("wind.wav", 20, 0.45, 1), 500, 5000)) * 0.25, 0.45), filt(page(), 300, 5000) / np.abs(page()).max()), D),
    "sfx_camera_focus": (lambda: swell(filt(load("wind.wav", 30, 1.0, 1), 250, 3500), 0.45), ""),
    "sfx_ui_tap": (lambda: tail(filt(load("sw_tap.wav", ch=1), None, 4000)), ""),
    "sfx_ui_toggle": (lambda: tail(filt(load("sw_toggle.wav", ch=1), None, 4200)), ""),
}
VA_LAYER = {"misty_happy", "misty_pickup", "misty_sleep", "sfx_zone_unlock"}
PARTIAL = {}  # stem -> what is still missing
CC_NOTE = "Creative Claw 單音/單一動作素材，後製排列音高與節奏 + "
if os.path.isdir(os.path.join(SRC, "cc")):
    garden, takes = make(load, filt)
    # 48 bars at 93 BPM, from the bar line at 4.03 s; the one-beat crossfade lands on the same chord
    MADE["bgm_day"] = (lambda: loop(load("cc/bgm_day.mp3", 4.03, 123.881 + 0.645), 0.645), "1-beat crossfade on the bar line (48 bars) + ")
    MADE["amb_garden_windchime"] = (lambda: loop(garden()), "loop")
    MADE |= {k: (f, CC_NOTE) for k, f in takes.items()}


def ebur(path):
    err = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
                         stderr=subprocess.PIPE, text=True).stderr
    s = err[err.rindex("Summary:"):]
    return float(re.search(r"I:\s+(-?[\d.]+)", s)[1]), float(re.search(r"Peak:\s+(-?[\d.]+)", s)[1])


def write(x, path, q):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", path],
                   input=x.astype(np.float32).tobytes(), check=True)


def bright(y):
    """Share of the energy above 5 kHz, in dB: high values would sound hissy or shrill."""
    p, f = np.abs(np.fft.rfft(y[:, 0])) ** 2, np.fft.rfftfreq(len(y), 1 / SR)
    return 10 * np.log10(p[f > 5000].sum() / p.sum() + 1e-12)


def build(spec):
    path, kind, lo, hi, tool, note = spec
    stem = os.path.basename(path)[:-4]
    loops = kind in ("bgm", "amb")
    gen = sorted(glob.glob(os.path.join(SRC, "cc", stem + ".*")))
    row = dict(file=path, category=path.split("/")[-2], duration_s=None, loop=loops, plugin=tool)
    if tool == CC and gen and stem not in MADE:
        x = trim(load(gen[0], ch=2 if loops else 1))
        x = loop(x, 4.0) if loops else x[: int(hi * SR)]
        proc = "loop" if loops else ""
    elif stem in MADE:
        fn, proc = MADE[stem]
        x = fn()
    else:
        return row | dict(status="missing", prompt_or_search=note)
    dst = os.path.join(OUT, path)
    if loops:
        target = -18.0 if kind == "bgm" else -24.0
        x = x / np.abs(x).max() * 0.5
        for _ in range(2):
            write(x, dst, 6)
            x = x * 10 ** ((target - ebur(dst)[0]) / 20)
        write(x, dst, 6)
    else:
        x = fades(trim(x))
        write(x / np.abs(x).max() * 10 ** (-7 / 20), dst, 6)
    y = load(os.path.abspath(dst), ch=2 if loops else 1)
    info = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_streams", "-of", "json", dst],
                                     stdout=subprocess.PIPE).stdout)["streams"][0]
    lufs, tp = ebur(dst)
    peak = 20 * np.log10(np.abs(y).max())
    dur = len(y) / SR
    ok = {"codec": info["codec_name"] == "vorbis", "rate": int(info["sample_rate"]) == SR,
          "channels": info["channels"] == (2 if loops else 1), "duration": lo - 0.005 <= dur <= hi + 0.05,
          "not_harsh": loops or bright(y) < -14,
          "not_silent": float(np.sqrt((y ** 2).mean())) > 10 ** (-50 / 20), "no_clipping": tp < -1.0}
    if loops:
        ok["loudness"] = abs(lufs - target) <= 0.5
        step = np.abs(np.diff(y, axis=0)).max(1)
        row["seam_step"] = round(float(np.abs(y[0] - y[-1]).max()), 5)
        ok["seam_step"] = row["seam_step"] <= np.percentile(step, 99.9)
        n = SR // 2  # level just before and after the loop point
        row["seam_db"] = round(float(20 * np.log10(np.sqrt((y[:n] ** 2).mean() / (y[-n:] ** 2).mean()))), 2)
        ok["seam_level"] = abs(row["seam_db"]) < 3
    else:
        ok["peak"] = peak <= -6.0
    lic = ("MIT（SoundWeaver 內建）" if tool == SW else "VidAssets 免費方案：可用於自己的專案，需標示「Music/SFX by VidAssets — https://vidassets.io」，不可單獨散布音檔"
           if tool != CC else "Creative Claw 生成，依帳號方案條款")
    if stem in VA_LAYER:
        lic += "；內含 VidAssets 風聲圖層，需標示「Music/SFX by VidAssets — https://vidassets.io」"
    if stem == "amb_garden_windchime":
        lic += "；風鈴層為 Creative Claw 生成"
    if tool == CC:
        note = (SFX | BGM)[stem][1]
    out = [row | dict(status="partial" if stem in PARTIAL else "ready", duration_s=round(dur, 3), sample_rate=SR,
                          channels=info["channels"], lufs=lufs if loops else None, peak_db=round(float(peak), 2),
                          source=note, post=proc.replace("loop", "4s crossfade loop + ") + "ffmpeg/numpy",
                          license=lic, qc_pass=bool(all(ok.values())), qc_fail=[k for k, v in ok.items() if not v])]
    if stem in PARTIAL:
        out[-1]["note"] = PARTIAL[stem]
    return out[0]


def main():
    with ThreadPoolExecutor(4) as pool:
        out = list(pool.map(build, ROWS))
    os.makedirs(OUT, exist_ok=True)
    n = {s: sum(r["status"] == s for r in out) for s in ("ready", "partial", "missing")}
    json.dump(dict(app="LUMI", version="1.3.0", total=len(out), **n, files=out),
              open(os.path.join(OUT, "audio_manifest.json"), "w"), ensure_ascii=False, indent=1)
    print(n)
    for r in out:
        if r["status"] != "missing":
            print(r["file"].split("/")[-1], r["duration_s"], r["lufs"], r["peak_db"], r.get("seam_db"), r["qc_pass"], r["qc_fail"])


main()
