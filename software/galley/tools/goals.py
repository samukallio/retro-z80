"""Let the bot play all kitchens, and choose the scores for the stars.

  python tools/goals.py [seeds] [write]

Prints the average, the worst and the best score, and 35, 60 and 85 percent of the average, which "write" puts into
kitchens.txt.  Four games run at the same time.
"""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); PATH = os.path.join(HERE, "..", "kitchens.txt")

if sys.argv[1] == "one":
    from bot import play
    k, p, s = map(int, sys.argv[2:5]); g, b, _ = play(k, p, s, check=100)
    print(g.w("score"), g.b("served"), g.b("missed"), len(g.slow), int(g.clean(99999))); sys.exit()

seeds = int(sys.argv[1]); names = re.findall(r"@kitchen (\S+)", open(PATH).read())
todo = [(k, p, s) for k in range(len(names)) for p in (1, 2) for s in range(1, seeds + 1)]; running = []; got = {}
while todo or running:
    while todo and len(running) < 4:
        j = todo.pop(0); running.append((j, subprocess.Popen([sys.executable, __file__, "one", *map(str, j)], stdout=subprocess.PIPE, text=True)))
    j, p = running.pop(0); got[j] = list(map(int, p.communicate()[0].split())); assert not p.returncode
text = open(PATH).read().split("@kitchen ")
for k, n in enumerate(names):
    for p in 1, 2:
        r = [got[k, p, s] for s in range(1, seeds + 1)]; score = [x[0] for x in r]; mean = sum(score) / seeds
        goals = [round(mean * f / 10) * 10 for f in (.35, .6, .85)]
        print("%-18s %d: %4d (%d-%d), served %.1f, missed %.1f, slow %.1f%s   %s" % (n, p, mean, min(score), max(score), *(sum(x[i] for x in r) / seeds for i in (1, 2, 3)), "" if all(x[4] for x in r) else " BAD", goals))
        text[k + 1] = re.sub(r"(?m)^%s .*$" % ("one", "two")[p - 1], "%s %d %d %d" % (("one", "two")[p - 1], *goals), text[k + 1])
if "write" in sys.argv: open(PATH, "w", newline="\n").write("@kitchen ".join(text))
