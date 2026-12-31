"""Play FOLD in the headless model of the computer, see ../library/tools/machine.py.

  python tools/test.py solve [rom]      Solve every level with the inputs from tools/solver.cpp.  The
                                        player must be exactly where the solver expects them, all the time.
  python tools/test.py random [rom]     Press random buttons.
  python tools/test.py grace            Jump some frames after running over an edge.
  python tools/test.py again [rom]      Start every level again just before the door.
  python tools/test.py change [rom]     Watch the page between two levels.
  python tools/test.py air              Try to fold just when the ground vanishes.
  python tools/test.py timing           Solve some levels with the kernel starting early and late.

All of them also check that nothing disturbs the picture, that the picture shows what the state of the
game says, and that no accesses to the memory go wrong.
"""
import random, sys
from concurrent.futures import ProcessPoolExecutor
import levels
from play import *

CEILING = 0xE0
names = levels.gfx.levels()


class Game:
    def __init__(self, seed=1, rom=False, delay=None):
        self.m = new(seed, rom); self.slow = self.steps = self.checks = 0
        if delay:
            self.m.ram[self.m.sym["kernel_delay"]] = delay
        self.run(140)

    def run(self, n, buttons=0):
        for _ in range(n):
            self.m.frame(buttons)
            if self.m.frames > 60: assert not self.m.glitches, "The VRAM was used while the picture was drawn"
        assert not self.m.stat(4) and not self.m.stat(5), "Stray memory access %d %d %04X" % (self.m.stat(4), self.m.stat(5), self.m.stat(6))

    def press(self, buttons):
        self.run(3, buttons); self.run(3)

    def tick(self, buttons, check=False):
        """One step of the game with these buttons."""
        t, n = self.m.b("ticks"), 0
        while self.m.b("ticks") == t:
            at = self.m.b("player_x"), self.m.b("player_y"), self.m.shadow() if check else None
            self.run(1, buttons); n += 1
            assert n < 80, "The game has stopped"
        if check: self.check_picture(at)            # The step has begun, but is not on the screen yet.
        else: self.slow += n > 1
        # It is finished when it has a picture to show.
        while not self.m.b("frame_ready"):
            self.run(1, buttons); self.slow += 1; n += 1
            assert n < 80, "The game has stopped"
        self.steps += 1

    def vmap(self): return [int(v) for v in self.m.ram[self.m.sym["VMAP"]:][:16]]

    def select_level(self, n):
        """Start level n, from wherever the game is."""
        m = self.m; count = len(names) - 2
        if m.b("level") != count: m.poke("title_time", 0)       # It counts when the title page is open.
        for _ in range(60):
            if m.b("level") == count and m.w("next_runs") and m.b("title_time"): break
            # Leave the end page or a level, through the pause menu.
            if m.b("level") > count: self.press(A)
            elif m.b("level") < count: self.press(B if m.b("message") == 4 else START)
            self.run(6)
        else: assert 0, "Could not leave level %d" % m.b("level")
        m.poke("title_level", n); m.poke("ticks", 0)
        self.press(A); self.hold(0, lambda: m.b("ticks"))
        assert m.b("level") == n, "Level %d started instead of %d" % (m.b("level"), n)

    def snapshot(self):
        """Everything that must be the same whenever the level starts."""
        m = self.m
        return {"VRAM": m.vram.copy(), "SHADOW": m.ram[0x4000:0x6000].copy(), **{
            n: m.ram[m.sym[n]:][:l].copy() for n, l in (("VMAP", 16), ("CELLS", 256), ("folds_free", 1), ("folds_made", 2),
                                                       ("keys_left", 2), ("visible", 1), ("player_x", 3))}}

    def restart(self):
        """Try again from the pause menu.  Returns after the first step of the game."""
        m = self.m
        for _ in range(40):                 # Leave the choice of a fold first.
            if m.b("message") == 4: break
            self.press(START); self.run(20)
        else: assert 0, "Could not pause"
        m.poke("ticks", 0); self.press(A); self.hold(0, lambda: m.b("ticks"))

    def check_restart(self, start):
        for name, now in self.snapshot().items():
            assert (now == start[name]).all(), "%s is different after a restart: %s" % (name, np.flatnonzero(now != start[name])[:8])

    def check_picture(self, at):
        """The page in the VRAM is SHADOW with the player, and the screen shows the visible rows.
        at = X and Y of the player, and SHADOW, when this picture was made."""
        m = self.m
        vram = np.unpackbits(m.vram.copy(), bitorder="little").reshape(256, 256)
        differ = np.argwhere(vram != at[2])
        x, y, rows = at[0] + 8, at[1], self.vmap()
        near = {4 + rows[v >> 4] + (v & 15) for v in range(y, y + 16) if rows[v >> 4] < CEILING}
        assert len(differ), "The player is missing"
        for r, c in differ: assert r in near and x <= c < x + 16, ("Left on the screen", int(r), int(c), x, y)
        # What the screen should show.
        n = m.b("visible"); lines, last = [], None
        for v in rows[1:n + 1]:
            if n < 14 and last is not None and v != last + 16: lines.append(0)
            lines += range(4 + v, 20 + v); last = v
        top = (232 - len(lines)) // 2
        lines = [0] * top + lines + [0] * (232 - top - len(lines)) + list(range(232, 256))
        assert (m.image() == vram[lines]).all(), "Wrong picture"
        self.checks += 1

    def hold(self, buttons, until):
        for _ in range(250):
            if until(): return
            self.run(1, buttons)
        assert 0, "Nothing happens"

    def fold(self, first, size):
        """Choose the band with the buttons.  The game goes on with the next tick."""
        m = self.m; depth = m.b("fold_depth")
        self.hold(B, lambda: m.b("band_gap")); self.run(3)
        for _ in range(60):
            f, s = m.b("cursor_from"), m.b("cursor_size")
            if (f, s) == (first, size): break
            if s != size: self.press(LEFT if s > size else RIGHT)
            else: self.press(UP if f > first else DOWN)
        assert (f, s) == (first, size), ("The cursor does not get there", f, s, first, size)
        self.press(A)
        self.hold(0, lambda: m.b("fold_depth") == depth + 1)

    def unfold(self):
        m = self.m; depth = m.b("fold_depth")
        self.hold(SELECT, lambda: m.b("fold_depth") == depth - 1); self.run(3)


def solve(args):
    n, rom, delay, (name, par, least, simple, inputs) = args
    g = Game(n + 1, rom, delay); m = g.m
    try:
        assert least >= 0, "There is no solution"
        g.select_level(n); g.tick(0, True); changed = False
        for i, a in enumerate(inputs):
            if a[0] == "F": g.fold(*map(int, a[1:].split(","))); changed = True
            elif a == "U": g.unfold(); changed = True
            else:
                a, x, y = map(int, a.split("/"))
                g.tick([0, LEFT, RIGHT][a % 3] | (A if a >= 3 else 0), changed); changed = False
                at = m.b("player_y")
                if y >= 256: y -= 256; at = g.vmap()[at >> 4] >> 4 if m.b("player_phase") == 23 else -1
                assert (m.b("player_x"), at) == (x, y), "Step %d leads to %d, %d and not to %d, %d" % (i, m.b("player_x"), at, x, y)
        assert m.b("result") == 2, "Not at the door, but at %d, %d after %d inputs" % (m.b("player_x"), m.b("player_y"), i + 1)
        assert m.b("folds_count") == least, "Wrong number of folds"
        g.run(40); record = m.ram[0x7F00 + n]
        assert record == least + 1, "Wrong record"
        return n, name, "ok, %d steps, %d slow, %d pictures" % (g.steps, g.slow, g.checks)
    except AssertionError as e:
        save_png(m.image(), os.path.join(root, "build", "fail%d.png" % n), 2)
        return n, name, "FAILED: %s" % (e,)


def grace(late):
    """Run off the edge in level 6, and press the button this many frames after the last one on the
    ground.  The jump must start from the height of the edge, or not at all if it is too late."""
    g = Game(); m = g.m; g.select_level(5); floor = m.b("player_y")
    try:
        g.tick(0)
        while m.b("player_phase") == 23: g.tick(LEFT)
        for _ in range(late): g.tick(LEFT)
        g.tick(LEFT | A); jumped = m.b("player_phase") == 1
        assert jumped == (late < 4), "Jump: %s" % jumped
        if jumped:
            assert m.b("player_y") == floor - 3, "The jump starts at the wrong height"
            while m.b("player_phase") != 23: g.tick(LEFT)
            assert m.b("player_y") == floor and 48 < m.b("player_x") < 80, "Did not reach the other side"
        return late, "grace", "ok, " + ("jump" if jumped else "no jump")
    except AssertionError as e: return late, "grace", "FAILED: %s" % (e,)


def air(ground):
    """Press B in the same step in which the ground below the player vanishes, or does not."""
    g = Game(); m = g.m; g.select_level(5); g.tick(0)
    row = (m.b("player_y") // 16 + 1) * 16
    for x in range(0 if ground else 15): m.poke("CELLS", 0, row - 16 + x)
    g.tick(B); g.run(20)
    folds = m.b("band_gap") != 0
    return ground, "air", "ok" if folds == bool(ground) else "FAILED: Choosing a fold: %s" % folds


def again(args):
    """Solve a level up to the door, and start it again: nothing may be left of the first try."""
    n, rom, _, (name, par, least, simple, inputs) = args
    g = Game(1, rom); m = g.m
    try:
        g.select_level(n); start = g.snapshot()
        for a in inputs[:-12]:
            if a[0] == "F": g.fold(*map(int, a[1:].split(",")))
            elif a == "U": g.unfold()
            else: a = int(a.split("/")[0]); g.tick([0, LEFT, RIGHT][a % 3] | (A if a >= 3 else 0))
        g.restart(); g.check_restart(start)
        return n, name, "ok"
    except AssertionError as e: return n, name, "FAILED: %s" % (e,)


def change(args):
    """The page must close once and open once between two levels, whatever the reason is."""
    why, rom = args
    g = Game(1, rom); m = g.m; g.select_level({"end": len(names) - 3}.get(why, 5)); g.run(5)
    try:
        if why in ("solved", "end"): m.poke("keys_left", 0); m.poke("CELLS", 4, (m.b("player_y") // 16 - 1) * 16 + m.b("player_x") // 16)
        if why == "dead": m.poke("CELLS", 2, (m.b("player_y") // 16 - 1) * 16 + m.b("player_x") // 16)
        if why in ("again", "leave"): g.press(START); g.run(5)
        heights = []
        for i in range(260):
            g.run(1, {"again": A, "leave": B}.get(why, 0) if i < 3 else 0)
            page = np.flatnonzero(m.image()[:228, 8:248].any(1))
            heights.append(int(page[-1] - page[0]) + 1 if len(page) else 0)
            if 0 in heights and heights[-1] >= 224: break
        closed = heights.index(0) if 0 in heights else 0; opened = len(heights) - heights[::-1].index(0) if closed else 0
        assert closed, "The page does not close"
        assert not any(heights[closed:opened]), "The page flashes: %s" % [h for h in heights[closed:opened] if h]
        assert heights[:closed] == sorted(heights[:closed])[::-1] and heights[opened:] == sorted(heights[opened:]), "Not smooth: %s" % heights
        return 0, why, "ok, closed for %d frames" % (opened - closed)
    except AssertionError as e: return 0, why, "FAILED: %s" % (e,)


def noise(args):
    seed, rom = args
    g = Game(seed, rom); r = random.Random(seed); m = g.m; seen = set(); restarts = 0
    try:
        for _ in range(16):
            n = r.randrange(len(names) - 2); g.select_level(n); seen.add(n); start = g.snapshot()
            for _ in range(60):
                b = r.choice([LEFT, RIGHT, RIGHT | A, LEFT | A, B, B, A, UP, DOWN, SELECT, 0, START if r.random() < .1 else RIGHT])
                if m.b("message") == 4 and b == B: b = A        # Try again rather than leave.
                g.run(r.randrange(1, 14), b)
                if r.random() < .5: g.run(r.randrange(1, 4))
                v, k = g.vmap(), m.b("visible")
                hidden = sum(m.b("fold_stack", 8 * i + 1) for i in range(m.b("fold_depth")))
                if m.b("level") < len(names) - 2 and m.b("band_size") == 0:
                    assert v[0] == CEILING and sorted(v[1:k + 1]) == v[1:k + 1] and set(v[k + 1:]) <= {0xF0}, ("Bad map", v, k)
                    assert k + hidden == 14, "Rows were lost"
            if m.b("level") == n: g.restart(); g.check_restart(start); restarts += 1
        return seed, "noise", "ok, %d restarts, levels %s" % (restarts, " ".join(str(n + 1) for n in sorted(seen)))
    except AssertionError as e:
        save_png(m.image(), os.path.join(root, "build", "fail_noise%d.png" % seed), 2)
        return seed, "noise", "FAILED: %s" % (e,)


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "solve"; rom = "rom" in sys.argv
    Game()                                      # Compiles the model if needed.
    with ProcessPoolExecutor(8) as pool:
        if what == "random": out = list(pool.map(noise, [(s, rom) for s in range(1, 17)]))
        elif what == "change": out = list(pool.map(change, [(w, rom) for w in ("solved", "end", "dead", "again", "leave")]))
        elif what == "air": out = list(pool.map(air, range(2)))
        elif what == "grace": out = list(pool.map(grace, range(7)))
        else:
            todo = [(n, rom, None, s) for n, s in enumerate(levels.solve_all())]
            if what == "timing": todo = [(n, rom, d, s) for n, rom, _, s in todo[::5] for d in (197, 203)]
            out = list(pool.map(again if what == "again" else solve, todo))
    for n, name, text in out: print("%2d %-18s %s" % (n + (what in ("solve", "timing", "again")), name, text))
    bad = sum("FAILED" in t for _, _, t in out)
    print("%d of %d failed" % (bad, len(out)) if bad else "All %d are fine" % len(out)); sys.exit(bad > 0)


if __name__ == "__main__": main()
