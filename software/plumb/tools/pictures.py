"""The full-screen pictures: the title and the end.  They are put together from the sprites and
tiles in gfx.txt, enlarged, and packed for the routine unpack in plumb.asm."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "library", "tools"))
from pack import pack
from convert import glyphs


class Picture:
    def __init__(s, items, rows):
        """A shaft of 16 x 16 cells: '#' is rock."""
        s.art = {n: np.array([[c == "#" for c in r] for r in a]) for k, n, a in items if n}
        s.p = np.zeros((len(rows) * 16, 256), bool)
        rock = np.array([[c == "#" for c in r] for r in rows])
        for y, x in zip(*np.nonzero(rock)):
            cell = s.art["rock%d" % (2 if x > 9 else 0)].copy()
            solid = lambda j, i: not (0 <= j < rock.shape[0] and 0 <= i < 16) or rock[j, i]
            # Outlined like in the game.
            if not solid(y - 1, x): cell[:2] = True
            if not solid(y + 1, x): cell[-1] = True
            if not solid(y, x - 1): cell[:, :2] = True
            if not solid(y, x + 1): cell[:, -2:] = True
            s.p[y * 16:y * 16 + 16, x * 16:x * 16 + 16] = cell

    def put(s, a, x, y, scale=1, outline=0):
        """Draw the sprite A, with an empty outline."""
        a = s.art[a] if isinstance(a, str) else a
        a = np.kron(a, np.ones((scale, scale), bool))
        big = np.zeros((s.p.shape[0] + 256, 768), bool)
        big[y + 64:y + 64 + a.shape[0], x + 256:x + 256 + a.shape[1]] = a
        if outline:
            o = big.copy()
            for dy in range(-outline, outline + 1):
                for dx in range(-outline, outline + 1): o |= np.roll(big, (dy, dx), (0, 1))
            s.p &= ~o[64:64 + s.p.shape[0], 256:512]
        s.p |= big[64:64 + s.p.shape[0], 256:512]

    def text(s, t, x, y, scale, outline):
        g = glyphs()
        for i, c in enumerate(t):
            a = np.array([[v >> b & 1 for b in range(8)] for v in g[ord(c)]], bool)
            s.put(a, x + i * 8 * scale, y, scale, outline)

    def packed(s):
        return list(pack(np.packbits(s.p, axis=1, bitorder="little").tobytes()))


def title(items):
    s = Picture(items, ["###########....#", "###########....#", "###########....#", "###########....#",
                        "##########.....#", "##########....##", "#########.....##", "########.......#",
                        "#######........#", "######.........#", "#####..........#", "#####.........##",
                        "######........##", "######.........#", "#####..........#", "#####..........#"])
    s.text("PLUMB", 12, 20, 4, 3)
    s.text("BOB", 12, 56, 4, 3)
    s.put("skull", 96, 138, 4, 4)
    s.put("bob_fall", 184, 12, 3, 2)
    s.put("shot_rivet", 196, 68, 3)
    s.put("shot_rivet", 196, 102, 3)
    s.put("gem1", 228, 124, 1); s.put("gem1", 150, 114, 2); s.put("gem1", 176, 104, 1)
    # The plumb line.
    s.p[56:104, 126:132] = False; s.p[48:104, 128:130] = True
    bob = np.array([[abs(x - 7.5) <= w for x in range(16)] for w in (2, 2, 6, 7, 7, 7, 6, 6, 5, 5, 4, 3, 3, 2, 1, 1)])
    s.put(bob, 121, 104, 1, 3)
    return s


def end(items):
    """Only the lower half."""
    s = Picture(items, ["................"] * 5 + ["#..............#", "##............##", "################"])
    s.put("skull_crack", 72, 36, 3, 2)
    s.p[112:] = Picture(items, ["." * 16, "#" * 16]).p[16:]
    s.put("bob_stand", 104, 2, 2, 2)
    for x, y, n in (36, 96, 2), (52, 96, 2), (44, 80, 2), (188, 96, 2), (204, 96, 2), (174, 104, 1), (24, 88, 1), (196, 80, 2): s.put("gem1", x, y, n)
    return s


def pictures(items):
    return [("title", title(items).packed()), ("end", end(items).packed())]


if __name__ == "__main__":      # Look at them
    from convert import parse
    from PIL import Image
    items = parse(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "gfx.txt"))
    for name, f in ("title", title), ("end", end):
        p = f(items); print(name, len(p.packed()))
        Image.fromarray(p.p.astype(np.uint8) * 255).resize((768, p.p.shape[0] * 3), 0).save(sys.argv[1] + "/%s.png" % name)
