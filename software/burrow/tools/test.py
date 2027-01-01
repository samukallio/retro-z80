"""Automated tests for BURROW, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py random [seeds]   Both players press random buttons, one match per seed
  python tools/test.py computer [seeds] The same against the computer
  Add "rom" to use the finished ROM image.

All the time, the picture is compared with what should be there, and slow frames, stray VRAM
accesses and writes to the program are counted.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
SHIFT = START
UNPACK = 400 if ROM else 0


class Game:
    def __init__(s, seed, goal=0, players=2):
        s.m = m = new(seed, ROM); s.S = m.sym
        s.slow = s.glitches = s.checks = s.bad = s.stuck = s.playing = 0; s.worst = 0
        s.patterns = m.ram[s.S["cell_patterns"]:][:48].reshape(6, 8).copy() if not ROM else None
        s.run(UNPACK + 60 + seed); s.patterns = m.ram[s.S["cell_patterns"]:][:48].reshape(6, 8).copy()
        m.poke("two_players", players - 1); s.run(2, A); s.run(60); m.poke("goal", [5, 10, 15, 25][goal]); s.rocks = s.rock_cells(); s.playing = 1

    def run(s, n=1, a=0, b=0):
        for _ in range(n):
            s.m.frame(a, b); s.glitches += s.m.glitches
            if s.playing: s.slow += not s.m.stat(3); s.check()

    def rock_cells(s): return s.cells() == 8
    def cells(s): return s.m.ram[s.S["CELLS"]:][:1024].reshape(32, 32)
    def ground(s):
        g = np.unpackbits(s.m.ram[0x6000:0x8000], bitorder="little").reshape(256, 256).astype(bool); g[:8] = False      # Shots
        return g

    def background(s):
        """SHADOW without anything that moves, from the ground and the rocks."""
        p = s.patterns[s.cells() // 8].transpose(0, 2, 1).reshape(256, 32)
        return s.m.ram[0x6000:0x8000].reshape(256, 32) & p

    def check(s):
        """At the end of a frame, the program waits, unless it was slow."""
        m = s.m
        late, s.late = s.late, m.b("late")
        if late or s.late or not m.b("frame_ready"): return
        s.checks += 1
        dirty = np.repeat(np.unpackbits(m.ram[0x3C00:0x3D00], bitorder="little").reshape(256, 8), 4, 1).astype(bool)
        shadow, vram = m.ram[0x4000:0x6000].reshape(256, 32), m.vram.copy()
        for g in m.ram[s.S["LIST"]:][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        bad = ((shadow != vram.reshape(256, 32)) & ~dirty).any()
        free = np.ones((256, 32), bool); free[:8] = False
        n = (m.w("rects_next") - s.S["rects"]) // 4; s.worst = max(s.worst, n)
        for r, c, h, w in m.ram[s.S["rects"]:][:n * 4].reshape(-1, 4).astype(int): free[r:r + h, c:c + w] = False
        bad |= ((shadow != s.background()) & free).any()
        s.bad += bad
        if s.rocks is not None: s.stuck += not s.ground().reshape(32, 8, 32, 8).all((1, 3))[s.rocks].all()
        for i in 0, 1:
            if not s.w(i, "DEAD"): x, y = s.pos(i); s.stuck += s.ground()[y - 3:y + 5, x - 2:x + 3].any()
    late = 0; rocks = None

    # Worms, in pixels and pixels per frame.
    def a(s, i, k): return s.S["worm%d" % (i + 1)] + s.S["W_" + k]
    def w(s, i, k): return s.m.b(s.a(i, k))
    def setw(s, i, k, v): s.m.poke(s.a(i, k), v & 255)
    def pos(s, i): return s.m.b(s.a(i, "X") + 1), s.m.b(s.a(i, "Y") + 1)
    def speed(s, i): return tuple((v - 65536 if v > 32767 else v) / 256 for v in (s.m.w(s.a(i, "VX")), s.m.w(s.a(i, "VY"))))
    def put(s, i, x, y, aim=16, left=0):
        for k, v in dict(X=0, Y=0, VX=0, VY=0, AIM=aim, LEFT=left, ROPE=0, HEALTH=100, DEAD=0, COOL=0, WEAPON=0).items(): s.setw(i, k, v)
        for k, v in dict(X=x, Y=y, VX=0, VY=0).items(): s.m.poke(s.a(i, k), v, 1)
        for j, v in enumerate((30, 4, 3)): s.m.poke(s.a(i, "AMMO"), v, j); s.m.poke(s.a(i, "RELOAD"), 0, j)
    def shots(s, t=None): return [int(v) for v in s.m.ram[0x6000:0x60FC:12] if v and v != 5 and t in (None, v)]

    def room(s, *solid, rocks=()):
        """An empty arena, except for rectangles: x, y, width, height."""
        g = np.zeros((256, 256), np.uint8); g[:10] = g[254:] = 1; g[:, :2] = g[:, 254:] = 1
        for x, y, w, h in solid: g[y:y + h, x:x + w] = 1
        r = np.zeros((32, 32), np.uint8)
        for x, y in rocks: r[y, x] = 1; g[y * 8:y * 8 + 8, x * 8:x * 8 + 8] = 1
        s.m.ram[0x6000:0x8000] = np.packbits(g, axis=1, bitorder="little").ravel(); s.m.ram[0x6000:0x6100] = 0
        k = np.zeros((32, 32), np.uint8); k[:, 0] = 32; k[:, 31] = 40; k[1] = 16; k[31] = 24; k[r > 0] = 8
        s.m.ram[s.S["CELLS"]:][:1024] = k.ravel(); s.rocks = r > 0
        s.m.ram[0x4100:0x6000] = s.background()[8:].ravel(); s.m.ram[0x3C00:0x3D00] = 255
        s.m.poke("worm1", 0, s.S["W_KILLS"]); s.m.poke("worm2", 0, s.S["W_KILLS"])
        s.playing = 0; s.put(0, 60, 195); s.put(1, 200, 195); s.run(8); s.playing = 1

    def errors(s): return "slow %d/%d, picture %d/%d, stuck %d, glitches %d, stray %d, areas %d" % (
        s.slow, s.m.frames, s.bad, s.checks, s.stuck, s.glitches, s.m.stat(5) + s.m.stat(4) + s.m.stat(10), s.worst)
    def clean(s): return not (s.bad or s.stuck or s.glitches or s.m.stat(4) or s.m.stat(5) or s.m.stat(10))


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-52s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


FLOOR = (0, 200, 256, 56)


def rules():
    g = Game(1); g.playing = 0
    menu = new(2, ROM)
    for _ in range(UNPACK + 60): menu.frame()
    def press(*keys):
        for k in keys:
            for i in range(6): menu.frame(k if i < 2 else 0)
        return menu.b("two_players") + 1, menu.b("goal")
    expect("the menu starts with 1 player and 5 kills", press(), (1, 5))
    expect("... changes the players", (press(RIGHT), press(LEFT), press(LEFT)), ((2, 5), (1, 5), (2, 5)))
    expect("... and the goal", (press(DOWN, RIGHT), press(LEFT, LEFT), press(UP, RIGHT)), ((2, 10), (2, 25), (1, 25)))
    g.playing = 1
    g.room(FLOOR); expect("stand on the ground", g.pos(0), (60, 195))
    g.run(50, RIGHT); x = g.pos(0)[0]; expect("walk", 95 < x < 110)
    g.run(30); g.run(2, LEFT); expect("turn", g.w(0, "LEFT"), 1); g.run(20)
    y = []; g.run(2, B)
    for _ in range(80): g.run(); y.append(g.pos(0)[1])
    expect("jump about 28 pixels high, and land", (24 <= 195 - min(y) <= 30, y[-1]), (True, 195))
    g.room(FLOOR, (100, 197, 30, 3)); g.run(60, RIGHT); expect("climb 3 pixels", (g.pos(0)[0] > 102, g.pos(0)[1]), (True, 192))
    g.room(FLOOR, (100, 180, 30, 20)); g.run(80, RIGHT); expect("a wall stops it", g.pos(0), (97, 195))
    g.run(150, SHIFT | A | RIGHT); expect("dig through it", (g.pos(0)[0] > 135, g.pos(0)[1] >= 195), (True, True)); expect("... without shooting or changing the weapon", (g.m.b(g.a(0, "AMMO")), g.w(0, "WEAPON")), (30, 0))
    g.room(FLOOR, rocks=[(14, y) for y in range(18, 25)]); g.run(200, SHIFT | A | RIGHT); expect("... but not through rock", g.pos(0)[0], 109)
    g.room(FLOOR); g.run(2, SHIFT); g.run(3); expect("next weapon", g.w(0, "WEAPON"), 1)
    # Weapons
    g.room(FLOOR); g.setw(0, "WEAPON", 1); n = g.ground().sum(); g.setw(0, "AIM", 24); g.run(1, A); g.run(20); d = int(n) - int(g.ground().sum())
    expect("a rocket makes a crater", 60 < d < 260)
    g.room(FLOOR); g.run(70, A); expect("bullets hurt", 20 < g.w(1, "HEALTH") < 95)
    g.put(1, 200, 195); g.run(100, A); expect("reload", g.m.b(g.a(0, "AMMO")), 0); g.run(130); expect("... and it is full again", g.m.b(g.a(0, "AMMO")), 30)
    g.room(FLOOR); g.setw(0, "WEAPON", 1); g.run(1, A); g.run(60); expect("a rocket hits", 20 < g.w(1, "HEALTH") < 70)
    g.room(FLOOR); g.setw(0, "WEAPON", 2); g.setw(0, "AIM", 10); g.run(1, A); g.run(90); expect("a grenade waits", (g.shots(3), g.w(0, "HEALTH")), ([3], 100))
    n = g.ground().sum(); g.run(25); expect("... then explodes", (g.shots(3), int(n) - int(g.ground().sum()) > 100), ([], True))
    bad = g.bad
    for y in range(13, 17):
        for x in 99, 100: g.room(FLOOR); g.put(0, x, y, 0); g.run(4, A); g.run(20)
    expect("shots at the top edge leave the picture alone", (g.bad, g.m.b(g.a(0, "AMMO")) < 30), (bad, True))
    # Shake
    g.room(FLOOR); g.setw(0, "WEAPON", 1); g.setw(0, "AIM", 24); g.run(1, A); seen = []
    for _ in range(40):
        g.run(); vram = np.unpackbits(g.m.vram.copy(), bitorder="little").reshape(256, 256); im = g.m.image()
        seen += [next((n for n in range(8) if (im[n:n + 8] == vram[:8]).all() and im[:n].all()), None)]
    expect("explosions shake the picture, not the status line", (set(seen), seen[-1]), ({0, 1, 2}, 0))
    # Rope
    g.room(FLOOR, (0, 100, 256, 12)); g.setw(0, "AIM", 0); g.run(2, SHIFT | B); g.run(150); y = g.pos(0)[1]
    expect("the rope pulls it up", (g.w(0, "ROPE"), 112 < y < 165), (2, True))
    g.run(2, B); g.run(90); expect("let it go", (g.w(0, "ROPE"), g.pos(0)[1]), (0, 195))
    g.setw(0, "AIM", 0); g.run(2, SHIFT | B); g.run(60); q = g.ground().copy(); q[100:112] = False; ram = np.packbits(q, axis=1, bitorder="little").ravel()
    g.playing = 0; g.m.ram[0x6100:0x8000] = ram[0x100:]; g.m.ram[0x4100:0x6000] = g.background()[8:].ravel(); g.m.ram[0x3C00:0x3D00] = 255; g.run(3); g.playing = 1
    expect("it falls when the ground is gone", g.w(0, "ROPE"), 0)
    g.room(FLOOR); g.setw(0, "AIM", 0); g.run(2, SHIFT | B); g.run(60); expect("the rope is too short", g.w(0, "ROPE"), 0)
    # Score
    g.room(FLOOR); g.setw(1, "HEALTH", 1); g.run(60, A); g.run(5); expect("a kill", (g.w(0, "KILLS"), g.w(1, "KILLS"), g.w(1, "DEAD") > 0), (1, 0, True))
    
    while g.w(1, "DEAD"): g.run()
    expect("back again, not next to the other one", (g.w(1, "HEALTH"), sum(abs(a - b) for a, b in zip(g.pos(0), g.pos(1))) > 40), (100, True))
    g.room(FLOOR); g.setw(0, "HEALTH", 1); g.setw(0, "WEAPON", 1); g.setw(0, "AIM", 30); g.run(1, A); g.run(20); expect("an own goal counts for the other one", (g.w(0, "KILLS"), g.w(1, "KILLS")), (0, 1))
    expect("picture and memory: " + g.errors(), (g.clean(), g.slow < 6), (True, True))
    g.room(FLOOR); g.setw(0, "KILLS", 4); g.setw(1, "HEALTH", 1); g.playing = 0; g.run(60, A); g.run(150); g.run(2, A); g.run(90)
    expect("5 kills win, and then the title comes back", g.m.w("worm1", g.S["W_KILLS"]) & 255, 5); g.run(2, A); g.run(60); expect("... and a new match", g.w(0, "KILLS"), 0)
    # Computer
    g = Game(1, 0, 1); held = lambda: g.m.b("inputs", 1)
    g.room(FLOOR); g.run(40)
    g.run(300, 0, RIGHT | UP)                           # The second controller does nothing.
    expect("the computer hits a player it can see", g.w(0, "HEALTH") < 100 or g.w(1, "KILLS") > 0)
    g.room((0, 0, 256, 256)); g.playing = 0
    for _ in range(900): g.put(0, 60, 60); g.run()
    x, y = g.pos(1); expect("... and digs its way to one it cannot see", abs(x - 60) + abs(y - 60) < 60); g.playing = 1
    g.room(FLOOR); g.setw(0, "HEALTH", 1); g.setw(1, "KILLS", 4); g.playing = 0; g.run(700)
    text = lambda: "".join(chr(c) for c in g.m.ram[g.S["bot_text"]:][:13]); win = np.unpackbits(g.m.ram[0x4000:0x6000], bitorder="little").reshape(256, 256)[116:124].copy()
    expect("... and wins", (g.w(1, "KILLS"), text(), win.any()), (5, "COMPUTER WINS", True)); g.playing = 1
    g.playing = 0; g.run(2, A); g.run(60); g.run(2, RIGHT); g.run(4); expect("two players again", g.m.b("two_players"), 1)
    g.run(2, A); g.run(80); g.room(FLOOR); g.playing = 0; g.run(200); expect("... then the computer does nothing", (g.pos(1), held()), ((200, 195), 0))
    expect("picture and memory: " + g.errors(), g.clean())
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)


def play(seed, frames=9000, players=2):
    g = Game(seed, 3, players); r = random.Random(seed); st = [0, 0]
    for _ in range(frames):
        for i in 0, 1:
            if r.random() < .07:
                st[i] = r.choice((0, LEFT, RIGHT)) | r.choice((0, 0, UP, DOWN)) | r.choice((0, A, A, A, B, START, START | A, START | B, START | B))
        g.run(1, *st)
        if max(g.w(0, "KILLS"), g.w(1, "KILLS")) >= 25: break
    print("seed %d: %d-%d. %s%s" % (seed, g.w(0, "KILLS"), g.w(1, "KILLS"), g.errors(), "" if g.clean() else "  FAILED"), flush=True)
    if players == 1: expect("seed %d: the computer wins against random buttons" % seed, g.w(1, "KILLS") > g.w(0, "KILLS"))
    return g


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "rules": rules()
    elif args[0] in ("one", "one-computer"): sys.exit(not (play(int(args[1]), players=1 if args[0] != "one" else 2).clean() and ok))
    else:
        lib(); n = int((args + ["6"])[1])                   # One process for every seed.
        for i in range(1, n + 1, 6):
            for p in [subprocess.Popen([sys.executable, __file__, "one-computer" if args[0] == "computer" else "one", str(k)] + ["rom"] * ROM) for k in range(i, min(i + 6, n + 1))]: ok &= not p.wait()
        print("ALL OK" if ok else "FAILED"); sys.exit(not ok)
