"""Conversion of art, songs and the system font to assembly code, for the gfx.py of the games."""
import os, re
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "font.asm")


def parse(path):
    """Read a file of text art: a list of (kind, name, rows), from "@kind name" and the rows below."""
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


def db(data):
    return "\n".join("    db " + ", ".join("$%02X" % b for b in data[i:i + 16]) for i in range(0, len(data), 16))


NOTES = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def note(s):
    """Semitones above C1."""
    return NOTES[s[:-1]] + 12 * (int(s[-1]) - 1)


def songs(path):
    """Translate the songs in the file for sound.asm.  The file contains, for every song:

      @song <name> <frames per step>
      chords <8 notes, one for every bar>
      bass, arp <16 steps in semitones above the chord, or . for none>
      melody <4 x 16 notes for bars 5 to 8, instead of the arpeggio; may be left out>
    """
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


def used_characters(paths):
    """The characters in the strings of the source files.  Others have to be added by the caller."""
    used = set()
    for path in paths:
        for line in open(path):
            if re.match(r"(\w+:)?\s*db ", line):
                for s in re.findall(r'"([^"]*)"', line): used |= set(s)
    return used


def glyphs():
    """The system font: 8 bytes for each of the characters $00 to $7F."""
    rows = [l for l in open(FONT) if l.strip().startswith("db")]
    return [[int(v, 16) for v in re.findall(r"\$([0-9A-F]{2})", l.split(";")[0])] for l in rows]
