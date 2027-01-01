"""Find a way through a level, and prove it in the game itself.

  python tools/solve.py            All levels, with the plans in tools/plans.txt
  python tools/solve.py 3 5        Only these, from 1 on

A plan is a list of places and actions.  Between them, the solver looks for the fastest way on which no guard
can see the thief.  The guards do not react to a thief whom they do not notice, so it is enough to record what they
do while the thief is somewhere else.  After an action, such as putting out a lamp, the rest is recorded again.
The buttons go to tools/solutions.txt, and tools/test.py plays them with the finished ROM.
"""
import os, sys
from multiprocessing import Pool
import numpy as np
from play import *
import gfx

HERE = os.path.dirname(os.path.abspath(__file__))
COLUMNS, ROWS = 32, 26
TOUCH, SIGHT, SMELL, STEP_NOISE = 8, 120, 44, 60           # As in guards.asm
GRID = 2                                    # Pixels between the places that are examined
HORIZON = 1200                              # Steps to look ahead
RETRIES, RECORDINGS = 5, 10                 # How often it tries again in each part, and altogether


class Recording:
    """Where the thief must not be, in every step from now on."""
    def __init__(s, level, log, steps, margin=1):
        s.level = level; m = begin(level.index)
        for b in log:
            step(m, b)
            if m.b("outcome"): raise ValueError("caught")
        s.opaque = (m.ram[m.sym["MAP"]:][:ROWS * 32].reshape(ROWS, 32) & 1).astype(bool)
        s.solid = (m.ram[m.sym["MAP"]:][:ROWS * 32].reshape(ROWS, 32) & 2).astype(bool)
        s.gravel = (m.ram[m.sym["MAP"]:][:ROWS * 32].reshape(ROWS, 32) & 8).astype(bool)
        s.sights = {}
        s.danger = np.zeros((steps, ROWS * 8 // GRID, COLUMNS * 8 // GRID), bool)
        star = m.b("thief_star"); m.poke("thief_star", 0)
        m.poke("place_thief", 0xC9)         # It has no sprite: RET.
        s.belts = []                        # Where the guard with the key is
        for t in range(steps):
            m.poke("thief_x", 4); m.poke("thief_y", 4)     # In the corner of the outer wall, where nobody sees it
            s.belts += [next(((g.x, g.y, g.dir) for g in guards(m) if g.key), None)]
            s.danger[t] = s.examine(m, margin, star)
            step(m)
        m.close()

    def examine(s, m, margin, star):
        y, x = np.mgrid[0:ROWS * 8:GRID, 0:COLUMNS * 8:GRID]
        out = np.zeros(y.shape, bool)
        who = guards(m); loud = s.gravel[y >> 3, x >> 3]
        if star: lit = np.ones(y.shape, bool)
        else:
            dark = np.unpackbits(m.ram[0x4000:0x5A00] ^ m.ram[0x6000:0x7A00], bitorder="little").reshape(ROWS * 8, 256).astype(bool)
            light = ~dark
            lit = np.zeros(y.shape, int)
            for i, j in ((0, 0), (-3, -3), (2, -3), (-3, 3), (2, 3)):
                lit += light[np.clip(y + j, 0, ROWS * 8 - 1), np.clip(x + i, 0, 255)]
            lit = lit >= (1 if margin else 2)
        for g in who:
            dx, dy = abs(x - g.x), abs(y - g.y)
            if g.type == 3: 
                out |= (np.maximum(dx, dy) + np.minimum(dx, dy) // 2 <= SMELL + 4) & s.sight(g.x, g.y); continue
            out |= loud & (np.maximum(dx, dy) + np.minimum(dx, dy) // 2 <= STEP_NOISE + 6)
            out |= (dx <= TOUCH + 2 + margin) & (dy <= TOUCH + 2 + margin)
            angle = np.round(np.arctan2(g.y - y, x - g.x) / (np.pi / 8)).astype(int)
            out |= lit & (np.maximum(dx, dy) <= SIGHT) & ((angle - g.dir + 2 + margin) % 16 < 5 + 2 * margin) & s.sight(g.x, g.y)
        return out

    def sight(s, gx, gy):
        """All places that can be seen from there."""
        if (gx, gy) not in s.sights:
            y, x = np.mgrid[0:ROWS * 8:GRID, 0:COLUMNS * 8:GRID]
            any = np.zeros(y.shape, bool)
            for i, j in ((0, 0), (-3, -3), (3, -3), (-3, 3), (3, 3)):       # A little more than in the game
                free = np.ones(y.shape, bool)
                px, py = np.clip(x + i, 0, 255), np.clip(y + j, 0, ROWS * 8 - 1)
                for k in np.linspace(0, 1, 32)[1:-1]:
                    free &= ~s.opaque[(gy + (py - gy) * k).astype(int) >> 3, (gx + (px - gx) * k).astype(int) >> 3]
                any |= free
            s.sights[gx, gy] = any
        return s.sights[gx, gy]

    def find(s, start, stages, avoid, begin=0, wait=0):
        """The buttons from node start through all the stages, and the last node, or how far it gets.  A stage is a list of
        nodes, one of which has to be reached, or None for the guard with the key.  avoid = nodes that it must not touch
        in each stage."""
        shape = (ROWS, COLUMNS); n = 8 // GRID
        mask = np.zeros(shape, bool)
        for x in range(1, COLUMNS):
            for y in range(1, ROWS): mask[y, x] = not s.solid[y - 1:y + 1, x - 1:x + 1].any()
        ys, xs = np.mgrid[0:ROWS, 0:COLUMNS]
        masks = np.array([mask & ~np.array([[(x, y) in a for x in range(COLUMNS)] for y in range(ROWS)]) for a in avoid])
        goals = []
        for g in stages:
            if g is not None:
                g = {(x, y) for x, y in g if mask[y, x]}; assert g, "No such place"
                g = np.array([[(x, y) in g for x in range(COLUMNS)] for y in range(ROWS)])
            goals.append(g)
        moves = ((0, 0, 0), (1, 0, RIGHT), (-1, 0, LEFT), (0, 1, DOWN), (0, -1, UP))
        now = np.zeros((len(stages),) + shape, bool); now[0, start[1], start[0]] = True
        back = []; best = 0
        # now[k] has the nodes where it can be after k stages.  In back, 5 = it came from the stage before, at the same time.
        for t in range(begin, len(s.danger) - 10, 4):
            came = np.zeros(now.shape, bool)
            if t >= begin + wait:
                for k, g in enumerate(goals):
                    if g is None:
                        bx, by, d = s.belts[t] or (999, 999, 0); g = (abs(xs * 8 - bx) <= 18) & (abs(ys * 8 - by) <= 18)
                        g &= (xs * 8 - bx) * np.cos(d * np.pi / 8) - (ys * 8 - by) * np.sin(d * np.pi / 8) < -12    # Behind it
                    there = now[k] & g
                    if not there.any(): continue
                    best = max(best, k + 1)
                    if k + 1 < len(goals): came[k + 1] = there & ~now[k + 1]; now[k + 1] |= there; continue
                    y, x = np.argwhere(there)[0]; end = int(x), int(y); out = []; i = len(back)
                    while True:
                        if came[k, y, x]: k -= 1; continue
                        if i == 0: break
                        i -= 1; how, came = back[i]; i2, j2, b = moves[how[k, y, x]]
                        out.append(b); x -= i2; y -= j2
                    return [b for b in reversed(out) for _ in range(4)], end
            new = np.zeros(now.shape, bool); how = np.zeros(now.shape, np.int8)
            for c, (i, j, _) in enumerate(moves):
                safe = np.ones(shape, bool)
                for q in range(1, 5):
                    safe &= ~s.danger[t + q][np.clip(ys * n + j * q, 0, ROWS * n - 1), np.clip(xs * n + i * q, 0, COLUMNS * n - 1)]
                moved = np.zeros(now.shape, bool)
                moved[:, max(j, 0):ROWS + min(j, 0), max(i, 0):COLUMNS + min(i, 0)] = \
                    (now & safe)[:, max(-j, 0):ROWS + min(-j, 0), max(-i, 0):COLUMNS + min(-i, 0)]
                moved &= masks
                how[moved & ~new] = c; new |= moved
            back.append((how, came)); now = new
            if not now.any(): break
        return None, best


def near(x, y, size=1, distance=4):
    """Nodes from which the thief touches a thing of size x size cells."""
    d = [(x + i, y + j) for i in range(-1, size + 2) for j in range(-1, size + 2)]
    mx, my = x * 8 + size * 4, y * 8 + size * 4
    return [n for n in d if abs(n[0] * 8 - mx) <= distance and abs(n[1] * 8 - my) <= distance]


def solve(level, plan, show=print):
    """All buttons for a plan, and whether it works.  The words of a plan:
      coin0 coin1 ...  in reading order      key   gem   star   exit   12,5 (a node)
      wait40   at least 40 steps before it goes on, only after an action
    and the actions:
      lamp0 lamp1 ...  put out a lamp        door0 door1 ...  open one
      throw>   throw a vial there            steal   take the key from a belt"""
    reach = lambda places: [(x + i, y + j) for x, y in places for i in range(-1, 3) for j in range(-1, 3) if abs(8 * i - 4) <= 13 and abs(8 * j - 4) <= 13]
    doors = []
    for x, y in level.find("D"):
        if (found := [d for d in doors if (x - 1, y) in d or (x, y - 1) in d]): found[0].append((x, y))
        else: doors.append([(x, y)])
    prize = near(*(level.find("T") + level.find("*"))[0], 2); way_out = near(*level.find("E")[0], 2); taken = False
    keep_off = [near(*level.find(k)[0], 2, 9) for k in ("T" if level.find("T") else "*", "E")]
    # Parts of the plan, each with an action at its end: (stages, words, avoid, wait, action)
    parts = []; stages, words, avoid, wait = [], [], [], 0
    for word in plan + ["end"]:
        name = word.rstrip("0123456789"); number = int(word[len(name):] or 0)
        act = None; goals = "here"
        if word == "end": act = []
        elif "," in word: goals = [tuple(map(int, word.split(",")))]
        elif name == "coin": goals = near(*level.find("$")[number])
        elif name == "key": goals = near(*level.find("K")[0])
        elif name in ("gem", "star"): goals = prize
        elif name == "exit": goals = way_out
        elif name == "wait": wait = number; continue
        elif name == "lamp": goals = reach([level.find("L")[number]]); act = [A, 0, 0, 0, 0, 0, 0, 0]
        elif name == "door": goals = reach(doors[number]); act = [0, 0]
        elif name[:5] == "throw": act = [{"<": LEFT, ">": RIGHT, "^": UP, "v": DOWN}[name[5]], A, 0, 0]
        elif name == "steal": goals = None; act = [A, 0]
        else: raise ValueError(word)
        if goals != "here":
            stages.append(goals); words.append(word); taken |= word in ("gem", "star")
            avoid.append([] if word in ("gem", "star", "exit") else keep_off[taken])
        if act is not None: parts.append((stages, words, avoid, wait, act)); stages, words, avoid, wait = [], [], [], 0
    best = [-1, [], ""]; budget = [RECORDINGS]

    def go(k, log, here):
        """Part k and all after it.  If one of them fails, this one begins later."""
        if k > best[0]: best[:] = k, log, "only got to part %d" % k
        if k == len(parts): return log
        stages, words, avoid, wait, act = parts[k]
        if not stages: return go(k + 1, log + act, here)
        budget[0] -= 1
        if budget[0] < 0: return None
        try: recording = Recording(level, log, HORIZON)
        except ValueError: return None
        for later in range(0, 1 if k == len(parts) - 1 else RETRIES):
            found, end = recording.find(here, stages, avoid, 0, wait + later * 50)
            if found is None:
                if k == best[0]: best[2] = "no way to %s from %s after %d steps" % (words[min(end, len(words) - 1)], here, len(log))
                return None
            done = go(k + 1, log + found + act, end)
            if done is not None: return done
        return None

    log = go(0, [], tuple(v // 8 for v in level.start[0]))
    if log is None: show(best[2]); return best[1], False
    return log, True


def prepare():
    levels = [l for l in gfx.levels() if l.name not in ("title", "end")]
    for i, l in enumerate(levels): l.index = i
    return levels


def replay(level, log, m=None):
    """What happens with these buttons: (outcome, times seen, coins, seconds)"""
    m = begin(level)
    for i, b in enumerate(log):
        try: step(m, b)
        except AssertionError: print("THE GAME HANGS in level %d, step %d" % (level + 1, i), pack(log)); return 0, 0, 0, "", i, (), 0
        if m.b("outcome"): break
    for _ in range(4):
        if not m.b("outcome"): step(m)
    out = m.b("outcome"), m.b("times_seen"), m.b("coins"), "%x:%02x" % (m.b("seconds", 1), m.b("seconds")), i, (m.b("thief_x"), m.b("thief_y")), m.b("watched")
    m.close(); return out


def names(buttons): return "".join(c for c, b in zip("LRUDABS", (LEFT, RIGHT, UP, DOWN, A, B, START)) if buttons & b) or "-"


def pack(log):
    """Runs of the same buttons, such as R12 -4 A1."""
    out = []
    for b in log:
        if out and out[-1][0] == b: out[-1][1] += 1
        else: out.append([b, 1])
    return " ".join("%s%d" % (names(b), n) for b, n in out)


def unpack(text):
    values = dict(zip("LRUDABS-", (LEFT, RIGHT, UP, DOWN, A, B, START, 0)))
    log = []
    for w in text.split():
        name = w.rstrip("0123456789"); log += [sum(values[c] for c in name)] * int(w[len(name):])
    return log


def solutions(file="solutions.txt"):
    return {l.partition(":")[0]: l.partition(":")[2].strip() for l in open(os.path.join(HERE, file)) if ":" in l and l[0] != ";"}


def work(job):
    index, plan = job; level = prepare()[index]; lines = []
    log, ok = solve(level, plan.split(), lines.append)
    result = replay(level.index, log + [0] * 8)
    good = ok and result[:3] == (2, 0, len(level.find("$")))
    return SimpleNamespace(name=level.name, index=index), log, good, result, lines


def main(numbers):
    plans = solutions("plans.txt"); path = os.path.join(HERE, "solutions.txt")
    jobs = [(l.index, plans[l.name]) for l in prepare() if l.name in plans and (not numbers or l.index + 1 in numbers)]
    with Pool(min(4, len(jobs))) as pool:
        for level, log, ok, result, lines in pool.imap_unordered(work, jobs):
            print("%2d %-20s %s  outcome %d, seen %d, coins %d, time %s, step %d of %d, at %s, alarm %d" % (
                (level.index + 1, level.name, "ok  " if ok else "FAIL") + result[:5] + (len(log),) + result[5:]), *lines, sep="\n   ", flush=True)
            if not ok: continue
            known = solutions() if os.path.exists(path) else {}
            known[level.name] = pack(log)
            with open(path, "w", newline="\n") as f:
                f.write("; The buttons for every step of each level, from tools/solve.py.\n")
                for l in prepare():
                    if l.name in known: f.write("%s: %s\n" % (l.name, known[l.name]))


if __name__ == "__main__": main([int(a) for a in sys.argv[1:]])
