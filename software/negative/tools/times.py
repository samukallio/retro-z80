"""Measure how long the work for every frame takes, in percent of 1/50 second.

  python tools/times.py [seed] [day] [night]    Levels of the computer, 0 = random buttons
"""
import random, sys
args = [int(a) for a in sys.argv[1:]]; sys.argv = sys.argv[:1]
from test import *

seed, day, night = args + [1, 0, 0][len(args):]
g = Game(seed, night, 1, day); m = g.m; g.time(); r = random.Random(seed); st = [0, 0]; out = []; total = 0
# Without working ahead, every frame begins with the vertical blank, and ends with a wait.
late = m.sym["late"]; code = bytes(m.ram[:0x200])
at = code.index(bytes([0x3E, 100, 0x32, late & 255, late >> 8])); m.ram[at + 1] = 0
while m.b("time_left"):
    for i in 0, 1:
        if r.random() < .07: st[i] = buttons(r)
    m.frame(*st); wait = int(g.hist[g.waits].sum()); g.hist[:] = 0; total += FRAME - wait
    if wait > 60: out.append(total * 100 / FRAME); total = 0
out = np.array(out)
print("seed %d, %d-%d: %d frames, half below %d%%, 95%% below %d%%, 99%% below %d%%, most %d%%.  %.1f%% too slow" % (
    seed, day, night, len(out), *np.percentile(out, (50, 95, 99)), out.max(), (out > 100).mean() * 100))
