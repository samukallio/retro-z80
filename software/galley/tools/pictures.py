"""The pictures of the title, the chart and the ending, for tools/gfx.py.

As a script, it writes them into build/pictures.png.
"""
import math, os, random
import numpy as np
W = 256


def star(full):
    """32 rows of 4 bytes: a star, or only its outline."""
    y, x = np.mgrid[0:128, 0:128] / 4 + .125; x = abs(x - 16); y = y - 17.3
    # Inside of the five edges: the distance to each line from a point to the next but one.
    a = np.radians(np.arange(5) * 72); d = np.sort([x * np.sin(t) - y * np.cos(t) for t in a], 0)
    # A star is where at most one of them is further out than the inner pentagon.
    def inside(r): return (d[3] < r).reshape(32, 4, 32, 4).mean((1, 3)) > .5
    p = inside(6.1)
    if not full: p &= ~inside(4.1)
    return [int(v) for v in np.packbits(p, axis=1, bitorder="little").reshape(-1)]


PICTURES = "title", "harbour"


def line(p, x0, y0, x1, y1, v=1, dots=0):
    n = int(max(abs(x1 - x0), abs(y1 - y0), 1))
    for i in range(n + 1):
        x, y = round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)
        if 0 <= y < p.shape[0] and 0 <= x < p.shape[1] and not (dots and i % dots): p[y, x] = v


def polygon(p, points, v):
    """Fill it."""
    for y in range(p.shape[0]):
        xs = []
        for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
            if (y0 <= y + .5) != (y1 <= y + .5): xs.append(x0 + (y + .5 - y0) * (x1 - x0) / (y1 - y0))
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]): p[y, max(round(a), 0):min(round(b), p.shape[1])] = v


def sea(p, top, r, step=9):
    """Waves, which are higher and further apart at the bottom."""
    for i, y0 in enumerate(range(top, p.shape[0], step)):
        k = 10 + i * 5; shift = r.randrange(100); h = 2 + i * .7
        for x in range(W):
            a = (x + shift) / k * math.pi; y = y0 + h - abs(math.sin(a)) * h * 2
            below = int(round(y))
            for d in range(0, step):
                if 0 <= below + d < p.shape[0]: p[below + d, x] = d == 0 or d == 1 and math.sin(a * 2) > .2
    return p


def turn(points, cx, cy, a):
    c, s = math.cos(a), math.sin(a)
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in points]


def ship(p, cx, cy, a, k=1.0):
    """A steamer with a lit galley and a smoking chimney."""
    t = lambda pts: turn([(x * k, y * k) for x, y in pts], cx, cy, a)
    hull = [(-62, -12), (-52, 16), (48, 16), (66, -18), (40, -10), (-40, -10)]
    polygon(p, t([(-66, -15), (-55, 19), (51, 19), (70, -22), (40, -13), (-40, -13)]), 0); polygon(p, t(hull), 1)
    polygon(p, t([(-57, 2), (-54, 7), (55, 7), (58, 2)]), 0)
    for x in range(-40, 50, 16): polygon(p, t([(x - 3, -6), (x + 3, -6), (x + 3, -1), (x - 3, -1)]), 0)
    house = [(-36, -11), (-36, -32), (22, -32), (22, -11)]
    polygon(p, t([(-38, -11), (-38, -34), (24, -34), (24, -11)]), 1); polygon(p, t([(-35, -13), (-35, -31), (21, -31), (21, -13)]), 0)
    for x in range(-31, 18, 13): polygon(p, t([(x, -27), (x + 8, -27), (x + 8, -18), (x, -18)]), 1)
    polygon(p, t([(-20, -35), (-20, -58), (-6, -58), (-6, -35)]), 1); polygon(p, t([(-20, -50), (-20, -54), (-6, -54), (-6, -50)]), 0)
    a0, b0 = t([(40, -12), (40, -60)]); line(p, *a0, *b0); line(p, a0[0] + 1, a0[1], b0[0] + 1, b0[1])
    f = t([(40, -60), (40, -50), (56, -55)]); polygon(p, f, 1)
    return t([(-13, -62)])[0]


def smoke(p, x, y, r):
    for i in range(6):
        x += 9 + i * 2; y -= 4 + i * .5; s = 4 + i * 1.6
        for yy in range(int(y - s) - 1, int(y + s) + 2):
            for xx in range(int(x - s) - 1, int(x + s) + 2):
                d = math.hypot(xx - x, yy - y)
                if 0 <= yy < p.shape[0] and 0 <= xx < W:
                    if d < s: p[yy, xx] = 0
                    if s - 1.2 < d < s: p[yy, xx] = 1


def title():
    """The ship on high waves.  The name and the menu are above it."""
    r = random.Random(3); p = np.zeros((136, W), np.uint8)
    sea(p, 84, r, 9)
    x, y = ship(p, 120, 82, -.14); smoke(p, x, y, r)
    front = np.zeros_like(p); k = 46
    for x in range(W):
        y = 104 - abs(math.sin((x + 14) / k * math.pi)) * 13
        for d in range(0, 136 - int(y)):
            yy = int(y) + d; p[yy, x] = d < 2 or (d > 5 and d < 8 and math.sin((x + 14) / k * 2 * math.pi) > 0) or (d > 12 and (d + x // 5) % 9 == 0 and x // 3 % 4 != 0)
    return p


def harbour():
    """The ship at the pier, under the evening sun."""
    r = random.Random(5); p = np.zeros((128, W), np.uint8)
    cx, cy = 186, 74
    for y in range(74):
        for x in range(W):
            d = math.hypot(x - cx, y - cy)
            if d < 30: p[y, x] = (74 - y) > 14 or y % 4 > 1
    for y in range(76, 128, 5):
        for x in range(W):
            if (x * 7 + y * 31) // (9 + (y - 74) // 4) % 3 == 0: p[y, x] = 1
            if abs(x - cx) < 30 - (y - 76) * .3 and y < 120: p[y:y + 2, x] = 1
    p[74, :] = 1
    x, y = ship(p, 82, 74, 0)
    p[100:128] = 0; p[100:103] = 1
    for x in range(0, W, 12): p[103:106, x:x + 2] = 1
    p[106, :] = 1
    for x in range(10, W, 40): p[106:128, x:x + 7] = 1; p[108:128, x + 2:x + 5] = 0
    return p


def ships():
    """24 x 12 pixels for every way in which the ship can lean: level, left, right, up, down."""
    out = []
    for a, dy in (0, 0), (-.42, 0), (.42, 0), (0, -2), (0, 2):
        q = np.zeros((48, 96), np.uint8)
        t = lambda pts: turn(pts, 48, 26 + dy * 4, a)
        polygon(q, t([(-40, -2), (-26, 16), (26, 16), (40, -2)]), 1); polygon(q, t([(-14, -6), (-14, -14), (14, -14), (14, -6)]), 1)
        polygon(q, t([(-4, -14), (-4, -23), (5, -23), (5, -14)]), 1)
        s = (q.reshape(12, 4, 24, 4).mean((1, 3)) > .45).astype(np.uint8)
        out += np.packbits(s, axis=1, bitorder="little").reshape(-1).tolist()
    return out


def packed(p):
    """The rows from the top, as bytes, compressed for unpack in galley.asm."""
    from pack import pack
    return list(pack(np.packbits(p, axis=1, bitorder="little").tobytes()))


if __name__ == "__main__":
    import sys
    from PIL import Image
    HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
    from convert import parse
    a = [globals()[n]() for n in PICTURES]; print([len(packed(x)) for x in a], "bytes")
    os.makedirs(os.path.join(HERE, "..", "build"), exist_ok=True)
    s = np.unpackbits(np.array(ships(), np.uint8).reshape(-1, 3), axis=1, bitorder="little")
    s = np.hstack([np.pad(x, 4) for x in s.reshape(5, 12, 24)]); s = np.pad(s, ((0, 0), (0, W - s.shape[1])))
    Image.fromarray(np.vstack(a + [s]) * 255).resize((W * 3, 3 * sum(len(x) for x in a + [s])), 0).save(os.path.join(HERE, "..", "build", "pictures.png"))
    # All sprites, on black and on white.
    from gfx import sprite
    art = [a for a in parse(os.path.join(HERE, "..", "gfx.txt")) if a[0] != "small"]; n = len(art); cols = 16
    sheet = np.zeros(((n + cols - 1) // cols * 40, cols * 20), np.uint8)
    for i, (kind, name, rows) in enumerate(art):
        y, x = divmod(i, cols); d = np.array(sprite(rows, name != "target"), np.uint8).reshape(16, 4)
        cover, white = (np.unpackbits(d[:, j:j + 2], axis=1, bitorder="little") for j in (0, 2))
        sheet[y * 40 + 19:y * 40 + 39, x * 20:x * 20 + 20] = 1
        for o in 0, 20:
            c = sheet[y * 40 + o + 1:][:16, x * 20 + 2:][:, :16]; c[:] = c & ~cover | white
    Image.fromarray(sheet * 255).resize((sheet.shape[1] * 4, sheet.shape[0] * 4), 0).save(os.path.join(HERE, "..", "build", "sprites.png"))
