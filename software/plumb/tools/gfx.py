"""Convert gfx.txt into gfx.asm.  The leftmost pixel is bit 0 of a byte."""
import os, re, sys
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(here, "..")


def parse(path):
    items = []
    for line in open(path):
        line = line.rstrip("\n")
        if line.startswith(";") or not line: continue
        if line.startswith("@"):
            kind, *name = line[1:].split()
            items.append((kind, name[0] if name else None, []))
        else:
            items[-1][2].append(line)
    return items


def pack(row):
    return [sum(1 << i for i, c in enumerate(row[x:x + 8]) if c == "#") for x in range(0, len(row), 8)]


def db(bytes_):
    return "\n".join("    db " + ", ".join("$%02X" % b for b in bytes_[i:i + 16]) for i in range(0, len(bytes_), 16)) + "\n"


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
        out.append(db([note(t) for t in d["chords"]] + rel("bass") + rel("arp")).rstrip())
        mel = [255 if t == "." else note(t) for t in d.get("melody", [])]
        assert len(mel) in (0, 64), (name, len(mel))
        out.append("    db %d" % bool(mel))
        if mel: out.append(db(mel).rstrip())
    return out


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
            out.append(db([b for r in rows for b in pack(r)]))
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
        out.append(db(data).rstrip())
    out += songs(os.path.join(root, "music.txt"))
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
