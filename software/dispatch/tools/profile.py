"""Show how much time every subroutine takes while the computer plays.

  python tools/profile.py [frames] [seed] [level] [mode]
"""
import bisect, collections, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

frames, seed, level, mode = (args + [3000, 1, 9, 0][len(args):])[:4]
g = Game(seed, mode, level); m = g.m; g.playing = 0; g.auto()
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
hist = m.profile(1); hist[:] = 0; total = collections.Counter(); slow = collections.Counter(); count = 0; busy = []; streak = 0; rows = collections.Counter()
for _ in range(frames):
    hist[:] = 0; m.frame(); m.poke("title_timer", 0, 1); late = not m.stat(3); count += late; one = collections.Counter()
    for a in np.nonzero(hist)[0]: one[names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]] += int(hist[a])
    total += one; busy.append(159744 - one["wait_shown"])
    if late: slow += one
    streak += late
    if not late: rows[streak] += bool(streak); streak = 0
    if g.over(): m.poke("players", 4, 3); m.poke("players", 4, 10)
print("level %d, slow frames %d of %d.  Busy cycles: average %d, 99%% below %d." % (m.b("level"), count, frames, sum(busy) / frames, sorted(busy)[frames * 99 // 100]))
print("Slow frames in a row, and how often: %s (more than 5: a new railway)" % sorted((n, c) for n, c in rows.items() if c))
print("Cycles per frame, of 159744, and in slow frames:")
for n, c in total.most_common(28): print("%7d %7d  %s" % (c / frames, slow[n] / max(1, count), n))
