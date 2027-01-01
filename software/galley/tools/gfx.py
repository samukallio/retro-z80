"""Translate the graphics, the kitchens, the font and the songs, and write all of it into data.asm.

The leftmost pixel is bit 0 of a byte.
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(os.path.join(root, "..", "library", "tools"))
from convert import db, glyphs, parse, tracks
import pictures

# In the order of the numbers in galley.asm.
ITEMS = ("fish carrot onion dough tuna fillet carrots onions steak fried grilled bread burnt dirty plate "
         "d_fillet d_carrot d_onion d_salad d_fried d_fried_carrot d_bread d_sandwich d_steak d_steak_onion "
         "soup_carrot soup_onion soup_fish").split()
TILES = "floor wall gap smooth rail crate board table pot pan oven bellows rack return sink hatch bin".split()
SIGNS = "target aim arrow shout pot_c pot_o pot_f pot_cc pot_oo pot_fo steam warn two broken".split()
POSES = "side side_walk side_work down down_walk down_work up up_walk up_work".split()
LETTERS = {".": "floor", "#": "wall", "~": "gap", "=": "smooth", "+": "rail", "B": "board", "T": "table", "P": "pot", "F": "pan",
           "O": "oven", "W": "bellows", "D": "rack", "R": "return", "S": "sink", "H": "hatch", "X": "bin",
           "f": "fish", "c": "carrot", "o": "onion", "d": "dough", "t": "tuna", "1": "floor", "2": "floor"}
WAVES = {".": 0, "L": 1, "R": 2, "U": 3, "D": 4}
# How to make every dish, for the card before a kitchen: items, tiles, + and =.
RECIPES = {
    "d_fillet": "fish board", "d_carrot": "carrot board", "d_salad": "carrot board + onion board",
    "d_fried": "fish board pan", "d_fried_carrot": "fish board pan + carrot board", "d_bread": "dough oven",
    "d_sandwich": "fish board pan + dough oven", "d_steak": "tuna table pan", "d_steak_onion": "tuna table pan + onion board",
    "soup_carrot": "carrot carrot board pot", "soup_onion": "onion onion board pot", "soup_fish": "fish onion board pot"}
TEXT_COLUMNS = 30


def value(row): return sum(1 << i for i, c in enumerate(row) if c == "#")


def check(name, rows):
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), (name, len(rows), [len(r) for r in rows])


def sprite(rows, fill=True):
    """16 rows: pixels that are covered, and those that are white, 2 bytes each."""
    white = [value(r) for r in rows]
    # The inside is black as well, so fill the gaps of each row first.
    full = [(2 << w.bit_length() - 1) - (w & -w) if w and fill else w for w in white]
    out = []
    for i, w in enumerate(white):
        near = full[i] | (full[i - 1] if i else 0) | (full[i + 1] if i < 15 else 0)
        cover = (near | full[i] << 1 | full[i] >> 1) & 0xFFFF
        out += [cover & 255, cover >> 8, w & 255, w >> 8]
    return out


def flip(rows): return [r[::-1] for r in rows]


def load_kitchens():
    out = []
    for kind, name, lines in parse(os.path.join(root, "kitchens.txt")):
        assert kind == "kitchen"
        k = {"name": name.replace("_", " "), "map": [], "text": []}
        for l in lines:
            word, _, rest = l.partition(" ")
            if word == "text": k["text"].append(rest)
            elif word in ("time", "every", "patience", "plates"): k[word] = int(rest)
            elif word in ("orders", "one", "two"): k[word] = rest.split()
            elif word == "waves": k["waves"] = rest.replace(" ", "")
            else: k["map"].append(l)
        assert len(k["map"]) == 12 and all(len(r) == 15 for r in k["map"]), (name, [len(r) for r in k["map"]])
        assert len(k["text"]) <= 3 and all(len(t) <= TEXT_COLUMNS for t in k["text"]), (name, k["text"])
        assert len(k["orders"]) == 8, name
        # Cooks and things cannot leave the kitchen, and plates that are counted need a way back.
        edge = k["map"][0] + k["map"][11] + "".join(r[0] + r[14] for r in k["map"]); everything = "".join(k["map"])
        assert not set(edge) & set(".~12="), name
        assert bool(k["plates"]) == ("R" in everything) == ("S" in everything), name
        out.append(k)
    return out


def start(k, c):
    return next(y * 16 + r.index(c) for y, r in enumerate(k["map"]) if c in r)


def runs(data):
    """Count and value, and a 0 at the end."""
    out, i = [], 0
    while i < len(data):
        n = 1
        while i + n < len(data) and data[i + n] == data[i]: n += 1
        out += [n, data[i]]; i += n
    return out + [0]


def kitchens():
    """See load_kitchen in kitchen.asm."""
    out = ["KITCHEN_COUNT: equ %d" % len(load_kitchens()), "kitchens:"]
    all_ = load_kitchens()
    out += ["    dw _%d" % i for i in range(len(all_))]
    crates = len(TILES)
    for i, k in enumerate(all_):
        cells = [LETTERS[c] for r in k["map"] for c in r]
        cells = [TILES.index(c) if c in TILES else crates + ITEMS.index(c) for c in cells]
        waves = []
        for j, c in enumerate(k["waves"]):
            if waves and waves[-1] >> 5 == WAVES[c] and waves[-1] & 31 < 31: waves[-1] += 1
            else: waves.append(WAVES[c] << 5 | 1)
        seen = list(dict.fromkeys(k["orders"]))
        assert len(seen) <= 5, k["name"]
        m, s = divmod(k["time"], 60)
        head = [s // 10 << 4 | s % 10, m, k["every"], k["patience"] * 50 // 24, k["plates"], start(k, "1"), start(k, "2")]
        assert max(head) < 256, head
        out += ["_%d:" % i, db(head), db([1 + ITEMS.index(d) for d in k["orders"]])]
        out += ["    dw " + ", ".join(k["one"] + k["two"])]
        out += [db(runs(cells)), db(waves + [0]), db([1 + ITEMS.index(d) for d in seen] + [0])]
        out += ['    db "%s", 0' % k["name"]] + ['    db "%s", 0' % t for t in (k["text"] + ["", "", ""])[:3]]
    return out


def recipes():
    """Words for the card: a number of an item, $80 + a tile, or $FE for + and 0 at the end."""
    out = ["recipes:"]
    for d in ITEMS[15:]: out.append("    dw " + ("_r_" + d if d in RECIPES else "0"))
    for d, r in RECIPES.items():
        out += ["_r_%s:" % d, db([0xFE if w == "+" else 0x80 | TILES.index(w) if w in TILES else 1 + ITEMS.index(w) for w in r.split()] + [0])]
    return out


def main():
    out = ["; Generated by tools/gfx.py.  Do not edit.\n"]
    art = {"item": {}, "cook": {}, "tile": {}, "sign": {}, "small": {}, "stars": {}}
    for kind, name, rows in parse(os.path.join(root, "gfx.txt")):
        if kind not in ("small", "stars"): check(name, rows)
        art[kind][name] = rows
    out.append("gfx_items:                          ; From number 1 on")
    out += [db(sprite(art["item"][n])) for n in ITEMS]
    out.append("gfx_signs:")
    out += [db(sprite(art["sign"][n], n not in ("target",))) for n in SIGNS]
    out += ["SIGN_%s: equ %d" % (n.upper(), i) for i, n in enumerate(SIGNS)]
    out.append("gfx_tiles:")
    out += [db([b for r in art["tile"][n] for b in (value(r) & 255, value(r) >> 8)]) for n in TILES]
    # For each cook: 3 poses to the left, right, up and down.  Walking, up and down also have the other leg.
    out.append("gfx_cooks:")
    for n in "12":
        a = {p: art["cook"]["%s.%s" % (n, p)] for p in POSES}
        for side, f in ("side", flip), ("side", list), ("up", list), ("down", list):
            four = [a[side], a[side + "_walk"], a[side] if side == "side" else flip(a[side + "_walk"]), a[side + "_work"]]
            out += [db(sprite(f(r))) for r in four]
    for n, rows in art["small"].items(): out += ["gfx_%s:" % n, db([value(r) for r in rows])]
    # 0 to 3 of 3 stars, in the middle of 5 bytes.
    out.append("gfx_stars:")
    for n in range(4):
        rows = [value("..." + ".".join(art["stars"]["star" if i < n else "no_star"][y] for i in range(3))) for y in range(11)]
        out.append(db([v >> 8 * i & 255 for v in rows for i in range(5)]))
    for n, full in ("big_star", True), ("big_no_star", False): out += ["gfx_%s:" % n, db(pictures.star(full))]
    bars = [0xFFFF & ~((1 << round(i * 16 / 24)) - 1) for i in range(25)]
    out += ["bar_rows:                           ; The time of an order", db([b for v in bars for b in (v & 255, v >> 8)])]
    out += kitchens() + recipes()
    out += ["ships:                              ; Level, and leaning to the left, right, up and down", db(pictures.ships())]
    for n in pictures.PICTURES: out += ["%s_picture:" % n, db(pictures.packed(getattr(pictures, n)()))]
    g = glyphs()
    out += ["font_data:", db(sum(g[0x20:0x60], [])), "\n; Songs."] + tracks(os.path.join(root, "music.txt"))
    open(os.path.join(root, "data.asm"), "w", newline="\n").write("\n".join(out) + "\n")


if __name__ == "__main__": main()
