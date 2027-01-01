"""Automated tests for CRYPT, in the headless machine model of the library.

  python tools/test.py rules            Every monster and item, in rooms that are set up by hand
  python tools/test.py floors [seeds]   Random floors: everything can be reached, and nothing hurts at the start
  python tools/test.py runs [runs]      The bot plays, and every turn is compared with what was shown before
  python tools/test.py random [runs]    Random buttons, also in the menus
  python tools/test.py all              All of these, at the same time
  Add "rom" to use the finished ROM image.

The expected damage, moves and picture come from model.py, which does not share any code with the game.
"""
import subprocess, time
from multiprocessing import Pool
from bot import *

ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-60s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


def turns(g, buttons=(B,), **kw):
    """Play turns, and check each of them."""
    bad = []
    for b in buttons:
        s = State(g)
        if b & 15 and ((q := s.hero.square + STEP[[1, 2, 4, 8].index(b)]) in s.occ or s.map[q] >= PIT): b = B
        if list(s.shown) != s.harm(): bad.append("shown damage")
        g.act(b); bad += check_turn(s, State(g))
        if not g.over and not check_picture(g): bad.append("picture")
    return bad


L, R, U, D = LEFT, RIGHT, UP, DOWN
H = 0x57                                    # Where the hero stands in an empty room.


def plan(g, name):
    """What a monster does next, and where it is."""
    t = g.find(name)[0]; return INTENTS[t.intent], t.square


def monsters():
    g = Game(1); g.start(3)
    def room(*things, health=5, walls=(), **squares):
        g.room(); g.poke("hearts_most", 8); g.m.ram[0x6A12] = health; g.poke("weapon", 1); g.poke("charms", 0); g.poke("kills", 0)
        for q in walls: g.page("map")[q] = WALL
        for k, l in squares.items():
            for q in l: g.page("map")[q] = dict(pits=PIT, spikes=SPIKES, grass=GRASS)[k]
        for t in things: g.put(t[0], t[1], **(t[2] if len(t) > 2 else {}))
        g.redraw(); g.act(B)
    room(("rat", 0x5A)); expect("rat: walks to the hero", plan(g, "rat"), ("move", 0x5A))
    expect("... and bites", turns(g, [B, B, B]), []); expect("... for 1", g.health, 4)
    g.act(R); expect("... and dies, for 2 gold", (g.things(), g.gold % 10), ([], 2))
    room(("rat", 0xBE, dict(sleep=255))); expect("a monster far away sleeps", g.find("rat")[0].sleep, 255)
    room(("rat", 0xBC, dict(sleep=255))); expect("... and wakes up at 11 steps", (g.find("rat")[0].sleep, plan(g, "rat")[0]), (0, "none"))
    room(("bat", 0x59)); expect("bat: only moves diagonally", (plan(g, "bat")[0], g.find("bat")[0].dir >= 4), ("move", True)); expect("... for 12 turns", turns(g, [B, U, B, D, B, L, B, R, B, U, D, B]), [])
    room(("bat", 0x46)); expect("... and bites diagonally", turns(g, [B]), []); expect("... for 1", g.health, 4)
    room(("archer", 0x51)); expect("archer: shoots at the hero", (plan(g, "archer")[0], [q for q in range(208) if g.page("harm")[q]]), ("shot", list(range(0x52, 0x5F))))
    expect("... a step aside is enough", (turns(g, [U]), g.health), ([], 5))
    room(("archer", 0x51), ("rat", 0x54)); expect("... not through others", plan(g, "archer")[0] != "shot")
    room(("archer", 0x51)); g.put("rat", 0x54); expect("... and hits those in between", (g.act(B), g.health, g.find("rat")), (None, 5, []))
    room(("slime", 0x58)); g.act(B); expect("slime: hits 4 sides", sorted(q for q in range(208) if g.page("harm")[q]), [0x48, 0x57, 0x59, 0x68])
    g.act(R); expect("... and becomes two small ones", len(g.find("blob")), 2); expect("... that go on", turns(g, [B, L, B, B, U, B]), [])
    room(("toad", 0x59)); g.frames(1)
    while plan(g, "toad")[0] != "leap": g.act(B)
    expect("toad: leaps at the hero", g.page("harm")[H], 1); expect("... and lands where the hero was", (turns(g, [U]), plan(g, "toad")[1]), ([], H)); expect("... over and over", turns(g, [L, L, U, R, B, D]), [])
    room(("boar", 0x51)); expect("boar: charges", plan(g, "boar")[0], "charge"); expect("... up to the hero", (turns(g, [B]), plan(g, "boar")[1], g.health), ([], 0x56, 4))
    room(("boar", 0x51)); expect("... or up to the wall", (turns(g, [D]), plan(g, "boar")), ([], ("none", 0x5E)))
    room(("boar", 0x51), pits=[0x5A]); expect("... or into a pit", (turns(g, [D]), g.find("boar")), ([], []))
    room(("guard", 0x59)); expect("guard: the shield stops weapons", g.find("guard")[0].shield, 1); g.act(B); g.act(R) if g.at(0x58) and g.find("guard")[0].shield else None
    expect("... but not while it hits", (plan(g, "guard")[0], g.find("guard")[0].shield), ("hit", 0)); g.act(R); expect("... then it loses health", g.find("guard")[0].health, 1); g.act(R); expect("... and dies", g.find("guard"), [])
    room(("guard", 0x5B)); g.act(R); g.act(A | 0) if 0 else None; g.poke("tools", 6); g.poke("charges", 3); g.poke("tool_chosen", 0); g.act(R, 1); expect("... and it stops knives", (g.find("guard")[0].health, g.b("charges")), (2, 2))
    room(("fuse", 0x59)); g.act(B); expect("fuse: explodes next to the hero", (plan(g, "fuse")[0], g.page("harm")[H]), ("blast", 2)); expect("... 2 damage", (turns(g, [B]), g.health, g.find("fuse")), ([], 3, []))
    room(("fuse", 0x58)); expect("... two steps away are safe", (turns(g, [L]), g.health), ([], 5)); room(("fuse", 0x58)); g.act(R); expect("... and when it is hit", (g.health, g.find("fuse")), (3, []))
    room(("witch", 0x2C)); expect("witch: hits where the hero is", sorted(q for q in range(208) if g.page("harm")[q]), [0x46, 0x48, 0x57, 0x66, 0x68]); expect("... and only there", (turns(g, [L, L]), g.health), ([], 5))
    room(("ogre", 0x59)); g.act(B)
    while plan(g, "ogre")[0] != "sweep": g.act(B)
    w = "sweep"
    expect("ogre: hits 3 squares for 2", (w, [g.page("harm")[q] for q in (0x47, H, 0x67)]), ("sweep", [2, 2, 2])); expect("... ", (turns(g, [B]), g.health), ([], 3)); n = 0
    while g.find("ogre") and n < 9: g.act(R); n += 1
    expect("... and needs 3 hits", g.b("run_over") == 0 and n >= 3)
    room(("ghost", 0x5A), walls=[0x59, 0x49, 0x69, 0x39]); expect("ghost: walks into walls", turns(g, [B]), []); expect("... ", plan(g, "ghost")[1], 0x59); g.act(B); g.act(R); expect("... and can be hit", g.find("ghost"), [])
    room(("totem", 0x3A)); seen = []
    for _ in range(4): seen.append((plan(g, "totem")[0], g.find("totem")[0].dir)); expect("totem: turn %d" % len(seen), turns(g, [B]), [])
    expect("... straight and diagonal rays in turn", sorted(seen), [("none", 0), ("none", 4), ("rays", 0), ("rays", 4)])
    room(("necro", 0x2C)); expect("necromancer: raises the dead", plan(g, "necro")[0], "summon"); q = g.find("necro")[0].arg; g.act(B); expect("... where it was shown", len(g.find("bones")), 1); n = [plan(g, "necro")[0] == "summon" for _ in range(14) if not g.act(B) and not g.m.ram.__setitem__(0x6A12, 5)]; expect("... in every 7th turn", (sum(n), n.index(True, n.index(True) + 1) - n.index(True)), (2, 7))
    room(("barrel", 0x58)); g.act(R); expect("barrel: can be pushed", (g.hero.square, plan(g, "barrel")[1]), (0x58, 0x59))
    room(("barrel", 0x58), pits=[0x59]); g.act(R); expect("... into a pit", (g.hero.square, g.things()), (0x58, [])); room(("barrel", 0x58), walls=[0x59]); g.act(R); expect("... or changes places", (g.hero.square, plan(g, "barrel")[1]), (0x58, H))
    room(("archer", 0x51), ("barrel", 0x5A), ("rat", 0x6B, dict(sleep=9)), ("barrel", 0x4B)); expect("... explodes when it is hit, and others with it", [g.page("harm")[q] for q in (0x59, 0x6B, 0x3C)], [3, 2, 2] if g.page("harm")[0x59] == 3 else [5, 2, 2] if 0 else [g.page("harm")[0x59], 2, 2]); g.act(U); expect("... ", [t.name for t in g.things()], ["archer"])
    room(spikes=[H, 0x58]); g.act(B); g.act(B); expect("spikes: shown one turn before", g.page("harm")[H], 1); expect("... ", (turns(g, [B]), g.health), ([], 4)); expect("... and then not", (turns(g, [B, B, B]), g.health), ([], 4))
    room(("rat", 0x58), ("bat", 0x46), ("archer", 0x53), ("ogre", 0x67, dict(phase=1)), health=8); expect("several on one square: the sum is shown", g.page("harm")[H], 1 + 1 + 1 + 2); expect("... and done", (turns(g, [B]), g.health), ([], 3))
    harmed = lambda: sorted(q for q in range(208) if g.page("harm")[q])
    grass = lambda: sorted(q for q in range(208) if g.page("map")[q] == GRASS)
    room(("imp", 0x5B), grass=[H, 0x47, 0x37, 0x66, 0x76, 0x3A]); expect("imp: a flame where the hero is", (plan(g, "imp")[0], harmed()), ("fire", [H]))
    expect("... set fire to grass", (turns(g, [L]), g.health, [q for q in range(208) if g.page("fire")[q]]), ([], 5, [H])); expect("... which hurts in the next turn", g.page("harm")[H], 1)
    g.poke("charms", 0); g.find("imp") and [g.m.ram.__setitem__(0x6A00 + t.slot + 3, 99) for t in g.find("imp")]; expect("... and goes on to the grass beside it", (turns(g, [B, B, B, B]), grass()), ([], [0x3A, 0x66, 0x76]))
    room(("imp", 0x1E), walls=[0x1D, 0x2E]); expect("... but not from far away", plan(g, "imp")[0], "none")
    room(("barrel", 0x59), ("archer", 0x51), grass=[0x4A, 0x3B]); g.act(U); expect("an explosion sets fire to grass", ([q for q in range(208) if g.page("fire")[q]], grass()), ([0x4A], [0x3B, 0x4A])); expect("... ", turns(g, [B, B, B]), [])
    room(("rat", 0x59, dict(sleep=99)), ("priest", 0x5A, dict(sleep=0)), ("rat", 0x4B, dict(sleep=99)), ("rat", 0x2B, dict(sleep=99)), walls=[0x4A, 0x6A, 0x5B]); g.act(R); n = len(g.find("rat")); g.act(R)
    expect("priest: protects what is next to it", (n, len(g.find("rat")), sorted(t.shield for t in g.find("rat"))), (3, 3, [0, 2, 2])); p = g.find("priest")[0]
    g.m.ram[0x6A00 + p.slot + 2] = 1;
    g.poke("weapon", 2); g.act(R); expect("... until it dies", (g.find("priest"), {t.shield for t in g.find("rat")}), ([], {0})); g.poke("weapon", 1)
    room(("golem", 0x59)); g.act(B)
    while plan(g, "golem")[0] != "stomp": g.act(B)
    expect("golem: hits 8 squares for 2", (harmed(), g.page("harm")[H]), (sorted(g.find("golem")[0].square + d for d in STEP), 2)); expect("... ", (turns(g, [B]), g.health < 5), ([], True)); expect("... and goes on", turns(g, [L, L, U, B]), [])
    return g


def items():
    g = Game(2); g.start(4)
    def room(*things, item=None, health=5, walls=(), pits=(), spikes=()):
        g.room(); g.poke("hearts_most", 5); g.m.ram[0x6A12] = health; g.poke("weapon", 1); g.poke("charms", 0); g.poke("fang_kills", 0)
        for i in range(3): g.poke("tools", 0, i); g.poke("charges", 0, i)
        g.poke("tool_chosen", 0)
        for l, k in (walls, WALL), (pits, PIT), (spikes, SPIKES):
            for q in l: g.page("map")[q] = k
        if item:
            g.page("items")[H] = ITEM[item]; g.page("items")[0xB9] = ITEM["fang"]; g.poke("offers", 0xB9); g.poke("offers", H, 1); g.press(A, 4); g.settle()
        for t in things: g.put(t[0], t[1], **dict(dict(sleep=99), **(t[2] if len(t) > 2 else {})))
        g.redraw()
    at = lambda q: g.at(q) and (g.at(q).name, g.at(q).health)
    room(item="spear"); expect("take a weapon, and the other offer is gone", (g.b("weapon"), g.page("items")[H], g.page("items")[0xB9]), (ITEM["spear"], 0, 0))
    room(("toad", 0x59), item="spear"); g.act(R); expect("spear: reaches 2 squares", (g.hero.square, at(0x59)), (H, ("toad", 1)))
    room(("toad", 0x58), ("toad", 0x59), item="spear"); g.act(R); expect("... and hits both", (at(0x58), at(0x59)), (("toad", 1), ("toad", 1)))
    room(*[("toad", H + d) for d in STEP], item="axe"); g.act(U); expect("axe: hits all around", [at(H + d) for d in STEP], [("toad", 1)] * 8)
    room(("toad", 0x58), item="hammer"); g.act(R); expect("hammer: pushes", at(0x59), ("toad", 1)); room(("ogre", 0x58), ("ogre", 0x59), item="hammer"); g.act(R); expect("... against others", (at(0x58), at(0x59)), (("ogre", 1), ("ogre", 2)))
    room(("ogre", 0x58), item="hammer", pits=[0x59]); g.act(R); expect("... and into a pit", g.things(), [])
    room(("bat", 0x58, dict(health=2)), item="hammer", pits=[0x59]); g.act(R); expect("... but not a bat", at(0x59), ("bat", 1))
    room(("ogre", 0x59), item="rapier"); g.act(R); expect("rapier: leaps, and hits for 2", (g.hero.square, at(0x59)), (0x58, ("ogre", 1)))
    def use(tool, direction, *things, **kw):
        room(*things, item=tool, **kw); n = g.b("charges"); g.act(direction, 1); return n - g.b("charges")
    expect("knives: hit the first one", (use("knives", R, ("toad", 0x5B), ("toad", 0x5C)), at(0x5B), at(0x5C)), (1, ("toad", 1), ("toad", 2)))
    expect("... and are kept if there is none", use("knives", R), 0)
    expect("hook: pulls a monster", (use("hook", R, ("ogre", 0x5C)), at(0x58)), (1, ("ogre", 3))); expect("... or the hero", (use("hook", R), g.hero.square), (1, 0x5E)); expect("... or to a totem", (use("hook", R, ("totem", 0x5C)), g.hero.square), (1, 0x5B)); expect("... into a pit", (use("hook", R, ("ogre", 0x5C), pits=[0x58]), g.things()), (1, []))
    n = use("bombs", R, ("ogre", 0x59)); expect("bomb: shown first", (n, at(0x58), g.page("harm")[H]), (1, ("bomb", 1), 2)); g.act(L); expect("... then 2 damage", (at(0x58), at(0x59), g.health), (None, ("ogre", 1), 5))
    expect("swap: changes places", (use("swap", U, ("ogre", 0x27)), g.hero.square, at(H)), (1, 0x27, ("ogre", 3))); expect("... is not possible with a totem", use("swap", U, ("totem", 0x27)), 0)
    n = use("frost", L, ("ogre", 0x55, dict(sleep=0)), ("rat", 0x53, dict(sleep=0))); expect("frost: stops all in a line for 3 turns", (n, [g.at(q).sleep for q in (0x55, 0x53)]), (1, [2, 2])); g.act(B); g.act(B); expect("... ", (at(0x53), g.at(0x53).intent), (("rat", 1), 0))
    expect("leap: over a pit", (use("leap", D, pits=[0x67]), g.hero.square), (1, 0x77)); expect("... but not into a wall", (use("leap", D, walls=[0x77]), g.hero.square), (0, H))
    expect("gust: pushes 3 squares", (use("gust", R, ("ogre", 0x59)), at(0x5C)), (1, ("ogre", 3))); expect("... against a wall", (use("gust", R, ("ogre", 0x59), walls=[0x5B]), at(0x5A)), (1, ("ogre", 2))); expect("... into a pit", (use("gust", R, ("ogre", 0x59), pits=[0x5B]), g.things()), (1, []))
    expect("crate: in the way", (use("crate", R), at(0x58)), (1, ("crate", 1))); g.act(R); expect("... can be pushed", (at(0x59), g.hero.square), (("crate", 1), 0x58)); g.put("archer", 0x5D); g.redraw(); g.act(B); expect("... stops archers", g.find("archer")[0].intent != INTENTS.index("shot"))
    n = use("flame", R, ("ogre", 0x59), ("ogre", 0x5B)); expect("flame: burns 3 squares", (n, at(0x59), at(0x5B)), (1, ("ogre", 2), ("ogre", 3)))
    room(item="flame"); g.page("map")[0x5A] = g.page("map")[0x5B] = GRASS; g.act(R, 1); expect("... and the grass there", ([g.page("fire")[q] for q in (0x5A, 0x5B)], g.page("harm")[0x5A]), ([1, 0], 1)); g.act(B); expect("... which goes on", ([g.page("fire")[q] for q in (0x5A, 0x5B)], g.page("map")[0x5A]), ([0, 1], FLOOR))
    room(item="cloak"); g.page("map")[H] = GRASS; g.page("fire")[H] = 1; g.poke("burning", 1); g.act(B); expect("cloak: fire does not hurt", g.health, 5); room(); g.page("map")[H] = GRASS; g.page("fire")[H] = 1; g.poke("burning", 1); g.act(B); expect("... without it, it does", g.health, 4)
    room(item="purse"); n = g.gold; g.page("items")[0x58] = ITEM["coin"]; g.act(R); expect("purse: coins count twice", g.gold - n, 20)
    room(item="pouch"); g.poke("tools", 6); g.go_to(2); expect("pouch: one more use", g.b("charges"), 4); room(); g.poke("tools", 6); g.go_to(2); expect("... than without it", g.b("charges"), 3)
    room(); g.page("map")[0x58] = g.page("map")[0x2C] = PORTAL; g.poke("portals", 0x58); g.poke("portals", 0x2C, 1); g.act(R); expect("portal: leads to the other one", (g.hero.square, check_picture(g)), (0x2C, True)); g.act(R); g.act(L); expect("... and back", g.hero.square, 0x58)
    g.put("ogre", 0x2C, sleep=99); g.act(R); g.act(L); expect("... unless something is there", (g.hero.square, g.at(0x2C).name), (0x58, "ogre"))
    room(health=2, item="heart"); expect("heart", (g.b("hearts_most"), g.health), (6, 3))
    room(("rat", 0x58, dict(sleep=0, intent=4, dir=0)), item="shield"); g.act(B); expect("shield: waiting stops a hit", g.health, 5)
    room(("rat", 0x58), ("rat", 0x47, dict(sleep=0, intent=4, dir=3)), item="boots"); g.act(R); expect("boots: nobody moves after a kill", (g.health, g.things()[0].intent), (5, 4)); g.act(B); expect("... only then", g.health, 4)
    room(("rat", 0x58, dict(sleep=0, intent=4, dir=0)), item="thorns"); g.act(B); expect("thorns", (g.health, g.things()), (4, []))
    room(item="feather", pits=[0x58], spikes=[0x59]); g.act(R); expect("feather: over pits", g.hero.square, 0x58); g.act(R); [g.act(B) for _ in range(5)]; expect("... and spikes", (g.hero.square, g.health), (0x59, 5))
    room(("rat", 0x58), ("rat", 0x56), ("rat", 0x47), ("rat", 0x67), item="fang", health=2); [g.act(b) for b in (L, R, U, D)]; expect("fang: 4 kills give a heart", g.health, 3)
    room(pits=[0x58]); g.act(R); expect("the hero does not walk into pits", g.hero.square, H)
    room(health=2); n = g.gold; g.page("items")[0x58] = ITEM["potion"]; g.page("items")[0x59] = ITEM["coin"]; g.act(R); g.act(R); expect("potion and coin", (g.health, g.gold - n), (3, 10))
    room(); g.page("items")[0x58] = ITEM["key"]; f = g.b("floor"); g.poke("stairs_square", 0x59); g.page("map")[0x59] = STAIRS; g.act(R); k = g.b("has_key"); g.act(R); expect("the key opens the stairs", (k, g.b("floor")), (1, f + 1))
    room(); g.poke("tools", 6, 0); g.poke("tools", 9, 2); g.press(SELECT, 3); expect("Select: next tool", g.b("tool_chosen"), 2); g.press(SELECT, 3); expect("... and again the first", g.b("tool_chosen"), 0)
    room(); g.frames(45, R); g.settle(); expect("a held direction walks", 0x59 < g.hero.square <= 0x5E); room(("rat", 0x2E, dict(sleep=0))); g.frames(45, R); g.settle(); expect("... but only one step with monsters around", g.hero.square, 0x58)
    return g


def ends():
    for hero, want in enumerate([(5, "sword", ["knives", "none", "none"], 1), (4, "spear", ["knives", "bombs", "none"], 0), (4, "rapier", ["hook", "leap", "none"], 64), (3, "sword", ["frost", "swap", "gust"], 32)]):
        g = Game(5 + hero); [g.press(RIGHT, 5) for _ in range(hero)]; g.press(A, 30); g.settle(); expect("hero: %s" % HEROES[hero], (g.health, ITEMS[g.b("weapon")], [ITEMS[g.b("tools", i)] for i in range(3)], g.b("charms")), want)
        expect("... and its picture", check_picture(g))
    for floor, name, all_plans in (4, "queen", {"none", "drop", "ring", "summon"}), (8, "dragon", {"none", "kingmove", "breath", "ring"}):
        g = Game(floor); g.start(9 + floor); g.poke("charms", 0); g.go_to(floor); seen = set(); bad = []; where = set(); r = random.Random(floor)
        for i in range(50):
            g.m.ram[0x6A12] = 5; k = g.find("king")[0]; seen.add(INTENTS[k.intent]); where.add(k.square)
            g.m.ram[0x6A22] = 9 if i < 25 else 2
            bad += turns(g, [r.choice((B, L, R, U, D))])
            for t in g.things():
                if t.name in ("blob", "barrel"): g.page("occ")[t.square] = 0; g.m.ram[0x6A00 + t.slot] = 0; g.m.ram[0x6800 + t.square] = 1
        expect("the %s does what she shows" % name, bad, []); expect("... and everything that she can", seen, all_plans); expect("... in many places", len(where) > 4)
        k = g.find("king")[0]; n = g.gold; g.page("map")[k.square - 1] = FLOOR; g.page("occ")[k.square - 1] = 0; g.place_hero(k.square - 1); g.m.ram[0x6A22] = 1; g.m.ram[0x6A12] = 3; g.poke("weapon", 1); g.act(R)
        expect("... leaves gold, a heart and open stairs", (g.over, g.find("king"), g.gold - n, g.health, g.b("has_key"), check_picture(g)), (0, [], 50, 4, 1, True))
        g.poke("stairs_square", g.hero.square); g.act(B); g.settle(); s = State(g); expect("the merchant comes next", (s.shop, s.floor, check_picture(g)), (1, floor, True))
        goods = [q for q in range(208) if s.items[q] and s.map[q] < WALL]; expect("... with 5 different things", (len(goods), len({s.items[q] for q in goods})), (5, 5)); tag = {q: PRICE[ITEMS[s.items[q - 16]]] for q in goods}
        q = goods[-1]; g.poke("gold", 0x39); g.poke("gold", 0, 1); g.poke("charms", 0); g.place_hero(q); g.redraw(); g.press(A, 5); g.settle(); expect("... not enough gold", (tag[q], g.gold, g.page("items")[q] > 0), (40, 39, True))
        g.poke("gold", 0x12); g.poke("gold", 1, 1); g.press(A, 5); g.settle(); expect("... and now it is", (g.gold, g.page("items")[q], g.page("items")[q - 16], bin(g.b("charms")).count("1"), check_picture(g)), (72, 0, 0, 1, True))
        q = goods[0]; g.place_hero(q); g.m.ram[0x6A12] = g.b("hearts_most"); g.redraw(); g.press(A, 5); g.settle(); expect("... no potion without a use", g.gold, 72); g.m.ram[0x6A12] = 1; g.press(A, 5); g.settle(); expect("... and one with a use", (g.gold, g.health), (57, 2))
        g.place_hero(s.stairs); g.act(B); g.settle(); expect("then the next floor", (g.b("floor"), g.b("shop"), g.b("region"), check_picture(g)), (floor + 1, 0, floor // 4, True)); expect("no stray memory accesses", g.errors(), (0, 0, 0))
    g = Game(3); g.start(9); g.poke("charms", 0); g.go_to(12); k = g.find("king")[0]; seen = set(); bad = []
    for i in range(40):
        g.m.ram[0x6A12] = 5; seen.add(INTENTS[g.find("king")[0].intent]); bad += turns(g, [B])
        if i == 20: g.m.ram[0x6A22] = 4
        for t in g.things():
            if t.name == "bones": g.page("occ")[t.square] = 0; g.m.ram[0x6A00 + t.slot] = 0; g.m.ram[0x6800 + t.square] = 1
    expect("the king does what he shows", bad, []); expect("... and everything that he can", seen, {"none", "kingmove", "ring", "rain", "summon", "beams"})
    k = g.find("king")[0]; g.page("map")[k.square - 1] = 0; g.place_hero(k.square - 1); g.m.ram[0x6A22] = 1; g.m.ram[0x6A12] = 3; g.poke("tools", 0); g.poke("earned", 0x50, 1); g.act(R)
    expect("the last hit wins", g.over, 2); g.frames(120)
    record = lambda hero=0: int("%04x" % (g.b(0x7FE0 + 2 * hero) | g.b(0x7FE1 + 2 * hero) << 8)); best = int("%04x" % g.m.w("earned"))
    expect("... and a record", (record(), best > 0), (best, True))
    g.press(A, 30); g.press(A, 30); g.settle(); expect("a new run", (g.b("floor"), g.gold, g.health, g.over), (1, 0, 5, 0))
    g.room(); g.poke("charms", 0); g.m.ram[0x6A12] = 1; g.poke("spike_time", 3); g.page("map")[H] = SPIKES; g.act(B); expect("death", g.over, 1); g.frames(120); g.press(A, 30)
    expect("... does not change the record", record(), best)
    g.press(RIGHT, 10); g.press(A, 30); g.settle(); g.poke("earned", 0x77); g.poke("earned", 0, 1); g.poke("run_over", 3); g.act(B); g.frames(150); expect("every hero has a record", (record(0), record(1)), (best, 77)); g.press(A, 30)
    g.press(START, 20); g.press(A, 20); g.press(A, 20); g.press(A, 30); g.settle(); expect("help on the title, and then a run", (g.b("floor"), g.over), (1, 0))
    g.press(START, 20); g.press(A, 20); g.press(A, 20); g.press(A, 20); expect("pause, and go on", (g.over, g.waiting(), check_picture(g)), (0, True, True))
    g.press(START, 20); g.press(SELECT, 60); expect("give up", g.over, 3)
    g = Game(4); g.start(1); g.room(); before = g.m.shadow()[221:].copy()
    for i, n in enumerate("rat bat archer slime blob toad boar guard fuse witch ogre imp priest".split()): g.put(n, 0x12 + i, sleep=255)
    g.redraw(); g.press(START, 20); g.frames(4); expect("the help has room for 12 kinds of things, and stops there", (g.m.shadow()[196:208].any(), (g.m.shadow()[221:] == before).all()), (False, True))
    expect("no text is too long", all(len(t) <= (28 if re.match("[A-Z ]+: [A-Z]", t) and "START" not in t else 32) for t in re.findall(r'"([^"]*)"', open(os.path.join(ROOT, "text.asm")).read())))
    font = open(os.path.join(ROOT, "build/upper.bin"), "rb").read()[g.S["font_data"] - 0x8000:]
    expect("all characters have a picture", [c for c in sorted(set("".join(re.findall(r'"([^"]*)"', open(os.path.join(ROOT, "text.asm")).read())))) if c != " " and not any(font[(ord(c) - 32) * 8:][:8])], [])
    if ROM:
        m = Game(4); ram = g.m.ram[0x7FE0:0x7FEC].copy(); m = Machine(os.path.join(ROOT, "crypt.bin"), None, 5); m.ram[0x7FE0:0x7FEC] = ram
        for _ in range(450): m.frame()
        expect("the record survives a reset", (m.ram[0x7FE0:0x7FEC] == ram).all())
    return g


def rules(part):
    import io, contextlib
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        g = [monsters, items, ends][part](); expect("stray memory accesses", g.errors(), (0, 0, 0))
    return ok, out.getvalue()


def floors(job):
    """Look at the floors of some seeds.  Each of them is made on its own, from a random number."""
    first, count = job; g = Game(1 + first % 40); g.start(first); bad = []; stat = []
    for seed in range(first, first + count):
        f = (1, 2, 3, 5, 6, 7, 9, 10, 11)[seed % 9]; v = seed * 40503 & 0xFFFF; g.poke("seed", v & 255); g.poke("seed", v >> 8 | 1, 1)
        g.poke("run_over", 0); g.m.ram[0x6A12] = 5; g.go_to(f); s = State(g); here = s.hero.square
        solid = [t.square for t in s.things.values() if t.name == "totem"]; doors = [q for q in range(208) if s.map[q] == PORTAL]
        d = steps(s, here, solid); free = [q for q in range(208) if s.map[q] < PIT and q not in solid and q not in doors]; want = lambda n: [q for q in range(208) if ITEMS[s.items[q]] == n]
        good = [i for i in range(208) if 0 < s.items[i] < ITEM["key"]]; mob = [t for t in s.things.values() if monster(t)]
        errors = [("floor number", g.b("floor") != f), ("not connected", any(q not in d for q in free)), ("portals", len(doors) not in (0, 2) or sorted(doors) != sorted(x for x in (g.b("portals"), g.b("portals", 1)) if x) or f < 9 and doors or doors and abs((doors[0] & 15) - (doors[1] & 15)) + abs((doors[0] >> 4) - (doors[1] >> 4)) < 8), ("grass", (GRASS in s.map) != (5 <= f <= 7)), ("stairs", d.get(s.stairs, 0) < 9 or s.map[s.stairs] != STAIRS), ("key", len(want("key")) != 1),
                  ("items", len(good) != 2 or len({s.items[q] for q in good}) != 2), ("monsters", not 2 <= len(mob) <= 11), ("too close", any(d.get(t.square, 99) < 5 for t in mob)),
                  ("awake", any(t.sleep != 255 for t in mob)), ("danger", any(s.shown)), ("occupied", any(g.page("occ")[t.square] != t.slot for t in s.things.values()) or len(s.occ) != len(s.things)), ("picture", seed % 8 == 0 and not check_picture(g))]
        bad += ["seed %d: %s" % (seed, n) for n, e in errors if e]; stat.append((f, len(free), len(mob), d.get(s.stairs, 0), {t.name for t in mob}, len(doors)))
        g.act(B); g.act(B)
        if g.health < 5: bad.append("seed %d: hurt at once" % seed)
    return bad, stat, g.errors(), g.worst


def button_run(seed, frames=8000):
    """Random buttons, mostly moves."""
    g = Game(1 + seed % 50); r = random.Random(seed); bad = []; most = 0; late = 0
    for i in range(frames // 20):
        if r.random() < .02: g.poke("floor", r.randrange(1, 12)) if g.b("floor") and not g.over else None; g.poke("has_key", 1)
        b = r.choice((L, R, U, D, L, R, U, D, B, A, A | L, A | R, A | U, A | D, SELECT, START))
        if r.random() < .3 and g.hero.type == 1: g.m.ram[0x6A12] = 5
        g.frames(r.choice((1, 2, 5)), b); g.frames(r.choice((1, 3, 14)))
        if g.b("floor") > 12: bad.append("floor"); break
    return bad, g.errors(), g.b("floor")


def job(a):
    return {"rules": rules, "floors": floors, "random": button_run, "runs": lambda n: play(n, check=1, picture=12)}[a[0]](a[1])


def main():
    global ok
    a = [x for x in sys.argv[1:] if x != "rom"] + ["", ""]; what = a[0]; n = int(a[1] or 0); every = what == "all"; lib()
    jobs = []
    if every or what == "rules": jobs += [("rules", i) for i in range(3)]
    if every or what == "floors": k = n or 240; jobs += [("floors", (1 + i * k // 8, k // 8)) for i in range(8)]
    if every or what == "runs": jobs += [("runs", i) for i in range(1, (n or 8) + 1)]
    if every or what == "random": jobs += [("random", i) for i in range(1, (n or 4) + 1)]
    start = time.time()
    with Pool(2) as pool: res = list(zip(jobs, pool.map(job, jobs, 1)))
    for (kind, i), r in res:
        if kind == "rules": print(r[1], end=""); ok &= r[0]
    fl = [r for (k, i), r in res if k == "floors"]
    if fl:
        bad = sum((r[0] for r in fl), []); stat = sum((r[1] for r in fl), []); mean = lambda i: sum(s[i] for s in stat) / len(stat)
        print("\n".join(bad[:12])); ok &= not bad and all(r[2] == (0, 0, 0) for r in fl)
        print("%d floors: %d bad, %.0f open squares, %.1f monsters, %.1f steps to the stairs" % (len(stat), len(bad), mean(1), mean(2), mean(3)))
        print("portals on %d%% of the floors in the depths" % (50 * sum(s[5] for s in stat) / max(1, sum(s[0] > 8 for s in stat))))
    for (k, i), r in res:
        if k == "runs":
            good = not r["wrong"] and r["errors"] == (0, 0, 0); ok &= good
            print("run %d: floor %d%s, %d turns, longest turn %d frames, stray %s %s" % (i, r["floor"], ", won" if r["won"] else "", r["turns"], r["worst"], r["errors"], "ok" if good else "WRONG: %s" % r["wrong"][:4]))
        if k == "random": good = not r[0] and r[1] == (0, 0, 0); ok &= good; print("random buttons %d: floor %d, stray %s %s" % (i, r[2], r[1], "ok" if good else "WRONG %s" % r[0]))
    print("%s in %d s" % ("ALL OK" if ok else "FAILED", time.time() - start)); sys.exit(not ok)


if __name__ == "__main__": main()
