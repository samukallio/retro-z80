"""The relief of the wall: a faint pattern of 128 x 64 pixels for every zone, for tools/gfx.py.

It repeats in both directions.  The pictures are made of 8 x 8 tiles, and equal tiles are shared.
It has only a few dotted lines: holds and ledges, which are solid, have to stand out.  The character of
a zone is mostly in its ledges, its walls and its plants.  As a script, it writes all of them into build/relief.png.
"""
import math, os, random
import numpy as np
W, H = 128, 64
LIMIT = 5                                   # Pixels per tile


def line(p, x, y, dx, dy, n):
    """n steps from there, with every other one left out."""
    for i in range(n):
        if i % 2 == 0: p[int(round(y)) % H, int(round(x)) % W] = 1
        x += dx; y += dy
    return x, y


def spread(r, n, dx, dy):
    """Places that are not too close to each other."""
    out = []
    for _ in range(4000):
        x, y = r.randrange(W), r.randrange(H)
        if all(min(abs(x - a), W - abs(x - a)) > dx or min(abs(y - b), H - abs(y - b)) > dy for a, b in out): out.append((x, y))
        if len(out) == n: break
    return out


def foothills(r):
    """Round boulders in the soil."""
    p = np.zeros((H, W), np.uint8)
    for x, y in spread(r, 5, 30, 18):
        a, b = r.randint(5, 9), r.randint(3, 6); first = r.uniform(2.6, 3.6)
        for i in range(0, 60, 7):
            t = first + i / 60 * 3.2; p[int(y + b * math.sin(t)) % H, int(x + a * math.cos(t)) % W] = 1
    return p


def loose_rock(r):
    """Jagged cracks that branch."""
    p = np.zeros((H, W), np.uint8)
    for x, y in spread(r, 5, 32, 20):
        for side in (1, -1):
            a, b = x, y; up = r.choice((1, -1))
            for _ in range(3):
                a, b = line(p, a, b, side * r.choice((.5, 1, 1)), up * r.choice((.5, 1)), r.randint(3, 6)); up = r.choice((up, -up))
    return p


def windy_ridge(r):
    """Long layers."""
    p = np.zeros((H, W), np.uint8)
    for k in range(4):
        y = k * 16 + r.randint(0, 3); x = r.randrange(W); end = x + W - 12
        while x < end:
            n = r.randint(8, 20)
            for i in range(0, n, 3): p[int(y + 1.5 * math.sin((x + i) * math.tau / W + k)) % H, (x + i) % W] = 1
            x += n + r.randint(18, 40)
    return p


def glacier(r):
    """Facets of ice: long, steep lines, and some that meet them."""
    p = np.zeros((H, W), np.uint8)
    for x, y in spread(r, 5, 22, 20):
        n = r.randint(12, 22); line(p, x, y, -.5, 1, n)
        if r.random() < .7: line(p, x, y, 1, .5, r.randint(5, 9))
        if r.random() < .5: line(p, x - n * .25, y + n // 2, .5, 1, r.randint(4, 8))
    return p


def storm_peak(r):
    """Hatched edges, and stars between them."""
    p = np.zeros((H, W), np.uint8)
    for x, y in spread(r, 4, 36, 20):
        for i in range(3): line(p, x + i * 4, y + i % 2 * 2, -1, 1, r.randint(4, 8))
    for x, y in spread(r, 9, 20, 12): p[y, x] = 1
    return p


def pictures():
    out = []
    for i, f in enumerate((foothills, loose_rock, windy_ridge, glacier, storm_peak)):
        r = random.Random(i + 11); p = f(r)
        for y in range(0, H, 8):                                            # Thin it out where it is too bright.
            for x in range(0, W, 8):
                on = np.argwhere(p[y:y + 8, x:x + 8]).tolist(); r.shuffle(on)
                for a, b in on[LIMIT:]: p[y + a, x + b] = 0
        out.append(p)
    dots = np.zeros((H, W), np.uint8)                                       # Practice: room for the instructions.
    for x, y in spread(random.Random(5), 9, 24, 14): dots[y, x:x + 2] = 1
    return out + [dots]


def reliefs():
    """The maps of 16 x 8 tiles, and the tiles of all of them.  The leftmost pixel is bit 0."""
    tiles, maps = [[0] * 8], []
    for p in pictures():
        m = []
        for y in range(0, H, 8):
            for x in range(0, W, 8):
                t = np.packbits(p[y:y + 8, x:x + 8], axis=1, bitorder="little")[:, 0].tolist()
                if t not in tiles: tiles.append(t)
                m.append(tiles.index(t))
        maps.append(m)
    assert len(tiles) <= 256, len(tiles)
    return maps, tiles


if __name__ == "__main__":
    from PIL import Image
    p = np.hstack([np.pad(np.tile(p, (2, 2)), 4) for p in pictures()])
    Image.fromarray(p * 255).resize((p.shape[1], p.shape[0]), 0).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "relief.png"))
    print(len(reliefs()[1]), "tiles")
