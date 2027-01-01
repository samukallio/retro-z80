"""Automated tests for APEX, in the headless machine model of the library.

  python tools/test.py                    Everything below, in several processes
  python tools/test.py rules              Situations that are set up by hand
  python tools/test.py race [starts]      A bot drives every stage from different starts
  python tools/test.py tour               All stages one after the other, the record, and a reset
  python tools/test.py random [minutes]   Random buttons
  Add "rom" to use the finished ROM image.

While a game runs, the road is compared with one that is drawn by model.py, the VRAM with the copy in RAM
outside of the cars and trees, and the picture that was really displayed with the VRAM.  Slow frames, stray
memory accesses, and changes of the program are counted.
"""
import random, subprocess, sys
from play import *
from bot import Bot, signed
import model
from machine import lib

ROM = "rom" in sys.argv
TITLE, START_MODE, RACE, END = range(4)
LEFT_PAGE, RIGHT_PAGE, STYLE_PAGE, DASH_PAGE = 0x3200, 0x3300, 0x3100, 0x3000
PATIENCE = 6            # Frames that a difference may last.  A long list is shown in two or three parts.
STAGES = 5


def column(b): return b >> 5 | (b & 31) << 3


class Game:
    def __init__(s, seed=1, stage=0, wait=0, start=True, check=True):
        s.m = m = new(seed, ROM); s.slow = s.frames = s.glitches = s.bad = s.checks = s.worst = s.changes = 0
        s.age = np.zeros(256, int); s.age2 = np.zeros((256, 32), int); s.before = None; s.check_on = check; s.notes = []
        s.profile = m.profile(1); s.code = None
        s.run((300 if ROM else 60) + wait)
        assert m.b("mode") == TITLE
        s.profile[:] = 0; s.code = m.ram[:m.sym["resident_end"]].copy(); s.touched = np.zeros(len(s.code), bool)
        if not start: return
        for _ in range(stage): s.tap(RIGHT, 8)
        s.tap(START, 1)
        while m.b("mode") != RACE: s.run()

    def run(s, n=1, b=0):
        for _ in range(n):
            s.m.frame(b); s.frames += s.m.b("mode") == RACE
            if s.code is not None: s.check()

    def tap(s, b, wait=6): s.run(5, b); s.run(wait)
    def get(s, name): return s.m.b(name)
    def note(s, *a):
        s.bad += 1
        if len(s.notes) < 4: s.notes.append(" ".join(map(str, a)))

    def check(s):
        m = s.m; r = m.ram; s.glitches += m.glitches
        if m.b("mode") == RACE: s.slow += not m.b("frame_ready")
        # Only the program itself, the lists, and the loader's switch may be executed.
        p = s.profile; wrong = p[m.sym["resident_end"]:m.sym["LIST"]].any() or p[0x7FCA:].any(); p[:] = 0
        if wrong: s.note(m.frames, "executes data")
        s.touched |= r[:len(s.code)] != s.code
        # Everything is written in the vertical blank, so a frame shows one state of the VRAM.
        if not np.array_equal(m.scr, m.vram): s.note(m.frames, "the picture is not the VRAM")
        if not s.check_on or not m.b("frame_ready"): return
        s.checks += 1
        shadow = r[0x4000:0x6000].reshape(256, 32)
        # The rows of the road
        if s.checks % 3 == 0:
            pixels = np.unpackbits(shadow, axis=1, bitorder="little"); pairs = m.b("pairs"); far = m.b("far_row")
            for y in range(m.b("top_row"), 256):
                src = y | 1 if pairs and y >= 184 else y
                style, left, right, dash = (int(r[q + src]) for q in (STYLE_PAGE, LEFT_PAGE, RIGHT_PAGE, DASH_PAGE))
                if style == 255: s.age[y] = 0; continue
                lx = None if left == 0x1F else 255 if left & 31 == 31 else column(left)
                rx = 255 if right == 255 else column(right)
                if left == 0x1F and right == 255: lx = 255
                dash = None if dash & 31 == 31 else column(dash); width = (max(0, y - 144) >> 5) + 1
                ways = [(style, lx, rx, dash)]
                # Far away there is only one style, and no line in the middle.  The variable already belongs to
                # the next picture.
                if y <= far: ways += [(6, lx, rx, None)]
                # While that is made, one bit of a value in these rows is inverted to mark the end.
                if y in (far, 183):
                    ways += [w for _, _, _, d in ways for w in ((style ^ 16, lx, rx, d), (style, column(left ^ 16), rx, d), (style, lx, column(right ^ 16), d))]
                    ways = [w for w in ways if w[0] < 24]
                good = any(np.array_equal(model.row(y, *w, width), pixels[y]) for w in ways); s.age[y] = 0 if good else s.age[y] + 3
                if s.age[y] > PATIENCE:
                    x = np.flatnonzero(model.row(y, *ways[0], width) != pixels[y]); s.note(m.frames, "row", y, "style", style, hex(left), hex(right), dash, "differs at", x[0], x[-1]); s.age[y] = -50
        # The VRAM
        old, s.before = s.before, (shadow.copy(), r[m.sym["boxes"]:][:80].reshape(20, 4).tolist())
        if old:
            d = old[0] != m.vram.reshape(256, 32); d[:136] = 0; d[222:252, 13:19] = 0
            for a, b, c, e in old[1]:
                if a != 255: d[b:e + 1, max(0, a - 1):c + 2] = 0
            s.age2 = np.where(d, s.age2 + 1, 0)
            if s.age2.max() > PATIENCE:
                y, x = np.nonzero(s.age2 > PATIENCE); s.note(m.frames, "VRAM differs, rows", y.min(), y.max(), "columns", x.min(), x.max()); s.age2[:] = -50

    def fine(s): return not (s.bad or s.glitches or s.touched.sum() > 90)
    def summary(s):
        return "%d frames, %.1f%% slow, %d pictures checked, %d wrong, %d stray accesses, %d bytes of the program changed%s" % (
            s.frames, 100 * s.slow / max(1, s.frames), s.checks, s.bad, s.glitches, s.touched.sum(), "".join("\n         " + n for n in s.notes))


good = True


def expect(name, got, want=True):
    global good
    ok = want(got) if callable(want) else got == want; good &= bool(ok)
    print("%s %s%s" % ("ok    " if ok else "WRONG ", name, "" if ok else ": %s" % (got,)), flush=True)


def rules():
    global good
    good = True; games = []
    def fresh(stage=0, clear=True):
        g = Game(stage=stage); games.append(g)
        if clear:
            for i in range(12): car(g, i, kind=255)
        return g
    def car(g, i, kind=0, ahead=1.5, x=0, speed=40):
        """A car `ahead` blocks in front of the player."""
        m = g.m; a = m.sym["cars"] + 8 * i; p = int((m.b("pos", 1) / 256 + m.w("pos", 2) + 536 / 256 + ahead) * 256)
        m.ram[a:a + 8] = [p & 255, p >> 8 & 255, p >> 16, speed, x & 255, x & 255, kind, 200]
    def speed(g, v=None):
        if v is not None: g.m.poke("speed", 0); g.m.poke("speed", v, 1)
        return g.m.b("speed", 1)
    def put_x(g, v): g.m.poke("player_x", 0); g.m.poke("player_x", v & 255, 1)
    x = lambda g: signed(g.m.b("player_x", 1))

    g = fresh(); g.run(250, A); v = speed(g)
    expect("full speed after some seconds", v, lambda v: 55 < v <= 72)
    g.run(60); expect("slower without the accelerator", speed(g), lambda w: v - 12 < w < v)
    w = speed(g); g.run(40, B); expect("the brake is stronger", speed(g), lambda q: q < w - 20)
    g.run(150, B); expect("it stops", speed(g), 0)
    a = x(g); g.run(30, LEFT); expect("no steering while it stands", x(g), a)
    g = fresh(); speed(g, 50); g.run(25, A | LEFT); expect("steering to the left", x(g), lambda v: v < -8)
    g.run(60, A | RIGHT); expect("steering to the right", x(g), lambda v: v > 8)
    g = fresh(); speed(g, 65); put_x(g, 60); g.run(60, A); expect("slow next to the road", speed(g), lambda v: v < 35)
    g = fresh(); speed(g, 60); g.run(4, A); car(g, 0, ahead=1.5, speed=30); g.run(40, A)
    expect("hitting a car costs speed", speed(g), lambda v: v < 35)
    expect("and the car is still in front", g.m.b("ahead"), 1)
    g = fresh(); speed(g, 60); car(g, 0, ahead=1.5, speed=30, x=-28); g.run(70, A)
    expect("no collision in the other lane", speed(g), lambda v: v > 55)
    expect("and the car is overtaken", (g.m.b("ahead"), g.m.b("place")), (0, 1))
    g = fresh(); speed(g, 30); car(g, 0, ahead=-1.5, speed=60); g.run(60)
    expect("a car from behind stays there", g.m.b("ahead"), 0)
    g = fresh(); speed(g, 60); car(g, 0, ahead=1.1, speed=30, x=17); a = x(g); g.run(24, A)
    expect("a car at the side pushes", x(g) - a, lambda v: v < -3)
    g = fresh(1); speed(g, 60); hit = 0
    for _ in range(400):
        speed(g, 50); put_x(g, 68); g.run(1, A)
        if g.m.b("crash_time"): hit = 1; break
    expect("driving into a tree is a crash", hit); g.run(20, A)
    expect("and stops the car", speed(g), lambda v: v < 30); g.run(80, A)
    expect("then it goes on", (g.m.b("crash_time"), speed(g) > 0, abs(x(g)) < 50), (0, True, True))
    g = fresh(); speed(g, 60); s0 = g.m.b("seconds"); g.run(500, A); expect("50 frames are a second", s0 - g.m.b("seconds"), 10)
    g.tap(START); s0 = g.m.b("seconds"); p = g.m.w("pos", 2); g.run(200, A)
    expect("the pause stops everything", (g.m.b("seconds"), g.m.w("pos", 2)), (s0, p))
    g.tap(START); g.run(60, A); expect("and it goes on", g.m.w("pos", 2), lambda v: v > p)
    g = fresh(); g.check_on = False; s0 = g.m.b("seconds"); g.m.poke("pos", (g.m.w("checkpoint") - 4) & 255, 2); g.m.poke("pos", g.m.w("checkpoint") - 4 >> 8, 3)
    speed(g, 60); g.run(40, A); expect("a checkpoint gives time", g.m.b("seconds") - s0, lambda v: 18 < v <= 21)
    g = fresh(); g.check_on = False; s0 = g.m.b("seconds"); g.m.poke("pos", g.m.w("checkpoint") & 255, 2); g.m.poke("pos", g.m.w("checkpoint") >> 8, 3)
    g.run(40, A); expect("also if it jumps over the block", g.m.b("seconds") - s0, lambda v: 18 < v <= 21)
    g = fresh(); g.m.poke("seconds", 2); g.run(130, A); expect("the race ends when the time is up", g.m.b("mode"), END)
    g.run(260); g.tap(A, 30); expect("and the title comes back", g.m.b("mode"), TITLE)
    g = fresh(); g.check_on = False; g.m.poke("checkpoint", 255, 1); g.m.poke("seconds", 20); g.m.poke("pos", (g.m.w("finish") - 4) & 255, 2); g.m.poke("pos", g.m.w("finish") - 4 >> 8, 3); speed(g, 60); g.run(60, A)
    expect("the finish", g.m.b("mode"), END); expect("60 points for the first place, and one for every second", g.m.w("points"), lambda v: 77 <= v <= 80)
    a = g.m.b("stage"); g.run(260); g.tap(A, 60); expect("then the next stage", (a, g.m.b("mode")), (1, START_MODE))
    g = Game(start=False); games.append(g); a = g.m.b("music_on"); g.tap(SELECT); b = g.m.b("music_on"); g.tap(SELECT)
    expect("SELECT switches the music", (bool(a), bool(b), bool(g.m.b("music_on"))), (True, False, True))
    g.tap(LEFT); expect("the last stage is left of the first", g.m.b("stage"), STAGES - 1)
    for g in games[:]:
        if g.bad or g.glitches: expect("picture in these situations", g.summary(), None)
    expect("pictures in all situations", sum(g.checks for g in games), lambda n: n > 2000)
    return good


def race(stage, start, skill=100):
    g = Game(stage=stage, wait=7 * start + 1); b = Bot(g.m, skill / 100); off = crash = 0
    while g.get("mode") == RACE and g.frames < 6000:
        g.run(1, b.buttons()); off += abs(signed(g.m.b("player_x", 1))) > 52; crash += g.get("crash_time") == 50
    done = g.get("stage") == stage + 1 or g.get("seconds") > 0
    return done and g.fine() or skill < 100 and g.fine(), "stage %d, start %d: %s, place %d, %d seconds left, %d frames off the road, %d crashes; %s" % (
        stage + 1, start, "finished" if done else "time is up", g.get("place"), g.get("seconds"), off, crash, g.summary())


def tour():
    g = Game(wait=5, check=False); b = Bot(g.m); points = []; m = g.m
    for stage in range(STAGES):
        while g.get("mode") == RACE: g.run(1, b.buttons())
        points.append(m.w("points")); g.run(240)
        if m.b("queue_length") or m.b("clearing"): return False, "tour: the result is not complete after stage %d" % (stage + 1)
        lines = [int(m.image()[y:y + h].any(axis=1).sum()) for y, h in ((20, 16), (46, 8), (58, 8), (70, 8), (84, 8))]
        if min(lines[:4]) < 6 or (min(lines) < 6) != (stage > 0 and m.w("BEST") != points[-1]): return False, "tour: lines of the result after stage %d: %s" % (stage + 1, lines)
        if g.get("seconds") == 0: return False, "tour: time is up in stage %d" % (stage + 1)
        g.tap(A, 30)
        if stage < STAGES - 1:
            while g.get("mode") != RACE: g.run()
    best = m.w("BEST"); again = new(7, ROM); again.ram[0x7FD0:0x7FD4] = m.ram[0x7FD0:0x7FD4]
    for _ in range(300): again.frame(0)
    kept = again.w("BEST"); again.ram[0x7FD0] ^= 1; damaged = new(3, ROM); damaged.ram[0x7FD0:0x7FD4] = again.ram[0x7FD0:0x7FD4]
    for _ in range(300): damaged.frame(0)
    good = g.fine() and g.get("mode") == TITLE and best == points[-1] == kept and damaged.w("BEST") == 0
    return good, "tour: points %s, record %d, %d after a reset, %d if it is damaged; %s" % (points, best, kept, damaged.w("BEST"), g.summary())


def noise(seed, minutes=1):
    r = random.Random(seed); g = Game(seed, wait=seed, start=False); t = 0; seen = set()
    while t < minutes * 3000:
        b = r.choice([A, A, A, A | LEFT, A | RIGHT, A | LEFT, A | RIGHT, B, B | LEFT, 0, LEFT, RIGHT, r.randrange(256)])
        if seed % 3 == 0 and g.get("mode") == RACE: b |= r.choice([0, LEFT, RIGHT])
        n = r.choice([1, 3, 8, 20, 50]); g.run(n, b); t += n; seen.add((g.get("mode"), g.get("stage")))
    return g.fine(), "random buttons %d, %d kinds of screens: %s" % (seed, len(seen), g.summary())


def show(result):
    print(("ok     " if result[0] else "WRONG  ") + result[1], flush=True); return result[0]


def parallel(jobs, limit=6):
    """Run this file with every list of arguments, a few at the same time."""
    good = True; running = []
    for job in jobs + [None] * limit:
        if len(running) >= limit or job is None and running:
            p = running.pop(0); out = p.communicate()[0]; print(out, end="", flush=True); good &= not p.returncode
        if job: running.append(subprocess.Popen([sys.executable, __file__, *map(str, job)] + ["rom"] * ROM, stdout=subprocess.PIPE, text=True))
    return good


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]; lib(); what = args[0] if args else "all"; n = [int(a) for a in args[1:]]
    races = [("one", stage, start) for start in range(*n or [2]) for stage in range(STAGES)]
    noises = [("noise", seed, *n) for seed in range(1, 7)]
    if what == "rules": good = rules()
    elif what == "race": good = parallel(races)
    elif what == "one": good = show(race(*n))
    elif what == "tour": good = show(tour())
    elif what == "random": good = parallel(noises)
    elif what == "noise": good = show(noise(*n))
    else: good = parallel([("rules",), ("tour",)] + races + noises); print("EVERYTHING OK" if good else "FAILED")
    sys.exit(not good)
