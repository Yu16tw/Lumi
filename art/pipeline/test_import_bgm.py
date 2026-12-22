"""python art/pipeline/test_import_bgm.py   (needs numpy and ffmpeg; about ten seconds)

Runs import_bgm.py on synthetic music in a throw-away project and checks the result."""
import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

import import_bgm as B

HERE = os.path.dirname(os.path.abspath(__file__))


def tune(path, seconds, gain, rng, pad=2.0):
    """Chords with a soft beat, silence at both ends, louder in the middle."""
    n = int(seconds * B.SR)
    t = np.arange(n) / B.SR
    x = np.zeros(n)
    for i, root in enumerate((220, 174.61, 261.63, 196) * 40):
        a, b = int(i * 2 * B.SR), int((i + 1) * 2 * B.SR)
        if a >= n:
            break
        s = t[a:b] - t[a]
        for h in (1, 1.25, 1.5, 2):
            x[a:b] += np.sin(2 * np.pi * root * h * s) * np.exp(-0.8 * s) * np.minimum(1, s / 0.02) / 4
    x = (x + 0.01 * rng.standard_normal(n)) * (0.6 + 0.4 * np.sin(np.pi * t / seconds))
    x = np.concatenate([np.zeros(int(pad * B.SR)), x, np.zeros(int(pad * B.SR))])
    pcm = np.clip(np.stack([x, np.roll(x, 200)], 1) * gain, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(B.SR)
        w.writeframes((pcm * 32767).astype("<i2").tobytes())


def run(root, *args):
    r = subprocess.run([sys.executable, os.path.join(HERE, "import_bgm.py"), "--root", root, *args], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


with tempfile.TemporaryDirectory() as root:
    rng = np.random.default_rng(1)
    subprocess.run(["git", "init", "-q", root], check=True)
    os.makedirs(os.path.join(root, "app/assets/data"))
    m = {"files": [{"file": f"assets/audio/bgm/bgm_{t}.ogg", "ready": t == "day"} for t in B.TIMES]}
    json.dump(m, open(os.path.join(root, B.MANIFESTS[0]), "w"))
    quiet, loud, short, silent = (os.path.join(root, f) for f in ("quiet.wav", "loud.wav", "short.wav", "silent.wav"))
    tune(quiet, 48, 0.05, rng)
    tune(loud, 60, 3.0, rng)                       # clipped on purpose
    tune(short, 8, 0.5, rng)
    tune(silent, 30, 0.0, rng)

    code, log = run(root, f"dawn={quiet}")
    assert code == 1 and ".gitignore" in log, log                       # refuses to risk a commit of music
    assert not json.load(open(os.path.join(root, B.MANIFESTS[0])))["files"][0]["ready"]
    open(os.path.join(root, ".gitignore"), "w").write("/app/assets/audio/\n")

    code, log = run(root, f"dawn={quiet}", f"night={loud}", "--source", "test", "--license", "CC0")
    assert code == 0, log
    for t in ("dawn", "night"):
        r = B.check(os.path.join(root, B.OUT, f"bgm_{t}.ogg"), -18)
        assert r["ok"] and abs(r["lufs"] + 18) <= 0.6 and r["true_peak"] <= -1.0 and 20 < r["seconds"] < 60, (t, r)
        # the wrap-around sounds like any other second of the piece
        x = B.load(os.path.join(root, B.OUT, f"bgm_{t}.ogg"))
        wrap = np.concatenate([x[-B.SR // 2:], x[:B.SR // 2]])
        rms = lambda y: float(np.sqrt((y ** 2).mean()))
        assert 0.3 < rms(wrap) / rms(x) < 2.0, (t, rms(wrap) / rms(x))
    done = {f["file"][-9:-4]: f["ready"] for f in json.load(open(os.path.join(root, B.MANIFESTS[0])))["files"]}
    assert sum(done.values()) == 3 and json.load(open(os.path.join(root, B.CREDITS)))["bgm_night"]["license"] == "CC0"
    assert run(root, "--check")[0] == 0
    st = subprocess.run(["git", "status", "--porcelain", "-uall"], cwd=root, capture_output=True, text=True).stdout
    assert ".ogg" not in st, st

    for bad, why in ((short, "太短"), (silent, "靜音"), ("nothing.mp3", "找不到")):
        code, log = run(root, f"dusk={bad}")
        assert code == 1 and why in log, (bad, log)
    assert not os.path.exists(os.path.join(root, B.OUT, "bgm_dusk.ogg"))
    assert run(root, "noon=x.mp3")[0] == 2
print("import_bgm: all checks passed")
