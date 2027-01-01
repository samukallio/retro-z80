"""Draws the black and white cartridge labels: python mono.py

They consist of the graphics of the games.  A pixel is 0.2 mm, so a label has 255 x 115 pixels.  The files go
to mono/: an SVG per game with the bleed, a PNG at the finished size, a sheet for A4, and an overview."""

import importlib.util, math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image
from art import HERE, SOFTWARE, cells, text_rows
from labels import view, write_overview, write_sheet

W, H, BLEED, BAND = 255, 115, 5, 26
OUT = HERE / "mono"
MID = (BAND + W) // 2 + 1                       # Middle of the picture.


# --- Graphics of the games ---------------------------------------------------

def bits(rows):
    w = max(map(len, rows)); return np.array([[c == "#" for c in r.ljust(w, ".")] for r in rows], bool)


def graphics(game):
    """The pictures in gfx.txt by name, or by kind and name, as rows of text.  The first one counts."""
    out, rows = {}, []
    for l in (SOFTWARE / game / "gfx.txt").read_text(encoding="utf-8").splitlines():
        if l.startswith("@"): rows = []; out.setdefault(l.split(None, 1)[-1].lstrip("@"), rows); out.setdefault(l[1:], rows)
        elif l and not l.startswith(";"): rows.append(l)
    return out


def tool(game, name="gfx"):
    """A module from the tools of a game."""
    folder = SOFTWARE / game / "tools"
    spec = importlib.util.spec_from_file_location(f"{game}_{name}", folder / f"{name}.py")
    m = importlib.util.module_from_spec(spec)
    sys.path.insert(0, str(folder))             # It may load others from the same folder.
    try: spec.loader.exec_module(m)
    finally: sys.path.remove(str(folder))
    return m


def big(a, k): return np.kron(a, np.ones((k, k), bool)).astype(bool)
def both(a): return np.hstack([a, a[:, ::-1]])


def grow(a, n=1):
    """The shape with a border of n pixels, also at the corners."""
    a = np.pad(a, n); out = a.copy()
    for dy in range(-n, n + 1):
        for dx in range(-n, n + 1): out |= np.roll(a, (dy, dx), (0, 1))
    return out


def dither(level, x, y):
    m = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])
    return level * 16 > m[y % 4, x % 4] + .5


class Label:
    """Pixels, white where they are set.  (0, 0) is the corner of the finished label."""

    def __init__(self):
        self.a = np.zeros((H + 2 * BLEED, W + 2 * BLEED), bool)
        self.y, self.x = np.mgrid[-BLEED:H + BLEED, -BLEED:W + BLEED]

    def fill(self, where, value=True): self.a[where] = np.broadcast_to(value, self.a.shape)[where]
    def box(self, x, y, w, h, value=True): self.fill((self.x >= x) & (self.x < x + w) & (self.y >= y) & (self.y < y + h), value)
    def disc(self, x, y, r, value=True): self.fill(self.near(x, y) < r, value)
    def near(self, x, y): return np.hypot(self.x - x, self.y - y)
    def ring(self, x, y, r, value=True): self.fill(abs(self.near(x, y) - r) < .55, value)

    def segment(self, x0, y0, x1, y1):
        """The distance of every pixel from a line, and how far along it is."""
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((self.x - x0) * dx + (self.y - y0) * dy) / (dx * dx + dy * dy), 0, 1)
        return np.hypot(self.x - x0 - t * dx, self.y - y0 - t * dy), t

    def line(self, x0, y0, x1, y1, r=.6, value=True): self.fill(self.segment(x0, y0, x1, y1)[0] < r, value)

    def put(self, a, x, y, halo=0, value=True, cover=None):
        """Sets the pixels of a picture, after clearing a border around them, or everything in cover."""
        if halo or cover is not None:
            c = grow(a if cover is None else cover, halo) if halo else cover
            self.put(c, x - halo, y - halo, value=not value)
        x, y = int(x) + BLEED, int(y) + BLEED
        y0, x0 = max(0, -y), max(0, -x)
        a = a[y0:max(0, self.a.shape[0] - y), x0:max(0, self.a.shape[1] - x)]
        self.a[y + y0:, x + x0:][:a.shape[0], :a.shape[1]][a] = value

    def text(self, s, x, y, k=1, halo=0, value=True, anchor=0):
        """anchor: 0 for left, .5 for the middle, 1 for right."""
        a = big(bits(text_rows(s)), k); self.put(a, x - a.shape[1] * anchor, y, halo, value)

    def tiles(self, rows, where):
        t = bits(rows); self.fill(where, t[self.y % len(t), self.x % t.shape[1]])


FIGURE = ["..###..", ".#####.", ".#####.", "..###..", "#######", "#######", "#######"]


def band(l, players):
    l.box(-BLEED, -BLEED, BAND + BLEED, H + 2 * BLEED)
    # Three stripes: black, dark and light.
    l.box(BAND - 5, -BLEED, 1, 200, False); l.fill((l.x >= BAND - 3) & (l.x < BAND) & (l.y % 2 == l.x % 2), False)
    l.box(BAND, -BLEED, 1, 200, False)
    # The name at the top, and a figure and the number of players at the bottom, all of them turned.
    name, figure, count = (np.rot90(bits(rows)) for rows in (text_rows("RETRO-Z80"), FIGURE, text_rows(players)))
    l.put(name, 7, 6, value=False)
    l.put(figure, 7, H - 6 - len(figure), value=False)
    l.put(count, 7, H - 9 - len(figure) - len(count), value=False)


# --- Pictures ----------------------------------------------------------------

def plumb(l):
    g = graphics("plumb")
    x0, x1, cx = 152, 236, 194
    rnd = random.Random(5)
    # The shaft goes in and out in steps of a tile.
    left = {j: x0 + d for j, d in enumerate((8, 8, 8, 0, 0, -8, -8, 0, 0))}
    right = {j: x1 + d for j, d in enumerate((0, 8, 8, 0, 0, -8, 0, 0, 0))}
    j = (l.y + BLEED) // 16
    lo, hi = np.vectorize(left.get)(j), np.vectorize(right.get)(j)
    rock = (l.x < lo) | (l.x >= hi)
    l.tiles(g["rock0"], rock & (l.x < x0 - 24)); l.tiles(g["rock2"], rock & (l.x >= x0 - 24))
    p = np.pad(rock, 1, mode="edge"); edge = rock & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    l.fill(edge)
    # The skull looks up.
    skull = list(g["ghost1"]); skull[6:9] = [skull[7], skull[7], skull[6]]
    l.put(big(bits(skull), 4), cx - 32, 55, 2)
    for i, y in enumerate((38, 48)): l.put(big(bits(g["shot_rivet"]), 1), cx - 4, y, 1)
    l.put(big(bits(g["bob_fall"]), 2), cx - 16, 3)
    for x, y in ((168, 24), (218, 34), (158, 58)): l.put(bits(g["gem1"]), x, y)
    l.put(bits(g["bat1"]), 214, 6)
    l.text("PLUMB", 34, 13, 3, 3); l.text("BOB", 34, 43, 3, 3)
    x = 113
    l.box(x - 2, 37, 5, 34, False); l.box(x, 34, 1, 28)
    bob = ["...###...", "...###...", "#########", "#########", "########.", ".#######.", ".######..", "..#####..", "..####...", "...###...", "...##....", "....#...."]
    l.put(bits(bob), x - 4, 60, 1)
    l.text("THE ONLY WAY", 34, 86, 1, 2); l.text("IS DOWN", 34, 97, 1, 2)


def shrike(l):
    g = graphics("shrike")
    rnd = random.Random(8); y = np.arange(-BLEED, H + BLEED)
    # Cliffs, as in the canyon.
    steps = [rnd.randint(-5, 5) for _ in range(40)]
    d = np.array([steps[(v + BLEED) // 5] for v in y])[:, None]
    for side, dist in ((0, l.x - BAND), (1, W - l.x)):
        cliff = dist < 24 + d + (l.y // 9 % 2) * 3
        l.fill(cliff, (l.x % 4 == 0) & (l.y % 4 == 0) | (l.x % 4 == 2) & (l.y % 4 == 2))
        p = np.pad(cliff, 1, mode="edge"); l.fill(cliff & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]))
    crab = big(both(bits(g["crab"])), 2)
    l.put(crab, MID - 48, -6, 2)
    for e in (-1, 1): l.put(big(both(bits(g["dart"])), 2), MID + e * 70 - 16, 26, 2)
    ship = big(both(bits(g["ship"])), 2)
    for y in (43, 53):
        for e in (-13, 11): l.box(MID + e, y, 2, 7)
    l.put(ship, MID - 16, 52, 2)
    ball = bits(g["ball"])
    for x, y in ((-36, 70), (28, 66), (56, 70), (-66, 64)): l.put(ball, MID + x, y, 1)
    l.box(BAND, 87, W, 60, False)
    l.text("SHRIKE", 34, 92, 3); l.text("THE SKY", 249, 93, 1, anchor=1); l.text("IS YOURS", 249, 104, 1, anchor=1)


def tetris(l):
    t = tool("tetris")
    towers = both(t.picture().astype(bool))
    wall = 91
    l.put(towers[:94], 220 - 128, wall - 94)
    fills = [lambda x, y: True, lambda x, y: max(abs(x - 5), abs(y - 5)) <= 1, lambda x, y: (x + y) % 2 == 0, lambda x, y: (x + y) % 4 < 2,
             lambda x, y: (x - y) % 4 == 0, lambda x, y: y % 2 == 0, lambda x, y: (x % 4, y % 4) in ((3, 0), (1, 2))]
    def block(kind, k=12):
        """A block as in the game: an outline, and a pattern for every piece."""
        a = np.zeros((k, k), bool); a[:k - 1, :k - 1] = True
        if kind: a[1:k - 2, 1:k - 2] = [[2 <= x < k - 3 and 2 <= y < k - 3 and bool(fills[kind](x, y)) for x in range(1, k - 2)] for y in range(1, k - 2)]
        return a
    l.box(BAND, wall - 1, W, 60, False)
    gap = 2
    for j, row in enumerate(("62 3445511633422155", "42 4455611133622445", "42 4455611133622445")):
        for i, c in enumerate(row + "31"):
            if c != " ": l.put(block(int(c)), 16 + i * 12, wall + j * 12)
    x, y = 16 + gap * 12, wall - 50
    for i in range(4): l.put(block(0), x, y + i * 12)
    # The title, with the fills of the title screen.
    letters = [("###", ".#.", ".#.", ".#.", ".#."), ("###", "#..", "##.", "#..", "###"), ("###", ".#.", ".#.", ".#.", ".#."),
               ("###", "#.#", "##.", "#.#", "#.#"), ("#", "#", "#", "#", "#"), ("###", "#..", "###", "..#", "###")]
    k, x = 6, 33
    for rows, f in zip(letters, (0, 3, 0, 5, 0, 3)):
        a = big(bits(rows), k); p = np.pad(a, 1)
        edge = a & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
        yy, xx = np.mgrid[:a.shape[0], :a.shape[1]]
        full = a if f == 0 else edge | a & (((xx + yy) % 4 < 2) if f == 3 else (yy % 2 == 0))
        l.put(full, x, 6, cover=grow(a, 2)[2:-2, 2:-2]); x += a.shape[1] + 4
    for i, word in enumerate(("ONE", "MORE", "ROW")): l.text(word, 57, 46 + i * 11)


def pong(l):
    t = tool("pong"); g = graphics("pong")
    l.put(t.logo().astype(bool), 29, 4)
    top, low = 65, 100
    l.box(BAND + 1, top, W, 2); l.box(BAND + 1, low, W, 2)
    l.fill((abs(l.x - MID) < 1) & (l.y > top) & (l.y < low) & (l.y % 8 < 5))
    # A whirl in the middle of the court.
    cy = (top + low) // 2 + 1
    d = np.hypot(l.x + .5 - MID, l.y + .5 - cy)
    l.fill(d < 15, False)
    l.fill((d < 14.5) & (d > 4) & (((np.sqrt(d) * 2.6) % 1) < .5) & ((l.x + l.y) % 2 == 0) | (abs(d - 3.5) < .8))
    l.box(36, 72, 5, 22); l.box(240, 78, 5, 20)
    # The ball flies in a curve.
    ball, path = bits(g["ball"]), lambda u: (46 + 58 * u, 91 - 15 * math.sin(u * 2.1))
    for i, u in enumerate((0, .16, .32, .48, .64, .8)):
        x, y = path(u); l.put(bits(g["1" if i > 2 else "2"]), x + 1, y - 4)
    x, y = path(1); l.put(ball, x, y - 5, 1)
    l.text("PUT SOME SPIN ON IT", MID, 105, anchor=.5)


def fold(l):
    g = graphics("fold")
    x0, x1, a, b = 32, 249, 50, 62              # The page, and the rows that are being folded.
    page = Label(); page.a[:] = True
    page.fill((page.x % 16 == 8) & (page.y % 16 == 4), False)
    def solid(where):
        """Ground, as in the game: thin diagonals with an outline."""
        page.fill(where, (page.x - page.y) % 4 != 0)
        p = np.pad(where, 1); page.fill(where & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]), False)
    k, tx, ty = 10, 40, 18
    word = big(bits(["###.###.#..##.", "#...#.#.#..#.#", "##..#.#.#..#.#", "#...#.#.#..#.#", "#...###.##.##."]), k)
    m = np.zeros_like(page.a); m[ty + BLEED:, tx + BLEED:][:word.shape[0], :word.shape[1]] = word
    page.fill(m, (page.x - page.y) % 4 == 0)
    thick = np.pad(m, 1); page.fill(m & ~(thick[:-2, 1:-1] & thick[2:, 1:-1] & thick[1:-1, :-2] & thick[1:-1, 2:]), False)
    solid((page.x >= 204) & (page.x < 260) & (page.y >= 41) & (page.y < a + 2))
    solid((page.x >= 180) & (page.x < 260) & (page.y >= 98) & (page.y < 130))
    page.put(big(bits(g["open"]), 2), 210, 9, value=False)
    who = g["stand"]
    page.put(big(bits(who), 2), 184, 66, value=False)
    page.put(big(bits(g["key"]), 2), 216, 66, value=False)
    page.text("A PUZZLE ON PAPER", 40, 90, value=False)
    # The page on the label, and the pleat across it.
    l.fill((l.x >= x0) & (l.x < x1) & (l.y >= 4) & (l.y < 111), page.a)
    l.box(BAND, a, W, b - a, False)
    inset = (l.y - a) * 6 // (b - a)
    pleat = (l.y >= a + 1) & (l.y < b - 1) & (l.x >= x0 + inset) & (l.x < x1 - inset)
    l.fill(pleat, (l.x + l.y) % 2 == 0); l.fill(pleat & m, False)


def burrow(l):
    g = graphics("burrow")
    l.fill((l.x % 4 == 0) & (l.y % 2 == 0) & (l.y % 4 == 0) | (l.x % 4 == 2) & (l.y % 4 == 2))
    rnd = random.Random(3)
    for i in range(41):                         # The cave.
        t = i / 40; l.disc(34 + 206 * t + rnd.uniform(-3, 3), 26 + 54 * t + 5 * math.sin(t * 9) + rnd.uniform(-4, 4), rnd.uniform(17, 25) + (5 if .3 < t < .75 else 0), False)
    for x, y, r in ((60, 52, 22), (236, 76, 24), (150, 88, 15), (90, 66, 15)): l.disc(x, y, r, False)
    # Rock, in blocks of 8 pixels.
    block = np.ones((8, 8), bool); block[0, 0] = block[0, 7] = block[7, 0] = block[7, 7] = False
    ground = 100
    for x, y in [(i, ground) for i in range(200, 264, 8)] + [(i, y) for y in (108, 116) for i in range(200, 264, 8)]: l.put(block, x, y)
    # Players.
    one, two = big(bits(g["1"]), 4), big(bits(g["2"]), 4)[:, ::-1]
    l.line(38, -6, 58, 40, 1.1)
    l.put(one, 48, 38, 2)
    l.put(two, 214, ground - 32, 2, cover=big(np.array([[c == "#" or 1 <= i <= 5 for i, c in enumerate(r)] for r in g["2"]])[:, ::-1], 4))
    # Rocket, its smoke, and the bomb.
    rocket = ["##........", ".########.", ".#########", ".########.", "##........"]
    l.put(big(bits(rocket), 2), 128, 54, 2)
    for x, y, n in ((86, 56, "dot"), (94, 60, "cross2"), (101, 55, "dot"), (107, 59, "cross1"), (113, 56, "cross2"), (120, 58, "cross1")): l.put(big(bits(g[n]), 2), x, y - 1)
    l.put(big(bits(g["grenade"]), 3), 186, 52, 1); l.put(bits(["..#.", "....", "#.##", "....", "..#."]), 198, 47); l.line(196, 53, 199, 50)
    l.text("BURROW", 249, 7, 3, 3, anchor=1)
    l.box(31, 98, 120, 12, False); l.text("DIG. SWING. SHOOT.", 35, 100)


def perigee(l):
    cx, cy = 128, 37
    # Planets on their arc.
    for i in range(46):
        a = math.radians(188 - i * 4.4); x, y = 137 + 104 * math.cos(a), 56 - 74 * math.sin(a)
        l.fill((l.x == round(x)) & (l.y == round(y)))
    for x, y, r, full in ((36, 38, 3, 1), (55, 18, 5, 0), (81, 5, 6, 1), (178, 3, 5, 0)):
        l.disc(x, y, r + 2, False); l.ring(x, y, r)
        if full: l.disc(x, y, r - 1.6)
    # The sun: a disc, a ring and 12 rays, as on the table.
    l.disc(cx, cy, 36, False)
    l.disc(cx, cy, 16.5); l.ring(cx, cy, 20.500)
    for i in range(12):
        a = math.radians(i * 30 + 15); c, s = math.cos(a), math.sin(a); l.line(cx + 26 * c, cy + 26 * s, cx + 33 * c, cy + 33 * s, 1.15)
    # The way of the ball.  It gets denser towards the ball.
    p = [(80, 77), (124, 81), (176, 76), (204, 37)]
    n = 240; best, at = np.full(l.a.shape, 1e9), np.zeros(l.a.shape)
    for i in range(n + 1):
        t = i / n; x, y = (sum(w * q[j] for w, q in zip(((1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3), p)) for j in (0, 1))
        d = l.near(x, y); m = d < best; best[m], at[m] = d[m], t
    l.fill(best < 7.500 * at ** .7 + 1.5, False)
    l.fill(best < 7.5 * at ** .7, dither(.12 + at * .8, l.x, l.y)); l.fill(best < 2.6 * at ** .7)
    # Saturn.
    sx, sy = 233, 18
    u, v = (l.x - sx) * .94 - (l.y - sy) * .34, (l.x - sx) * .34 + (l.y - sy) * .94
    e = np.hypot(u / 18, v / 5)
    l.disc(sx, sy, 10); l.fill((l.near(sx, sy) < 9) & (abs(v + 4.5) < 1), False)
    l.fill((e < 1.18) & (e > .68) & ((v > 0) | (l.near(sx, sy) > 10)), False); l.fill((e < 1.06) & (e > .86) & ((v > 0) | (l.near(sx, sy) > 11)))
    # The ball, lit from the upper left.
    bx, by, r = 205, 36, 10.5
    nx, ny = (l.x - bx) / r, (l.y - by) / r; nz = np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1))
    light = np.clip(.12 + 1.15 * (-.45 * nx - .5 * ny + .74 * nz), 0, 1)
    d = l.near(bx, by); l.fill(d < r + 2, False); l.fill(d < r, dither(light, l.x, l.y)); l.fill((d < r) & (d >= r - 1.2))
    # Flipper.
    d, t = l.segment(44, 97, 79, 84); w = 8.5 - 4 * t
    l.fill(d < w + 3, False); l.fill(d < w); l.disc(44, 97, 2.6, False)
    l.text("PERIGEE", 249, 80, 3, 1, anchor=1); l.text("PINBALL AROUND THE SUN", 249, 105, 1, 1, anchor=1)


def striped_sun(l, x, y, r):
    """A setting sun, with stripes that get wider."""
    l.disc(x, y, r + 2, False); l.disc(x, y, r)
    for dy, h in ((-3, 1), (3, 1), (8, 2), (13, 3)): l.box(x - r, y + dy, 2 * r + 1, h, False)


def apex(l):
    t = tool("apex", "art"); hor = 62
    rnd = random.Random(6)
    for _ in range(24): l.box(rnd.randrange(30, 250), rnd.randrange(0, 50), 1, 1)
    striped_sun(l, 226, 54, 17)
    city = t.skyline("LAST LIGHT")
    l.put(city[4:], BAND - 5, hor - 12, cover=np.cumsum(city[4:], axis=0) > 0)
    # The road.  z is 0 at the horizon and 1 at the bottom.
    z = np.clip((l.y - hor) / (H - hor), 0, 2); mid = 128 + 88 * np.clip(1 - z, 0, 1) ** 3; half = 2 + 92 * z
    u = (l.x - mid) / half; ground = l.y >= hor
    l.fill(ground, False); l.box(BAND, hor, W, 1)
    far = np.log(z + .06) * 3.1 % 1 < .5
    l.fill(ground & (abs(u) > 1.05) & far & (z > .03), (l.x % 2 == 0) & (l.y % 2 == 0))
    l.fill(ground & (abs(abs(u) - 1) * half < .8 + 2.2 * z))
    l.fill(ground & (abs(u) * half < .5 + 1.6 * z) & far)
    sign = big(t.arrow(40)[:, ::-1], 1); l.put(sign, 44, 58, cover=np.ones_like(sign))
    def car(a, x, y):                           # x is the middle, and y where the wheels stand.
        c = np.logical_or.accumulate(a, axis=1) & np.logical_or.accumulate(a[:, ::-1], axis=1)[:, ::-1]; l.put(a, x - a.shape[1] // 2, y - a.shape[0], 1, cover=c)
    car(t.car(16), 193, 73); car(t.car(40), 176, 92)
    car(big(t.player(1, True)[:, ::-1], 2), 112, 116)
    l.put(t.logo(), 31, 5, 2)


def belay(l):
    t, g = tool("belay", "pictures"), graphics("belay")
    l.put(t.title().astype(bool), 0, 28)
    # The wall on the left, with the hold.
    edge = np.array([104, 100, 106, 98, 94, 97, 90, 86, 88, 80, 76, 78, 72])[np.clip((l.y + BLEED) // 10, 0, 12)]
    wall = l.x < edge - 22
    l.fill(l.x < edge - 20, False)
    rocks = [g[f"rock{i}"] for i in (1, 2, 3)]
    for i in range(4):
        for j in range(16):
            m = Label(); m.put(bits(rocks[(i + j // 2) % 3]), 14 + i * 32 - j // 2 % 2 * 12, j * 8 - 5); l.fill(wall & m.a)
    p = np.pad(wall, 1, mode="edge"); l.fill(wall & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]))
    # The climbers and their rope.
    a, b = (102, 42), (160, 66)
    d, u = l.segment(*a, *b); l.fill(d < 2.6, False); l.fill((d < 1.1) & ((u * 27) % 1 < .72))
    hold = bits([r[:8] for r in g["hold"]][:5]); l.put(big(hold, 3), 71, 2, 2)
    l.put(big(bits(g["1.hang2"]), 4), 84, 14, 1, cover=big(solid(bits(g["1.hang2"])), 4))
    l.put(big(bits(g["2.air"]), 4), 157, 64, 1, cover=big(solid(bits(g["2.air"])), 4))
    l.text("BELAY", 249, 7, 3, 3, anchor=1); l.text("HOLD ON FOR TWO", 249, 35, 1, 2, anchor=1)


def solid(a):
    """The shape without the holes in it."""
    f = lambda x: np.logical_or.accumulate(x, axis=1)
    g = lambda x: np.logical_or.accumulate(x, axis=0)
    return f(a) & f(a[:, ::-1])[:, ::-1] & g(a) & g(a[::-1])[::-1]


def crypt(l):
    g = graphics("crypt")
    floor = 74
    for i in range(15): l.put(bits(g["wall3"])[1:16], BAND + i * 16 - 2, floor - 18)
    # The floor: squares in perspective, those in danger with stripes.
    l.box(BAND, floor - 3, W, 60, False)
    rows, vx = (floor, floor + 9, floor + 22, floor + 50), 130
    def at(u, y): return vx + u * (1 + (y - floor) / 42)
    for j, (y0, y1) in enumerate(zip(rows, rows[1:])):
        for i in range(-6, 6):
            x0, x1 = at(i * 20, l.y), at(i * 20 + 20, l.y)
            q = (l.y >= y0 + 1) & (l.y < y1 - 1) & (l.x > x0 + 1) & (l.x < x1 - 1)
            if (i, j) in ((0, 1), (-1, 1), (0, 0), (0, 2), (1, 2), (-1, 2), (1, 1)): l.fill(q, (l.x + l.y) % 4 < 2)
            else: l.fill(q & ((l.x + l.y) % 8 == 0) & (l.y % 4 == 0))
    king = both(bits(g["king"])); k = 3
    l.put(big(king, k), 157, 13, 2, cover=big(solid(king), k))
    knight = bits(g["player"]); l.put(big(knight, 2), 84, 72, 2, cover=big(solid(knight), 2) & (np.arange(32) < 22) | big(knight, 2))
    l.text("CRYPT", 34, 8, 3, 2); l.text("SEE THE", 34, 37, 1, 2); l.text("NEXT BLOW", 34, 47, 1, 2)


def dispatch(l):
    g = graphics("dispatch")
    # The title from tools/gfx.py, without running all of that file: it would write data.asm.
    source = (SOFTWARE / "dispatch/tools/gfx.py").read_text(encoding="utf-8"); m = {}
    a, b = source.index("LETTERS = {"), source.index("def font"); exec(source[a:b], m)
    l.put(bits(m["logo"]()), 33, 5)
    up, main, low = 54, 75, 98
    def track(points, lit):
        d = np.min([l.segment(*p, *q)[0] for p, q in zip(points, points[1:])], axis=0)
        l.fill(d < (5 if lit else 4), False); l.fill(d < 2.3); l.fill((d < 1.2) & (not lit), False)
    track([(20, low), (224, low)], False); track([(150, main), (173, low)], False); track([(138, main), (224, main)], False)
    track([(20, main), (136, main), (157, up), (224, up)], True)
    for y, number, lit in ((up, "3", True), (main, "4", False), (low, "5", False)):
        sign = np.ones((17, 20), bool); sign[[0, 0, -1, -1], [0, -1, 0, -1]] = False
        l.put(sign, 226, y - 8, 1)
        if not lit: l.box(227, y - 7, 18, 15, False)
        l.put(big(bits(text_rows(number)), 1), 232, y - 3, value=not lit)
    def train(kind, x, y, number, cars, k):
        car, wagon = bits(g[f"car {kind}"]), bits(g[f"wagon {kind}"])
        l.put(big(car, k), x - 14 * k, y - 5 * k - k // 2, 2)
        n = big(bits(text_rows(number)), k); l.put(n, x - 10 * k, y - n.shape[0] // 2, value=False)
        for i in range(cars): l.put(big(wagon, k), x - 14 * k * (i + 2) - k * (i + 1) + k, y - 5 * k - k // 2, 1)
    train("express", 114, main, "3", 3, 2); train("local", 66, low + 1, "5", 2, 1)
    disc = g["disc"]; l.disc(138, main, 7.5, False); l.put(big(bits(disc), 1), 134, main - 4)
    l.put(bits(g["cursor 1"]), 126, main - 9)
    l.text("TRAINS NEVER STOP", 218, 106, 1, 1, anchor=1)


def hulldown(l):
    rnd = random.Random(5)
    def edge(points, hide=True):
        """A ridge: a line, and nothing behind it."""
        y = np.interp(l.x[0], *zip(*points))[None, :]
        if hide: l.fill(l.y > y, False)
        for p, q in zip(points, points[1:]): l.line(*p, *q)
    for _ in range(26): l.box(rnd.randrange(28, 252), rnd.randrange(0, 44), 1, 1)
    edge([(20, 58), (48, 50), (72, 50), (102, 60), (212, 60), (232, 51), (262, 51)])
    for p in ((60, 50, 60, 20), (55, 50, 60, 34), (65, 50, 60, 34), (55, 25, 65, 25), (57, 21, 63, 21)): l.line(*p, .5)
    edge([(20, 68), (70, 61), (110, 66), (200, 66), (262, 60)])
    # The tank, in lines as in the game.  Its sizes are those of kind_tank in kinds.asm.
    yaw, k, x, y = math.radians(-32), 25, 166, 47
    p = view([(a * 1.1 * f, h, b * 1.3 * f) for h, f in ((1.1, 1), (3, .75)) for a, b in ((-1, 1), (1, 1), (1, -1), (-1, -1))], yaw, k, x, y)
    a, b = view([(0, 2.5, 1.3), (0, 2.5, 4.6)], yaw, k, x, y)
    c = [p[0], p[1], p[2], p[6], p[5], p[4]]; inside = np.ones(l.a.shape, bool)
    for (x0, y0), (x1, y1) in zip(c, c[1:] + c[:1]): inside &= (x1 - x0) * (l.y - y0) - (y1 - y0) * (l.x - x0) <= 0
    l.fill(inside, False)
    for i, j in ((0, 1), (1, 2), (4, 5), (5, 6), (0, 4), (1, 5), (2, 6)): l.line(*p[i], *p[j], .75)
    d, _ = l.segment(*a, *b); l.fill(d < 4, False); l.fill((d < 3) & (d >= 1.9)); l.disc(*b, 4.6, False); l.disc(*b, 3.8); l.disc(*b, 2, False)
    ridge = [(20, 84), (76, 66), (224, 66), (262, 78)]
    edge(ridge); l.line(76, 66, 24, 122); l.line(224, 66, 262, 104)
    rows = text_rows("HULL DOWN"); a = big(bits(rows), 3); a[[12, 16, 19]] = False
    l.box(MID - a.shape[1] // 2 - 4, 73, a.shape[1] + 8, 28, False); l.put(a, MID - a.shape[1] // 2, 75); l.text("USE EVERY HILL", MID, 103, 1, 2, anchor=.5)


def negative(l):
    g = graphics("negative"); mid = 58
    white = l.y < mid
    for x, y, r in ((36, 54, 10), (48, 57, 7), (222, -2, 8), (236, 1, 11), (251, 4, 12)): white &= l.near(x, y) >= r
    for x, y, r in ((111, 60, 6), (120, 63, 8), (156, 115, 8), (169, 111, 11), (183, 116, 8)): white |= l.near(x, y) < r
    l.fill(white)
    k = 4
    day, night = big(bits(g["walk1"]), k), big(bits(g["air"]), k)[::-1, ::-1]
    l.put(day, 56, mid - 11 * k, value=False); l.put(night, 74, mid + 2)
    for x, y, r in ((92, 32, 2.6), (101, 30, 1.8)): l.disc(x, y, r, False)
    for x, y, r in ((66, 86, 2.6), (57, 88, 1.8)): l.disc(x, y, r)
    # The title inverts what is behind it.
    a = np.kron(bits(text_rows("NEGATIVE")), np.ones((6, 2), bool)).astype(bool)
    m = Label(); m.put(a, 249 - a.shape[1], mid - a.shape[0] // 2); l.a ^= m.a
    l.text("YOUR AIR,", 249 - a.shape[1], 20, 1, value=False); l.text("MY GROUND", 249, 90, 1, anchor=1)
    l.put(big(bits(g["bulb"]), 2), 124, 86)


def ping(l):
    g = graphics("ping"); rnd = random.Random(9)
    cx, cy, r = 74, 72, 163
    d = l.near(cx, cy)
    # Walls of the cave: lit where the ring has passed, and fading away behind it.
    x = l.x[0]
    for y0, s in ((6, 1), (106, -1)):
        y = (y0 + 4 * np.sin(x / 15 + y0) + 2.5 * np.sin(x / 6.3 + 1)).round()[None, :]
        before = np.roll(y, 1, axis=1); lo, hi = np.minimum(y, before), np.maximum(y, before)
        l.fill((l.y >= lo) & (l.y <= hi + 1) & (d < r), dither(np.clip((d / r) ** 1.6 * 1.15, 0, 1), l.x, l.y))
    hunter = big(bits(g["hunter"])[:, ::-1], 5)
    m = Label(); m.put(hunter, 192, 46)
    near = d < r + 3
    l.fill(m.a & near); l.fill(m.a & ~near, (l.x % 4 == 0) & (l.y % 4 == 0) | (l.x % 4 == 2) & (l.y % 4 == 2))
    # The ring is made of dots, as in the game.
    for i in range(180):
        a = math.radians(i * 2 - 90); u, v = round(cx + r * math.cos(a)), round(cy + r * math.sin(a))
        if u > BAND and not m.a[v - 3 + BLEED:v + 4 + BLEED, u + BLEED].any(): l.box(u - 1, v - 1, 2, 2)
    l.put(big(bits(g["sub"]), 4), cx - 32, cy - 18, 2)
    l.put(big(bits(g["mine"]), 2), 138, 78, 1)
    l.text("PING", 84, 17, 4, 3); l.text("THEY HEARD THAT", 86, 52, 1, 2)


def sluice(l):
    g = graphics("sluice"); n = 8
    # The ground in tiles, with the channels that were dug.  Tile (0, 0) is at the left edge of the picture.
    grid = np.full((16, 30), True); ox, oy = BAND, -5
    for x, y, w, h in ((1, 0, 3, 6), (1, 4, 10, 2), (9, 4, 2, 8), (4, 9, 18, 3), (21, 9, 6, 5)): grid[y:y + h, x:x + w] = False
    i, j = (l.x - ox) // n, (l.y - oy) // n
    def ground(dx=0, dy=0): return grid[np.clip(j + dy, 0, 15), np.clip(i + dx, 0, 29)]
    here = ground() & (l.x >= ox); u, v = (l.x - ox) % n, (l.y - oy) % n
    earth = bits(g["earth"]); l.fill(here, earth[v, u])
    dash = np.array([1, 1, 0, 1, 1, 0, 1, 1], bool)
    for dx, dy, side in ((0, -1, v == 0), (0, 1, v == 7), (-1, 0, u == 0), (1, 0, u == 7)): l.fill(here & ~ground(dx, dy) & side, dash[u if dy else v])
    def at(x, y): return ox + x * n, oy + y * n
    # Water, in cells of 2 x 2 pixels.
    rnd = random.Random(4)
    def pour(x, y, w, h): l.box(x, y, w, h)
    x, y = at(2, 0); pour(x - 1, y + 8, 10, 32)
    l.box(*at(1, 5), 9 * n - 2, n); x, y = at(9, 5); pour(x - 2, y, 10, 46)
    x, y = at(9, 11); l.box(x - 2, y - 2, 12 * n + 12, 10)
    x, y = at(1, 5); [l.box(x + k * 2, y - 2, 2, 2) for k in range(34) if rnd.random() < .45]
    x, y = at(10, 11); [l.box(x + k * 2, y - 4, 2, 2) for k in range(44) if rnd.random() < .45]
    for k in range(7): x, y = at(2, 1); l.box(x + 2 + 2 * (k % 2), y + 3 + k * 4, 2, 2, False); x, y = at(9, 6); l.box(x + 2 * (k % 2), y + k * 5, 2, 2, False)
    l.put(big(bits(g["source"]), 2), *at(1.5, 0), 1)
    l.put(big(bits(g["closed"]), 1), *at(6, 9), 0); l.put(bits(g["closed"]), *at(6, 10)); l.put(bits(g["closed"]), *at(6, 11))
    # The bucket, nearly full.
    x0, x1, y0, y1 = 190, 240, 84, 110
    l.box(x0 - 2, y0 + 4, x1 - x0 + 4, y1 - y0, False); l.box(196, 84, 10, 14)
    l.box(x0, y0 + 4, 3, y1 - y0 - 4); l.box(x1 - 3, y0 - 4, 3, y1 - y0 + 4); l.box(x0, y1 - 3, x1 - x0, 3)
    l.box(x0 + 5, 93, x1 - x0 - 10, 12); [l.box(x0 + 5 + 2 * k, 91, 2, 2) for k in range(20) if k < 9 or rnd.random() < .4]
    l.text("SLUICE", 249, 6, 3, 3, anchor=1); l.text("DIG. POUR. FILL.", 249, 34, 1, 3, anchor=1)


LABELS = [("plumb", plumb, "1"), ("shrike", shrike, "1"), ("tetris", tetris, "1-2"), ("pong", pong, "1-2"), ("fold", fold, "1"), ("burrow", burrow, "1-2"), ("perigee", perigee, "1-4"),
          ("apex", apex, "1"), ("belay", belay, "1-2"), ("crypt", crypt, "1"), ("dispatch", dispatch, "1-2"),
          ("hulldown", hulldown, "1"), ("negative", negative, "1-2"), ("ping", ping, "1-2"), ("sluice", sluice, "1")]


def svg(a):
    h, w = a.shape
    rows = ["".join(".#"[v] for v in r) for r in a.astype(int)]
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w / 5}mm" height="{h / 5}mm" shape-rendering="crispEdges">'
            f'<path fill="#000" d="M0 0H{w}V{h}H0Z"/><path fill="#fff" d="{cells(rows, 0, 0, 1, 0)}"/></svg>\n')


def main():
    OUT.mkdir(exist_ok=True); svgs = {}
    for key, draw, players in LABELS:
        if sys.argv[1:] and key not in sys.argv: svgs[key] = (OUT / f"{key}.svg").read_text(encoding="utf-8"); continue
        l = Label(); draw(l); band(l, players)
        svgs[key] = svg(l.a)
        (OUT / f"{key}.svg").write_text(svgs[key], encoding="utf-8", newline="\n")
        Image.fromarray(big(l.a[BLEED:-BLEED, BLEED:-BLEED], 8)).save(OUT / f"{key}.png")
    write_overview(svgs, OUT / "overview.png", 15)
    write_sheet(svgs, OUT / "sheet.pdf")


if __name__ == "__main__": main()
