"""Show how much time every subroutine takes while the computer plays against itself.

  python tools/profile.py [frames] [seed]
"""
import bisect, collections, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

frames, seed = (args + [3000, 1][len(args):])[:2]
g = Game(seed, 3, day=3); m = g.m; g.time()
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
total = collections.Counter(); slow = collections.Counter(); count = 0
for _ in range(frames):
    m.frame(); g.hist[g.waits] = 0; late = not m.stat(3); count += late
    for a in np.nonzero(g.hist)[0]:
        n = names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]; total[n] += int(g.hist[a])
        if late: slow[n] += int(g.hist[a])
    g.hist[:] = 0
print("slow frames %d of %d.  Cycles per frame, of 159744, and in slow frames:" % (count, frames))
for n, c in total.most_common(22): print("%7d %7d  %s" % (c / frames, slow[n] / max(1, count), n))
