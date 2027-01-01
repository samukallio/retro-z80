"""Show how much time every subroutine takes while a bot plays.

  python tools/profile.py [seed] [frames] [multi] [horizon]

"multi" keeps three balls on the table, and "horizon" selects the second one.
"""
import bisect, sys
args = [int(a) for a in sys.argv[1:] if a.isdigit()]; many = "multi" in sys.argv; sys.argv = [a for a in sys.argv if not a.isdigit() and a != "multi"]
from test import *

seed, frames = (args + [1, 2500][len(args):])[:2]
g = Game(seed); m = g.m; bot = Bot(g); total = collections.Counter(); slow = collections.Counter(); count = 0; worst = 0
names = sorted((a, n) for n, a in m.sym.items() if n[0] != "_" and n.islower() and a < m.sym["code_end"])
hist = m.profile(1)
for f in range(frames):
    if many:
        m.poke("multiball", 1); m.poke("ball_number", 1); m.poke("saver", 200)
        for i in range(3):
            if g.ball(i)[0] == "none": g.put(60 + 50 * i, 270, 1, 0, i)
    hist[:] = 0; g.run(1, bot.buttons()); late = not m.stat(3); count += late
    for a in np.nonzero(hist)[0]:
        n = names[max(0, bisect.bisect_right(names, (a, "~")) - 1)][1]; total[n] += int(hist[a])
        if late: slow[n] += int(hist[a])
print("slow frames %d of %d.  Cycles per frame, of 159744, and in slow frames:" % (count, frames))
for n, c in total.most_common(24): print("%7d %7d  %s" % (c / frames, slow[n] / max(1, count), n))
