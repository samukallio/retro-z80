"""Automated tests for DISPATCH, in the headless machine model of the library.

  python tools/test.py                  Everything below, in several processes
  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py maps [seeds]     Railways of every level, checked by a second program
  python tools/test.py demo [minutes]   The plans of the game: no train may get lost
  python tools/test.py bot [games]      A bot with the speed of a human plays from level 1
  python tools/test.py random [minutes] Random buttons in all modes
  Add "rom" to use the finished ROM image.

While a game runs, the picture is compared with one that is drawn here from the state of the game, the
VRAM with the copy in RAM, and slow frames, stray memory accesses and writes to the program are counted.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
SINGLE, TOGETHER, DUEL = range(3)
FREE, WAITS, RUNS, ARRIVED, CRASHED = range(5)
DIRECTIONS = {1: -1, 2: 0, 4: 1}


class Train:
    """One of the trains in the RAM.  Attributes are the names after T_, in lower case."""
    def __init__(s, m, i): s.__dict__.update(m=m, a=m.sym["trains"] + i * m.sym["T_SIZE"])
    def __getattr__(s, k):
        o = s.a + s.m.sym["T_" + k.upper()]
        if k in ("x", "time", "stage", "length"): return s.m.w(o)
        if k in ("route", "plan"): return [s.m.b(o, i) for i in range(9)]
        if k == "places": return [(s.m.b(o, 2 * i), s.m.b(o, 2 * i + 1)) for i in range(4)]
        return s.m.b(o)
    def __setattr__(s, k, v):
        o = s.a + s.m.sym["T_" + k.upper()]
        if k in ("x", "time", "stage", "length"): v = (v & 255, v >> 8 & 255)
        for i, b in enumerate(v if isinstance(v, (list, tuple)) else (v,)): s.m.poke(o, b, i)


class Game:
    def __init__(s, seed, mode=SINGLE, level=1, start=True):
        s.m = m = new(seed, ROM); s.r = random.Random(seed)
        s.slow = s.glitches = s.checks = s.bad = s.bad2 = s.playing = s.frames = s.worst = 0; s.late = 1
        s.sym = m.sym; s.trains = [Train(m, i) for i in range(8)]
        s.run((500 if ROM else 60) + seed % 50)
        if not start: return
        m.poke("start_level", level); m.poke("menu_line", mode); s.tap(A)
        while not m.b("freeze"): s.run()
        s.playing = 1

    def run(s, n=1, b=0, b2=0):
        for _ in range(n):
            m = s.m; m.frame(b, b2); s.glitches += m.glitches
            if s.playing:
                s.frames += 1; s.slow += not m.stat(3); s.worst = max(s.worst, 159744 - m.halted) if m.halted else s.worst; s.check()

    def tap(s, b, b2=0): s.run(2, b, b2); s.run(3)
    def page(s, name): return s.m.ram[s.sym[name]:][:0x90]
    def edges(s, n): return [d for d in DIRECTIONS if s.m.b("EDGES", n) & d]
    def switches(s): return [n for n in range(128) if len(s.edges(n)) == 2]
    def auto(s):
        """Let the computer play, as in the demo."""
        s.m.poke("demo", 1); s.m.poke("title_timer", 0); s.m.poke("title_timer", 0, 1)
    def over(s): return not (s.m.b("players", 3) and s.m.b("players", 10))
    def score(s, p=0): return int("%02x%02x%02x" % tuple(s.m.b("players", 7 * p + 4 + i) for i in (2, 1, 0)))

    def check(s):
        """Compare the picture."""
        m = s.m; late, s.late = s.late, m.b("late")
        s.steady = not late and not s.late and m.b("frame_ready")       # Nothing is being changed.
        if s.frames % 7 or not s.steady: return
        if s.over() or not m.b("level"): return
        # The VRAM is equal to SHADOW right after an interrupt, if nothing is left in DIRTY.
        dirty = np.unpackbits(m.ram[s.sym["DIRTY"]:][:256], bitorder="little").reshape(256, 8).astype(bool)
        vram = m.vram.copy()
        for g in m.ram[s.sym["LIST"]:][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        s.checks += 1; s.bad += bool(((m.ram[0x4000:0x6000] != vram).reshape(256, 8, 4).any(2) & ~dirty).any())


def rows(s, name, n, w, off=0):
    """A bitmap of the program as an array of pixels."""
    return np.unpackbits(s.m.ram[s.sym[name] + off:][:n * w].copy(), bitorder="little").reshape(n, w * 8)


def tracks(s):
    """The tracks, drawn from what the game says that the picture shows, and where to compare them."""
    im = np.zeros((280, 256), np.uint8); shown = s.page("SHOWN"); edges = s.page("EDGES")
    diagonal = [rows(s, "track_diagonal", 32, 3, 96 * i) for i in range(3)]; straight = [rows(s, "track_straight", 4, 3, 12 * i) for i in range(3)]
    for n in range(128):
        x, y = 32 + 24 * (n >> 4), 36 + 24 * (n & 15)
        for d in s.edges(n):
            style = 1 if shown[n] & d << 3 else 0 if shown[n] & d else 2
            if d == 2: im[y - 2:y + 2, x:x + 24] |= straight[style]
            if d == 4: im[y - 4:y + 28, x:x + 24] |= diagonal[style]
            if d == 1: im[y - 28:y + 4, x:x + 24] |= diagonal[style][::-1]
    disc = rows(s, "disc", 8, 2)
    for n in s.switches():
        x, y = 32 + 24 * (n >> 4), 36 + 24 * (n & 15)
        im[y - 4:y + 4, x:x + 8] = (im[y - 4:y + 4, x:x + 8] | disc[:, :8]) & disc[:, 8:]
    return im[:256]


def expected(s):
    """The whole map with trains and cursors, except for the signs and platforms, which are copied."""
    m = s.m; ground = np.unpackbits(m.ram[0x6000:0x8000].copy(), bitorder="little").reshape(256, 256)
    im = ground.copy(); im[32:240, 32:224] = tracks(s)[32:240, 32:224]
    cover = im.copy()
    for t in s.trains:
        if t.state in (RUNS, ARRIVED):
            for i, (x, y) in enumerate(t.places):
                if x and i < t.cars:
                    car = np.unpackbits(m.ram[t.a + s.sym["T_IMAGE"]:][:26].copy(), bitorder="little").reshape(13, 16) if not i else rows(s, "gfx_wagons", 13, 2, 26 * t.kind)
                    w = 7 + (x % 8 == 0); im[y - 7:y + 6, x - 7:x + w] = car[:, 1:8 + w]
            for lane, x in ((t.route[0], 0), (t.route[8], 232)):
                y = 36 + 24 * lane
                if x == 0 and t.x < 64 * 128 or x and t.x >= 220 * 128: im[y - 8:y + 9, x:x + 16] = cover[y - 8:y + 9, x:x + 16]
    for p in range(m.b("player_count")):
        n = m.b("players", 7 * p); x, y = 24 + 24 * (n >> 4), 36 + 24 * (n & 15)
        im[y - 9:y + 9, x:x + 24] |= rows(s, "gfx_cursor%d" % (p + 1), 18, 3)
    return ground, im


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-62s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


# --- Prepared situations -----------------------------------------------------------------------

def railway(s, lanes):
    """Replace the railway.  lanes = {lane: 8 x directions, as in "-\\/", or two of them like "-\\"}, in
    the form of a list with a string for every column."""
    m = s.m
    for name in "EDGES", "DIRS", "LIT", "REACH": s.page(name)[:] = 0
    s.page("SHOWN")[:] = 255; m.ram[0x4000:0x8000] = 0; m.ram[s.sym["DIRTY"]:][:256] = 255
    value = {"/": 1, "-": 2, "\\": 4}
    for lane, columns in lanes.items():
        for c, text in enumerate(columns):
            n = c * 16 + lane; e = [value[t] for t in text]
            if e: m.poke("EDGES", sum(e), n); m.poke("DIRS", e[0], n)
            if c == 7:
                for d in e: m.poke("EDGES", 2, n + 16 + DIRECTIONS[d]); m.poke("DIRS", 2, n + 16 + DIRECTIONS[d])
    number = 0
    for lane in range(9):
        used = m.b("EDGES", 128 + lane); m.poke("platforms", number if used else 255, lane); number += bool(used)
    first = [l for l in range(9) if m.b("EDGES", l)]; m.poke("entry_count", len(first))
    for i, l in enumerate(first): m.poke("entries", l, i); m.poke("signs", 255, i)
    m.ram[s.sym["bar_shown"]:][:32] = 0
    for t in s.trains: m.ram[t.a:][:s.sym["T_SIZE"]] = 0
    m.poke("spawn_count", 0); m.poke("trains_left", 50); m.poke("freeze", 0)
    for p in range(m.b("player_count")): m.poke("players", s.switches()[0], 7 * p); m.poke("players", 255, 7 * p + 1)


def put(s, i, lane, dest, x=24, kind=0, speed=64, state=RUNS):
    """Train i comes in on a lane.  x must be in front of column 0."""
    t = s.trains[i]; s.m.ram[t.a:][:s.sym["T_SIZE"]] = 0
    t.x = x * 128; t.speed = speed; t.kind = kind; t.dest = dest; t.cars = (2, 4, 3)[kind]; t.route = [lane] + [0] * 8
    t.stage = 12288 // speed; t.length = t.stage * (t.cars + 1) // 2; t.time = s.m.w("clock") + (32 - x) * 512 // speed
    t.plan = [99] * 9; t.image_wrong = 9; t.moved = 1; t.state = state
    return t


def message(s):
    """The text below the map."""
    font = {bytes(s.m.ram[s.sym["font_data"] + 8 * i:][:8]): chr(32 + i) for i in range(64)}
    a = 0x4000 + 32 * s.sym["MESSAGE_ROW"]
    return "".join(font.get(bytes(s.m.ram[a + c + 32 * r] for r in range(8)), "?") if any(s.m.ram[a + c + 32 * r] for r in range(8)) else " " for c in range(32)).strip()


def settle(s):
    """Run until the picture shows the current state.  Tracks that change need several frames."""
    for _ in range(300):
        s.run(); used = s.page("EDGES") > 0
        if s.steady and not s.m.b("phase") and (s.page("SHOWN") == s.page("DIRS") + 8 * s.page("LIT"))[used].all(): return True


def picture(s, name):
    settle(s); ground, want = expected(s); got = s.m.shadow()
    expect("picture: " + name, int((ground[32:240, 32:224] != tracks(s)[32:240, 32:224]).sum() + (got[32:240] != want[32:240]).sum()), 0)


# Lanes 2 and 4 join in lane 3.  From there, a switch leads to 1, 2 and 3, and lane 7 is on its own.
MAP = {2: ["-", "\\", "", "", "", "-", "-", "-"], 3: ["", "", "-", "-", "-/", "-\\", "-", "-"],
       4: ["-", "/", "", "", "", "", "-", "-"], 7: ["-", "-", "-\\"] + ["-"] * 5, 8: [""] * 3 + ["-"] * 5}


def rules():
    def fresh(seed=1, mode=SINGLE, level=3):
        g = Game(seed, mode, level); g.run(120); railway(g, MAP); g.m.poke("players", 4, 3); g.m.poke("players", 4, 10); return g
    g = fresh(); m = g.m
    plat = {2: 0, 3: 1, 4: 2, 7: 3, 8: 4}
    def one(lane, dest, **k): t = put(g, 0, lane, dest, **k); return t
    def until(t, n=900):
        for i in range(n):
            g.run()
            if t.state not in (WAITS, RUNS): return i
        return None
    # Right and wrong platform.
    t = one(2, plat[4]); g.run(10)
    expect("the train is hollow while its route is wrong", (t.wrong, m.b("LIT", 0x53), m.b("LIT", 0x80 + 4)), (1, 2, 0))
    m.poke("players", 0x43); g.tap(A); expect("A changes the switch", m.b("DIRS", 0x43), 1); g.tap(A); expect("... and back", m.b("DIRS", 0x43), 2)
    m.poke("DIRS", 4, 0x53); g.run(4); expect("the lit route follows the switch, and the train is white", (t.wrong, m.b("LIT", 0x53), m.b("LIT", 0x84)), (0, 4, 2))
    picture(g, "a train on a lit route")
    s0 = g.score(); until(t); expect("right platform: points for the level, nothing lost", (g.score() - s0, m.b("players", 3)), (30, 4))
    g.run(120); expect("the train is gone", t.state, FREE); picture(g, "nothing is left of it")
    t = one(2, plat[2], kind=1); s0 = g.score(); until(t)
    expect("wrong platform", (g.score() - s0, m.b("players", 3), m.b("count_wrong"), message(g)), (0, 3, 1, "TRAIN %d WENT TO PLATFORM %d" % (plat[2] + 1, plat[4] + 1)))
    c = m.w("clock"); g.run(40); expect("the game stands still after a mistake", m.w("clock"), c)
    g.run(60); expect("... and goes on, without the message", (m.w("clock") > c, message(g)), (True, ""))
    # The switch counts when the first car is there.
    for dx, want in ((-3, 1), (3, 2)):
        m.poke("DIRS", 2, 0x43); t = one(2, 0)
        while t.x // 128 < 128 + dx: g.run()
        m.poke("DIRS", 1, 0x43); g.run(12); expect("a switch %s" % ("just before the train still counts" if dx < 0 else "behind the first car does not change its way"), t.route[5], 2 if want == 1 else 3)
        while t.state: g.run()
        g.run(100)
    # Collisions.
    def crash(name, trains, want, frames=700):
        m.poke("players", 4, 3); n = m.b("count_crash")
        ts = [put(g, i, *a, **k) for i, (a, k) in enumerate(trains)]; hit = 0
        for _ in range(frames):
            g.run()
            if any(t.state == CRASHED for t in ts): hit = 1; break
        expect(name, hit, want); text = message(g); live = m.b("players", 3)
        g.run(160)
        for t in g.trains: t.state = FREE
        m.ram[g.sym["trains"]:][:8 * g.sym["T_SIZE"]] = 0
        m.ram[0x4000:0x6000] = m.ram[0x6000:0x8000]; m.ram[g.sym["DIRTY"]:][:256] = 255
        return text, live
    for n in (0x43, 0x53): m.poke("DIRS", 2 if n == 0x43 else 4, n)
    text, live = crash("two trains side by side meet where the tracks join", [((2, 0), {}), ((4, 1), {})], 1)
    expect("... which costs one life, and says why", (live, text), (3, "TRAINS 1 AND 2 COLLIDED"))
    crash("one after the other is fine", [((2, 0), {"x": 30}), ((4, 1), {"x": 0})], 0)
    crash("a fast train runs into a slow one", [((2, 0), {"x": 31, "speed": 40}), ((2, 1), {"x": 0, "speed": 66, "kind": 2})], 1)
    crash("side by side on tracks that do not meet", [((2, 0), {}), ((7, 3), {})], 0)
    crash("a train next to a switch where the other one turns away", [((7, 3), {"x": 31}), ((4, 3), {"x": 31})], 0)
    # Cursor.
    m.poke("players", 0x43); g.tap(DOWN); expect("down", hex(m.b("players")), "0x27")
    g.tap(UP); up = m.b("players"); g.tap(RIGHT); expect("up, right", (hex(up), hex(m.b("players"))), ("0x43", "0x53"))
    g.tap(LEFT); expect("left", hex(m.b("players")), "0x43"); g.tap(LEFT); g.run(30, LEFT); expect("nothing more on the left", hex(m.b("players")), "0x27")
    g.run(40, RIGHT); expect("a held direction repeats", hex(m.b("players")), "0x53")
    put(g, 0, 2, 0, x=26); put(g, 1, 7, 0, x=10); g.tap(B); a = m.b("players"); g.tap(B); b = m.b("players"); g.tap(B)
    expect("B: the switch of the next train, then the one after it", (hex(a), hex(b), hex(m.b("players"))), ("0x27", "0x43", "0x27"))
    # Pause
    g.tap(START); c = m.w("clock"); g.run(50); expect("pause", (m.w("clock"), message(g)), (c, "PAUSED    B: QUIT")); g.tap(START); g.run(5); expect("... and on", m.w("clock") > c)
    # Signs
    g = fresh(3); m = g.m; t = put(g, 0, 2, 3, state=WAITS); t.timer = 60; t.x = 8 * 128; g.run(20); expect("the sign announces the train", m.b("signs") & 63, 4)
    g.run(70); expect("... and then it comes", (t.state, m.b("signs") & 63), (RUNS, 0)); picture(g, "a train that leaves its sign")
    # End of a level, and of the game.
    m.ram[g.sym["trains"]:][:8 * g.sym["T_SIZE"]] = 0; m.poke("players", 2, 3); m.poke("mistakes", 0); s0 = g.score(); m.poke("trains_left", 0); g.run(30)
    expect("end of a level: bonus, and one train back", (g.score() - s0, m.b("players", 3), message(g)), (500, 3, "NO MISTAKES: 500 POINTS")); g.run(160); expect("next level", m.b("level"), 4)
    g.run(100); railway(g, MAP); m.poke("players", 1, 3); s0 = g.score(); t = put(g, 0, 7, 0); until2 = 0
    while m.b("players", 3) and until2 < 900: g.run(); until2 += 1
    g.playing = 0; g.run(100); rec = m.w("RECORD", 2); expect("game over, and a record", (m.b("players", 3), rec), (0, m.w("players", 4)))
    expect("no glitches in the picture (%d checks)" % g.checks, (g.bad, g.glitches, m.stat(4), m.stat(5)), (0, 0, 0, 0))
    g.tap(A); g.run(50); expect("back to the title", m.b("menu_line"), 0)
    # Duel
    g = Game(5, DUEL, 2); m = g.m; g.run(100); e = g.page("EDGES").reshape(9, 16)
    expect("duel: both halves are the same", bool((e[:, :4] == e[:, 5:9]).all() and not e[:, 4].any()))
    expect("duel: both number their platforms from 1", [m.b("platforms", i) for i in range(4)], [m.b("platforms", i) for i in range(5, 9)])
    for _ in range(12): g.tap(g.r.choice((UP, DOWN, LEFT, RIGHT)), g.r.choice((UP, DOWN, LEFT, RIGHT, B)))
    expect("duel: the cursors stay in their halves", (m.b("players") & 15 < 4, m.b("players", 7) & 15 > 4), (True, True))
    m.ram[g.sym["trains"]:][:8 * g.sym["T_SIZE"]] = 0; m.poke("spawn_count", 0); lane = next(l for l in range(5, 9) if e[0, l])
    put(g, 0, lane, 7); g.run(700); expect("duel: a mistake below costs a life of player 2", (m.b("players", 3), m.b("players", 10)), (4, 3))
    print("ALL OK" if ok else "FAILED"); return ok


# --- Whole games -------------------------------------------------------------------------------

def perfect(s):
    """Set every switch as the plans of the trains need it, for the train that comes there first."""
    m = s.m; first = {}; clock = m.w("clock")
    for t in s.trains:
        if t.state in (WAITS, RUNS):
            plan = t.plan
            for c in range(t.column, 8):
                n = c * 16 + plan[c]; when = (t.time + c * t.stage - clock + 32768) % 65536
                if n not in first or when < first[n][0]: first[n] = when, {-1: 1, 0: 2, 1: 4}[plan[c + 1] - plan[c]]
    for n, (_, d) in first.items():
        if len(s.edges(n)) == 2: m.poke("DIRS", d, n)


def plans(seed, mode, level, minutes=4):
    """With perfect play, no train may be lost: this is what the game promises for every train it sends."""
    s = Game(seed, mode, level); m = s.m; lost = 0; maps = 1
    for _ in range(int(minutes * 3000)):
        s.run(); perfect(s)
        if m.b("level") != level: m.poke("level", level - 1); level_up = 1
        if m.b("mistakes"): lost += m.b("mistakes"); m.poke("mistakes", 0)
    n = int("%02x%02x" % (m.b("count_arrived", 1), m.b("count_arrived")))
    good = not lost and n > 5 * minutes and not errors(s)[1]
    return good, "%s, level %d: %d trains arrived, %d lost. %s" % (("single", "together", "duel")[mode], level, n, lost, errors(s)[0])


def errors(s):
    m = s.m; bad = s.bad + s.bad2 + s.glitches + m.stat(4) + m.stat(5)
    return "slow frames %.1f%%, picture %d wrong of %d, glitches %d, stray accesses %d" % (100 * s.slow / max(1, s.frames), s.bad + s.bad2, s.checks, s.glitches, m.stat(4) + m.stat(5)), bad


class Human:
    """Plays with the buttons: one every few frames, and some time to think before the next switch."""
    def __init__(s, game, pace, player=0): s.g = game; s.pace = pace; s.player = player; s.wait = 0; s.goal = None; s.level = 0; s.blind = {}; s.r = random.Random(pace)

    def target(s):
        """The first switch that is wrong for the next train, if the human has noticed that train."""
        g = s.g; m = g.m; first = {}; clock = m.w("clock")
        for i, t in enumerate(g.trains):
            if t.state not in (WAITS, RUNS) or m.b("mode") == DUEL and (t.route[0] > 4) != s.player: s.blind.pop(i, None); continue
            if s.blind.setdefault(i, m.frames + 2 * s.pace + s.r.randrange(20)) > m.frames: continue
            plan = t.plan
            for c in range(t.column, 8):
                n = c * 16 + plan[c]; when = (t.time + c * t.stage - clock + 32768) % 65536 - 32768
                if n in s.switches and (n not in first or when < first[n][0]): first[n] = when, {-1: 1, 0: 2, 1: 4}[plan[c + 1] - plan[c]]
        wrong = [(when, n) for n, (when, d) in first.items() if m.b("DIRS", n) != d]
        return min(wrong)[1] if wrong else None

    def buttons(s):
        g = s.g; m = g.m
        if m.b("level") != s.level or m.frames % 200 == 0:
            s.level = m.b("level"); s.switches = [n for n in g.switches() if m.b("mode") != DUEL or (n & 15 > 4) == s.player]
        if s.wait: s.wait -= 1; return 0
        goal = s.target()
        if goal is None: s.goal = None; return 0
        if goal != s.goal: s.goal = goal; s.wait = s.pace; return 0         # Think
        s.wait = s.pace - 1; here = m.b("players", 7 * s.player)
        if here == goal: return A
        way = {here: []}; queue = [here]
        for n in queue:
            for b in range(4):
                t = neighbour(s.switches, n, b)
                if t is not None and t not in way: way[t] = way[n] + [b]; queue.append(t)
        return 1 << way[goal][0] if goal in way else 0


def bot(seed, pace, mode=SINGLE, minutes=14):
    """A whole game from level 1 on."""
    s = Game(seed, mode, 1); m = s.m; humans = [Human(s, pace, p) for p in range(2 if mode == DUEL else 1)]; lost = {}; level = 1; was = 0
    for _ in range(minutes * 3000):
        s.run(1, *[h.buttons() for h in humans])
        if m.b("level") != level: level = m.b("level"); was = 0
        if m.b("mistakes") > was: lost[level] = lost.get(level, 0) + m.b("mistakes") - was; was = m.b("mistakes")
        if s.over(): break
    n = lambda k: int("%02x%02x" % (m.b(k, 1), m.b(k)))
    line = "a button every %2d frames: level %2d, score %6d, %3d arrived, %d wrong, %d collisions, %4d s, mistakes per level %s. %s" % (
        pace, level, s.score(), n("count_arrived"), n("count_wrong"), n("count_crash"), s.frames / 50, lost, errors(s)[0])
    return not errors(s)[1], line, level, lost


def random_play(seed, mode, minutes=3):
    """Random buttons, which also leave the game and start others."""
    s = Game(seed, mode, seed % 9 + 1); r = s.r; held = [0, 0]; levels = set(); pictures = 0
    for i in range(int(minutes * 3000)):
        for p in 0, 1:
            if r.random() < .2: held[p] = r.choice((0, 0, LEFT, RIGHT, UP, DOWN, A, A, B, UP | A, LEFT | B)) | (START if r.random() < .004 else 0)
        s.run(1, *held); levels.add(s.m.b("level"))
        if s.over() and s.r.random() < .5: s.m.poke("players", 4, 3); s.m.poke("players", 4, 10)
        if i % 400 == 399 and not s.m.b("crash_place") and not s.m.b("paused") and s.m.b("trains_left"):
            # Not if the game has ended in the meantime, which leaves no status line.
            if settle(s) and not s.m.b("crash_place") and s.m.shadow()[:16].any():
                ground, want = expected(s); pictures += 1
                s.bad2 += bool((ground[32:240, 32:224] != tracks(s)[32:240, 32:224]).any() or (s.m.shadow()[32:240] != want[32:240]).any())
    return not errors(s)[1], "%s, seed %d, levels %s, %d pictures. %s" % (("single", "together", "duel")[mode], seed, sorted(levels), pictures, errors(s)[0])


# --- Railways of many seeds --------------------------------------------------------------------

def parameters(m, mode, level):
    """What the program uses for a level, see start_map."""
    level = min(level, 9); p = [m.b("level_table", 14 * (level - 1) + i) for i in range(14)]
    if mode == DUEL: p[:8] = [m.b("duel_maps", 8 * (level > 3) + i) for i in range(8)]
    return p


def check_map(edges, p, reach, platforms, mode):
    """A list of everything that is wrong with a railway."""
    e = {n: [d for d in DIRECTIONS if edges[n] & d] for n in range(128) if edges[n]}; bad = []; low = mode == DUEL
    halves = [range(0, 4), range(5, 9)] if low else [range(9)]; step = lambda n, d: n + 16 + DIRECTIONS[d]
    into = {}
    for n, ds in e.items():
        for d in ds: into.setdefault(step(n, d), []).append((n, d))
    for lanes in halves:
        part = {n: ds for n, ds in e.items() if n & 15 in lanes}; ends = sorted({step(n, d) for n in part if n >= 112 for d in part[n]})
        entries = [n for n in part if n < 16]; switches = [n for n in part if len(part[n]) == 2]
        for n in part:
            if len(part[n]) > 2: bad.append("three tracks")
            if n >= 16 and n not in into: bad.append("a track that comes from nowhere")
            for d in part[n]:
                t = step(n, d)
                if t & 15 not in lanes: bad.append("a track that leaves the map")
                if t < 128 and t not in e: bad.append("a dead end")
                if t < 128 and (d == 1 and 4 in e[t] or d == 4 and 1 in e[t]): bad.append("a track that turns back")
                if len(part[n]) == 2 and t < 128 and len(e[t]) == 2: bad.append("two switches in a row")
            if 4 in part[n] and 1 in e.get(n + 1, []): bad.append("tracks that cross")
        goals = {n: {n} for n in ends}
        for n in sorted(part, reverse=True): goals[n] = set().union(*(goals[step(n, d)] for d in part[n]))
        if not p[2] <= len(ends) <= p[3]: bad.append("%d platforms" % len(ends))
        if not p[4] <= len(switches) <= p[5]: bad.append("%d switches" % len(switches))
        if len(entries) != p[0]: bad.append("%d entries" % len(entries))
        if any(len(goals[n]) < p[6] for n in entries): bad.append("an entry with too few platforms")
        if set().union(*(goals[n] for n in entries)) != set(ends): bad.append("a platform without an entry")
        if sum(len({frozenset(goals[step(n, d)]) for d in part[n]}) == 1 for n in switches) > p[7]: bad.append("too many useless switches")
        if [platforms[n & 15] for n in ends] != list(range(len(ends))): bad.append("wrong numbers")
        bit = {n: 1 << i for i, n in enumerate(ends)}
        if any(reach[n] != sum(bit[t] for t in goals[n]) for n in part): bad.append("REACH is wrong")
        # Every switch can be selected from every other one, and in how many steps?
        near = {n: {t for b in range(4) for t in [neighbour(switches, n, b)] if t is not None} for n in switches}; far = 0
        for n in switches:
            seen, border, steps = {n}, {n}, 0
            while border: border = set().union(*(near[t] for t in border)) - seen; seen |= border; steps += bool(border)
            far = max(far, steps)
            if len(seen) < len(switches): bad.append("a switch that the cursor cannot reach")
    return bad, len(switches), far


def neighbour(switches, n, button):
    """Where the cursor goes from switch n: 0 = left, 1 = right, 2 = up, 3 = down."""
    best = None, 255
    for t in switches:
        dx, dy = (t >> 4) - (n >> 4), (t & 15) - (n & 15); main, side = ((-dx, dy), (dx, dy), (-dy, dx), (dy, dx))[button]
        cost = main + abs(side) + 8 * (abs(side) > main)
        if main > 0 and cost < best[1]: best = t, cost
    return best[0]


def maps(count):
    """Let the program make railways without showing them: its title calls a small routine instead."""
    good = True
    for mode, levels in (SINGLE, range(1, 10)), (DUEL, (1, 4)):
        for level in levels:
            s = Game(level, start=False); m = s.m; p = parameters(m, mode, level); a, free = m.sym["read_input"], 0x3F80
            m.poke("demo", 0)
            for i, v in enumerate(p): m.poke("parameters", v, i)
            m.poke("mode", mode); m.poke("level", level); m.poke("seed", level * 77 + 1); m.ram[m.sym["trains"]:][:624] = 0
            call = m.sym["make_railway"]; flag = free + 32
            # wait: ld a, (flag) / or a / jr z, wait / call make_railway / xor a / ld (flag), a / jr wait
            m.ram[free:][:15] = [0x3A, flag & 255, flag >> 8, 0xB7, 0x28, 0xFA, 0xCD, call & 255, call >> 8, 0xAF, 0x32, flag & 255, flag >> 8, 0x18, 0xF1]
            m.ram[flag] = 0; m.ram[a:][:3] = [0xC3, free & 255, free >> 8]; s.run(3); seen = set(); errors = {}; slowest = 0; number = far = total = 0
            for _ in range(count):
                v = s.r.randrange(1, 65536); m.poke("seed", v & 255); m.poke("seed", v >> 8, 1); m.ram[flag] = 1; t = 0
                while m.ram[flag] and t < 900: m.frame(); t += 1
                slowest = max(slowest, t); total += t; e = s.page("EDGES").copy(); seen.add(bytes(e))
                bad, n, f = check_map(e, p, s.page("REACH"), [m.b("platforms", i) for i in range(9)], mode); far = max(far, f); number += n
                d = s.page("DIRS")
                if any(d[n] & (d[n] - 1) or d[n] & ~e[n] or bool(d[n]) != bool(e[n]) for n in range(0x90)): bad.append("a switch that is not set")
                for b in bad: errors[b] = errors.get(b, 0) + 1
            good &= not errors
            print("%s level %d: %d railways, %d different, %.1f switches, cursor needs up to %d steps, %.1f frames, at most %d. %s" % (("single", "", "duel")[mode], level, count, len(seen), number / count, far, total / count, slowest, errors or "ok"), flush=True)
    print("ALL OK" if good else "FAILED"); return good


def show(result):
    print(("ok     " if result[0] else "WRONG  ") + result[1], flush=True); return result[0]


def parallel(jobs, limit=5):
    """Run this file with every list of arguments, a few at the same time."""
    good = True; running = []
    for job in jobs + [None] * limit:
        if len(running) >= limit or job is None and running:
            p = running.pop(0); out = p.communicate()[0]; print(out, end="", flush=True); good &= not p.returncode
        if job: running.append(subprocess.Popen([sys.executable, __file__, *map(str, job)] + ["rom"] * ROM, stdout=subprocess.PIPE, text=True))
    return good


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]; lib(); what = args[0] if args else "all"; n = [int(a) for a in args[1:]]
    if what == "rules": good = rules()
    elif what == "maps": good = maps(*n or [200])
    elif what == "demo": good = parallel([("plan", k, mode, level, *n) for k, (mode, level) in enumerate([(SINGLE, l) for l in range(1, 10)] + [(TOGETHER, 9), (DUEL, 2), (DUEL, 5), (DUEL, 9), (SINGLE, 14)])])
    elif what == "plan": good = show(plans(*n))
    elif what == "bot": good = parallel([("game", seed, pace, SINGLE) for pace in (8, 14, 22, 32) for seed in range(1, 1 + (n or [3])[0])] + [("game", 1, 14, DUEL)])
    elif what == "game": good = show(bot(*n))
    elif what == "random": good = parallel([("noise", seed, seed % 3, *n) for seed in range(1, 10)])
    elif what == "noise": good = show(random_play(*n))
    else: good = all([parallel([(k,)]) for k in ("rules", "maps", "demo", "random", "bot")]); print("EVERYTHING OK" if good else "FAILED")
    sys.exit(not good)
