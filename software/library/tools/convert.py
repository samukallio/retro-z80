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


# Songs for sound3.asm, with every voice as a sequence of bytes.
CHORDS = {"": 1, "m": 2, "7": 3, "dim": 4}
REST, LENGTH, CHORD, AGAIN, STOP = 0x60, 0x60, 0xC0, 0x80, 0x81


def tracks(path):
    """Translate the songs in the file for sound3.asm.  The file contains, for every song:

      @song <name> <frames per step> [once]
      lead, bass, chords <note>:<steps>, where the steps stay the same until the next ':'
    """
    out, name, voices = [], None, None
    lines = [l.split(";")[0].split() for l in open(path)] + [["@end", "x"]]
    for l in lines:
        if not l: continue
        if l[0][0] == "@":
            if name:
                streams = [track(name, k, voices.get(k, []), once) for k in ("lead", "bass", "chords")]
                assert len({n for _, n in streams if n}) == 1, (name, [n for _, n in streams])
                out.append("song_%s:\n    db %s" % (name, speed))
                out += ["    dw _%s" % k for k in ("lead", "bass", "chords")]
                for k, (s, n) in zip(("lead", "bass", "chords"), streams):
                    out += ["_%s:" % k, db(s)] + ([] if s[-1] == STOP else ["    dw _%s" % k])
            if l[0] == "@end": return out
            name, speed, voices, once = l[1], l[2], {}, "once" in l
        else: voices.setdefault(l[0], []).extend(t for t in l[1:] if t != "|")


def track(name, kind, tokens, once):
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
