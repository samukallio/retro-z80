"""Automated tests for TETRIS, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py play [minutes]   The computer plays alone, at every level
  python tools/test.py versus [minutes] ... and against itself
  Add "rom" to use the finished ROM image.

While it plays, the picture is compared with what should be there, and slow frames, stray VRAM
accesses, writes to the program and accesses to addresses without memory are counted.
"""
import random, sys
from play import *

ROM = "rom" in sys.argv
P = "CELLS DRAWN WELL CPU STATE TIMER PIECE TURN X Y FALL LOCK MOVES LOWEST KICK HOLD HELD LEVEL LINES SCORE COMBO B2B CLEAR INCOMING SENT WINS M_CLEAR M_SPIN QUEUED QUEUE".split()
FALL, DEAD = 1, 3


class Game:
    def __init__(s, seed, item=0, rom=ROM):
        s.m = m = new(seed, rom); s.a = {k: m.sym["P_" + k] for k in P}
        s.slow = s.glitches = s.bad = s.checks = s.playing = 0
        s.run((400 if rom else 250) + seed)         # Random numbers depend on the time spent in the title.
        for _ in range(item): s.run(2, DOWN); s.run(2)
        s.run(2, A); s.item = item

    def run(s, n, b=0, b2=0):
        for _ in range(n):
            s.m.frame(b, b2); s.glitches += s.m.glitches
            if s.playing: s.slow += not s.m.stat(3); s.check()

    def start(s):
        """Wait until the first piece falls."""
        while s.p("STATE") != FALL: s.run(1)
        s.run(10); s.playing = 1

    def base(s, who): return s.m.sym["player%d" % (who + 1)]
    def p(s, k, who=0): return s.m.b(s.base(who) + s.a[k])
    def poke(s, k, v, who=0): s.m.poke(s.base(who) + s.a[k], v)
    def bcd(s, k, n, who=0): return int("".join("%02X" % s.m.b(s.base(who) + s.a[k] + i) for i in range(n - 1, -1, -1)))
    def cells(s, who=0): a = s.m.sym["CELLS"] + 256 * who; return s.m.ram[a:a + 240].reshape(24, 10)

    def check(s):
        """The VRAM is equal to SHADOW, except where DIRTY says that it is not."""
        # Right before an interrupt, the game waits for it with a new LIST.  If not, it is late.
        if s.m.frames % 7 or not s.m.b("frame_ready"): return
        r, sym = s.m.ram, s.m.sym
        dirty = np.unpackbits(r[sym["DIRTY"]:][:256], bitorder="little").reshape(256, 8).astype(bool)
        groups = r[sym["LIST"]:][:s.m.b("list_blocks") * 48].reshape(-1, 6); vram = s.m.vram.copy()
        for g in groups: a = int(g[0]) | int(g[1]) << 8; vram[a & 0x1FFF:][:4] = g[2:]
        diff = (r[0x4000:0x6000] != vram).reshape(256, 8, 4).any(2)
        s.checks += 1; s.bad += bool((diff & ~dirty).any())

    def setup(s, rows, piece, turn=0, x=3, y=4, who=0):
        """Playfield (the lowest rows as text), and the current piece."""
        c = s.cells(who); c[:] = 0
        for i, row in enumerate(rows[::-1]): c[23 - i] = [0x80 if ch == "#" else 0 for ch in row]
        for k, v in dict(LEVEL=0, PIECE="IOTSZJL".index(piece) + 1, TURN=turn, X=x, Y=y, LOWEST=y, MOVES=15, LOCK=25, FALL=0, KICK=0).items(): s.poke(k, v, who)

    def text(s, who=0): return ["".join(".#"[int(v > 0)] for v in r) for r in s.cells(who)]


def expect(name, got, want):
    print("%-44s %s" % (name, "ok" if got == want else "WRONG: %s instead of %s" % (got, want)))
    return got == want


def rules():
    g = Game(1); g.start(); ok = True
    def score(): return g.bcd("SCORE", 4)
    def play(*buttons):
        for b in buttons: g.run(1, b); g.run(1)
    def points(name, want, lines):
        nonlocal ok, before, n
        g.run(30); ok &= expect(name, (score() - before, g.bcd("LINES", 2) - n), (want, lines)); before, n = score(), g.bcd("LINES", 2)
    before = n = 0
    # A row of blocks high up prevents a perfect clear.
    rest = "#........."
    g.setup([rest] + ["#########."] * 4, "I", 1, 7, 6); play(UP); points("tetris, dropped 14 rows", 800 + 28, 4)
    g.setup([rest] + ["#########."] * 4, "I", 1, 7, 6); play(UP); points("tetris, back to back, combo", 1200 + 50 + 28, 4)
    g.setup([rest], "O", 0, 3, 19); play(UP); points("no row, ends the combo", 6, 0)
    g.setup(["####......", "###...####", "####.#####"], "T", 1, 3, 21); play(A)
    # The T turns into the gap under the overhang.
    ok &= expect("T-spin: position", (g.p("TURN"), g.p("X"), g.p("Y")), (2, 3, 21)); play(UP); points("T-spin double, back to back", 1800, 2)
    g.setup(["..........", "##........", "#...######", "##.#######"], "T", 2, 1, 21); play(UP)
    points("the same without a rotation", 300 + 50 if g.p("COMBO") == 1 else 300, 2)
    g.setup(["#########."] * 4, "I", 1, 7, 6); g.poke("COMBO", 255); g.poke("B2B", 0); play(UP); points("perfect clear", 800 + 2000 + 28, 4)
    ok &= expect("empty playfield", g.cells().any(), False)
    # Wall kicks: an I next to the right wall, and a T at the floor.
    g.setup([], "I", 1, 7, 10); play(A); ok &= expect("I at the right wall", (g.p("TURN"), g.p("X")), (2, 6))
    g.setup([], "T", 0, 3, 22); play(A); ok &= expect("T at the floor", (g.p("TURN"), g.p("X"), g.p("Y")), (1, 2, 21))
    g.setup([], "L", 3, 8, 10); play(B); ok &= expect("L at the right wall", (g.p("TURN"), g.p("X")), (2, 7))
    # Lock delay: half a second, and not forever.
    g.setup([], "O", 0, 3, 22); g.run(20); ok &= expect("not locked after 20 frames", g.p("PIECE"), 2); g.run(8); ok &= expect("locked after 28 frames", g.cells()[23].any(), True)
    g.run(10); g.setup([], "O", 0, 3, 22); t = 0
    while g.p("PIECE") == 2 and g.p("Y") > 20 and t < 1000: g.run(1, (LEFT, RIGHT)[t // 6 % 2] if t % 6 == 0 else 0); t += 1
    ok &= expect("locks while it is moved (%d frames)" % t, 60 < t < 200, True)
    # Hold.
    g.run(10); g.setup([], "L"); g.poke("HOLD", 0); g.poke("HELD", 0); q = g.p("QUEUE"); play(SELECT); ok &= expect("hold", (g.p("HOLD"), g.p("PIECE")), (7, q))
    play(SELECT); ok &= expect("only once per piece", (g.p("HOLD"), g.p("PIECE")), (7, q))
    # Automatic repeat.
    g.setup([], "O", 0, 6, 8); g.run(9, LEFT); x = g.p("X"); g.run(12, LEFT); ok &= expect("repeat", (x, g.p("X")), (5, -1 & 255)); g.run(1)
    # Bags of seven.
    g.setup([], "O"); seq = []
    for _ in range(70): seq.append(g.p("QUEUE")); g.cells()[:] = 0; g.poke("STATE", 0); g.poke("TIMER", 1); g.run(2); g.poke("PIECE", 0)
    sets = [any(all(len(set(seq[i:i + 7])) == 7 for i in range(o, 64, 7)) for o in range(7))]
    ok &= expect("bags of seven", sets, [True])
    g.playing = 0
    g = Game(2, 3); g.start()                                       # Versus
    def drop(b, b2=0): g.run(1, b, b2); g.run(24)
    g.setup(["#........."] + ["#########."] * 4, "I", 1, 7, 6); drop(UP); ok &= expect("a tetris sends 4 rows", (g.p("INCOMING", 1), g.bcd("SENT", 2)), (4, 4))
    g.setup(["#........."] + ["########.."] * 2, "O", 0, 7, 6, 1); drop(0, UP); ok &= expect("a double cancels 1", (g.p("INCOMING", 1), g.p("INCOMING")), (3, 0))
    g.setup([], "O", 0, 3, 6, 1); drop(0, UP); t = g.text(1)
    ok &= expect("3 rows with one gap", (g.p("INCOMING", 1), t[20], len(set(t[21:])), t[23].count(".")), (0, "....##....", 1, 1))
    g.poke("INCOMING", 0); g.cells()[4:, 1:] = 0x80; g.setup([], "O"); g.cells()[2:, 3:7] = 0x80; g.poke("PIECE", 0); g.poke("STATE", 0); g.poke("TIMER", 1); g.run(3)
    ok &= expect("no space for the next piece", (g.p("STATE"), g.m.b("over")), (DEAD, 1)); g.playing = 0; g.run(200)
    ok &= expect("player 2 wins", (g.p("WINS"), g.p("WINS", 1)), (0, 1))
    print("ALL OK" if ok else "FAILED")


def errors(g): return "slow %d/%d, picture %d/%d, glitches %d, writes to the program %d, bad addresses %d" % (
    g.slow, g.m.frames, g.bad, g.checks, g.glitches, g.m.stat(5), g.m.bad_accesses)


def alone(a):
    level, minutes, seed = a
    g = Game(seed); g.start(); g.poke("CPU", level); g.poke("STATE", 0); g.poke("TIMER", 1); n = 0; first = None
    while n < minutes * 3000 and g.p("STATE") != DEAD: g.run(1); n += 1
    lines = g.bcd("LINES", 2)
    return "computer %d: %5.1f minutes, %4d lines, level %2d, score %7d, %s. %s" % (level, n / 3000, lines, g.p("LEVEL") + 1, g.bcd("SCORE", 4), "lost" if g.p("STATE") == DEAD else "alive", errors(g))


def versus(a):
    level, minutes, seed = a
    # The computer has only one brain, so the opponent is one that does nothing but drop pieces somewhere.
    g = Game(seed, 2); g.start(); g.poke("CPU", level, 1); r = random.Random(seed); n = 0
    while n < minutes * 3000 and not g.m.b("over"):
        g.run(1, UP if n % 90 == 0 else r.choice((LEFT, RIGHT, A, 0)) if n % 6 == 0 else 0); n += 1
        if g.p("Y") > 3 and g.cells()[8].any(): g.cells()[4:] = 0       # Keep it alive.
    return "computer %d: %5.1f minutes, %5.1f rows sent per minute, %s. %s" % (level, n / 3000, g.bcd("SENT", 2, 1) * 3000 / n, "over" if g.m.b("over") else "alive", errors(g))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[:1] == ["rules"]: rules()
    else:
        # One process for every level.
        import subprocess
        game, minutes = args[0], float(args[1]) if len(args) > 1 else 2
        if len(args) > 2: print(dict(play=alone, versus=versus)[game]((int(args[2]), minutes, int(args[3])))); sys.exit()
        lib()
        for seed in range(1, 91, 45):
            for p in [subprocess.Popen([sys.executable, __file__, game, str(minutes), str(l), str(seed + l)] + ["rom"] * ROM) for l in range(1, 10)]: p.wait()
