"""Backgrounds, fonts and layers for the comparison sheets (used by fit_ref.py and material_test.py)."""
import argparse
import json
import os
import subprocess
import sys
import io

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
INK = (58, 43, 63)
NIGHT = (0.44, 0.47, 0.72, 0.78)          # DayPhase.night in island_game.dart
f_ = lambda s: ImageFont.truetype(FONT, s)


def dilate_rgb(im, it=6):
    """Push colour outwards under transparent pixels: no dark fringe when the
    sprite is scaled."""
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    rgb, al = a[..., :3].copy(), a[..., 3]
    known = al > 24
    for _ in range(it):
        acc, cnt = np.zeros_like(rgb), np.zeros(al.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            k = np.roll(known, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * k[..., None]
            cnt += k
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known |= new
    return Image.fromarray(np.dstack([rgb, al]).clip(0, 255).astype(np.uint8), "RGBA")


def trim_scale(im, height):
    bb = im.getchannel("A").point(lambda v: 255 if v > 90 else 0).getbbox()
    k = height / (bb[3] - bb[1])
    pad = int((bb[3] - bb[1]) * 0.12)
    box = (bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad)
    im = im.crop(box)
    return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS), box, k


def night(im, emit, glow=0.55):
    b = np.asarray(im).astype(np.float32) / 255
    rgb = b[..., :3] * b[..., 3:]
    lum = (rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32))[..., None]
    rgb = (lum + (rgb - lum) * NIGHT[3]) * np.array(NIGHT[:3], np.float32)
    al = b[..., 3]
    if emit is not None:
        e = np.asarray(emit).astype(np.float32) / 255
        rgb = rgb + e[..., :3] * e[..., 3:] * glow
    return rgb.clip(0, 1), al


def over(bg, rgb_pm, al):
    b = np.asarray(bg).astype(np.float32) / 255
    return Image.fromarray(((b * (1 - al[..., None]) + rgb_pm).clip(0, 1) * 255).astype(np.uint8))


def grad(w, h, a, b):
    t = np.linspace(0, 1, h)[:, None, None]
    return Image.fromarray(np.broadcast_to((np.array(a) * (1 - t) + np.array(b) * t), (h, w, 3)).astype(np.uint8))
