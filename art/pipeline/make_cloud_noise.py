"""Make the seamless noise of the cloud sea (plan E2). Needs only Pillow.

    python3 make_cloud_noise.py      # writes app/assets/fx/cloud_noise.png

254 x 254 pixels that repeat, plus a border of one pixel that holds the other
side, so that the shader can wrap with fract() without a seam. Red: big round
puffs, green: smaller ones, blue: fine detail. No alpha: Flutter would multiply
the other channels by it. The same file every run.
"""
import math
import os
import random

from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "app", "assets", "fx", "cloud_noise.png")
SIZE = 254


def value(cells, rng):
    g = [[rng.random() for _ in range(cells)] for _ in range(cells)]

    def at(u, v):
        x, y = u * cells, v * cells
        i, j = int(x), int(y)
        fx, fy = x - i, y - j
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a, b = g[j % cells][i % cells], g[j % cells][(i + 1) % cells]
        c, d = g[(j + 1) % cells][i % cells], g[(j + 1) % cells][(i + 1) % cells]
        return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy
    return at


def heaps(count, puffs, radius, rng):
    """Cloud heaps: clumps of round domes, the small ones round the big ones."""
    domes = []
    side = int(math.ceil(math.sqrt(count)))
    for n in range(count):  # one clump per cell of a loose grid, so there are no large holes
        cx = (n % side + 0.15 + 0.7 * rng.random()) / side
        cy = (n // side + 0.15 + 0.7 * rng.random()) / side
        size = 0.6 + 0.7 * rng.random()
        for k in range(puffs):
            a, far = rng.random() * 2 * math.pi, (k / puffs) ** 0.7
            r = radius * size * (1.0 - 0.6 * far) * (0.8 + 0.4 * rng.random())
            domes.append((cx + math.cos(a) * far * radius * size * 1.7, cy + math.sin(a) * far * radius * size * 0.9, r))
    field = [0.0] * (SIZE * SIZE)
    for cx, cy, r in domes:
        px, reach = r * SIZE, int(r * SIZE) + 1
        for y in range(int(cy * SIZE) - reach, int(cy * SIZE) + reach + 1):
            for x in range(int(cx * SIZE) - reach, int(cx * SIZE) + reach + 1):
                d = math.hypot(x + 0.5 - cx * SIZE, y + 0.5 - cy * SIZE) / px
                if d < 1:
                    h = math.sqrt(1 - d * d) * (0.45 + 0.55 * min(1.0, r / radius))
                    i = (y % SIZE) * SIZE + x % SIZE
                    hi, lo = max(h, field[i]), min(h, field[i])
                    field[i] = hi + 0.18 * lo * (1 - hi)  # melts neighbours together
    return lambda u, v: field[int(v % 1 * SIZE) * SIZE + int(u % 1 * SIZE)]


def channel(parts, warp=None):
    v = []
    for y in range(SIZE):
        for x in range(SIZE):
            u, w = (x + 0.5) / SIZE, (y + 0.5) / SIZE
            if warp:  # pushes the shapes about, so that no puff is a circle
                u, w = u + warp[2] * (warp[0](u, w) - 0.5), w + warp[2] * (warp[1](u, w) - 0.5)
            v.append(sum(k * f(u, w) for k, f in parts))
    lo, hi = min(v), max(v)
    im = Image.new("L", (SIZE, SIZE))
    im.putdata([round(255 * (a - lo) / (hi - lo)) for a in v])
    return im


def wrapped(im):
    out = Image.new(im.mode, (SIZE + 2, SIZE + 2))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            out.paste(im, (1 + dx * SIZE, 1 + dy * SIZE))
    return out


def main():
    r = random.Random(23)
    warp = (value(12, r), value(12, r), 0.035)
    big = channel([(0.86, heaps(9, 16, 0.105, r)), (0.14, value(8, r))], warp)
    mid = channel([(0.78, heaps(20, 9, 0.070, r)), (0.22, value(16, r))], warp)
    fine = channel([(0.45, value(20, r)), (0.33, value(40, r)), (0.22, value(72, r))], warp)
    wrapped(Image.merge("RGB", (big, mid, fine))).save(OUT, optimize=True)
    print(OUT, os.path.getsize(OUT))


if __name__ == "__main__":
    main()
