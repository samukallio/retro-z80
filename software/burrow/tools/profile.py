"""Show how much time every subroutine takes while both players press random buttons.

  python tools/profile.py [frames] [seed]
"""
import bisect, collections, random, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

frames, seed = (args + [4000, 1][len(args):])[:2]
g = Game(seed, 3); m = g.m; r = random.Random(seed); st = [0, 0]
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
hist = m.profile(1); hist[:] = 0; total = collections.Counter(); slow = collections.Counter(); count = 0
for _ in range(frames):
    for i in 0, 1:
        if r.random() < .07:
            st[i] = r.choice((0, LEFT, RIGHT)) | r.choice((0, 0, UP, DOWN)) | r.choice((0, A, A, A, B, START, START | A, START | B, START | B))
    hist[:] = 0; m.frame(*st); late = not m.stat(3); count += late
    for a in np.nonzero(hist)[0]:
        n = names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]; total[n] += int(hist[a])
        if late: slow[n] += int(hist[a])
print("slow frames %d of %d.  Cycles per frame, of 159744, and in slow frames:" % (count, frames))
for n, c in total.most_common(26): print("%7d %7d  %s" % (c / frames, slow[n] / max(1, count), n))
