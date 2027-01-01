"""Translate the graphics, the levels, the font and the songs, and write all of it into data.asm.

The leftmost pixel is bit 0 of a byte.
"""
import math, os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, parse, tracks, used_characters

# --- Lights --------------------------------------------------------------------

BEAM_RADIUS, BEAM_ANGLE = 56, 30            # The angle is half of the beam, in degrees.
LAMP_RADIUS, ROUND_RADIUS, STAR_RADIUS = 44, 40, 28
SLOPE_MAX = 63


def widths(radius):
    """Half the width of a circle for every row, as 128 - width."""
    return [128 - int(math.sqrt(radius ** 2 - (d + .5) ** 2) + .5) if d < radius else 128 for d in range(64)]


def half(middle, angle, above):
    """Slopes of both ends of a light in the half above or below it, or None.  0 degrees = right, 90 = up."""
    low, high = (0, 180) if above else (-180, 0)
    best = None
    for turn in (-360, 0, 360):
        a, b = max(middle - angle + turn, low), min(middle + angle + turn, high)
        if b - a > .5: best = a, b
    if angle >= 180: best = low, high
    if best is None: return None
    slopes = [math.cos(math.radians(t)) / max(1e-9, abs(math.sin(math.radians(t)))) for t in best]
    return sorted(max(-SLOPE_MAX, min(SLOPE_MAX, s)) for s in slopes)


def shape(radius, table, middle=0, angle=180):
    out = ["    db %d\n    dw %s" % (radius, table)]
    for above in (True, False):
        s = half(middle, angle, above)
        out.append("    db %d\n    dw %s" % (s is not None, ", ".join(str(round(v * 256) & 0xFFFF) for v in s or (0, 0))))
    return out


def lights():
    """The tables for light.asm.  They come first, because they have to be in pages of their own."""
    out = ["; Column and masks of every pixel.", "COLUMNS:", db([p >> 3 for p in range(256)]),
           "MASKS_LEFT:", db([255 << (p & 7) & 255 for p in range(256)]),
           "MASKS_RIGHT:", db([255 >> 7 - (p & 7) for p in range(256)])]
    radii = dict(beam=BEAM_RADIUS, lamp=LAMP_RADIUS, round=ROUND_RADIUS, star=STAR_RADIUS)
    for n, r in radii.items(): out += ["widths_%s:" % n, db(widths(r))]
    out += ["reciprocals:"] + ["    dw " + ", ".join(str(min(65535, 65536 // max(d, 1))) for d in range(i, i + 8)) for i in range(0, 72, 8)]
    out.append("beam_shapes:")
    for i in range(16): out += shape(BEAM_RADIUS, "widths_beam", i * 22.5, BEAM_ANGLE)
    for n in ("lamp", "round", "star"): out += ["%s_shape:" % n] + shape(radii[n], "widths_" + n)
    return out


# --- Pictures ------------------------------------------------------------------

def value(row): return sum(1 << i for i, c in enumerate(row) if c == "#")


def sprite(rows, light):
    """Number of rows, and each of them as 2 bytes of covered pixels and 2 bytes of white ones.  With a line
    around it, which is white if light is set."""
    get = lambda x, y: rows[y][x] if 0 <= x < 16 and 0 <= y < len(rows) else "."
    line = "#" if light else "o"
    if len(rows) == 8:                      # A sign has a black plate, so that it can be read everywhere.
        columns = [x for x in range(16) if any(r[x] == "#" for r in rows)]
        rows = ["".join("#" if r[x] == "#" else "o" if min(columns) - 2 < x < max(columns) + 2 else "." for x in range(16)) for r in rows]
    full = [[get(x, y) if get(x, y) != "." else line if any(get(x + i, y + j) != "." for i, j in ((-1, 0), (1, 0), (0, -1), (0, 1)))
             else "." for x in range(16)] for y in range(len(rows))]
    out = [len(rows)]
    for r in full:
        for v in (sum(1 << x for x in range(16) if r[x] != "."), sum(1 << x for x in range(16) if r[x] == "#")): out += [v & 255, v >> 8]
    return out


def pictures():
    tiles, images = [], []
    for kind, name, rows in parse(os.path.join(root, "gfx.txt")):
        size = dict(tile=(8, 8), four=(16, 16), sign=(16, 8)).get(kind, (16, 16))
        assert len(rows) == size[1] and all(len(r) == size[0] for r in rows), (name, [len(r) for r in rows])
        if kind == "tile": tiles.append((name, rows))
        elif kind == "four": tiles += [("%s%d" % (name, i), [r[i % 2 * 8:][:8] for r in rows[i // 2 * 8:][:8]]) for i in range(4)]
        else: images.append((kind, name, rows))
    out = ["\n; Tiles"] + ["TILE_%s: equ %d" % (n.upper(), i) for i, (n, _) in enumerate(tiles)] + ["tile_data:"]
    out += [db([value(r) for r in rows]) for _, rows in tiles]
    # The order of the images, see place_sprites.
    flip = lambda rows: [r[::-1] for r in rows]
    art = {n: (k == "thief", rows) for k, n, rows in images}
    names = []
    for n in "12": names += ["thief%s_left" % n, "thief%s" % n, "thief_up" + n, "thief_down" + n]
    names += ["thief_hands"]
    for n in "12": names += ["guard" + n, "guard_up" + n, "guard%s_left" % n, "guard_down" + n]
    for n in "12": names += ["dog%s_left" % n, "dog" + n]
    names += ["vial1", "vial2", "noise0", "noise1", "noise2", "smoke0", "smoke1", "smoke2", "notice", "seen", "key"]
    special = dict(thief1_left="THIEF", guard1="GUARD", dog1_left="DOG")
    out += ["\n; Sprites"] + ["IMAGE_%s: equ %d" % (special.get(n, n).upper(), i) for i, n in enumerate(names) if n in special or n in names[21:]]
    out += ["IMAGE_THIEF_HANDS: equ 8            ; After IMAGE_THIEF", "image_table:"] + ["    dw image_%s" % n for n in names]
    for n in names:
        light, rows = art[n.replace("_left", "")]
        out += ["image_%s:" % n, db(sprite(flip(rows) if "_left" in n else rows, light))]
    return out


def font():
    """The characters $20 to $5A of the system font that the game uses."""
    used = used_characters([os.path.join(root, "texts.asm")]) | set("0123456789<> :/X'.,") | LEVEL_CHARACTERS
    assert all(" " <= c <= "Z" for c in used), sorted(used)
    return sum([list(g) if chr(c) in used else [0] * 8 for c, g in enumerate(glyphs())][0x20:0x5B], [])


# --- Levels --------------------------------------------------------------------

COLUMNS, ROWS = 32, 26
LEVEL_CHARACTERS = set()
KINDS = dict(beam=1, round=2, dog=3)
LOOKS = {">": 0, "^": 4, "<": 8, "v": 12}


class Level:
    """A level from levels.txt."""
    def __init__(s, name):
        s.name = name; s.hint = []; s.story = []; s.vials = 0; s.time = "1:00"; s.guards = []; s.rows = []

    def finish(s):
        assert len(s.rows) == ROWS and all(len(r) == COLUMNS for r in s.rows), (s.name, [len(r) for r in s.rows])
        cells = [(x, y, c) for y, r in enumerate(s.rows) for x, c in enumerate(r)]
        s.find = lambda k: [(x, y) for x, y, c in cells if c in k]
        s.places = {c: (x, y) for x, y, c in cells if c.islower()}
        s.solid = {(x, y) for x, y, c in cells if c in "#~DLOS"}
        s.opaque = {(x, y) for x, y, c in cells if c in "#D"}
        for x, y, c in cells:
            if x in (0, COLUMNS - 1) or y in (0, ROWS - 1): assert c == "#", (s.name, x, y)
        s.start = [((x + 1) * 8, (y + 1) * 8) for x, y in s.find("E")]
        # Nodes where a guard can walk.  Doors are closed.
        s.nodes = {(x, y) for x in range(1, COLUMNS) for y in range(1, ROWS)
                   if not {(x - 1, y - 1), (x, y - 1), (x - 1, y), (x, y)} & s.solid}
        for g in s.guards: s.check(g)
        return s

    def area(s, start, nodes=None):
        """All nodes that can be reached from there."""
        nodes = s.nodes if nodes is None else nodes
        seen, todo = {start}, [start]
        while todo:
            x, y = todo.pop()
            for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if n in nodes and n not in seen: seen.add(n); todo.append(n)
        return seen

    def check(s, guard):
        """Nothing may be in the way of a guard."""
        stops = [s.places[t] for t in guard["route"] if t.islower() and len(t) == 1]
        for (a, b), (c, d) in zip(stops, stops[1:] + stops[:1]):
            assert a == c or b == d, (s.name, guard, (a, b), (c, d))
            for x in range(min(a, c), max(a, c) + 1):
                for y in range(min(b, d), max(b, d) + 1): assert (x, y) in s.nodes, (s.name, guard["route"], x, y)
        guard["start"] = stops[0]

    def lamp_node(s, x, y):
        """Where a guard stands to light a lamp."""
        reach = set().union(*[s.area(g["start"]) for g in s.guards if g["kind"] != "dog"]) or s.nodes
        near = [(x + i, y + j) for i, j in ((-1, 0), (-1, 1), (2, 0), (2, 1), (0, -1), (1, -1), (0, 2), (1, 2))]
        found = [n for n in near if n in reach]
        return found[0] if found else (0, 0)

    def data(s, label):
        out = ["%s:" % label]
        x, y = s.start[0] if s.start else (128, 128)
        out.append("    db %d, %d, %d" % (s.vials, x, y))
        bits = [c == "#" for r in s.rows for c in r]
        out.append(db([sum(b << i for i, b in enumerate(bits[j:j + 8])) for j in range(0, len(bits), 8)]))
        areas = [a for k, v in (("~", 0x82), (":", 0x08)) for a in s.areas(k, v)]
        lamps = [(v, x, y) + s.lamp_node(x, y) for k, v in (("L", 1), ("O", 2)) for x, y in s.find(k)]
        lamps += [(4, x + 1, y + 1, 0, 0) for x, y in s.find("*")]
        things = [(v, x, y) for k, v in (("$", 1), ("K", 2), ("T", 3), ("*", 4), ("S", 7)) for x, y in s.find(k)]
        doors = s.find("D")
        things += [(6 if (x - 1, y) in doors or (x, y - 1) in doors else 5, x, y) for x, y in doors]
        assert len(lamps) <= 12 and len(things) <= 16 and len(s.guards) <= 4, s.name
        for l in areas, lamps, things:
            out.append("    db %d" % len(l))
            out += ["    db " + ", ".join(map(str, v)) for v in l]
        out.append("    db %d" % len(s.guards))
        routes = []
        for i, g in enumerate(s.guards):
            stops = []; direction = None
            for t in g["route"]:
                if len(t) == 1: stops += s.places[t]
                else: stops += [0x80 | LOOKS[t[0]], int(t[1:])]; direction = LOOKS[t[0]] if direction is None else direction
            x, y = g["start"]
            walk = [s.places[t] for t in g["route"] if len(t) == 1]
            if len(walk) > 1:
                a, b = walk[1]; direction = 0 if a > x else 8 if a < x else 12 if b > y else 4
            out += ["    db %d, %d, %d, %d, %d" % (KINDS[g["kind"]], g["key"], x, y, direction or 0), "    dw %s_route%d" % (label, i)]
            routes += ["%s_route%d:" % (label, i), db(stops + [255])]
        return out + routes

    def areas(s, k, v):
        """Rectangles that cover all cells of one kind."""
        left, out = set(s.find(k)), []
        for x, y in s.find(k):
            if (x, y) not in left: continue
            w = h = 1
            while (x + w, y) in left: w += 1
            while all((x + i, y + h) in left for i in range(w)): h += 1
            left -= {(x + i, y + j) for i in range(w) for j in range(h)}
            out.append((v, x, y, w, h))
        return out


def levels():
    """All levels in levels.txt, by their names."""
    out = []
    for line in open(os.path.join(root, "levels.txt")):
        line = line.rstrip()
        if not line or line[0] == ";": continue
        key, _, rest = line.partition(" ")
        if line[0] == "#": out[-1].rows.append(line)
        elif key == "@level": out.append(Level(rest))
        elif key in ("hint", "story"): getattr(out[-1], key).append(rest); assert len(rest) <= 30, rest
        elif key == "vials": out[-1].vials = int(rest)
        elif key == "time": out[-1].time = rest
        elif key == "guard":
            kind, *route = rest.split()
            out[-1].guards.append(dict(kind=kind, key=int("key" in route), route=[t for t in route if t != "key"]))
        else: raise ValueError(line)
    return [l.finish() for l in out]


def level_data():
    every = levels()
    nights = [l for l in every if l.name not in ("title", "end")]
    for l in nights: LEVEL_CHARACTERS.update(l.name + "".join(l.hint + l.story))
    out = ["\n; Levels", "LEVELS: equ %d" % len(nights), "level_table:"]
    out += ["    dw level%d, name%d, hint%d, story%d" % ((i + 1,) * 4) for i in range(len(nights))]
    out.append("level_times:")
    out += ["    db $%s, $%s" % (l.time.split(":")[1], l.time.split(":")[0]) for l in nights]
    for i, l in enumerate(nights):
        out += l.data("level%d" % (i + 1))
        text = lambda lines: ", ".join('"%s", 0' % t if t else "0" for t in lines)
        out += ["name%d:\n    db %s" % (i + 1, text([l.name])), "hint%d:\n    db %s" % (i + 1, text((l.hint + ["", ""])[:2])),
                "story%d:\n    db %s" % (i + 1, text(l.story + [""]))]
    for l in every:
        if l not in nights: out += l.data("level_" + l.name)
    return out


# --- Sound ---------------------------------------------------------------------

# Each part is (frames, note, change) or (frames, noise bits, high byte of the timer count, change), where
# the change of the count per frame is in units of 16.  More important ones come later.
SFX = dict(
    step=[(2, 4, 40, 20)], throw=[(6, 50, -40)], coin=[(2, 67, 0), (4, 72, 0)], light=[(3, 2, 9, 30), (8, 45, -60)],
    hiss=[(12, 1, 2, 3), (8, 1, 3, 6)], **{"break": [(3, 3, 4, 30), (7, 3, 8, 40)]}, door=[(8, 5, 90, 40), (4, 5, 60, 80)],
    key=[(3, 64, 0), (3, 69, 0), (3, 72, 0), (7, 76, 0)], treasure=[(4, 60, 0), (4, 64, 0), (4, 67, 0), (4, 72, 0), (10, 76, 0)],
    notice=[(4, 52, 0), (6, 57, 0)], bark=[(3, 4, 20, 60), (2, 75, 0), (4, 4, 18, 90)],
    seen=[(4, 69, 0), (4, 75, 0), (4, 69, 0), (8, 75, 0)], start=[(4, 45, 0), (4, 52, 0), (8, 57, 0)],
    caught=[(6, 56, 0), (6, 52, 0), (6, 49, 0), (24, 44, 30)])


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


def main():
    out = ["; Generated by tools/gfx.py.  Do not edit."] + lights() + pictures() + level_data()
    out += ["\nfont_data:", db(font())] + sfx() + ["\n; Songs."] + tracks(os.path.join(root, "music.txt"))
    open(os.path.join(root, "data.asm"), "w", newline="\n").write("\n".join(out) + "\n")


if __name__ == "__main__": main()
