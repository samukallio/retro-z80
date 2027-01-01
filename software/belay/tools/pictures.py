"""The pictures behind the title and the end screen, for tools/gfx.py: mountains, 256 pixels wide.

As a script, it writes them into build/pictures.png.
"""
import math, os, random
import numpy as np
W = 256


def outline(points, r, rough=3):
    """Height of a ridge in every column, through these points, with rough edges."""
    x, y = zip(*points); base = np.interp(np.arange(W), x, y)
    noise = np.zeros(W); v = 0
    for i in range(W):
        if i % 4 == 0: step = r.uniform(-1, 1)
        v = v * .8 + step; noise[i] = v
    return (base + noise * rough / 3).round().astype(int)


def mountain(p, points, r, snow=18, lines=7):
    """A mountain in front of everything that is there: its light side on the left is empty, the other one has lines."""
    h = outline(points, r); rows = len(p); peaks = [(x, y) for i, (x, y) in enumerate(points) if (i == 0 or points[i - 1][1] > y) and (i == len(points) - 1 or points[i + 1][1] > y)]
    for x in range(W):
        p[max(h[x], 0):, x] = 0
        a, b = sorted((h[x], h[min(x + 1, W - 1)])); p[max(a, 0):min(b + 1, rows), x] = 1
    for px, py in peaks:
        # The edge between both sides goes down from the peak.
        ridge = {}; e = float(px)
        for y in range(h[px], rows):
            e += r.choice((-1, 0, 1, 1)) * .8; ridge[y] = int(e)
            if 0 <= e < W and y % 5: p[y, int(e)] = 1
        other = [x for x, y in points if x > px and y > py]; low = [x for x, y in points if x > px]
        end = W
        for i, (x, y) in enumerate(points):
            if x > px and i + 1 < len(points) and points[i + 1][1] < y: end = x; break
        for y0 in range(h[px], rows + 150, lines):
            for k in range(200):
                x = px + k; y = int(y0 - 60 + k * .9 + 60 - k * .2)
                if x >= end or y >= rows: break
                if y > h[x] + 1 and x > ridge.get(y, 0) + 1 and (k + y0) % 11 < 8: p[y, x] = 1
        # Snow: a jagged edge below the peak, on the light side.
        for x in range(max(px - snow, 0), px):
            y = h[px] + snow - 4 + (x * 7 // 3 % 5) - (px - x) // 4
            if h[x] + 2 < y < rows: p[y, x] = 1


def title():
    """Two mountains, and a valley for the menu."""
    r = random.Random(4); p = np.zeros((152, W), np.uint8)
    for x, y in [(r.randrange(W), r.randrange(60)) for _ in range(26)]:
        if not 84 < x < 190: p[y, x] = 1
    mountain(p, [(0, 92), (26, 60), (48, 92), (62, 84), (84, 142), (100, 152), (255, 152)], r)
    mountain(p, [(0, 152), (160, 152), (186, 128), (206, 70), (222, 32), (240, 66), (248, 60), (255, 74)], r, snow=26)
    mountain(p, [(0, 124), (18, 112), (52, 138), (70, 133), (118, 149), (150, 146), (186, 140), (214, 120), (232, 130), (255, 112)], r, snow=8, lines=9)
    return p


def summit():
    """The sun rises over the other mountains."""
    r = random.Random(8); p = np.zeros((96, W), np.uint8)
    cx, cy = 128, 62
    for y in range(96):
        for x in range(W):
            d = math.hypot(x - cx, y - cy)
            if d < 23: p[y, x] = y < cy - 8 or (y - cy) % 4 > 1
            elif 28 < d < 96 and y < cy + 4:
                a = math.degrees(math.atan2(cy - y, x - cx)) % 15
                p[y, x] = abs(a - 7.5) * d < 42 and int(d) % 4 < 2
    mountain(p, [(0, 60), (30, 44), (58, 70), (84, 58), (112, 76), (146, 70), (176, 54), (200, 72), (228, 40), (255, 64)], r, snow=14)
    mountain(p, [(0, 82), (44, 74), (96, 90), (150, 84), (210, 88), (255, 76)], r, snow=6, lines=9)
    return p


def packed(p):
    """The rows from the top, as bytes, compressed for unpack in belay.asm."""
    from pack import pack
    return list(pack(np.packbits(p, axis=1, bitorder="little").tobytes()))


if __name__ == "__main__":
    import sys
    from PIL import Image
    HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
    a, b = title(), summit(); print(len(packed(a)), len(packed(b)), "bytes")
    Image.fromarray(np.vstack([a, np.ones((4, W), np.uint8), b]) * 255).resize((768, 756), 0).save(os.path.join(HERE, "..", "build", "pictures.png"))
