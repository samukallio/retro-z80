"""Draw the graphics, translate the songs, and write both into data.asm.

  python tools/gfx.py [preview.png]

The leftmost pixel is bit 0 of a byte.
"""
import math, os, re, sys
import numpy as np
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, used_characters
sources = ("tetris.asm", "game.asm", "cpu.asm", "menus.asm", "sound.asm")



# --- Pieces ------------------------------------------------------------------

SHAPES = [                                  # In the order I O T S Z J L, as they appear.
    ("....", "####", "....", "...."), (".##.", ".##.", "....", "...."), (".#.", "###", "..."),
    (".##", "##.", "..."), ("##.", ".##", "..."), ("#..", "###", "..."), ("..#", "###", "...")]


def shapes():
    """The blocks of all pieces before they are rotated, as Y * 16 + X."""
    return [y << 4 | x for shape in SHAPES for y, r in enumerate(shape) for x, c in enumerate(r) if c == "#"]


def kicks():
    """The Super Rotation System: offsets to try when a rotated piece does not fit.  In the
    order: other pieces and I, rotation before, 4 x (X, Y).  These are clockwise."""
    other = {(0, 1): "-1 0 -1 1 0 -2 -1 -2", (1, 2): "1 0 1 -1 0 2 1 2", (2, 3): "1 0 1 1 0 -2 1 -2", (3, 0): "-1 0 -1 -1 0 2 -1 2"}
    long = {(0, 1): "-2 0 1 0 -2 -1 1 2", (1, 2): "-1 0 2 0 -1 2 2 -1", (2, 3): "2 0 -1 0 2 1 -1 -2", (3, 0): "1 0 -2 0 1 -2 -2 1"}
    out = []
    for table in (other, long):
        for a in range(4):
            v = [int(t) for t in table[a, (a + 1) % 4].split()]
            out += [-t if i & 1 else t for i, t in enumerate(v)]        # Down is positive here.
    return out


def logo():
    """For every letter: number of blocks, tile, column, and 5 rows of 3 bits in 2 bytes, from bit 0 on."""
    letters = [("###", ".#.", ".#.", ".#.", ".#."), ("###", "#..", "##.", "#..", "###"), ("###", ".#.", ".#.", ".#.", ".#."),
               ("###", "#.#", "##.", "#.#", "#.#"), ("#", "#", "#", "#", "#"), ("###", "#..", "###", "..#", "###")]
    out, left = [], 0
    for rows, fill in zip(letters, (1, 4, 3, 6, 2, 5)):
        bits = sum(1 << y * 3 + x for y, r in enumerate(rows) for x, c in enumerate(r) if c == "#")
        out += [bits.bit_count(), fill << 4, left, bits & 255, bits >> 8]
        left += len(rows[0]) + 1
    return out + [0]


# --- Blocks ------------------------------------------------------------------

def patterns():
    """What the blocks are filled with.  The game adds the outlines.  Small blocks only use the
    8 x 8 pixels in the middle."""
    ring = lambda x, y: max(abs(x - 5), abs(y - 5))
    fills = [
        lambda x, y: 1,                                 # I
        lambda x, y: ring(x, y) <= 1,                   # O
        lambda x, y: (x + y) % 2 == 0,                  # T
        lambda x, y: (x + y) % 4 < 2,                   # S
        lambda x, y: (x - y) % 4 == 0,                  # Z
        lambda x, y: y % 2 == 0,                        # J
        lambda x, y: (x % 4, y % 4) in ((3, 0), (1, 2)),    # L
        lambda x, y: ring(x, y) > 1,                    # Garbage
        lambda x, y: 0]                                 # Ghost
    plain = [                                           # Without outlines.
        lambda x, y: 0,
        lambda x, y: x < 11 and y < 11,                 # Flash
        lambda x, y: (x + y) % 2 == 0,                  # A full row disappears.
        lambda x, y: ring(x, y) <= 2,
        lambda x, y: ring(x, y) <= 1,
        lambda x, y: x % 4 == 1 and y % 4 < 3,          # Trail of a dropped piece.
        lambda x, y: x % 4 == 1 and y % 4 == 0]
    out = []
    for f in fills + plain:
        for y in range(12):
            v = sum(bool(f(x, y)) << x for x in range(12))
            out += [v << 4 & 255, v >> 4]               # The last column is the highest bit.
    return out


# --- Title picture -----------------------------------------------------------

W, H = 128, 104                             # The left half.  The other one is its mirror image.


def picture():
    a = np.zeros((H, W), np.uint8)

    def shape(x0, y0, rows, radius, fill, centre):
        """Something round: outline, and fill(angle from -1 to 1, row from 0 to 1, x, y)."""
        inside = np.zeros((H + 2, W * 2 + 2), bool)
        for i in range(rows):
            r = radius(i / max(1, rows - 1))
            for x in range(W * 2):
                if abs(x + .5 - centre) <= r and 0 <= y0 + i < H: inside[y0 + i + 1, x + 1] = True
        core = inside[1:-1, 1:-1]
        edge = core & ~(inside[:-2, 1:-1] & inside[2:, 1:-1] & inside[1:-1, :-2] & inside[1:-1, 2:])
        near = edge.copy(); near[:, 1:] |= edge[:, :-1]; near[:, :-1] |= edge[:, 1:]
        for i in range(rows):
            y = y0 + i
            if not 0 <= y < H: continue
            r = max(radius(i / max(1, rows - 1)), .5)
            for x in range(W):
                if not core[y, x]: continue
                u = (x + .5 - centre) / r
                a[y, x] = edge[y, x] or not near[y, x] and bool(fill(math.asin(max(-1, min(1, u))) / math.pi * 2, i / rows, x, i))

    def curve(points):
        return lambda t: float(np.interp(t, *zip(*points)))

    def onion(centre, top, width, height, fill):
        r = curve([(0, .03), (.1, .08), (.22, .25), (.36, .62), (.5, .9), (.64, 1), (.78, .97), (.9, .82), (1, .62)])
        shape(0, top, height, lambda t: r(t) * width / 2, fill, centre)
        for y in range(top - 9, top + 1):                       # Cross.
            if y >= 0: a[y, min(int(centre), W - 1)] = 1
        for y, w in ((top - 7, 2), (top - 4, 1)):
            if y >= 0: a[y, max(0, int(centre) - w):int(centre) + w + 1] = 1

    def drum(centre, top, width, height, fill):
        shape(0, top, height, lambda t: width / 2, fill, centre)

    def cornice(centre, top, width):
        drum(centre, top, width, 3, lambda u, t, x, i: 1)

    def windows(count, rows):
        def fill(u, t, x, i):
            k = (u + 1) / 2 * count
            return abs(k % 1 - .5) < .22 and rows[0] <= i < rows[1] 
        return fill

    spiral = lambda n, twist: lambda u, t, x, i: (u * n + t * twist) % 1 < .5
    zigzag = lambda u, t, x, i: (i + abs((x % 8) - 4)) % 6 < 3
    lattice = lambda u, t, x, i: (x + i) % 8 < 2 or (x - i) % 8 < 2
    ribs = lambda u, t, x, i: (u * 3.5) % 1 < .5

    # From the back to the front.
    drum(96, 46, 20, 60, windows(3, (6, 18))); cornice(96, 44, 24); onion(96, 17, 28, 27, spiral(2, 3))
    drum(24, 72, 14, 34, windows(2, (5, 14))); cornice(24, 70, 18); onion(24, 48, 21, 22, ribs)
    drum(72, 66, 20, 40, windows(3, (6, 18))); cornice(72, 64, 24); onion(72, 36, 29, 28, zigzag)
    # The tower in the middle.
    tent = curve([(0, .16), (1, 1)])
    drum(W, 72, 44, 34, windows(5, (7, 22)))
    shape(0, 28, 42, lambda t: tent(t) * 21, lambda u, t, x, i: (u * 4) % 1 < .16 or i % 7 == 0, W)
    cornice(W, 69, 50); drum(W, 24, 7, 5, lambda *_: 1); onion(W, 10, 15, 15, ribs)
    drum(48, 78, 20, 28, windows(3, (6, 18))); cornice(48, 76, 24); onion(48, 46, 31, 30, lattice)
    drum(97, 88, 34, 18, lambda *_: 0); cornice(97, 86, 38)
    # Wall, and snow on the ground.
    drum(66, 98, 200, 6, lambda u, t, x, i: 0)
    for x in range(W):
        if x % 8 < 5: a[95:98, x] = 1
        a[98, x] = 1
        for y in range(99, H): a[y, x] = (x + y * 2) % 4 == 0 if y < 101 else 1
    a[95:98, ::8] = 1
    return a


# --- Font --------------------------------------------------------------------

def font():
    """The characters $20 to $5F of the system font that the game uses."""
    used = used_characters(os.path.join(root, f) for f in sources) | set("0123456789 ")
    assert all(" " <= c <= "_" for c in used), sorted(used)
    return sum([g if chr(c) in used else [0] * 8 for c, g in enumerate(glyphs())][0x20:0x60], [])


# --- Songs -------------------------------------------------------------------

NOTES = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}
CHORDS = {"": 1, "m": 2, "7": 3, "dim": 4}
REST, LENGTH, CHORD, AGAIN, STOP = 0x60, 0x60, 0xC0, 0x80, 0x81


def songs():
    """Every voice is a sequence of bytes, see sound.asm."""
    out, name, voices = [], None, None
    lines = [l.split(";")[0].split() for l in open(os.path.join(root, "music.txt"))] + [["@end", "x"]]
    for l in lines:
        if not l: continue
        if l[0][0] == "@":
            if name:
                streams = [stream(name, k, voices.get(k, []), once) for k in ("lead", "bass", "chords")]
                assert len({n for _, n in streams if n}) == 1, (name, [n for _, n in streams])
                out.append("song_%s:\n    db %s" % (name, speed))
                out += ["    dw _%s" % k for k in ("lead", "bass", "chords")]
                for k, (s, n) in zip(("lead", "bass", "chords"), streams):
                    out += ["_%s:" % k, db(s)] + ([] if s[-1] == STOP else ["    dw _%s" % k])
            if l[0] == "@end": return out
            name, speed, voices, once = l[1], l[2], {}, "once" in l
        else: voices.setdefault(l[0], []).extend(t for t in l[1:] if t != "|")


def stream(name, kind, tokens, once):
    """<note>:<steps>, where the steps stay the same until the next ':'.  '.' is a rest."""
    s, steps, total, length, chord = [], 1, 0, None, 0
    for t in tokens:
        what, _, n = t.partition(":")
        if n: steps = int(n)
        total += steps
        if steps != length: length = steps; s.append(LENGTH + steps)
        if what == ".": s.append(REST); continue
        m = re.fullmatch(r"([A-G]#?)(\d)(m|7|dim)?", what)
        assert m and steps < 32, (name, t)
        note = NOTES[m[1]] + 12 * (int(m[2]) - 1)
        assert 0 <= note < REST
        if kind == "chords":
            c = CHORDS[m[3] or ""]
            if c != chord: chord = c; s.append(CHORD + c)
        s.append(note)
    if not tokens: return [LENGTH + 31, REST, STOP], 0
    return s + [STOP if once else AGAIN], total


# --- Speed -------------------------------------------------------------------

def gravity():
    """Rows per frame at levels 1 to 20, in units of 1/256, following the usual curve."""
    return [min(20 * 256, round(256 / 50 / (.8 - (l - 1) * .007) ** (l - 1))) for l in range(1, 21)]


def main():
    pic = picture()
    out = ["; Generated by tools/gfx.py.  Do not edit.\n"]
    for name, data in (("shapes", shapes()), ("logo", logo()), ("kicks", kicks()), ("patterns", patterns()),
                       ("font_data", font()), ("picture_data", np.packbits(pic, axis=1, bitorder="little").T.ravel())):
        out += ["%s:" % name, db([int(b) & 255 for b in data])]
    out += ["gravity_table:\n    dw " + ", ".join(map(str, gravity())), "PICTURE_ROWS: equ %d" % H]
    out += ["\n; Songs."] + songs()
    open(os.path.join(root, "data.asm"), "w", newline="\n").write("\n".join(out) + "\n")
    if len(sys.argv) > 1:
        from PIL import Image
        Image.fromarray(np.hstack([pic, pic[:, ::-1]]) * 255).resize((1024, H * 4), 0).save(sys.argv[1])


if __name__ == "__main__": main()
