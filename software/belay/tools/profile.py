"""Show how much time every subroutine takes while both players press random buttons.

  python tools/profile.py [frames] [seed]
"""
import bisect, collections, random, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

frames, seed = (args + [4000, 1][len(args):])[:2]
g = Game(seed, 2); m = g.m; r = random.Random(seed); st = [0, 0]
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
hist = m.profile(1); hist[:] = 0; total = collections.Counter()
for _ in range(frames):
    for i in 0, 1:
        if r.random() < .08: st[i] = r.choice((0, LEFT, RIGHT, UP, UP | LEFT, UP | RIGHT, DOWN)) | r.choice((0, A, A, B, B, A | B))
    m.frame(*st)
for a in np.nonzero(hist)[0]: total[names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]] += int(hist[a])
print("Cycles per frame, of 159744.  Waiting for the next frame is a part of present:")
for n, c in total.most_common(26): print("%7d  %s" % (c / frames, n))
