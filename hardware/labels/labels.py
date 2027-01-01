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


def apex():
    night, road, magenta, orange, red, pale, body = "#0b1026", "#1b2140", "#c2327a", "#ff8a2b", "#ff3b2f", "#eaf1ff", "#3d4a78"
    hor = 112
    s = rect(L, T, R - L, B - T, night) + rect(L, 50, R - L, 62, "#171a40") + rect(L, 80, R - L, 32, "#2b1f50")
    rnd = random.Random(6)
    for _ in range(26): s += circle(rnd.uniform(60, 505), rnd.uniform(0, 70), rnd.uniform(.7, 1.5), pale)
    # The sun, with stripes that get wider.
    cx, cy, r = 408, 74, 58
    s += circle(cx, cy, r + 14, "#3a1f58") + clip("sun", circle(cx, cy, r, "#000"))
    s += group(rect(cx - r, cy - r, 2 * r, 2 * r, "url(#dusk)"), *[rect(cx - r, y, 2 * r, h, "#2b1f50") for y, h in ((62, 2.5), (72, 3.5), (82, 5), (93, 6.5))], clip_path="url(#sun)")
    # The city.
    x = L
    while x < R:
        w, h = rnd.choice((12, 16, 20, 25)), rnd.choice((7, 11, 15, 20, 26)) * (.6 if abs(x - cx) < 60 else 1)
        s += rect(x, hor - h, w + .5, h + 2, "#0e1230")
        for wy in range(int(hor - h + 3), hor - 3, 5):
            for wx in range(int(x + 3), int(x + w - 2), 5):
                if rnd.random() < .4: s += rect(wx, wy, 1.8, 2, "#ffc76a")
        x += w
    # The road: z is 0 at the horizon and 1 at the bottom.
    def mid(z): return 292 + 150 * (1 - z) ** 3.2
    def half(z): return 5 + 205 * z
    def y(z): return hor + 132 * z
    def strip(u0, u1, z0=0, z1=1, k=40):
        zs = [z0 + (z1 - z0) * i / k for i in range(k + 1)]
        return [(mid(z) + half(z) * u0, y(z)) for z in zs] + [(mid(z) + half(z) * u1, y(z)) for z in reversed(zs)]
    s += rect(L, hor, R - L, B - hor, "#10163a")
    for z0, z1 in ((.03, .07), (.12, .2), (.3, .45), (.65, .95)): s += rect(L, y(z0), R - L, y(z1) - y(z0), "#151d4a")
    s += poly(strip(-1.06, 1.06), pale) + poly(strip(-.98, .98), road)
    for z0, z1 in ((.02, .04), (.06, .1), (.15, .23), (.33, .48)): s += poly(strip(-.022, .022, z0, z1, 8), pale)
    # Sign at the outside of the curve.
    for x0 in (100, 138): s += rect(x0 - 2, 140, 4, 32, "#8f9ac4")
    s += rect(80, 112, 78, 34, INK, rx=3) + rect(83, 115, 72, 28, pale, rx=2)
    for k in (0, 22, 44): s += path(f"M{90 + k} 118h9l9 11l-9 11h-9l9 -11z", red)
    def car(x, yb, w, paint, light):
        """A boxy coupe from behind.  yb is where its wheels stand."""
        def c(*items): return group(*items, transform=f"translate({n(x)} {n(yb)}) scale({w / 100:.3f})")
        o = ellipse(0, 0, 54, 5, "#070a1a") + rect(-45, -16, 17, 17, "#05070f", rx=3) + rect(28, -16, 17, 17, "#05070f", rx=3)
        o += path("M-34 -37L-25 -61Q-24 -64 -20 -64H20Q24 -64 25 -61L34 -37Z", paint) + path("M-27 -39L-20 -58H20L27 -39Z", "#0a0f24") + path("M-20 -41L-14 -57H-4L-10 -41Z", "#39457a")
        o += path("M-50 -33Q-50 -39 -44 -39H44Q50 -39 50 -33V-11Q50 -8 46 -8H-46Q-50 -8 -50 -11Z", paint) + rect(-50, -38, 100, 3, "#ffffff", opacity=.45)
        o += rect(-46, -31, 92, 13, "#0a0f24", rx=2)
        for e in (-1, 1): o += rect(e * 29 - 15, -29.5, 30, 10, light, rx=1.5) + "".join(rect(e * 29 - 15 + k * 7.5 - .6, -29.5, 1.2, 10, "#0a0f24") for k in (1, 2, 3)) + rect(e * 29 - 13, -28, 26, 2, "#ffd0c0", opacity=.8)
        o += rect(-11, -29, 22, 9, "#ffe9b0", rx=1) + rect(-48, -14, 96, 5, "#0a0f24", opacity=.5) + rect(18, -8, 9, 4, "#9aa3c4", rx=1.5)
        return c(o)
    s += car(mid(.1) + 8, y(.1), 27, "#8d97c0", red)
    s += car(mid(.32) + 46, y(.33), 62, "#c9cfe4", red)
    for e in (-1, 1): s += poly([(262 + e * 48 - 15, 196), (262 + e * 48 + 15, 196), (262 + e * 74 + 22, B), (262 + e * 74 - 26, B)], red, opacity=.3)
    s += car(262, 217, 158, body, red)
    # Title: slanted, with stripes that get closer.
    letters = (path("M0 40L17 0H29L46 40H34L30 30H16L12 40ZM19.5 21H26.5L23 11Z", "F", fill_rule="evenodd"), path("M0 40V0H28Q40 0 40 12.500T28 25H12V40ZM12 9V16.500H25Q28 16.500 28 12.700T25 9Z", "F", fill_rule="evenodd"),
               path("M0 0H36V9H12V15.500H31V24H12V31H36V40H0Z", "F"), path("M0 0H14L23 13L32 0H46L30 20L46 40H32L23 27L14 40H0L16 20Z", "F"))
    word = "".join(group(l, transform=f"translate({x} 0)") for l, x in zip(letters, (0, 51, 97, 137)))
    stripes = "".join(rect(-30, a, 260, h, "#000") for a, h in ((26, 1.5), (30.5, 2), (35, 2.5)))
    s += f'<mask id="cut">{rect(-40, -10, 300, 70, "#fff")}{stripes}</mask>'
    def title(c, mask, **a): return group(group(word.replace('"F"', f'"{c}"'), **({"mask": "url(#cut)"} if mask else {})), **a)
    place = "translate(86 19) skewX(-16) scale(1.06 1.2)"
    s += group(title(night, False, stroke=night, stroke_width=7), title(magenta, True, transform="translate(3 2.5)"), title(pale, True), transform=place)
    s += sans("RACE THE NIGHT", 75, 90, 10.5, orange)
    return s


def belay():
    rock, rock2, rock3, rope, ink, snow = "#27305c", "#333f74", "#1b2247", "#fff2b0", "#141a38", "#fbf1e6"
    s = rect(L, T, R - L, B - T, "#f7b27a")
    for y, h, c in ((T, 60, "#5b5f9e"), (40, 32, "#9a72a0"), (70, 32, "#d98291"), (100, 36, "#f39a80")): s += rect(L, y, R - L, h, c)
    s += circle(404, 168, 50, "#ffd59a") + circle(404, 168, 36, "#fff0c9")
    # Peaks far away, with their light side on the left.
    def peak(x, y, w, c, d):
        h = B - y
        o = poly([(x - w, B), (x, y), (x + w, B)], c) + poly([(x, y), (x + w, B), (x + w * .12, B), (x + 7, y + h * .45), (x - 4, y + h * .25)], d)
        k = .3; return o + poly([(x - w * k, y + h * k), (x, y), (x + w * k, y + h * k), (x + w * k * .45, y + h * k * .72), (x + w * .05, y + h * k * 1.15), (x - w * .09, y + h * k * .75)], snow)
    s += peak(300, 128, 120, "#9d7fa8", "#7c6796") + peak(476, 112, 130, "#8a76a6", "#6b5f92") + peak(372, 158, 90, "#6d669a", "#565587")
    # The wall.
    edge = [(206, T), (198, 16), (212, 30), (196, 52), (190, 84), (204, 104), (196, 132), (172, 150), (178, 176), (152, 196), (158, B)]
    s += poly([(L, T)] + edge + [(L, B)], rock) + poly([(a - 16 - (i % 3) * 7, b) for i, (a, b) in enumerate(edge)] + edge[::-1], rock2)
    for d in ("M70 20L104 34L96 60", "M120 8L140 30L176 34", "M62 92L98 100L118 86L150 96", "M84 128L120 138L112 168", "M140 62L166 70", "M64 190L96 182L128 200", "M136 126L160 118"): s += path(d, stroke=rock3, stroke_width=3.4, stroke_linejoin="round", stroke_linecap="round")
    s += path("M188 20L214 16L226 24L216 34L192 36Z", "#f0a07f") + path("M192 36L216 34L226 24L222 36L200 42Z", ink)
    # A ledge for the one on the rope.
    s += poly([(446, 128), (R, 122), (R, 190), (498, 176), (478, 150), (452, 142)], rock) + poly([(446, 128), (R, 122), (R, 131), (450, 136)], "#f0a07f")
    def limb(d, c, w): return path(d, stroke=ink, stroke_width=w + 5, stroke_linecap="round", stroke_linejoin="round") + path(d, stroke=c, stroke_width=w, stroke_linecap="round", stroke_linejoin="round")
    def climber(coat, hat, arms, legs, body, head, look):
        o = "".join(limb(d, "#3a3350", 9) + circle(*e, 6.5, "#7a4a2c", stroke=ink, stroke_width=2) for d, e in legs)
        o += limb(arms[0][0], coat, 8.5) + limb(body, coat, 19) + circle(*head, 12, "#f6c9a0", stroke=ink, stroke_width=2.5)
        hx, hy = head
        o += path(f"M{hx - 13} {hy - 2}C{hx - 13} {hy - 19} {hx + 13} {hy - 19} {hx + 13} {hy - 2}Z", hat, stroke=ink, stroke_width=2.5) + circle(hx, hy - 16, 4, snow) + circle(hx + look, hy + 4, 1.9, ink)
        o += limb(arms[1][0], coat, 8.5)
        return o + "".join(circle(*e, 5, "#f6c9a0", stroke=ink, stroke_width=2) for _, e in arms)
    a, b = (232, 92), (352, 160)
    s += line(*a, *b, ink, 7) + line(*a, *b, rope, 3.6)
    s += climber("#e2402f", "#f7c948", [("M234 66L224 48L214 28", (213, 25)), ("M238 68L256 80L250 94", (249, 95))], [("M228 96L212 104L204 122", (203, 124)), ("M233 97L236 118L216 138", (213, 139))], "M237 70L231 90", (246, 50), 6)
    s += climber("#ffc62e", "#2f8f9d", [("M360 142L346 126L338 148", (337, 150)), ("M366 142L398 136L430 134", (434, 133))], [("M350 164L334 180L312 178", (309, 177)), ("M354 166L350 190L330 202", (327, 203))], "M364 145L353 160", (376, 124), 6)
    s += circle(*a, 4.5, rope, stroke=ink, stroke_width=2) + circle(*b, 4.5, rope, stroke=ink, stroke_width=2)
    rows = text_rows("BELAY"); q = 5.9; x = 494 - len(rows[0]) * q
    s += path(cells(rows, x, 16, q, 3.6), ink) + path(cells(rows, x, 16, q), snow)
    s += sans("TWO CLIMBERS, ONE ROPE", 494, 83, 9.5, ink, "end")
    return s


def crypt():
    dark, stone, stone2, bone, bone2, gold, gold2, hot = "#120f24", "#2a2450", "#1d1839", "#e6e8f2", "#a9aecb", "#c9a24a", "#8a6a2c", "#ff8a24"
    s = rect(L, T, R - L, B - T, stone2)
    # Wall of stones, and pillars.
    rnd = random.Random(2)
    for j in range(9):
        for i in range(-1, 13):
            s += rect(L + i * 42 + (j % 2) * 21, T + j * 19, 40, 17, rnd.choice((stone, "#251f47", "#2f2858")), rx=2)
    s += rect(L, T, R - L, B - T, "url(#gloom)")
    # The floor in perspective.
    hor, vx = 160, 300
    def at(u, d): return vx + u * (1 + d * 1.5), hor + 80 * d ** 1.25
    ds = (0, .2, .5, .95)
    s += rect(L, hor, R - L, B - hor, dark)
    for j, (a, b) in enumerate(zip(ds, ds[1:])):
        for i in range(-6, 6):
            u0, u1 = i * 34, (i + 1) * 34
            on = (i, j) in ((-1, 1), (0, 1), (-2, 1), (-1, 0), (-1, 2))
            q = [at(u0 + 1.5, a + .012), at(u1 - 1.5, a + .012), at(u1 - 1.5, b - .012), at(u0 + 1.5, b - .012)]
            s += poly(q, hot if on else ("#2b2450" if (i + j) % 2 else "#241e45"))
            if on:
                x, y = [sum(p[k] for p in q) / 4 for k in (0, 1)]; s += group(poly(q, "#ffc46b"), transform=f"translate({n(x)} {n(y)}) scale(.72) translate({n(-x)} {n(-y)})")
    # The king: a throne, a robe, a skull and a crown.
    k = 410
    s += path(f"M{k - 92} 200V34L{k - 74} 6L{k - 58} 30V{T}H{k + 58}V30L{k + 74} 6L{k + 92} 34V200Z", "#191431", stroke="#3b3369", stroke_width=3)
    s += path(f"M{k - 116} 250C{k - 114} 150 {k - 84} 106 {k - 40} 100H{k + 40}C{k + 84} 106 {k + 114} 150 {k + 116} 250Z", "#3d2c6b", stroke=dark, stroke_width=4)
    s += path(f"M{k - 32} 102H{k + 32}L{k + 22} 250H{k - 22}Z", dark) + rect(k - 4, 98, 8, 150, bone2)
    for i, w in enumerate((27, 26, 23, 19)):
        y = 116 + i * 17; s += mirror(k, path(f"M{k} {y}Q{k - w} {y - 4} {k - w} {y + 11}", stroke=bone, stroke_width=6, stroke_linecap="round"))
    for e in (-1, 1):
        s += path(f"M{k + e * 74} 122L{k + e * 92} 166L{k + e * 66} 186", stroke=dark, stroke_width=17, stroke_linecap="round", stroke_linejoin="round") + path(f"M{k + e * 74} 122L{k + e * 92} 166L{k + e * 66} 186", stroke=bone, stroke_width=9, stroke_linecap="round", stroke_linejoin="round")
        s += circle(k + e * 72, 117, 15, gold2, stroke=dark, stroke_width=3) + circle(k + e * 72, 115, 10, gold)
        for f in range(3): s += line(k + e * (66 - f * 7), 186, k + e * (62 - f * 8), 200, bone, 5.5, stroke_linecap="round")
    s += path(f"M{k - 40} 58C{k - 42} 20 {k + 42} 20 {k + 40} 58C{k + 40} 74 {k + 31} 76 {k + 27} 82V98H{k - 27}V82C{k - 31} 76 {k - 40} 74 {k - 40} 58Z", bone, stroke=dark, stroke_width=4)
    s += path(f"M{k + 20} 34C{k + 44} 40 {k + 42} 72 {k + 25} 82V96H{k + 14}V80C{k + 30} 68 {k + 30} 48 {k + 20} 34Z", bone2)
    for e in (-1, 1): s += path(f"M{k + e * 7} 60Q{k + e * 10} 50 {k + e * 29} 48Q{k + e * 33} 66 {k + e * 20} 70Q{k + e * 9} 70 {k + e * 7} 60Z", dark) + circle(k + e * 18, 60, 4.6, "#8fd8ff")
    s += path(f"M{k - 5} 79L{k} 69L{k + 5} 79Z", dark) + "".join(rect(k - 20 + i * 10 - 1.2, 85, 2.4, 13, dark) for i in range(5))
    s += path(f"M{k - 41} 41L{k - 48} 0L{k - 25} 18L{k - 15} -6L{k} 16L{k + 15} -6L{k + 25} 18L{k + 48} 0L{k + 41} 41Q{k} 29 {k - 41} 41Z", gold, stroke=dark, stroke_width=3.5, stroke_linejoin="round") + path(f"M{k - 41} 41Q{k} 29 {k + 41} 41L{k + 42} 33Q{k} 21 {k - 42} 33Z", gold2)
    for x, y in ((0, 25), (-26, 29), (26, 29)): s += circle(k + x, y, 3.6, "#7a2f56")
    # The knight, lit by the floor.
    x, y = 196, 212
    s += ellipse(x, y + 2, 26, 6, "#0b0918")
    o = rect(x - 13, y - 22, 11, 23, "#59608c", rx=3) + rect(x + 2, y - 22, 11, 23, "#7f86b3", rx=3) + rect(x - 15, y - 4, 14, 7, "#3a3f66", rx=3) + rect(x + 2, y - 4, 15, 7, "#3a3f66", rx=3)
    o += path(f"M{x - 12} {y - 54}L{x - 30} {y - 8}H{x - 6}L{x + 2} {y - 54}Z", "#a8324a")
    o += path(f"M{x - 15} {y - 52}H{x + 15}L{x + 13} {y - 18}H{x - 13}Z", "#8d95c4") + path(f"M{x + 5} {y - 52}H{x + 15}L{x + 13} {y - 18}H{x + 7}Z", "#ffb15c") + rect(x - 14, y - 27, 28, 5, "#4a3050")
    o += path(f"M{x - 15} {y - 58}V{y - 70}C{x - 15} {y - 88} {x + 15} {y - 88} {x + 15} {y - 70}V{y - 52}H{x - 15}Z", "#b9c0e4") + path(f"M{x + 8} {y - 81}C{x + 15} {y - 77} {x + 15} {y - 74} {x + 15} {y - 70}V{y - 52}H{x + 9}Z", "#ffc27a") + rect(x, y - 71, 16, 5, dark) + path(f"M{x - 2} {y - 83}C{x - 10} {y - 100} {x - 26} {y - 96} {x - 30} {y - 82}C{x - 20} {y - 88} {x - 10} {y - 84} {x - 2} {y - 80}Z", "#d9455c")
    sword = path(f"M{x + 32} {y - 62}L{x + 52} {y - 116}L{x + 54} {y - 128}L{x + 46} {y - 119}L{x + 25} {y - 65}Z", "#f4f6ff") + path(f"M{x + 32} {y - 62}L{x + 52} {y - 116}L{x + 54} {y - 128}L{x + 28.500} {y - 64}Z", "#ffc88a") + line(x + 18, y - 68, x + 39, y - 60, gold, 5, stroke_linecap="round") + line(x + 28, y - 63, x + 24, y - 52, gold2, 5, stroke_linecap="round")
    arm = path(f"M{x + 11} {y - 46}L{x + 23} {y - 40}L{x + 26} {y - 55}", stroke="#8d95c4", stroke_width=9, stroke_linecap="round", stroke_linejoin="round")
    s += group(o, sword, arm, stroke=dark, stroke_width=7, stroke_linejoin="round").replace('stroke="#8d95c4" stroke-width="9"', f'stroke="{dark}" stroke-width="16"') + o + arm + sword
    rows = text_rows("CRYPT"); q = 5.5
    s += path(cells(rows, 70, 16, q, 4), dark) + path(cells(rows, 70, 16, q), bone)
    s += sans("SEE THE NEXT BLOW", 71, 78, 9.5, hot)
    return s


def dispatch():
    night, panel, dim, amber, white, red, green, ink = "#0d1730", "#14213f", "#3c4f78", "#ffb83d", "#fff3d6", "#ff4b3a", "#43d68a", "#0a1020"
    s = rect(L, T, R - L, B - T, night)
    for x in range(L, R, 32):
        for y in range(T, B, 32): s += rect(x + 1, y + 1, 30, 30, panel, rx=2)
    def track(points, lit):
        d = "M" + "L".join(f"{x} {y}" for x, y in points)
        if lit: return path(d, stroke=amber, stroke_width=17, stroke_linejoin="round", opacity=.25) + path(d, stroke=amber, stroke_width=8.5, stroke_linejoin="round")
        return path(d, stroke=dim, stroke_width=8.5, stroke_linejoin="round") + path(d, stroke=night, stroke_width=3.4, stroke_linejoin="round")
    def sign(y, number, lit):
        c = amber if lit else dim
        return (rect(445, y - 21, 50, 42, amber, rx=9, opacity=.25) if lit else "") + rect(450, y - 17, 40, 34, c if lit else night, rx=5, stroke=c, stroke_width=3) + sans(number, 470, y + 10.5, 21, ink if lit else "#7f93c0", "middle")
    main, up, low = 149, 108, 190
    s += track([(L, low + 12), (190, low + 12), (202, low), (450, low)], False)
    s += track([(334, main), (372, low), (380, low)], False)
    s += track([(L, main), (300, main), (338, up), (450, up)], True) + track([(312, main), (450, main)], False)
    s += sign(up, "3", True) + sign(main, "4", False) + sign(low, "5", False)
    def train(x, y, number, c, edge, cars):
        """x is the nose of the first car."""
        o = path(f"M{x - 58} {y - 20}H{x - 18}L{x} {y - 5}V{y + 5}L{x - 18} {y + 20}H{x - 58}Z", c, stroke=edge, stroke_width=4, stroke_linejoin="round")
        o += sans(number, x - 35, y + 12, 24, edge, "middle") + circle(x - 12, y - 7, 2.6, red) + circle(x - 12, y + 7, 2.6, red)
        for i in range(cars):
            a = x - 114 - i * 54
            o += rect(a + 46, y - 4, 12, 8, edge) + rect(a, y - 17, 50, 34, c, rx=5, stroke=edge, stroke_width=4) + rect(a + 6, y - 5, 38, 10, edge, rx=2)
        return o
    s += train(262, main, "3", white, ink, 3)
    s += train(188, low + 12, "5", "#6f86b8", ink, 2)
    # The switch, and the frame around it.
    x, y = 306, main
    s += circle(x, y, 13.5, ink) + circle(x, y, 10.5, white) + circle(x, y, 4.5, red)
    for e in (-1, 1):
        for f in (-1, 1): s += path(f"M{x + e * 25} {y + f * 13}V{y + f * 25}H{x + e * 13}", stroke=white, stroke_width=4.5)
    s += circle(414, up - 15, 4.5, green) + circle(414, main - 15, 4.5, red) + circle(414, low - 15, 4.5, red)
    # The title is made of tracks.
    letters = {"D": "M0 0H11L18 7V21L11 28H0Z", "I": "M9 0V28", "S": "M18 4L14 0H4L0 4V10L4 14H14L18 18V24L14 28H4L0 24", "P": "M0 28V0H13L18 5V11L13 16H0", "A": "M0 28V8L8 0H10L18 8V28M0 17H18",
               "T": "M0 0H18M9 0V28", "C": "M18 5L13 0H5L0 5V23L5 28H13L18 23", "H": "M0 0V28M18 0V28M0 14H18"}
    at, word = 0, []
    for c in "DISPATCH": word.append((letters[c], at - (9 if c == "I" else 0))); at += 9 if c == "I" else 27
    def title(c, w): return group(*[path(d, transform=f"translate({a} 0)") for d, a in word], transform="translate(78 20) scale(2.02 1.78)", stroke=c, stroke_width=w, stroke_linejoin="round", stroke_linecap="square")
    s += title(ink, 10) + title(white, 6.4) + title("#c8862a", 1.7)
    s += sans("TRAINS NEVER STOP", 494, 223.5, 9.5, amber, "end")
    return s


def view(points, yaw, scale, x, y, far=14, eye=2.0):
    """Points of a model in metres, as they look from the front.  The gun points along z, and (x, y) is the middle at eye height."""
    c, d, out = math.cos(yaw), math.sin(yaw), []
    for a, h, b in points:
        u, v = a * c + b * d, -a * d + b * c; f = far / (far - v) * scale; out.append((x + u * f, y - (h - eye) * f))
    return out


def hulldown():
    ink, hill, hill2, steel, steel2, steel3, cream, dawn = "#0c1220", "#17223a", "#2c3c59", "#44587a", "#2a3853", "#5f769c", "#f6ead2", "#ff9a3d"
    s = rect(L, T, R - L, B - T, "#8fa3bd")
    for y, h, c in ((T, 42, "#54698c"), (26, 32, "#6f84a4"), (80, 24, "#b9b4b4"), (100, 18, "#e6b58a"), (114, 30, dawn)): s += rect(L, y, R - L, h, c)
    s += ellipse(330, 134, 120, 26, "#ffc069")
    # Hills far away, mist, and the mast.
    s += poly([(L, 128), (104, 104), (160, 104), (214, 132), (420, 134), (462, 112), (R, 112), (R, B), (L, B)], "#6d7f9e")
    s += path("M128 104V48M118 104L128 74L138 104M121 62H135M123 54H133", stroke="#40526f", stroke_width=3) + circle(128, 46, 3.4, "#ff5136")
    s += poly([(L, 146), (150, 126), (230, 142), (400, 140), (R, 130), (R, B), (L, B)], hill2)
    # The tank: only what shows above the ridge.
    yaw, k, x, y = math.radians(-32), 50, 340, 102
    def box(w, l, h0, h1): return view([(a * w * f, h, b * l * f) for h, f in ((h0, 1), (h1, .75)) for a, b in ((-1, 1), (1, 1), (1, -1), (-1, -1))], yaw, k, x, y)
    def faces(p, front, side): return poly([p[1], p[2], p[6], p[5]], side, stroke=ink, stroke_width=3, stroke_linejoin="round") + poly([p[0], p[1], p[5], p[4]], front, stroke=ink, stroke_width=3, stroke_linejoin="round")
    s += faces(box(1.1, 1.3, 1.1, 3), steel3, steel)
    p = box(1.1, 1.3, 1.375, 3)
    s += line(*p[4], *p[5], dawn, 3) + line(*p[5], *p[6], dawn, 3)
    (ax, ay), (bx, by), (hx, hy) = view([(0, 2.45, 1.05), (0, 2.45, 4.3), (.45, 3, -.2)], yaw, k, x, y)
    s += ellipse(hx, hy - 1, 19, 6, steel2, stroke=ink, stroke_width=3) + line(hx + 26, hy + 4, hx + 34, hy - 42, ink, 2)
    s += rect(ax - 17, ay - 17, 34, 34, steel2, rx=6, stroke=ink, stroke_width=3)
    s += line(ax, ay, bx, by, ink, 19, stroke_linecap="round") + line(ax, ay, bx, by, steel, 13, stroke_linecap="round") + line(ax + 1, ay - 4, bx + 1, by - 4, "#8ea4c6", 3, stroke_linecap="round")
    s += circle(bx, by, 13, ink) + circle(bx, by, 10.5, steel3) + circle(bx, by, 6.5, ink)
    # The ridge.
    ridge = [(L, 172), (150, 134), (430, 134), (R, 166)]
    s += poly(ridge + [(R, B), (L, B)], hill) + path("M" + "L".join(f"{a} {b}" for a, b in ridge), stroke=dawn, stroke_width=2.6)
    s += poly([(150, 134), (430, 134), (R, 232), (R, B), (L, B), (L, 226)], ink)
    # The title, with stripes that get closer to the ground.
    rows = text_rows("HULL DOWN"); q = 5.3; w = len(rows[0]) * q; x = 281 - w / 2; y = 150
    s += f'<mask id="cut">{rect(L, T, R - L, B - T, "#fff")}' + "".join(rect(L, y + v, R - L, h, "#000") for v, h in ((18, 1.6), (24, 1.8), (29, 2), (33.2, 2))) + "</mask>"
    s += group(path(cells(rows, x, y, q), cream), mask="url(#cut)") + sans("USE EVERY HILL", 281, 215, 10, dawn, "middle")
    return s


def negative():
    day, night, amber = "#f6ecd8", "#121a33", "#ffb020"
    mid = 115
    white = [(230, 121, 13), (249, 128, 16)]                 # Bites into the black, and into the white.
    black = [(56, 104, 21), (80, 110, 13)]
    far = [(330, 230, 16), (356, 222, 21), (386, 231, 15), (440, -2, 15), (468, 4, 22), (500, 10, 24)]
    def dark(c): return rect(L, mid, R - L, B - mid, c) + "".join(circle(*b, c) for b in black + far[3:])
    def light(c): return "".join(circle(*b, c) for b in white + far[:3])
    s = f'<mask id="neg">{rect(L, T, R - L, B - T, "#000")}{dark("#fff")}{light("#000")}</mask>'
    def both(draw): return draw(night) + group(draw(day), mask="url(#neg)")
    s += rect(L, T, R - L, B - T, day) + dark(night) + light(day)
    def figure(x, y, c, c2, flip, pose, mirrored=1):
        """A body with one big eye.  Its feet are at (x, y)."""
        legs = {"walk": "M-7 -24L-17 -12L-15 -3H-8M7 -24L15 -12L19 -3H26", "air": "M-8 -24L-20 -22L-25 -12M6 -24L10 -10L2 -4"}[pose]
        arms = {"walk": "M-16 -44L-26 -34", "air": "M-16 -44L-32 -38"}[pose]
        o = path(legs, stroke=c, stroke_width=9, stroke_linecap="round", stroke_linejoin="round") + path(arms, stroke=c, stroke_width=8.500, stroke_linecap="round") + rect(-17, -52, 34, 32, c, rx=12) + rect(-23, -94, 48, 46, c, rx=20)
        o += rect(2, -83, 20, 22, c2, rx=8) + circle(15, -71, 4.6, c)
        return group(o, transform=f"translate({x} {y}) scale({mirrored} {flip})")
    s += figure(118, mid, night, day, 1, "walk") + figure(176, mid + 5, day, night, -1, "air", -1)
    # Shots on their way, and the bulb.
    s += circle(160, 72, 5, night) + circle(178, 66, 3.6, night) + circle(128, 170, 5, day) + circle(110, 176, 3.6, day)
    # The title is inverted where it crosses the edge.
    rows = text_rows("NEGATIVE"); qx, qy = 3.95, 9.2; w = len(rows[0]) * qx
    d = cells(rows, 0, 0, 1, 0)
    s += both(lambda c: path(d, c, transform=f"translate({n(496 - w)} {n(mid - len(rows) * qy / 2)}) scale({qx} {qy})"))
    s += sans("YOUR AIR,", 496 - w, 58, 13, night) + sans("MY GROUND", 496, 184, 13, day, "end")
    bx, by = 270, 190
    s += circle(bx, by, 11, amber) + rect(bx - 5, by + 9, 10, 9, "#8d96b5", rx=1.500) + path(f"M{bx - 4} {by + 1}L{bx} {by - 4}L{bx + 4} {by + 1}", stroke=night, stroke_width=2)
    for a in range(0, 360, 45):
        if a != 90: s += line(bx + 16 * math.cos(math.radians(a)), by + 16 * math.sin(math.radians(a)), bx + 21 * math.cos(math.radians(a)), by + 21 * math.sin(math.radians(a)), amber, 2.6, stroke_linecap="round")
    return s


def ping():
    black, deep, cyan, pale, mid, red, amber = "#060b18", "#0a1428", "#7fe9f2", "#dffcff", "#2f7f96", "#ff4a38", "#ffb545"
    s = rect(L, T, R - L, B - T, black)
    cx, cy, r = 150, 146, 302
    s += circle(cx, cy, r, deep) + circle(cx, cy, r - 60, "#0b1a33") + circle(cx, cy, r - 130, "#0d2140")
    # Caves: lit where the ring has just passed, and fading behind it.
    rnd = random.Random(9)
    def wall(y0, amp, up):
        pts = [(x, y0 + amp * math.sin(x / 41) + amp * .6 * math.sin(x / 17 + 2) + rnd.uniform(-4, 4)) for x in range(L, R + 12, 12)]
        d = "M" + "L".join(f"{n(x)} {n(y)}" for x, y in pts)
        fill = path(d + f"V{T if up else B}H{L}Z", black)
        o = ""
        for (x0, y0_), (x1, y1_) in zip(pts, pts[1:]):
            q = math.hypot((x0 + x1) / 2 - cx, (y0_ + y1_) / 2 - cy) / r
            if q < 1: o += line(x0, y0_, x1, y1_, "#" + "".join(f"{round(a + (b - a) * q ** 3):02x}" for a, b in zip((22, 52, 76), (127, 233, 242))), 3 + 2 * q, stroke_linecap="round")
        return fill + o
    s += wall(8, 7, True) + wall(212, 8, False)
    # The ring.
    s += circle(cx, cy, r, stroke=cyan, stroke_width=13, opacity=.22) + circle(cx, cy, r, stroke=pale, stroke_width=4.2)
    # The hunter, lit up to the ring, and only a shadow behind it.
    hull = "M364 142C366 124 388 114 418 113H422L428 84H468L474 112H540V178H430C392 178 366 166 364 142Z"
    s += path(hull, "#0c1730", stroke="#16264a", stroke_width=3)
    s += clip("lit", circle(cx, cy, r + 2, "#000")) + clip("hull", path(hull, "#000"))
    s += group(path(hull, "#17395a", stroke=pale, stroke_width=7), clip_path="url(#lit)")
    s += line(450, 84, 450, 62, "#24406a", 5) + line(450, 63, 438, 63, "#24406a", 5)
    s += circle(390, 136, 7, black) + circle(390, 136, 4.8, red) + circle(390, 136, 11, red, opacity=.25)
    for x in (434, 458, 482): s += circle(x, 143, 5, "#1d3158")
    # The small submarine.
    s += path("M108 146C108 132 124 126 140 126H158C178 126 190 136 190 147S178 167 158 167H134C118 167 108 160 108 146Z", "#d7f6f8", stroke=black, stroke_width=3) + path("M108 148C110 162 120 167 134 167H158C178 167 190 159 190 147C170 158 132 158 108 148Z", "#6fb4c4")
    s += path("M134 127L139 108H160L165 127Z", "#d7f6f8", stroke=black, stroke_width=3) + path("M150 108V95H161", stroke="#d7f6f8", stroke_width=5)
    s += path("M108 146L92 132V161Z", "#6fb4c4", stroke=black, stroke_width=3) + line(88, 130, 88, 163, "#d7f6f8", 5, stroke_linecap="round")
    for x in (134, 152, 170): s += circle(x, 145, 6, black) + circle(x, 145, 4.2, amber)
    # A mine.
    mx, my = 306, 168
    for a in range(0, 360, 45): s += line(mx, my, mx + 20 * math.cos(math.radians(a)), my + 20 * math.sin(math.radians(a)), cyan, 4, stroke_linecap="round")
    s += circle(mx, my, 13, "#123252", stroke=cyan, stroke_width=3.6) + circle(mx - 4, my - 4, 3, pale)
    rows = text_rows("PING"); q = 6.6
    s += path(cells(rows, 194, 34, q, 4), black) + path(cells(rows, 194, 34, q), pale) + sans("THEY HEARD THAT", 195, 106, 10.5, cyan)
    return s


def sluice():
    earth, earth2, dark, water, water2, foam, metal, metal2, cream = "#6b4226", "#7f5230", "#1d120d", "#27b8e8", "#1590c9", "#dffaff", "#e9e1cc", "#a79c84", "#fbf0dc"
    s = rect(L, T, R - L, B - T, earth)
    rnd = random.Random(12)
    s += path(f"M{L} 96Q160 84 260 104T{R} 96V150Q400 166 280 152T{L} 160Z", earth2, opacity=.7) + path(f"M{L} 200Q200 184 330 206T{R} 196V{B}H{L}Z", "#573420")
    for _ in range(85):
        x, y, a = rnd.uniform(L, R), rnd.uniform(T, B), rnd.uniform(2, 5.5); s += ellipse(x, y, a * 1.35, a, rnd.choice(("#8d6139", "#553320", "#9a7048")))
    # The channels, as they were dug: straight, with corners.
    def dug(c, g, w=0): return "".join(rect(x - g, y - g, a + 2 * g, b + 2 * g, c, rx=2) for x, y, a, b in ((66, T, 46, 104), (66, 62, 184, 36), (214, 62, 36, 118), (214, 142, 236, 38), (384, 142, 112, 78), (120, 142, 100, 32)))
    s += dug("#3c2315", 5) + dug(dark, 0)
    # Water: one stream.
    def stream(c, g): return path("M89 24V84H226V168H418V214", stroke=c, stroke_width=g, stroke_linejoin="miter")
    s += path("M80 20H98V76H238V160H430V216H408V180H214V97H80Z", water) + path("M80 26H85V92H219V175H412V216H408V180H214V97H80Z", water2)
    s += path("M98 78H236V160H428", stroke=foam, stroke_width=3.6) + path("M93 30V70M230 96V150M423 168V200", stroke=foam, stroke_width=3, stroke_linecap="round", stroke_dasharray="16 9")
    for x, y, a in ((84, 80, 5), (96, 76, 4), (222, 162, 5), (234, 158, 4), (243, 161, 3), (106, 74, 3)): s += circle(x, y, a, foam)
    # The spring.
    s += rect(68, T, 42, 32, metal2, rx=4) + rect(72, T, 34, 28, metal, rx=3) + rect(77, 10, 24, 14, dark, rx=3) + rect(80, 15, 18, 20, water)
    # A closed gate in the channel to the left.
    s += rect(190, 139, 13, 38, metal2, rx=2) + rect(192, 141, 7, 34, metal, rx=1.5) + path("M191 144L202 172M202 144L191 172", stroke="#8a3a22", stroke_width=3)
    # The bucket, nearly full.
    x0, x1, y0, y1 = 390, 490, 172, 222
    s += rect(x0, 184, x1 - x0, y1 - 184, water) + rect(x0, 184, x1 - x0, 4, foam) + rect(x0, 206, x1 - x0, y1 - 206, water2) + ellipse(419, 186, 20, 5, foam) + circle(440, 180, 3, foam) + circle(402, 178, 2.6, foam)
    s += path(f"M{x0} {y0}V{y1}H{x1}V{y0}", stroke=dark, stroke_width=13, stroke_linejoin="round") + path(f"M{x0} {y0}V{y1}H{x1}V{y0}", stroke=metal, stroke_width=7.5, stroke_linejoin="round", stroke_linecap="round")
    rows = text_rows("SLUICE"); q = 5.5; x = 494 - len(rows[0]) * q
    s += path(cells(rows, x, 20, q, 4), dark) + path(cells(rows, x, 20, q), cream)
    s += rect(354, 74, 142, 20, dark, rx=5) + sans("DIG. POUR. FILL.", 425, 88.5, 9.5, "#7fe0fa", "middle")
    return s


DUSK = '<linearGradient id="dusk" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffc04a"/><stop offset=".4" stop-color="#ff7a3a"/><stop offset=".85" stop-color="#d12f7c"/></linearGradient>'
GLOOM = '<radialGradient id="gloom" cx=".72" cy=".4" r=".75"><stop offset="0" stop-color="#120f24" stop-opacity="0"/><stop offset="1" stop-color="#120f24" stop-opacity=".92"/></radialGradient>'
CHROME = '<radialGradient id="chrome" cx=".36" cy=".32" r=".75"><stop offset="0" stop-color="#fff"/><stop offset=".45" stop-color="#c5cbdb"/><stop offset=".8" stop-color="#6b7396"/><stop offset="1" stop-color="#ffb02e"/></radialGradient>'

LABELS = [("plumb", "Plumb Bob", plumb, "1", ""), ("shrike", "Shrike", shrike, "1", ""), ("tetris", "Tetris", tetris, "1-2", ""), ("pong", "Pong", pong, "1-2", ""),
          ("fold", "Fold", fold, "1", ""), ("burrow", "Burrow", burrow, "1-2", ""), ("perigee", "Perigee", perigee, "1-4", CHROME),
          ("apex", "Apex", apex, "1", DUSK), ("belay", "Belay", belay, "1-2", ""), ("crypt", "Crypt", crypt, "1", GLOOM), ("dispatch", "Dispatch", dispatch, "1-2", ""),
          ("hulldown", "Hull Down", hulldown, "1", ""), ("negative", "Negative", negative, "1-2", ""), ("ping", "Ping", ping, "1-2", ""), ("sluice", "Sluice", sluice, "1", "")]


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
    out.unlink(missing_ok=True); rows = (len(svgs) + 1) // 2
    chrome(f'<body style="margin:0;padding:40px;box-sizing:border-box;background:#4d6f8f;display:grid;grid-template-columns:repeat(2,{51 * scale}px);gap:36px">' + "".join(finish(k, svgs, scale) for k in svgs),
           out, f"--screenshot={out}", f"--window-size={102 * scale + 116},{rows * (23 * scale + 36) + 44}")


def write_sheet(svgs, out, rows=7):
    """Two of each on A4, with bleed and cut marks.  A page has up to 7 rows."""
    pages, keys = "", list(svgs)
    for p in range(0, len(keys), rows):
        items = ""
        for i, k in enumerate(keys[p:p + rows]):
            for c in range(2):
                x, y = 40 + c * 72, 16 + i * 36
                items += f'<img src="{image(svgs[k])}" style="left:{x - 1}mm;top:{y - 1}mm;width:53mm;height:25mm">'
                for mx in (x, x + 51):
                    for my in (y - 6, y + 25): items += f'<i style="left:{mx - .05}mm;top:{my}mm;width:.1mm;height:4mm"></i>'
                for my in (y, y + 23):
                    for mx in (x - 6, x + 53): items += f'<i style="left:{mx}mm;top:{my - .05}mm;width:4mm;height:.1mm"></i>'
        items += '<i style="left:80mm;top:276mm;width:50mm;height:.3mm"></i><p style="left:55mm;top:277mm;width:100mm">50 mm. Print at 100 %. Cut to 51 x 23 mm, corners 1 mm.</p>'
        pages += f"<section>{items}</section>"
    out.unlink(missing_ok=True)
    chrome("<style>@page{size:A4;margin:0}body{margin:0}section{height:296mm;position:relative;overflow:hidden;break-after:page}section:last-child{break-after:auto}img,i,p{position:absolute}i{background:#000}p{margin:0;font:7pt sans-serif;text-align:center}*{print-color-adjust:exact}</style>" + pages,
           out, f"--print-to-pdf={out}", "--no-pdf-header-footer")


def main():
    """Draws all labels, or only those that are named.  The overview and the sheet always have all of them."""
    svgs = {}
    for key, name, draw, players, defs in LABELS:
        svg = HERE / f"{key}.svg"
        if sys.argv[1:] and key not in sys.argv: svgs[key] = svg.read_text(encoding="utf-8"); continue
        svgs[key] = label(name, draw(), players, defs)
        svg.write_text(svgs[key], encoding="utf-8", newline="\n")
        out = HERE / f"{key}.png"; out.unlink(missing_ok=True)
        chrome(f'<body style="margin:0;background:transparent">{finish(key, svgs, 24)}', out, f"--screenshot={out}", "--window-size=1224,552", "--default-background-color=00000000")
    write_overview(svgs, HERE / "overview.png")
    write_sheet(svgs, HERE / "sheet.pdf")


if __name__ == "__main__": main()
