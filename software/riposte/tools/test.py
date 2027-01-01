"""Automated tests for RIPOSTE, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py random [seeds]   Random buttons for both players, or against the computer
  python tools/test.py lists [first seed] [games]
                                        The same without comparing pictures: does every list for the
                                        VRAM end early enough, in all transitions?
  python tools/test.py tournament       From the title to the cup, and out of the tournament
  python tools/test.py balance          Simple strategies against the computer opponents
  Add "rom" to use the finished ROM image.  Up to three processes run at the same time.

All the time, slow frames, stray memory accesses and accesses to the VRAM outside of the vertical
blank are counted, and the picture is compared with what should be there.  The fencers are drawn
again here from the data in figure.py for that.
"""
import multiprocessing, random, sys
from play import *
import figure

ROM = "rom" in sys.argv
LEGS, BODIES, HEADS = list(figure.LEGS), list(figure.BODIES), list(figure.HEADS)
FORWARD, BACK, LOW = 1, 2, 4
FLOOR, TOP, WIDTH = 208, 68, 470
# Cycles from the interrupt to the last VRAM access of a list.  The first byte of the picture is loaded
# about 28840 cycles after the interrupt.
LIST_LIMIT = 26000
ARMS = "rest attack return parry beaten riposte".split()


def shape(on):
    """Pixels from the origin, and all lines: left, right, row."""
    lines = []
    for s in figure.strips(on):
        l, r, y = s["left"], s["right"], s["top"]; lines.append((l, r, y))
        for i, (a, b) in enumerate(s["rows"]): l += a; r += b; lines.append((l, r, y + i + 1))
    y, x = np.nonzero(on); return x - figure.X0, y - figure.Y0, lines


def draw_line(rows, y, l, r, fill):
    """Like strip_row in draw.asm: both ends are white, unless they are in the same byte."""
    row = rows[y]; i, k = l >> 3, r >> 3; first = (fill & 255 << (l & 7) | 1 << (l & 7)) & 255; last = 255 >> (7 - (r & 7))
    if i == k: row[i] |= first & last; return
    row[i] |= first
    for j in range(i + 1, k): row[j] = fill
    row[k] |= fill & last | 1 << (r & 7)


_shapes = {}
def part(kind, name):
    if (kind, name) not in _shapes: _shapes[kind, name] = shape({"legs": lambda: figure.legs(figure.LEGS[name]), "body": lambda: figure.body(figure.BODIES[name]), "head": lambda: figure.head(name)}[kind]())
    return _shapes[kind, name]


def measures(legs, body):
    s = lambda l: [k - 256 if k > 127 else k for k in l]
    return s(figure.legs_frame(figure.LEGS[legs])[:4]), s(figure.body_frame(figure.BODIES[body])[:8])


class Game:
    def __init__(s, seed=1, players=2, opponent=0, start=True):
        s.m = m = new(seed, ROM); s.S = m.sym; s.R = random.Random(seed); s.where = 0; s.placed = -99; s.latest = {True: (0, 0), False: (0, 0)}; s.pictures = True; s.outside = 0
        s.glitches = s.checks = s.bad = s.frames = s.odd_hits = s.hits = s.busy = 0; s.slow = []; s.wrong = []; s.was = 0
        s.heads = {}; a = [m.b("look%d" % k, 6) | m.b("look%d" % k, 7) << 8 for k in (1, 2)]
        n = 0
        while not (m.w("idle") and m.w("idle") < 999): s.run(); n += 1; assert n < 600, "no title"
        s.run(50 + seed % 200)
        if start:
            s.tap(DOWN)
            if players == 2: s.tap(DOWN)
            else:
                for _ in range(opponent): s.tap(RIGHT)
            s.tap(A); s.until("fencing")

    def tap(s, a): s.run(2, a); s.run(8)
    def until(s, name, want=1, limit=900):
        n = 0
        while s.m.b(name) != want: s.run(); n += 1; assert n < limit, "%s is not %d" % (name, want)
    def run(s, n=1, a=0, b=0):
        for _ in range(n): s.m.frame(a, b); s.check()

    def check(s):
        m, S = s.m, s.S; s.glitches += m.glitches; f = m.b("fencing")
        if f and s.was: s.frames += 1; s.busy += FRAME - m.halted
        if not m.halted:
            if f and s.was: s.slow.append(m.frames)
        elif m.b("frame_ready"):
            s.latest[bool(f)] = max(s.latest[bool(f)], (s.list_end(), m.frames))
            if s.pictures: s.compare(f)
        gone = 255 in (m.b("look1", 3), m.b("look2", 3))
        if f and s.was and gone and s.placed + 10 < m.frames and m.frames > 200: s.wrong.append((m.frames, "invisible")); s.bad += 1
        if s.was and not f and m.b("duel_result") not in (0, 255): s.check_hit()
        s.was = f

    def list_end(s):
        """When does the interrupt handler finish the list that is waiting?  Counted like the code in riposte.asm."""
        m, S = s.m, s.S; ram = m.ram; p = m.w("list_start"); t = 133; n = 0
        while True:
            a, e = (int(ram[p + i]) | int(ram[p + i + 1]) << 8 for i in (0, 2)); p += 4; t += 36; n += 1
            if e == S["list_end"] or n > 2000: return t + 99
            if e == S["list_link"]: p = a; t += 18
            else: t += 16 * ((S["copy_done"] - e) // 2)

    def look(s, k): r = m = s.m.ram[s.S["look%d" % k]:][:22]; return r
    def compare(s, fencing):
        """The VRAM after the next interrupt is like SHADOW, and SHADOW has the right fencers."""
        m, S = s.m, s.S; shadow = m.ram[0x4000:0x6000]; vram = m.vram.copy(); p = m.w("list_start"); s.checks += 1; n = 0
        while True:
            a, e = (int(m.ram[p + i]) | int(m.ram[p + i + 1]) << 8 for i in (0, 2)); p += 4; n += 1; assert n < 600
            if e == S["list_end"]: break
            if e == S["list_link"]: p = a; continue
            k = (S["copy_done"] - e) // 2; assert 0 < k <= 32; vram[a - 0x4000:][:k] = shadow[a - 0x4000:][:k]
        late = np.zeros((256, 32), bool)
        for r, c, h, w in m.ram[S["areas"]:][:4 * m.b("areas_next")].reshape(-1, 4).astype(int): late[r:r + h, c:c + w] = 1
        bad = ((vram != shadow).reshape(256, 32) & ~late).sum() if not m.b("marks_off") else 0; odd = 0
        if fencing and 255 not in (m.b("look1", 3), m.b("look2", 3)) and m.b("redraw_other") < 2 and s.checks % 3 == 0: odd = s.figures()
        if bad: s.where = [(int(y), int(x), int(vram.reshape(256, 32)[y, x]), int(shadow.reshape(256, 32)[y, x])) for y, x in np.argwhere((vram != shadow).reshape(256, 32) & ~late)[:4]]
        if bad or odd: s.bad += 1; s.wrong.append((m.frames, int(bad), odd, s.where)); s.keep = m.shadow()

    def figures(s):
        m, S = s.m, s.S; rows = [[0] * 32 for _ in range(256)]; free = np.ones((256, 256), bool); lines = []
        for k in (1, 2):
            l = s.look(k); fill = int(l[10]), int(l[11]); legs, body, x = LEGS[l[3]], BODIES[l[4]], int(l[5]); side = -1 if l[12] else 1; (hip, *_), b = measures(legs, body)
            at = int(l[6]) | int(l[7]) << 8; table = S["heads"]; rom = s.upper(); head = next(n for i, n in enumerate(HEADS) if int(rom[table - 0x8000 + 2 * i]) | int(rom[table - 0x8000 + 2 * i + 1]) << 8 == at)
            for kind, name, ox, oy in ("legs", legs, 0, 0), ("body", body, 0, 0), ("head", head, b[0], b[1]):
                _, _, edge = part(kind, name)
                for u, v, y in edge:
                    u, v, y = x + side * (u + ox), x + side * (v + ox), FLOOR - hip + y - oy
                    if u > v: u, v = v, u
                    if u < 0 or v > 255: s.outside += 1
                    else: draw_line(rows, y, u, v, fill[y & 1])
            gx, gy = x + side * b[4], FLOOR - hip - 1 - b[5]; lines.append((gx, gy, side * b[6], -b[7]))
        got = m.shadow().astype(bool); want = np.unpackbits(np.array(rows, np.uint8), axis=1, bitorder="little").astype(bool)
        for gx, gy, dx, dy in lines:
            n = max(abs(dx), abs(dy)); missing = 0
            for i in range(n + 1):
                x, y = gx + dx * i / n, gy + dy * i / n; free[int(y) - 3:int(y) + 6, max(0, int(x) - 9):int(x) + 10] = 0
                if 72 < y < 205: missing += not got[int(y) - 1:int(y) + 4, max(0, int(x) - 2):int(x) + 4].any()
            if missing > 3: return -missing
        d = ((got != want) & free)[TOP:FLOOR]; s.where = [(int(y) + TOP, int(x), bool(got[y + TOP, x])) for y, x in np.argwhere(d)[:5]]; return int(d.sum())

    def upper(s):
        if not hasattr(s, "rom"): s.rom = np.fromfile(os.path.join(root, "build", "upper.bin"), np.uint8)
        return s.rom

    def check_hit(s):
        """After a hit, the tip has to be at the other one in the picture."""
        r = s.m.b("duel_result")
        for k in (1, 2):
            if not s.f(k, "HIT"): continue
            s.hits += 1; me, other = ((LEGS[s.f(i, "FEET")], BODIES[s.f(i, "BODY")]) for i in (k, 3 - k)); a, b = measures(*me), measures(*other)
            tip = a[1][4] + a[1][6]; y = a[0][0] + a[1][5] + a[1][7]; x = s.m.w("duel_distance") - tip      # In front of the hip of the other one
            on = set()
            for kind, name, ox, oy, in ("legs", other[0], 0, 0), ("body", other[1], 0, 0), ("head", "plain", b[1][0], b[1][1]):
                px, py, _ = part(kind, name); on |= set(zip((px + ox).tolist(), (b[0][0] - py + oy).tolist()))
            near = any((x + i, y + j) in on for i in range(-5, 16) for j in range(-4, 9))
            if not near: s.odd_hits += 1; s.wrong.append(("hit", k, me, other, x, y, s.m.w("duel_distance")))

    def f(s, k, name): return s.m.b("fencer%d" % k, s.S["F_" + name])
    def distance(s): d = s.m.w("duel_distance"); return d - 65536 if d > 32767 else d
    def place(s, distance, guard=0):
        """Both on guard, in the middle of the piste."""
        m, S = s.m, s.S; s.placed = m.frames
        for k in (1, 2):
            a = S["fencer%d" % k]; m.ram[a:a + S["F_SIZE"]] = 0; p = (WIDTH - distance + (k == 1)) // 2; m.ram[a] = p & 255; m.ram[a + 1] = p >> 8
        m.poke("duel_result", 0); m.poke("duel_late", 0); m.poke("clock_seconds", 100); m.poke("sudden", 0); m.ram[S["inputs"]:][:4] = 0
        m.ram[S["camera"]] = (WIDTH // 2 - 128) & 254; m.ram[S["camera"] + 1] = 0; s.run()
    def again(s):
        """Wait for the next point, after one has ended."""
        for k in "score1", "score2": s.m.poke(k, 0)
        s.until("fencing")

    def errors(s): return "slow %d/%d, mean %.1f ms, picture %d/%d, hits %d/%d, outside %d, list %d, glitches %d, stray %d" % (len(s.slow), s.frames, s.busy / 8000 / max(1, s.frames), s.bad, s.checks, s.odd_hits, s.hits, s.outside, max(s.latest.values())[0], s.glitches, s.stray())
    def stray(s): return s.m.bad_accesses + s.m.stat(5)
    def clean(s, slow=True): return not (slow and len(s.slow) > .1 * s.frames + 3 or s.bad or s.odd_hits or s.outside or max(s.latest.values())[0] > LIST_LIMIT or s.glitches or s.stray())


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-66s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


def buttons(k, keys):
    """Buttons of player k from a text: f = forward, b = back, d = down, a, p = parry."""
    left, right = (LEFT, RIGHT) if k == 1 else (RIGHT, LEFT)
    return sum(dict(f=right, b=left, d=DOWN, a=A, p=B)[c] for c in keys)


def script(g, one="", two="", n=90):
    """Play lists like "a*20 -*5": buttons for so many frames.  Returns the result, and after how many frames."""
    def frames(t): return [c.replace("-", "") for p in t.split() for c, k in [p.split("*")] for _ in range(int(k))]
    a, b = frames(one), frames(two)
    for i in range(n):
        g.run(1, buttons(1, a[i]) if i < len(a) else 0, buttons(2, b[i]) if i < len(b) else 0)
        if g.m.b("duel_result"): return g.m.b("duel_result"), i
    return 0, n


def rules():
    g = Game(1); m = g.m
    def play(name, want, distance, one="", two="", n=90):
        g.place(distance); r, t = script(g, one, two, n); kind = g.f(r & 3, "KIND") if r & 3 in (1, 2) else -1
        expect(name, (r, kind) if isinstance(want, tuple) else r, want)
        if r: g.again()
        return t
    KIND = {n: g.S["KIND_" + n] for n in ("LUNGE", "THRUST", "RIPOSTE", "STOP")}
    g.place(150); script(g, "f*12", "", 20); expect("one step", g.distance(), 134)
    g.place(150); script(g, "b*12", "", 20); expect("one step back", g.distance(), 166)
    g.place(150); script(g, "f*6 b*6", "", 30); expect("a step can turn round at once", g.distance(), 150)
    g.place(110); script(g, "f*60", "f*60", 60); d = g.distance(); expect("they cannot walk through each other (%d)" % d, 84 <= d <= 92)
    play("a lunge hits from 124 pixels", (1, KIND["LUNGE"]), 124, "a*30")
    play("the other way round", (2, KIND["LUNGE"]), 124, "", "a*30")
    play("but not from 135", 0, 135, "a*30")
    play("one step and a lunge hits from 135", (1, KIND["LUNGE"]), 135, "fa*9 a*20")
    play("a short press does not lunge", 0, 124, "a*4")
    play("a short thrust hits from nearby", (1, KIND["THRUST"]), 94, "a*4")
    play("a low lunge hits", (1, KIND["LUNGE"]), 122, "da*30")
    play("a step back is enough against a lunge from far away", 0, 122, "a*30", "-*6 b*22")
    play("a parry in the right line works", 0, 118, "a*30", "-*12 p*2", 60)
    play("the same for the low line", 0, 118, "da*30", "-*12 dp*2", 60)
    play("not in the wrong line", (1, KIND["LUNGE"]), 118, "a*30", "-*12 dp*2")
    play("not too early", (1, KIND["LUNGE"]), 124, "-*16 a*30", "p*2")
    play("not too late", (1, KIND["LUNGE"]), 110, "a*30", "-*24 p*2")
    play("a riposte hits", (2, KIND["RIPOSTE"]), 118, "a*30", "-*12 p*2 -*9 a*25")
    play("the first attacker can parry it", 0, 118, "a*20 -*10 p*2", "-*12 p*2 -*9 a*25", 70)
    play("a change of the line goes around the parry", (1, KIND["LUNGE"]), 126, "a*11 da*20", "-*10 p*2")
    play("a feint, and an attack after the parry", (1, KIND["LUNGE"]), 120, "a*4 -*26 a*30", "-*8 p*2")
    play("both at the same time: nobody", 3, 124, "a*30", "a*30")
    play("both hit, but one has begun before", 0x41, 110, "a*30", "-*6 a*30")
    play("the same for the other one", 0x42, 110, "-*6 a*30", "a*30")
    play("an arm that is out early stops a long attack", (2, KIND["STOP"]), 142, "fa*5 f*40", "-*6 a*30")
    m.poke("fencer1", 30); g.place(150); m.poke("fencer1", 34); m.poke("fencer1", 0, 1); m.poke("fencer2", 290 & 255); m.poke("fencer2", 1, 1); g.run(2)
    r, _ = script(g, "b*60", "", 70); expect("who leaves the piste loses the point", r, 0x82); g.again()
    # After a lunge that misses, he cannot parry at once.
    play("a lunge that misses can be punished", 2, 124, "a*12 -*14 p*2 -*9 p*2", "-*6 b*14 fa*9 a*20")
    # Delay from the button to the picture
    worst = 0
    for t in range(6):
        for keys in "a", "p", "f", "a d":
            g.place(140); script(g, "f*%d" % (3 * t), "f*9 b*9 f*9 b*9", 20 + t); before = g.look(1)[3:6].copy(); n = 0
            while (g.look(1)[3:5] == before[:2]).all() and n < 9: g.run(1, buttons(1, keys[0])); n += 1
            if keys[0] in "ap": worst = max(worst, n)
            g.run(20)
            if m.b("duel_result") or not m.b("fencing"): g.again()
    expect("a button changes the picture after 2 frames at most (%d)" % worst, worst <= 2)
    # The clock
    g.place(150); m.poke("score1", 1); m.poke("score2", 0); m.poke("clock_seconds", 1); n = 0
    while m.b("fencing") and n < 60: g.run(); n += 1
    expect("the one who leads wins when the time is over", m.b("duel_result"), 255); g.run(400); g.tap(A); n = 0
    while m.w("idle") == 0 and n < 300: g.run(); n += 1
    expect("then back to the title", n < 300); print(g.errors(), *g.wrong[:4]); expect("no errors on the way", g.clean())
    g = Game(2); m = g.m; g.place(150); m.poke("clock_seconds", 1); g.run(60); expect("with a tie, they go on", (m.b("sudden"), m.b("fencing")), (1, 1))
    g.place(120); m.poke("clock_seconds", 0); m.poke("sudden", 1); script(g, "a*30"); g.run(600); expect("and one hit wins", (m.b("score1"), m.b("fencing")), (1, 0))
    print(g.errors(), *g.wrong[:4]); expect("no errors on the way", g.clean())


def random_play(seed, pictures=True):
    """One minute with random buttons."""
    g = Game(seed, 2 if seed % 3 == 0 else 1, seed % 8); m = g.m; g.pictures = pictures; R = g.R; m.poke("menu_values", seed % 3, g.S["MENU_REPLAY"]); a = b = 0
    for n in range(3500):
        if n % 7 == 0: a = buttons(1, R.choice(["", "f", "f", "b", "a", "a", "da", "p", "dp", "fa", "fa", "ba", "bp", "d"]))
        if n % 9 == 0: b = buttons(2, R.choice(["", "f", "f", "b", "a", "a", "da", "p", "dp", "fa", "fa", "ba", "bp", "d"]))
        g.run(1, a | (START if n % 997 == 0 else 0), b)
    random_play.latest = g.latest; return seed, g.errors(), g.clean(), g.wrong[:3]


def fast_play(seed):
    return (lambda r: (seed, r[1] + (" " + str(r[3]) if r[3] else ""), r[2], random_play.latest))(random_play(seed, False))


def tournament(lose):
    """Win all bouts by setting the points before the last hit, or lose three times."""
    g = Game(5 + lose, start=False); m = g.m; g.tap(A); seen = []; n = 0
    while n < 60000:
        n += 1
        if m.b("fencing"):
            seen += [m.b("opponent")] if not seen or seen[-1] != m.b("opponent") else []
            m.poke("score1", 0 if lose else 4); m.poke("score2", 4 if lose else 0)
            if m.b("duel_age") < 3: continue_ = 0
            # Wait until somebody hits.
            g.run(1, g.R.choice([A, A | RIGHT, RIGHT, A | DOWN]) if n % 12 else 0)
        else:
            g.run(1, A if n % 90 == 0 else 0)
            if m.w("idle") > 40: break
    return lose, seen, m.b("tries"), g.errors() + ("" if g.clean() else str(g.wrong[:3])), g.clean(), n


def demo(seed):
    """The demo starts on its own, and a button leads back."""
    g = Game(seed, start=False); m = g.m; n = 0; m.poke("seed", seed * 37 % 251 + 1); m.poke("seed", seed * 91 % 256, 1)
    while m.b("demo") == 0 and n < 2000: g.run(); n += 1
    good = m.b("demo") == 1; g.until("fencing"); g.run(1500); g.until("fencing", limit=2000); g.run(2, A); g.run(200); return len(g.slow), g.frames, g.errors(), g.clean(False) and good and m.b("demo") == 0


# Strategies without a thought, see bouts.cpp.  "Stop" answers an attack at once, which no person can.
SIMPLE = "mash lunge lunge2 parry parry2 jab jab13 jab18 jabs chain chains chainb rush dance stop".split()


def balance(job):
    import bouts
    return job, bouts.play(job)


if __name__ == "__main__":
    words = [w for w in sys.argv[1:] if w != "rom"]; what = words[0] if words else "rules"
    if what == "rules": rules()
    else:
        with multiprocessing.Pool(4 if what in ("balance", "lists") else 3) as p:
            if what == "random":
                seeds = [int(w) for w in words[1:]] or list(range(1, 9))
                for seed, text, good, wrong in p.imap(random_play, seeds): print(seed, text, *wrong if not good else []); ok &= good
            elif what == "lists":
                first = int(words[1]) if len(words) > 1 else 1000; count = int(words[2]) if len(words) > 2 else 100; res = []
                for seed, text, good, late in p.imap_unordered(fast_play, range(first, first + count), 4):
                    res.append((late, seed)); ok &= good
                    if not good: print(seed, text)
                for name, f in ("in a bout", True), ("outside", False): print("latest end of a list %s:" % name, "%d cycles, in frame %d of game %d" % max((*late[f], seed) for late, seed in res))
            elif what == "tournament":
                jobs = [p.apply_async(tournament, (k,)) for k in (0, 1)] + [p.apply_async(demo, (k,)) for k in range(1, 9)]
                lose, seen, tries, text, good, n = jobs[0].get(600); print(text); expect("all eight bouts, and the cup", seen, list(range(8))); ok &= good
                lose, seen, tries, text, good, n = jobs[1].get(600); print(text); expect("three defeats, and out", (seen, tries), ([0], 0)); ok &= good
                res = [j.get(600) for j in jobs[2:]]
                for *_, text, good in res: print(text); ok &= good
                # Who meets whom, and how closely, differs a lot, so slow frames are counted for all of them together.
                slow, frames = (sum(r[k] for r in res) for k in (0, 1)); expect("eight demos, %.0f %% slow frames" % (100 * slow / frames), slow < .1 * frames)
            elif what == "balance":
                import bouts
                people = bouts.opponents(); bouts.play(("still", people[0], 1, 1)); N = len(people)
                jobs = [(b, o, 100, 1) for b in SIMPLE for o in people] + [(a, b, 60, 2) for a in people for b in people if a != b]
                won = lambda r: 100 * r[0] / max(1, r[0] + r[1]); res = p.map(balance, jobs, 2); table = {}
                for (a, b, *_), r in res: table.setdefault(a if isinstance(a, str) else people.index(a), []).append(won(r))
                for a, w in table.items(): print("%-8s" % (a if isinstance(a, str) else bouts.names()[a]), "".join("%5.0f" % k for k in w), "  mean %.0f" % (sum(w) / len(w)))
                expect("no simple strategy wins against all opponents", max(min(w) for a, w in table.items() if isinstance(a, str)) < 50)
                best = max((sum(w) / len(w), a) for a, w in table.items() if isinstance(a, str) and a != "stop")
                expect("the best of them without a superhuman reaction wins less than half (%s, %.0f)" % best[::-1], best[0] < 50)
                expect("the last opponent is the best one", max(range(N), key=lambda a: sum(table[a])), N - 1)
    print("OK" if ok else "FAILED"); sys.exit(not ok)
