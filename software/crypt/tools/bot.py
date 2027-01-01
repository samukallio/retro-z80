"""Play whole runs, to see how difficult CRYPT is.

  python tools/bot.py [runs] [first seed] [floor to start from]

The bot only uses what the player can see.  It looks one turn ahead: it knows what every possible
action does now, but not what the monsters will do after that.  It takes items, but of the tools it
only uses the knives, the frost and the leap.
"""
import collections, random
from model import *

LIKES = "heart axe boots spear shield fang rapier hammer thorns frost leap cloak feather pouch purse flame knives".split()
PRICE = {"price%d" % p: p for p in (15, 25, 40, 60)}
FLOORS = 12


def steps(s, goal, blocked=()):
    """Steps from every square to the goal."""
    limit = PIT + s.has("feather"); d = {goal: 0}; todo = collections.deque([goal])
    while todo:
        q = todo.popleft()
        for e in STEP[:4]:
            p = q + e
            if p not in d and s.map[p] < limit and s.map[p] != PORTAL and p not in blocked: d[p] = d[q] + 1; todo.append(p)
    return d


def goal(s):
    """Where to go next."""
    at = [q for q in range(208) if s.items[q]]; here = steps(s, s.hero.square); near = lambda l: min(l, key=lambda q: here.get(q, 999))
    if s.shop:
        w = wanted(s); return min(w, key=w.get) if w else s.stairs
    wish = [q for q in at if ITEMS[s.items[q]] in LIKES and better(s, ITEMS[s.items[q]])]
    if wish: return min(wish, key=lambda q: LIKES.index(ITEMS[s.items[q]]))
    if s.hero.health < s.most:
        p = [q for q in at if s.items[q] == ITEM["potion"] and q in here]
        if p: return near(p)
    p = [q for q in at if s.items[q] == ITEM["coin"] and here.get(q, 99) < 8]
    if p: return near(p)
    k = next((t for t in s.things.values() if t.name == "king"), None)
    if k: return near([k.square + e for e in (-1, 2, 15, 18, -16, -15, 32, 33) if s.map[k.square + e] < PIT] or [s.hero.square])
    return s.stairs if s.key else near([q for q in at if s.items[q] == ITEM["key"]] or [s.stairs])


def better(s, name):
    """Is this worth taking?"""
    w = [x for x in LIKES if x in ("axe", "spear", "rapier", "hammer")]
    return name not in w or s.weapon not in w or w.index(name) < w.index(s.weapon)


def wanted(s):
    """What the bot buys from the merchant: {square: how late}."""
    out = {}
    for q in range(208):
        n = ITEMS[s.items[q]]; p = PRICE.get(ITEMS[s.items[q - 16]], 99) if q > 15 else 99
        if p > s.gold: continue
        if n in LIKES and better(s, n): out[q] = LIKES.index(n)
        if n == "potion" and s.hero.health < s.most: out[q] = 2.5
    return out


def monster(t): return t.name not in ("barrel", "crate", "bomb")


def choose(s, r, last, turns=0):
    """Returns (button, aim).  After many turns on the same floor, damage matters less."""
    fear = max(3, 12 - max(0, turns - 120) / 10)
    here = s.hero.square; to = steps(s, goal(s)); limit = PIT + s.has("feather"); best = []
    awake = [t for t in s.things.values() if monster(t) and not t.sleep]
    away = lambda q, t: abs((q & 15) - (t.square & 15)) + abs((q >> 4) - (t.square >> 4))

    def rate(q, button, aim=0, hits=(), cost=0):
        """q = where the hero is then.  hits = {thing: damage}."""
        gone = [t.slot for t, n in dict(hits).items() if n >= t.health and not t.shield]
        king = lambda t: t.name[:4] == "king"
        useful = sum(0 if t.shield else n for t, n in dict(hits).items() if monster(t))
        harm = s.harm(q, gone, True)[q]
        if aim == 0 and not button & 15 and s.has("shield"): harm -= harm > 0
        v = -fear * harm - (100 if harm >= s.hero.health else 0) + 5 * len(gone) + 4 * useful - cost - .8 * to.get(q, 60)
        v -= 2 * sum(1 for t in awake if t.slot not in gone and away(q, t) == 1 and t.health > 1)
        v -= .6 * last[-24:].count(q) + r.random() * .5
        best.append((v, button, aim))

    rate(here, B, cost=1)
    for i, e in enumerate(STEP[:4]):
        q = here + e; t = s.occ.get(q)
        if t and monster(t):
            # A strike
            hits = {t: 1}
            if s.weapon == "axe": hits = {s.occ[here + d]: 1 for d in STEP if here + d in s.occ}
            if s.weapon == "spear" and q + e in s.occ: hits[s.occ[q + e]] = 1
            hurt = [x for x in hits if x.name in ("fuse", "barrel", "bomb")]
            rate(here, 1 << i, hits=hits, cost=25 * bool(hurt))
        elif t: rate(q, 1 << i, cost=1)
        elif s.map[q] < limit:
            far = s.occ.get(q + e)
            if far and monster(far) and s.weapon == "spear": rate(here, 1 << i, hits={far: 1}, cost=10 * (far.name == "fuse"))
            elif far and monster(far) and s.weapon == "rapier": rate(q, 1 << i, hits={far: 2}, cost=25 * (far.name == "fuse"))
            else: rate(q, 1 << i)
        name, left = s.tools[s.chosen]
        if not left: continue
        if name == "leap" and s.map[q] < WALL and s.map[q + e] < limit and q + e not in s.occ: rate(q + e, 1 << i, 1, cost=3)
        line = []; p = q
        while s.map[p] < WALL:
            if p in s.occ: line.append(s.occ[p])
            p += e
        if name == "knives" and line and monster(line[0]):
            t = line[0]; rate(here, 1 << i, 1, {t: 1}, cost=2 + 20 * (t.name == "fuse" and away(here, t) < 2))
        if name == "frost" and line and not line[0].sleep and monster(line[0]):
            n = [t.slot for t in line]; harm = s.harm(here, n, True)[here]
            best.append((-fear * harm - 3 - .8 * to.get(here, 60), 1 << i, 1))
    return max(best)[1:]


def play(seed, floor=1, most=1400, check=None, picture=0, log=None):
    """One run.  Returns a dictionary."""
    g = Game(1 + seed % 50); r = random.Random(seed); g.start(seed * 77 + 1, floor, seed % 4); last = []; turns = collections.Counter()
    lost = collections.Counter(); wrong = []; n = 0
    while not g.over and n < most:
        s = State(g); q = s.hero.square
        # Use a tool that the bot understands.
        s.chosen = g.b("tool_chosen"); good = [i for i, (t, c) in enumerate(s.tools) if t in ("knives", "leap", "frost") and c]
        if good and s.chosen not in good: g.press(SELECT, 3); s.chosen = g.b("tool_chosen")
        if q in wanted(s) if s.shop else ITEMS[s.items[q]] in LIKES and better(s, ITEMS[s.items[q]]): g.press(A, 3); g.settle(); s = State(g); s.chosen = g.b("tool_chosen")
        button, aim = choose(s, r, last, turns[s.floor]); last.append(q); n += 1; turns[s.floor] += 1
        walk = button == B or (not aim and q + STEP[[1, 2, 4, 8].index(button)] not in s.occ)
        g.act(button, aim); t = State(g)
        lost[s.floor] += max(0, s.hero.health - t.hero.health)
        if check and walk and not s.shop and (t.floor, t.shop) == (s.floor, 0) and not (s.weapon in ("spear", "rapier") and button != B) and (button == B or t.hero.square != q):
            thorns = s.has("thorns") or button == B and s.has("shield")
            wrong += [] if thorns else ["floor %d turn %d: %s" % (s.floor, n, w) for w in check_turn(s, t)]
        if picture and n % picture == 0 and not g.over and not check_picture(g): wrong.append("floor %d turn %d: picture" % (t.floor, n))
    return dict(seed=seed, floor=g.b("floor"), won=g.over == 2, over=g.over, turns=n, gold=g.gold, by_floor=dict(turns), lost=dict(lost),
                wrong=wrong, errors=g.errors(), worst=g.worst, frames=g.m.frames, weapon=ITEMS[g.b("weapon")], hero=HEROES[seed % 4])


def main():
    a = [int(v) for v in sys.argv[1:] if v.isdigit()] + [0, 0, 0]; runs, first, floor = a[0] or 24, a[1] or 1, a[2] or 1
    lib()
    from multiprocessing import Pool
    with Pool(2) as pool: res = pool.starmap(play, [(i, floor) for i in range(first, first + runs)])
    ends = collections.Counter(x["floor"] if not x["won"] else "won" for x in res)
    print("runs %d, won %d%%, turns %d on average.  Died on floor: %s" % (runs, 100 * ends["won"] / runs, sum(x["turns"] for x in res) / runs,
          "  ".join("%s: %d" % (f, ends[f]) for f in range(1, FLOORS + 1) if ends[f])))
    for h in HEROES: l = [x for x in res if x["hero"] == h]; print("%-7s won %3d of %3d, gold %.0f" % (h, sum(x["won"] for x in l), len(l), sum(x["gold"] for x in l) / max(1, len(l))))
    for f in range(floor, FLOORS + 1):
        t = [x["by_floor"][f] for x in res if f in x["by_floor"]]; l = [x["lost"].get(f, 0) for x in res if f in x["by_floor"]]
        if t: print("floor %d: %3d runs, %3d turns, %.1f hearts lost" % (f, len(t), sum(t) / len(t), sum(l) / len(l)))
    stuck = [x["seed"] for x in res if not x["over"]]
    if stuck: print("not finished:", stuck)


if __name__ == "__main__": main()
