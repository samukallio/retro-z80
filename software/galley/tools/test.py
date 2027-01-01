"""Automated tests for GALLEY, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py menus            Title, help, chart, records, result and ending
  python tools/test.py random [seeds]   Random buttons in every kitchen, with one and with two players
  python tools/test.py bot [seeds]      The bot plays every kitchen to the end, and has to get a star
  Add "rom" to use the finished ROM image.  Four games run at the same time.

All the time, the picture is compared with what should be there, and slow frames, stray VRAM accesses
and writes to the program are counted.  Cooks inside of walls, plates that get lost, and cells that do
not look like what is in them are found as well.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
I = ITEM; K = KIND
LEVEL, TO_LEFT, TO_RIGHT, TO_UP, TO_DOWN = range(5)
at = lambda x, y: y * 16 + x
NAMES = [k["name"] if isinstance(k, dict) else k[0] for k in load_kitchens()]
ok = True


def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-66s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


class Room(Game):
    """An empty kitchen, in which everything can be placed."""
    def __init__(s, players=2, seed=1, kitchen=0):
        super().__init__(seed, ROM); s.start(kitchen, players)

    def item(s, x, y): return int(s.page("ITEM")[at(x, y)])
    def kind(s, x, y): return int(s.page("KIND")[at(x, y)])

    def lay(s, x, y, item, aux=None, prog=0):
        s.page("ITEM")[at(x, y)] = I[item] if isinstance(item, str) else item; s.page("PROG")[at(x, y)] = prog
        if aux is not None: s.page("AUX")[at(x, y)] = aux

    def draw_all(s):
        """Put all cells into the queue, in parts.  The rest of the game goes on."""
        cells = [at(x, y) for y in range(12) for x in range(15)]
        for i in range(0, 180, 45):
            s.run(3)
            for c in cells[i:i + 45]:
                if not s.page("QUEUED")[c]:
                    s.page("QUEUED")[c] = 1; n = s.m.b("queue_in"); s.m.poke("queue", c, n); s.m.poke("queue_in", (n + 1) % 64)
            while s.m.b("queue_in") != s.m.b("queue_out"): s.run()

    def set(s, cells={}, one=(3, 3), two=(11, 3), held=(0, 0), dirs=(3, 3), tilt=0, plates=0, aux={}):
        """cells: place -> kind, or (kind, item)."""
        m, S = s.m, s.S; p = s.playing; s.playing = False
        kind, item = s.page("KIND"), s.page("ITEM"); kind[:] = K["wall"]
        for n in "ITEM", "PROG", "AUX": s.page(n)[:] = 0
        for y in range(1, 11): kind[at(1, y):at(14, y)] = 0
        st = []
        for n in "rack", "return", "dirty_due", "clean_due", "dirty_timer", "clean_timer": m.poke(n, 0)
        for (x, y), k in cells.items():
            k, i = k if isinstance(k, tuple) else (k, 0); c = at(x, y); kind[c] = K[k]; item[c] = I[i] if i else 0
            if k == "crate": s.page("AUX")[c] = I[i]
            if k in ("pot", "pan", "oven"): st.append(c)
            if k in ("rack", "return"): m.poke(k, c)
        for (x, y), a in aux.items(): s.page("AUX")[at(x, y)] = a
        for i, c in enumerate(st): m.poke("stations", c, i)
        m.poke("station_count", len(st)); m.poke("plates", plates)
        m.ram[S["movers"]:][:S["MOVER_COUNT"] * S["M_SIZE"]] = 0
        # One order that never ends, and a long time.
        m.ram[S["orders"]:][:15] = [I["soup_fish"], 24, 255] + [0] * 12; m.poke("order_step", 255)
        for n, v in dict(order_timer=250, minutes=2, seconds=0, frames=50, tickets_changed=31, score=0, served=0, missed=0, score_changed=1, active=0, broken_time=0).items(): m.poke(n, v)
        m.poke("score", 0, 1); s.lean(0)
        for i, c in enumerate((one, two)): s.place(i, at(*c), 3); m.poke("cook%d" % (i + 1), 0, S["C_SHOUT"])
        keep = {n: s.page(n).copy() for n in ("ITEM", "PROG", "AUX")}
        s.draw_all()
        for n, v in keep.items(): s.page(n)[:] = v
        for i, c in enumerate((one, two)): s.place(i, at(*c), dirs[i], I[held[i]] if held[i] else 0)
        m.poke("order_timer", 250); m.ram[S["orders"]:][:3] = [I["soup_fish"], 24, 255]; s.lean(tilt); s.playing = p

    def lean(s, d):
        """The ship leans to this side from the next frame on, and stays like that."""
        m = s.m; m.ram[s.S["tape"]:][:32] = d; m.poke("wave_dir", d); m.poke("wave_left", 255); m.poke("tape_pixel", 7); m.poke("tape_wait", 1); s.run(2)

    def order(s, *dishes):
        for i, d in enumerate(dishes):
            for j, v in enumerate((I[d], 24, 100)): s.m.poke("orders", v, 3 + 3 * i + j)

    def tap(s, a=0, b=0, after=4): s.run(2, a, b); s.run(after)
    def held(s, i): return s.cook(i)["held"]

    def stale(s):
        """Cells that do not look like what is in them: drawing them again would change them."""
        s.run(70)                                       # The queue is done.
        state = lambda: np.stack([s.page(n)[:192].copy() for n in ("KIND", "ITEM", "PROG", "AUX")])
        look = lambda: s.m.ram[0x6000:0x8000].reshape(256, 32).copy(); a, old, waits = state(), look(), s.page("QUEUED")[:192].copy(); s.draw_all(); b, new = state(), look(); out = []
        for c in range(192):
            x, y = c & 15, c >> 4
            # The rows that a second plate covers belong to the cell above.
            if x < 15 and not waits[c] and (a[:, c] == b[:, c]).all() and (old[52 + 16 * y:60 + 16 * y, 1 + 2 * x:3 + 2 * x] != new[52 + 16 * y:60 + 16 * y, 1 + 2 * x:3 + 2 * x]).any(): out.append((x, y))
        return out


def finish(g, name):
    expect("%s: picture and memory: %s" % (name, g.errors()), g.clean(), True)
    if g.wrong: print("   ", g.wrong, g.slow[:9])


# --- Rules

def rules():
    g = Room(); m = g.m; none = 0
    hands = lambda: (g.held(0), g.held(1))
    def use(cell, held=None, want=None, item=None, name="", x=3, y=3, aux=None, plates=0, after=6):
        """The first cook stands next to the cell, and presses A."""
        g.set({(x + 1, y): cell}, (x, y), held=(held, 0), dirs=(1, 3), plates=plates, aux={(x + 1, y): aux} if aux else {}); g.tap(A, after=after)
        expect(name, (g.held(0), g.item(x + 1, y)), (I[want] if want else 0, I[item] if isinstance(item, str) else item or 0))
    # Walking
    g.set(); g.run(40, RIGHT); x = g.cook(0)["px"]; expect("walk", 110 < x < 136)
    g.run(400, RIGHT); expect("a wall stops him", 222 <= g.cook(0)["px"] + 5 <= 231)
    g.set({(x, 5): "rail" for x in range(1, 14) if x != 6}, (6, 3)); g.place(0, at(6, 3)); m.poke("cook1", 16 + 96 + 5, 1); g.run(70, DOWN); expect("he goes around a corner", g.cook(0)["py"] > 56 + 16 * 6)
    d = []
    for t in TO_LEFT, TO_RIGHT: g.set(one=(5, 5), tilt=t); a = g.cook(0)["px"]; g.run(30, RIGHT); d.append(g.cook(0)["px"] - a)
    expect("slower uphill, faster downhill", d[0] < 40 < 50 < d[1])
    g.set(one=(5, 5), tilt=TO_RIGHT); a = g.cook(0)["px"]; g.run(60); expect("who stands does not slide", g.cook(0)["px"], a)
    # Hands
    use(("crate", "fish"), None, "fish", "fish", "take something from a crate")
    use(("crate", "fish"), "fish", None, "fish", "... and put it back")
    use(("crate", "fish"), "carrot", "carrot", "fish", "... but nothing else")
    use("rail", "fish", None, "fish", "put it on a counter"); g.tap(A); expect("... and take it again", (g.held(0), g.item(4, 3)), (I["fish"], 0))
    use(("rail", "onion"), "fish", "fish", "onion", "two things do not go on one counter")
    use("floor", "fish", None, "fish", "put it on the floor"); g.tap(A); expect("... and take it again", (g.held(0), g.item(4, 3)), (I["fish"], 0))
    use("bin", "fish", None, None, "throw it away"); use("bin", "d_fillet", "plate", None, "... but keep the plate")
    use("rack", None, "plate", None, "take a plate"); use("rack", None, None, None, "none is left", plates=4); use("rack", None, "plate", None, "one is left", plates=4, aux=1)
    expect("... and now none", int(g.page("AUX")[at(4, 3)]), 0)
    # Dishes
    for a, b, c in ("plate", "fillet", "d_fillet"), ("plate", "carrots", "d_carrot"), ("plate", "onions", "d_onion"), ("d_carrot", "onions", "d_salad"), ("d_onion", "carrots", "d_salad"), ("plate", "fried", "d_fried"), \
            ("d_fried", "carrots", "d_fried_carrot"), ("d_carrot", "fried", "d_fried_carrot"), ("plate", "bread", "d_bread"), ("d_bread", "fried", "d_sandwich"), ("d_fried", "bread", "d_sandwich"), ("plate", "grilled", "d_steak"), \
            ("d_steak", "onions", "d_steak_onion"), ("d_onion", "grilled", "d_steak_onion"):
        r = []
        for cell, held in ((("rail", a), b), (("rail", b), a)):
            g.set({(4, 3): cell}, held=(held, 0), dirs=(1, 3)); g.tap(A); r.append((g.held(0), g.item(4, 3)))
        expect("%s and %s" % (a, b), r, [(0, I[c]), (I[c], 0)] if r[1][0] else [(0, I[c]), (0, I[c])])
    use(("rail", "plate"), "fish", "fish", "plate", "raw fish does not go on a plate"); use(("rail", "d_fillet"), "fried", "fried", "d_fillet", "nor fried fish on raw fish")
    # Work
    g.set({(4, 3): "board"}, held=("fish", 0), dirs=(1, 3)); g.tap(A, after=0); n = 0
    while g.item(4, 3) != I["fillet"] and n < 200: g.run(); n += 1
    expect("cut a fish in less than two seconds", 85 <= n <= 95); expect("... and take it", (g.tap(A), g.held(0))[1], I["fillet"])
    g.set({(4, 3): ("board", "carrot")}, dirs=(1, 3)); g.run(40); g.run(30, LEFT); a = int(g.page("PROG")[at(4, 3)]); g.run(60); expect("the work waits", (30 < a < 60, int(g.page("PROG")[at(4, 3)])), (True, a))
    g.set({(4, 3): ("board", "carrot")}, held=("plate", 0), dirs=(1, 3)); g.run(120); expect("... and needs free hands", g.item(4, 3), I["carrot"])
    use("board", "tuna", "tuna", None, "a tuna is too large for a board")
    g.set({(4, 3): ("table", "tuna")}, two=(11, 8), dirs=(1, 0)); g.run(300); expect("one cook cannot saw a tuna", g.item(4, 3), I["tuna"])
    g.place(1, at(5, 3), 0); g.run(125); expect("... two can", g.item(4, 3), I["steak"]); g.tap(A, A); g.run(2); expect("... and it gives two steaks", (hands(), g.item(4, 3)), ((I["steak"],) * 2, 0))
    # Cooking
    g.set({(4, 3): "pan"}, held=("fillet", 0), dirs=(1, 3)); g.tap(A); expect("fish in the pan", (g.held(0), g.item(4, 3)), (0, I["fillet"])); g.run(60); g.tap(A); expect("... which stays there until it is done", g.held(0), 0)
    g.run(190); expect("... after 5 seconds", g.item(4, 3), I["fried"]); g.run(480); expect("... stays good for 10 seconds", g.item(4, 3), I["fried"]); g.run(60); expect("... and then burns", g.item(4, 3), I["burnt"]); g.tap(A); expect("... and has to be taken out", hands()[0], I["burnt"])
    g.set({(4, 3): ("pan", "fried")}, held=("plate", 0), dirs=(1, 3)); g.tap(A); expect("take it out with a plate", (g.held(0), g.item(4, 3)), (I["d_fried"], 0))
    use("pan", "fish", "fish", None, "a whole fish does not go into the pan"); use("pan", "steak", None, "steak", "a steak does")
    for a, b, want in ("carrots", "carrots", "soup_carrot"), ("onions", "onions", "soup_onion"), ("fillet", "onions", "soup_fish"), ("onions", "fillet", "soup_fish"):
        g.set({(4, 3): "pot"}, held=(a, 0), dirs=(1, 3)); g.tap(A); g.run(450); early = g.item(4, 3); g.set_cook(0, HELD=I[b]); g.tap(A); g.run(370); g.set_cook(0, HELD=I["plate"]); g.tap(A)
        expect("%s and %s in a pot" % (a, b), (32 <= early < 35, g.held(0), g.item(4, 3)), (True, I[want], 0))
    use(("pot", None), "fish", "fish", None, "a whole fish does not go into a pot")
    g.set({(4, 3): "pot"}, held=("carrots", 0), dirs=(1, 3)); g.tap(A); g.set_cook(0, HELD=I["fillet"]); g.tap(A); expect("nor fish and carrots", (g.held(0), g.item(4, 3)), (I["fillet"], 32))
    g.set_cook(0, HELD=0); g.tap(A); expect("the first thing can be taken out again", (g.held(0), g.item(4, 3)), (I["carrots"], 0))
    g.set({(4, 3): "pot"}, dirs=(1, 3)); g.lay(4, 3, 38); g.run(740); expect("a soup burns later", g.item(4, 3), 41); g.tap(A); expect("... and has to be taken out", (g.held(0), g.item(4, 3)), (I["burnt"], 0))
    g.set({(4, 3): ("oven", "dough"), (11, 4): "bellows"}, two=(11, 8)); g.run(400); expect("an oven alone stays cold", g.item(4, 3), I["dough"])
    g.place(1, at(11, 3), 3); g.run(320); expect("... with the bellows it bakes", g.item(4, 3), I["bread"]); g.run(900); expect("... and bread does not burn", g.item(4, 3), I["bread"])
    # Orders
    g.set({(4, 3): "hatch"}, held=("d_fillet", 0), dirs=(1, 3)); g.tap(A); expect("nobody has ordered this", (g.held(0), m.b("served")), (I["d_fillet"], 0))
    g.order("d_fillet", "d_fillet"); m.poke("orders", 10, 7); g.tap(A); expect("serve: the older order first, with half of the time as a tip", (g.held(0), m.w("score"), m.b("served"), [o[0] for o in g.orders()][:3]), (0, 25, 1, [I["soup_fish"], I["d_fillet"], 0]))
    g.order("d_salad"); m.poke("orders", 1, 4); m.poke("orders", 2, 5); g.run(3); expect("too late: 10 points less", (m.b("missed"), m.w("score"), g.orders()[1][0]), (1, 15, 0)); m.poke("score", 4); g.order("d_salad"); m.poke("orders", 1, 4); m.poke("orders", 2, 5); g.run(3); expect("... but not less than 0", m.w("score"), 0)
    g.set(); m.ram[g.S["orders"]:][:15] = 0; g.run(52); expect("somebody orders at once if there are no orders", sum(o[0] > 0 for o in g.orders()), 1)
    m.poke("order_timer", 1); g.run(52); expect("... and after some time", sum(o[0] > 0 for o in g.orders()), 2)
    # Plates
    g.set({(4, 3): ("sink", 0), (8, 3): "rack", (10, 3): "return"}, held=("dirty", 0), dirs=(1, 3), plates=4, aux={(8, 3): 1}); g.tap(A); expect("put a dirty plate into the sink", (g.held(0), int(g.page("AUX")[at(4, 3)])), (0, 1))
    g.run(80); expect("... wash it", (int(g.page("AUX")[at(4, 3)]), int(g.page("AUX")[at(8, 3)])), (0, 2))
    g.set({(4, 3): "hatch", (8, 3): "rack", (10, 3): "return"}, held=("d_fillet", 0), dirs=(1, 3), plates=4); g.order("d_fillet"); g.tap(A); a = int(g.page("AUX")[at(10, 3)]); g.run(250); expect("a plate comes back dirty", (a, int(g.page("AUX")[at(10, 3)])), (0, 1))
    g.set({(4, 3): "rail"}, held=("dirty", 0), dirs=(1, 3)); g.tap(A); g.set_cook(0, HELD=I["fillet"]); g.tap(A); expect("nothing goes on a dirty plate", (g.held(0), g.item(4, 3)), (I["fillet"], I["dirty"]))
    # Tilt
    for t, x, y in (TO_LEFT, 1, 6), (TO_RIGHT, 13, 6), (TO_UP, 7, 1), (TO_DOWN, 7, 10):
        g.set({(7, 6): ("floor", "fish")}, tilt=t); g.run(220); expect("things slide on the floor to the wall: direction %d" % t, (g.item(x, y), g.item(7, 6)), (I["fish"], 0))
    g.set({(7, 6): ("floor", "fish"), (8, 6): ("floor", "onion"), (9, 6): "rail"}, tilt=TO_RIGHT); g.run(60); expect("one stops the other", (g.item(7, 6), g.item(8, 6)), (I["fish"], I["onion"]))
    g.set({(7, 6): ("rail", "fish"), (8, 6): "rail"}, tilt=TO_RIGHT); g.run(60); expect("a rim keeps things where they are", g.item(7, 6), I["fish"])
    g.set({(6, 6): ("smooth", "fish"), (7, 6): "smooth", (8, 6): "smooth", (9, 6): "rail"}, tilt=TO_RIGHT); g.run(80); expect("they slide along a smooth counter, up to a rim", (g.item(8, 6), g.item(9, 6)), (I["fish"], 0))
    for a, b, c in ("board", "fish", I["fish"]), ("pan", "fillet", I["fillet"]), ("pot", "carrots", 32), ("bin", "burnt", 0), ("rail", "fish", 0):
        g.set({(6, 6): ("smooth", b), (7, 6): a}, tilt=TO_RIGHT); g.run(40); expect("from a smooth counter into: %s" % a, (g.item(6, 6), g.item(7, 6)), (0 if a != "rail" else I[b], c))
    g.set({(6, 6): ("smooth", "d_salad"), (7, 6): "hatch"}); g.order("d_salad"); g.lean(TO_RIGHT); g.run(40); expect("... and even through the hatch", (g.item(6, 6), m.b("served")), (0, 1))
    g.set({(6, 6): ("smooth", "fish")}, tilt=TO_RIGHT); g.run(200); expect("they fall on the floor", g.item(13, 6), I["fish"])
    g.set({(6, 6): ("smooth", "d_salad"), (1, 1): "rack"}, plates=4); g.lean(TO_RIGHT); g.run(40); expect("... where plates break", (g.item(7, 6), m.b("clean_due")), (0, 1)); g.run(260); expect("... and a new one comes", int(g.page("AUX")[at(1, 1)]), 1)
    g.set({(6, 6): ("floor", "d_salad")}, tilt=TO_RIGHT); g.run(200); expect("a plate that is on the floor slides and stays whole", g.item(13, 6), I["d_salad"])
    g.set({(6, 6): ("floor", "fish"), (8, 6): "gap"}, tilt=TO_RIGHT); g.run(80); expect("an open hatch swallows things", int((g.page("ITEM")[:192] == I["fish"]).sum()), 0)
    # Throwing and handing over
    g.set(one=(3, 3), two=(4, 3), held=("fish", 0), dirs=(1, 0)); g.tap(A); expect("hand something over", hands(), (0, I["fish"])); g.tap(A); expect("... and take it back", hands(), (I["fish"], 0))
    g.set(one=(3, 3), two=(11, 8), held=("fish", 0), dirs=(1, 0)); g.run(20, A); expect("hold A to aim", g.cook(0)["aim"] > 10); expect("... nothing happens yet", hands()[0], I["fish"]); g.run(30); expect("... release it: it flies over 4 cells", (hands()[0], g.item(7, 3)), (0, I["fish"]))
    g.set({(7, 3): "gap", (8, 3): "gap", (9, 3): "board"}, one=(4, 3), two=(11, 8), held=("fish", 0), dirs=(1, 0)); g.run(20, A); g.run(40); expect("... or on to a place that takes it", g.item(9, 3), I["fish"])
    g.set(one=(3, 3), two=(6, 3), held=("fish", 0), dirs=(1, 0)); g.run(20, A); g.run(20); expect("catch it", hands(), (0, I["fish"]))
    g.set(one=(3, 3), two=(6, 3), held=("fish", "onion"), dirs=(1, 0)); g.run(20, A); g.run(20); expect("... which needs free hands", (hands(), g.item(7, 3)), ((0, I["onion"]), I["fish"]))
    g.set({(7, 3): "gap", (8, 3): "gap"}, one=(6, 3), two=(11, 8), held=("fish", 0), dirs=(1, 0)); g.tap(A, after=40); expect("at an open hatch, he always throws", (hands()[0], g.item(10, 3)), (0, I["fish"]))
    g.set({(5, 3): "rail"}, one=(3, 3), two=(11, 8), held=("plate", 0), dirs=(1, 0)); g.run(20, A); g.run(30); expect("a plate flies to a counter if there is one", (hands()[0], g.item(5, 3)), (0, I["plate"]))
    g.set(one=(2, 3), two=(5, 3), held=("plate", 0), dirs=(1, 0)); g.run(20, A); g.run(30); expect("... is caught as well", hands(), (0, I["plate"]))
    g.set(one=(12, 3), two=(11, 8), held=("plate", 0), dirs=(1, 0)); g.run(20, A); g.run(30); expect("... or breaks on the floor", (hands()[0], g.item(13, 3)), (0, 0))
    g.set(); g.tap(0, B); expect("B shouts", g.cook(1)["held"] == 0 and m.b("cook2", g.S["C_SHOUT"]) > 0)
    expect("cells that look different from what they are", g.stale(), [])
    finish(g, "two players")
    two = g

    # Alone
    g = Room(1, 2); m = g.m
    g.set({(4, 3): ("board", "fish")}, dirs=(1, 3)); g.run(10); g.tap(B); expect("alone: B changes the cook", m.b("active"), 1); a = g.cook(1)["px"]; g.run(80, LEFT); expect("... this one walks", g.cook(1)["px"] < a - 60)
    g.run(10); expect("... and the first one has finished his work", g.item(4, 3), I["fillet"]); g.tap(SELECT); expect("select does the same", m.b("active"), 0)
    g.set({(4, 3): ("table", "tuna")}, two=(5, 3), dirs=(1, 0)); g.run(120); expect("one player can saw with both cooks", g.item(4, 3), I["steak"])
    g.set(one=(3, 3), two=(6, 3), held=("fish", 0), dirs=(1, 0)); g.run(20, A); g.run(20); expect("... and throw something to the other one", (g.held(0), g.held(1)), (0, I["fish"]))
    g.set(one=(3, 3), held=("fish", 0), dirs=(1, 0)); g.run(20, A); g.tap(A | B); g.run(5); expect("changing the cook stops a throw", (g.held(0), g.cook(0)["aim"]), (I["fish"], 0))
    a = g.cook(0)["px"]; g.tap(0, RIGHT | A); expect("the second controller does nothing", g.cook(1)["px"], 16 + 16 * 11)
    # Waves, as the tape shows them
    g = Room(1, 3, 1); m = g.m; r = []; tape = []
    for _ in range(24 * 56):
        if m.b("tape_wait") == 3 and m.b("tape_pixel") == 0: r.append(m.b("tilt")); tape.append([m.b("tape", (m.b("tape_pos") + i) & 31) for i in range(28)])
        g.run()
    expect("the tape shows the next 13 seconds", len(r) > 40 and all(tape[i] == r[i:i + 28] for i in range(len(r) - 28))); expect("... and there are waves from both sides", {1, 2} <= set(r))
    # Pause and time
    g.run(1, START); g.run(3); t = m.b("tick"), m.b("frames"); g.run(60, RIGHT | A); expect("pause", (m.b("tick"), m.b("frames")), t); g.run(1, START); g.run(5); expect("... and go on", m.b("tick") != t[0])
    finish(g, "one player")
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)


# --- Menus

def menus():
    shots = []; show = lambda g: shots.append(g.m.image())
    g = Game(1, ROM); m = g.m; S = g.S
    quiet = lambda g, n=12: g.run(n)
    def whole(g, name):
        """Nothing is missing in the picture."""
        quiet(g); show(g); expect("%s: picture" % name, bool((g.m.vram == g.m.ram[0x4000:0x6000]).all()))
    g.run(60); show(g); expect("no records after power-up", int(m.ram[S["record_stars"]:][:96].sum()), 0)
    g.press(UP); expect("the menu goes around", m.b("cursor"), 2); g.press(A, after=40); whole(g, "help"); g.press(A, after=30); expect("... and back", m.b("cursor"), 2); g.press(DOWN)
    g.press(A, after=30); whole(g, "chart"); expect("one player", m.b("players"), 1); g.press(RIGHT); expect("the second kitchen is closed", m.b("cursor"), 0)
    g.press(B, after=30); expect("B goes back to the title", m.b("cursor"), 0); g.press(DOWN); g.press(A, after=30); expect("two players", m.b("players"), 2); g.press(B, after=30); g.press(UP); g.press(A, after=30)
    def end(score):
        """Let the time of the kitchen run out with this score."""
        m.poke("score", score & 255); m.poke("score", score >> 8, 1); m.poke("minutes", 0); m.poke("seconds", 1); m.poke("frames", 2)
        n = 0
        while m.b("minutes") or m.b("seconds"): g.run(); n += 1; assert n < 60
        g.run(300)
    def begin():
        g.press(A, after=60); whole(g, "card"); g.press(A, after=8); n = 0
        while m.b("tick") == 0: g.run(); n += 1; assert n < 120
    begin(); goals = [m.w("goals", i) for i in (0, 2, 4)]; end(goals[0] - 1); expect("one point less than the first goal: no star", (m.b("stars"), m.b("record_stars"), m.w("record_scores")), (0, 0, goals[0] - 1)); whole(g, "result"); g.press(A, after=30); expect("... the same kitchen again", m.b("cursor"), 0)
    begin(); g.run(1, START); g.run(4); show(g); g.press(SELECT, after=30); expect("leave the kitchen from the pause", m.b("cursor"), 0)
    for stars in 1, 2, 3:
        begin(); end(goals[stars - 1]); expect("%d: stars, record" % stars, (m.b("stars"), m.b("record_stars"), m.w("record_scores")), (stars, stars, goals[stars - 1])); whole(g, "result")
        g.press(A, after=30); expect("... go on to the second kitchen", m.b("cursor"), 1); g.press(LEFT, after=20); expect("... and back", m.b("cursor"), 0)
    begin(); end(goals[0]); expect("a record stays", (m.b("stars"), m.b("record_stars"), m.w("record_scores"), m.b("new_best")), (1, 3, goals[2], 0)); g.press(A, after=30)
    records = m.ram[S["RECORDS"]:S["RECORDS_END"]].copy()
    def title(records, seed): h = Game(seed, ROM, records); return h
    h = title(records, 5); expect("records survive a reset", h.m.ram[S["RECORDS"]:S["RECORDS_END"]].tolist(), records.tolist()); h.press(A, after=30); expect("... and the chart starts at the next kitchen", h.m.b("cursor"), 1)
    bad = records.copy(); bad[3] ^= 1; h = title(bad, 6); expect("... unless something is wrong with them", int(h.m.ram[S["record_stars"]:][:96].sum()), 0)
    # All kitchens have a card, and the last one has the ending.
    for stars, kitchens in (3, 12), (1, 11), (2, 11):
        g = Game(7, ROM); m = g.m; n = m.ram[S["record_stars"]:]
        for k in range(kitchens): n[k] = stars
        g.press(A, after=30)
        if stars == 3:
            whole(g, "chart with all stars"); expect("... and the numbers of the kitchens", [g.read(60 + 52 * y, 5 + 7 * x, 2 - (4 * y + x < 9)) for y in range(3) for x in range(4)][:9], [str(k) for k in range(1, 10)])
            for k in range(12):
                while m.b("cursor") != k: g.press(RIGHT if m.b("cursor") < k else LEFT, after=12)
                g.press(A, after=60); whole(g, "card %d" % (k + 1)); g.press(A, after=100); g.press(START); g.press(SELECT, after=40); expect("... and back", m.b("cursor"), k)
        expect("the last kitchen", m.b("cursor"), 11); begin(); end(m.w("goals")); whole(g, "last result"); g.press(A, after=60); whole(g, "ending with %d stars each" % stars)
        total = kitchens * stars + (kitchens < 12); expect("... and what the captain says", (g.read(56).split()[:3], g.read(90).strip()), ([str(total), "OF", "36"], "AND ASKS FOR MORE" if total == 36 else "WE ATE WORSE THINGS AT SEA" if total < 20 else "SIGN ON FOR THE NEXT TRIP")); g.run(200); g.press(A, after=40); expect("... and the title", m.b("cursor"), 0)
        expect("stray accesses and writes", (g.stray(), g.glitches), (0, 0))
    save_png(shots, os.path.join(root, "build", "menus.png"), 1, 8)
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)


# --- Random play

def walls(g):
    """Is a cook inside of a wall?"""
    k = g.page("KIND"); n = 0
    for c in g.cook(0), g.cook(1): n += any(k[((y - 48) & 0xF0) | (x - 8) >> 4] for y in (c["py"] - 7, c["py"] + 5) for x in (c["px"] - 6, c["px"] + 5))
    return n


def plates(g):
    """All plates of a kitchen with a limited number."""
    m = g.m; a = g.page("AUX"); n = m.b("dirty_due") + m.b("clean_due") + sum(int(v) for v in a[[m.b("rack"), m.b("return"), *np.nonzero(g.page("KIND")[:192] == K["sink"])[0]]])
    n += int(((g.page("ITEM") >= I["dirty"]) & (g.page("ITEM") <= I["soup_fish"])).sum())
    return n + sum(g.cook(i)["held"] >= I["dirty"] for i in (0, 1)) + sum(x[0] > 0 and x[1] >= I["dirty"] for x in g.movers())


def play_random(kitchen, players, seed, frames=2400):
    r = random.Random(seed * 100 + kitchen * 2 + players); g = Room(players, seed, kitchen); m = g.m; st = [0, 0]; bad = lost = 0; names = list(ITEM.values()); limit = m.b("plates")
    for n in range(frames):
        for i in 0, 1:
            if r.random() < .08: st[i] = r.choice((0, LEFT, RIGHT, UP, DOWN, LEFT, RIGHT, UP, DOWN, UP | LEFT, UP | RIGHT, DOWN | LEFT, DOWN | RIGHT)) | r.choice((0, 0, A, A, A, B))
            elif r.random() < .1: st[i] ^= A
        # Help them, or they never get far: something in their hands.
        if n % 60 == 0:
            i = r.randrange(2)
            if not g.held(i): g.set_cook(i, HELD=r.choice([x for x in names if x < I["dirty"] or not limit]))
        if m.b("minutes") == 0 and m.b("seconds") < 0x10: m.poke("minutes", 1)
        g.run(1, *st); bad += walls(g)
        if limit: lost += plates(g) != limit
    # Few frames may be slow, although there are far more things on the floor than in a real game.
    # Everything that is reserved belongs to something that moves.
    g.run(100); dest = {int(x[g.S["M_DEST"]]) for x in g.movers() if x[0]}; left = [int(c) for c in np.nonzero(g.page("ITEM")[:192] == 255)[0] if c not in dest]; stale = g.stale()
    good = g.clean(frames // 20) and not (bad or lost or left or stale)
    print("%-17s %d players, seed %d: served %d, %s, inside of walls %d, plates lost %d, left %s, stale %s%s" % (NAMES[kitchen], players, seed, m.b("served"), g.errors(), bad, lost, left, stale, "" if good else "  FAILED"), flush=True)
    if g.wrong: print("   ", g.wrong[:4])
    return good


def play_bot(kitchen, players, seed):
    from bot import play
    g, b, _ = play(kitchen, players, seed, ROM, check=3); m = g.m; score = m.w("score"); goals = [m.w("goals", i) for i in (0, 2, 4)]; stars = sum(score >= x for x in goals)
    good = g.clean(20) and stars > 0
    print("%-17s %d players, seed %d: %4d points, %d stars, served %d, missed %d, %s%s" % (NAMES[kitchen], players, seed, score, stars, m.b("served"), m.b("missed"), g.errors(), "" if good else "  FAILED"), flush=True)
    return good


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "rules": rules()
    elif args[0] == "menus": menus()
    elif args[0] == "one": sys.exit(not (play_random if args[1] == "random" else play_bot)(*map(int, args[2:5])))
    else:
        lib(); image(); n = int((args + ["1"])[1]); running = []     # One process for every game.
        for k, p, s in [(k, p, s) for s in range(1, n + 1) for k in range(len(NAMES)) for p in (1, 2)]:
            if len(running) == 4: ok &= not running.pop(0).wait()
            running.append(subprocess.Popen([sys.executable, __file__, "one", args[0], str(k), str(p), str(s)] + ["rom"] * ROM))
        for p in running: ok &= not p.wait()
        print("ALL OK" if ok else "FAILED"); sys.exit(not ok)
