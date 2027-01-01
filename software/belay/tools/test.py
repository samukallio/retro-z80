"""Automated tests for BELAY, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py random [seeds]   Random buttons, one game of 3 minutes per seed
  python tools/test.py practice         The solver does the practice climb, started from the menu
  python tools/test.py climb [seeds]    The solver climbs the whole mountain, and the game is played
                                        again from the title with its buttons
  Add "rom" to use the finished ROM image.  Two seeds run at the same time.

All the time, the picture is compared with what should be there, and slow frames, climbers inside
of walls, a rope that is too long, stray VRAM accesses and writes to the program are counted.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
UNPACK = 420 if ROM else 0
FRAME = 159744
CLIMBERS = "climber1", "climber2"
AIR, STAND, HANG = 0, 1, 2
LEDGE, ICY, LOOSE, HOLD, CRACK, ICE, LOOSE_HOLD, ROCK, CAMP = range(1, 10)
LIFT, BRANCH = 14, 15
PRACTICE, PRACTICE_END = 6, 11              # Zones of the lessons


class Game:
    def __init__(s, seed=1, players=1, start=True, practice=False):
        s.m = m = new(seed, ROM); s.S = m.sym
        s.glitches = s.checks = s.bad = s.stuck = s.stretched = s.busy = s.playing = s.far = 0
        s.slow = []; s.wrong = []; s.resets = []; s.was_lost = 0; s.log = []
        s.run(UNPACK + 40 + 7 * seed)           # The mountain depends on the time in the title.
        if start:
            while m.b("active") != (2 if practice else players - 1): s.run(2, DOWN); s.run(2)
            s.run(1, A); s.begin()

    def begin(s):
        """Wait for the first frame of the game."""
        n = 0
        while s.m.b("zone_left") == 0 or s.m.b("frames") < 3: s.run(); n += 1; assert n < 60
        s.playing = 1; s.top = 0

    def run(s, n=1, a=0, b=0):
        for _ in range(n):
            s.m.frame(a, b); s.log.append((a, b)); s.glitches += s.m.glitches
            if s.playing: s.check()

    # The ring of pixel rows, turned so that the top of the picture comes first.
    def turned(s, a): return np.roll(a.reshape(256, -1), -s.m.b("camera"), 0)
    def map(s): return s.m.ram[s.S["MAP"]:][:1024].reshape(32, 32)

    def check(s):
        m, S = s.m, s.S; n = m.frames; top = m.w("top_height")
        if top < s.top or s.was_lost and not m.b("lost"): s.resets.append(n)
        s.was_lost = m.b("lost")
        s.top = top
        if not m.stat(3): s.slow.append(n); return
        if not m.b("frame_ready") or not m.halted: return
        s.busy = max(s.busy, FRAME - m.halted); s.checks += 1
        # What the VRAM will be after the interrupt.
        vram = m.vram.copy()
        for g in m.ram[m.w("list_start"):][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        hud = m.ram[S["HUD"]:][:256].reshape(8, 32)
        if m.b("hud_changed"): vram.reshape(256, 32)[np.arange(8) + m.b("camera") & 255] = hud
        vram = s.turned(vram); shadow = s.turned(m.ram[0x4000:0x6000]); back = s.turned(m.ram[0x6000:0x8000])
        dirty = s.turned(np.repeat(np.unpackbits(m.ram[0x3C00:0x3D00], bitorder="little"), 4)).astype(bool)
        bad = ((shadow != vram) & ~dirty)[8:248].any() or vram[248:].any() or (vram[:8] != hud).any()
        # Without the things that move, there is only the mountain.
        free = np.ones((256, 32), bool)
        for r, c, h, w in m.ram[S["rects"]:m.w("rects_next")].reshape(-1, 4).astype(int): free[np.arange(r, r + h) % 256, c:c + w] = False
        p = m.ram[m.w("plots_next"):S["plots_end"]].reshape(-1, 2).astype(int); free.reshape(-1)[(p[:, 0] | p[:, 1] << 8) - 0x4000] = False
        bad |= ((shadow != back) & s.turned(free)).any()
        cells = np.unpackbits(m.ram[0x6000:0x8000]).reshape(32, 8, 32, 8).sum((1, 3)); k = s.map().copy()
        # The row that is not finished is still below the status line.
        for r, late in (m.b("new_row"), m.b("new_row") < 32), (m.b("row_drawn"), m.b("row_part") < 4):
            if late: cells[r] = 5
        # The relief and the plants have up to 16 pixels in a cell.
        bad |= (cells[(k > 0) & (k < 10) | (k == BRANCH)] < 3).any() or (cells[k == 0] > 16).any()
        s.bad += bool(bad)
        if bad and len(s.wrong) < 9: s.wrong.append((n, int(((shadow != vram) & ~dirty)[8:248].sum()), bool(vram[248:].any()), int((vram[:8] != hud).sum()), int(((shadow != back) & s.turned(free)).sum()), np.argwhere((k > 0) & (cells < 3)).tolist()[:4], np.argwhere((k == 0) & (cells > 16)).tolist()[:4]))
        if not m.b("lost"):
            for c in CLIMBERS:
                x, y = s.pos(c); s.stuck += (k[np.ix_([(y - 6) % 256 // 8, y // 8, (y + 5) % 256 // 8], [(x - 3) // 8, (x + 3) // 8])] == ROCK).any()
            # If one of them lands while both fall, the other one may go too far for one frame.
            d = s.distance(); s.stretched += d > 80 or d > 76 and s.far; s.far = d > 76

    def b(s, c, f): return s.m.b(c, s.S["C_" + f])
    def set(s, c, **k):
        for f, v in k.items():
            if f in ("X", "Y"): s.m.poke(c, 0, s.S["C_" + f]); s.m.poke(c, v & 255, s.S["C_" + f] + 1)
            elif f in ("VX", "VY"): v = int(v * 256) & 65535; s.m.poke(c, v & 255, s.S["C_" + f]); s.m.poke(c, v >> 8, s.S["C_" + f] + 1)
            else: s.m.poke(c, v, s.S["C_" + f])
    def pos(s, c): return s.m.b(c, 1), s.m.b(c, 3)
    def distance(s):
        (x1, y1), (x2, y2) = s.pos(CLIMBERS[0]), s.pos(CLIMBERS[1]); return (((x1 - x2) ** 2 + ((y1 - y2 + 128) % 256 - 128) ** 2)) ** .5
    def state(s, c): return s.b(c, "STATE")

    def place(s, cells, one, two, rope=144, zone=0):
        """An empty wall with these cells: row, column, kind, width, height.  Then the climbers: column, row, state."""
        m = s.m; p = s.playing; s.playing = 0
        # After clearing it, draw everything again by pretending that all loose cells have changed.
        k = np.zeros((32, 32), np.uint8); k[:, 0] = k[:, 31] = ROCK
        for r, c, kind, w, h in cells: k[r:r + h, c:c + w] = kind
        s.map()[:] = k; m.poke("zone", zone); m.poke("wind", 0); m.poke("wind_timer", 200); m.poke("rock_timer", 250)
        m.ram[s.S["looses"]:][:s.S["L_SIZE"] * 6] = 0; m.ram[s.S["rocks"]:][:14] = 0; m.ram[s.S["burst"]] = 0; m.poke("lost", 0)
        for c in CLIMBERS: a = s.S[c]; m.ram[a:a + s.S["C_NUMBER"]] = 0
        m.poke("camera", 0); m.poke("active", 0); m.poke("inputs", 0); m.poke("inputs", 0, 1); m.poke("row_part", 4); m.poke("zone_made", zone); m.poke("ropes", 3)
        # Nothing moves while the picture is drawn.
        def still(n):
            for i in range(n):
                for c, (x, y, st) in zip(CLIMBERS, (one, two)): s.set(c, X=x, Y=y, STATE=st, VX=0, VY=0, GRIP=255, STUN=0, LOCK=0, JUMPED=0, PULL=0)
                m.poke("lost", 0); m.poke("rope_length", rope); m.ram[s.S["looses"]:][:s.S["L_SIZE"] * 6] = 0; m.poke("wind_timer", 200); m.poke("rock_timer", 250)
                if i < n - 1: s.run()
        still(20)               # The camera stops.
        for r in range(32): m.poke("new_row", r); still(7)
        m.ram[0x3C00:0x3D00] = 255; m.poke("scrolled", 8); still(14); s.playing = p

    def late(s):
        """Slow frames, except for those in which a new mountain is made."""
        return [n for n in s.slow if not any(-4 <= n - r <= 20 for r in s.resets)]
    def errors(s): return "slow %d/%d, picture %d/%d, stuck %d, stretched %d, glitches %d, stray %d, worst %.1f ms" % (
        len(s.late()), s.m.frames, s.bad, s.checks, s.stuck, s.stretched, s.glitches, s.stray(), s.busy / 8000)
    def clean(s, slow=0): return not (len(s.late()) > slow or s.bad or s.stuck or s.stretched or s.glitches or s.stray())
    def stray(s): return s.m.bad_accesses + s.m.stat(5)


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-58s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


FLOOR = (25, 1, ROCK, 30, 7)
GROUND = 25 * 8 - 6


def rules():
    one, two = CLIMBERS
    g = Game(1, 2); m = g.m
    # Walking and jumping
    g.place([FLOOR], (60, GROUND, STAND), (80, GROUND, STAND)); g.run(5); expect("stand on the ground", g.pos(one), (60, GROUND))
    g.run(40, RIGHT); x = g.pos(one)[0]; expect("walk", 92 < x < 102)
    y = []; g.run(10)
    for i in range(50): g.run(1, A if i < 20 else 0); y.append(g.pos(one)[1])
    expect("jump 28 pixels high, and land", (26 <= GROUND - min(y) <= 29, g.state(one), g.pos(one)[1]), (True, STAND, GROUND)); y = []
    for i in range(50): g.run(1, A if i < 2 else 0); y.append(g.pos(one)[1])
    expect("a short press makes a low jump", 12 < GROUND - min(y) < 21)
    g.place([FLOOR, (22, 10, LEDGE, 6, 1)], (100, GROUND, STAND), (80, GROUND, STAND)); g.run(60, A); expect("jump through a ledge onto it", (g.state(one), g.pos(one)[1]), (STAND, 22 * 8 - 6))
    g.run(2); g.run(2, DOWN | A); g.run(40); expect("down through it again", (g.state(one), g.pos(one)[1]), (STAND, GROUND))
    g.place([FLOOR, (20, 14, ROCK, 1, 5)], (80, GROUND, STAND), (80, GROUND, STAND)); g.run(60, RIGHT); expect("a wall stops him", g.pos(one)[0], 14 * 8 - 4)
    # Holding on
    g.place([FLOOR, (20, 12, HOLD, 2, 1)], (104, GROUND, STAND), (80, GROUND, STAND)); g.run(2, A); g.run(20, A | B); g.run(30, B); expect("hold on after a jump", g.state(one), HANG)
    g.run(100, B); a = g.b(one, "GRIP"); expect("that takes strength", 215 < a < 245); g.run(3); expect("let go", g.state(one), AIR)
    g.run(60); g.run(100); expect("rest on the ground", g.b(one, "GRIP"), 255)
    g.place([FLOOR, (20, 12, HOLD, 2, 1)], (104, 165, HANG), (80, GROUND, STAND)); g.set(one, GRIP=3); g.run(60, B); expect("fall when it is used up", g.state(one) != HANG)
    g.place([FLOOR, (10, 12, CRACK, 2, 10)], (104, 140, HANG), (100, GROUND, STAND)); g.run(40, B | UP); expect("climb a crack", 110 < g.pos(one)[1] < 122)
    g.place([FLOOR, (10, 12, ICE, 2, 10)], (104, 100, HANG), (100, 150, HANG)); g.run(40, B, B); expect("slide down on ice", 104 < g.pos(one)[1] < 109)
    # The rope
    for limit, name in (144, "the whole rope"), (100, "a short rope"):
        g.place([(8, 15, HOLD, 2, 1)], (128, 72, HANG), (150, 72, AIR), limit); d = []; v = []
        for i in range(700): g.set(one, GRIP=255); g.run(1, B); d.append(g.distance()); v.append(g.pos(two))
        expect("%s catches a fall, without stretching" % name, max(d) <= limit / 2 + 2)
        expect("... swings", (min(x for x, _ in v) < 122, g.state(two)), (True, AIR)); expect("... and comes to rest without shaking", len(set(v[-60:])), 1)
    g.place([(8, 15, HOLD, 2, 1)], (128, 72, HANG), (128, 140, AIR)); far = []
    for i in range(400): g.run(1, B, LEFT if g.b(two, "VX") and m.b(two, g.S["C_VX"] + 1) > 127 else RIGHT); far.append(abs(g.pos(two)[0] - 128)); 
    expect("swing almost up to the side", max(far) > 60); expect("... and the rope holds", g.distance() < 75)
    g.place([(8, 15, HOLD, 2, 1)], (128, 72, HANG), (128, 140, AIR)); g.run(90, B, UP); expect("climb the rope", 84 <= g.pos(two)[1] < 90); g.run(2, B, A); g.run(13, B, A); expect("... and jump from his shoulders", g.pos(two)[1] < 70)
    g.place([(8, 10, LEDGE, 6, 1)], (100, 58, STAND), (132, 60, AIR)); g.run(70, B); expect("who holds on, on a ledge, can hold the other one", (g.state(one), g.state(two)), (STAND, AIR))
    g.run(100); expect("... but not without holding on", g.state(one), AIR)
    g.run(100); expect("nobody holds on: both are gone", m.b("lost") or m.b("ropes") < 3)
    g.playing = 0; g.run(200); expect("... and one rope is gone", m.b("ropes"), 2); g.playing = 1; g.top = 0; g.resets.append(m.frames)
    g.place([(15, 15, HOLD, 2, 1)], (128, 90, AIR), (100, 90, AIR)); g.run(60, B, 0); expect("catch a hold while both of them fall", (g.state(one), g.state(two)), (HANG, AIR))
    g.place([(27, 15, HOLD, 2, 1)], (128, 218, HANG), (140, 205, AIR)); g.run(200, B); expect("low in the picture, the rope gets shorter", (g.state(one), m.b("lost"), g.pos(two)[1] < 243), (HANG, 0, True))
    g.place([FLOOR], (40, GROUND, STAND), (100, GROUND, STAND)); g.run(100, 0, RIGHT); expect("the rope also holds on the ground", 72 <= g.distance() <= 75)
    # Loose cells
    g.place([FLOOR, (20, 10, LOOSE, 5, 1)], (100, 154, STAND), (80, GROUND, STAND)); g.run(60); a = g.state(one); g.run(40); expect("a loose ledge breaks", (a, g.state(one) != STAND or g.pos(one)[1] > 160, int(g.map()[20, 10:15].sum())), (STAND, True, 0))
    g.run(160); expect("... and comes back", g.map()[20, 9:16].tolist(), [0] + [LOOSE] * 5 + [0])
    g.place([FLOOR, (20, 10, LOOSE_HOLD, 2, 1)], (88, 166, HANG), (80, GROUND, STAND)); g.run(100, B); expect("a loose hold breaks", (g.state(one) != HANG, int(g.map()[20, 10])), (True, 0))
    # Branches and rising air
    # Low in the picture, the rope would be too short for this.
    for hold, name, want in (0, "a branch throws him up, higher than a jump", True), (B, "... but not if he holds on", False):
        g.place([(18, 1, ROCK, 30, 14), (16, 10, BRANCH, 8, 1)], (100, 138, STAND), (110, 138, STAND)); g.run(20, A); y = []
        for i in range(60): g.run(1, hold); y.append(g.pos(one)[1])
        expect(name, 16 * 8 - 6 - min(y) > 48, want)
    expect("... then he stands on it", (g.state(one), g.pos(one)[1]), (STAND, 16 * 8 - 6))
    g.place([FLOOR, (6, 12, LIFT, 3, 19)], (108, GROUND, STAND), (118, 150, AIR)); g.playing = 0; g.set(two, X=118, Y=GROUND, STATE=STAND); g.playing = 1; y = []
    for i in range(70): g.run(1, A if i < 20 else 0); y.append(g.pos(one)[1])
    expect("rising air carries him higher than a jump", GROUND - min(y) > 36)
    # Weather
    g.place([FLOOR, (8, 15, HOLD, 2, 1)], (128, 72, HANG), (128, 140, AIR), zone=2); m.poke("wind_timer", 2); m.poke("wind_next", 6); g.run(40, B); expect("wind pushes him to the side", g.pos(two)[0] > 133)
    for st, hold, name, want in (STAND, 0, "a rock knocks him over", AIR), (STAND, B, "... unless he holds on", STAND):
        g.place([(20, 10, LEDGE, 8, 1)], (100, 154, STAND), (120, 154, STAND), zone=1); a = g.S["rocks"]; m.ram[a:a + 7] = [2, 0, 101, 0, 130, 0, 2]; g.run(12, hold, B); expect(name, (g.state(one), m.b("rocks")), (want, 0))
    expect("... but that costs strength", g.b(one, "GRIP") < 255)
    # Camps
    g.place([(20, 2, CAMP, 28, 1)], (100, 154, STAND), (120, 154, STAND)); h = m.w("top_height") - 154; m.poke("zone_made", 1); g.set(one, GRIP=100); g.run(4)
    expect("a camp: next zone, strength and rope are back", (m.b("zone"), g.b(one, "GRIP"), m.b("ropes"), m.w("start_height")), (1, 255, 3, h))
    expect("picture and memory: " + g.errors(), g.clean())
    g.place([], (100, 150, AIR), (120, 150, AIR)); m.poke("ropes", 1); g.playing = 0; g.run(200); expect("the last rope: the end", m.b("ropes"), 0)
    save_png(m.image(), os.path.join(root, "build", "over.png")); g.run(2, A); g.run(60); expect("... and the title", m.b("record") > 0)
    # One player
    first = g; g = Game(2, 1); m = g.m
    g.place([FLOOR, (20, 12, HOLD, 2, 1)], (104, GROUND, STAND), (80, GROUND, STAND)); g.run(2, A); g.run(20, A | B); g.run(30); expect("alone: he holds on by himself", g.state(one), HANG)
    g.run(2, B); g.run(2); expect("... B again changes the climber", (m.b("active"), g.state(one)), (1, HANG)); g.run(20, RIGHT); expect("... and now the other one walks", g.pos(two)[0] > 90)
    g.place([(8, 15, HOLD, 2, 1)], (128, 72, HANG), (128, 140, AIR)); m.poke("active", 1); g.run(2, B); g.run(3); expect("... but not while he hangs on the rope", m.b("active"), 1)
    g.place([FLOOR, (10, 12, CRACK, 2, 10)], (104, 140, HANG), (100, GROUND, STAND)); g.run(2, A); g.run(40); g.run(1, START); t = m.b("tick"); g.run(20); expect("pause", m.b("tick"), t); g.run(1, START); g.run(5); expect("... and go on", m.b("tick") != t)
    expect("picture and memory: " + g.errors(), g.clean())
    # Practice
    third = g; g = Game(3, 1, practice=True); m = g.m; expect("the last entry of the menu starts the practice climb", (m.b("zone"), m.b("players")), (PRACTICE, 1))
    g.place([], (100, 150, AIR), (120, 150, AIR), zone=PRACTICE); g.playing = 0; n = 0
    while not m.b("lost") and n < 200: g.run(); n += 1
    g.run(200); expect("... where a fall costs no rope", (m.b("lost"), m.b("ropes"), m.b("zone")), (0, 3, PRACTICE)); g.playing = 1; g.resets.append(m.frames); g.run(20)
    for i in range(3): m.poke("lost", 1); g.top = 0; g.resets.append(m.frames); g.run(200)
    expect("... and the lesson starts again", (m.b("lost"), m.b("zone")), (0, PRACTICE))
    expect("picture and memory: " + g.errors(), g.clean())
    print(first.wrong, third.wrong, g.wrong, first.late())
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)


def play(seed, frames=9000):
    """Random buttons, with a tendency to go up.  A few slow frames are allowed, when everything happens at once."""
    r = random.Random(seed); g = Game(seed, 1 + seed % 2); m = g.m; st = [0, 0]; best = 0; games = 1
    zones = 0, 1, 2, 3, 4, *range(PRACTICE, PRACTICE_END)
    m.poke("zone", zones[seed % 10]); m.poke("lost", 1)             # Start in another zone.
    for _ in range(frames):
        for i in 0, 1:
            if r.random() < .08: st[i] = r.choice((0, LEFT, RIGHT, LEFT, RIGHT, UP, UP | LEFT, UP | RIGHT, DOWN)) | r.choice((0, A, A, B, B, B, A | B))
        if r.random() < .01: g.set(r.choice(CLIMBERS), VY=-r.choice((3, 5, 7)), STATE=AIR)   # Help him, or nobody gets far.
        g.run(1, *st); best = max(best, m.w("height") - m.w("start_height"))
        if not m.b("ropes"):                                # Over: start again.
            g.playing = 0; g.run(160); g.run(2, A); g.run(40); g.run(1, A); g.begin(); g.resets.append(m.frames); games += 1; m.poke("zone", r.choice(zones)); m.poke("lost", 1)
    print("seed %d, %d players, %d games, up to %d m: %s%s" % (seed, 1 + seed % 2, games, best / 4, g.errors(), "" if g.clean(frames // 200) else "  FAILED"), flush=True)
    return g


def climb(seed, practice=False):
    """Let the solver find the way from the state of the running game, one piece at a time."""
    from solve import Solver
    g = Game(seed, 1, practice=practice); m = g.m; g.run(seed); s = Solver(m.ram.copy(), m.sym); zone = m.b("zone"); part = 0
    end = PRACTICE_END if practice else 5
    while m.b("zone") < end:
        assert g.state(CLIMBERS[0]) == STAND == g.state(CLIMBERS[1])
        s.ram[:] = m.ram; r = s.solve(limit=12000); part += 1
        if not isinstance(r, tuple): print("seed %d: no way in part %d, tried %d  FAILED" % (seed, part, r)); return False
        print("seed %d, part %d: %.1f seconds" % (seed, part, len(r[0]) / 50), flush=True)
        for a in r[0]:
            n = m.b("tick")
            # After a slow frame, the next one comes later.  There is none after the summit.
            while m.b("tick") == n and m.b("zone") < end: g.run(1, int(a))
        if m.b("zone") == end: break
        # The same in the game?  In a camp, they get their strength back.
        assert zone != m.b("zone") or (m.ram[m.sym["VARS"]:m.sym["looses"]] == s.ram[m.sym["VARS"]:m.sym["looses"]]).all(), "different from the solver in part %d: " % part + g.errors()
        zone = m.b("zone"); g.run(1)
    done = m.b("zone") == end and m.b("ropes") == 3
    t = "%d:%02x" % (m.b("minutes"), m.b("seconds")); g.playing = 0; save_png(m.image(), os.path.join(root, "build", ("practice%d.png" if practice else "summit%d.png") % seed)); g.run(300)
    np.array(g.log, np.uint8).tofile(os.path.join(root, "build", ("practice%d.dat" if practice else "climb%d.dat") % seed))
    print("seed %d: the end, after %s and %d m: %s%s" % (seed, t, m.w("height") / 4, g.errors(), "" if g.clean(m.frames // 200) and done else "  FAILED"), flush=True)
    return done and g.clean(m.frames // 200)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "rules": rules()
    elif args[0] == "practice": import solve; solve.build(); sys.exit(not climb(1, True))
    elif args[0] == "one": sys.exit(not (play(int(args[2])).clean(9000 // 200) if args[1] == "random" else climb(int(args[2]))))
    else:
        lib(); n = int((args + ["6"])[1])                   # One process for every seed.
        if args[0] == "climb": import solve; solve.build()
        for i in range(1, n + 1, 2):
            for p in [subprocess.Popen([sys.executable, __file__, "one", args[0], str(k)] + ["rom"] * ROM) for k in range(i, min(i + 2, n + 1))]: ok &= not p.wait()
        print("ALL OK" if ok else "FAILED"); sys.exit(not ok)
