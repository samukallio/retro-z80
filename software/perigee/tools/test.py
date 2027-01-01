"""Automated tests for PERIGEE, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py play [seed] [n]  A bot plays n games, 1 by default
  Add "rom" to use the finished ROM image, and "horizon" for the second table.

All the time, the picture is compared with what should be there, and slow frames, stray memory
accesses, and balls that are stuck or inside of a wall are counted.
"""
import collections, math, random, sys
from play import *
import table as T1, table2 as T2

ROM = "rom" in sys.argv
TABLE = int("horizon" in sys.argv)
T = (T1, T2)[TABLE]
STATES = "none play plunger held".split()


def inside(points, x, y):
    r = False
    for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax: r = not r
    return r


mirror = lambda s: [(240 - x, y) for x, y in s]
SOLIDS = [T.island, mirror(T.island), T.guide, mirror(T.guide), T.sling, mirror(T.sling), T.divider[:3] + [(236, 504), (232, 504)]]
if not TABLE: SOLIDS += [T.post, mirror(T.post)]
OUTER = T.top[:-1] + T.wall + [(168, 504), (236, 504)]


class Game:
    def __init__(s, seed=1, players=1):
        s.m = new(seed, ROM); s.S = s.m.sym; s.r = random.Random(seed)
        s.frames = s.slow = s.glitches = s.wrong = s.walls = s.checks = 0; s.still = s.longest = 0; s.last = 0, 0; s.watch = False; s.late = 0
        s.bad = [False] * 3
        for _ in range(500 if ROM else 0): s.m.frame(0)
        while not s.m.b("title_time"): s.m.frame(0)
        for _ in range(20 + seed % 50): s.m.frame(0)
        if TABLE:
            s.m.frame(DOWN)
            for _ in range(90): s.m.frame(0)
            assert s.m.b("table_number") == 1
        for _ in range(players - 1): s.run(1, RIGHT); s.run(2)
        s.run(1, START); s.run(4); s.watch = True

    def run(s, n=1, buttons=0):
        for _ in range(n):
            s.m.frame(buttons); s.frames += 1; s.glitches += s.m.glitches
            if s.watch: s.slow += not s.m.stat(3); s.check()

    def i16(s, a): v = s.m.w(a); return v - 65536 if v > 32767 else v
    def ball(s, i=0):
        """State, x, y in pixels, speed in pixels per frame."""
        a = s.S["ball1"] + i * s.S["B_SIZE"]
        return STATES[s.m.b(a)], s.m.w(a + 2) / 8, s.m.w(a + 5) / 8, s.i16(a + 7) / 512, s.i16(a + 9) / 512
    def balls(s): return [s.ball(i) for i in range(3)]
    def put(s, x, y, vx=0, vy=0, i=0, state=1):
        a = s.S["ball1"] + i * s.S["B_SIZE"]
        w = lambda o, v: (s.m.poke(a + o, v & 255), s.m.poke(a + o + 1, v >> 8 & 255))
        s.m.poke(a, state); s.m.poke(a + 1, 0); s.m.poke(a + 4, 0); s.m.poke(a + s.S["B_SENSOR"], 0)
        w(2, round(x * 8)); w(5, round(y * 8)); w(7, round(vx * 512)); w(9, round(vy * 512))
    def score(s): return int("".join("%02X" % s.m.b("score", i) for i in (3, 2, 1, 0))) * 10

    def check(s):
        """At the end of a frame, the screen shows the table from the camera on, below the status line."""
        m = s.m
        # The game may be writing a position at this moment, so one frame does not count.
        bad = [st == "play" and y < 495 and (not inside(OUTER, x, y) or any(inside(p, x, y) for p in SOLIDS)) for st, x, y, *_ in s.balls()]
        for i in range(3):
            if bad[i] and s.bad[i]: s.walls += 1; s.where = s.ball(i)[1:3]
        s.bad = bad
        st, x, y, *_ = s.ball()
        s.still = s.still + 1 if st == "play" and abs(x - s.last[0]) + abs(y - s.last[1]) < 3 else 0
        if not s.still: s.last = x, y
        s.longest = max(s.longest, s.still)
        late, s.late = s.late, m.b("late")
        if s.frames % 7 or late or s.late or not m.b("frame_ready") or m.b("shake"): return
        s.checks += 1; cam = m.w("camera"); vram = m.vram.copy()
        for g in m.ram[s.S["LIST"]:][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        rows = np.arange(246) + cam; t = m.ram[0x4000:0x8000].reshape(512, 32); v = vram.reshape(256, 32)
        dirty = np.repeat(np.unpackbits(m.ram[0x3C00:0x3D00], bitorder="little").reshape(256, 8), 4, 1).astype(bool)
        bad = (t[rows] != v[rows & 255]) & ~dirty[rows & 255]; line = t[502:512] != v[np.arange(cam - 10, cam) & 255]
        if bad.any() or line.any(): s.wrong += 1; s.last_wrong = s.frames, cam, np.argwhere(bad)[:3].tolist(), np.argwhere(line)[:3].tolist(), s.balls()

    def report(s): return "frames %d  slow %d  glitches %d  bad accesses %d  code writes %d  wrong pictures %d/%d  in walls %d  longest rest %d" % (
        s.frames, s.slow, s.glitches, s.m.bad_accesses, s.m.stat(5), s.wrong, s.checks, s.walls, s.longest)


class Bot:
    """Flips when a ball is about to leave a flipper, and sometimes a little early or late."""
    def __init__(s, g): s.g = g; s.hold = [0, 0]; s.pull = 0; s.aim = g.r.randint(20, 48)
    def buttons(s):
        g = s.g; b = 0
        for st, x, y, vx, vy in g.balls():
            if st == "plunger":
                if s.pull < s.aim: s.pull += 1; b |= DOWN
                else: s.pull = 0; s.aim = g.r.randint(20, 48)
            if st == "play" and vy > -1:
                for i, along in enumerate((x - 78, 162 - x)):
                    if not s.hold[i] and 8 + g.r.random() * 24 < along < 40 and 444 < y + 2 * vy < 474 and g.r.random() < .5: s.hold[i] = 9
        for i in 0, 1:
            if s.hold[i] > 0: s.hold[i] -= 1; b |= (LEFT, RIGHT)[i]
        return b


def over(g):
    """Whether the song of the end plays."""
    return g.m.w("voices") in range(g.S["song_over"], g.S["song_horizon"])


def play(seed, games=1):
    """Whole games of three balls."""
    for k in range(games):
        g = Game(seed + 100 * k); m = g.m; bot = Bot(g); lengths = []; last = 1; start = 0; points = collections.Counter(); score = 0
        multi = events = 0; shown = []; most = 0; song = g.S["song_over"]; times = collections.Counter()
        while not over(g) and g.frames < 45000:
            g.run(1, bot.buttons()); multi += m.b("multiball")
            if g.score() != score: points[g.score() - score] += 1; score = g.score()
            n = m.b("ball_number"); most = max(most, m.b("planet"))
            if n != last: lengths.append(g.frames - start); start = g.frames; last = n
            if g.frames % 700 == 350: shown.append(m.image())
        lengths.append(g.frames - start)
        print(g.report()); print("  seconds per ball", [round(l / 50) for l in lengths], "score", score, "multiball %d s" % (multi / 50), "planets", most)
        if g.wrong: print("  wrong", g.last_wrong)
        print("  points", sorted(points.items(), key=lambda t: -t[1])[:10])
        save_png(shown[:8] or [m.image()], os.path.join(root, "build", "play%d.png" % (seed + 100 * k)), 1, 4)


def solar(expect, start, until):
    """What only the first table has."""
    # Targets, hole and multiball
    g = start(); before = g.score()
    for (ax, ay), (bx, by) in T.bars:
        g.put((ax + bx) / 2 + 10, (ay + by) / 2 + 7, -3, -2); g.run(8)
    expect("three targets on the left", g.m.b("targets") == 21 and g.score() - before == 11500, g.m.b("targets"), g.score() - before)
    for (ax, ay), (bx, by) in T.bars:
        g.put(240 - (ax + bx) / 2 - 10, (ay + by) / 2 + 7, 3, -2); g.run(8)
    expect("three on the right open the hole", g.m.b("hole_open") == 1); g.put(120, 300); g.run(1)
    g.put(120, 250, 0, 0); g.run(60); expect("the targets come back", g.m.b("targets") == 0, g.m.b("targets"))
    g.put(120, 245, 0, -4); g.run(10); expect("the hole catches the ball, and starts multiball", g.ball()[0] == "held" and g.m.b("multiball") == 1, g.ball())
    most = 0; bot = Bot(g)
    for _ in range(400): g.run(1, bot.buttons()); most = max(most, sum(b[0] != "none" for b in g.balls()))
    expect("three balls", most == 3, most)
    g.m.poke("saver", 0); g.m.poke("saver", 0, 1); g.m.poke("launches", 0)
    for i in 1, 2: g.put(0, 0, i=i, state=0)
    g.put(120, 300); g.run(3); expect("multiball ends with one ball", g.m.b("multiball") == 0)
    gifts = set()
    for seed in range(12):
        g = start(seed); g.put(120, 245, 0, -4); g.run(12); a = g.score(), g.m.b("factor"), g.m.b("planet"), g.m.w("saver") > 1, g.m.b("hole_open"); gifts.add(a)
        ok = until(g, lambda g: g.ball()[0] == "play" and g.ball()[2] > 400, 150); gifts.add(None if ok else "stuck")
    expect("different gifts in the hole, and the ball comes out", len(gifts) > 3 and "stuck" not in gifts, gifts)

    # Orbits
    for name, x, sx in ("left", 16, 1), ("right", 224, -1):
        g = start(); g.put(x, 260, 0, -13.5); ok = until(g, lambda g: g.m.b("planet") == 1, 150); expect("%s orbit leads to a planet" % name, ok, g.ball())
    g = start(); g.m.poke("boost", 200); g.put(16, 260, 0, -13.5); expect("twice after an inlane", until(g, lambda g: g.m.b("planet") == 2, 150))
    g = start(); g.m.poke("planet", 5); g.put(16, 260, 0, -13.5); expect("Saturn has an extra ball", until(g, lambda g: g.m.b("extra_balls") == 1, 150))
    g = start(); g.m.poke("planet", 7); g.put(16, 260, 0, -13.5); before = g.score()
    expect("the last planet", until(g, lambda g: g.score() - before > 500000, 150) and g.m.b("planet") == 0)

    # Lanes
    g = start(); g.m.poke("skill", 0)
    for x in 97, 120, 143: g.put(x, 38, 0, 1); g.run(14)
    expect("three lanes increase the factor", g.m.b("factor") == 2, g.m.b("factor"), g.m.b("lanes"))
    g = start(); g.m.poke("lanes", 1); g.run(1, RIGHT); g.run(2); expect("flippers move the lights of the lanes", g.m.b("lanes") == 2, g.m.b("lanes"))
    g = start(); g.m.poke("skill", 13); before = g.score(); g.put(120, 38, 0, 1); g.run(14); expect("skill shot", g.score() - before >= 26000, g.score() - before)

def horizon(expect, start, until):
    """What only the second table has."""
    dist = lambda g: math.hypot(g.ball()[1] - 120, g.ball()[2] - 128)

    # The black hole and the white hole
    for x, y in (160, 128), (80, 128), (120, 88), (150, 158), (90, 98):
        g = start(); g.put(x, y); d = dist(g); g.run(8); pulled = d if g.ball()[0] == "held" else d - dist(g); hit = g.m.b("satellite_time")
        g.put(x, y); g.m.poke("well", 2); d = dist(g); g.run(8); pushed = dist(g) - d
        expect("the hole pulls, and then pushes, at %d, %d" % (x, y), hit or g.m.b("satellite_time") or pulled > 2 and pushed > 2, pulled, pushed)
    g = start(); g.put(120, 200, 0, 0); g.m.poke("well", 0); g.run(4); a = g.ball()[4]; expect("no pull outside of it", a > 0, a)
    turns = {}
    for way in 1, -1:
        for v in 4, 5, 6, 7, 8:
            g = start(); g.m.poke("skill", 0); g.put(120, 78, v * way, 0); turns[way * v] = until(g, lambda g: g.m.b("planet") == 1, 150)
    expect("balls circle it both ways", any(turns[v] for v in (4, 5, 6, 7, 8)) and any(turns[-v] for v in (4, 5, 6, 7, 8)), turns); print("   frames for the first turn by speed:", turns)
    v = next(v for v in turns if turns[v]); go = lambda g: (g.put(120, 78, v, 0), until(g, lambda g: g.m.b("planet") != p, 150))[1]
    g = start(); p = g.m.b("planet"); before = g.score(); expect("the first turn after the launch is a skill shot", go(g) and g.score() - before >= 35000, g.score() - before)
    g = start(); g.m.poke("skill", 0); g.m.poke("boost", 200); p = 0; go(g); expect("twice after an inlane", g.m.b("planet") == 2)
    g = start(); g.m.poke("skill", 0); g.m.poke("planet", 5); p = 5; go(g); expect("the sixth turn has an extra ball", g.m.b("extra_balls") == 1)
    g = start(); g.m.poke("skill", 0); g.m.poke("planet", 7); p = 7; before = g.score(); go(g); expect("the eighth reaches light speed", g.m.b("planet") == 0 and g.score() - before > 250000)
    g = start(); g.put(120, 300); g.run(1); g.m.poke("skill", 3); g.run(5); expect("the time for the skill shot ends", g.m.b("skill") == 0)

    # Falling into it
    gifts = set()
    for seed in range(12):
        g = start(seed); g.m.poke("skill", 0); g.put(120, 128); g.run(3); held = g.ball(), g.m.b("ball1", g.S["B_DRAWN"]); a = g.score(), g.m.b("factor"), g.m.b("planet"), g.m.w("saver") > 1, g.m.b("hole_open")
        gifts.add(a); ok = held[0][0] == "held" and not held[1] and 225 < held[0][2] < 240 and until(g, lambda g: g.ball()[0] == "play" and g.ball()[2] > 400, 150)
        gifts.add(None if ok else "stuck")
    expect("the hole swallows the ball, and it comes out below", len(gifts) > 3 and "stuck" not in gifts, gifts)

    # Satellite
    def hit(g):
        g.m.poke("satellite_time", 0); x, y = g.m.b("satellite_x"), g.m.b("satellite_y"); a = math.atan2(y - 128, x - 120)
        g.put(x + 13 * math.cos(a), y + 13 * math.sin(a), -5 * math.cos(a), -5 * math.sin(a)); return until(g, lambda g: g.m.b("satellite_time") > 0, 12)
    g = start(); seen = set()
    for _ in range(260): g.run(1); seen.add((g.m.b("satellite_x"), g.m.b("satellite_y")))
    expect("the satellite circles the hole", len(seen) > 110 and all(abs(math.hypot(x - 120, y - 128) - 38) < 1.5 for x, y in seen), len(seen))
    before = g.score(); ok = hit(g); expect("it can be hit", ok and g.score() - before == 2500 and g.m.b("lanes") == 1, g.score() - before)
    ok = hit(g) and hit(g); expect("three hits increase the factor", ok and g.m.b("factor") == 2 and g.m.b("lanes") == 0, g.m.b("factor"), g.m.b("lanes"))

    # Letters, and the white hole
    g = start(); g.put(16, 260, 0, -13.5); expect("the left orbit adds a letter", until(g, lambda g: g.m.b("targets") == 1, 150), g.ball())
    g = start(); g.m.poke("skill", 0)
    for side in 0, 1:
        for (ax, ay), (bx, by) in T.bars:
            x = (ax + bx) / 2 + 10; g.put(240 - x if side else x, (ay + by) / 2 + 7, 3 if side else -3, -2); g.run(8)
        if not side: expect("three targets on the left", g.m.b("targets") == 21, g.m.b("targets"))
    expect("all six open the hole", g.m.b("hole_open") == 1); g.put(120, 300); g.run(60); expect("the targets come back", g.m.b("targets") == 0)
    g.put(120, 128); g.run(3); expect("then it becomes a white hole, and starts multiball", g.m.b("well") == 2 and g.m.b("multiball") == 1 and g.ball()[0] == "held" and g.m.b("light_shown", 15) == 1)
    most = 0; bot = Bot(g)
    for _ in range(400): g.run(1, bot.buttons()); most = max(most, sum(b[0] != "none" for b in g.balls()))
    expect("three balls", most == 3, most)
    g.m.poke("saver", 0); g.m.poke("saver", 0, 1); g.m.poke("launches", 0); g.m.poke("multiball", 1); g.m.poke("jackpots", 0); before = g.score()
    for i in 1, 2: g.put(60 + 120 * (i - 1), 270, i=i)
    ok = hit(g); expect("the satellite is the jackpot", ok and g.m.b("jackpots") >= 1 and g.score() - before >= 27500, g.score() - before)
    for i in 1, 2: g.put(0, 0, i=i, state=0)
    g.put(120, 300); g.run(3); expect("it ends with one ball, and the hole is black again", g.m.b("multiball") == 0 and g.m.b("well") == 1)

    # The title: changing the table
    g = start(); g.run(2, START); g.run(5); g.run(2, B); g.run(20); shots = {}
    for k in range(4):
        n = g.m.b("table_number"); g.run(2, UP if k & 1 else DOWN); ok = until(g, lambda g: g.m.b("table_number") != n and 128 < g.m.w("title_time") < 140, 120)
        shots.setdefault(1 - n, []).append(ok); g.run(60)
    expect("up and down change the table", all(all(v) for v in shots.values()) and g.m.b("table_number") == 1 and len(shots) == 2, shots); print("   frames for changing the table:", shots)


def rules():
    """Prepared situations.  Everything is in pixels, and pixels per frame."""
    fails = 0

    def expect(name, ok, *info):
        nonlocal fails
        fails += not ok; print("%-58s %s" % (name, "ok" if ok else "FAILED"), *(info if not ok else ()))

    def start(seed=1, players=1):
        g = Game(seed, players); g.run(5); return g

    def until(g, what, frames=300, buttons=0):
        for i in range(frames):
            g.run(1, buttons)
            if what(g): return i + 1
        return 0

    # The plunger
    g = start(); g.run(48, DOWN); y = g.ball()[2]; g.run(1); expect("plunger goes down, and launches the ball", y > 488 and g.ball()[4] < -12, y, g.ball())
    low = min((g.run(1), g.ball()[2])[1] for _ in range(80)); expect("a full launch reaches the arch", low < 16, low)
    g = start(); g.run(4, DOWN); g.run(1); expect("a weak launch comes back", until(g, lambda g: g.ball()[0] == "plunger"))
    reach = []
    for pull in range(10, 49):
        g = start(3); g.run(pull, DOWN); g.run(1); out = until(g, lambda g: g.ball()[1] < 225, 120); ev = 0
        lanes = [(g.run(1), g.m.b("ball1", g.S["B_SENSOR"]))[1] for _ in range(150)] if out else []
        reach.append(next((e for e in lanes if e), 0) if out else -1)
    if not TABLE: expect("different launches reach all three lanes", {12, 13, 14} <= set(reach), reach); print("   first sensor by pull:", reach)

    # Flippers: heights that the ball reaches from different places
    heights = {}
    for side in 0, 1:
        for along in range(8, 36, 3):
            g = start(5); g.m.poke("saver", 0); x = 78 + along if not side else 162 - along; g.put(x, 430, 0, 2)
            until(g, lambda g: g.ball()[4] < 1.5 or g.ball()[2] > 447 + along * .4, 60)
            vs = []; hi = 999; g.run(1, (LEFT, RIGHT)[side]); xs = []
            for _ in range(70):
                g.run(1, (LEFT, RIGHT)[side]); st, bx, by, vx, vy = g.ball(); hi = min(hi, by); vs.append((round(vx, 1), round(vy, 1)))
                if by < 300 and not xs: xs.append(round(bx))
            heights[side, along] = round(hi), xs
    print("   left ", [heights[0, a] for a in range(8, 36, 3)]); print("   right", [heights[1, a] for a in range(8, 36, 3)])
    expect("the outer half of the flippers reaches at least the targets", all(heights[s, a][0] < 245 for s in (0, 1) for a in range(11, 36, 3)))
    g = start(); g.run(10, LEFT); g.put(95, 425); g.run(120, LEFT); st, x, y, *_ = g.ball(); expect("a raised flipper holds the ball", st == "play" and y < 460 and x < 100, x, y)
    g = start(); g.put(100, 445); g.m.poke("saver", 0); expect("without a flipper it is lost", until(g, lambda g: g.ball()[0] == "none", 200))

    # The joints between the segments of the outer wall: shots from inside, a little beside them.
    g = start(); g.watch = False; leaks = []
    for px, py in T.top[2:-1] + T.wall[1:5]:
        cx, cy = (160 if px > 129 else 98, 98) if py < 98 else (120, py); a = math.atan2(py - cy, px - cx)
        for k in range(-6, 7):
            for v in 3, 6, 9:
                g.put(px - math.sin(a) * k * .2 - 16 * math.cos(a), py + math.cos(a) * k * .2 - 16 * math.sin(a), v * math.cos(a), v * math.sin(a)); g.m.poke("saver", 1, 1)
                for _ in range(8):
                    g.m.frame(0); st, x, y, *_ = g.ball()
                    if st == "play" and y < 495 and not inside(OUTER, x, y): leaks.append((px, py, k, v)); break
    expect("no ball gets through the joints of the outer wall", not leaks, leaks)

    (horizon if TABLE else solar)(expect, start, until)

    # Losing the ball
    g = start(); g.run(40, DOWN); g.run(5); g.put(120, 480, 0, 5); expect("the saver brings it back", until(g, lambda g: g.ball()[0] == "play" and g.ball()[2] < 300, 200) and g.m.b("ball_number") == 1)
    g.m.poke("saver", 0); g.m.poke("saver", 0, 1); g.put(120, 480, 0, 5); expect("the next ball", until(g, lambda g: g.m.b("ball_number") == 2 and g.ball()[0] == "plunger", 400))
    g = start(); g.put(120, 300)
    for _ in range(3): g.run(1, UP); g.run(2)
    expect("too many nudges tilt", g.m.b("tilted") == 1); g.run(10, LEFT); expect("... and the flippers are dead", g.m.b("flip_pos") == 0)
    g = start(); g.m.poke("extra_balls", 1); g.m.poke("saver", 0); g.put(120, 480, 0, 5); g.run(20); until(g, lambda g: g.ball()[0] == "plunger", 400)
    expect("an extra ball has the same number", g.m.b("ball_number") == 1 and g.m.b("extra_balls") == 0)

    # Pause.  A press of a single frame can get lost when the game has just caught up after a slow one.
    g = start(); g.put(120, 300); g.run(1); g.run(2, START); g.run(3); a = g.ball(); g.run(30); b = g.ball(); g.run(2, START); g.run(10)
    expect("pause stops the ball, and goes on", a == b and g.ball() != b, a, b, g.ball())
    g.run(2, START); g.run(5); g.run(2, B); g.run(5); t = g.m.w("title_time"); g.run(100); expect("pause and B lead to the title", g.m.w("title_time") > t and g.ball()[0] == "none")
    g.run(2, A); g.run(10); expect("a new game after that", g.ball()[0] == "plunger" and g.m.b("ball_number") == 1 and g.score() == 0)

    # Two players, and the records
    g = start(2, 2); order = []
    for turn in range(6):
        order.append((g.m.b("player"), g.m.b("ball_number"))); g.m.poke("score", 0x20 + g.m.b("player"), 2); g.m.poke("saver", 0); g.put(120, 480, 0, 5); g.run(20)
        until(g, lambda g: g.ball()[0] == "plunger", 600 if turn < 5 else 10)
    expect("two players take turns", order == [(0, 1), (1, 1), (0, 2), (1, 2), (0, 3), (1, 3)], order)
    names = lambda t=TABLE: ["".join(map(chr, g.m.ram[g.S["RECORDS"] + 36 * t + 7 * i:][:3])) for i in range(5)]
    g.run(500); g.run(1, RIGHT); g.run(3); g.run(1, RIGHT); g.run(3)
    for _ in range(3): g.run(1, A); g.run(5)
    g.run(60)
    for _ in range(3): g.run(1, A); g.run(5)
    g.run(60); expect("both enter their names", names()[:3] == ["AAA", "CAA", ("SUN", "SGR")[TABLE]], names())
    expect("the records of the other table stay", names(1 - TABLE)[0] == ("SGR", "SUN")[TABLE], names(1 - TABLE))
    old = g.m.ram.copy(); g = Game.__new__(Game); m = new(77, ROM); m.ram[:] = old if ROM else m.ram; m.ram[m.sym["RECORDS"]:][:72] = old[m.sym["RECORDS"]:][:72]; g.m = m; g.S = m.sym
    for _ in range(300): m.frame(0)
    expect("the records survive a reset", names()[:2] == ["AAA", "CAA"] and names(1 - TABLE)[0] == ("SGR", "SUN")[TABLE], names())
    return fails


if __name__ == "__main__":
    if "rules" in sys.argv: sys.exit(rules() > 0)
    n = [int(a) for a in sys.argv[1:] if a.isdigit()]
    if "play" in sys.argv: play(*(n + [1, 1][len(n):]))
