"""Show how much time every subroutine takes, with random buttons.

  python tools/profile.py [sector, or 0 for a hunt] [frames] [seed]
"""
import bisect, collections, random, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

sector, frames, seed = (args + [6, 2000, 1][len(args):])[:3]
g = Game(seed, max(0, sector - 1), sector == 0); m = g.m; r = random.Random(seed); b = [0, 0]
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
total = collections.Counter(); slowest = collections.Counter(); worst = count = 0; times = []
for _ in range(frames):
    b = [buttons(r, v) for v in b]; h = m.profile(1); h[:] = 0; m.frame(*b); m.poke("air", 90); m.poke("hull", 3)
    if not g.type(0): break
    part = collections.Counter()
    for a in np.nonzero(h)[0]: part[names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]] += int(h[a])
    part["present"] -= m.halted                             # Only what it does, not the time it waits.
    total += part; count += 1; busy = 159744 - m.halted; times.append(busy)
    if busy > worst: worst = busy; slowest = part
print("%d frames, %d slow.  Busy: average %d, longest %d of 159744.  Average, and in the longest frame:" % (count, sum(t > 159700 for t in times), sum(times) / count, worst))
for n, c in slowest.most_common(24): print("%7d %7d  %s" % (total[n] / count, c, n))
