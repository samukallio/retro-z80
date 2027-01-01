"""The second table, EVENT HORIZON.  See table.py: the walls around it and the lower half are the same.

A black hole is in the middle of the upper half.  Balls near it are pulled towards it, see pull(), and
a satellite circles it.
"""
import math, random
import table as T
from table import *

HOLE = (120, 128)
WELL = 64                           # It pulls inside of a square of twice this size, and ...
WELL_RADIUS = 62                    # ... in this circle.
STRENGTH = 8000                     # Acceleration at a distance of 1 pixel, per step, in 1/2048 pixels.
PULL_LIMIT = 150
ORBIT = 38                          # Radius of the path of the satellite,
SATELLITE_R = 6                     # and its own.

EV_SATELLITE = EV_HOLE + 1

island = [(32, 232), (32, 150), (38, 142), (44, 150), *FACE, (32, 232)]
curve = arc(112, 62, 50, 98, 184, 8)        # Leads launched balls into an orbit.  Others can cross it from the outside.
bumpers = (44, 104), (120, 206)     # And the mirrored first one.

symmetrical = [(TARGET, b, True, False, EV_TARGET + 2 * i, 1) for i, b in enumerate(bars)] + [
    chain(island), chain(guide), chain(sling, kind=RUBBER), chain(sling_front, kind=SLING, event=EV_SLING), chain(wall, kind=OUTER),
    (CIRCLE, corners(island), True, False, 0, 0), (CIRCLE, corners(guide) + corners(sling + sling[:1]), True, False, 0, 0),
    (CIRCLE | BUMPER, bumpers[:1], True, False, EV_BUMPER, 1), (CIRCLE | BUMPER, bumpers[1:], False, False, EV_BUMPER + 2, 0),
    (SENSOR, [(9, 136), (31, 144)], True, False, EV_ORBIT, 1),
    (SENSOR, [(27, 376), (41, 384)], True, False, EV_INLANE, 1),
    (SENSOR, [(9, 384), (21, 392)], True, False, EV_OUTLANE, 1),
    (SENSOR, [(117, 125), (123, 131)], False, False, EV_HOLE, 0)]
others = [chain(top, False, OUTER), chain(divider, False), chain(gate, False, ONE_WAY), chain(curve, False, ONE_WAY),
          (CIRCLE, corners(divider) + curve[-1:], False, False, 0, 0)]

# --- Decoration --------------------------------------------------------------

TURNS = [(round(HOLE[0] + 50 * math.sin(math.radians(i * 45 + 22.5))), round(HOLE[1] - 50 * math.cos(math.radians(i * 45 + 22.5)))) for i in range(8)]


def decoration():
    """The edge of the well, gas that falls into the hole, and a galaxy on the lower half."""
    r = random.Random(4); out = set()
    for a in range(0, 360, 9): out.add((round(HOLE[0] + 62 * math.cos(math.radians(a))), round(HOLE[1] + 62 * math.sin(math.radians(a)))))
    for arm in range(2):
        for i in range(34):
            a = arm * math.pi + i * .13; d = 13 + i * .55
            out.add((round(HOLE[0] + d * math.cos(a)), round(HOLE[1] + d * math.sin(a))))
        for i in range(56):
            a = arm * math.pi + i * .1; d = 6 + i * .65 + r.gauss(0, .6 + i * .03)
            x, y = d * math.cos(a), .62 * d * math.sin(a)
            out.add((round(SUN[0] + x), round(SUN[1] + y)))
    for _ in range(40):
        a = r.random() * 2 * math.pi; d = abs(r.gauss(0, 5)); out.add((round(SUN[0] + d * math.cos(a)), round(SUN[1] + .7 * d * math.sin(a))))
    return sorted(out)


dots = decoration()
fills_symmetrical = [(38, 148, 86, 1), (44, 362, 32, 1)]
bumper_places = bumpers[0], (240 - bumpers[0][0], bumpers[0][1]), bumpers[1]
HITS = [(97, 318), (120, 314), (143, 318)]
rings = [(r, *c, 1) for c in bumper_places for r in (13, 12, 5)]
rings += [(4, *c, 1) for c in HITS] + [(4, *c, 1) for c in TURNS]
rings += [(9, *HOLE, 1), (7, 120, 232, 1), (4, 120, 232, 1), (7, 120, 487, 1), (1, *PIVOT, 0), (1, 239 - PIVOT[0], PIVOT[1], 0)]

lights = [(2, *c) for c in HITS] + [(2, *c) for c in TURNS] + [(7, *c) for c in FACTORS]
lights += [(6, *HOLE), (ARROW, 20, 254), (ARROW, 220, 254), (5, 120, 487)]
for (x0, y0), (x1, y1) in bars: lights += [(BAR, x0 - 2, y0), (BAR_RIGHT, 239 - x0 + 2, y0)]
lights += [(9, *c) for c in bumper_places] + [(5, 50, 387), (5, 189, 387)]


def pull():
    """Acceleration for cells of 4 x 4 pixels, right of and below the hole: 256 bytes for x, and for y."""
    out = [[], []]
    for j in range(16):
        for i in range(16):
            x, y = 4 * i + 2, 4 * j + 2; d = math.hypot(x, y)
            a = min(PULL_LIMIT, STRENGTH / d) * max(0, min(1, (WELL_RADIUS + 4 - d) / 8))
            out[0].append(round(a * x / d)); out[1].append(round(a * y / d))
    return out[0] + out[1]


def path():
    """128 positions of the satellite, clockwise from the top."""
    return [v for i in range(128) for v in (round(HOLE[0] + ORBIT * math.sin(i * math.pi / 64)), round(HOLE[1] - ORBIT * math.cos(i * math.pi / 64)))]
