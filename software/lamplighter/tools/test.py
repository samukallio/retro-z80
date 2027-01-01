"""Automated tests for LAMPLIGHTER, in the headless machine model of the library.

  python tools/test.py rules            Lamps, vials, noises, guards, keys, doors, lives and records
  python tools/test.py levels [level]   Plays tools/solutions.txt: every level can be finished, with all coins and unseen
  python tools/test.py random [runs] [first seed]    Random buttons, also in the menus
  python tools/test.py all              All of these, at the same time

All of them use the finished ROM image, lamplighter.bin.  Lights and shadows are compared with a model that follows
a ray to every pixel, and does not share any code with the game.
"""
import random, subprocess, sys, time
from multiprocessing import Pool
from play import *
from solve import pack, prepare, solutions, unpack

ROWS = 26
BEAM, LAMP, ROUND, STAR = 56, 44, 40, 28    # Radii, as in gfx.py
# The program changes these bytes of itself.
OWN = (("limit_left", 1), ("limit_right", 1), ("fill_offset1", 1), ("fill_offset2", 1), ("fill_jump", -1), ("fill_step", 1), ("fill_step", 2),
       ("sprite_shift1", 1), ("sprite_shift2", 1), ("sight_offset", 1), ("sight_axis", 1), ("send_end", -1), ("send_step", 1),
       ("erase_step", 1), ("erase_end", -1))
ok = True


def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-60s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)), flush=True)


# --- The expected picture --------------------------------------------------------

def light(opaque, x, y, radius, direction=None):
    """All pixels of the level that a light shines on."""
    py, px = np.mgrid[0:ROWS * 8, 0:256] + .5
    dx, dy = px - x, py - y
    lit = dx ** 2 + dy ** 2 < radius ** 2
    if direction is not None:
        turn = (np.degrees(np.arctan2(-dy, dx)) - direction * 22.5 + 180) % 360 - 180
        lit &= abs(turn) < 30
    ys, xs = np.nonzero(lit)
    free = np.ones(len(ys), bool)
    for k in np.linspace(0, 1, 2 * radius)[1:-1]:
        free &= ~opaque[(y + dy[ys, xs] * k).astype(int) >> 3, (x + dx[ys, xs] * k).astype(int) >> 3]
    out = np.zeros(lit.shape, bool); out[ys, xs] = free
    return out


def expected_light(m):
    cells = m.ram[m.sym["MAP"]:][:ROWS * 32].reshape(ROWS, 32)
    opaque = (cells & 1).astype(bool)
    lit = np.zeros((ROWS * 8, 256), bool)
    for i in range(12):
        state, x, y = m.ram[m.sym["LAMPS"] + 6 * i:][:3].astype(int)
        if state in (1, 4): lit |= light(opaque, x * 8 + 4, y * 8 + 4, LAMP)
    for g in guards(m):
        if g.type < 3: lit |= light(opaque, g.x, g.y, *((BEAM, g.dir) if g.type == 1 else (ROUND,)))
    if m.b("thief_star"): lit |= light(opaque, m.b("thief_x"), m.b("thief_y"), STAR)
    return lit, np.kron(opaque, np.ones((8, 8), bool))


def wrong_light(m):
    """The pixels that are wrong.  At the edge of a light, one pixel more or less is right."""
    want, walls = expected_light(m)
    got = ~(np.unpackbits(m.ram[0x4000:0x5A00] ^ m.ram[0x6000:0x7A00], bitorder="little").reshape(ROWS * 8, 256).astype(bool))
    ignore = walls.copy()
    for i in range(8):                      # Sprites
        a = m.sym["sprites"] + 8 * i
        if m.b(a + 1): x, y = m.b(a + 2), m.b(a + 3); ignore[max(0, y - 8):y + 8, max(0, x - 8):x + 8] = True
    wrong = (want != got) & ~ignore
    edge = np.zeros(want.shape, bool)
    for i in range(-1, 2):
        for j in range(-1, 2): edge |= np.roll(want, (i, j), (0, 1)) != want
    return wrong & ~edge


class Watch:
    """Checks that are made all the time."""
    def __init__(s, m):
        s.m = m; end = m.sym["code_end"]
        s.code = np.frombuffer(open(ROM, "rb").read()[:end], np.uint8)
        s.same = np.ones(end, bool); s.same[[m.sym[n] + i for n, i in OWN]] = False
        s.problems = []; s.worst = 0; s.slow = s.steps = 0

    def note(s, text):
        if len(s.problems) < 5: s.problems.append("frame %d: %s" % (s.m.frames, text))

    def frame(s, buttons=0):
        m = s.m; m.frame(buttons)
        if m.glitches: s.note("%d glitches" % m.glitches)

    def program(s):
        m = s.m
        if (m.ram[:len(s.code)] != s.code)[s.same].any(): s.note("the program has changed")
        if m.bad_accesses: s.note("%d stray accesses" % m.bad_accesses)
        if m.stat(7) < m.sym["QUEUE"] + 256 and m.stat(7) > m.sym["SAVED"]: s.note("stack at %04X" % m.stat(7))

    def step(s, buttons=0):
        m = s.m; n = m.b("ready"); frames = 0
        while m.b("ready") == n or not m.b("list_ready") and not m.b("outcome"):
            s.frame(buttons); frames += 1
            if frames > 60: raise AssertionError("The game hangs, frame %d" % m.frames)
        s.steps += 1; s.worst = max(s.worst, frames); s.slow += frames > 2
        return frames

    def picture(s):
        """The VRAM after the next vertical blank has to be what SHADOW is now."""
        bad = int(wrong_light(s.m).sum())
        if bad > 2: s.note("%d pixels of light are wrong" % bad)   # A ray that only touches a corner can go both ways.
        return s.m.shadow()[:ROWS * 8, :248].copy()

    def walls(s):
        """Nobody is ever in a wall."""
        m = s.m
        if m.b("no_thief") or not m.b("step_count"): return
        cells = m.ram[m.sym["MAP"]:][:ROWS * 32].reshape(ROWS, 32) & 2
        x, y = m.b("thief_x"), m.b("thief_y")
        if (x, y) == (128, 128): return     # Not in the level yet
        if cells[y - 5 >> 3:(y + 4 >> 3) + 1, x - 5 >> 3:(x + 4 >> 3) + 1].any(): s.note("the thief in a wall at %d, %d" % (x, y))
        for g in guards(m):
            if cells[g.y - 7 >> 3:(g.y + 6 >> 3) + 1, g.x - 7 >> 3:(g.x + 6 >> 3) + 1].any(): s.note("a guard in a wall at %d, %d" % (g.x, g.y))

    def compare(s, seen, want):
        bad = (seen[:ROWS * 8, :248] != want).sum()
        if bad: s.note("%d pixels on the screen are wrong" % bad)


# --- Levels ----------------------------------------------------------------------

def play_level(i):
    level = prepare()[i]; log = unpack(solutions()[level.name])
    m = begin(i); w = Watch(m); pending = None
    for k, b in enumerate(log):
        w.step(b)
        if pending is not None: w.compare(m.image(), pending); pending = None
        if k % 16 == 5 and not m.b("outcome") and m.b("list_parts") == 1: pending = w.picture()
        if m.b("outcome"): break
    w.program()
    got = m.b("outcome"), m.b("times_seen"), m.b("coins")
    seconds = m.b("seconds") // 16 * 10 + m.b("seconds") % 16 + 60 * m.b("seconds", 1)
    minutes, _, rest = level.time.partition(":")
    for _ in range(200): w.frame()          # The result
    marks = m.b("level_marks", i); m.close()
    return i, level.name, got == (2, 0, len(level.find("$"))) and marks == 15 and not w.problems, got, marks, seconds, int(minutes) * 60 + int(rest), w.worst, w.slow, w.steps, w.problems


def levels(numbers):
    with Pool(min(4, len(numbers))) as pool:
        for i, name, good, got, marks, seconds, limit, worst, slow, steps, problems in pool.imap(play_level, numbers):
            expect("%2d %-18s %2d of %2d s, worst step %d frames, %d of %d late" % (i + 1, name, seconds, limit, worst, slow, steps),
                   good or (got, marks, problems))


# --- Random play -----------------------------------------------------------------

def play_random(seed):
    r = random.Random(seed); level = r.randrange(12)
    m = new(seed, records(level)) if seed % 4 == 0 else begin(level, seed)
    w = Watch(m); buttons = 0; until = 0; last = None; worst = run = 0
    late = m.b("frames_late"); pictures = 0
    for f in range(3000):
        if f >= until:
            buttons = r.choice((LEFT, RIGHT, UP, DOWN, LEFT | UP, RIGHT | DOWN, RIGHT, DOWN, 0)) | r.choice((0, 0, 0, B)) | r.choice((0, 0, A))
            if r.random() < .01: buttons |= START
            until = f + r.choice((3, 10, 20, 40, 60))
        n = m.b("ready"); w.frame(buttons)
        # How long a step takes
        if m.b("ready") != n: worst = max(worst, run); run = 0
        elif m.b("list_left") and not m.b("outcome"): run += 1
        if not m.b("no_thief") and m.b("list_ready") and m.b("list_ready") == m.b("list_parts") and f % 50 > 46 and m.b("step_count") > 1 and not m.b("outcome"):
            want = w.picture(); pictures += 1
            if m.b("list_parts") == 1: w.frame(buttons); w.compare(m.image(), want)
        if f % 10 == 9: w.walls()
        if f % 100 == 99: w.program()
        if f % 500 == 499:
            a, b = m.b("frame_count"), m.b("music_frame"); w.frame(buttons)
            if m.b("frame_count") == a: w.note("the interrupt has stopped")
    w.program(); m.close()
    return seed, level, w.problems, pictures


def randoms(runs, first=1):
    with Pool(4) as pool:
        total = 0; bad = []
        for seed, level, problems, pictures in pool.imap_unordered(play_random, range(first, first + runs)):
            total += pictures
            if problems: bad.append((seed, level + 1, problems)); print("   ", bad[-1], flush=True)
    expect("%d runs of a minute, %d pictures compared" % (runs, total), not bad)


# --- Rules -----------------------------------------------------------------------

def place(m, x, y, direction=0): m.poke("thief_x", x); m.poke("thief_y", y); m.poke("thief_dir", direction)
def lamp(m, i): return m.b("LAMPS", 6 * i)


def until(m, done, steps):
    """How many steps it takes, or None."""
    for i in range(steps):
        if done(): return i
        step(m)


def rules():
    m = begin(1); g = lambda i=0: guards(m)[i]
    place(m, 120, 116); step(m, A); place(m, 30, 30); expect("a lamp goes out by hand", lamp(m, 0), 2)
    expect("... a guard who can see it notices that", until(m, lambda: g().state == 1, 40) is not None)
    expect("... and lights it again", until(m, lambda: lamp(m, 0) == 1, 300) is not None)
    expect("... and returns to its place", until(m, lambda: (g().state, g().x, g().y, g().dir) == (0, 224, 104, 8), 500) is not None)
    place(m, 30, 30); step(m, 0); step(m, A); expect("out of reach, and without vials, A does nothing", (lamp(m, 0), m.b("vial_time")), (1, 0))

    m = begin(2); place(m, 68, 128, 2); step(m, A)
    expect("a vial flies to a lamp, and it is wet", (until(m, lambda: lamp(m, 0) == 3, 30) is not None, m.b("vials")), (True, 2)); place(m, 30, 30)
    for _ in range(800): step(m)
    expect("... which nobody can light", lamp(m, 0), 3)

    m = begin(4); place(m, 84, 180, 0); step(m, A)
    expect("a vial breaks at a wall", until(m, lambda: not m.b("vial_time"), 30) is not None); place(m, 30, 30)
    expect("... but the guard is too far away to hear it", g().state, 0)
    place(m, 84, 140, 0); step(m, 0); step(m, A); until(m, lambda: not m.b("vial_time"), 30); place(m, 30, 30)
    expect("a noise that is closer makes it curious", (g().state, until(m, lambda: g().x < 100, 300) is not None), (1, True))
    expect("... until it has looked around", until(m, lambda: (g().state, g().x) == (0, 136), 600) is not None)

    m = begin(0); place(m, 24, 24)
    for _ in range(50): step(m)
    q = g(); place(m, q.x - 24, q.y)
    for _ in range(12): step(m); q = g(); place(m, q.x - 24, q.y)
    expect("in the dark behind a guard, nobody sees the thief", (m.b("thief_lit"), q.alarm), (0, 0))
    place(m, q.x + 32, q.y); step(m)
    expect("in front of its lantern, there is light", m.b("thief_lit"), 1)
    expect("... and it begins to run soon", until(m, lambda: g().state == 5, 12) is not None); expect("... which counts as seen", m.b("times_seen"), 1)
    place(m, 208, 184)                      # It knows for a moment where the thief goes.
    for _ in range(10): step(m)
    place(m, 160, 62); expect("... then it loses the thief in the dark", until(m, lambda: g().state == 3, 300) is not None)
    expect("... and returns to its route", until(m, lambda: g().state == 0, 600) is not None)
    place(m, 24, 24)
    for _ in range(50): step(m)
    expect("the way out is closed without the crown", m.b("outcome"), 0)
    q = g(); place(m, q.x, q.y); step(m); expect("who touches a guard is caught", m.b("outcome"), 1)
    for life in (2, 1):
        for _ in range(140): m.frame()
        expect("... and loses a life", m.b("lives"), life); m.poke("ready", 0); press(m, A); wait(m, lambda: m.b("ready") and m.b("list_ready"))
        expect("... and begins again", (m.b("outcome"), m.b("thief_x"), m.b("coins")), (0, 16, 0)); q = g(); place(m, q.x, q.y); step(m)
    for _ in range(600): m.frame()
    expect("after the last one, the title comes back", m.b("no_thief"), 1)

    m = begin(6); q = g(); expect("a guard has the key", q.key, 1)
    place(m, 212, 80); step(m); expect("a door stays closed without it", m.b("MAP", 8 * 32 + 25) & 3, 3)
    q = g(); place(m, q.x - 17 if q.dir < 4 else q.x, q.y if q.dir < 4 else q.y - 17); step(m, A); expect("A takes it from the belt", (g().key, m.b("has_key")), (0, 1))
    place(m, 212, 80); step(m); expect("... and it opens all doors", [m.b("MAP", a) & 3 for a in (8 * 32 + 25, 17 * 32 + 15)], [0, 0])

    m = begin(9); dog = guards(m)[0]; place(m, dog.x - 30, dog.y)
    expect("a dog smells the thief in the dark", until(m, lambda: guards(m)[0].alarm == 9, 6) is not None)
    expect("... and calls the guards", until(m, lambda: guards(m)[1].state, 60) is not None)
    place(m, 30, 180); expect("... and forgets", until(m, lambda: guards(m)[0].alarm == 0, 6) is not None)

    m = begin(8); f = next(q for q in guards(m) if q.y > 150); x = 120; place(m, x, 180)
    for b in (RIGHT, LEFT) * 6: step(m, b)
    expect("steps on gravel are loud", any(q.state for q in guards(m)))

    m = begin(11); place(m, 128, 104)
    until(m, lambda: m.b("thief_star"), 5); place(m, 24, 190); step(m); step(m)
    expect("the star shines wherever the thief is", (m.b("has_treasure"), m.b("thief_lit")), (1, 1))

    m = begin(3); press(m, START, 6)
    for _ in range(20): m.frame()
    n = m.b("step_count")
    for _ in range(50): m.frame()
    expect("Start stops the time", m.b("step_count"), n); press(m, A)
    for _ in range(20): m.frame()
    expect("... A goes on", m.b("step_count") != n); press(m, START, 6)
    for _ in range(20): m.frame()
    press(m, B)
    for _ in range(60): m.frame()
    expect("... and B gives up", m.b("no_thief"), 1)

    m = begin(4)
    for b in unpack(solutions()["THE DOORKEEPER"]):
        step(m, b)
        if m.b("outcome"): break
    for _ in range(200): m.frame()
    kept = m.ram[m.sym["RECORDS"]:][:16].tolist(); m = new(3, kept)
    for _ in range(60): m.frame()
    expect("the records are still there after a reset", (m.b("reached"), m.b("level_marks", 4)), (5, 15))
    kept[0] ^= 3; m = new(3, kept)
    for _ in range(60): m.frame()
    expect("... unless they are damaged", (m.b("reached"), m.b("level_marks", 4)), (0, 0))


if __name__ == "__main__":
    what, *more = sys.argv[1:] or ["all"]; start = time.time()
    if what == "all":
        jobs = [subprocess.Popen([sys.executable, __file__, *j]) for j in (["rules"], ["levels"], ["random"])]
        ok = not any([j.wait() for j in jobs])
    elif what == "rules": rules()
    elif what == "levels": levels([int(more[0]) - 1] if more else list(range(12)))
    elif what == "random": randoms(*map(int, more or [28]))
    print("%s: %s after %d s" % (what, "all ok" if ok else "FAILED", time.time() - start)); sys.exit(not ok)
