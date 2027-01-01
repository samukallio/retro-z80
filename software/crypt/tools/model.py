"""What CRYPT should do, written again in Python: the damage that is planned, what the monsters
do with it, and the picture.  The tests compare the game with this, and the bot plays with it."""
from play import *
from gfx import art, value

INTENTS = "none move kingmove summon hit sweep sides leap shot charge cast blast rays ring rain fire stomp drop breath beams".split()
SHOWN = INTENTS.index("hit")
FLIES = "bat", "ghost"
ROUND = [0] + STEP
AHEAD = (-1, 15), (2, 18), (-16, -15), (32, 33)      # The two squares in front of a boss
RING = -17, -16, -15, -14, -1, 2, 15, 18, 31, 32, 33, 34


BOSSES = "king", "queen", "dragon"
GUARDED, PRIEST = 1, 2                          # Bits of the shield


class State:
    """A copy of everything on the floor while the game waits."""
    def __init__(s, g):
        s.map = bytes(g.page("map")); s.items = bytes(g.page("items")); s.shown = bytes(g.page("harm")); s.fire = bytes(g.page("fire"))
        s.things = {t.slot: t for t in g.things()}; s.hero = g.hero; s.spikes = g.b("spike_time"); s.charms = g.b("charms")
        s.weapon = ITEMS[g.b("weapon")]; s.most = g.b("hearts_most"); s.key = g.b("has_key"); s.stairs = g.b("stairs_square")
        s.tools = [(ITEMS[g.b("tools", i)], g.b("charges", i)) for i in range(3)]; s.over = g.over; s.shop = g.b("shop"); s.boss = g.b("boss"); s.region = g.b("region")
        s.occ = {t.square: t for t in s.things.values()}; s.floor = g.b("floor"); s.gold = g.gold

    def has(s, charm): return bool(s.charms >> CHARMS.index(charm) & 1)

    def harm(s, hero=None, without=(), happens=False):
        """Damage for every square.  When it happens, shots stop at the hero.  Sets hot to the squares where grass
        catches fire."""
        hero = s.hero.square if hero is None else hero; h = [0] * 256; boom = set(); s.hot = hot = set()
        occ = {q: t for q, t in s.occ.items() if t.slot not in without}

        def add(q, n=1):
            q &= 255
            if s.map[q] < WALL: h[q] += n

        def flame(q):
            hot.add(q & 255)
            if not (s.has("cloak") and q == hero): add(q)

        def blast(t):
            boom.add(t.slot)
            for d in ROUND: add(t.square + d, 2); hot.add(t.square + d)

        def ray(q, d):
            while s.map[q] < WALL: add(q); q += d

        if s.spikes == 3:
            for q in range(256):
                if s.map[q] == SPIKES and not (s.has("feather") and q == hero): add(q)
        for q in range(256):
            if s.fire[q] == 1: flame(q)
        for t in occ.values():
            kind = INTENTS[t.intent]; q = t.square; d = STEP[t.dir & 7]
            if kind == "hit": add(q + d)
            if kind == "sweep":
                for side in 0, *((16, -16) if abs(d) == 1 else (1, -1)): add(q + d + side, 2)
            if kind == "sides": [add(q + e) for e in STEP[:4]]
            if kind == "stomp": [add(q + e, 2) for e in STEP]
            if kind == "leap": add(q + 2 * d)
            if kind in ("shot", "charge"):
                for i in range(t.arg):
                    q += d
                    if s.map[q] >= WALL: break
                    add(q)
                    if q in occ or happens and q == hero: break
            if kind == "cast": [add(t.arg + e) for e in [0] + STEP[4:]]
            if kind == "fire": flame(t.arg)
            if kind == "blast": blast(t)
            if kind == "rays": [ray(q + e, e) for e in STEP[t.dir:t.dir + 4]]
            if kind == "ring": [add(q + e) for e in RING]
            if kind == "drop": [add(t.arg + e, 2) for e in (0, 1, 16, 17) if not (t.arg + e in occ and occ[t.arg + e].name.startswith("king"))]
            if kind == "beams": [ray(q + e, d) for d, two in zip(STEP, AHEAD) for e in two]
            if kind == "breath":
                two = [q + e for e in AHEAD[t.dir]]; side = two[1] - two[0]
                for wide in 0, 1, 2, 2, 2:
                    if all(s.map[p] >= WALL for p in two): break
                    [flame(p) for p in range(two[0] - wide * side, two[1] + wide * side + 1, side)]
                    two = [p + d for p in two]
            if kind == "rain":
                for p in range(208):
                    if p in occ and occ[p].name.startswith("king"): continue
                    if bin(p & t.arg).count("1") % 2 == 0: add(p)
        while True:
            new = [t for t in occ.values() if t.name in ("barrel", "bomb", "fuse") and h[t.square] and t.slot not in boom]
            if not new: return h
            for t in new: blast(t)

    def next_fire(s):
        """Grass and fire after this turn, if the hero does not set fire to anything.  After harm()."""
        m, f = list(s.map), list(s.fire); lit = {q for q in s.hot if m[q & 255] == GRASS and not f[q & 255]}
        for q in range(256):
            if s.fire[q] == 1: m[q] = FLOOR; f[q] = 0; lit |= {q + e for e in STEP[:4]}
        return bytes(m), bytes(int(bool(f[q]) or q in lit and m[q] == GRASS) for q in range(256))

    def marks(s):
        """Arrows, and squares where something rises."""
        m, graves = [0] * 256, set()
        for t in s.things.values():
            kind = INTENTS[t.intent]; d = STEP[t.dir & 7]
            if kind in ("move", "leap"): m[t.square + d * (1 + (kind == "leap"))] |= 1 << t.dir
            if kind == "kingmove":
                for e in AHEAD[t.dir]: m[t.square + e] |= 1 << t.dir
            if kind == "summon": graves.add(t.arg)
        return m, graves


def check_turn(a, b):
    """Compare what was shown in state a with state b, after a turn in which the hero only walked or
    waited.  Returns a list of everything that is wrong."""
    wrong = []; hero = b.hero.square
    full = a.harm(hero, happens=True); loud = any(t.name in ("barrel", "bomb", "fuse") for t in a.things.values())
    lost = a.hero.health - b.hero.health; said = a.shown[hero]
    said = min(said, full[hero]) if a.has("feather") and a.map[hero] == SPIKES or a.has("cloak") and hero in a.hot else said      # Shown because monsters are hurt there, but not the hero.
    if a.has("fang") and b.hero.health and lost != min(full[hero], a.hero.health) and len(b.things) < len(a.things): lost += 1     # The fang
    if a.items[hero] != ITEM["potion"]:
        if lost > said or (lost != min(said, a.hero.health) and not loud) or lost != min(full[hero], a.hero.health): wrong.append("hero lost %d, shown %d" % (lost, said))
    if b.over: return wrong
    if a.has("thorns"): return wrong
    if (b.map, b.fire) != a.next_fire(): wrong.append("fire: %s" % [hex(q) for q in range(256) if (b.map[q], b.fire[q]) != tuple(x[q] for x in a.next_fire())])
    for t in b.things.values():
        near = t.type < TYPE["barrel"] and t.name != "priest" and any((p := b.occ.get(t.square + e)) and p.name == "priest" and not p.sleep for e in STEP)
        if near != bool(t.shield & PRIEST): wrong.append("%s at %02x: protected %d" % (t.name, t.square, t.shield))
    # A slime that splits, a boar, or a second turn of the hero with the boots can leave something in the way.
    taken = {x.square for x in a.things.values() if INTENTS[x.intent] in ("none", "hit")} | {x.square for k, x in b.things.items() if k not in a.things or a.things[k].name != x.name or INTENTS[a.things[k].intent] == "charge"}
    for slot, t in a.things.items():
        u = b.things.get(slot); kind = INTENTS[t.intent]
        if t.name.startswith("king") and t.name != "king": continue
        harm = 0 if t.shield else max(full[t.square + e] for e in ((0, 1, 16, 17) if t.name == "king" else (0,)))
        if harm > (a.shown[t.square] if t.name != "king" else harm): wrong.append("%s: more damage than shown" % t.name)
        dead = harm >= t.health
        if u is None or u.name != t.name:
            pit = kind == "charge"
            if not dead and not pit: wrong.append("%s is gone" % t.name)
            continue
        if dead and t.name == "bones" and u.health == 1: continue       # Another one was raised, and has its place in the list.
        if dead: wrong.append("%s should be dead" % t.name)
        if u.health != t.health - harm: wrong.append("%s has %d instead of %d" % (t.name, u.health, t.health - harm))
        d = STEP[t.dir & 7]; to = t.square + {"move": d, "leap": 2 * d, "kingmove": d, "drop": t.arg - t.square}.get(kind, 0)
        if kind == "charge":
            n = (u.square - t.square) // d if (u.square - t.square) % d == 0 else -1
            if not 0 <= n <= t.arg: wrong.append("the boar went somewhere else")
        elif kind in ("kingmove", "drop"):
            if u.square not in (t.square, to): wrong.append("the king went somewhere else")
        elif kind == "leap" and u.square == t.square:            # Also if the hero stood above a pit, with the feather.
            if hero != to and a.map[to] < PIT and to not in taken | {x.square for x in b.things.values()}: wrong.append("the toad did not leap")
        elif u.square != (t.square if hero == to or to in taken and u.square != to else to): wrong.append("%s at %02x went to %02x instead of %02x" % (t.name, t.square, u.square, to))
    return wrong


# --- The picture --------------------------------------------------------------

ART = {k: [(n, np.array([[c == "#" for c in r] for r in rows])) for n, rows in v] for k, v in art().items()}
SPRITES = dict(ART["sprite"]); TILES = dict(ART["tile"])


def outline(p):
    """What a sprite covers: one pixel more in all directions."""
    a = np.pad(p.astype(bool), 1); return np.any([np.roll(a, (y, x), (0, 1)) for y in (-1, 0, 1) for x in (-1, 0, 1)], 0)[1:17, 1:17]


COVERS = {n: outline(p) for n, p in SPRITES.items()}


def draw(im, name, x, y, bob=0):
    """A sprite, with a black outline of one pixel."""
    a = SPRITES[name].astype(bool); cover = COVERS[name]
    if bob: a, cover = (np.concatenate([p[:0], np.zeros((1, 16), bool), p[:12], p[13:]]) for p in (a, cover))
    part = im[y:y + 16, x:x + 16]; part[cover] = 0; part[a] = 1


def picture(g):
    """The floor as it should be on the screen while the game waits."""
    s = State(g); im = np.zeros((208, 256), np.uint8); m, graves = s.marks(); h = s.harm(); bob = g.b("bob")
    stripes = np.array([[(x + y) % 4 == 0 for x in range(16)] for y in range(16)])
    for q in range(208):
        x, y = (q & 15) * 16, q & 0xF0; part = im[y:y + 16, x:x + 16]; k = s.map[q]
        if k >= WALL: t = ("top%d" if s.map[q + 16] >= WALL else "wall%d") % (1 + s.region)
        else: t = ("floor", "fire" if s.fire[q] else "grass", "spikes", "open_stairs" if s.key else "closed", "portal", "pit")[k]
        if s.items[q] >= ITEM["merchant"]: t = "floor"
        part |= TILES[t]
        if s.items[q]: part |= ART["icon"][s.items[q] - 1][1]
        if h[q]: part |= stripes
        if q in graves: draw(im, "grave", x, y)
        for d in range(8):
            if m[q] >> d & 1: draw(im, "arrow%d" % d, x, y)
    for t in sorted(s.things.values(), key=lambda t: -t.slot) + [s.hero]:
        still = t.sleep or t.name == "totem" or t.name in ("barrel", "crate", "bomb") or t.name.startswith("king")
        name = {"hero": ("player", "hunter", "thief", "wizard")[g.b("hero_kind")], "king": "king0", "bomb": "bombs", "guard": "guard" if t.shield & GUARDED else "open"}.get(t.name, t.name)
        if t.name.startswith("king"): name = BOSSES[s.boss] + name[-1]
        draw(im, name, t.x, t.y, bob and not still)
    for q in range(208):
        x, y = (q & 15) * 16, q & 0xF0
        if h[q] > 1: draw(im, "damage%d" % (min(h[q], 5) - 2), x, y)
        t = s.occ.get(q)
        if not t or t.name.startswith("king"): continue
        if t.health > 1: draw(im, "health%d" % (min(t.health, 4) - 2), x, y)
        if t.shield & PRIEST: draw(im, "shielded", x, y)
        if t.sleep == 255: draw(im, "asleep", x, y)
        elif t.sleep: draw(im, "stunned", x, y)
        elif t.intent >= SHOWN: draw(im, "awake", x, y)
    return im


def check_picture(g):
    """Is the picture on the screen right?"""
    g.frames(8)
    while g.b("blink") & 15 != 8: g.frame()                 # Nothing moves then.
    want = picture(g)
    return bool((g.m.shadow()[:208] == want).all() and (g.m.vram == g.m.ram[0x4000:0x6000]).all() and (g.m.scr == g.m.vram).all())
