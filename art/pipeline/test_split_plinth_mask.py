"""python art/pipeline/test_split_plinth_mask.py   (Pillow + numpy, no Blender, a few seconds)

Runs split_plinth_mask.py on a tiny made-up house: a green slab with a beige edge, a wall,
a roof, a window and a smoke puff."""
import json
import os
import tempfile
import unittest

import numpy as np
from PIL import Image

import split_plinth_mask as S

N = 96
GREEN, BEIGE, WALL, ROOF, GLASS, SMOKE = (183, 219, 134), (239, 226, 208), (250, 220, 225), (225, 80, 110), (255, 220, 150), (255, 246, 238)
SKY_SMOKE = 180          # alpha of the puff


def house(puff_x=60):
    """(picture, ground coverage) with anti-aliased body over the slab."""
    y, x = np.mgrid[:N, :N]
    pic = np.zeros((N, N, 4), np.uint8)
    slab = (np.abs(x - 48) / 44 + np.abs(y - 68) / 22) <= 1
    pic[slab] = (*BEIGE, 255)
    pic[(np.abs(x - 48) / 40 + np.abs(y - 68) / 20) <= 1] = (*GREEN, 255)
    body = np.zeros((N, N), float)
    wall = (slice(36, 70), slice(32, 64))
    body[wall] = 1
    body[36:70, 31] = body[36:70, 64] = 0.5              # soft edges
    body[20:36, 26:70] = 1                               # roof
    colour = np.zeros((N, N, 3), float)
    colour[:] = WALL
    colour[20:36] = ROOF
    colour[45:52, 44:52] = GLASS
    k = body[..., None]
    under = slab[..., None]
    pic[..., :3] = np.where(body[..., None] > 0, np.round(colour * np.where(under, k, 1) + pic[..., :3] * np.where(under, 1 - k, 0)), pic[..., :3])
    pic[..., 3] = np.round(255 * (body + slab * (1 - body)))
    puff = (x - puff_x) ** 2 + (y - 10) ** 2 <= 16       # over the sky
    pic[puff] = (*SMOKE, SKY_SMOKE)
    ground = np.round(255 * slab * (1 - body)).astype(np.uint8)
    return pic, ground


class SplitTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.src = os.path.join(self.tmp.name, "src", "toy")
        self.masks = os.path.join(self.tmp.name, "masks", "toy")
        self.out = os.path.join(self.tmp.name, "out")
        os.makedirs(self.src)
        os.makedirs(self.masks)
        self.pics = []
        for i, puff in enumerate((60, 72)):
            pic, ground = house(puff)
            self.pics.append(pic)
            S.save(pic, os.path.join(self.src, f"base_{i:02d}.webp"))
            S.save(np.full((N, N, 4), 200, np.uint8), os.path.join(self.src, f"emit_{i:02d}.webp"))
        self.ground = ground
        self.puff0 = house(60)

    def write_mask(self, kind):
        pic, ground = self.puff0
        m = ground if kind == "ground" else pic[..., 3] - ground
        rgba = np.zeros((N, N, 4), np.uint8)
        rgba[..., 3] = m
        Image.fromarray(rgba, "RGBA").save(os.path.join(self.masks, "mask.png"))

    def run_tool(self, kind="ground", **kw):
        self.write_mask(kind)
        return S.process(self.src, self.masks, self.out, kind, **kw)

    def test_body_rgba_is_untouched_in_every_frame(self):
        for kind in ("ground", "keep"):
            r = self.run_tool(kind)
            self.assertTrue(r["ok"], r["total"])
            self.assertEqual((r["total"]["body_rgb_changed"], r["total"]["body_alpha_changed"]), (0, 0))
            for i, pic in enumerate(self.pics):
                out = S.load(os.path.join(self.out, f"base_{i:02d}.webp"))
                body = (self.ground == 0) & (pic[..., 3] > 0)
                np.testing.assert_array_equal(out[body], pic[body])
                puff = pic[..., 3] == SKY_SMOKE           # the moving smoke of frame 1 too
                self.assertTrue(puff.any())
                np.testing.assert_array_equal(out[puff], pic[puff])

    def test_slab_is_gone_and_no_green_stays(self):
        self.run_tool(shadow=False)
        out = S.load(os.path.join(self.out, "base_00.webp"))
        self.assertEqual(out[68, 8, 3], 0)                # beige edge
        self.assertEqual(out[80, 48, 3], 0)               # lawn
        self.assertFalse((S.greenish(out[..., :3]) & (out[..., 3] > 0)).any())
        np.testing.assert_allclose(out[60, 64, :3], WALL, atol=2)     # soft edge takes the wall's colour
        self.assertAlmostEqual(int(out[60, 64, 3]), 128, delta=2)

    def test_shadow_only_under_the_foot(self):
        self.run_tool()
        out = S.load(os.path.join(self.out, "base_00.webp"))
        a = out[..., 3]
        self.assertGreater(a[70, 48], a[73, 48])          # fades
        self.assertGreater(a[73, 48], 0)
        self.assertEqual(a[70 + S.MAX_FEATHER + 1, 48], 0)
        np.testing.assert_array_equal(out[70, 48, :3], S.SHADOW_RGB)
        self.assertEqual(a[45, 20], 0)                    # no halo beside or under the roof

    def test_glow_on_the_slab_goes_with_it(self):
        self.run_tool()
        glow = S.load(os.path.join(self.out, "emit_00.webp"))
        self.assertEqual(glow[80, 48, 3], 0)
        self.assertEqual(glow[48, 48, 3], 200)

    def test_dry_run_writes_nothing(self):
        r = self.run_tool(dry=True)
        self.assertTrue(r["ok"])
        self.assertFalse(os.path.exists(self.out))

    def test_wrong_mask_kind_and_app_assets_are_refused(self):
        self.write_mask("keep")
        with self.assertRaisesRegex(ValueError, "mask-kind"):
            S.process(self.src, self.masks, self.out, "ground")
        with self.assertRaisesRegex(ValueError, "app/assets"):
            S.process(self.src, self.masks, os.path.join(S.ASSETS, "world", "x"), "keep")

    def test_batch(self):
        self.write_mask("ground")
        code = S.main(["batch", "--buildings", os.path.dirname(self.src), "--masks", os.path.dirname(self.masks), "--out", self.out])
        self.assertEqual(code, 0)
        with open(os.path.join(self.out, "toy", "report.json")) as f:
            self.assertTrue(json.load(f)["ok"])


if __name__ == "__main__":
    unittest.main()
