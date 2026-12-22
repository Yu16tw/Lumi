"""Finishes a web build: version of the offline copy and the list of all files.

    python art/pipeline/web_files.py app/build/web <version>

files.json (path -> short hash) lets the service worker carry unchanged pictures over
to a new version instead of downloading all of them again.
"""
import hashlib
import json
import pathlib
import shutil
import sys

SKIP = {"flutter_service_worker.js", "files.json", "sw.js", "404.html", ".nojekyll", ".last_build_id"}


def main():
    root, version = pathlib.Path(sys.argv[1]), sys.argv[2]
    sw = root / "sw.js"
    (root / "flutter_service_worker.js").unlink(missing_ok=True)      # only sw.js may answer for this page
    assert "flutter_service_worker" not in (root / "flutter_bootstrap.js").read_text().split("_flutter.loader.load(")[-1]
    s = sw.read_text()
    assert "__BUILD__" in s, "already finished"
    sw.write_text(s.replace("__BUILD__", version))
    out = {p.relative_to(root).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()[:12]
           for p in sorted(root.rglob("*")) if p.is_file() and p.name not in SKIP}
    (root / "files.json").write_text(json.dumps(out, separators=(",", ":"), ensure_ascii=False))
    shutil.copy(root / "index.html", root / "404.html")          # unknown addresses come back to LUMI
    (root / ".nojekyll").touch()                                # GitHub Pages: serve files as they are
    sounds = [f for f in out if f.endswith((".ogg", ".mp3", ".wav"))]
    assert not sounds, f"licensed sounds must not be published: {sounds[:3]}"
    print(f"{version}: {len(out)} files, {sum((root / f).stat().st_size for f in out) / 1e6:.0f} MB")


if __name__ == "__main__":
    main()
