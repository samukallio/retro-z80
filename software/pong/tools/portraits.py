"""Draw the opponents of the tournament, 64 x 64 pixels each, before and after they are beaten.

  python tools/portraits.py <preview.png>
"""
import numpy as np

SIZE = 64
NAMES = ("DOT", "LOB", "SLICE", "ORBIT", "SENTRY", "NEEDLE", "TURBO", "THE WALL")
y, x = np.mgrid[:SIZE, :SIZE]
u, v = x - 31.5, y - 31.5                       # From the centre.
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])


def circle(cx, cy, r, ry=None): return np.hypot((u - cx) / r, (v - cy) / (ry or r)) < 1
def box(x0, y0, x1, y1): return (u >= x0) & (u < x1) & (v >= y0) & (v < y1)
def line(x0, y0, x1, y1, w=2):
    """A stroke with round ends."""
    d = np.hypot(x1 - x0, y1 - y0) or 1
    t = np.clip(((u - x0) * (x1 - x0) + (v - y0) * (y1 - y0)) / d ** 2, 0, 1)
    return np.hypot(u - x0 - t * (x1 - x0), v - y0 - t * (y1 - y0)) < w / 2 + .2
def inside(*p):
    """A convex polygon, with its corners clockwise."""
    a = np.ones((SIZE, SIZE), bool)
    for (x0, y0), (x1, y1) in zip(p, p[1:] + p[:1]): a &= (x1 - x0) * (v - y0) - (y1 - y0) * (u - x0) >= 0
    return a
def grow(a):
    b = np.pad(a, 1); c = b.copy()
    for axis in (0, 1):
        for d in (1, -1): c |= np.roll(b, d, axis)
    return c[1:-1, 1:-1]


class Picture:
    def __init__(s): s.a = np.zeros((SIZE, SIZE))
    def set(s, mask, light): s.a = np.where(mask, light, s.a)
    def solid(s, mask, light):
        """A shape with a white edge, and a black line around it."""
        s.set(grow(mask) & ~mask, 0); s.set(mask, light); s.set(mask & grow(~mask), 1)
    def ball(s, cx, cy, r, ry=None, low=.1, high=1.05):
        ry = ry or r; nx, ny = (u - cx) / r, (v - cy) / ry
        nz = np.sqrt(np.clip(1 - nx ** 2 - ny ** 2, 0, 1))
        s.solid(circle(cx, cy, r, ry), np.clip(low + high * (-.45 * nx - .5 * ny + .74 * nz), 0, 1))
    def eye(s, cx, cy, r, look=(0, 0), lid=0, side=0):
        """lid = how far it is closed.  A lid is lower at the nose (side = 1 or -1 towards it)."""
        white = circle(cx, cy, r); s.set(circle(cx, cy, r + 1.3), 0); s.set(white, 1)
        s.set(circle(cx + look[0] * r * .45, cy + look[1] * r * .45, r * .48), 0)
        if lid:
            cut = v - cy < -r + 2 * r * lid + (u - cx) * side * .45
            s.set(white & cut, 0); s.set(white & cut & grow(~cut), 1)
    def cross(s, cx, cy, r):
        s.set(circle(cx, cy, r + 1.3), 0)
        for d in (1, -1): s.set(line(cx - r * .7, cy - r * .7 * d, cx + r * .7, cy + r * .7 * d, 2), 1)
    def eyes(s, beaten, d, cy, r, look=(0, 0), lid=0, cx=0):
        for side in (1, -1):
            if beaten: s.cross(cx - side * d, cy, r)
            else: s.eye(cx - side * d, cy, r, look, lid, side)
    def mouth(s, cx, cy, w, bend, t=2, light=0):
        """An arc.  It smiles if bend is positive."""
        c = cy + bend * (1 - ((u - cx) / w) ** 2) - bend
        s.set((abs(u - cx) < w) & (abs(v - c) < t / 2 + .3), light)
    def drop(s, cx, cy):
        s.solid(circle(cx, cy, 3.2) | inside((cx, cy - 8), (cx + 3, cy), (cx - 3, cy)), 1); s.set(circle(cx + 1, cy + .5, 1.2), 0)
    def bits(s):
        """Ordered dithering."""
        return s.a * 16 > BAYER[y % 4, x % 4] + .5


def dot(p, beaten):
    p.ball(0, 4, 25, high=.95, low=.16)
    p.eyes(beaten, 9, -1, 7, (.5, .3))
    if beaten: p.set(circle(0, 16, 5, 4), 0); p.drop(23, -14)
    else: p.mouth(0, 16, 10, 6, 3)
    p.solid(box(-16, -24, 16, -17) & circle(0, 0, 27, 24), .1); p.solid(circle(0, -23, 17, 8) & (v < -20), .5)     # Cap
    p.solid(box(-20, -19, 30, -16), 1)


def lob(p, beaten):
    p.solid(inside((-10, 18), (10, 18), (22, 34), (-22, 34)), .3)
    p.ball(0, -4, 18, 27, high=.85, low=.14)
    p.eyes(beaten, 8, -8, 6, (.1, -1))                                                  # It looks up, to its ball.
    p.solid((abs(v + 19) < 3) & circle(0, -4, 18.5, 27.5), 1)                           # Headband
    p.set((abs(v + 19) < 1) & circle(0, -4, 17, 26), 0)
    if beaten: p.mouth(0, 9, 8, -5, 3); p.drop(18, 2)
    else: p.set(circle(0, 9, 4, 4.5), 0)
    p.ball(*((25, 25, 6) if beaten else (23, -23, 6)))


def slice_(p, beaten):
    head = inside((-24, -24), (20, -28), (26, -8), (4, 29), (-8, 27), (-27, -4))
    p.solid(head, np.clip(.62 - u / 60 - v / 110, .12, 1))
    cut = abs(u * .55 + v * .9 - 6) < 1.8                                               # A cut through the face
    p.eyes(beaten, 11, -7, 6.5, (.4, .2), .45)
    p.set(cut & head, 0)
    if beaten:
        p.a = np.where(u * .55 + v * .9 > 6, np.roll(p.a, 5, 1), p.a)                   # And now it slips.
        p.mouth(3, 16, 6, -3, 2)
    else: p.set(line(-4, 15, 11, 11, 2.5), 0); p.set(line(9, 8, 13, 10, 2), 0)
    for i in range(3): p.solid(inside((-20 + i * 13, -31 + i % 2), (-10 + i * 13, -25), (-22 + i * 13, -22)), .9)   # Hair


def orbit(p, beaten):
    ring = lambda a, b: np.hypot(u * .97 + v * .26, (v * .97 - u * .26 - 3) * 3.6) 
    r = ring(0, 0); band = (r < 31) & (r > 23); front = v * .97 - u * .26 - 3 > 0
    p.set(band, np.where((r > 26) & (r < 27.5), 0, .75))
    p.ball(0, 0, 20, high=.95, low=.1)
    for c in (-13, 11): p.set(circle(0, 0, 19) & (abs(v - c - u * .25) < 1.6), .25)
    p.eyes(beaten, 8, -4, 6, (-.7, -.4), .2)
    p.set(grow(band) & front, 0); p.set(band & front, np.where((r > 26) & (r < 27.5), 0, 1))
    if beaten: p.mouth(0, 16, 6, -3, 2)
    else: p.mouth(0, 15, 7, 3, 2)
    p.ball(*((-25, 24, 5) if beaten else (22, -23, 5)))
    for sx, sy in ((-26, -22), (-18, -28), (28, 20), (20, 28), (-29, 12)): p.set(circle(sx, sy, 1), 1)


def sentry(p, beaten):
    p.solid(box(-25, 24, 25, 33), .35); p.solid(box(-8, 17, 8, 24), .2)
    p.solid(box(-22, -17, 22, 18), np.clip(.55 - u / 70, .1, 1))
    for s in (1, -1): p.solid(box(22 if s > 0 else -28, -6, 28 if s > 0 else -22, 8), .6)
    p.solid(box(-18, -10, 18, 3), 0)                                                    # Visor
    if beaten: p.set(line(-12, -4, -4, -4, 2) | line(4, -4, 12, -4, 2), 1)
    else: p.set(circle(5, -3.5, 5), 1); p.set(circle(6, -3.5, 2), 0); p.set(box(-16, -4, -3, -3), .5)
    for i in range(6): p.solid(box(-14 + i * 5, 9, -11 + i * 5, 14), 0 if beaten and i % 2 else 1)
    p.set(line(0, -18, *((12, -24) if beaten else (0, -25)), 2), 1); p.ball(*((14, -25, 4) if beaten else (0, -27, 4)))
    for bx in (-19, 19):
        for by in (-14, 15): p.set(circle(bx, by, 1.3), 0)


def needle(p, beaten):
    w = np.clip((v + 32) * .42, 0, 13) * np.clip((40 - v) / 30, 0, 1)
    bend = np.clip(-v - 4, 0, 40) ** 2 / 45 if beaten else 0
    head = abs(u - bend) < w
    p.solid(head, np.clip(.72 - (u - bend + 3) ** 2 / 130, .1, 1))
    p.eyes(beaten, 5.5, 2, 4.5, (0, .3), .4)
    p.set(line(0, 6, 0, 13, 1.2), 0)
    if beaten: p.mouth(0, 19, 4, -2, 2)
    else: p.set(line(-4, 18, 4, 18, 2), 0)
    for s in (1, -1): p.solid(inside((s * 9, 24), (s * 24, 33), (s * 2, 33)) if s > 0 else inside((-9, 24), (-2, 33), (-24, 33)), .8)     # Collar
    for i in range(3 if not beaten else 0): p.set(line(-24 - i, -22 + i * 9, -14, -22 + i * 9, 1.2) | line(14, -22 + i * 9, 24 + i, -22 + i * 9, 1.2), .6)


def turbo(p, beaten):
    for i, t in enumerate((-17, -6, 5, 16)):                                            # Flames
        if not beaten: p.solid(inside((6, t - 6), (31 - (i % 2) * 7, t - 9), (8, t + 7)), .8)
        else: p.set(circle(20 + i * 2, -26 + i * 5, 6 - i), .3)
    p.ball(-4, 0, 24, 25, high=.9, low=.12)
    p.solid(circle(-4, 0, 24, 25) & (abs(u + 5) < 4) & (v < -9), 1)                     # Stripe
    p.solid(circle(-7, 1, 23, 12) & (u < 13), 0)                                        # Visor
    p.eyes(beaten, 8, 1, 6, (-.6, 0), .45, -11)
    p.set(line(8, -5, 11, -1, 2), .7)
    p.solid(box(-20, 15, 6, 23) & circle(-4, 0, 24, 25), .3)
    for i in range(4): p.set(box(-16 + i * 6, 17, -13 + i * 6, 21), 1 if not beaten else 0)


def wall(p, beaten):
    row = (y // 9).astype(int); col = (x + row % 2 * 8) % 16
    joint = (y % 9 == 8) | (col == 15)
    face = box(-31, -26, 31, 33)
    for i in range(4): face |= box(-31 + i * 17, -32, -20 + i * 17, -25)
    if beaten: face &= ~circle(28, -28, 15) & ~circle(-30, 26, 8)
    shade = np.clip(.5 + .12 * ((row * 7 + (x + row % 2 * 8) // 16 * 5) % 4 - 1.5) - u / 130, .1, 1)
    p.solid(face, shade); p.set(face & joint, 0)
    p.eyes(beaten, 13, -4, 7.5, (0, .4), .42)
    if not beaten:
        for s in (1, -1): p.solid(line(s * 24, -15, s * 5, -8, 5), 1)                   # Brows
    p.solid(box(-17, 13, 17, 23), 0)
    for i in range(5): p.set(box(-15 + i * 6, 15, -10 + i * 6, 21), 1 if not beaten or i % 2 else 0)
    if beaten: p.set(line(-6, -30, 0, -18, 1.5) | line(0, -18, -7, -10, 1.5) | line(-7, -10, 2, 6, 1.5), 0)


DRAW = (dot, lob, slice_, orbit, sentry, needle, turbo, wall)


def portraits():
    """All of them: two pictures for every opponent."""
    out = []
    for f in DRAW:
        for beaten in (False, True): p = Picture(); f(p, beaten); out.append(p.bits())
    return out


if __name__ == "__main__":
    import sys
    from PIL import Image
    a = portraits(); rows = [np.hstack([np.pad(q, 4) for q in a[i::2]]) for i in (0, 1)]
    Image.fromarray(np.vstack(rows).astype(np.uint8) * 255).resize((8 * 72 * 3, 2 * 72 * 3), 0).save(sys.argv[1])
