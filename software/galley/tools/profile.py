"""Show how much time every subroutine takes while the bot plays.

  python tools/profile.py [kitchen] [players] [frames]
"""
import bisect, collections, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from bot import *

kitchen, players, frames = args + [11, 2, 3000][len(args):]
g = Game(1); g.start(kitchen, players); g.check_every = 50; b = Bot(g, players); m = g.m
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
hist = m.profile(1); every = collections.Counter(); busy = collections.Counter(); count = 0
def total():
    t = collections.Counter()
    for a in np.nonzero(hist)[0]: t[names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]] += int(hist[a])
    return t
for _ in range(frames):
    hist[:] = 0; g.run(1, *b.step()); t = total(); every += t
    if FRAME - m.halted > 130000: busy += t; count += 1
print("Cycles per frame, of %d: always, and in the %d frames with more than 130000.  %s" % (FRAME, count, g.errors()))
for n, c in busy.most_common(30): print("%7d %7d  %s" % (every[n] / frames, c / max(count, 1), n))
