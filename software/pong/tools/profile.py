"""Show how much time every subroutine takes in a match between two computers.

  python tools/profile.py [court 0-6] [frames]
"""
import bisect, collections, re, sys
from play import *

court, frames = (int(a) for a in (sys.argv[1:] + ["0", "1500"][len(sys.argv) - 1:]))
m = new(5)
for _ in range(80): m.frame()
m.poke("menu_cursor", 1); m.poke("menu_values", court, 4); m.poke("menu_values", 8, 1)
for i in range(20): m.frame(A if i < 2 else 0)
hist = m.profile(1); hist[:] = 0; slow = 0
for i in range(frames):
    m.poke("player1", 9, m.sym["P_CPU"]); m.frame(); slow += not m.stat(3)
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
total = collections.Counter()
for a in np.nonzero(hist)[0]: total[names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]] += int(hist[a])
print("slow frames %d of %d.  Cycles per frame, of 159744:" % (slow, frames))
for n, c in total.most_common(28): print("%7d  %s" % (c / frames, n))
