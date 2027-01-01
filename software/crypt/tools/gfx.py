"""Translate the graphics, the font and the songs, and write all of it into data.asm.

The leftmost pixel is bit 0 of a byte.
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, note, parse, tracks, used_characters
SOURCES = ("text.asm",)
PRICES = 15, 25, 40, 60
BOX = ["#######"] * 2 + ["##...##", "####.##", "##...##", "##.####", "##...##"] + ["#######"]


def blank(): return [["."] * 16 for _ in range(16)]


def put(rows, x, y):
    out = blank()
    for j, r in enumerate(rows):
        for i, c in enumerate(r): out[y + j][x + i] = c
    return ["".join(r) for r in out]


def arrows():
    """An arrow at the edge where something comes in, for every direction."""
    right = ["#...", "##..", "###.", "####", "###.", "##..", "#..."]
    down = ["#######", ".#####.", "..###..", "...#..."]
    corner = ["#####", "####.", "###..", "##...", "#...."]                       # Up and left
    flip = lambda a: [r[::-1] for r in a]
    return [put(flip(right), 11, 4), put(right, 1, 4), put(down[::-1], 4, 11), put(down, 4, 1),
            put(corner, 10, 10), put(flip(corner), 1, 10), put(corner[::-1], 10, 1), put(flip(corner[::-1]), 1, 1)]


def digits():
    """Damage of more than 1, black on white."""
    shapes = {2: "###..#####..###", 3: "###..####..####", 4: "#.##.####..#..#", 5: "####..###..####"}
    out = []
    for n, s in shapes.items():
        small = [s[i:i + 3] for i in range(0, 15, 3)]
        out.append(put(["######"] + ["#" + "".join(".#"[c == "."] for c in r) + "##" for r in small] + ["######"], 10, 9))
    return out


def pips():
    """Health of more than 1."""
    return [put(["##" if (y // 3) >= 4 - n and y % 3 < 2 else ".." for y in range(12)], 0, 4) for n in (2, 3, 4)]


def price(n):
    """A sign with two digits, for the merchant."""
    rows = ["." * 16] * 2 + ["#" * 16, "." * 16]
    for y in range(8): rows.append("".join(".#"[glyphs()[ord(c)][y] >> x & 1] for c in str(n) for x in range(8)))
    return rows + ["." * 16, "#" * 16] + ["." * 16] * 2


def outline(rows):
    """Every row as 2 x 2 bytes: the pixels that the sprite covers, which are one more on all sides, and those
    of them that are black."""
    lit = lambda x, y: 0 <= x < 16 and 0 <= y < 16 and rows[y][x] == "#"
    cover = ["".join(".#"[any(lit(x + i, y + j) for i in (-1, 0, 1) for j in (-1, 0, 1))] for x in range(16)) for y in range(16)]
    a, b = value(cover), value(rows)
    return sum([[c, c ^ v] for c, v in zip(a, b)], [])


def art():
    """All graphics: lists of (name, 16 rows) for the sprites, icons and tiles."""
    out = {"sprite": [], "icon": [], "tile": []}
    for kind, name, rows in parse(os.path.join(root, "gfx.txt")):
        if kind in ("half", "king"):
            half = 8 if kind == "half" else 16
            rows = [r[:half] + r[:half][::-1] for r in rows]
        if kind == "king":
            assert len(rows) == 32
            for i in range(4): out["sprite"].append(("%s%d" % (name, i), [r[i // 2 * 16:][:16] for r in rows[i % 2 * 16:][:16]]))
            kind = None
        if kind in ("half", "copy"): kind = "sprite"
        if kind: out[kind].append((name, rows))
    for prefix, pictures in ("arrow", arrows()), ("damage", digits()), ("health", pips()):
        out["sprite"] += [("%s%d" % (prefix, i), p) for i, p in enumerate(pictures)]
    out["icon"] += [("price%d" % p, price(p)) for p in PRICES]
    icons = dict(out["icon"])
    out["sprite"] = [(name, rows or icons[name]) for name, rows in out["sprite"]]
    for k in out:
        for name, rows in out[k]: assert len(rows) == 16 and all(len(r) == 16 for r in rows), (name, [len(r) for r in rows])
    return out


def value(rows): return [sum(1 << i for i, c in enumerate(r[x:x + 8]) if c == "#") for r in rows for x in (0, 8)]


def font():
    """The characters $20 to $5F of the system font that the game uses."""
    used = used_characters(os.path.join(root, f) for f in SOURCES) | set("0123456789 %&")
    assert all(" " <= c <= "_" for c in used), sorted(used)
    hearts = {"&": (0x36, 0x7F, 0x7F, 0x7F, 0x3E, 0x1C, 0x08, 0), "%": (0x36, 0x49, 0x41, 0x41, 0x22, 0x14, 0x08, 0)}
    return sum([list(hearts.get(chr(c), g)) if chr(c) in used else [0] * 8 for c, g in enumerate(glyphs())][0x20:0x5B], [])


# The sound effects.  Each part is (frames, note, change) or (frames, noise bits, high byte of the timer count, change),
# where the change of the count per frame is in units of 16.  More important ones come later.
SFX = dict(
    step=[(1, 33, 0)], wake=[(3, 50, -19)], menu=[(2, 60, 0)], push=[(6, 4, 46, 19)], hit=[(4, 4, 10, 56)], shot=[(5, 2, 5, 31)],
    leap=[(6, 42, -31)], gust=[(12, 4, 11, 22)], frost=[(12, 1, 3, 4)], fire=[(4, 5, 12, 30), (10, 4, 20, 25)], block=[(2, 75, 0), (4, 69, 0)],
    portal=[(5, 48, -60), (8, 72, 12)], coin=[(2, 67, 0), (4, 72, 0)], kill=[(4, 3, 9, 56), (6, 5, 27, 68)], fall=[(18, 64, 16)],
    boom=[(5, 6, 23, 94), (14, 5, 46, 94)], hurt=[(4, 56, 56), (6, 3, 23, 75)], key=[(3, 64, 0), (3, 69, 0), (3, 72, 0), (7, 76, 0)],
    stairs=[(4, 52, 0), (4, 48, 0), (4, 45, 0), (8, 40, 0)], roar=[(6, 5, 30, 40), (20, 5, 40, 60), (12, 4, 70, 90)])


def sfx():
    """The effects for ../library/sound3.asm: frames, noise mask, timer count, change per frame."""
    out = ["\n; Sound effects."] + ["SFX_%s: equ %d" % (n.upper(), i + 1) for i, n in enumerate(SFX)] + ["sfx_table:"]
    out += ["    dw sfx_%s" % n for n in SFX]
    for n, parts in SFX.items():
        out.append("sfx_%s:" % n)
        for p in parts:
            if len(p) == 4: frames, mask, count = p[0], (1 << p[1]) - 1, p[2] * 256
            else: frames, mask, count = p[0], 0, round(2000000 / (32.7032 * 2 ** (p[1] / 12)))
            out.append("    db %d, %d\n    dw %d, %d" % (frames, mask, count, p[-1] * 16 & 0xFFFF))
        out.append("    db 0")
    return out


def songs():
    """With global labels, because Pasmo cannot read local ones back from build/upper.sym."""
    out = ["\n; Songs."]
    for l in tracks(os.path.join(root, "music.txt")):
        if l.startswith("song_"): name = l.split(":")[0]
        out.append(l.replace("dw _", "dw %s_" % name) if "dw _" in l else name + l if l[0] == "_" else l)
    return out


def main():
    out = ["; Generated by tools/gfx.py.  Do not edit."]
    for kind, items in art().items():
        out.append("")
        out += ["%s_%s: equ %d" % (kind.upper(), name.upper(), i) for i, (name, rows) in enumerate(items)]
        out.append("%s_COUNT: equ %d\n%s_data:" % (kind.upper(), len(items), kind))
        data = [(outline if kind == "sprite" else value)(rows) for name, rows in items]
        out += [db(v) for v in data]
    out += ["font_data:", db(font())] + sfx() + songs()
    open(os.path.join(root, "data.asm"), "w", newline="\n").write("\n".join(out) + "\n")


if __name__ == "__main__": main()
