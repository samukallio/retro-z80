"""The table of PERIGEE: walls, targets, sensors, lights and decoration.

Coordinates are in pixels, y down.  The game builds everything from these points when it starts,
see setup.asm.  Walls are chains of points.  They have only one side: the ball is to the left when
going from one point to the next.  Shapes that are mirrored are only listed for the left half.
"""
import math

BALL = 5                            # Radius
MIRROR = 240                        # The playfield is symmetrical, except for the lane of the plunger.

# Kinds, see physics.asm.
CIRCLE, SENSOR, ONE_WAY = 1, 2, 32
WALL, RUBBER, SLING, BUMPER, TARGET, _, OUTER = (i << 2 for i in range(7))

# Events, see game.asm.  The right one of a pair has the next number.
EV_BUMPER, EV_SLING, EV_TARGET, EV_LANE, EV_ORBIT, EV_INLANE, EV_OUTLANE, EV_HOLE = 1, 4, 6, 12, 15, 17, 19, 21


def arc(cx, cy, r, a, b, n):
    """n + 1 points from angle a to b, in degrees, counterclockwise from the right."""
    return [(round(cx + r * math.cos(math.radians(a + (b - a) * i / n))),
             round(cy - r * math.sin(math.radians(a + (b - a) * i / n)))) for i in range(n + 1)]


FACE = (70, 190), (38, 240)         # The targets are in front of this wall.
island = [(32, 232), *arc(98, 98, 66, 180, 101, 7), *arc(98, 98, 62, 101, 180, 6), (36, 168), *FACE, (32, 232)]
hood = [(109, 236), (104, 236), (104, 218), (120, 204)]
hood_inside = [(120, 220), (109, 220), (109, 236)]
guide = [(24, 349), (26, 353), (26, 406), (73, 442), (71, 447), (22, 410), (22, 353), (24, 349)]
sling = [(74, 419), (42, 394), (42, 352)]
sling_front = [(42, 352), (74, 419)]
post = [(108, 35), (110, 38), (110, 58), (108, 60), (107, 58), (107, 38), (108, 35)]
wall = [(8, 152), (8, 288), (20, 320), (8, 338), (8, 428), (72, 504)]
top = [(250, 504), (250, 300), *arc(160, 98, 90, 0, 90, 10), *arc(98, 98, 90, 90, 180, 10), (8, 152)]
divider = [(232, 152), (234, 149), (236, 152), (236, 330), (236, 504)]
gate = [(235, 148), (250, 128)]
bumpers = (88, 104), (120, 146)     # And the mirrored first one.

# Left flipper: pivot, length, radius at both ends, angles at rest and up (down is positive), steps between them.
PIVOT, LENGTH, R1, R2, REST, UP, STEPS = (78, 452), 34, 5, 3.9, 28, -26, 12


def target_bars():
    """The fronts of the three targets on the left."""
    (x0, y0), (x1, y1) = FACE
    l = math.hypot(x1 - x0, y1 - y0); dx, dy = (x1 - x0) / l, (y1 - y0) / l
    return [[(round(x0 + dx * t + dy * 4), round(y0 + dy * t - dx * 4)) for t in (a, a + 16)] for a in (3.5, 21.5, 39.5)]


def corners(points):
    """The points of a chain where a ball can touch only the point."""
    out = []; closed = points[0] == points[-1]; n = len(points) - closed
    for i in range(0 if closed else 1, n if closed else n - 1):
        (ax, ay), (bx, by), (cx, cy) = points[(i - 1) % n], points[i], points[(i + 1) % n]
        ux, uy, vx, vy = bx - ax, by - ay, cx - bx, cy - by
        if (ux * vy - uy * vx) / (math.hypot(ux, uy) * math.hypot(vx, vy)) > .2: out.append((bx, by))
    return out


# Shapes: kind, points, mirrored?, drawn?, event, and how much is added for the mirrored one.
def chain(points, mirrored=True, kind=WALL, event=0): return kind, points, mirrored, True, event, 1


bars = target_bars()
symmetrical = [(TARGET, b, True, False, EV_TARGET + 2 * i, 1) for i, b in enumerate(bars)] + [
    chain(island), chain(hood), chain(hood_inside), chain(guide), chain(sling, kind=RUBBER),
    chain(sling_front, kind=SLING, event=EV_SLING), chain(post), chain(wall, kind=OUTER),
    (CIRCLE, corners(island) + corners(hood) + [(120, 204), (109, 236)], True, False, 0, 0),
    (CIRCLE, corners(guide) + corners(sling + sling[:1]), True, False, 0, 0), (CIRCLE, corners(post), True, False, 0, 0),
    (CIRCLE | BUMPER, bumpers[:1], True, False, EV_BUMPER, 1), (CIRCLE | BUMPER, bumpers[1:], False, False, EV_BUMPER + 2, 0),
    # Rectangles that notice the ball.
    (SENSOR, [(87, 48), (106, 56)], True, False, EV_LANE, 2), (SENSOR, [(111, 48), (129, 56)], False, False, EV_LANE + 1, 0),
    (SENSOR, [(9, 136), (31, 144)], True, False, EV_ORBIT, 1),
    (SENSOR, [(27, 376), (41, 384)], True, False, EV_INLANE, 1),
    (SENSOR, [(9, 384), (21, 392)], True, False, EV_OUTLANE, 1),
    (SENSOR, [(110, 224), (130, 230)], False, False, EV_HOLE, 0)]
others = [chain(top, False, OUTER), chain(divider, False), chain(gate, False, ONE_WAY), (CIRCLE, corners(divider), False, False, 0, 0)]

# --- Decoration --------------------------------------------------------------

SUN = (120, 392)
PLANETS = [(round(SUN[0] + 92 * math.cos(math.radians(142 - i * 104 / 7))), round(SUN[1] - 92 * math.sin(math.radians(142 - i * 104 / 7))))
           for i in range(8)]
PLANET_R = [4, 5, 6, 5, 9, 7, 7, 6]
FACTORS = [(76, 372), (100, 349), (140, 349), (164, 372)]
rays = [[(round(SUN[0] + r * math.cos(math.radians(a))), round(SUN[1] - r * math.sin(math.radians(a)))) for r in (18, 25)]
        for a in range(90, 271, 30)]
symmetrical += [(WALL, r, False, "only", 0, 0) for r in rays]
sx, sy = PLANETS[5]
others += [(WALL, r, False, "only", 0, 0) for r in ([(sx + 13, sy - 2), (sx + 8, sy - 1)], [(sx - 8, sy + 2), (sx - 13, sy + 3)])]
dots = [(round(SUN[0] + r * math.cos(math.radians(a))), round(SUN[1] - r * math.sin(math.radians(a))))
        for r, angles in ((92, [148, 154, *(142 - (i + f) * 104 / 7 for i in range(3) for f in (.37, .63))]),) for a in angles]

# Seeds of patterns: column, first row, number of rows, direction.  Every row is filled up to the first white pixel.
fills_symmetrical = [(38, 174, 60, 1), (44, 362, 32, 1)]
fills = [(0, 0, 502, 1), (255, 0, 502, -1), (231, 432, 70, -1)]

# Discs that are drawn once: radius, position, only a ring?
rings = [(13, *c, 1) for c in (bumpers[0], (152, 104), bumpers[1])] + [(12, *c, 1) for c in (bumpers[0], (152, 104), bumpers[1])]
rings += [(5, *c, 1) for c in (bumpers[0], (152, 104), bumpers[1])]
rings += [(4, x, 50, 1) for x in (97, 120, 143)] + [(r, *c, 1) for r, c in zip(PLANET_R, PLANETS)]
rings += [(7, 120, 487, 1), (7, 120, 229, 1), (13, *SUN, 1), (10, *SUN, 0), (1, *PIVOT, 0), (1, 239 - PIVOT[0], PIVOT[1], 0)]

ARROW, BAR, BAR_RIGHT = 14, 15, 16  # Other shapes: see setup.asm.
lights = [(2, x, 50) for x in (97, 120, 143)] + [(r - 2, *c) for r, c in zip(PLANET_R, PLANETS)] + [(7, *c) for c in FACTORS]
lights += [(ARROW, 120, 242), (ARROW, 20, 254), (ARROW, 220, 254), (5, 120, 487)]
for (x0, y0), (x1, y1) in bars: lights += [(BAR, x0 - 2, y0), (BAR_RIGHT, 239 - x0 + 2, y0)]
lights += [(9, *c) for c in (bumpers[0], (152, 104), bumpers[1])] + [(5, 50, 387), (5, 189, 387)]


def flipper(angle):
    """The first row, and the first and last pixel of every row of the left flipper."""
    a = math.radians(angle); c, s = math.cos(a), math.sin(a); rows = {}
    for y in range(400, 500):
        for x in range(60, 130):
            dx, dy = x + .5 - PIVOT[0], y + .5 - PIVOT[1]; t = min(1, max(0, (dx * c + dy * s) / LENGTH))
            if math.hypot(dx - t * LENGTH * c, dy - t * LENGTH * s) < R1 + (R2 - R1) * t: rows.setdefault(y, []).append(x)
    return min(rows), [(min(r), max(r)) for _, r in sorted(rows.items())]
