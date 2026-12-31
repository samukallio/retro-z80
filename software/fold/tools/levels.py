"""Check the levels: every one has a solution, and its par is the least number of folds.

  python tools/levels.py [seconds folds rows par keys pins [seed]]

With arguments, it looks for new levels instead, and prints them.  Needs Clang.
"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
root = os.path.join(HERE, "..")
from concurrent.futures import ThreadPoolExecutor
import gfx


def solver():
    src, exe = os.path.join(HERE, "solver.cpp"), os.path.join(root, "build", "solver.exe")
    os.makedirs(os.path.dirname(exe), exist_ok=True)
    if not os.path.exists(exe) or os.path.getmtime(exe) < os.path.getmtime(src):
        subprocess.check_call(["clang++", "-O3", "-std=c++17", "-w", src, "-o", exe])
    return exe


def solve_all(jobs=6):
    """For every level: (name, par, least number of folds, inputs)."""
    exe, pages = solver(), gfx.levels()[:-2]

    def one(i):
        path = os.path.join(root, "build", "level%d.txt" % i); l = pages[i]
        open(path, "w").write("@level %d %d %d %s\n" % (l[0], l[1], l[2], l[3]) + "\n".join(l[5]) + "\n")
        name, least, inputs = subprocess.check_output([exe, "solve", path], text=True).strip().split("|")
        os.remove(path)
        return name, l[2], int(least), inputs.split()
    return list(ThreadPoolExecutor(jobs).map(one, range(len(pages))))


if __name__ == "__main__":
    if len(sys.argv) > 1:
        a = sys.argv[1:]
        sys.exit(subprocess.call([solver(), "search", a[6] if len(a) > 6 else "1", *a[:6]]))
    bad = 0
    for i, (name, par, least, inputs) in enumerate(solve_all()):
        print("%2d %-18s par %d, needs %d %s" % (i + 1, name, par, least, "" if par == least else "  <-- WRONG"))
        bad += par != least
    sys.exit(bad)
