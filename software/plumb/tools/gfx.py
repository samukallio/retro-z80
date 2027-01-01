"""Convert gfx.txt, music.txt and the pictures into gfx.asm.  The leftmost pixel is bit 0 of a byte."""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, parse, songs, used_characters
from pictures import pictures

FLIP = 32           # The mirrored sprites come after the others, and the bosses after them.


def pack(row):
    return [sum(1 << i for i, c in enumerate(row[x:x + 8]) if c == "#") for x in range(0, len(row), 8)]


def font():
    """The characters $20 to $5A of the system font.  Those that the game does not use are left
    empty, which shows when one is missing."""
    used = used_characters([os.path.join(root, f) for f in ("menus.asm", "bosses.asm", "actors.asm")]) | set("0123456789X!-")
    assert all(" " <= c <= "Z" for c in used), used
    data = [g if chr(c) in used else [0] * 8 for c, g in enumerate(glyphs()) if 0x20 <= c <= 0x5A]
    return ["\n; Characters $20 to $5A of the system font, without those that are not used.", "font_data:", db(sum(data, []))]


def sprites(items):
    """The 16 x 16 sprites, with the pictures of the bosses cut into four."""
    sel = [(n, rows) for k, n, rows in items if k == "spr16"]
    assert len(sel) <= FLIP
    spare = [("-", ["." * 16] * 16)] * (FLIP - len(sel))
    out = sel + spare + [(n + " mirrored", [r[::-1] for r in rows]) for n, rows in sel] + spare
    equ = ["SPR_%s: equ $%02X" % (n.upper(), i) for i, (n, _) in enumerate(sel)] + ["FLIP: equ %d" % FLIP]
    for k, n, rows in items:
        if k != "boss": continue
        assert len(rows) == 32 and all(len(r) == 32 for r in rows), n
        equ.append("SPR_%s: equ $%02X" % (n.upper(), len(out)))
        out += [("%s %d" % (n, i), [r[i % 2 * 16:i % 2 * 16 + 16] for r in rows[i // 2 * 16:i // 2 * 16 + 16]]) for i in range(4)]
    assert len(out) <= 128
    return equ, out


def main():
    items = parse(os.path.join(root, "gfx.txt"))
    equ, big = sprites(items)
    out = ["; Generated from gfx.txt by tools/gfx.py.  Do not edit.\n"] + equ
    small = [(n, rows) for k, n, rows in items if k == "spr8"]
    tiles = [(n, rows) for k, n, rows in items if k == "tile"]
    out += ["SPR_%s: equ $%02X" % (n.upper(), 0x80 + i) for i, (n, _) in enumerate(small)]
    for label, sel, size in ("spr16_data", big, 16), ("spr8_data", small, 8), ("tile_data", tiles, 16):
        out.append("\n%s:" % label)
        for name, rows in sel:
            assert len(rows) == size and all(len(r) == size for r in rows), (name, len(rows), [len(r) for r in rows])
            out.append("    ; " + name)
            out.append(db([b for r in rows for b in pack(r)]) + "\n")
    levels = [i[2] for i in items if i[0] == "level"]
    assert len(levels) % 4 == 0
    out.append("LEVELS_PER_AREA: equ %d" % (len(levels) // 4))
    out.append("; Per template: number of rows, then 2 bits per cell, leftmost cell first.")
    out.append("level_data:")
    for rows in levels:
        data = [len(rows)]
        for r in rows:
            assert len(r) == 12, r
            v = sum(".RB=".index(c) << (2 * i) for i, c in enumerate(r))
            data += [v & 255, v >> 8 & 255, v >> 16]
        out.append(db(data))
    out += songs(os.path.join(root, "music.txt")) + font()
    for name, data in pictures(items):
        out += ["\npicture_%s:" % name, db(data)]
    open(os.path.join(root, "gfx.asm"), "w", newline="\n").write("\n".join(out) + "\n")
    if len(sys.argv) > 1:       # contact sheet for looking at the art
        import numpy as np
        from PIL import Image
        sel = big + small + tiles
        sheet = np.zeros((((len(sel) + 15) // 16) * 20, 320), np.uint8)
        for n, (_, rows) in enumerate(sel):
            y, x = n // 16 * 20 + 2, n % 16 * 20 + 2
            for j, r in enumerate(rows):
                for i, c in enumerate(r): sheet[y + j, x + i] = 255 if c == "#" else 0
        Image.fromarray(sheet).resize((1280, sheet.shape[0] * 4), 0).save(sys.argv[1])


main()
