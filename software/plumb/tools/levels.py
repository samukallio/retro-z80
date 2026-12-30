"""Check that the player can get out of every place in every level template.

  python tools/levels.py

The model is a grid: Bob falls, moves sideways through open cells, and jumps two cells
high from anything solid.  Bricks can be broken from above and below, but not from
the side.  The wall bumps that the generator adds below a template are included.
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
JUMP = 2


def templates():
    out = None; all_ = []
    for line in open(os.path.join(root, "gfx.txt")):
        line = line.strip()
        if line.startswith("@"):
            out = [] if line == "@level" else None
            if out is not None: all_.append(out)
        elif out is not None and line and line[0] != ";": out.append(line)
    return all_


def stuck_cells(rows):
    """Cells that can be reached from the top, but from which the bottom cannot be."""
    g = ["R" + r + "R" for r in rows]; h = len(g)

    def moves(y, x):
        out = []
        if y + 1 < h and g[y + 1][x] != "R": out.append((y + 1, x))
        for dx in (-1, 1):
            if g[y][x + dx] in ".=": out.append((y, x + dx))
        if y + 1 < h and g[y + 1][x] != ".":
            for k in range(1, JUMP + 1):
                if y - k < 0 or g[y - k][x] == "R": break
                # From the air next to a ledge, he can also move onto it.
                out.append((y - k, x))
                out += [(y - k, x + dx) for dx in (-1, 1) if g[y - k][x + dx] in ".="]
        return out

    def reach(start, step):
        seen = set(start); todo = list(start)
        while todo:
            for q in step.get(todo.pop(), ()):
                if q not in seen: seen.add(q); todo.append(q)
        return seen
    cells = [(y, x) for y in range(h) for x in range(14) if g[y][x] != "R"]
    fwd = {c: moves(*c) for c in cells}; back = {}
    for c, to in fwd.items():
        for q in to: back.setdefault(q, []).append(c)
    return reach([c for c in cells if c[0] == 0], fwd) - reach([c for c in cells if c[0] == h - 1], back)


bad = 0
for n, t in enumerate(templates()):
    if n >= 27 and n < 31 and any("R" in r for r in t): print("template", n, "is for the boss, but has rock"); bad += 1
    for r in t:
        # A single cell is hard to fall into.  There has to be a wider way down.
        if "R" in r and not any(r[x] != "R" and r[x + 1] != "R" for x in range(11)): print("template", n, "is too narrow:", r); bad += 1
    for side in ("", "left", "right"):
        bump = "." * 12
        # The generator does not put a bump next to rock in the row above.
        if side == "left" and t[-1][1] != "R": bump = "R" + bump[1:]
        elif side == "right" and t[-1][10] != "R": bump = bump[1:] + "R"
        elif side: continue
        rows = ["." * 12] * 2 + t + [bump, "." * 12]
        s = stuck_cells(rows)
        if s:
            bad += 1; print("\ntemplate %d, bump: %s" % (n, side or "none"))
            for y, r in enumerate(rows): print("".join("x" if (y, x + 1) in s else c for x, c in enumerate(r)))
print(len(templates()), "templates,", bad, "with problems")
sys.exit(bool(bad))
