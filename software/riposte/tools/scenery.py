"""Draws everything except for the fencers: the logo, what is behind them, and the crowd.

  python tools/scenery.py file.png      Save a picture of it
"""
import math, sys
import numpy as np
import figure

BACK_ROWS = 24                              # Height of a backdrop.  It is 64 pixels wide, and repeated.
CROWD_ROWS = 30


def field(w, h, f):
    """A picture of f(x, y) for all pixels."""
    y, x = np.mgrid[:h, :w]; return np.broadcast_to(f(x + .5, y + .5), (h, w)).astype(bool)


def line(x, y, ax, ay, bx, by, r):
    dx, dy = bx - ax, by - ay; t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy or 1), 0, 1)
    return np.hypot(x - ax - t * dx, y - ay - t * dy) < r


def grey(x, y, k=2): return (np.floor(x) + np.floor(y)) % k == 0


# --- Backdrops: a hall, a castle, a garden and a harbour at night -------------

def hall(x, y):
    u = np.abs(x % 32 - 16); arch = np.where(y < 11, np.hypot(u, y - 11) < 8.5, u < 8.5)
    rim = np.where(y < 11, np.abs(np.hypot(u, y - 11) - 10.5) < .8, np.abs(u - 10.5) < .8)
    return rim & (y < 21) | arch & (y < 20) & (u > 1) & (np.abs(y - 11) > 1) & grey(x, y) | (np.abs(y - 21.5) < .6)


def castle(x, y):
    u = x % 64; tower = np.abs(u - 20) < 9; top = np.where(tower, 5, 13)
    wall = y > top; tooth = (y > top - 3) & (u % 6 < 3)
    brick = ((y % 4 < 1) | ((u + 4 * (np.floor(y / 4) % 2)) % 8 < 1)) & (y > top + 2)
    hole = (np.abs(u - 20) < 1.6) & (y > 10) & (y < 17); flag = (np.abs(u - 20.5) < .6) & (y < 5) | (u > 21) & (u < 29 - np.abs(y - 1.5) * 2) & (y < 3)
    moon = (np.hypot(u - 48, y - 5) < 4.5) & (np.hypot(u - 50.5, y - 4) > 4)
    return (wall | tooth) & ~hole & ~(brick) & (grey(x, y, 2) | (np.abs(y - top - .5) < 1)) | flag & (u > 19) | moon


def garden(x, y):
    u = x % 64; a = np.hypot(u - 14, (y - 9) * 1.1); b = np.hypot(u - 44, (y - 12) * 1.3); leaf = (np.sin(x * 1.9) * np.sin(y * 2.3) > -.25)
    hedge = (y > 18 + np.sin(x * math.pi / 8)) & ((np.floor(x) * 3 + np.floor(y) * 5) % 7 < 4)
    return (a < 9) & leaf | (np.abs(u - 14) < 1.3) & (y > 15) | (b < 8) & leaf | (np.abs(u - 44) < 1.3) & (y > 15) | hedge


def harbour(x, y):
    u = x % 64
    hull = (y > 15) & (y < 20) & (u > 6 + (y - 15) * .8) & (u < 40 - (y - 15) * .8); mast = (np.abs(u - 22) < .7) & (y < 15)
    sail = (u > 23.5) & (u < 24 + y * .9) & (y > 1) & (y < 13) & grey(x, y) | (u < 20.5) & (u > 20 - y * .7) & (y > 2) & (y < 13)
    sea = (y > 20) & ((x + 3 * np.floor(y)) % 9 < 5) & (np.floor(y) % 2 == 1); star = np.zeros(np.broadcast(x, y).shape, bool)
    for sx, sy in (50, 3), (58, 9), (4, 4), (45, 12), (61, 1): star |= (np.floor(u) == sx) & (np.floor(y) == sy)
    return hull | mast | sail | sea | star


BACKDROPS = dict(hall=hall, castle=castle, garden=garden, harbour=harbour)


def crowd(x, y):
    """Heads and shoulders from behind, 64 pixels wide."""
    out = np.zeros(np.broadcast(x, y).shape, bool)
    for cx, cy, r, kind in (4, 8, 5, 0), (26, 7, 5, 1), (48, 9, 5, 2), (15, 15, 6, 3), (37, 16, 6, 0), (58, 15, 6, 1):
        u = (x - cx + 32) % 64 - 32; head = np.hypot(u, y - cy) < r; body = (np.hypot(u / 1.35, (y - cy - r - 7)) < 7.5) | (np.abs(u) < 9.8) & (y > cy + r + 7)
        edge = np.hypot(u, y - cy) < r + 1.3; out &= ~(edge | (np.hypot(u / 1.35, (y - cy - r - 7)) < 9) | (np.abs(u) < 11.5) & (y > cy + r + 7))
        if kind == 1: head |= (np.abs(u) < r + 3) & (np.abs(y - cy + 1) < 1) | (np.abs(u) < r - 1) & (y > cy - r - 2) & (y < cy)
        if kind == 2: head |= np.hypot(u, y - cy + r + 1) < 2.6
        if kind == 3: head &= ~((np.abs(y - cy - 1) < .6) & (np.abs(u) < r))
        out |= head | body & (grey(x, y) if kind in (0, 3) else (np.floor(y) % 3 > 0) if kind == 1 else ((np.floor(x) + np.floor(y)) % 4 > 0))
    return out


def star(x, y):
    u, v = x - 8, y - 8; a = np.arctan2(v, u); r = np.hypot(u, v)
    return r < 3.2 + 4.8 * np.abs(np.cos(a * 4 + .3)) ** 3


# --- Logo -------------------------------------------------------------------
# Every letter is a picture in strips like the fencers, from lines on a grid: x and y to the right and down.

LETTERS = dict(
    R=[(3, 0, 3, 40), (3, 2, 14, 2), (14, 2, 19, 7), (19, 7, 19, 14), (19, 14, 14, 20), (14, 20, 3, 20), (10, 20, 21, 40)],
    I=[(6, 0, 6, 40), (1, 1, 11, 1), (1, 39, 11, 39)],
    P=[(3, 0, 3, 40), (3, 2, 14, 2), (14, 2, 20, 8), (20, 8, 20, 16), (20, 16, 14, 22), (14, 22, 3, 22)],
    O=[(3, 9, 3, 31), (3, 9, 9, 2), (9, 2, 17, 2), (17, 2, 23, 9), (23, 9, 23, 31), (23, 31, 17, 38), (17, 38, 9, 38), (9, 38, 3, 31)],
    S=[(20, 7, 15, 2), (15, 2, 8, 2), (8, 2, 3, 8), (3, 8, 4, 14), (4, 14, 19, 24), (19, 24, 20, 32), (20, 32, 14, 38), (14, 38, 7, 38), (7, 38, 2, 33)],
    T=[(11, 0, 11, 40), (0, 2, 22, 2)],
    E=[(3, 0, 3, 40), (3, 2, 19, 2), (3, 20, 15, 20), (3, 38, 19, 38)])
WIDTHS = dict(R=26, I=17, P=26, O=31, S=27, T=27, E=24)


def letter(k):
    """In the field of figure.pack, with the origin at the top left."""
    on = np.zeros((figure.H, figure.W), bool); h, w = 46, 32; y, x = np.mgrid[:h, :w] + .5
    for ax, ay, bx, by in LETTERS[k]: on[figure.Y0:figure.Y0 + h, figure.X0:figure.X0 + w] |= line(x, y - 2, ax + 1, ay, bx + 1, by, 3.6 if abs(ax - bx) < 3 else 2.6)
    return on


def piste(x):
    """The marks on the floor.  x = 0 is one end of the piste."""
    m = np.abs(x - 235); return (m < 235) & ((m > 231) | (m < 3) | (np.abs(m - 85) < 2) | (m > 185) & (np.floor(x) % 4 < 2) | (x % 32 - 11 == .5))


def pixels(a): return np.packbits(a, axis=1, bitorder="little").reshape(-1).tolist()


def tiles():
    out = {"back_" + n: pixels(field(64, BACK_ROWS, f)) for n, f in BACKDROPS.items()}
    out["crowd"] = pixels(field(64, CROWD_ROWS, crowd)); out["star"] = pixels(field(16, 16, star))
    # Four times, each of them 2 pixels further to the left.  It starts 64 pixels before the piste.
    for k in range(4): out["piste_%d" % k] = pixels(field(72 * 8, 1, lambda x, y: piste(x - 64 + 2 * k)))
    return out


if __name__ == "__main__":
    from PIL import Image
    im = np.zeros((230, 256), bool)
    for i, f in enumerate(BACKDROPS.values()): im[i * 30:][:BACK_ROWS] = np.tile(field(64, BACK_ROWS, f), 4)
    im[125:][:CROWD_ROWS] = np.tile(field(64, CROWD_ROWS, crowd), 4); im[160:176, 220:236] = field(16, 16, star); x = 30
    for k in "RIPOSTE": a = letter(k)[figure.Y0:figure.Y0 + 46, figure.X0:figure.X0 + 32]; im[170:216, x:x + 32] |= a; x += WIDTHS[k]
    Image.fromarray((im * 255).astype(np.uint8)).resize((768, 690), 0).save(sys.argv[1])
    print("logo %d bytes, tiles %d" % (sum(len(figure.pack(letter(k))) for k in LETTERS), sum(map(len, tiles().values()))))
