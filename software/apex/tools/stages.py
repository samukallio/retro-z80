"""The stages: their tracks, and everything else that is different."""
from convert import db
import art


class Stage:
    """track is a list of parts: two characters for the curve, from -7 (left) to +7, one for the length, from
    2 to 5 times 10 blocks, and a u or d if the road goes up or down.  The curve and the hill change
    slowly from one part to the next.  scenery has the kind of most objects, and of the others.  grip is the
    change of the steering per frame.  ground has the bytes for even and odd rows: of the dark blocks, the
    bright ones, and the bright ones that are far away."""
    def __init__(s, name, seconds, trucks, truck, rivals, scenery, moon, song, ground, track, grip=40):
        s.name, s.seconds, s.trucks, s.truck, s.rivals, s.scenery = name, seconds, trucks, truck, rivals, scenery
        s.moon, s.song, s.ground, s.grip = moon, song, ground, grip
        s.track = [(int(t[:2]), int(t[2]), t[3:]) for t in track.split()]
        s.length = sum(n * 10 for _, n, _ in s.track)
        assert all(-7 <= c <= 7 and 2 <= n <= 5 and h in ("", "u", "d") for c, n, h in s.track)
        assert all(s.bytes()[:-1]), "+02 is the same as the end of the track"

    def bytes(s): return [(c & 15) << 4 | {"": 0, "u": 4, "d": 8}[h] | n - 2 for c, n, h in s.track] + [0]

    def styles(s):
        """The ground for all styles of a row, see road.asm."""
        dark, bright, sparse = s.ground[:2], s.ground[2:4], s.ground[4:]
        return dark * 3 + [0, 0] + bright * 5 + sparse * 2 + [0, 0]


STAGES = [
    Stage("HARBOUR", 42, 2, "TRUCK", 47, ("LAMP", "CONTAINERS"), "full", "harbour", [0, 0, 0, 0x55, 0, 0x55],
          "+05 +24 +03 -34 +04 +44 +03 -43 +04 +33 -33 +04u +03d +54 +05 -24 +05 +03"),
    Stage("PINE HILLS", 40, 2, "TANKER", 49, ("TREE", "POST"), "crescent", "pines", [0, 0, 0x11, 0x44, 0, 0x44],
          "+05 +03u +03d +34 +03u -43d +03 +03u +03d +54 -33u +03d -54 +03u +43d +04 +34 +05 +03"),
    Stage("CANYON", 43, 3, "TANKER", 51, ("CACTUS", "ROCK"), "waning", "canyon", [0, 0x10, 0x55, 0xAA, 0, 0xAA],
          "+04 +54 -52 +54 +03d -64 +03u +63 +03 -43u +43d -43u +43d +04 -64 +03 +64 -33 +05 +03"),
    Stage("HIGH PASS", 44, 3, "TRUCK", 53, ("SNOWTREE", "POLE"), "half", "pass", [0x11, 0x44, 0xEE, 0xBB, 0x55, 0xAA],
          "+04u +43u -53u +63 +03d -63d +03u +53u -62 +63d +03d -54 +03u +74 -73 +04d +44u -44d +05 +03", grip=28),
    Stage("LAST LIGHT", 46, 4, "BUS", 55, ("TOWER", "SIGN"), "sun", "city", [0, 0, 0xCC, 0x33, 0, 0x33],
          "+04 -44 +63u -63d +73 +03u +03d -74 +53u -53d +05 +73 -73 +73 +03u +64d -64 +34 +05 +03"),
]
MOONS = ["full", "crescent", "waning", "half", "sun"]


def data():
    """For every stage: its name, everything that is copied to the variables (see apex.asm), and the track."""
    out = ["STAGES:             equ %d" % len(STAGES), "stage_table:"] + ["    dw stage_%d" % (i + 1) for i in range(len(STAGES))]
    for i, s in enumerate(STAGES):
        out += ["stage_%d:" % (i + 1), '    db "%s"' % s.name.ljust(10), "    db %d, %d, %d" % (s.seconds, s.trucks, s.rivals)]
        out += ["    db " + ", ".join("KIND_" + k for k in (s.truck, *s.scenery)), "    dw %d, %d" % (s.grip, s.length)]
        out += ["    dw song_%s, skyline_%d, ground_%d, moon_%s" % (s.song, i + 1, i + 1, s.moon), db(s.bytes())]
        out += ["ground_%d:" % (i + 1), db(s.styles())]
    for m in MOONS: out += ["moon_%s:" % m, "    db 2, 24", db(art.pack(art.moon(m)).tobytes())]
    return out


def skylines():
    """Every row must be in one page."""
    out = ["    ds 255 & (0 - $)"]
    for i, s in enumerate(STAGES): out += ["skyline_%d:" % (i + 1), db(art.pack(art.skyline(s.name)).tobytes())]
    return out
