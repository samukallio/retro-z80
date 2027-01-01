"""A bot that plays GALLEY: with both cooks at the same time, or with one controller, which has to change between them.

  python tools/bot.py [kitchen] [players] [seed] [png]

It only uses the buttons, but it reads the state of the game from the memory.  It is a good player, not a perfect one:
it plans one errand per cook at a time.  The scores for the stars were chosen with it, see tools/goals.py.
"""
import collections, random, sys
from play import *

I = ITEM; K = KIND
STEP = -1, 1, -16, 16
BUTTON = LEFT, RIGHT, UP, DOWN
WAIT = None                                 # Nothing to press: he works, or waits.
COMPONENTS = {"d_fillet": "fillet", "d_carrot": "carrots", "d_onion": "onions", "d_salad": "carrots onions", "d_fried": "fried", "d_fried_carrot": "fried carrots",
              "d_bread": "bread", "d_sandwich": "bread fried", "d_steak": "grilled", "d_steak_onion": "grilled onions"}
COMPONENTS = {I[d]: [I[c] for c in t.split()] for d, t in COMPONENTS.items()}
ON_PLATE = {I["plate"]: [], **COMPONENTS}
SOUPS = {I["soup_carrot"]: [I["carrots"]] * 2, I["soup_onion"]: [I["onions"]] * 2, I["soup_fish"]: [I["fillet"], I["onions"]]}
# What a thing is made of, and where.
MADE = {I["fillet"]: (I["fish"], K["board"]), I["carrots"]: (I["carrot"], K["board"]), I["onions"]: (I["onion"], K["board"]), I["steak"]: (I["tuna"], K["table"]),
        I["fried"]: (I["fillet"], K["pan"]), I["grilled"]: (I["steak"], K["pan"]), I["bread"]: (I["dough"], K["oven"])}
POT = {32: [I["carrots"]], 33: [I["onions"]], 34: [I["fillet"]]}
SURFACES = K["smooth"], K["rail"]
PLATE, BURNT, DIRTY = I["plate"], I["burnt"], I["dirty"]


class Bot:
    def __init__(s, g, players, seed=1, slow=0):
        s.g = g; s.players = players; s.r = random.Random(seed); s.slow = slow
        s.kind = g.page("KIND").copy().astype(int); s.jobs = [None, None]; s.what = ["", ""]; s.goal = [None, None]; s.late = [[], []]
        # Rooms
        s.room = {}
        for c in range(192):
            if s.kind[c] == 0 and c not in s.room:
                n = len(set(s.room.values())); todo = [c]
                while todo:
                    c2 = todo.pop()
                    if s.kind[c2] == 0 and c2 not in s.room: s.room[c2] = n; todo += [c2 + d for d in STEP]
        s.rooms = len(set(s.room.values()))
        # Rooms from which a cell can be reached.
        s.near = {c: {s.room[c - d] for d in STEP if s.room.get(c - d) is not None} for c in range(192)}
        # Rows of smooth counters, where things come from one room to another.
        s.slides = {}
        for c in range(192):
            if s.kind[c] == K["smooth"]:
                for d in 1, 16:
                    run = [c]
                    for e in d, -d:
                        x = c + e
                        while s.kind[x] == K["smooth"]: run.append(x); x += e
                    if len(run) > 1 and len(set().union(*(s.near[x] for x in run))) > len(s.near[c]): s.slides[c] = run
        s.where = lambda k: [int(c) for c in range(192) if s.kind[c] == k]
        s.stats = collections.Counter()

    # --- What is there

    def look(s):
        g = s.g; s.item = g.page("ITEM").astype(int); s.prog = g.page("PROG").astype(int); s.aux = g.page("AUX").astype(int)
        s.cooks = [g.cook(0), g.cook(1)]; s.fly = [int(m[1]) for m in g.movers() if m[0]]
        s.cell = [((c["py"] - 48) & 0xF0) | (c["px"] - 8) >> 4 for c in s.cooks]

    def free(s, c, who=None):
        """Nothing is there, and nobody else is on the way with something."""
        return s.item[c] == 0 and not any(s.goal[i] == c for i in (0, 1) if i != who)

    def way(s, who, cell):
        """The way to a place beside the cell: a list of cells, and the direction at the end."""
        start = s.cell[who]; ends = {cell - d: i for i, d in enumerate(STEP) if s.room.get(cell - d) is not None and s.room.get(cell - d) == s.room.get(start)}
        before = {start: None}; todo = collections.deque([start])
        while todo:
            c = todo.popleft()
            if c in ends:
                path = []; e = c
                while c is not None: path.append(c); c = before[c]
                return path[::-1], ends[e]
            for d in STEP:
                if c + d not in before and s.kind[c + d] == 0: before[c + d] = c; todo.append(c + d)
        return None

    def distance(s, who, cell): w = s.way(who, cell); return len(w[0]) if w else 99

    # --- Errands: they give the buttons for every frame

    def go(s, who, cell):
        w = s.way(who, cell)
        if not w: return
        path, d = w
        for n, c in enumerate(path):
            x, y = 16 + (c & 15) * 16, 56 + (c >> 4) * 16; t = 0
            while True:
                k = s.cooks[who]; dx, dy = x - k["px"], y - k["py"]; near = 3 if n < len(path) - 1 else 2
                if abs(dx) <= near and abs(dy) <= near: break
                t += 1
                if t > 90: return
                yield (LEFT if dx < -1 else RIGHT if dx > 1 else 0) | (UP if dy < -1 else DOWN if dy > 1 else 0) if abs(dx) > near or abs(dy) > near else 0
        t = 0
        while s.cooks[who]["front"] != cell or s.cooks[who]["dir"] != d:
            yield BUTTON[d]; t += 1
            if t > 20: return
        for _ in range(s.slow): yield 0
        return

    def tap(s): yield A; yield 0; yield 0

    def carry(s, who, src, dst, then=None):
        """Take what is in the cell src, unless he has something already, and put it into dst."""
        if src is not None:
            yield from s.go(who, src)
            if s.cooks[who]["front"] == src: yield from s.tap()
        if not s.cooks[who]["held"]: return
        if dst is None: return
        yield from s.go(who, dst)
        if s.cooks[who]["front"] == dst: yield from s.tap()
        if then: yield from then

    def soup(s, who, pot, plate):
        if s.cooks[who]["held"] != PLATE: yield from s.carry(who, plate, None)
        yield from s.go(who, pot); yield from s.tap()

    def stay(s, who, cell, until, limit=700):
        yield from s.go(who, cell); t = 0
        while not until() and t < limit: yield WAIT; t += 1

    def throw(s, who, src, place):
        if src is not None:
            yield from s.go(who, src); yield from s.tap()
        if not s.cooks[who]["held"]: return
        c, d = place; x, y = 16 + (c & 15) * 16, 56 + (c >> 4) * 16
        path = s.way(who, c + STEP[d]) if s.kind[c + STEP[d]] else None
        # Go to the cell next to the edge, and look over it.
        yield from s.go_to(who, c)
        yield BUTTON[d]; yield A | BUTTON[d]
        for _ in range(13): yield A
        yield 0; yield 0

    def go_to(s, who, cell):
        for d in STEP:
            if s.room.get(cell + d) is not None: yield from s.go(who, cell + d) if s.cell[who] != cell else iter(()); break
        x, y = 16 + (cell & 15) * 16, 56 + (cell >> 4) * 16
        for _ in range(60):
            k = s.cooks[who]; dx, dy = x - k["px"], y - k["py"]
            if abs(dx) <= 2 and abs(dy) <= 2: return
            yield (LEFT if dx < -1 else RIGHT if dx > 1 else 0) | (UP if dy < -1 else DOWN if dy > 1 else 0)

    # --- From room to room

    def lands(s, c, d, item):
        """The same as find_target in waves.asm, for things on floors and counters."""
        ok = lambda x: s.kind[x] in (0, *SURFACES) and s.item[x] == 0 and not (s.kind[x] == 0 and item >= DIRTY)
        x, n = c, 0
        while True:
            x += STEP[d]; n += 1
            if s.kind[x] == K["wall"]: break
            if n >= 4 and ok(x): return x
        while n > 1:
            x -= STEP[d]; n -= 1
            if n < 4 and ok(x): return x
        return None

    def bridge(s, who, room, target, item):
        """How to bring a thing closer to the room target: ("put", cell) or ("throw", (cell, direction))."""
        # The way through the rooms
        links = {}
        for c in range(192):
            if s.kind[c] in SURFACES and len(s.near[c]) > 1 and s.free(c, who):
                for a in s.near[c]:
                    for b in s.near[c] - {a}: links.setdefault((a, b), []).append((0, c))
            if c in s.slides and s.free(c, who):
                for a in s.near[c]:
                    for x in s.slides[c]:
                        for b in s.near[x] - s.near[c]: links.setdefault((a, b), []).append((1, c))
        best = None
        for (a, b), ways in links.items():
            if a == room and b == target:
                # Not a smooth counter, if there is another one, and not too far away.
                best = min(ways, key=lambda w: (w[0], s.distance(who, w[1]) + 3 * (s.kind[w[1]] == K["smooth"])))
        if best: return "put", best[1]
        if item < DIRTY:
            throws = []
            for c, r in s.room.items():
                if r != room: continue
                for d in range(4):
                    if s.kind[c + STEP[d]] != K["gap"]: continue
                    x = s.lands(c, d, item)
                    if x is not None and s.near[x] == {target}: throws.append((abs((c >> 4) - (s.cell[who] >> 4)) + abs((c & 15) - (s.cell[who] & 15)), c, d))
            if throws: _, c, d = min(throws); return "throw", (c, d)
        return None

    # --- Plans

    def move(s, src, item, dst, then=None, name=""):
        """Errands that bring the item from the cell src to dst, for whoever can do it: (cook, generator, goal, name)."""
        for who in sorted((0, 1), key=lambda i: s.distance(i, src)):
            if not s.idle[who] or s.cooks[who]["held"]: continue
            room = s.room.get(s.cell[who])
            if room not in s.near[src] and room != s.room.get(src): continue
            if room in s.near[dst]: return who, s.carry(who, src, dst, then(who) if then else None), dst, name
            # It is on its way already.
            if s.kind[src] in SURFACES and (s.near[src] & s.near[dst] or src in s.slides and any(s.near[x] & s.near[dst] for x in s.slides[src])): continue
            for target in s.near[dst]:
                b = s.bridge(who, room, target, item)
                if b and b[0] == "put": return who, s.carry(who, src, b[1]), b[1], name + " over"
                if b: return who, s.throw(who, src, b[1]), None, name + " throw"
        return None

    def finish_held(s, who):
        """He has something in his hands and no errand: put it where it is useful, or anywhere."""
        h = s.cooks[who]["held"]; room = s.room.get(s.cell[who])
        spots = lambda ks: sorted((c for k in ks for c in s.where(k) if room in s.near[c] and s.free(c, who)), key=lambda c: s.distance(who, c))
        if h in s.ordered:
            hatch = [c for c in s.where(K["hatch"])]
            mine = [c for c in hatch if room in s.near[c]]
            if mine: return who, s.carry(who, None, min(mine, key=lambda c: s.distance(who, c))), None, "serve"
            for c in hatch:
                for t in s.near[c]:
                    b = s.bridge(who, room, t, h)
                    if b and b[0] == "put": return who, s.carry(who, None, b[1]), b[1], "serve over"
        if h == DIRTY:
            c = [c for c in s.where(K["sink"])]
            if room in s.near[c[0]]: return who, s.carry(who, None, c[0]), None, "to sink"
            b = s.bridge(who, room, min(s.near[c[0]]), h)
            if b: return who, s.carry(who, None, b[1]), b[1], "dirty over"
        if h == BURNT or len(spots(SURFACES)) < 3 and h != PLATE:
            bins = [c for c in s.where(K["bin"]) if room in s.near[c]]
            if bins: return who, s.carry(who, None, bins[0]), None, "bin"
            if h == BURNT:
                b = s.bridge(who, room, min(s.near[s.where(K["bin"])[0]]), h)
                if b and b[0] == "throw": return who, s.throw(who, None, b[1]), None, "burnt throw"
                if b: return who, s.carry(who, None, b[1]), b[1], "burnt over"
        c = spots([K["rail"]]) or spots(SURFACES)
        if c: return who, s.carry(who, None, c[0]), c[0], "put away"
        return who, s.throw(who, None, (s.cell[who], s.r.randrange(4))), None, "drop"

    def lying(s, item):
        """Cells where this item can be taken."""
        return [int(c) for c in np.nonzero(s.item[:192] == item)[0] if s.kind[c] not in (K["crate"], K["pot"]) and c not in s.used and
                not (s.kind[c] in (K["pan"], K["oven"]) and item < I["fried"])]

    def table_plan(s):
        for t in s.where(K["table"]):
            if s.item[t] == I["tuna"] and t not in s.used:
                done = lambda t=t: s.item[t] != I["tuna"]
                out = []
                for who in 0, 1:
                    if s.idle[who] and not s.cooks[who]["held"] and s.room.get(s.cell[who]) in s.near[t]: out.append((who, s.stay(who, t, done), None, "saw"))
                return out
        return []

    def need(s, item, out, depth=0, pan=None):
        """Errands for getting this component.  Returns the cell where it is ready."""
        ready = s.lying(item)
        if ready: c = min(ready, key=lambda c: min(s.distance(0, c), s.distance(1, c))); s.used.add(c); return c
        if item in s.coming: s.coming.remove(item); return None
        if item not in MADE: return None
        raw, station = MADE[item]; places = s.where(station)
        # Is it being made?
        for c in places:
            if s.item[c] == raw and c not in s.used:
                s.used.add(c)
                if station == K["board"]:
                    for who in sorted((0, 1), key=lambda i: s.distance(i, c)):
                        if s.idle[who] and not s.cooks[who]["held"] and s.distance(who, c) < 99: out.append((who, s.stay(who, c, lambda c=c, raw=raw: s.item[c] != raw), None, "cut")); break
                if station == K["table"]: s.used.discard(c); out += s.table_plan(); s.used.add(c)
                if station == K["oven"]:
                    for who in sorted((0, 1), key=lambda i: min(s.distance(i, w) for w in s.where(K["bellows"]))):
                        w = min(s.where(K["bellows"]), key=lambda w: s.distance(who, w))
                        if s.idle[who] and not s.cooks[who]["held"] and s.distance(who, w) < 99 and not any(x == "pump" for x in s.what): out.append((who, s.stay(who, w, lambda c=c, raw=raw: s.item[c] != raw), None, "pump")); break
                return None
        # Bring what it is made of.
        if raw in MADE: src = s.need(raw, out, depth + 1)
        else:
            if raw in s.coming: s.coming.remove(raw); return None
            src = next(iter(s.lying(raw)), None)
            if src is None: src = min((c for c in s.where(K["crate"]) if s.item[c] == raw), key=lambda c: min(s.distance(0, c), s.distance(1, c)), default=None)
            else: s.used.add(src)
        if src is None: return None
        open_ = [c for c in places if s.free(c) and c not in s.used]
        if not open_: return None
        dst = min(open_, key=lambda c: (not (s.near[c] & s.near[src]), min(s.distance(0, c) + 0 * c, s.distance(1, c)), c)); s.used.add(dst)
        then = None
        if station == K["board"]: then = lambda who, dst=dst, raw=raw: s.stay(who, dst, lambda: s.item[dst] != raw)
        e = s.move(src, raw, dst, then, "%s to %s" % (ITEMS[raw - 1], TILES[station]))
        if e: out.append(e)
        return None

    def plan(s):
        """All errands that are useful now, the most important ones first."""
        g = s.g; out = []; s.used = set()
        orders = sorted((o for o in g.orders() if o[0]), key=lambda o: o[1]); s.ordered = {o[0] for o in orders}
        s.coming = s.fly + [c["held"] for c in s.cooks if c["held"]]
        for who in 0, 1:
            if s.idle[who] and s.cooks[who]["held"]: out.append(s.finish_held(who))
        # Rescue what would burn, and clean up.
        for c in s.where(K["pan"]):
            if s.item[c] == BURNT or s.item[c] >= I["fried"] and s.prog[c] > 30:
                bins = s.where(K["bin"])
                rooms = s.near[c]; spot = [x for x in s.where(K["rail"]) + s.where(K["smooth"]) if s.near[x] & rooms and s.free(x)]
                dst = bins[0] if s.item[c] == BURNT else min(spot, key=lambda x: abs((x & 15) - (c & 15)) + abs((x >> 4) - (c >> 4)), default=None)
                if dst is not None:
                    e = s.move(c, s.item[c], dst, None, "rescue")
                    if e: out.append(e)
        for c in s.where(K["pot"]):
            if s.item[c] == 41:
                e = s.move(c, BURNT, s.where(K["bin"])[0], None, "burnt soup")
                if e: out.append(e)
        for c in s.lying(BURNT):
            if s.kind[c] in (0, *SURFACES):
                e = s.move(c, BURNT, s.where(K["bin"])[0], None, "burnt")
                if e: out.append(e)
        if g.b("plates"):
            for c in s.where(K["return"]):
                if s.aux[c]:
                    e = s.move(c, DIRTY, s.where(K["sink"])[0], None, "dirty")
                    if e: out.append(e)
            for c in s.lying(DIRTY):
                e = s.move(c, DIRTY, s.where(K["sink"])[0], None, "dirty")
                if e: out.append(e)
            for c in s.where(K["sink"]):
                if s.aux[c] and not any(x == "wash" for x in s.what):
                    for who in 0, 1:
                        if s.idle[who] and not s.cooks[who]["held"] and s.distance(who, c) < 99: out.append((who, s.stay(who, c, lambda c=c: s.g.page("AUX")[c] == 0), None, "wash")); break
        hatches = s.where(K["hatch"]); racks = s.where(K["rack"]); hatch_rooms = set().union(*(s.near[h] for h in hatches))
        pots = {c: int(s.item[c]) for c in s.where(K["pot"])}
        for dish, bar, _ in orders[:3]:
            done = s.lying(dish)
            if done:
                s.used.add(done[0]); dst = min(hatches, key=lambda h: (not s.near[h] & s.near[done[0]], abs((h & 15) - (done[0] & 15)) + abs((h >> 4) - (done[0] >> 4))))
                e = s.move(done[0], dish, dst, None, "serve")
                if e: out.insert(0, e)
                continue
            if dish in s.coming: s.coming.remove(dish); continue
            if dish in SOUPS:
                n = dish - I["soup_carrot"]
                full = [c for c, v in pots.items() if v == 38 + n]
                if full:
                    c = full[0]; del pots[c]
                    if PLATE in s.coming: continue
                    plate = s.lying(PLATE) + [r for r in racks if not g.b("plates") or s.aux[r]]
                    for who in 0, 1:
                        mine = [p for p in plate if s.distance(who, p) < 99]
                        if s.idle[who] and not s.cooks[who]["held"] and s.distance(who, c) < 99 and mine: out.append((who, s.soup(who, c, mine[0]), None, "soup")); break
                    continue
                cooking = [c for c, v in pots.items() if v == 35 + n]
                if cooking: del pots[cooking[0]]; continue
                want = list(SOUPS[dish]); half = [c for c, v in pots.items() if v in POT and POT[v][0] in want]
                if half: c = half[0]; want.remove(POT[pots[c]][0])
                else:
                    empty = [c for c, v in pots.items() if v == 0]
                    if not empty: continue
                    c = empty[0]
                del pots[c]
                for w in want:
                    src = s.need(w, out)
                    if src is not None:
                        e = s.move(src, w, c, None, "%s to pot" % ITEMS[w - 1])
                        if e: out.append(e)
                continue
            # A plate for it
            want = COMPONENTS[dish]; plate = None
            for p in sorted((c for c in range(192) if int(s.item[c]) in ON_PLATE and c not in s.used and s.kind[c] in (0, *SURFACES)), key=lambda c: -len(ON_PLATE[int(s.item[c])])):
                if all(x in want for x in ON_PLATE[int(s.item[p])]): plate = p; break
            have = []
            if plate is not None: s.used.add(plate); have = ON_PLATE[int(s.item[plate])]
            elif PLATE in s.coming: s.coming.remove(PLATE)
            else:
                spots = [c for c in s.where(K["rail"]) if s.free(c) and s.near[c] & hatch_rooms and c not in s.used]
                rs = [r for r in racks if not g.b("plates") or s.aux[r]]
                if spots and rs:
                    r = rs[0]; dst = min(spots, key=lambda c: (len(s.near[c]) < 2 < s.rooms + 1, min(abs((h & 15) - (c & 15)) + abs((h >> 4) - (c >> 4)) for h in hatches)))
                    s.used.add(dst); e = s.move(r, PLATE, dst, None, "plate")
                    if e: out.append(e)
            for w in want:
                if w in have: continue
                src = s.need(w, out)
                if src is not None and plate is not None:
                    e = s.move(src, w, plate, None, "%s to plate" % ITEMS[w - 1])
                    if e: out.append(e)
        return out

    # --- Every frame

    def step(s):
        """Buttons for both controllers."""
        s.look(); g = s.g
        s.idle = [j is None for j in s.jobs]
        if any(s.idle) and g.m.frames % 4 == 0:
            for who, job, goal, name in s.plan():
                if s.jobs[who] is None: s.jobs[who] = job; s.goal[who] = goal; s.what[who] = name; s.stats[name] += 1
        press = [WAIT, WAIT]
        if s.players == 2:
            for i in 0, 1: press[i] = s.next(i)
            return press[0] or 0, press[1] or 0
        # With one controller: only the active cook can do something.
        a = g.b("active")
        if s.jobs[a] is not None: press[a] = s.next(a)
        # The other one goes on as long as he needs no button.
        o = 1 - a
        if s.jobs[o] is not None and not s.late[o]:
            p = s.next(o)
            if p is not None: s.late[o].append(p)
        if press[a] is None and s.late[o] and g.m.frames % 2: return B, 0
        return press[a] or 0, 0

    def next(s, i):
        if s.late[i]: return s.late[i].pop()
        if s.jobs[i] is None: return WAIT
        try: return next(s.jobs[i])
        except StopIteration: s.jobs[i] = None; s.goal[i] = None; s.what[i] = ""; return WAIT


def play(kitchen, players, seed=1, rom=False, shots=0, slow=0, frames=99999, check=10):
    g = Game(seed, rom); g.start(kitchen, players); g.check_every = check
    b = Bot(g, players, seed, slow); pics = []
    while g.m.b("minutes") or g.m.b("seconds") or g.m.b("frames") > 1:
        p = b.step(); g.run(1, *p)
        if shots and len(g.log) % shots == 0: pics.append(g.m.image())
        if len(g.log) >= frames: break
    g.playing = False
    return g, b, pics


if __name__ == "__main__":
    a = [int(x) for x in sys.argv[1:] if x.isdigit()] + [0, 2, 1][len([x for x in sys.argv[1:] if x.isdigit()]):]
    g, b, pics = play(*a, shots=250)
    print("kitchen %d, %d players, seed %d: score %d, served %d, missed %d; %s" % (a[0] + 1, a[1], a[2], g.w("score"), g.b("served"), g.b("missed"), g.errors())); print(dict(b.stats), g.wrong[:3])
    save_png(pics[:24], os.path.join(root, "build", "bot.png"), 1, 6)
