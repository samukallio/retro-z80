"""Play Sluice in the headless model of the computer, see ../library/tools/machine.py.

  python tools/test.py solve [rom]      Play the recorded solution of every level, and check the result.
  python tools/test.py random [rom]     Dig and press buttons at random in all levels.
  python tools/test.py menus [rom]      Title, pause, going back, taking back, records, and a reset.
  python tools/test.py symmetry         Water spreads to both sides in the same way.
  python tools/test.py all [rom]        All of them.

All of them compare every step of the water with model.cpp, unit by unit.  They also check that no unit
appears or vanishes, that the VRAM contains what the state of the game says, that it is only used
during the vertical blank, and that no accesses to the memory go wrong.
"""
import random, sys
from concurrent.futures import ProcessPoolExecutor
import levels
from gfx import pack, parse
from model import Model, ROWS, COLS
from play import *

pages = levels.read_levels(); COUNT = len(pages) - 1
pictures = [[pack(r)[0] for r in rows] for kind, _, rows in parse(os.path.join(root, "gfx.txt")) if kind == "tile"]
EARTH, ROCK, LAVA, CLOSED, OPEN, DOOR, OBJECT, SURFACE, DEEP = 1, 2, 3, 5, 6, 7, 8, 8, 10
WON, AGAIN, BACK, QUIT = 1, 2, 3, 4


def draw_field(tiles, surface):
    """The picture of the tiles, drawn in a different way than in the game: 224 x 32 bytes.  Objects are left out."""
    out = np.zeros((224, 32), np.uint8); known = tiles != OBJECT
    for y in range(28):
        for x in range(32):
            k = tiles[y, x]; p = pictures[k] if k != LAVA or tiles[y - 1, x] == LAVA else surface
            if k == ROCK and 1 < x < 30 and 1 < y < 26 and (tiles[y - 1:y + 2, x - 1:x + 2] == ROCK).all(): p = pictures[DEEP]
            if k != EARTH: out[y * 8:y * 8 + 8, x] = p; continue
            p = np.unpackbits(np.array(p, np.uint8)[:, None], axis=1, bitorder="little")
            if k == EARTH:
                free = lambda dx, dy: tiles[y + dy, x + dx] in (0, OPEN)
                dash = np.array([1, 1, 0, 1, 1, 0, 1, 1], np.uint8)
                if free(0, -1): p[0] |= dash
                if free(0, 1): p[7] |= dash
                if free(-1, 0): p[:, 0] |= dash
                if free(1, 0): p[:, 7] |= dash
            out[y * 8:y * 8 + 8, x] = np.packbits(p, axis=1, bitorder="little")[:, 0]
    return out, known


def double(w):
    """Every cell as 2 x 2 pixels, in bytes."""
    bits = np.unpackbits(w, axis=1, bitorder="little")
    return np.packbits(np.kron(bits, np.ones((2, 2), np.uint8)), axis=1, bitorder="little")


class Game:
    def __init__(self, seed=1, rom=False):
        self.m = new(seed, rom); self.rom = rom; self.model = None; self.steps = self.frames = self.pictures = self.waiting = self.longest = 0; self.drawn = None
        self.code = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:self.m.sym["code_end"]]
        for _ in range(200):
            self.m.frame()
            if self.m.b("level") == COUNT and self.m.w("ticks") > 3: break
        else: assert 0, "The title does not appear"

    def plane(self, name): return self.m.ram[self.m.sym[name]:][:ROWS * COLS].reshape(ROWS, COLS)
    def map(self): return self.m.ram[self.m.sym["MAP"]:][:28 * 32].reshape(28, 32)
    def fills(self): return [self.m.b("buckets", i * 8 + 4) for i in range(self.m.b("bucket_count"))]

    def run(self, n=1, buttons=0):
        for _ in range(n):
            m = self.m; before = m.w("ticks"); m.frame(buttons)
            if m.frames > 60: assert not m.glitches, "The VRAM was used while the picture was drawn"
            assert not m.stat(4), "Stray memory access"
            # How long does a step take?
            flows = m.b("water_on") and m.b("cursor_on") and not m.b("result")
            self.waiting = self.waiting + 1 if flows and m.w("ticks") == before else 0; self.longest = max(self.longest, self.waiting + 1)
            assert self.waiting < 12, "A step takes too long"
            if self.model: self.follow(before)

    def press(self, buttons, after=3): self.run(1, buttons); self.run(after)

    # --- Comparison with the model

    def start(self, level):
        """The level has just been loaded."""
        self.page = pages[level]; self.model = Model(self.page.level()); self.last = self.map().copy(); self.valve = 0; self.slow = self.level_frames = 0
        for i in range(self.m.b("plan_count")): assert self.model.dig(self.m.b("plan", 2 * i), self.m.b("plan", 2 * i + 1))
        assert ((self.last == self.model.map) | (self.model.map == OBJECT)).all(), "The level is different"
        assert not self.m.w("ticks") and not self.plane("WATER").any(), "The level does not start from the beginning"

    def follow(self, before):
        m = self.m; model = self.model
        # What the player has done, before which step?
        now = self.map()
        if (now != self.last).any() or m.b("water_on") != self.valve:
            at = m.w("acted")
            todo = [(x, y) for y, x in np.argwhere(now != self.last) if self.last[y, x] != DOOR]
            if todo or m.b("water_on") != self.valve:
                if m.b("water_on") != self.valve or any(now[y, x] != EARTH for x, y in todo): self.advance(at)
                for x, y in todo:
                    if now[y, x] == EARTH: self.model.undo(int(x), int(y))
                    else: assert self.model.dig(int(x), int(y)), "The model cannot dig at %d, %d" % (x, y)
                if m.b("water_on") != self.valve: self.valve ^= 1; self.model.valve(self.valve)
            self.last = now.copy()
            model = self.model
        # Between a step and build_list, the program waits here for the vertical blank.
        pc = m.stat(8)
        if not m.sym["wait_list"] <= pc <= m.sym["wait_list"] + 6 or m.b("result"): return
        if not m.b("cursor_on"): return             # It also waits there during the pause.
        self.advance(m.w("ticks") + 1)
        self.steps += 1
        for name, want in ("WATER", model.w), ("RIGHT", model.r), ("SOLID", model.s), ("AWAKE", None):
            if want is None and model.steps % 16 == 4: continue         # finish_step will change it.
            if want is None: bad = np.argwhere(m.ram[m.sym["AWAKE"]:][:ROWS] != model.awake)
            else: bad = np.argwhere(self.plane(name) != want)
            assert not len(bad), "%s is different in step %d: %s" % (name, model.steps, bad[:4].tolist())
        wet = int(np.unpackbits(self.plane("WATER")).sum()); fills = self.fills()
        assert m.w("water_left") == model.left and m.b("digs_left") == model.digs and m.b("buckets_left") == model.need, "Wrong counters"
        assert fills == [model.fill(i) for i in range(len(fills))], "Wrong buckets"
        assert self.page.water == m.w("water_left") + wet + sum(fills) + model.lost, "Water has appeared or vanished"
        spare = self.page.water - model.lost - sum(b[3] for b in self.page.buckets if not b[2]) - sum(f for f, b in zip(fills, self.page.buckets) if b[2])
        assert m.w("spare") == spare & 0xFFFF, "Wrong reserve"
        self.check_picture()

    def advance(self, step):
        assert self.model.steps <= step, "The game is behind the model: %d, %d" % (self.model.steps, step)
        self.model.step(step - self.model.steps)

    def check_picture(self):
        """What is in the VRAM, and in the list for it, against the state of the game."""
        m = self.m; vram = m.vram.copy()
        if m.b("frame_ready"):
            p = m.w("list_start"); end = m.sym["LIST_END"]
            assert m.sym["LIST"] <= p <= end and (end - p) % 24 == 0, "Bad list"
            while p < end:
                a = m.w(p) & 0x1FFF; vram[[a, a + 1, a + 32, a + 33]] = m.ram[p + 2:p + 6]; p += 6
        vram = vram.reshape(256, 32)
        want = m.ram[0x4000:0x6000].reshape(256, 32).copy(); want[:224] |= double(self.plane("SHOWN"))
        # Areas that the next list will show, and the cursor.
        ok = vram == want
        todo = np.unpackbits(m.ram[m.sym["VIEW"]:][:128]).reshape(128, 8); ok |= np.kron(todo, np.ones((2, 4), np.uint8)) > 0
        if m.b("cursor_drawn"):
            y, x = divmod(m.w("cursor_old") - 0x4000, 256); ok[y * 8:y * 8 + 8, x] = True
        assert ok.all(), "Wrong picture at %s" % np.argwhere(~ok)[:4].tolist()
        # And SHADOW itself, apart from sources and buckets.
        tiles = self.map(); surface = m.ram[m.sym["tile_pictures"] + SURFACE * 8:][:8]
        key = tiles.tobytes() + surface.tobytes()
        if key != self.drawn:                       # Drawing it takes long.
            want, known = draw_field(np.minimum(tiles, OBJECT), surface); self.field = want, ~known.repeat(8, 0); self.drawn = key
        assert ((m.ram[0x4000:0x5C00].reshape(224, 32) == self.field[0]) | self.field[1]).all(), "Wrong tiles"
        self.pictures += 1

    # --- Playing

    def title(self):
        self.model = None
        for _ in range(80):
            if self.m.b("level") == COUNT: break
            if self.m.b("result") == WON: self.press(A, 50)
            else: self.press(START, 8); self.press(B, 30)
        else: assert 0, "Cannot leave the level"
        self.wait(lambda: self.m.w("ticks") > 2)

    def wait(self, until, buttons=0, limit=300):
        for _ in range(limit):
            if until(): return
            self.run(1, buttons)
        assert 0, "Nothing happens"

    def select(self, n):
        self.title()
        for _ in range(100):
            c = self.m.b("level_choice")
            if c == n: break
            self.press(UP if n - c >= 5 else RIGHT if c < n else LEFT, 8)
        assert self.m.b("level_choice") == n, "Cannot select the level"
        self.press(A, 0); self.loaded(n)

    def loaded(self, n):
        """Wait until the level has started."""
        m = self.m; self.model = None
        self.wait(lambda: m.b("level") == n and m.b("cursor_on") and not m.b("result")); assert m.w("ticks") == 0, "Missed the start"
        self.start(n)

    def go(self, x, y):
        m = self.m
        for _ in range(400):
            a, b = m.b("cursor_x"), m.b("cursor_y")
            if (a, b) == (x, y): return
            self.run(1, (LEFT if x < a else RIGHT if x > a else 0) | (UP if y < b else DOWN if y > b else 0)); self.run(1)
        assert 0, "The cursor does not get there"

    def do(self, step, x, y):
        """Dig, turn a gate or the water, at this step or soon after it."""
        m = self.m
        if x is not None: self.go(x, y)
        self.wait(lambda: m.w("ticks") >= step, limit=9000)
        if x is None: old = m.b("water_on"); self.run(1, B); self.wait(lambda: m.b("water_on") != old, limit=20)
        else:
            old = self.map()[y, x]; self.run(1, A); self.wait(lambda: self.map()[y, x] != old, limit=20)
        self.run(1)

    def check_code(self):
        """Nothing may have written to the program, apart from the places where it changes itself."""
        now = self.m.ram[:len(self.code)]; bad = np.flatnonzero(now != self.code); s = self.m.sym
        allowed = {s["tile_pictures"] + SURFACE * 8 + i for i in range(8)} | {s["sfx_data"] + 6 * s["SFX_FILL"] + 3}
        bad = [int(a) for a in bad if a not in allowed and not any(now[a - 1] == 0x16 and s[f] < a < s[f] + 120 for f in ("move_right", "move_left"))]
        assert not bad, "The program was overwritten: %s" % ["%04X" % a for a in bad[:5]]


def solve(args):
    n, rom = args; g = Game(n + 1, rom); m = g.m; l = pages[n]
    try:
        g.select(n); first = None
        for step, x, y in l.solution:
            g.do(step, x, y)
            if x is None and first is None: first = m.frames, m.w("ticks")
        g.wait(lambda: m.b("result"), limit=9000)
        frames, steps = m.frames - first[0], m.w("ticks") - first[1]
        assert m.b("result") == WON, "Not solved"
        g.model = None; g.run(20)
        made = l.digs - m.b("digs_left"); record = m.ram[m.sym["RECORDS"] + n]
        assert made == l.par and record == made + 1, "%d digs, record %d" % (made, record - 1)
        g.check_code()
        return n + 1, l.name, "ok, %4d steps in %4d frames (%3d%%), %4d steps and pictures compared, slowest step %d frames" % (steps, frames, 100 * steps / frames, g.steps, g.longest)
    except AssertionError as e:
        save_png(m.image(), os.path.join(root, "build", "fail%d.png" % (n + 1)), 2)
        return n + 1, l.name, "FAILED: %s" % (e,)


def noise(args):
    seed, rom = args; g = Game(seed, rom); r = random.Random(seed); m = g.m; n = seed % COUNT; digs = 0
    try:
        for _ in range(3):
            n = r.randrange(COUNT); g.select(n); m.poke("digs_left", r.choice((50, pages[n].digs))); g.model = None
            # More digs than usual, and the model has to know.
            p = m.b("digs_left"); old = pages[n].digs; pages[n].digs = p; g.start(n) if m.w("ticks") == 0 else None; pages[n].digs = old
            held = 0
            if r.random() < .8: g.press(B)
            for _ in range(r.choice((300, 900))):
                if r.random() < .12: held = r.choice((0, LEFT, RIGHT, UP, DOWN, DOWN, LEFT | UP, RIGHT | DOWN)) | r.choice((0, A, A))
                b = held
                if r.random() < .004: b |= B
                if r.random() < .05 and not m.b("opened"): b |= SELECT
                if r.random() < .01: g.run(3); g.press(START, r.randrange(4, 20)); b = START
                g.run(1, b)
                if m.b("result"): break
            digs += m.b("digs_made"); g.model = None; g.run(10)
        g.check_code()
        return seed, "random", "ok, %d steps and pictures compared, %d digs, slowest step %d frames" % (g.steps, digs, g.longest)
    except AssertionError as e:
        save_png(m.image(), os.path.join(root, "build", "fail_random%d.png" % seed), 2)
        return seed, "random", "FAILED in level %d: %s" % (n + 1, e)


def menus(args):
    _, rom = args; g = Game(1, rom); m = g.m
    try:
        l = pages[0]; g.select(0); start = g.map().copy()
        digs = [(x, y) for _, x, y in l.solution if x is not None][:4]
        for x, y in digs: g.do(0, x, y)
        assert m.b("plan_count") == 4, "Digs are not recorded"
        g.press(SELECT); g.press(SELECT); assert m.b("plan_count") == 2 and m.b("digs_left") == l.digs - 2, "Select does not take back"
        plan = g.map().copy(); assert (plan != start).sum() == 2, "Wrong tiles after taking back"
        # Water, more digging, and back to the plan.
        g.do(0, None, None); g.run(50); g.do(0, *digs[2]); g.press(SELECT, 0); g.loaded(0)
        assert (g.map() == plan).all() and m.b("digs_left") == l.digs - 2 and not m.b("water_on"), "Select does not go back"
        g.press(SELECT); g.wait(lambda: m.b("plan_count") == 1, limit=100)          # The field is drawn first.
        # Pause: go on, start again, leave.
        g.press(START, 20); t = m.w("ticks"); g.run(20); assert m.w("ticks") == t, "No pause"
        g.press(START); g.run(20); assert m.w("ticks") > t and m.b("plan_count") == 1, "Does not go on"
        g.press(START, 20); g.press(A, 0); g.loaded(0); assert (g.map() == start).all() and m.b("digs_left") == l.digs, "Does not start again"
        g.run(30); g.title()
        # Selecting levels goes around in both directions.
        g.press(LEFT, 10); assert m.b("level_choice") == COUNT - 1, "No way around"; g.press(RIGHT, 10); assert m.b("level_choice") == 0, "No way back"
        # Solve a level with pauses, go on to the next one, and find the record after a reset.
        g.select(0)
        for a in l.solution: g.do(*a)
        for _ in range(5): g.run(30); g.press(START, 15); g.press(START, 1)
        g.wait(lambda: m.b("result"), limit=3000); g.model = None; g.run(70); g.press(A); g.wait(lambda: m.b("level") == 1 and m.b("cursor_on"))
        record = m.ram[m.sym["RECORDS"]:][:COUNT + 1].copy(); assert record[0] == l.par + 1 and not record[1:COUNT].any(), "Wrong records"
        g.check_code()
        if rom:
            m2 = new(2, True); m2.ram[:] = m.ram
            for _ in range(300): m2.frame()
            assert m2.b("level") == COUNT and (m2.ram[m.sym["RECORDS"]:][:COUNT + 1] == record).all(), "The record is lost after a reset"
        return 0, "menus", "ok"
    except AssertionError as e:
        save_png(m.image(), os.path.join(root, "build", "fail_menus.png"), 2)
        return 0, "menus", "FAILED: %s" % (e,)


def symmetry(args):
    """Only in the model, which the other tests compare with the game: pour water on tables of different sizes, with
    a wall below them that keeps the halves apart."""
    from model import Level
    shares = []
    for width in range(3, 17, 2):
        for height in range(6, 20, 2):
            for x in 15, 16:
                l = Level(); l.water = 800; l.sources = 1; l.source[0][:] = (x, 1)
                for v in range(28):
                    for u in range(32):
                        l.map[v][u] = ROCK if u in (0, 31) or v in (0, 27) or v == height and abs(u - x) <= width // 2 or u == x and v > height else 0
                m = Model(l); m.valve(1); m.step(2500); assert m.wet == 800
                w = np.unpackbits(m.w, axis=1, bitorder="little"); shares.append(int(w[:, :x * 4].sum()))
    bad = [v for v in shares if abs(v - 400) > 4]
    return 0, "symmetry", ("FAILED" if bad else "ok") + ", %d tables, left side gets %d to %d of 800" % (len(shares), min(shares), max(shares))


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "all"; rom = "rom" in sys.argv; out = []
    Game(1, rom); levels.play(pages[0])          # Compiles both models if needed.
    with ProcessPoolExecutor(6) as pool:
        if what in ("solve", "all"): out += pool.map(solve, [(n, rom) for n in range(COUNT)])
        if what in ("random", "all"): out += pool.map(noise, [(s, rom) for s in range(1, 25)])
        if what in ("menus", "all"): out += pool.map(menus, [(0, rom)])
        if what in ("symmetry", "all"): out += pool.map(symmetry, [0])
    for n, name, text in out: print("%2d %-19s %s" % (n, name, text))
    bad = sum("FAILED" in t for _, _, t in out)
    print("%d of %d failed" % (bad, len(out)) if bad else "All %d are fine" % len(out)); sys.exit(bad > 0)


if __name__ == "__main__": main()
