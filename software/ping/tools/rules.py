"""The parts "rules" and "caves" of test.py."""
import concurrent.futures, contextlib, io
import test
from test import *

QUIET, BUMP, PING, BOOM, HUNTERS, BUOYS, HATCHES = 7, 0, 1, 3, 4, 5, 6


def press(g, a, n=1, b=0): g.run(1, a, b); g.run(n)
def until(g, f, n=600, a=0, b=0):
    """Number of frames until f is true, or None."""
    for i in range(n):
        if f(): return i
        g.run(1, a, b)
def bubbles(g): return sum(int(v) > 0 for v in g.m.ram[g.S["bubbles"]:][:60:3])
def finish(g, name): expect(name + ": " + g.errors(), g.clean()); g.m.close()


def moving():
    g = Game(1); g.room(); x0 = g.pos(0)[0]
    g.run(50, RIGHT); x1 = g.pos(0)[0]; expect("It moves to the right", 15 < x1 - x0 < 27); expect("without bubbles", bubbles(g), 0)
    g.run(60, RIGHT); v = g.pos(0)[0]; g.run(20, RIGHT); expect("and becomes fast", 20 <= g.pos(0)[0] - v <= 24); expect("with bubbles", bubbles(g) > 2)
    g.run(150); x = g.pos(0)[0]; g.run(20); expect("It stops", g.pos(0)[0], x)
    until(g, lambda: g.rings(BUMP), 400, RIGHT); expect("The wall makes a ring", len(g.rings(BUMP)), 1); expect("where the wall is", 232 <= g.pos(0)[0] <= 236)
    g.run(200); g.put(0, SUB, 56, 136); g.run(30, UP | LEFT); x, y = g.pos(0); expect("Diagonally", x < 52 and y < 132)
    g.run(40, RIGHT); g.run(1); expect("It looks to the right", g.get(0, "LEFT"), 0); g.run(4, LEFT); expect("and to the left", g.get(0, "LEFT"), 1)
    finish(g, "Moving")


def pinging():
    g = Game(2); g.room([(7, 7), (3, 4)]); g.run(5); expect("It is dark", (g.light()[64:] & 127).sum(), 0)
    g.put(1, MINE, 88, 136); g.put(2, CRATE, 152, 136); g.put(3, CRATE, 56, 220)
    press(g, A, 1); expect("A ping", g.rings(PING), [0]); expect("is counted", g.m.w("pings"), 1); press(g, A, 5); expect("There is no second one yet", len(g.rings(PING)), 1)
    near = until(g, lambda: g.get(1, "SEEN")); far = until(g, lambda: g.get(3, "SEEN")); expect("The echo takes longer from far away", near < 20 < near + far < 55)
    g.run(40); light = g.light().reshape(32, 32); expect("The rock can be seen", light[17, 14] > 0); expect("but not the other side of it", light[17, 15], 0); expect("nor the crate behind it", g.get(2, "SEEN"), 0)
    g.set(1, "X", 100, 1); g.run(1); expect("The echo stays where it was", g.get(1, "SX"), 88)
    g.run(260); expect("All of it fades", ((g.light()[64:] & 127).sum(), g.get(1, "SEEN"), len(g.rings())), (0, 0, 0))
    press(g, A, 1); expect("The next ping", g.m.w("pings"), 2); g.run(100); finish(g, "Pings")


def torpedo():
    g = Game(3); g.room([(8, 8), (3, 4)]); g.put(1, MINE, 104, 136); press(g, B, 1); expect("A torpedo", (len(g.torpedoes()), g.m.b("torpedoes_left")), (1, 2))
    press(g, B, 1); expect("needs time to load", len(g.torpedoes()), 1)
    until(g, lambda: not g.type(1)); expect("It hits the mine, and both explode", (g.type(1), len(g.torpedoes()), len(g.rings(BOOM))), (0, 0, 2)); g.run(100)
    g.put(1, MINE, 88, 104); press(g, B | RIGHT | UP, 60); expect("It goes diagonally as well", g.type(1), 0); g.run(60)
    g.put(1, HUNTER, 56, 200); g.set(1, "STATE", 2); g.set(1, "TIMER", 200); s = g.m.w("score"); press(g, B | DOWN, 50); expect("A hunter is worth 250", (g.type(1), g.m.w("score") - s), (0, 250)); g.run(80)
    press(g, B, 40); expect("There are only 3", len(g.torpedoes()), 0)
    g.m.poke("torpedoes_left", 5); g.run(60); g.put(1, MINE, 120, 200); g.put(2, MINE, 128, 200); g.put(3, CRATE, 120, 192); g.put(4, MINE, 200, 200); g.put(0, SUB, 56, 200); press(g, B, 80)
    expect("An explosion reaches other mines, but no crates", [g.type(i) for i in (1, 2, 3, 4)], [0, 0, CRATE, MINE]); g.run(100); finish(g, "Torpedoes")


def dangers():
    g = Game(4); g.room(); g.put(1, MINE, 76, 136); g.put(2, MINE, 76, 220); until(g, lambda: not g.type(1), 100, RIGHT); g.run(1)
    expect("A mine costs a part of the hull", (g.m.b("hull"), g.get(0, "STATE") > 100), (2, True))
    g.put(1, MINE, *g.pos(0)); g.run(10); expect("but not twice at once", (g.type(1), g.m.b("hull")), (0, 2)); g.run(130)
    g.put(1, DRIFTER, 200, 104); y = []
    for _ in range(256): g.run(1); y.append(g.pos(1)[1])
    expect("A drifting mine moves by 16 pixels", (max(y) - min(y), y[-1]), (16, 104))
    g.m.poke("hull", 1); g.put(1, MINE, *g.pos(0)); g.run(3); expect("The last hit", (g.m.b("outcome"), g.type(0)), (2, 0))
    g.playing = False; g.run(150); expect("ends the game", g.m.b("objects"), 0); g.run(60); g.run(1, A); g.run(60); g.wait(True); expect("The next game starts in the same sector", (g.m.b("sector"), g.m.b("hull")), (0, 3))
    g.playing = True; g.room(); g.m.poke("air", 1); g.m.poke("air_frames", 3); g.run(5); expect("No air", g.m.b("outcome"), 3); finish(g, "Dangers")


def things():
    g = Game(5); g.room(); g.put(1, CRATE, 76, 136); g.put(2, HATCH, 120, 136); g.m.poke("air", 50); g.run(20); expect("The hatch is closed", len(g.rings()), 0)
    s = g.m.w("score"); until(g, lambda: not g.type(1), 100, RIGHT)
    expect("A crate", (g.m.b("crates"), g.m.b("torpedoes_left"), g.m.b("air") >= 64, g.m.w("score") - s), (1, 4, True, 100)); g.run(3); expect("The hatch tells where it is", (len(g.rings(HATCHES)), g.get(2, "SEEN") > 100), (1, True))
    g.m.poke("hull", 2); t = until(g, lambda: g.m.b("outcome"), 200, RIGHT); expect("and lets it out", g.m.b("outcome"), 1); a = g.m.b("air"); g.playing = False; g.run(70)
    expect("The next sector", (g.m.b("sector"), g.m.b("hull"), g.m.w("score") - s), (1, 3, 300 + 5 * a)); g.wait(); expect("has new things", len(g.find(HATCH)), 1)
    g.run(100); g.run(1, START); g.run(5); a, f = g.m.b("air"), g.m.b("air_frames"); x = g.pos(0); g.run(50, RIGHT); expect("Paused", (g.m.b("air"), g.m.b("air_frames"), g.pos(0)), (a, f, x))
    g.run(1, START); g.run(30); expect("It goes on", g.m.b("air_frames") != f); g.run(1, START); g.run(5); g.run(1, B); g.run(120); expect("B leaves the game", (g.type(0), g.m.b("music_on")), (0, 1))
    finish(g, "Things")


def hunters():
    wall = [(7, y) for y in range(1, 11)]
    g = Game(6); g.room(wall); g.put(1, HUNTER, 200, 72); g.run(60); expect("A hunter wanders", g.get(1, "STATE"), 0)
    press(g, A, 60); expect("but cannot hear a ping from too far", g.get(1, "STATE"), 0); g.put(1, HUNTER, 136, 104); g.run(40); press(g, A, 60); expect("A ping calls it", g.get(1, "STATE"), 1)
    g.m.poke("hunter_speed", 180); x, y = g.pos(0); g.put(0, SUB, 24, 40); t = until(g, lambda: g.get(1, "STATE") == 2, 1500); hx, hy = g.pos(1)
    expect("and it goes there, around the wall", t and abs(hx - x) < 9 and abs(hy - y) < 9); until(g, lambda: g.rings(HUNTERS), 100); expect("There, it pings", len(g.rings(HUNTERS)), 1)
    g.run(80); expect("It does not find anyone", (len(g.torpedoes()), g.get(1, "STATE")), (0, 0)); g.run(60)
    g.put(1, HUNTER, 120, 200); g.put(0, SUB, 56, 184); g.set(1, "STATE", 2); g.set(1, "TIMER", 41); t = until(g, lambda: g.torpedoes(), 100); expect("It fires when it finds the player", bool(t) and g.get(1, "STATE") == 1)
    until(g, lambda: g.m.b("hull") < 3, 120); expect("and hits", g.m.b("hull"), 2); g.run(200)
    g.room(); g.put(1, HUNTER, 120, 136); g.run(200, RIGHT); expect("It hears the fast engine", g.get(1, "STATE") or not g.type(1)); g.run(150)
    g.room(); g.put(1, HUNTER, 72, 40); g.put(2, BUOY, 72, 136); g.set(2, "TIMER", 5); g.run(40); expect("A buoy tells it where the player is", (g.get(0, "SEEN") > 0, g.get(1, "STATE")), (True, 1)); g.run(100)
    finish(g, "Hunters")


def records():
    g = Game(7); m = g.m; g.room(); m.poke("score", 200); m.poke("score", 3, 1); m.poke("air", 1); g.playing = False; g.run(300); expect("A record", m.w("record_score"), 968)
    g.run(1, A); g.run(60); m.poke("record_sector", 2); m.poke("sector", 0); m.poke("menu_line", 0); got = []
    for _ in range(4): g.run(1, RIGHT); g.run(3); got.append(m.b("sector"))
    expect("Every sector that was reached can be chosen", got, [1, 2, 0, 1]); g.run(1, LEFT); g.run(3); g.run(1, LEFT); g.run(3); expect("In the other direction", m.b("sector"), 2)
    got = []
    for _ in range(4): g.run(1, DOWN); g.run(3); got.append(m.b("menu_line"))
    expect("The lines of the menu", got, [1, 2, 3, 4]); g.run(1, DOWN); g.run(3); expect("and back to the first one", m.b("menu_line"), 0); m.poke("menu_line", 4); g.run(1, A); g.run(40); expect("Help", m.stat(4), 0); g.run(1, A); g.run(100); expect("and back", m.b("music_on"), 1); m.close()


def versus():
    g = Game(8, 0, True); m = g.m; expect("Two submarines, a buoy and four mines", [len(g.find(t)) for t in (SUB, BUOY, MINE)], [2, 1, 4])
    a, b = g.pos(0), g.pos(1); expect("in opposite places", (a[0] + b[0], a[1] + b[1]), (256, 272)); g.run(130); expect("They cannot be seen", (g.get(0, "IMAGE"), g.get(1, "IMAGE")), (0, 0))
    g.run(1, SELECT); g.run(2); at = [tuple(int(v) for v in m.ram[g.S["flashes"] + i * 8 + 2:][:2]) for i in range(4, 8)]
    expect("The fix shows four places", len(set(at)), 4); x, y = g.pos(0); expect("One of them is right", (x, y) in at); g.run(40)
    press(g, A, 2, A); expect("Both ping", (len(g.rings(PING)), len(g.rings(2))), (1, 1)); g.run(120)
    until(g, lambda: g.rings(BUOYS), 700); expect("The buoy pings", (len(g.rings(BUOYS)), m.b("air")), (1, 12)); g.run(100)

    def end(t=400):
        g.playing = False; until(g, lambda: m.b("end_timer") == 1, t); g.run(8); g.wait(); g.playing = True
    def duel(*hit):
        g.room(); g.put(0, SUB, 56, 136); g.put(1, SUB, 136, 136); g.run(5)
        if len(hit) == 2: g.set(1, "LEFT", 1); g.run(1, B, B)
        elif hit[0]: g.run(1, B)
        else: g.set(1, "LEFT", 1); g.run(1, 0, B)
        until(g, lambda: m.b("outcome"), 120); g.run(50)
    duel(1); expect("A torpedo hits player 2", (m.b("dead"), m.b("dead", 1)), (0, 1)); end(); expect("which is a point for player 1, and the second round", (m.b("wins"), m.b("wins", 1), m.b("score")), (1, 0, 2))
    duel(0); end(); expect("The other way around", (m.b("wins"), m.b("wins", 1)), (1, 1))
    g.room(); g.put(0, SUB, 56, 136); g.put(1, SUB, 200, 136); g.put(2, MINE, 56, 136); g.put(3, MINE, 200, 136); g.run(60); expect("Both are hit", (m.b("dead"), m.b("dead", 1)), (1, 1)); end(); expect("There is no point", (m.b("wins"), m.b("wins", 1)), (1, 1))
    duel(1); end(); duel(1); g.playing = False; g.run(300); expect("Three points win the match", m.b("wins"), 3); g.run(1, A); g.run(100); expect("Back to the title", m.b("hunt"), 0)
    finish(g, "Hunt")


def serpents():
    g = Game(9); m = g.m; g.room(); m.poke("serpent_speed", 110)
    def snake(x, y):
        g.put(1, SERPENT, x, y)
        for i in 2, 3, 4: g.put(i, BODY, x, y)
    def parts(): return [g.pos(i) for i in range(1, 5) if g.type(i)]
    def far(p, q): return abs(p[0] - q[0]) + abs(p[1] - q[1])
    snake(200, 72); g.run(400); gaps = [far(p, q) for p, q in zip(parts(), parts()[1:])]; expect("A serpent swims in a row", len(gaps) == 3 and max(gaps) <= 18, True)
    at = []
    for _ in range(300): g.run(1); at.append(parts())
    f = m.ram[0x6000:0x60F0].reshape(15, 16); expect("and never through rocks", all(f[y - 16 >> 4, x >> 4] != 255 for p in at for x, y in p))
    expect("It can be seen only after a ping", [g.get(i, "SEEN") for i in range(1, 5)], [0] * 4)
    for i in range(1, 5): g.put(i, 0, 8, 24)
    snake(120, 136); press(g, A, 60); expect("It goes to a ping", g.get(1, "STATE"), 1); expect("which also shows it", g.get(1, "SEEN") > 60)
    until(g, lambda: m.b("hull") < 3, 400); expect("and bites", m.b("hull"), 2); expect("but lives on", g.type(1), SERPENT); g.run(130)
    for i in range(1, 5): g.put(i, 0, 8, 24)
    # In a tunnel, or it could swim out of the way.
    g.room([(x, y) for x in range(1, 15) for y in (6, 8)]); g.set(0, "STATE", 120); s = m.w("score"); left = []
    for _ in range(4):
        for i in range(1, 5):
            if g.type(i) or not left: g.put(i, SERPENT if i == 1 else BODY, 120, 136)
        m.poke("torpedoes_left", 3); g.set(0, "LOAD", 0); g.set(0, "LEFT", 0); press(g, B, 70); left.append(len(parts()))
    expect("Every torpedo costs it its last part", (left, m.w("score") - s), ([3, 2, 1, 0], 800)); g.run(60)
    g.put(0, SUB, 56, 136); g.put(1, CRATE, 56, 136); g.put(2, SERPENT, 200, 200); g.run(5); expect("It is no crate", (m.b("crates"), g.type(2)), (1, SERPENT)); finish(g, "Serpents")


def listening():
    g = Game(10); m = g.m; g.playing = False; g.run(1, START); g.run(5); g.run(1, B); g.run(120); m.poke("menu_line", 3); g.run(1, A); g.run(40); g.run(1, UP); g.run(3); expect("The last sound", m.b("listen_line"), 12)
    g.run(1, A); g.run(3); expect("is the alarm", m.b("sfx_number"), 11); g.run(40); heard = []; g.run(1, DOWN); g.run(3)
    for i in range(10):
        for key in A, B:
            n = []; g.run(1, key)
            for _ in range(140): g.run(1); n.append(m.w("echo_period") if m.b("echo_left") else 0)
            heard.append((next(k for k, v in enumerate(n) if v), max(n)))
        g.run(1, DOWN); g.run(3)
    expect("Every echo is later when it is far", all(a[0] + 30 < b[0] for a, b in zip(heard[::2], heard[1::2]))); expect("and lower", all(a[1] < b[1] for a, b in zip(heard[::2], heard[1::2])))
    g.run(1, A); beats = 0
    for _ in range(120): g.run(1); beats += m.b("throb_left") == 3
    expect("The engine", beats, 3); g.run(1, START); g.run(100); expect("Back to the title", m.b("music_on"), 1); expect("No picture errors", (m.glitches, m.bad_accesses, m.stat(5)), (0, 0, 0)); m.close()


def computer():
    g = Game(11, 0, True, 2); m = g.m; x, y = g.pos(1); far = 0
    for _ in range(300): g.run(1); far = max(far, abs(g.pos(1)[0] - x) + abs(g.pos(1)[1] - y))
    expect("The computer moves", far > 20); g.run(1, 0, 255 - START); g.run(2); expect("and the controller of player 2 does nothing", m.b("inputs", 1) & 0x30, 0); finish(g, "Computer")
    g = Game(12, 0, True, 2); m = g.m
    def face(level):
        g.room(); g.put(0, SUB, 56, 136); g.put(1, SUB, 136, 136); m.poke("rival_next", 0x78); m.poke("rival_age", 255); m.poke("rival_delay", 0)
        m.poke("noise_tile", 0); m.poke("rival_wait", 255); m.poke("rival_wait", 9, 1)
        for i, v in enumerate(upper(g.S, "rival_skills", 15).reshape(3, 5)[level - 1]): m.poke("rival_skill", v, i)
    face(2); g.run(60); expect("It does not know where a silent player is", (m.b("rival_age"), len(g.torpedoes())), (255, 0))
    late = []
    finish(g, "Silence")
    for level in 1, 2, 3: g = Game(12 + level, 0, True, level); m = g.m; face(level); g.run(1, A); late.append(until(g, lambda: g.torpedoes(), 200)); finish(g, "Strength %d" % level)
    g = Game(16, 0, True, 3); m = g.m
    expect("A ping tells it, and the stronger ones are faster", None not in late and late == sorted(late, reverse=True) and late[2] < 25, True)
    face(3); g.run(1, B | RIGHT); g.run(1); y = g.pos(1)[1]; until(g, lambda: not g.torpedoes(), 100); expect("The strongest one avoids a torpedo", m.b("dead", 1), 0)
    finish(g, "Dodging")


def way(free, start, goal):
    """The tiles to the goal."""
    back, todo = {start: None}, [start]
    for p in todo:
        for q in (p[0] + 1, p[1]), (p[0] - 1, p[1]), (p[0], p[1] + 1), (p[0], p[1] - 1):
            if q not in back and (q in free or q == goal): back[q] = p; todo.append(q)
    if goal not in back: return None
    path = [goal]
    while back[path[-1]]: path.append(back[path[-1]])
    return path[::-1]


def sector(n):
    """A player who knows the cave gets everything, and leaves.  Nobody disturbs them."""
    g = Game(n + 1, n); m = g.m; f = m.ram[0x6000:0x60F0].reshape(15, 16); tile = lambda i: (g.pos(i)[0] >> 4, g.pos(i)[1] - 16 >> 4)
    free = {(x, y) for y in range(15) for x in range(16) if f[y, x] != 255}; expect("Sector %d: everything is in the water" % (n + 1), all(tile(i) in free for i in range(16) if g.type(i)))
    for i in g.find(MINE): free.discard(tile(i))
    for i in g.find(DRIFTER): x, y = tile(i); free -= {(x, y), (x, y + 1)}
    for i in g.find(HUNTER) + g.find(BUOY) + g.find(SERPENT) + g.find(BODY): g.set(i, "TYPE", 0)
    def go(i):
        for x, y in way(free, tile(0), tile(i)) or []:
            for _ in range(200):
                if not g.type(i) or m.b("outcome"): return
                # Where it stops without the engine.
                vx, vy = (((g.get(0, k) | m.b(g.o(0, k), 1) << 8) + 0x8000 & 0xFFFF) - 0x8000 for k in ("VX", "VY"))
                dx, dy = x * 16 + 8 - g.pos(0)[0] - vx / 24, y * 16 + 24 - g.pos(0)[1] - vy / 24
                if abs(dx) < 3 and abs(dy) < 3 and abs(vx) + abs(vy) < 60: break
                g.run(1, (RIGHT if dx > 2 else LEFT if dx < -2 else 0) | (DOWN if dy > 2 else UP if dy < -2 else 0))
    while g.find(CRATE) and m.b("air"):
        left = len(g.find(CRATE)); go(min(g.find(CRATE), key=lambda i: len(way(free, tile(0), tile(i)) or [0] * 999)))
        if len(g.find(CRATE)) == left: break
    go(g.find(HATCH)[0]); expect("Sector %d: way out, %d s of air, hull %d" % (n + 1, m.b("air"), m.b("hull")), (m.b("outcome"), m.b("hull")), (1, 3)); finish(g, "Sector %d" % (n + 1))


def arenas():
    seen = {}
    for seed in range(40):
        g = Game(seed * 37 + 1, 0, True); f = g.m.ram[0x6000:0x60F0].reshape(15, 16); key = f.tobytes(); o = np.unpackbits(g.outline(), bitorder="little").reshape(256, 256)[16:]
        if key not in seen: seen[key] = (o == o[::-1]).all() and (o == o[:, ::-1]).all() and bool(way({(x, y) for y in range(15) for x in range(16) if f[y, x] != 255}, *[(g.pos(i)[0] >> 4, g.pos(i)[1] - 16 >> 4) for i in (0, 1)]))
        g.m.close()
        if len(seen) == 8: break
    expect("All 8 arenas are symmetric, with a way between the players", (len(seen), all(seen.values())), (8, True))


SECTORS = 16
RULES = moving, pinging, torpedo, dangers, things, hunters, records, versus, serpents, listening, computer
def one(mode, i):
    """Part i, in a process of its own."""
    text = io.StringIO(); test.ok = True
    with contextlib.redirect_stdout(text): RULES[i]() if mode == "rules" else sector(i) if i < SECTORS else arenas()
    return text.getvalue(), test.ok


def run(mode):
    lib()
    with concurrent.futures.ProcessPoolExecutor(PROCESSES) as pool:
        for text, ok in pool.map(one, [mode] * 99, range(len(RULES) if mode == "rules" else SECTORS + 1)): print(text, end="", flush=True); test.ok &= ok
    print("ALL OK" if test.ok else "FAILED")
