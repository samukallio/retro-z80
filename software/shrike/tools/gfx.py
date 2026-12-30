"""Convert the art, the terrain and the songs into gfx.asm.

  python tools/gfx.py [contact sheet.png]

The leftmost pixel is bit 0 of a byte.  Tiles are stored one column of bytes after the
other, because that is the order in which the game copies them.
"""
import math, os, re, sys
import numpy as np
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(here, "..")

STYLES = ("coast", "canyon", "city")
# Land is always at least two cells wide and high, so that there are only nine
# combinations of edges: north 1, east 2, south 4, west 8.
MASKS = (0, 1, 2, 3, 4, 6, 8, 9, 12)
CODES = "~S .TBF*"          # Cells of the terrain: from 3 on, it is land.


def parse(path):
    items = []
    for line in open(path):
        line = line.rstrip()
        if line.startswith(";") or not line: continue
        if line.startswith("@"):
            kind, *name = line[1:].split()
            items.append((kind, name[0] if name else None, []))
        else:
            items[-1][2].append(line)
    return items


def bits(rows):
    return np.array([[c == "#" for c in r] for r in rows], np.uint8)


def pack_rows(a):
    return list(np.packbits(a, axis=1, bitorder="little").ravel())


def pack_tile(a):
    return list(np.packbits(a, axis=1, bitorder="little").T.ravel())


def db(data):
    return "\n".join("    db " + ", ".join("$%02X" % b for b in data[i:i + 16]) for i in range(0, len(data), 16))


def edge_tile(style, mask):
    """Land with an edge towards the sea in the north (1), east (2), south (4) or west (8)."""
    a = np.zeros((16, 16), np.uint8)
    N, E, S, W = (mask >> i & 1 for i in range(4))
    inside = np.ones((18, 18), bool)        # With a border of one pixel around it.
    # The coast and the canyon look alike on purpose, apart from the cliffs in the south.
    # Everything that repeats takes hardly any space in the packed game.
    wobble = [1] * 16 if style == "city" else [2, 2, 1, 1, 2, 3, 3, 2, 2, 1, 1, 1, 2, 3, 3, 2]
    radius = 0 if style == "city" else 6
    for y in range(-1, 17):
        for x in range(-1, 17):
            n, w = y - wobble[x % 16], x - wobble[y % 16]
            s, e = 15 - y - wobble[(x + 5) % 16], 15 - x - wobble[(y + 5) % 16]
            ok = not (N and n < 0 or S and s < 0 or W and w < 0 or E and e < 0)
            for v, h, dv, dh in ((N, W, n, w), (N, E, n, e), (S, W, s, w), (S, E, s, e)):
                if v and h and dv < radius and dh < radius and math.hypot(radius - dv, radius - dh) > radius + .3: ok = False
            inside[y + 1, x + 1] = ok
    core = inside[1:-1, 1:-1]
    outline = core & ~(inside[:-2, 1:-1] & inside[2:, 1:-1] & inside[1:-1, :-2] & inside[1:-1, 2:])
    a |= outline
    for y in range(16):
        for x in range(16):
            if not core[y, x] or outline[y, x]: continue
            deep = 99                       # Distance to the edge in the south.
            if S: deep = next((d for d in range(1, 17) if y + d >= 16 or outline[y + d, x] or not core[y + d, x]), 99)
            if style != "city": a[y, x] = (x, y) in ((4, 1), (12, 5), (4, 9), (12, 13)) or style == "canyon" and x % 2 == 0 and deep < 4 + x // 2 % 2 * 2
            else: a[y, x] = deep == 6 or deep in (2, 3, 4) and x % 4 == 1
    return a


NOTES = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def note(s):
    """Semitones above C1."""
    return NOTES[s[:-1]] + 12 * (int(s[-1]) - 1)


def songs(path):
    out = ["\n; Songs: frames per step, chord roots, bass, arpeggio, melody (0 = none)."]
    text = "\n".join(l for l in open(path).read().splitlines() if l[:1] != ";")
    for block in text.split("@song ")[1:]:
        lines = [l.split() for l in block.splitlines() if l]
        name, speed = lines[0]
        d = {l[0]: [t for t in l[1:] if t != "|"] for l in lines[1:]}
        rel = lambda k: [255 if t == "." else int(t) for t in d[k]]
        assert len(d["bass"]) == len(d["arp"]) == 16 and len(d["chords"]) == 8, name
        out.append("song_%s:\n    db %s" % (name, speed))
        out.append(db([note(t) for t in d["chords"]] + rel("bass") + rel("arp")))
        mel = [255 if t == "." else note(t) for t in d.get("melody", [])]
        assert len(mel) in (0, 64), (name, len(mel))
        out.append("    db %d" % bool(mel))
        if mel: out.append(db(mel))
    return out


def font():
    """The characters $20 to $5A of the system font that appear in the texts of the game."""
    used = set("0123456789$ ")
    for f in ("menus.asm", "game.asm"):
        if not os.path.exists(os.path.join(root, f)): continue
        for line in open(os.path.join(root, f)):
            if re.match(r"(\w+:)?\s*db ", line):
                for s in re.findall(r'"([^"]*)"', line): used |= set(s)
    rows = [l for l in open(os.path.join(root, "..", "library", "font.asm")) if l.strip().startswith("db")]
    glyphs = [[int(v, 16) for v in re.findall(r"\$([0-9A-F]{2})", l.split(";")[0])] for l in rows]
    out = ["\n; Characters $30 to $5A of the system font, without those that are not used.  The", "; space, $ and - are in the place of three others, see glyph.", "font_data:"]
    moved = {":": " ", ";": "$", ">": "-", "<": ">"}
    assert not used & set(moved) and all(c in "$ -" or "0" <= c <= "Z" for c in used), used
    data = [glyphs[ord(moved.get(chr(c), chr(c)))] if chr(c) in used or chr(c) in moved else [0] * 8 for c in range(0x30, 0x5B)]
    return out + [db(sum(data, []))]


def check_land(chunks):
    """Look for land that is too thin, also where two chunks meet."""
    land = lambda c: c not in "~S"
    for a in chunks:
        for b in chunks:
            rows = a + b
            for y in range(1, 15):
                for x in range(16):
                    if not land(rows[y][x]): continue
                    ew = 0 < x < 15 and not land(rows[y][x - 1]) and not land(rows[y][x + 1])
                    ns = not land(rows[y - 1][x]) and not land(rows[y + 1][x])
                    assert not ew and not ns, "land is too thin at %d, %d:\n%s" % (x, y, "\n".join(rows))


def terrain(items):
    out = []; sector = None; chunks = {}
    for kind, name, rows in items:
        if kind == "sector": sector = chunks[name] = []
        else: sector.append(rows)
    out.append("\n; Terrain: 8 rows from the bottom to the top, 2 cells per byte.")
    for name in STYLES:
        check_land(chunks[name] + [[r[::-1] for r in c] for c in chunks[name]])
        out.append("CHUNKS_%s: equ %d" % (name.upper(), len(chunks[name])))
        out.append("chunks_%s:" % name)
        for rows in chunks[name]:
            assert len(rows) == 8 and all(len(r) == 16 for r in rows), rows
            for y, r in enumerate(rows):
                for x, c in enumerate(r):
                    if c in "TBF*":
                        assert 0 < y < 7, ("feature at the border of a chunk", rows)
                        near = [rows[y - 1][x], rows[y + 1][x], r[max(x - 1, 0)], r[min(x + 1, 15)]]
                        assert not set(near) & set("~S"), ("feature at the edge of the land", name, r, y, x)
            out.append(db([CODES.index(r[x]) | CODES.index(r[x + 1]) << 4 for r in rows[::-1] for x in range(0, 16, 2)]))
    return out


def main():
    items = parse(os.path.join(root, "gfx.txt"))
    out = ["; Generated by tools/gfx.py.  Do not edit.\n"]
    sheet = []
    for kinds in (("sym", "full"), ("boss",)):
        for kind, name, rows in items:
            if kind not in kinds: continue
            a = bits(rows)
            assert a.shape == {"sym": (16, 8), "full": (16, 16), "boss": (32, 24)}[kind], (name, a.shape)
            out.append("gfx_%s:" % name)
            if kind == "boss":
                # Left and centre part of each half.
                for y in (0, 16): out += [db(pack_rows(a[y:y + 16, :16])), db(pack_rows(a[y:y + 16, 16:]))]
            else: out.append(db(pack_rows(a)))
            sheet.append(a if kind == "full" else np.hstack([a, a[:, ::-1]]))
    out.append("\n; Small sprites.\nsmall_data:")
    for n, (_, name, rows) in enumerate(i for i in items if i[0] == "small"):
        a = bits(rows); assert a.shape == (6, 8), name
        out += ["SPR_%s: equ $%02X" % (name.upper(), 0x80 + n), db(pack_rows(a))]
        sheet.append(a)
    out.append("SMALL_COUNT: equ %d" % (n + 1))
    out.append("\n    ds -$ & 255\ntile_data:")
    tiles = [("empty", np.zeros((16, 16), np.uint8))] + [(name, bits(rows)) for k, name, rows in items if k == "tile"]
    tiles += [("%s_edge%s" % (s, m or ""), edge_tile(s, m)) for s in STYLES for m in MASKS]
    for n, (name, a) in enumerate(tiles):
        assert a.shape == (16, 16), name
        if not re.search(r"edge\d", name): out.append("TILE_%s: equ %d" % (name.upper(), n))
        out.append(db(pack_tile(a)))
        sheet.append(a)
    out += terrain(parse(os.path.join(root, "levels.txt")))
    out += font() + songs(os.path.join(root, "music.txt"))
    open(os.path.join(root, "gfx.asm"), "w", newline="\n").write("\n".join(out) + "\n")
    if len(sys.argv) > 1:
        from PIL import Image
        img = np.zeros((36 * ((len(sheet) + 11) // 12), 12 * 50), np.uint8) + 60
        for i, a in enumerate(sheet):
            y, x = i // 12 * 36 + 2, i % 12 * 50 + 1
            img[y:y + a.shape[0], x:x + a.shape[1]] = a * 255
        Image.fromarray(img).resize((img.shape[1] * 2, img.shape[0] * 2), 0).save(sys.argv[1])


main()
