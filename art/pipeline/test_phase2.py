"""Dry checks of the Phase 2 tools: no Blender, no rendering (bpy is faked).

    python3 test_phase2.py            (Pillow, numpy, scipy)
"""
import json
import os
import subprocess
import sys
import tempfile
import types
import unittest
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from unittest import mock

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import building_stage as BS  # noqa: E402
import export_ultra as EX  # noqa: E402
import fix_cloud_rim as FC  # noqa: E402
import qc_look  # noqa: E402


def square(size=64, colour=(200, 180, 210), box=(8, 8, 56, 56)):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(im).rectangle(box, fill=colour + (255,))
    return im


class CloudRim(unittest.TestCase):
    def test_dark_ring_is_filled_and_alpha_kept(self):
        im = Image.new("RGBA", (40, 40), (10, 10, 10, 0))
        d = ImageDraw.Draw(im)
        d.ellipse((4, 4, 35, 35), fill=(60, 60, 60, 80))
        d.ellipse((9, 9, 30, 30), fill=(254, 253, 255, 255))
        out = FC.fix(im)
        self.assertEqual(out.getchannel("A").tobytes(), im.getchannel("A").tobytes())
        self.assertLess(FC.measure(im)["rim"], 70)
        self.assertGreater(FC.measure(out)["rim"], 240)
        self.assertEqual(out.getpixel((20, 20)), (254, 253, 255, 255))


class Look(unittest.TestCase):
    def test_flat_picture_fails_and_drift_is_measured(self):
        with tempfile.TemporaryDirectory() as t:
            a, b = os.path.join(t, "a.png"), os.path.join(t, "b.png")
            square().save(a)
            square(colour=(120, 180, 210)).save(b)
            r = qc_look.check(a, a)
            self.assertAlmostEqual(r["detail"], 0, 3)
            self.assertIn("detail", r["failed"])
            self.assertAlmostEqual(r["dE"], 0)
            self.assertIn("dE", qc_look.check(b, a)["failed"])

    def test_friends_have_their_own_limits_and_eyes_are_left_out(self):
        with tempfile.TemporaryDirectory() as t:
            a = os.path.join(t, "a.png")
            im = square(768, (200, 180, 210), (300, 360, 580, 540))
            d = ImageDraw.Draw(im)
            for x, y, rx, ry in qc_look.EYES["lumia"]:
                d.ellipse((x - rx + 2, y - ry + 2, x + rx - 2, y + ry - 2), fill=(20, 10, 30, 255))
            im.save(a)
            self.assertGreater(qc_look.check(a, character="lumia")["dark"], 0.7)
            self.assertLess(qc_look.check(a, character="lumia", eyes=[])["dark"], 0.1)
            square(768, (95, 95, 95), (100, 100, 660, 660)).save(a)          # luminance 0.37
            self.assertIn("dark", qc_look.check(a, character="lumia")["failed"])
            self.assertNotIn("dark", qc_look.check(a, character="puffy")["failed"])
            self.assertNotIn("dark", qc_look.check(a)["failed"])


class Stage(unittest.TestCase):
    def test_still_blocks_come_from_frame_0(self):
        first = np.full((32, 32, 4), 200, np.uint8)
        second = first.copy()
        second[:16, :16, 0] = 203            # noise
        second[16:, 16:, :3] = 40            # movement
        out, share, masks = BS.reuse_static([first, second])
        self.assertTrue((out[1][:16, :16] == 200).all())
        self.assertTrue((out[1][16:, 16:, 0] == 40).all())
        self.assertAlmostEqual(share, 0.75)

    def test_replace_needs_every_file_and_keeps_others(self):
        with tempfile.TemporaryDirectory() as t:
            stage, final = os.path.join(t, "stage"), os.path.join(t, "final")
            os.makedirs(stage)
            os.makedirs(final)
            for d, text in ((stage, "new"), (final, "old")):
                for n in ("base_00.webp", "meta.json"):
                    open(os.path.join(d, n), "w").write(text)
            open(os.path.join(final, "notes.txt"), "w").write("keep")
            with self.assertRaises(FileNotFoundError):
                BS.replace(stage, final, ["base_00.webp", "base_01.webp"])
            self.assertEqual(open(os.path.join(final, "base_00.webp")).read(), "old")
            BS.replace(stage, final, ["base_00.webp"])
            self.assertEqual(open(os.path.join(final, "base_00.webp")).read(), "new")
            self.assertEqual(sorted(os.listdir(final)), ["base_00.webp", "meta.json", "notes.txt"])
            os.rename(final, final + ".old")        # cut off between the two renames
            BS.recover(final)
            self.assertTrue(os.path.exists(os.path.join(final, "notes.txt")))


class Buildings(unittest.TestCase):
    """render_buildings.py end to end with a fake Blender."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.renders, self.corner = 0, 0
        bpy = mock.MagicMock()

        def render(write_still=True):
            self.renders += 1
            res = spec["resolution_px"]
            im = square(res, (190, 160, 200), (res // 8, res // 8, res * 7 // 8, res * 7 // 8))
            im.putpixel((0, 0), (0, 0, 0, self.corner))        # an opaque corner fails QC
            im.save(bpy.context.scene.render.filepath)
        bpy.ops.render.render.side_effect = render
        import buildings_catalog as CAT
        self.bid = min((s["resolution_px"], b) for b, s in CAT.by_id().items() if not s["has_emissive"])[1]
        spec = CAT.by_id()[self.bid]
        pkg, bt, k = types.ModuleType("lumi"), mock.MagicMock(), mock.MagicMock()
        bt.BUILDERS = {spec["base_mesh"]}
        k.LOOK_VERSION = 2
        k.iso_camera.return_value = (None, dict(anchor_px=[256, 370], tile_w_px=220, tile_h_px=110))
        pkg.building_types, pkg.buildings = bt, k
        self.mods = mock.patch.dict(sys.modules, {"bpy": bpy, "lumi": pkg, "lumi.building_types": bt,
                                                  "lumi.buildings": k})
        self.mods.start()
        sys.modules.pop("render_buildings", None)
        import render_buildings as RB
        self.RB, self.K = RB, k
        RB.ASSETS, RB.RAW, RB.PREVIEW = (os.path.join(t, n) for n in ("assets", "raw", "preview"))
        self.final = os.path.join(RB.ASSETS, self.bid)
        self.frames = spec["frame_count"]
        os.makedirs(self.final)                                 # the look-1 pictures
        for i in range(self.frames):
            square(spec["resolution_px"]).save(os.path.join(self.final, f"base_{i:02d}.webp"))
        json.dump(dict(frames=self.frames), open(os.path.join(self.final, "meta.json"), "w"))

    def tearDown(self):
        self.mods.stop()
        sys.modules.pop("render_buildings", None)
        self.tmp.cleanup()

    def run_main(self, *args):
        with mock.patch.object(sys, "argv", ["render_buildings.py", self.bid, *args]):
            out = StringIO()
            with redirect_stdout(out), redirect_stderr(out):
                try:
                    self.RB.main()
                    code = 0
                except SystemExit as e:
                    code = e.code
        return code, out.getvalue()

    def old(self):
        return open(os.path.join(self.final, "base_00.webp"), "rb").read()

    def test_flow(self):
        before = self.old()
        code, out = self.run_main("--look-version", "2", "--dry-run")
        self.assertIn("render", out)
        self.assertEqual((self.renders, self.old()), (0, before))

        self.corner = 255
        code, out = self.run_main("--look-version", "2")
        self.assertEqual(code, 1, out)
        self.assertEqual(self.old(), before)
        self.assertEqual(BS.look_of(self.final), 1)

        self.corner = 0                 # fixed materials: the stamp changes, so render again
        with mock.patch.object(BS, "material_files", return_value=[]):
            self.renders = 0
            code, out = self.run_main("--look-version", "2")
            self.assertEqual(code, 0, out)
            self.assertEqual(self.renders, self.frames)
            self.assertEqual(BS.look_of(self.final), 2)
            self.assertNotEqual(self.old(), before)
            self.run_main("--look-version", "2")                  # done: nothing renders
            code, out = self.run_main()                           # look 1 never downgrades
            self.assertIn("never downgraded", out)
            self.assertEqual(self.renders, self.frames)

    def test_old_materials_are_refused(self):
        self.K.LOOK_VERSION = 1
        code, out = self.run_main("--look-version", "2")
        self.assertEqual((code, self.renders), (2, 0), out)


class Export(unittest.TestCase):
    def test_large_batch_alone_keeps_the_rest(self):
        with tempfile.TemporaryDirectory() as t:
            raw, app = os.path.join(t, "raw"), os.path.join(t, "app")
            d = os.path.join(raw, "creatures", "doris")
            os.makedirs(d)
            for n in ("turn_front", "pose_idle", "expr_happy"):
                square(1200, box=(100, 100, 1100, 1100)).save(os.path.join(d, n + ".png"))
            with mock.patch.object(EX, "RAW", raw), mock.patch.object(EX, "APP", app), redirect_stdout(StringIO()):
                EX.export("doris", 1152)
                self.assertEqual(Image.open(os.path.join(app, "doris", "turn_front.webp")).size, (1152, 1152))
                EX.export("doris")
                self.assertEqual(Image.open(os.path.join(app, "doris", "turn_front.webp")).size, (768, 768))
            self.assertFalse(os.path.exists(os.path.join(app, "doris", "card.webp")))
            self.assertFalse(os.path.exists(os.path.join(app, "doris", "island")))


class Runner(unittest.TestCase):
    def run_sh(self, *args):
        return subprocess.run(["bash", os.path.join(HERE, "friends_run.sh"), *args], capture_output=True, text=True,
                              env=dict(os.environ, LUMI_RAW_ROOT="/nonexistent"))

    def test_dry_run_and_arguments(self):
        r = self.run_sh("formal", "--dry-run", "--size", "1152", "--spp", "128", "doris")
        if "no branch is checked out" in r.stderr:
            self.skipTest("detached HEAD")
        self.assertEqual(r.returncode, 0, r.stderr)
        for part in ("turn,poses,expr --spp 128 --res 1152", "move --spp 128 --res 384", "anim --spp 128 --res 768",
                     "--large 1152", "git push origin HEAD:refs/heads/"):
            self.assertIn(part, r.stdout)
        self.assertEqual(r.stdout.count("git commit"), 3)
        r = self.run_sh("pass1", "--dry-run", "doris")
        self.assertIn("move --spp 24", r.stdout)
        self.assertNotIn("git ", r.stdout)
        for bad in (("formal", "--branch", "elsewhere", "doris"), ("formal", "nobody"), ("formal", "--batch", "x", "doris")):
            self.assertEqual(self.run_sh(*bad, "--dry-run").returncode, 2)


if __name__ == "__main__":
    unittest.main()
