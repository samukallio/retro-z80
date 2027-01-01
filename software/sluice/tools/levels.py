"""Read levels.txt, and check that every level can be solved.

  python tools/levels.py              Play the recorded solution of every level in model.cpp
  python tools/levels.py luck [file]  How often does a player who does everything at random solve them?
  python tools/levels.py search [n]   Look for solutions with fewer digs, for all levels or for level n
"""
import os, random, sys
from concurrent.futures import ProcessPoolExecutor
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
WIDTH, HEIGHT = 32, 28
TILES = ".#%~vxo|"                          # Numbers of the TILE_ constants.


class Page:
    """A level: water, digs, par, name, hint, goals, solution, tiles, sources, buckets (x, y, switch, goal)."""
    def finish(self):
        assert len(self.rows) == HEIGHT - 2 and all(len(r) == WIDTH - 2 for r in self.rows), (self.name, len(self.rows), [len(r) for r in self.rows])
        rows = ["%" * WIDTH] + ["%" + r + "%" for r in self.rows] + ["%" * WIDTH]
        find = lambda c: [(x, y) for y, r in enumerate(rows) for x, k in enumerate(r) if k == c]
        self.sources = find("S"); goals = list(self.goals); self.buckets = []
        for (x, y), c in sorted([(p, "U") for p in find("U")] + [(p, "K") for p in find("K")], key=lambda b: (b[0][1], b[0][0])):
            w = 4 if c == "U" else 2
            assert x % 2 == 0, (self.name, "A bucket must be in an even column", x, y)
            assert all(rows[y + j][x + i] == (c if (i, j) == (0, 0) else c.lower()) for j in range(3) for i in range(w)), (self.name, c, x, y)
            self.buckets.append((x, y, int(c == "K"), goals.pop(0)))
        assert not goals and all(0 < b[3] <= 240 for b in self.buckets) and len(self.buckets) <= 8 and 1 <= len(self.sources) <= 4, self.name
        assert len(self.name) <= 19 and len(self.hint) <= 30 and self.digs <= 50, self.name
        self.tiles = [[TILES.find(c) if c in TILES else 0 for c in r] for r in rows]

    def level(self):
        """As a structure for model.cpp."""
        from model import Level
        l = Level(); l.water = self.water; l.digs = self.digs
        l.sources = len(self.sources); l.buckets = len(self.buckets)
        for y, r in enumerate(self.tiles):
            for x, k in enumerate(r): l.map[y][x] = k
        for i, s in enumerate(self.sources): l.source[i][:] = s
        for i, (x, y, switch, goal) in enumerate(self.buckets): l.bucket[i][:] = (x, y, 2 - switch, goal, switch)
        return l


def read_levels(path=os.path.join(root, "levels.txt")):
    """All levels.  The last one is the title page."""
    out = []
    for line in open(path):
        line = line.rstrip()
        if not line or line[0] == ";": continue
        if line[0] == "@":
            l = Page(); _, water, digs, par, l.name = line.split(None, 4)
            l.water, l.digs, l.par = int(water), int(digs), int(par); l.hint, l.goals, l.solution, l.rows = "", [], [], []; out.append(l)
        elif line[0] == "!": out[-1].hint = line[1:].strip()
        elif line.startswith("goals "): out[-1].goals = list(map(int, line.split()[1:]))
        elif line.startswith("solution "): out[-1].solution += parse_solution(line.split()[1:])
        else: out[-1].rows.append(line)
    for l in out: l.finish()
    return out


def parse_solution(words):
    """A list of (step, x, y), and (step, None, None) for the button that turns the water on and off.

    "12,5" digs there, or turns a gate.  "12,5-9" and "12-20,5" are lines.  "W" is the water, and "@300" waits
    until this step."""
    out, step = [], 0
    for w in words:
        if w[0] == "@": step = int(w[1:])
        elif w == "W": out.append((step, None, None))
        else:
            r = [list(map(int, p.split("-"))) for p in w.split(",")]
            (x0, x1), (y0, y1) = [(p[0], p[-1]) for p in r]
            for y in range(y0, y1 + 1) if y0 <= y1 else range(y0, y1 - 1, -1):
                for x in range(x0, x1 + 1) if x0 <= x1 else range(x0, x1 - 1, -1): out.append((step, x, y))
    return out


def play(l, limit=8000):
    """Play the solution of a level.  Returns the model, and whether it is solved."""
    from model import Model
    m = Model(l.level()); todo = list(l.solution)
    while m.steps < limit:
        while todo and todo[0][0] <= m.steps:
            _, x, y = todo.pop(0)
            if x is None: m.valve(1 - m.valve_on)
            else: assert m.dig(x, y), "Cannot dig at %d, %d: kind %d, %d digs left" % (x, y, m.map[y, x], m.digs)
        m.step()
        if not m.need: return m, True
    return m, False


def tunnel(l, rnd):
    """The cheapest tunnels from the springs to a bucket, each by way of up to two random places."""
    import heapq
    def path(a, b):
        todo, seen = [(0, a, None)], {}
        while todo:
            d, p, last = heapq.heappop(todo)
            if p in seen: continue
            seen[p] = last
            if p == b: break
            for dx, dy in (1, 0), (-1, 0), (0, 1), (0, -1):
                q = x, y = p[0] + dx, p[1] + dy
                if q in seen or not (0 < x < WIDTH - 1 and 0 < y < HEIGHT - 1): continue
                if q == b or TILES[l.tiles[y][x]] in ".#ox" and l.rows[y - 1][x - 1] not in "UuKkS": heapq.heappush(todo, (d + (TILES[l.tiles[y][x]] == "#") + rnd.random() / 50, q, p))
        out = []
        while b in seen: out.append(b); b = seen[b]
        return out
    tiles, free = set(), [(x, y) for y, r in enumerate(l.tiles) for x, k in enumerate(r) if TILES[k] in ".#" and l.rows[y - 1][x - 1] in ".#"]
    for x, y in l.sources:
        b = rnd.choice(l.buckets); stops = [(x, y + 1)] + rnd.sample(free, rnd.randrange(3)) + [(b[0] + 1, b[1] - 1)]
        for p, q in zip(stops, stops[1:]): tiles |= {(u, v) for u, v in path(p, q) if TILES[l.tiles[v][u]] == "#"}
    return [v * WIDTH + u for u, v in tiles]


def improve(args):
    """Search from the recorded solution, which has to be finished before the water starts, and from other routes."""
    import model
    l, seed = args; rnd = random.Random(seed); recorded = [y * WIDTH + x for _, x, y in l.solution if x is not None]
    l.digs = 99; level = l.level(); found = [model.search(level, recorded, 3000, seed)]
    for i in range(12):
        t = tunnel(l, rnd)
        if len(t) < 60: found.append(model.search(level, t, 700, seed * 100 + i))
    found = [t for t in found if t is not None]
    if not found: return None
    return model.search(level, min(found, key=len), 3000, seed + 50)


def words(tiles):
    """Tiles as a solution in the format of levels.txt: first the vertical lines, then the rest."""
    left, out = {(t % WIDTH, t // WIDTH) for t in tiles}, []
    while left:
        x, y = min(left, key=lambda p: (p[1], p[0])); w = h = 1
        while (x + w, y) in left: w += 1
        while (x, y + h) in left: h += 1
        line = [(x + i, y) for i in range(w)] if w > h else [(x, y + i) for i in range(h)]; left -= set(line)
        out.append("%d-%d,%d" % (x, x + w - 1, y) if w > h else "%d,%d-%d" % (x, y, y + h - 1) if h > 1 else "%d,%d" % (x, y))
    return " ".join(out)


def search(which):
    import model
    model.lib(); todo = []
    for i, l in enumerate(read_levels()[:-1]):
        if which and i + 1 not in which: continue
        if any(step for step, _, _ in l.solution): print("%2d %-20s needs something while the water flows, no search" % (i + 1, l.name))
        else: todo.append((i, l))
    with ProcessPoolExecutor(6) as pool:
        found = list(pool.map(improve, [(l, seed) for _, l in todo for seed in range(6)]))
    for j, (i, l) in enumerate(todo):
        best = min([t for t in found[j * 6:j * 6 + 6] if t is not None], key=len, default=None)
        if best is None: print("%2d %-20s nothing found" % (i + 1, l.name))
        else: print("%2d %-20s par %d, found %d: %s W" % (i + 1, l.name, l.par, len(best), words(best)))


def chance(args):
    import model
    l, seed = args; tiles = [y * WIDTH + x for y, r in enumerate(l.tiles) for x, k in enumerate(r) if TILES[k] in "#xo"]
    return model.luck(l.level(), tiles, 1500, seed)


def luck(path):
    """How often is a level solved by digging and turning gates at random?  Only useful for levels with few such tiles."""
    import model
    model.lib(); todo = [(i, l) for i, l in enumerate(read_levels(path)) if l.name != "TITLE" and sum(TILES[k] in "#xo" for r in l.tiles for k in r) < 40]
    with ProcessPoolExecutor(6) as pool: found = list(pool.map(chance, [(l, seed) for _, l in todo for seed in range(6)]))
    for j, (i, l) in enumerate(todo):
        f = found[j * 6:j * 6 + 6]; wins = sum(w for w, _, _ in f); _, digs, game = min(f, key=lambda a: a[1])
        print("%2d %-20s %4d of 9000 random games solved" % (i + 1, l.name, wins) + (", FEWER DIGS: %d, %s" % (digs, game) if digs < l.par else ""))


def main():
    if sys.argv[1:2] == ["luck"]: luck(sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "levels.txt")); return
    if sys.argv[1:2] == ["search"]: search([int(n) for n in sys.argv[2:]]); return
    bad = 0
    for i, l in enumerate(read_levels()[:-1]):
        try: m, ok = play(l); text = "solved" if ok else "NOT SOLVED"
        except AssertionError as e: ok, text = False, "FAILED: %s" % e
        else:
            fills = " ".join("%d/%d" % (m.fill(j), b[3]) for j, b in enumerate(l.buckets))
            text += " in %d steps, %d digs (par %d, limit %d), water left %d, lost %d, buckets %s" % (m.steps, l.digs - m.digs, l.par, l.digs, m.left, m.lost, fills)
            if ok and l.digs - m.digs != l.par: ok = False; text += "  PAR IS WRONG"
        bad += not ok; print("%2d %-20s %s" % (i + 1, l.name, text))
    sys.exit(bad > 0)


if __name__ == "__main__": main()
