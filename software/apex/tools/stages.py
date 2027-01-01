"""The stages: their tracks, and everything else that is different."""
from convert import db


class Stage:
    """track is a list of parts: two characters for the curve, from -7 (left) to +7, one for the length, from
    2 to 5 times 10 blocks, and a u or d if the road goes up or down.  The curve and the hill change
    slowly from one part to the next."""
    def __init__(s, name, seconds, scenery, trucks, rivals, track):
        s.name, s.seconds, s.scenery, s.trucks, s.rivals = name, seconds, scenery, trucks, rivals
        s.track = [(int(t[:2]), int(t[2]), t[3:]) for t in track.split()]
        s.length = sum(n * 10 for _, n, _ in s.track)
        assert all(-7 <= c <= 7 and 2 <= n <= 5 and h in ("", "u", "d") for c, n, h in s.track)
        assert all(s.bytes()[:-1]), "+02 is the same as the end of the track"

    def bytes(s): return [(c & 15) << 4 | {"": 0, "u": 4, "d": 8}[h] | n - 2 for c, n, h in s.track] + [0]


TREES, POSTS = 1, 0
STAGES = [
    Stage("HARBOUR", 42, POSTS, 2, 47, "+05 +24 +03 -34 +04 +44 +03 -43 +04 +33 -33 +04u +03d +54 +05 -24 +05 +03"),
    Stage("PINE HILLS", 40, TREES, 2, 49, "+05 +03u +03d +34 +03u -43d +03 +03u +03d +54 -33u +03d -54 +03u +43d +04 +34 +05 +03"),
    Stage("CANYON", 42, POSTS, 3, 51, "+04 +54 -52 +54 +03d -64 +03u +63 +03 -43u +43d -43u +43d +04 -64 +03 +64 -33 +05 +03"),
    Stage("HIGH PASS", 44, TREES, 3, 53, "+04u +43u -53u +63 +03d -63d +03u +53u -62 +63d +03d -54 +03u +74 -73 +04d +44u -44d +05 +03"),
    Stage("LAST LIGHT", 46, POSTS, 4, 55, "+04 -44 +63u -63d +73 +03u +03d -74 +53u -53d +05 +73 -73 +73 +03u +64d -64 +34 +05 +03"),
]


def data():
    """For every stage: its name, seconds, kind of scenery, trucks, speed of the rivals, blocks, and the track."""
    out = ["STAGES:             equ %d" % len(STAGES), "stage_table:"] + ["    dw stage_%d" % (i + 1) for i in range(len(STAGES))]
    for i, s in enumerate(STAGES):
        out += ["stage_%d:" % (i + 1), '    db "%s"' % s.name.ljust(10), "    db %d, %d, %d, %d" % (s.seconds, s.scenery, s.trucks, s.rivals)]
        out += ["    dw %d" % s.length, db(s.bytes())]
    return out
