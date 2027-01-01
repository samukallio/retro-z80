"""What CRYPT should do, written again in Python: the damage that is planned, what the monsters
do with it, and the picture.  The tests compare the game with this, and the bot plays with it."""
from play import *
from gfx import art, value

INTENTS = "none move kingmove summon hit sweep sides leap shot charge cast blast rays ring rain".split()
SHOWN = INTENTS.index("hit")
FLIES = "bat", "ghost"
ROUND = [0] + STEP
RING = -17, -16, -15, -14, -1, 2, 15, 18, 31, 32, 33, 34


class State:
    """A copy of everything on the floor while the game waits."""
    def __init__(s, g):
        s.map = bytes(g.page("map")); s.items = bytes(g.page("items")); s.shown = bytes(g.page("harm"))
        s.things = {t.slot: t for t in g.things()}; s.hero = g.hero; s.spikes = g.b("spike_time"); s.charms = g.b("charms")
        s.weapon = ITEMS[g.b("weapon")]; s.most = g.b("hearts_most"); s.key = g.b("has_key"); s.stairs = g.b("stairs_square")
        s.tools = [(ITEMS[g.b("tools", i)], g.b("charges", i)) for i in range(3)]; s.over = g.over
        s.occ = {t.square: t for t in s.things.values()}; s.floor = g.b("floor"); s.gold = g.gold

    def harm(s, hero=None, without=(), happens=False):
        """Damage for every square.  When it happens, shots stop at the hero."""
        hero = s.hero.square if hero is None else hero; h = [0] * 256; boom = set()
        occ = {q: t for q, t in s.occ.items() if t.slot not in without}

        def add(q, n=1):
            q &= 255
            if s.map[q] < WALL: h[q] += n

        def blast(t):
            boom.add(t.slot)
            for d in ROUND: add(t.square + d, 2)

        def ray(q, d):
            q += d
            while s.map[q] < WALL: add(q); q += d

        if s.spikes == 3:
            for q in range(256):
                if s.map[q] == SPIKES and not (s.charms & 8 and q == hero): add(q)
        for t in occ.values():
            kind = INTENTS[t.intent]; q = t.square; d = STEP[t.dir & 7]
            if kind == "hit": add(q + d)
            if kind == "sweep":
                for side in 0, *((16, -16) if abs(d) == 1 else (1, -1)): add(q + d + side, 2)
            if kind == "sides": [add(q + e) for e in STEP[:4]]
            if kind == "leap": add(q + 2 * d)
            if kind in ("shot", "charge"):
                for i in range(t.arg):
                    q += d
                    if s.map[q] >= WALL: break
                    add(q)
                    if q in occ or happens and q == hero: break
            if kind == "cast": [add(t.arg + e) for e in [0] + STEP[4:]]
            if kind == "blast": blast(t)
            if kind == "rays": [ray(q, e) for e in STEP[t.dir:t.dir + 4]]
            if kind == "ring": [add(q + e) for e in RING]
            if kind == "rain":
                for p in range(208):
                    if p in occ and occ[p].name.startswith("king"): continue
                    if bin(p & t.arg).count("1") % 2 == 0: add(p)
        while True:
            new = [t for t in occ.values() if t.name in ("barrel", "bomb", "fuse") and h[t.square] and t.slot not in boom]
            if not new: return h
            for t in new: blast(t)

    def marks(s):
        """Arrows, and squares where something rises."""
        m, graves = [0] * 256, set()
        for t in s.things.values():
            kind = INTENTS[t.intent]; d = STEP[t.dir & 7]
            if kind in ("move", "leap"): m[t.square + d * (1 + (kind == "leap"))] |= 1 << t.dir
            if kind == "kingmove":
                for e in {0: (-1, 15), 1: (2, 18), 2: (-16, -15), 3: (32, 33)}[t.dir]: m[t.square + e] |= 1 << t.dir
            if kind == "summon": graves.add(t.arg)
        return m, graves


def check_turn(a, b):
    """Compare what was shown in state a with state b, after a turn in which the hero only walked or
    waited.  Returns a list of everything that is wrong."""
    wrong = []; hero = b.hero.square
    full = a.harm(hero, happens=True); loud = any(t.name in ("barrel", "bomb", "fuse") for t in a.things.values())
    lost = a.hero.health - b.hero.health; said = a.shown[hero]
    if a.charms & 8 and a.map[hero] == SPIKES and a.spikes == 3 and hero != a.hero.square: said -= 1      # Shown because monsters are hurt there, but not the hero.
    if a.charms & 16 and b.hero.health and lost != min(full[hero], a.hero.health) and len(b.things) < len(a.things): lost += 1     # The fang
    if a.items[hero] != ITEM["potion"]:
        if lost > said or (lost != min(said, a.hero.health) and not loud) or lost != min(full[hero], a.hero.health): wrong.append("hero lost %d, shown %d" % (lost, said))
    if b.over: return wrong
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
        d = STEP[t.dir & 7]; to = t.square + {"move": d, "leap": 2 * d, "kingmove": d}.get(kind, 0)
        if kind == "charge":
            n = (u.square - t.square) // d if (u.square - t.square) % d == 0 else -1
            if not 0 <= n <= t.arg: wrong.append("the boar went somewhere else")
        elif kind == "kingmove":
            if u.square not in (t.square, to): wrong.append("the king went somewhere else")
        elif kind == "leap" and u.square == t.square:
            if hero != to and to not in taken | {x.square for x in b.things.values()}: wrong.append("the toad did not leap")
        elif u.square != (t.square if hero == to or to in taken and u.square != to else to): wrong.append("%s at %02x went to %02x instead of %02x" % (t.name, t.square, u.square, to))
    return wrong


# --- The picture --------------------------------------------------------------

ART = {k: [(n, np.array([[c == "#" for c in r] for r in rows])) for n, rows in v] for k, v in art().items()}
SPRITES = dict(ART["sprite"]); TILES = dict(ART["tile"])


def outlines():
    """What every sprite covers: one pixel more in all directions.  The game does this for all of them in one
    go, so the last row of the sprite before also counts as a neighbour."""
    a = np.pad(np.concatenate([p for n, p in ART["sprite"]]).astype(bool), 1); cover = np.zeros_like(a)
    for dy in -1, 0, 1:
        for dx in -1, 0, 1: cover |= np.roll(a, (dy, dx), (0, 1))
    return {n: cover[1 + 16 * i:17 + 16 * i, 1:17] for i, (n, p) in enumerate(ART["sprite"])}


COVERS = outlines()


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
        if k >= WALL: t = "top" if s.map[q + 16] >= WALL else "wall%d" % (1 + (s.floor >> 2 & 1))
        else: t = ("floor", "spikes", "open_stairs" if s.key else "closed", "pit")[k]
        part |= TILES[t]
        if s.items[q]: part |= ART["icon"][s.items[q] - 1][1]
        if h[q]: part |= stripes
        if q in graves: draw(im, "grave", x, y)
        for d in range(8):
            if m[q] >> d & 1: draw(im, "arrow%d" % d, x, y)
    for t in sorted(s.things.values(), key=lambda t: -t.slot) + [s.hero]:
        still = t.sleep or t.name == "totem" or t.name in ("barrel", "bomb") or t.name.startswith("king")
        name = {"hero": "player", "king": "king0", "bomb": "bombs", "guard": "guard" if t.shield else "open"}.get(t.name, t.name)
        draw(im, name, t.x, t.y, bob and not still)
    for q in range(208):
        x, y = (q & 15) * 16, q & 0xF0
        if h[q] > 1: draw(im, "damage%d" % (min(h[q], 5) - 2), x, y)
        t = s.occ.get(q)
        if not t or t.name.startswith("king"): continue
        if t.health > 1: draw(im, "health%d" % (min(t.health, 4) - 2), x, y)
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
