"""Keeps a tidy .blend of every finished friend in art/models/.

    python save_blends.py [id ...] [--force] [--list]

Without ids: every friend whose formal render set is complete and whose .blend is
missing or older than its model code or fit data. render_ultra.py calls this by
itself when a friend's last formal picture is done, in a process of its own, so that
the memory of the render is free again.

The file holds the idle pose with named parts, camera and studio lights and 30 % of
the coat (a full coat would be ten times larger; it grows again with hair_scale=1.0).
.blend files are large and binary: they stay out of normal git (art/models/.gitignore).
art/models/README.md lists size and checksum and explains Git LFS.
"""
import argparse
import datetime
import glob
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
MODELS = os.path.join(ROOT, "art", "models")
RAW = os.environ.get("LUMI_RAW", os.path.abspath(os.path.join(ROOT, "..", "lumi_raw")))
IDS = ("lumia", "puffy", "fiona", "noah", "milulu", "yulian", "nimo", "vera", "doris", "chichiro")
FULL_SET = 4 + 4 + 8 + 48 + 80 + 1            # turn, poses, expressions, loops, island, card source
WARN_MB = 50                                  # GitHub warns from 50 MB on and refuses 100 MB

INTRO = """# 角色模型原始檔（.blend）

每隻新朋友完成正式渲染後，由 `art/pipeline/save_blends.py` 自動存檔：待機姿勢、分好名稱的部件、攝影機與攝影棚燈光。
毛髮保留 30%，檔案才不會過大；完整毛量用 `hair_scale=1.0` 重新產生（`art/pipeline/lumi/creatures/friends10/<id>.py`）。

**`.blend` 不進一般的 git commit**（`art/models/.gitignore`）。檔案是二進位，每改一次就整份再存一次，幾次之後倉庫會變得很大；GitHub 超過 50 MB 會警告，超過 100 MB 直接拒絕。

| 想做的事 | 建議 |
|---|---|
| 只是留底 | 把這個資料夾複製到自己的雲端硬碟 |
| 要跟程式一起版本控管 | 用 Git LFS：`git lfs install`、`git lfs track "art/models/*.blend"`，移除 `art/models/.gitignore`，再提交 `.gitattributes` 和 `.blend`。GitHub 免費 LFS 空間有限，十隻全放之前先看下表的總大小 |
| 檔案不見了 | 不用擔心：`python art/pipeline/save_blends.py <id> --force` 會從程式與原圖資料重新產生 |

"""


def pictures(c):
    return len([f for f in glob.glob(os.path.join(RAW, "creatures", c, "*.png"))
                if not os.path.basename(f).startswith("emit_") and not f.endswith(".part.png")])


def stale(c):
    p = os.path.join(MODELS, c + ".blend")
    if not os.path.exists(p):
        return True
    src = [os.path.join(HERE, "lumi", "creatures", "friends10", c + ".py"),
           os.path.join(ROOT, "art", "references", "creatures_v2", "fit", c + ".npz")]
    return any(os.path.exists(s) and os.path.getmtime(s) > os.path.getmtime(p) for s in src)


def readme():
    rows, total = [], 0
    for c in IDS:
        p = os.path.join(MODELS, c + ".blend")
        if os.path.exists(p):
            size = os.path.getsize(p)
            total += size
            h = hashlib.sha256()
            with open(p, "rb") as f:
                for block in iter(lambda: f.read(1 << 20), b""):
                    h.update(block)
            day = datetime.datetime.fromtimestamp(os.path.getmtime(p), datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
            rows.append(f"| `{c}.blend` | {size / 1e6:.1f} MB{'（超過 50 MB，請用 LFS）' if size > WARN_MB * 1e6 else ''} | {day} | `{h.hexdigest()[:16]}` |")
        else:
            rows.append(f"| `{c}.blend` | 正式渲染完成後產生 | — | — |")
    text = INTRO + "| 檔案 | 大小 | 產生時間 | SHA-256（前 16 碼） |\n|---|---|---|---|\n" + "\n".join(rows) + f"\n\n目前總大小：{total / 1e6:.1f} MB\n"
    with open(os.path.join(MODELS, "README.md"), "w") as f:
        f.write(text)
    return total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--force", action="store_true", help="save again even if the file is up to date")
    ap.add_argument("--list", action="store_true", help="only refresh art/models/README.md")
    a = ap.parse_args()
    os.makedirs(MODELS, exist_ok=True)
    unknown = [c for c in a.ids if c not in IDS]
    if unknown:
        sys.exit(f"unknown friend: {', '.join(unknown)}")
    todo = [] if a.list else a.ids or [c for c in IDS if pictures(c) >= FULL_SET]
    failed = []
    for c in todo:
        if not a.force and not stale(c):
            print(f"{c}: up to date")
            continue
        # one friend per process: a coat needs several GB
        r = subprocess.run([sys.executable, os.path.join(HERE, "fit_ref.py"), "blend", c], cwd=HERE)
        if r.returncode or not os.path.exists(os.path.join(MODELS, c + ".blend")):
            failed.append(c)
    total = readme()
    print(f"art/models: {total / 1e6:.1f} MB" + (f", FAILED: {', '.join(failed)}" if failed else ""))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
