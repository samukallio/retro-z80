"""Convert gfx.txt into gfx.asm.  The leftmost pixel is bit 0 of a byte."""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, parse, songs, used_characters


def pack(row):
    return [sum(1 << i for i, c in enumerate(row[x:x + 8]) if c == "#") for x in range(0, len(row), 8)]


def font():
    """The characters $20 to $5A of the system font.  Those that the game does not use are left
    empty, because that makes the packed game smaller."""
    used = used_characters([os.path.join(root, "menus.asm")]) | set("0123456789X!-")
    assert all(" " <= c <= "Z" for c in used), used
    data = [g if chr(c) in used else [0] * 8 for c, g in enumerate(glyphs()) if 0x20 <= c <= 0x5A]
    return ["\n; Characters $20 to $5A of the system font, without those that are not used.", "font_data:", db(sum(data, []))]


def main():
    items = parse(os.path.join(root, "gfx.txt"))
    out = ["; Generated from gfx.txt by tools/gfx.py.  Do not edit.\n"]
    for kind, base, size in (("spr16", 0, (16, 16)), ("spr8", 0x80, (8, 8)), ("tile", 0, (16, 16))):
        sel = [i for i in items if i[0] == kind]
        for n, (_, name, rows) in enumerate(sel):
            assert len(rows) == size[1] and all(len(r) == size[0] for r in rows), (name, len(rows), [len(r) for r in rows])
            if kind != "tile": out.append("SPR_%s: equ $%02X" % (name.upper(), base + n))
        out.append("\n%s_data:" % kind)
        for _, name, rows in sel:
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
    open(os.path.join(root, "gfx.asm"), "w", newline="\n").write("\n".join(out) + "\n")
    if len(sys.argv) > 1:       # contact sheet for looking at the art
        import numpy as np
        from PIL import Image
        sel = [i for i in items if i[0] in ("spr16", "spr8", "tile")]
        sheet = np.zeros((((len(sel) + 9) // 10) * 20, 200), np.uint8)
        for n, (_, _, rows) in enumerate(sel):
            y, x = n // 10 * 20 + 2, n % 10 * 20 + 2
            for j, r in enumerate(rows):
                for i, c in enumerate(r): sheet[y + j, x + i] = 255 if c == "#" else 0
        Image.fromarray(sheet).resize((1000, sheet.shape[0] * 5), 0).save(sys.argv[1])


main()
