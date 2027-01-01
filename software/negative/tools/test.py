"""Automated tests for NEGATIVE, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py random [seeds]   Matches of 2 minutes.  Both players press random buttons, or
                                        the computer plays against them, or against itself
  python tools/test.py levels [seeds]   How the levels of the computer do against each other
  Add "rom" to use the finished ROM image.

All the time, the picture is compared with what should be there, and the white pixels are counted.
Slow frames, stray VRAM accesses and writes to the program are counted as well.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
UNPACK = 400 if ROM else 0
DAY, NIGHT = 0, 1
TOP, MIDDLE, FRAME = 10, 133, 159744


class Game:
    def __init__(s, seed, rival=0, length=1, day=0):
        s.m = m = new(seed, ROM); s.S = m.sym
        s.slow = s.glitches = s.checks = s.bad = s.stuck = s.playing = 0; s.areas = 0; s.log = []
        s.run(UNPACK + 60 + seed * 7); m.poke("rival", rival); m.poke("length", length)
        s.run(2, A); s.run(110); m.poke(s.a(DAY, "CPU"), day); s.playing = 1

    def run(s, n=1, a=0, b=0):
        for _ in range(n):
            s.m.frame(a, b); s.glitches += s.m.glitches
            s.edges = s.edges[-3:] + [min(255, s.m.w("white") // 246)]
            if s.playing: s.slow += not s.m.stat(3); s.check()

    def time(s, on=1):
        """Measure from now on how long the work of every frame takes."""
        s.hist = s.m.profile(on); s.hist[:] = 0; p = s.S["wait_shown"]
        # Check frame_ready, and then ret z, halt, jr wait_shown.
        assert bytes(s.m.ram[p:p + 8]) == bytes([0x3A, s.S["frame_ready"] & 255, s.S["frame_ready"] >> 8, 0xB7, 0xC8, 0x76, 0x18, 0xF8])
        s.waits = list(range(p, p + 8))

    def work(s):
        t = FRAME - int(s.hist[s.waits].sum()); s.hist[:] = 0; return t

    def ground(s):
        """1 = white.  Without the rows that have the shots in them."""
        g = np.unpackbits(s.m.ram[0x6000:0x8000], bitorder="little").reshape(256, 256).astype(bool); g[:8] = False
        return g

    def check(s):
        """At the end of a frame, the program waits, unless it was slow."""
        m = s.m
        late, s.late = s.late, m.b("late")
        if late or s.late or not m.b("frame_ready"): return
        s.checks += 1
        dirty = np.repeat(np.unpackbits(m.ram[0x3C00:0x3D00], bitorder="little").reshape(256, 8), 4, 1).astype(bool)
        shadow, vram = m.ram[0x4000:0x6000].reshape(256, 32), m.vram.copy()
        for g in m.ram[s.S["LIST"]:][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        bad = ["vram"] * bool(((shadow != vram.reshape(256, 32)) & ~dirty).any())
        free = np.ones((256, 32), bool); free[:8] = False
        n = (m.w("rects_next") - s.S["rects"]) // 4; s.areas = max(s.areas, n)
        for r, c, h, w in m.ram[s.S["rects"]:][:n * 4].reshape(-1, 4).astype(int): free[r:r + h, c:c + w] = False
        bad += ["ground"] * bool(((shadow != m.ram[0x6000:0x8000].reshape(256, 32)) & free).any())
        g = s.ground(); white = int(g[TOP:].sum())
        bad += ["count"] * (white != m.w("white")) + ["line"] * bool(g[8].any() or not g[9].all())
        bad += ["bar"] * (m.b("bar_edge") not in s.edges)
        # A column of the status line without text shows the background.
        bar = np.unpackbits(shadow[:8].copy(), axis=1, bitorder="little")
        for c in range(32):
            if m.b("bar", c) == 32: bad += ["bar"] * bool((bar[:, c * 8:c * 8 + 8] != (np.arange(c * 8, c * 8 + 8) < m.b("bar_edge"))).any())
        s.bad += bool(bad); s.log += [(m.frames, b) for b in bad][:5]
        for i in 0, 1:
            if not s.p(i, "DEAD"):
                x, y = s.pos(i); body = g[y - 5:y + 6, x - 3:x + 4]
                if body.size != 77 or (body != (i == DAY)).any(): s.stuck += 1; s.log += [(m.frames, "stuck", i, x, y)][:5 * (s.stuck < 5)]
    late = 0; edges = []

    def a(s, i, k): return s.S["player%d" % (i + 1)] + s.S["P_" + k]
    def p(s, i, k): return s.m.b(s.a(i, k))
    def set(s, i, k, v): s.m.poke(s.a(i, k), v & 255)
    def pos(s, i): return s.m.b(s.a(i, "X") + 1), s.m.b(s.a(i, "Y") + 1)
    def white(s): return s.m.w("white")
    def bar(s): return bytes(s.m.ram[s.S["bar"]:][:32]).decode()
    def put(s, i, x, y, left=0):
        for k in "X Y VX VY DEAD SAFE BULB REST STEP CPU".split(): s.set(i, k, 0)
        for k in "VX", "VY": s.m.poke(s.a(i, k), 0, 1)
        for k, v in dict(HEALTH=3, LEFT=left).items(): s.set(i, k, v)
        for k, v in dict(X=x, Y=y).items(): s.m.poke(s.a(i, k), v, 1)
    def shots(s): return [int(v) for v in s.m.ram[0x6000:0x60FC:12] if v and v != 5]

    def room(s, *parts, base=MIDDLE, day=(60, 127), night=(200, 138)):
        """White above row base, and rectangles: x, y, width, height, colour."""
        g = np.zeros((256, 256), np.uint8); g[9] = 1; g[TOP:base] = 1
        for x, y, w, h, c in parts: g[y:y + h, x:x + w] = c
        s.playing = 0; m = s.m
        while m.b("late") or not m.b("frame_ready"): s.run()
        b = np.packbits(g, axis=1, bitorder="little").ravel(); b[:256] = 0
        m.ram[0x6000:0x8000] = b; m.ram[0x4100:0x6000] = b[256:]; m.ram[0x3C00:0x3D00] = 255
        n = int(g[TOP:].sum()); m.poke("white", n & 255); m.poke("white", n >> 8, 1)
        m.poke("bulb", 0); m.poke("bulb_time", 0xFF, 1); m.poke("time_left", 120)
        m.ram[s.S["flashes"]:][:24] = 0; m.poke("rects_next", s.S["rects"] & 255); m.poke("rects_next", s.S["rects"] >> 8, 1)
        s.put(0, *day); s.put(1, *night); s.run(8); s.playing = 1

    def errors(s): return "slow %d/%d, picture %d/%d, stuck %d, glitches %d, stray %d, areas %d" % (
        s.slow, s.m.frames, s.bad, s.checks, s.stuck, s.glitches, s.m.stat(5) + s.m.stat(4), s.areas)
    def clean(s): return not (s.bad or s.stuck or s.glitches or s.m.stat(4) or s.m.stat(5)) and s.checks > 100


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-58s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


def rules():
    # Menu
    menu = new(2, ROM); b = lambda *k: tuple(menu.b(n) for n in k)
    def press(x, n=12):
        menu.frame(x); menu.frame(x)
        for _ in range(n): menu.frame()
    for _ in range(UNPACK + 60): menu.frame()
    first = b("rival", "length"); press(RIGHT); press(RIGHT); press(DOWN); press(LEFT)
    expect("the menu changes the rival and the time", first + b("rival", "length"), (2, 1, 0, 0))
    press(LEFT); press(UP); press(LEFT); expect("... in both directions", b("rival", "length"), (3, 2))
    for _ in range(1000): menu.frame()
    expect("the computer plays against itself after a while", b("demo", "time_left") != (0, 0) and menu.b("player1", menu.sym["P_CPU"]), 2)
    press(B, 30); expect("... until a button is pressed", b("demo", "menu_row"), (0, 0))
    # Arena
    fair = half = True; seen = set()
    for seed in range(1, 9):
        g = Game(seed); q = g.ground()[TOP:]; seen.add(q.tobytes())
        g = new(seed, ROM)
        for _ in range(UNPACK + 60 + seed * 7): g.frame()
        for _ in range(2): g.frame(A)
        for _ in range(30): g.frame()
        q = np.unpackbits(g.ram[0x6000:0x8000], bitorder="little").reshape(256, 256)[TOP:]
        fair &= bool((q == 1 - q[::-1, ::-1]).all()); half &= int(q.sum()) == 123 * 256 == g.w("white")
    expect("arenas are fair, half white, and different", (fair, half, len(seen)), (True, True, 8))
    g = Game(1)
    # Moving
    g.room(); expect("both stand on the same line", (g.pos(0), g.pos(1)), ((60, 127), (200, 138)))
    g.run(50, RIGHT, LEFT); x, y = g.pos(0)[0] - 60, 200 - g.pos(1)[0]; expect("walk", (abs(x - y) < 2, 50 < x < 62), (True, True))
    for i in 0, 1:
        g.room(); ys = []; g.run(2, *[B * (i == k) for k in (0, 1)])
        for _ in range(90): g.run(); ys.append(g.pos(i)[1])
        h = 127 - min(ys) if i == 0 else max(ys) - 138
        expect("%s jumps, away from the line" % ("day", "night")[i], (32 <= h <= 40, ys[-1]), (True, (127, 138)[i]))
    g.room((100, 130, 40, 3, 0), (120, 133, 40, 3, 1)); g.run(60, RIGHT, LEFT); expect("climb 3 pixels", (g.pos(0)[0] > 105, g.pos(1)[0] < 155, g.pos(0)[1], g.pos(1)[1]), (True, True, 124, 141))
    g.room((100, 100, 20, 33, 0)); g.run(80, RIGHT); expect("a wall stops day", g.pos(0), (96, 127))
    g.run(150, RIGHT | A); expect("dig through it", g.pos(0)[0] > 130)
    g.room((140, 133, 20, 33, 1)); g.run(80, 0, LEFT); expect("... and night", g.pos(1), (163, 138)); g.run(150, 0, LEFT | A); expect("dig through it", g.pos(1)[0] < 130)
    # A deep hole, and a cell without any space.
    g.room((50, 133, 20, 90, 1), day=(60, 217)); g.run(400, LEFT); expect("walls keep day in a hole", g.pos(0)[1] > 200)
    for k in range(40):
        g.run(2, LEFT | B); g.run(12, LEFT)
        if g.pos(0)[1] <= 127: break
    expect("... but it can jump off them", g.pos(0)[1] <= 127)
    for i, c, (x, y) in (0, 0, (128, 200)), (1, 1, (128, 60)):
        for d, name in ((LEFT, "left"), (RIGHT, "right"), (UP, "up"), (DOWN, "down")):
            g.room((x - 3, y - 5, 7, 11, 1 - c), day=(60, 127) if i else (x, y), night=(x, y) if i else (200, 138))
            n = abs(g.white() - 123 * 256); g.run(120, *[(d | A) * (i == k) for k in (0, 1)]); got = abs(g.white() - 123 * 256)
            if (d, name)[1] in ("left", "right"): expect("%s digs out of a cell, %s" % (("day", "night")[i], name), abs(g.pos(i)[0] - x) > 60)
            else: expect("%s makes space %s" % (("day", "night")[i], name), got - n > 600)
    # Shots
    for wait, size in (12, 7), (31, 10), (62, 14):
        g.room((100, TOP, 156, 246, 0)); g.set(0, "REST", 0); g.run(wait); n = g.white(); g.run(1, A); g.run(60)
        hole = g.ground()[TOP:, 100:]; deep = int(np.argwhere(hole.any(0)).max()) + 1
        expect("after %d frames, the shot has a radius of %d" % (wait, size), (abs(deep - size - 4) < 4, g.white() - n > 2.2 * size * size), (True, True))
    for d in LEFT, RIGHT, UP, DOWN, LEFT | UP, RIGHT | UP, LEFT | DOWN, RIGHT | DOWN:
        g.room(base=256, day=(128, 130), night=(200, 138)); g.playing = 0; g.set(1, "DEAD", 200); g.m.ram[0x6000:0x8000] = 255; g.m.ram[0x6000:0x6120] = 0; g.m.poke("white", 0); g.m.poke("white", 246, 1)
        g.run(40); g.run(1, d | A); g.run(80)
        if g.shots() or g.white() != 246 * 256: expect("shots end at the edge", (d, g.shots(), g.white()), (d, [], 246 * 256))
    expect("shots end at the edges", True)
    g.run(150); expect("night gets a new space when there is none", (g.p(1, "DEAD"), g.white() < 246 * 256 - 250, g.p(1, "HEALTH")), (0, True, 3))
    # Hits
    g.room((0, MIDDLE, 256, 3, 0), day=(60, 127), night=(66, 138)); n = g.white(); g.set(0, "REST", 20); g.run(1, DOWN | A); g.run(1)
    expect("a hit costs one of three", g.p(1, "HEALTH"), 2); g.run(1, DOWN | A); g.set(0, "REST", 20); g.run(1, DOWN | A); g.run(3); expect("... but not two at once", g.p(1, "HEALTH"), 2); g.run(60)
    g.room(night=(66, 138)); g.set(1, "HEALTH", 1); n = g.white(); g.set(0, "REST", 20); g.run(1, DOWN | A); g.run(4)
    expect("the last one makes a large hole", (g.p(1, "DEAD") > 0, g.white() - n > 500), (True, True))
    while g.p(1, "DEAD"): g.run()
    expect("back again, not next to the other one", (g.p(1, "HEALTH"), sum(abs(a - b) for a, b in zip(g.pos(0), g.pos(1))) >= 60), (3, True))
    g.room(day=(60, 127), night=(66, 138)); g.set(1, "REST", 20); g.run(1, 0, UP | A); g.run(1); expect("night hits day", g.p(0, "HEALTH"), 2)
    g.room(day=(60, 127)); g.set(0, "REST", 70); g.run(1, DOWN | A); g.run(20); expect("own shots do not hurt", g.p(0, "HEALTH"), 3)
    # Flashbulb
    g.room(); g.m.poke("bulb_time", 2); g.m.poke("bulb_time", 0, 1); g.run(5); expect("a flashbulb appears", g.m.b("bulb"), 1)
    g.m.poke("bulb_x", 80); g.m.poke("bulb_y", 125); g.run(25, RIGHT); g.run(5); expect("day takes it", (g.m.b("bulb"), g.p(0, "BULB"), g.bar()[11]), (0, 1, "&"))
    n = g.white(); g.run(12); g.run(1, DOWN | A); g.run(10); expect("... and uses it", (g.p(0, "BULB"), g.white() - n > 1000), (0, True))
    # Time and pause
    g.room(); g.run(110); t = g.m.b("time_left"); g.playing = 0; g.run(2, START); g.run(120); expect("pause", (g.m.b("time_left"), g.m.image()[112:160, 64:192].mean() < .25), (t, True))
    g.run(2, START); g.run(5); g.playing = 1; g.run(100); expect("... and go on", t - g.m.b("time_left") in (1, 2, 3))
    expect("picture and memory: " + g.errors() + " " + str(g.log[:3]), (g.clean(), g.slow < 12), (True, True))
    for base, text in (150, "day"), (100, "night"), (MIDDLE, "draw"):
        g.room(base=base, day=(60, base - 6), night=(200, base + 5)); g.m.poke("time_left", 1); g.playing = 0; g.run(150)
        t = bytes(g.m.ram[g.S["bar"]:][:32]).split(b"\0")[0].decode(); lead = abs(base - MIDDLE) * 512
        expect("result: %s" % text, (t, g.m.b("time_left")), ("%d PIXELS AHEAD" % lead, 0))
        if text == "day": save_png(g.m.image(), os.path.join(root, "build", "result.png"), 2)
        g.run(40); g.run(2, A); g.run(60); expect("... and back to the title", g.m.b("player1", 1), 16); g.run(2, A); g.run(100)
    g.run(2, START); g.run(10); g.run(2, SELECT); g.run(60); expect("leave a match", g.m.b("player1", 1), 16)
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)


def buttons(r): return r.choice((0, LEFT, RIGHT)) | r.choice((0, 0, UP, DOWN)) | r.choice((0, A, A, A, B, A | B))


def play(seed, kind=None, length=1, timed=True):
    kind = kind or ((0, 0), (0, 3), (3, 3))[seed % 3]
    g = Game(seed, kind[1], length, kind[0]); r = random.Random(seed); st = [0, 0]; deaths = [0, 0]; hist = []
    if timed: g.time()
    while g.m.b("time_left") and g.m.frames < 20000:
        for i in 0, 1:
            if r.random() < .07: st[i] = buttons(r)
        dead = [g.p(i, "DEAD") for i in (0, 1)]
        g.run(1, *st)
        if timed: hist.append(g.work())
        for i in 0, 1: deaths[i] += not dead[i] and g.p(i, "DEAD") > 0
    share = g.white() / 629.76
    print("seed %2d %s: %2.0f%% white, out %d-%d. %s%s%s" % (seed, "%d-%d" % kind, share, *deaths, g.errors(),
        ", work 99%%: %d%%, most %d%%" % (np.percentile(hist, 99) * 100 / FRAME, max(hist) * 100 / FRAME) if timed else "", "" if g.clean() else "  FAILED " + str(g.log[:4])), flush=True)
    return g, share


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "rules": rules()
    elif args[0] == "one": sys.exit(not play(int(args[1]), tuple(int(c) for c in args[2]) if args[2:] else None)[0].clean())
    else:
        lib(); n = int((args + ["6"])[1])                   # One process for every match.
        jobs = [[str(k)] for k in range(1, n + 1)]
        if args[0] == "levels": jobs = [[str(k), pair] for pair in ("01", "02", "03", "12", "23", "13", "22") for k in range(1, n + 1)]
        for i in range(0, len(jobs), 4):
            for p in [subprocess.Popen([sys.executable, __file__, "one", *j] + ["rom"] * ROM) for j in jobs[i:i + 4]]: ok &= not p.wait()
        print("ALL OK" if ok else "FAILED"); sys.exit(not ok)
