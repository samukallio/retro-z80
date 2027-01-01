"""A player for the hunt against the computer, to compare its strengths.

  python tools/player.py [matches]

It knows the arena and where it is itself, and otherwise only what is on the screen.  It needs 25
frames to react, and does not listen to the engine.
"""
import random, sys
args = sys.argv[1:]; sys.argv = sys.argv[:1]
from test import *
from rules import way


class Player:
    def __init__(s, g, seed):
        s.g = g; s.r = random.Random(seed); s.start()

    def start(s):
        g = s.g; f = g.m.ram[0x6000:0x60F0].reshape(15, 16); s.free = {(x, y) for y in range(15) for x in range(16) if f[y, x] != 255}
        s.free -= {s.tile(*g.pos(i)) for i in g.find(MINE)}; s.seen = []; s.place = None; s.age = 999; s.goal = None; s.wait = 150

    def tile(s, x, y): return x >> 4, y - 16 >> 4

    def notice(s):
        g = s.g; at = None
        if g.get(1, "SEEN") >= 150: at = g.get(1, "SX"), g.get(1, "SY")
        elif g.get(1, "LOAD") >= 100 or g.get(1, "COOL") >= 80 or g.get(1, "HOLD") >= 55 or g.get(1, "TIMER") >= 20: at = g.pos(1)
        s.seen.append(at); s.age += 1
        if len(s.seen) > 25 and s.seen[-25] and s.age > 10: s.place = s.seen[-25]; s.age = 0; s.goal = None

    def buttons(s):
        g = s.g; s.notice(); x, y = g.pos(0); s.wait -= 1; b = 0
        if s.age < 50 and not g.get(0, "LOAD"):
            dx, dy = s.place[0] - x, s.place[1] - y; a, c = abs(dx), abs(dy); n = max(a, c)
            if 24 < n < 130 and (min(a, c) < 7 or abs(a - c) < 8):
                ux, uy = (0 if a < 7 and c > 7 else 1 if dx > 0 else -1), (0 if c < 7 and a > 7 else 1 if dy > 0 else -1)
                if all(s.tile(x + ux * k, y + uy * k) in s.free for k in range(0, n, 4)):
                    s.age = 999; s.goal = None
                    return B | (RIGHT if ux > 0 else LEFT if ux else 0) | (DOWN if uy > 0 else UP if uy else 0)
        if s.wait <= 0 and not g.get(0, "COOL") and s.age > 100: s.wait = s.r.randrange(250, 450); s.goal = None; b = A
        t = s.tile(x, y)
        if t not in s.free: t = min(s.free, key=lambda p: abs(p[0] * 16 + 8 - x) + abs(p[1] * 16 + 24 - y))
        if not s.goal or t == s.goal:
            near = min(s.free, key=lambda p: abs(p[0] * 16 + 8 - s.place[0]) + abs(p[1] * 16 + 24 - s.place[1])) if s.age < 200 else None
            s.goal = near if near and near != t and way(s.free, t, near) else s.r.choice(sorted(p for p in s.free if p != t and way(s.free, t, p)))
        # To the middle of the next tile, and of its own one first if it is too far to the side.
        path = way(s.free, t, s.goal); to = path[1] if len(path) > 1 else t; mx, my = t[0] * 16 + 8 - x, t[1] * 16 + 24 - y
        if abs(my) > 4 and to[1] == t[1] or abs(mx) > 4 and to[0] == t[0]: to = t
        vx, vy = (((g.get(0, k) | g.m.b(g.o(0, k), 1) << 8) + 0x8000 & 0xFFFF) - 0x8000 for k in ("VX", "VY"))
        dx, dy = to[0] * 16 + 8 - x - vx / 24, to[1] * 16 + 24 - y - vy / 24
        if g.get(0, "HOLD") >= 50: return b
        return b | (RIGHT if dx > 2 else LEFT if dx < -2 else 0) | (DOWN if dy > 2 else UP if dy < -2 else 0)


def rounds(level, seed, count):
    """How many rounds the player and the computer win, and how long they take."""
    g = Game(seed, 0, True, level); m = g.m; p = Player(g, seed); won = [0, 0, 0]; frames = last = 0
    while sum(won) < count:
        g.run(1, p.buttons() if g.type(0) else 0); frames += 1
        if frames - last > 9000: won[2] += 1; last = frames; p.goal = None      # Three minutes
        if m.b("end_timer") == 1:
            last = frames; g.playing = False; d = m.b("dead"), m.b("dead", 1); won[2 if all(d) else 0 if d[1] else 1] += 1
            m.poke("wins", 0); m.poke("wins", 0, 1); g.run(5); g.wait(); g.playing = True; p.start()
    return won, frames // count, g.errors(), g.clean()


if __name__ == "__main__":
    n = int(args[0]) if args else 30
    for level in 1, 2, 3: print("level %d: the player won %d, the computer %d, nobody %d, %d frames each.  %s" % (level, *(r := rounds(level, 11, n))[0], r[1], r[2]), flush=True)
