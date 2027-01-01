"""Draws the cartridge labels: python labels.py

Writes an SVG per game with 1 mm of bleed, a PNG of each at the finished size, a sheet to print on A4 at 100 %, and an overview."""

import base64, math, random, subprocess, sys, tempfile
from pathlib import Path
from art import *

R, B = W + BLEED, H + BLEED         # Right and bottom edge, with bleed.
L, T = BAND - 1, -BLEED


def plumb():
    night, rock, rock2, lead, dark, lamp, bone = "#111a2e", "#2a3852", "#3b4c6b", "#8b9db5", "#33415a", "#ffcb4d", "#f3ead6"
    rnd = random.Random(4)
    s = rect(L, T, R - L, B - T, rock)
    for x, y, r in [(80, 20, 9), (215, 26, 7), (262, 108, 10), (80, 196, 8), (100, 214, 5), (182, 210, 9), (490, 40, 10), (486, 128, 7), (264, 190, 7), (498, 196, 9)]:
        s += path(f"M{x - r} {y + r * .5}L{x - r * .5} {y - r * .6}L{x + r * .7} {y - r * .5}L{x + r} {y + r * .5}Z", rock2)
    # The shaft, with ragged edges.
    left = [(292 + rnd.choice((-9, -3, 4, 8)), y) for y in range(T, B + 25, 25)]
    right = [(470 + rnd.choice((-8, -4, 3, 9)), y) for y in range(T, B + 25, 25)]
    def steps(p): return [q for (x, y), (_, y1) in zip(p, p[1:]) for q in ((x, y), (x, y1))]
    s += poly(steps(left) + steps(right)[::-1], night, stroke="#0a1020", stroke_width=5)
    # Light of the shots on the skull.
    cx = 381
    s += poly([(cx - 9, 100), (cx + 9, 100), (cx + 66, 185), (cx - 66, 185)], "#2b3350")
    # Skull.
    s += path(f"M{cx - 84} 250V196C{cx - 84} 154 {cx - 48} 137 {cx} 137S{cx + 84} 154 {cx + 84} 196V250Z", bone)
    s += path(f"M{cx + 84} 250V196C{cx + 84} 160 {cx + 58} 143 {cx + 22} 138C{cx + 52} 152 {cx + 64} 172 {cx + 64} 200V250Z", "#cdbfa6")
    for e in (-1, 1):
        s += circle(cx + e * 36, 182, 25, night) + circle(cx + e * 32, 171, 9.5, lamp)
    s += path(f"M{cx - 8} 212L{cx} 198L{cx + 8} 212Z", night)
    s += rect(cx - 56, 218, 112, 30, night)
    for i in range(6): s += rect(cx - 54 + i * 18.2, 216, 15.4, 30, bone, rx=2)
    # Shots.
    for y, r in ((101, 5), (118, 4.4), (133, 3.8)): s += path(f"M{cx - r} {y}h{2 * r}v6l{-r} 7l{-r} -7z", lamp)
    # Bob, 100 % lead.
    s += line(cx - 21, 58, cx - 39, 36, lead, 9, stroke_linecap="round") + line(cx + 21, 58, cx + 39, 36, lead, 9, stroke_linecap="round")
    s += circle(cx - 40, 34, 6.5, bone) + circle(cx + 40, 34, 6.5, bone)
    s += rect(cx - 21, 50, 42, 32, lead, rx=8) + rect(cx - 21, 68, 42, 5, dark)
    for e in (-1, 1): s += path(f"M{cx + e * 11 - 8} 78h16v11h{4 * e}v6h{-(20 if e > 0 else 12)}z" if e > 0 else f"M{cx - 19} 78h16v17h-20v-6h4z", dark, stroke=lead, stroke_width=2)
    s += rect(cx - 23, 22, 46, 36, bone, rx=13)
    s += rect(cx - 11, 32, 6, 14, night, rx=2) + rect(cx + 5, 32, 6, 14, night, rx=2)
    s += path(f"M{cx - 27} 25C{cx - 27} -8 {cx + 27} -8 {cx + 27} 25Z", lead) + rect(cx - 34, 21, 68, 7, "#a9b8cb", rx=3.5)
    s += circle(cx, 11, 8, dark) + circle(cx, 11, 5.6, lamp)
    for x, y, r in ((318, 92, 8), (446, 74, 9), (322, 136, 6)):
        s += poly([(x, y - r), (x + r * .8, y), (x, y + r), (x - r * .8, y)], lamp) + poly([(x, y - r), (x + r * .8, y), (x, y)], "#fff0bd")
    # Title, with the plumb line.
    for d, c in ((4, "#0a1020"), (0, bone)):
        s += path(cells(text_rows("PLUMB"), 74 + d, 40 + d, 5.1), c) + path(cells(text_rows("BOB"), 74 + d, 96 + d, 5.1), c)
    x = 224
    s += line(x, 78, x, 122, lamp, 2.2) + rect(x - 4, 119, 8, 7, lead) + path(f"M{x - 13} 126h26c0 14 -8 24 -13 36c-5 -12 -13 -22 -13 -36z", lead) + path(f"M{x + 3} 126h10c0 14 -8 24 -13 36c3 -12 4 -24 3 -36z", "#61738d")
    s += sans("THE ONLY WAY IS DOWN", 75, 188, 10.5, lamp)
    return s


def shrike():
    navy, rust, rust2, dark, white, yellow, steel = "#10152a", "#c4482a", "#8f2f22", "#5c1f1f", "#fbf3e2", "#ffd24a", "#aeb6c6"
    s = rect(L, T, R - L, B - T, "#d9713f")
    s += rect(L, T, R - L, B - T, "#a83c27")
    # Canyon: cliffs on both sides, in three steps.
    rnd = random.Random(11)
    base = [(y, rnd.uniform(-9, 9)) for y in range(T, B + 24, 24)]
    for off, c in ((0, "#8d3122"), (26, "#c4522f"), (50, "#e07a45")):
        l = [(150 - off + j * (1 + off / 90) - 12 * math.sin(y / 50), y) for y, j in base]
        r = [(414 + off + j - 12 * math.sin(y / 60 + 1), y) for y, j in base]
        s += poly([(L, T)] + l + [(L, B + 20)], c) + poly([(R, T)] + r + [(R, B + 20)], c)
    cx = 281
    # Crab, seen from above.  Its right half is the mirror image of the left one.
    half, before = "", s
    s = ""
    for y, x1, y1, x2, y2 in ((40, 200, 48, 176, 72), (24, 196, 18, 166, 34), (8, 200, -4, 168, 2)):
        half += path(f"M{cx - 50} {y}L{x1} {y1}L{x2} {y2}", stroke=navy, stroke_width=9, stroke_linejoin="round", stroke_linecap="round")
    arm = f"M{cx - 52} 46C{cx - 96} 50 {cx - 122} 62 {cx - 116} 88"
    half += path(arm, stroke=navy, stroke_width=25, stroke_linecap="round") + path(arm, stroke=steel, stroke_width=17, stroke_linecap="round")
    claw = f"M{cx - 134} 84C{cx - 150} 108 {cx - 134} 140 {cx - 100} 148C{cx - 110} 136 {cx - 116} 126 {cx - 112} 114C{cx - 104} 116 {cx - 92} 122 {cx - 84} 132C{cx - 82} 108 {cx - 90} 86 {cx - 110} 78C{cx - 120} 75 {cx - 130} 77 {cx - 134} 84Z"
    half += path(claw, "#d7dce6", stroke=navy, stroke_width=4.5, stroke_linejoin="round") + circle(cx - 112, 94, 6, rust)
    s += mirror(cx, half)
    s += path(f"M{cx - 72} 20C{cx - 72} -20 {cx + 72} -20 {cx + 72} 20C{cx + 72} 56 {cx + 40} 78 {cx} 78S{cx - 72} 56 {cx - 72} 20Z", steel, stroke=navy, stroke_width=5)
    s += path(f"M{cx - 60} 20C{cx - 58} -12 {cx + 58} -12 {cx + 60} 20C{cx + 40} 6 {cx - 40} 6 {cx - 60} 20Z", "#d7dce6")
    s += mirror(cx, path(f"M{cx - 66} 38L{cx - 30} 34L{cx - 22} 72", stroke=navy, stroke_width=3), circle(cx - 48, 24, 5, navy))
    s += circle(cx, 36, 25, navy) + circle(cx, 36, 19, rust) + circle(cx, 36, 13, yellow) + circle(cx - 3, 32, 5.5, white)
    s = before + group(s, transform=f"translate({cx} -9) scale(1.06 1) translate({-cx} 0)")
    # Shots, bullets, and the ship.
    for e in (-1, 1):
        for y, h in ((73, 13), (91, 11)): s += rect(cx + e * 28 - 2.4, y, 4.8, h, yellow, rx=2.4)
    for x, y in ((cx - 62, 92), (cx + 58, 84), (cx + 70, 128), (cx - 74, 138)): s += circle(x, y, 6.6, navy) + circle(x, y, 5, white)
    y, before = 84, s
    s = ""
    ship = f"M{cx} {y}L{cx - 6} {y + 21}L{cx - 8} {y + 31}L{cx - 34} {y + 48}V{y + 57}L{cx - 10} {y + 52}L{cx - 16} {y + 63}H{cx}Z"
    gun = rect(cx - 36, y + 34, 5, 22, white, stroke=navy, stroke_width=2)
    s += mirror(cx, path(f"M{cx - 9} {y + 60}h7l-3.500 15z", yellow), gun)
    s += mirror(cx, path(ship, navy, stroke=navy, stroke_width=6, stroke_linejoin="round"))
    s += mirror(cx, path(ship, white), gun) + path(f"M{cx} {y}L{cx + 6} {y + 21}L{cx + 8} {y + 31}L{cx + 34} {y + 48}V{y + 57}L{cx + 10} {y + 52}L{cx + 16} {y + 63}H{cx}Z", "#cfd3dc")
    s += ellipse(cx, y + 30, 3.6, 9, navy)
    # Title.
    s = before + s
    rows = text_rows("SHRIKE"); size = 5.9; x = cx - len(rows[0]) * size / 2
    s += rect(L, 162, R - L, 80, navy)
    s += path(cells(rows, x, 166, size), white) + sans("THE SKY IS YOURS", cx, 222, 9.5, yellow, "middle")
    return s


def tetris():
    sky, sky2, gold, brick, brick2, snow, ink = "#141c44", "#22306b", "#ffc23d", "#b4402f", "#7d2a2a", "#f4f1ea", "#0b1029"
    s = rect(L, T, R - L, B - T, sky) + circle(350, 110, 140, sky2) + circle(350, 110, 96, "#2f4185")
    # An invented skyline.
    def dome(x, y, r, drum, c1, c2, kind):
        """A dome with its widest point at (x, y), on a drum down to the wall."""
        shape = f"M{x} {y - r * 1.75}C{x + r * .18} {y - r * 1.15} {x + r} {y - r * .85} {x + r} {y}C{x + r} {y + r * .5} {x + r * .72} {y + r * .72} {x + r * .62} {y + r * .85}H{x - r * .62}C{x - r * .72} {y + r * .72} {x - r} {y + r * .5} {x - r} {y}C{x - r} {y - r * .85} {x - r * .18} {y - r * 1.15} {x} {y - r * 1.75}Z"
        name = f"d{int(x)}"
        o = rect(x - r * .62, y + r * .8, r * 1.24, 120, brick, stroke=ink, stroke_width=2.4)
        o += path(f"M{x - r * .22} {y + r * .8 + 26}v-9a{r * .22} {r * .22} 0 0 1 {r * .44} 0v9z", gold)
        o += rect(x - r * .8, y + r * .76, r * 1.6, 5.5, snow, rx=2.5)
        inner = rect(x - r, y - 2 * r, 2 * r, 3 * r, c1)
        if kind == "ribs":
            for k in (-.62, 0, .62): inner += path(f"M{x} {y - r * 1.8}Q{x + k * r * 1.9} {y - r * .3} {x + k * r} {y + r}", stroke=c2, stroke_width=r * .2)
        if kind == "spiral":
            for k in range(-3, 5): inner += line(x - r * 1.1, y + k * r * .52 + r * .5, x + r * 1.1, y + k * r * .52 - r * .5, c2, r * .22)
        if kind == "zigzag":
            for k in range(4): inner += path(f"M{x - r} {y - r * 1.1 + k * r * .55}" + "".join(f"l{r / 3:.2f} {(-1) ** i * r * .33:.2f}" for i in range(6)), stroke=c2, stroke_width=r * .2)
        if kind == "lattice":
            for k in range(-4, 5):
                inner += line(x + k * r * .5 - r, y - r, x + k * r * .5 + r, y + r, c2, r * .13) + line(x + k * r * .5 + r, y - r, x + k * r * .5 - r, y + r, c2, r * .13)
        o += clip(name, path(shape, "#000")) + group(inner, clip_path=f"url(#{name})") + path(shape, stroke=ink, stroke_width=2.4)
        o += line(x, y - r * 1.7, x, y - r * 1.7 - 9, gold, 2.4) + circle(x, y - r * 1.7 - 10, 2.6, gold)
        return o
    s += dome(300, 146, 17, 0, snow, brick, "ribs")
    s += dome(206, 146, 17, 0, gold, brick, "zigzag")
    x = 350
    s += rect(x - 20, 112, 40, 80, brick, stroke=ink, stroke_width=2.4) + poly([(x - 22, 114), (x, 40), (x + 22, 114)], snow, stroke=ink, stroke_width=2.4)
    for k in (.42, .66, .9): s += line(x - 21 * k, 42 + 72 * k, x + 21 * k, 42 + 72 * k, brick, 4)
    s += line(x, 41, x, 26, gold, 2.4) + circle(x, 25, 3.4, gold) + rect(x - 24, 111, 48, 5.5, snow, rx=2.5) + path(f"M{x - 6} 142v-10a6 6 0 0 1 12 0v10z", gold)
    s += dome(252, 128, 21, 0, "#d9694f", snow, "spiral")
    s += dome(403, 122, 21, 0, "#d9694f", snow, "lattice")
    s += dome(486, 128, 20, 0, snow, brick, "spiral")
    # The wall: three rows and a gap of one block.
    q, gap = 21, 443 - 1
    def block(x, y, c, d, kind):
        o = rect(x, y, q, q, c, stroke=ink, stroke_width=2.4)
        m = q / 2
        if kind == 1: o += rect(x + 6, y + 6, q - 12, q - 12, d)
        if kind == 2: o += path(f"M{x + 1.2} {y + q * .55}L{x + q * .55} {y + 1.2}h{q * .3}L{x + 1.2} {y + q * .85}zM{x + q * .45} {y + q - 1.2}L{x + q - 1.2} {y + q * .45}v{q * .3}L{x + q * .75} {y + q - 1.2}z", d)
        if kind == 3: o += rect(x + 1.2, y + 4.5, q - 2.4, 4, d) + rect(x + 1.2, y + 12.5, q - 2.4, 4, d)
        if kind == 4: o += circle(x + m - 4, y + m - 4, 2.6, d) + circle(x + m + 4, y + m + 4, 2.6, d)
        return o
    looks = [("#c94f3a", brick2, 1), ("#e8dcc4", brick, 2), ("#4a63b0", snow, 3), ("#8f3030", gold, 4), ("#d9694f", snow, 0)]
    pattern = ["2001122233314402211 004", "3011123003344422211 033", "0441123300224411300 223"]
    top = 230 - 3 * q + 3
    for j, row in enumerate(pattern):
        for i, c in enumerate(row):
            if c != " ": s += block(gap + (i - 19) * q, top + j * q, *looks[int(c)])
    s += rect(gap + 1, top, q - 2, 3 * q + 10, ink)
    for i, c in enumerate(pattern[0]):
        if c != " " and i not in (5, 10, 15): s += path(f"M{gap + (i - 19) * q - .5} {top + 3}v-5q{q / 4} -5 {q / 2} -2t{q / 2 + 1} 0v7q{-q / 4} 4 {-q / 2} 0t{-q / 2 - 1} 0z", snow)
    # I piece and its trail.
    y = top - 4 * q - 6
    for k, o_ in ((3, .55), (10.5, .8), (18, .55)): s += rect(gap + k - 1.500, T, 3, y - T, gold, opacity=o_)
    s += rect(gap - 5, y - 5, q + 10, 4 * q + 10, gold, opacity=.35, rx=5)
    for k in range(4): s += block(gap, y + k * q, gold, "#fff0bd", 1)
    # Title: blocks.
    letters = [("###", ".#.", ".#.", ".#.", ".#."), ("###", "#..", "##.", "#..", "###"), ("###", ".#.", ".#.", ".#.", ".#."),
               ("###", "#.#", "##.", "#.#", "#.#"), ("#", "#", "#", "#", "#"), ("###", "#..", "###", "..#", "###")]
    k, y = 12.6, 16
    looks = [snow, gold, "#e8674c", snow, gold, "#e8674c"]
    x = 74
    for rows in letters:
        for j, r in enumerate(rows):
            for i, ch in enumerate(r):
                if ch == "#": s += rect(x + i * k - 3, y + j * k - 3, k + 6, k + 6, ink)
        x += (len(rows[0]) + .55) * k
    x = 74
    for rows, c in zip(letters, looks):
        for j, r in enumerate(rows):
            for i, ch in enumerate(r):
                if ch == "#":
                    s += rect(x + i * k, y + j * k, k, k, c, stroke=ink, stroke_width=1.6) + path(f"M{x + i * k + 3} {y + j * k + k - 3.4}V{y + j * k + 3}H{x + i * k + k - 3.4}", stroke="#ffffff", stroke_width=1.6, opacity=.55)
        x += (len(rows[0]) + .55) * k
    s += sans("ONE MORE ROW", 74, 101, 10.5, snow)
    return s


def pong():
    navy, white, orange, orange2, cyan = "#0c1228", "#fbf4e6", "#ff7a1f", "#ffb347", "#3fd0e0"
    s = rect(L, T, R - L, B - T, navy)
    # The court in perspective.
    vx, vy = 306, 118
    s += rect(L, vy + 34, R - L, 100, "#131d42")
    def floor(u, d):                # u: across, d: distance.
        k = 1 / d; return vx + u * k, vy + 34 + 78 * (k - .28)
    hor = floor(0, 3.57)[1]
    for u in (-420, -210, 210, 420):
        s += line(*floor(u, 3.4), *floor(u, .5), cyan, 1.8, opacity=.55)
    for d in (3.4, 2.1, 1.45, 1.08, .84): s += line(L, floor(0, d)[1], R, floor(0, d)[1], cyan, 1.6, opacity=.4)
    d = 3.3
    while d > .55:
        a, b = d, d * .84; w = 7
        s += poly([floor(-w, a), floor(w, a), floor(w, b), floor(-w, b)], cyan); d *= .7
    # Far paddle.
    s += rect(vx - 24, 154, 48, 7, cyan, rx=3.5)
    # Streak of the smash, from the paddle under the P and into the ball.
    bx, by, br = 215, 90, 58
    s += path(f"M92 150C120 214 190 206 {bx + 34} {by + 44}L{bx - 44} {by + 30}C158 172 126 176 92 150Z", orange) + path(f"M92 150C122 200 180 190 {bx + 10} {by + 50}L{bx - 22} {by + 44}C160 178 128 178 92 150Z", orange2)
    # Letters: a dithered shadow, then the fronts.
    top, size, w = 40, 100, 25
    def letters():
        o = path(f"M80 {top}H118A32 32 0 0 1 118 {top + 64}H{80 + w}V{top + size}H80ZM{80 + w} {top + 22}V{top + 42}H116A10 10 0 0 0 116 {top + 22}Z", "F", fill_rule="evenodd")
        x = 284
        o += path(f"M{x} {top + size}V{top}H{x + 27}L{x + 62} {top + 57}V{top}H{x + 86}V{top + size}H{x + 60}L{x + 24} {top + 42}V{top + size}Z", "F")
        cx, cy, r, i = 434, top + 50, 50, 26
        a = math.radians(38)
        o += path(f"M{cx + r * math.cos(a):.2f} {cy - r * math.sin(a):.2f}A{r} {r} 0 1 0 {cx + r} {cy + 4}V{cy - 5}H{cx + 2}V{cy + 14}H{cx + 22}A{i} {i} 0 1 1 {cx + i * math.cos(a):.2f} {cy - i * math.sin(a):.2f}Z", "F")
        return o
    f = letters()
    for d in range(10, 0, -1): s += group(f.replace('"F"', '"#a33d12"' if d > 1 else f'"{navy}"'), transform=f"translate({d} {d})")
    s += f.replace('"F"', f'"{white}"')
    # The ball.
    s += circle(bx + 8, by + 8, br, "#a33d12") + circle(bx, by, br + 3, navy) + circle(bx, by, br, white)
    dots = ""
    for j in range(-14, 15):
        for i in range(-14, 15):
            x, y = (i + (j % 2) * .5) * 7.2, j * 6.2
            if math.hypot(x, y) > br - 2: continue
            nx, ny = x / br, y / br; nz = math.sqrt(1 - nx * nx - ny * ny)
            dark = 1 - max(0, min(1, .12 + 1.15 * (-.45 * nx - .5 * ny + .74 * nz)))
            if dark > .16: dots += circle(x + bx, y + by, 4.4 * math.sqrt(dark), "#1b2347")
    s += clip("ball", circle(bx, by, br, "#000")) + group(dots, clip_path="url(#ball)")
    # The paddle that hit it, and sparks.
    s += rect(66, 142, 24, 74, orange, rx=12, opacity=.4) + rect(71, 147, 14, 64, white, rx=7)
    for a, r0, r1 in ((48, 16, 30), (74, 20, 34)):
        a = math.radians(a); s += line(94 + r0 * math.cos(a), 178 + r0 * math.sin(a), 94 + r1 * math.cos(a), 178 + r1 * math.sin(a), orange2, 3.4, stroke_linecap="round")
    s += sans("PUT SOME SPIN ON IT", 494, 219, 10.5, white, "end")
    return s


def fold():
    teal, paper, shade, ink, red, light = "#2f7f83", "#f5eedc", "#cdbf9f", "#1d2b4f", "#d9452b", "#ffb84d"
    s = rect(L, T, R - L, B - T, teal)
    x0, x1 = 68, 496; a, b = 104, 128                    # The pleat is between the rows a and b.
    s += poly([(x0 + 7, 15), (x1 + 7, 15), (x1 + 7, a), (x1 - 3, b), (x1 + 7, b), (x1 + 7, 223), (x0 + 7, 223)], "#1f5f63")
    page = ""                                           # What is drawn on the page, before it is folded.
    for x in range(84, 496, 20):
        for y in range(24, 220, 20): page += circle(x, y, 1.3, "#b9ab8b")
    def solid(x, y, w, h, name):
        o = clip(name, rect(x, y, w, h, "#000")) + rect(x, y, w, h, paper)
        o += group(*[line(x + k, y - 2, x + k + h + 4, y + h + 2, ink, 2.6) for k in range(int(-h - 8), int(w + 8), 9)], clip_path=f"url(#{name})")
        return o + rect(x, y, w, h, "none", stroke=ink, stroke_width=4)
    word = ["###.###.#..##.", "#...#.#.#..#.#", "##..#.#.#..#.#", "#...#.#.#..#.#", "#...###.##.##."]
    q = 20.4; tx, ty = 84, 42
    page += path(cells(word, tx + 6, ty + 6, q), red) + path(cells(word, tx, ty, q, 2), ink) + path(cells(word, tx, ty, q, -2.2), ink)
    # The ledge with the door.
    page += solid(426, 88, 90, 18, "h1")
    d = 450
    page += path(f"M{d} 86V52a17 17 0 0 1 34 0V86Z", light, stroke=ink, stroke_width=6) + path(f"M{d + 8} 86V55a9 9 0 0 1 18 0V86Z", "#ffe3a3")
    # The ledge with the player.
    page += solid(362, 196, 170, 40, "h2")
    p = 412
    fig = path(f"M{p - 7} 163L{p - 15} 176M{p + 7} 163L{p + 15} 176M{p - 5} 180V193H{p - 1}M{p + 5} 180V193H{p + 9}", stroke=ink, stroke_width=5.5, stroke_linecap="round", stroke_linejoin="round") + rect(p - 9, 160, 18, 25, ink, rx=6)
    fig += circle(p, 149, 16.5, "#fffdf6", stroke=ink, stroke_width=4) + rect(p + 1, 139, 3.4, 9, ink, rx=1.5) + rect(p + 8, 139, 3.4, 9, ink, rx=1.5)
    page += fig
    # The key.
    kx, ky = 468, 150
    page += circle(kx, ky, 8.5, stroke=red, stroke_width=5) + line(kx, ky + 9, kx, ky + 34, red, 5) + line(kx, ky + 22, kx + 9, ky + 22, red, 4.5) + line(kx, ky + 31, kx + 9, ky + 31, red, 4.5)
    up, low = rect(x0, 8, x1 - x0, a - 8, "#000"), rect(x0, b, x1 - x0, 216 - b, "#000")
    mid = poly([(x0, a), (x1, a), (x1 - 10, b), (x0 + 10, b)], "#000")
    s += clip("up", up) + clip("low", low) + clip("mid", mid)
    s += rect(x0, b, x1 - x0, 216 - b, paper) + group(page, clip_path="url(#low)")
    s += rect(x0, b, x1 - x0, 9, ink, opacity=.28)
    cx = (x0 + x1) / 2
    s += poly([(x0, a), (x1, a), (x1 - 10, b), (x0 + 10, b)], shade)
    s += group(group(page, transform=f"translate({cx} 0) scale(.978 1) translate({-cx} 0)"), clip_path="url(#mid)") + poly([(x0, a), (x1, a), (x1 - 10, b), (x0 + 10, b)], "#7a6a48", opacity=.38)
    s += rect(x0, 8, x1 - x0, a - 8, paper) + group(page, clip_path="url(#up)")
    s += line(x0, a, x1, a, ink, 2.2) + line(x0, b, x1, b, ink, 2.2)
    s += sans("A PUZZLE ON PAPER", 84, 194, 10.5, ink)
    return s


def burrow():
    cave, dirt, dirt2, cream, red, amber = "#20140f", "#d0913a", "#8f5a22", "#f8ecd0", "#e8502a", "#ffc65a"
    rnd = random.Random(3)
    s = rect(L, T, R - L, B - T, dirt)
    for j, y in enumerate(range(T, B + 5, 11)):
        for x in range(L, R + 10, 14): s += rect(x + (j % 2) * 7 - 2, y - 2, 4, 4, dirt2)
    holes = []
    for t in range(0, 101, 5):
        t /= 100; x = 70 + 400 * t; y = 46 + 118 * t + 10 * math.sin(t * 9)
        holes.append((x, y, rnd.uniform(38, 50) + (10 if .3 < t < .75 else 0)))
    holes += [(470, 160, 58), (505, 175, 50), (300, 176, 36), (120, 95, 44), (180, 128, 36)]
    s += "".join(circle(x, y, r + 5, "#6e431c") for x, y, r in holes) + "".join(circle(x, y, r, cave) for x, y, r in holes)
    # Rock: rounded blocks.
    def rocks(*c): return "".join(rect(x - 2, y - 2, 25, 19, cave, rx=7) for x, y in c) + "".join(rect(x, y, 21, 15, cream, rx=5.500) for x, y in c) + "".join(rect(x + 3, y + 10.5, 15, 2.6, "#cdb991", rx=1.3) for x, y in c)
    s += rocks((398, 210), (420, 210), (442, 210), (464, 210), (486, 210), (508, 210), (431, 226), (475, 226))
    def worm(x, y, c, edge, ring, eye, flip=1, turn=0):
        # A thick line for the body, a round head with a blunt snout, and rings.
        spine = "M-44 22C-34 38 -2 40 0 18V-6"
        def shape(c, w): return path(spine, stroke=c, stroke_width=25 + w, stroke_linecap="round") + circle(2, -8, 16 + w / 2, c) + circle(16, -1, 7.5 + w / 2, c)
        o = shape(edge, 9) + shape(c, 0)
        for d in ("M-12 13Q0 18 12 13", "M-13 22Q-3 28 8 32", "M-22 22Q-18 32 -18 43", "M-35 18Q-36 28 -39 38"): o += path(d, stroke=ring, stroke_width=2.6)
        o += circle(6, -12, 7, eye[0]) + circle(8.5, -11.5, 3.6, eye[1])
        return group(o, transform=f"translate({x} {y}) rotate({turn}) scale({flip} 1)")
    # The rope with the first worm.
    s += line(84, -12, 134, 94, amber, 3.6)
    # Rocket with its trail and the blast behind it.
    s += path("M198 98Q250 104 306 137L302 146Q250 118 196 110Z", red) + path("M222 104Q262 112 304 139L302 144Q262 122 222 108Z", amber)
    s += circle(196, 104, 11, red) + circle(196, 104, 6, amber)
    s += group(path("M-14 -7H6Q20 -5 24 0Q20 5 6 7H-14Z", cream) + poly([(-14, -7), (-22, -13), (-22, 13), (-14, 7)], red) + rect(2, -7, 4, 14, red), transform="translate(322 149) rotate(29)")
    s += group(worm(140, 108, cream, cave, "#c9a86e", ("#ffffff", cave), 1, 28))
    s += worm(446, 167, "#5b2a1c", red, red, (cream, cave), -1)
    # The bomb.
    s += circle(412, 112, 11, "#453229", stroke=cream, stroke_width=3) + path("M419 103q5 -8 12 -5", stroke=cream, stroke_width=3) + circle(433, 97, 4.4, amber)
    # Title, with bites taken out of it.
    rows = text_rows("BURROW"); q = 6.35; x = 498 - len(rows[0]) * q; y = 13
    bites = [(x + 46, y + 47, 9), (x + 108, y - 2, 8), (x + 150, y + 48, 11), (x + 212, y + 2, 7.5), (x + 268, y + 47, 9), (x - 1, y + 3, 6)]
    s += f'<mask id="bite">{rect(L, T, R - L, B - T, "#fff")}{"".join(circle(*b, "#000") for b in bites)}</mask>'
    s += group(path(cells(rows, x, y, q, 4.200), cave) + path(cells(rows, x, y, q), cream), mask="url(#bite)")
    w = 176
    s += rect(66, 199, w, 21, cave, rx=5) + sans("DIG. SWING. SHOOT.", 66 + w / 2, 214.5, 10.5, cream, "middle")
    return s


def perigee():
    navy, sun, sun2, coral, white = "#0e1230", "#ffb02e", "#ffd873", "#ff5f56", "#fbf4e6"
    s = rect(L, T, R - L, B - T, navy)
    cx, cy, r = 262, 74, 41
    s += circle(cx, cy, 104, "#161c47") + circle(cx, cy, 78, "#222a5e")
    # Planets on a dotted arc.
    s += path(f"M70 110A212 150 0 0 1 480 104", stroke="#8c93c4", stroke_width=2.600, stroke_dasharray="0.1 9", stroke_linecap="round")
    s += circle(80, 86, 5.5, "#c9b8a0") + circle(118, 40, 8.5, "#f0c98c") + circle(168, 6, 9.5, "#5fa8d8") + circle(356, 5, 8, "#e0704a")
    # The sun: a disc, a ring and 12 rays.
    for k in range(12):
        a = math.radians(k * 30 + 15); s += line(cx + 54 * math.cos(a), cy + 54 * math.sin(a), cx + 67 * math.cos(a), cy + 67 * math.sin(a), sun, 6.5, stroke_linecap="round")
    s += circle(cx, cy, r, sun) + circle(cx, cy, r + 5.5, stroke=sun, stroke_width=2.6) + circle(cx - 6, cy - 7, 27, sun2)
    # The way of the ball: under the sun, and out to Saturn.
    p0, p1, p2, p3 = (158, 150), (238, 172), (352, 160), (408, 74)
    def bez(t): return tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d for a, b, c, d in zip(p0, p1, p2, p3))
    def ribbon(width, t0):
        l, r_ = [], []
        for i in range(41):
            t = t0 + (1 - t0) * i / 40; x, y = bez(t); x1, y1 = bez(min(1, t + .01)); x2, y2 = bez(t - .01)
            d = math.hypot(x1 - x2, y1 - y2); w = width * (i / 40) ** .8
            l.append((x - (y1 - y2) / d * w, y + (x1 - x2) / d * w)); r_.append((x + (y1 - y2) / d * w, y - (x1 - x2) / d * w))
        return l + r_[::-1]
    s += poly(ribbon(15, 0), coral) + poly(ribbon(9, .12), sun) + poly(ribbon(4, .3), white)
    # Saturn.
    sx, sy = 464, 40
    ring = f"M{sx - 38} {sy}A38 10 0 0 0 {sx + 38} {sy}"
    s += group(path(f"M{sx - 38} {sy}A38 10 0 0 1 {sx + 38} {sy}", stroke=white, stroke_width=4.5) + circle(sx, sy, 21, "#e9b86a") + path(f"M{sx - 20} {sy - 7}Q{sx} {sy - 1} {sx + 20} {sy - 7}", stroke="#c98d45", stroke_width=5)
               + path(ring, stroke=navy, stroke_width=9) + path(ring, stroke=white, stroke_width=4.5), transform=f"rotate(-18 {sx} {sy})")
    # The ball.
    bx, by = 410, 72
    s += circle(bx, by, 22, navy) + circle(bx, by, 19, "url(#chrome)") + ellipse(bx - 6, by - 8, 5.5, 4, "#ffffff", transform=f"rotate(-35 {bx - 6} {by - 8})")
    # Flipper, from the pivot to the tip.
    x0, y0, r0, x1, y1, r1 = 88, 192, 17, 160, 166, 9
    def bar(r0, r1, c):
        a = math.atan2(y1 - y0, x1 - x0); b = math.acos((r0 - r1) / math.hypot(x1 - x0, y1 - y0))
        q = [(x0 + r0 * math.cos(a - b), y0 + r0 * math.sin(a - b)), (x1 + r1 * math.cos(a - b), y1 + r1 * math.sin(a - b)), (x1 + r1 * math.cos(a + b), y1 + r1 * math.sin(a + b)), (x0 + r0 * math.cos(a + b), y0 + r0 * math.sin(a + b))]
        return poly(q, c) + circle(x0, y0, r0, c) + circle(x1, y1, r1, c)
    s += bar(20, 12, coral) + bar(14, 6.5, white) + circle(x0, y0, 5.5, navy)
    # Title.
    rows = text_rows("PERIGEE"); q = 5.5; x = 494 - len(rows[0]) * q; y = 169
    s += path(cells(rows, x, y, q, 3.2), navy) + path(cells(rows, x, y, q), white) + sans("PINBALL AROUND THE SUN", 494, 220.5, 9, sun, "end")
    return s


CHROME = '<radialGradient id="chrome" cx=".36" cy=".32" r=".75"><stop offset="0" stop-color="#fff"/><stop offset=".45" stop-color="#c5cbdb"/><stop offset=".8" stop-color="#6b7396"/><stop offset="1" stop-color="#ffb02e"/></radialGradient>'

LABELS = [("plumb", "Plumb Bob", plumb, "1", ""), ("shrike", "Shrike", shrike, "1", ""), ("tetris", "Tetris", tetris, "1-2", ""), ("pong", "Pong", pong, "1-2", ""),
          ("fold", "Fold", fold, "1", ""), ("burrow", "Burrow", burrow, "1-2", ""), ("perigee", "Perigee", perigee, "1-4", CHROME)]


# --- Output ------------------------------------------------------------------

def chrome(html, out, *args):
    exe = next(p for p in ("C:/Program Files/Google/Chrome/Application/chrome.exe", "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe") if Path(p).exists())
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:
        page = Path(d, "page.html"); page.write_text("<!DOCTYPE html><meta charset=utf-8>" + html, encoding="utf-8")
        subprocess.run([exe, "--headless=new", "--disable-gpu", f"--user-data-dir={d}/profile", "--hide-scrollbars", *args, page.as_uri()], check=True, capture_output=True, timeout=120)
    if not Path(out).exists(): sys.exit(f"{out} was not written")


def image(svg): return "data:image/svg+xml;base64," + base64.b64encode(svg.encode()).decode()


def finish(k, svgs, scale):
    """HTML with the label as it looks when it is cut out."""
    return (f'<div style="width:{51 * scale}px;height:{23 * scale}px;border-radius:{scale}px;overflow:hidden;position:relative">'
            f'<img src="{image(svgs[k])}" style="position:absolute;left:{-scale}px;top:{-scale}px;width:{53 * scale}px;height:{25 * scale}px"></div>')


def write_overview(svgs, out, scale=14):
    """All labels on the colour of the cartridge."""
    out.unlink(missing_ok=True)
    chrome(f'<body style="margin:0;padding:40px;box-sizing:border-box;background:#4d6f8f;display:grid;grid-template-columns:repeat(2,{51 * scale}px);gap:36px">' + "".join(finish(k, svgs, scale) for k in svgs),
           out, f"--screenshot={out}", f"--window-size={102 * scale + 116},{92 * scale + 188}")


def write_sheet(svgs, out):
    """Two of each on A4, with bleed and cut marks."""
    items = ""
    for i, k in enumerate(svgs):
        for c in range(2):
            x, y = 40 + c * 72, 16 + i * 36
            items += f'<img src="{image(svgs[k])}" style="left:{x - 1}mm;top:{y - 1}mm;width:53mm;height:25mm">'
            for mx in (x, x + 51):
                for my in (y - 6, y + 25): items += f'<i style="left:{mx - .05}mm;top:{my}mm;width:.1mm;height:4mm"></i>'
            for my in (y, y + 23):
                for mx in (x - 6, x + 53): items += f'<i style="left:{mx}mm;top:{my - .05}mm;width:4mm;height:.1mm"></i>'
    items += '<i style="left:80mm;top:276mm;width:50mm;height:.3mm"></i><p style="left:55mm;top:277mm;width:100mm">50 mm. Print at 100 %. Cut to 51 x 23 mm, corners 1 mm.</p>'
    out.unlink(missing_ok=True)
    chrome("<style>@page{size:A4;margin:0}body{margin:0;height:296mm;position:relative;overflow:hidden}img,i,p{position:absolute}i{background:#000}p{margin:0;font:7pt sans-serif;text-align:center}*{print-color-adjust:exact}</style>" + items,
           out, f"--print-to-pdf={out}", "--no-pdf-header-footer")


def main():
    svgs = {key: label(name, draw(), players, defs) for key, name, draw, players, defs in LABELS}
    for k, svg in svgs.items():
        (HERE / f"{k}.svg").write_text(svg, encoding="utf-8", newline="\n")
        out = HERE / f"{k}.png"; out.unlink(missing_ok=True)
        chrome(f'<body style="margin:0;background:transparent">{finish(k, svgs, 24)}', out, f"--screenshot={out}", "--window-size=1224,552", "--default-background-color=00000000")
    write_overview(svgs, HERE / "overview.png")
    write_sheet(svgs, HERE / "sheet.pdf")


if __name__ == "__main__": main()
