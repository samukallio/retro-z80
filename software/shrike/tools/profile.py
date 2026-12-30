"""Show where the time goes, while the bot plays one mission.

  python tools/profile.py [mission, 1-9] [equipment, 0-3] [frames]
"""
import re, sys
from bot import *


def main():
    a = [int(x) for x in sys.argv[1:]] + [None] * 3
    mission, kit, frames = a[0] or 5, a[1] or 0, a[2] or 2500
    m = new(1); bot = Bot(random.Random(1), 8)
    for _ in range(150): m.frame()
    press(m, A, 60); press(m, A, 30)
    for k, v in KITS[kit].items(): m.poke(k, v)
    m.poke("shield", 16); m.poke("mission", mission - 2 & 255); m.poke("phase", DONE)
    for _ in range(100): m.frame()
    press(m, A, 60); press(m, A, 60)
    hist = m.profile(1); hist[:] = 0; ticks = 0; tick = m.b("tick")
    for _ in range(frames):
        m.poke("shield", 16); m.frame(bot.decide(m)); ticks += m.b("tick") != tick; tick = m.b("tick")
    labels = sorted((m.sym[l[1]], l[1]) for f in ("shrike", "world", "game", "menus", "sound") for l in re.finditer(r"^([a-z]\w*):(?! *(?:equ|ds \d))", open(os.path.join(root, f + ".asm")).read(), re.M) if l[1] in m.sym and m.sym[l[1]] < 0x3000)
    rows = [(int(hist[x:y].sum()) / ticks, n) for (x, n), (y, _) in zip(labels, labels[1:] + [(0x3000, "")])]
    print("%d game frames in %d frames; cycles per game frame, of 159744:" % (ticks, frames))
    for c, n in sorted(rows, reverse=True)[:22]: print("%8.0f  %s" % (c, n))


if __name__ == "__main__": main()
