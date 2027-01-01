"""Automated tests for HULL DOWN, in the headless machine model of the library.

  python tools/test.py math             Projection and clipping, compared with exact results
  python tools/test.py hills            The edges of a hill from random places, compared with exact results
  python tools/test.py cover            Tanks behind hills are not visible, also where the lines of a hill end
  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py missions         The same for the goals of the campaign, the map, and the briefings
  python tools/test.py random [seeds]   Random buttons
  python tools/test.py bot [seeds]      A simple player in the endless waves, and the number of pictures per second
  python tools/test.py campaign [seeds] The same in all missions
  Without a name, all of them run, two at the same time.

In every frame, the screen is compared with the picture that should be there, and disturbed
frames, stray memory accesses and writes to the program are counted.
"""
import functools, random, subprocess, sys, threading
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from play import *
from bot import Bot

ok = True


def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-58s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)), flush=True)


class Game:
    """A machine that is checked all the time."""
    def __init__(s, seed=1, mission=0):
        s.m = begin(seed, mission); s.checks = s.glitches = 0; s.times = []; s.wait = 0; s.before = s.m.b("picture")
        s.demo = s.changed = s.n = 0; s.wrong = []

    def run(s, n=1, keys=0):
        for _ in range(n):
            s.m.frame(keys(s.m) if callable(keys) else keys); s.check()

    def check(s):
        m = s.m
        s.glitches += m.glitches; s.wait += 1
        p = m.b("picture")
        if p != s.before: s.before = p; s.times.append(s.wait); s.wait = 0
        if m.b("static"): s.changed = 0; return         # The map or a briefing
        if m.b("show"): return                          # Not finished yet.
        demo = m.b("demo"); s.changed = s.changed + 1 if demo == s.demo else 0; s.demo = demo
        # The screen is being cleared for some frames before and after demo changes.
        s.n += 1
        if not s.changed: s.wrong = [n for n in s.wrong if n < s.n - 15]
        if s.changed < 15: return
        s.checks += 1; same = False
        for a in p, p ^ 0x20:
            a = a * 256
            same |= all((m.vram[lo:hi] == m.ram[a + lo:a + hi])[mask].all() for lo, hi, mask in PARTS[:2 - demo])
        if demo and m.b("queue_head") == m.b("queue_tail"): same &= (m.vram[TEXT] == title_text()).all()    # It is where the radar was.
        if not same: s.wrong.append(s.n)

    def errors(s): return dict(pictures=len(s.wrong), glitches=s.glitches, stray=s.m.stat(4), code=s.m.stat(5))
    def clean(s): return not any(s.errors().values())
    def w(s, name): return s.m.w(name)
    def b(s, name): return s.m.b(name)
    def setw(s, name, v, off=0): v = int(v); s.m.poke(name, v & 255, off); s.m.poke(name, v >> 8 & 255, off + 1)

    # Situations.  Positions are in units of the world, and the player is at (30000, 30000).
    def field(s, *hills):
        """No tanks, and only these hills: (x, z, length, width, along z), from the player."""
        m = s.m
        m.ram[m.sym["enemies"]:m.sym["zoom"]] = 0; m.ram[m.sym["hills"]:][:128] = 0
        s.place(0, 0)
        for x, z, l, w, along in hills:
            x += 30000; z += 30000; a = m.sym["hills"] + ((x >> 14 & 3) + (z >> 14 & 3) * 4) * 8
            m.ram[a:a + 8] = [l, w, x & 255, x >> 8, z & 255, z >> 8, along, 0]
        m.poke("to_come", 1); m.poke("spawn_time", 255); m.poke("armour", 8); m.poke("reload", 0); s.setw("score", 0)
        s.run(12)

    def place(s, x, z, heading=0): s.setw("cam_x", 30000 + x); s.setw("cam_z", 30000 + z); s.setw("cam_heading", heading * 65536 / 360); s.m.poke("speed", 0)

    def tank(s, x, z, heading=0, kind="tank", state=5, i=0, health=3, turret=180, cover=0):
        a = s.m.sym["enemies"] + i * E_SIZE; s.m.ram[a:a + E_SIZE] = 0
        for off, v in (2, 30000 + x), (4, 30000 + z), (6, heading * 65536 / 360), (8, turret * 65536 / 360), (14, s.m.sym["kind_" + kind]), (32, heading * 65536 / 360): s.setw(a, v, off)
        s.m.poke(a, 1, 16)                                     # One step, to find the ground.
        s.m.poke(a, health, 17); s.m.poke(a, cover, 29); s.m.poke(a, state)
        return a

    def hold(s, a):
        """Keys for run: nothing, but the tank at a does not shoot or go away."""
        def keys(m): m.poke(a, 200, 18); m.poke(a, 200, 19); return 0
        return keys

    def shoot(s, a, keys=A):
        """Shoot, and wait for the shell.  How much health did the tank at a lose?"""
        before = s.m.b(a, 17); s.m.poke("reload", 0); hold = s.hold(a)
        s.run(2, lambda m: hold(m) | keys); s.run(75, hold)
        return before - s.m.b(a, 17)


TEXT = slice(0x1100, 0x1D00)                            # Everything below the window


@functools.lru_cache(None)
def title_text():
    """What is below the window in the first title after power-up."""
    m = new()
    for _ in range(100): m.frame()
    return m.vram[TEXT].copy()


def parts():
    """The bytes of the picture: the window, and the radar without its frame."""
    window = np.ones(128 * 32, bool); radar = np.zeros((56, 32), bool); radar[:, 12:20] = True
    return [(0x100, 0x1100, window), (0x1200, 0x1900, radar.ravel())]
PARTS = parts()


def rules():
    g = Game()
    g.run(20); expect("the first wave", (g.b("wave"), g.b("enemies_left"), g.b("armour")), (1, 1, 8))
    # Driving
    g.field(); z = g.w("cam_z"); g.run(200, UP); d = signed(g.w("cam_z") - z); expect("drive 200 frames", 7000 < d < 8000); expect("... at full speed", g.b("speed"), 42)
    g.run(60); z = g.w("cam_z"); g.run(20); expect("stop", (g.b("speed"), g.w("cam_z")), (0, z))
    g.run(100, DOWN); expect("back", signed(g.w("cam_z") - z) < -2000)
    g.field((0, 9000, 110, 100, 0)); far = []
    for load in 0, 1:
        g.field((0, 9000, 110, 100, 0)) if load else g.field()
        if load: [g.tank(i * 900 - 900, 4500, 90, "heavy", 2, i, 9) for i in range(3)]
        g.place(0, -2000); g.times = []; g.run(100, UP); g.run(50); far.append((signed(g.w("cam_z") - 30000), sum(g.times) / len(g.times)))
    # The buttons are read once per picture, which is up to 5 steps of 42.
    expect("the same way at a lower picture rate", (abs(far[0][0] - far[1][0]) <= 210, far[1][1] > far[0][1] + .3), (True, True))
    g.field(); g.run(100, RIGHT); right = signed(g.w("cam_heading")); g.field(); g.run(100, LEFT); left = signed(g.w("cam_heading"))
    expect("turn", (15000 < right < 30000, abs(right + left) < 600), (True, True))
    g.field(); g.run(100, RIGHT | B); expect("turn slowly with B", 3000 < signed(g.w("cam_heading")) < right / 2)
    g.field((0, 6000, 110, 100, 0)); g.place(0, 6000); g.run(3); expect("on a ridge", abs(g.w("cam_y") - 864 - 1600) < 8)
    g.place(0, 4400); g.run(3); expect("... and halfway up", abs(g.w("cam_y") - 864 - 800) < 8)
    g.field(); a = g.tank(0, 2200, 90); hold = g.hold(a); g.run(150, lambda m: hold(m) | UP); expect("a tank is in the way", 600 < enemies(g.m)[0].distance < 1100)
    # Shooting
    g.field(); a = g.tank(0, 6000, 90); g.run(10, g.hold(a)); expect("aim", (g.b("aim_state"), 64 <= g.b("aim_row") <= 76), (2, True))
    expect("hit the hull", g.shoot(a), 2)
    g.m.poke("reload", 0); g.run(1, A); g.run(3); n = g.b("reload"); expect("reload", 100 < n < 120); g.run(1, A); g.run(n + 2); expect("... and it is loaded", g.b("reload"), 0)
    lost = 0                                            # Short taps at any time, at a low picture rate
    for n in range(24):
        if not n % 6: g.field((0, 9000, 110, 100, 0)); load = [g.tank(i * 900 - 900, 4500, 90, "heavy", i=i, health=250) for i in range(3)]
        hold = lambda m: [g.hold(a)(m) for a in load][0]
        g.run(20 + n % 5, hold); g.m.poke("reload", 0); g.run(1, lambda m: hold(m) | A); g.run(8, hold); lost += not g.b("reload")
    expect("no tap on A is lost", lost, 0)
    g.m.poke("reload", 40); g.run(2, A); g.run(60); expect("... but one while it reloads does not count", g.b("reload"), 0)
    for d in 2500, 9000, 15000:
        for keys in A, A | B:
            g.field(); a = g.tank(0, d, 90); g.run(8, g.hold(a)); g.run(4, lambda m: g.hold(a)(m) | keys & B); expect("hit at %d m%s" % (d / 160, ", with B" * (keys > A)), g.shoot(a, keys) > 0)
    g.field(); a = g.tank(1500, 6000, 90); g.run(8, g.hold(a)); expect("miss to the side", g.shoot(a), 0)
    g.field((0, 6000, 110, 100, 0)); a = g.tank(0, 9500, 90); g.run(8, g.hold(a)); expect("hidden behind a ridge", (g.b("aim_state"), g.shoot(a)), (0, 0))
    # Two hills: each tank is behind its own ridge.
    g.field((0, 1500, 110, 100, 0)); g.place(0, 0); a = g.tank(0, 12000, 90); g.run(10, g.hold(a)); up = g.b("cover_class")
    seen = []
    for z in range(-2000, 1600, 100): g.place(0, z); g.run(8, g.hold(a)); seen.append(g.b("cover_class"))
    expect("driving up to a ridge: hidden, hull down, visible", (seen == sorted(seen, reverse=True), sorted(set(seen))), (True, [0, 1, 2]))
    down = [z for z, c in zip(range(-2000, 1600, 100), seen) if c == 1]; expect("... hull down for more than 2 m", len(down) >= 4)
    g.place(0, down[len(down) // 2]); g.run(10, g.hold(a)); expect("hull down: aim over the ridge", g.b("aim_state"), 2)
    g.m.poke(a, 1, 17); g.setw("score", 0); g.shoot(a); expect("a tank that is destroyed from cover counts twice", (g.m.b(a), g.w("score")), (7, 4))
    g.run(80, g.hold(a)); expect("... and is gone", g.m.b(a), 0)
    g.field(); a = g.tank(0, 6000, 90, health=2); g.run(8, g.hold(a)); g.shoot(a); expect("in the open, it counts once", g.w("score"), 2)
    for kind in "scout", "heavy", "hunter":
        g.field(); a = g.tank(0, 7000, 90, kind); g.run(8, g.hold(a)); expect("hit a " + kind, g.shoot(a) > 0)
    # Enemies
    hurt = Counter(); warned = 0
    for i in range(20):                                 # About half of them hit.
        g.field(); g.tank(0, 6000, 180)
        for _ in range(110): g.run(); warned |= g.b("warning") == 0
        g.run(40); hurt[8 - g.b("armour")] += 1
    expect("an enemy ahead warns and hits", (warned, 3 <= 20 - hurt[0] <= 17), (1, True))
    for side, n in (1, 1), (-1, 3): g.field(); g.tank(6000 * side, 0, 0, turret=-90 * side); g.run(60); expect("the warning from the %s" % ("right" if side > 0 else "left"), g.b("warning"), n)
    g.field((0, 1500, 110, 100, 0)); g.place(0, down[len(down) // 2]); lost = []
    for i in range(8): g.m.poke("armour", 8); g.place(0, down[len(down) // 2]); g.tank(0, 9000, 180); g.run(160); lost.append(8 - g.b("armour"))
    expect("hull down, a hit does less damage", max(lost) <= 2 and sum(lost) < 8)
    g.field((0, 6000, 110, 100, 0)); g.place(0, -4000); a = g.tank(0, 9000, 180, state=2, cover=2); g.m.poke(a, 20, 18); states = set()
    for _ in range(1000): g.run(); states.add(g.m.b(a)); g.m.poke("armour", 8)
    expect("an enemy behind a ridge: wait, peek, stand, back", {2, 3, 5, 4} <= states)
    # The end
    g = Game(3); g.field(); g.m.poke("armour", 1); g.setw("score", 0x1234); g.tank(0, 3000, 180, "hunter"); n = 0
    while g.b("armour") and n < 3000: g.run(); n += 1
    expect("destroyed", g.b("armour"), 0); g.run(200); expect("a new record", g.w("best"), 0x1234); expect("the title comes back", (g.run(300), g.run(2, A), g.run(100), g.b("demo"))[3], 1)
    other = new(5, record=g.m.ram[0x3E00:0x3E04].copy()); [other.frame() for _ in range(40)]; expect("the record survives a reset", other.w("best"), 0x1234)
    g = Game(2); g.field(); g.run(3, START); x = g.w("cam_heading"); g.run(50, RIGHT); expect("pause", g.w("cam_heading"), x)
    g.run(3, START); g.run(50, RIGHT); expect("go on", g.w("cam_heading") != x)
    g.run(3); g.run(3, START); g.run(5); g.run(3, B); g.run(60); expect("leave the game", g.b("demo"), 1)
    for n in range(6):                                  # The radar must not leave holes in the title.
        g = Game(n + 1); bot = Bot(); g.run(30 + 150 * n, bot.act); g.run(4, START)
        while g.b("presses") or not g.b("message_time"): g.run()    # It waits for the end of a break.
        g.run(12); g.run(4, B); g.run(120)
        holes = int((g.m.vram[TEXT] != title_text()).sum()); errors = g.errors()["pictures"]
        if holes or errors or not g.b("demo"): break
    expect("the text of the title after a game", (g.b("demo"), holes, errors), (1, 0, 0))
    # The next wave
    g = Game(4); a = g.tank(0, 5000, 90, health=1); g.place(0, 0); g.m.poke("to_come", 0); g.m.ram[g.m.sym["hills"]:][:128] = 0; g.m.poke("armour", 3); g.run(8, g.hold(a)); g.shoot(a); g.run(150)
    expect("all clear: armour, and the next wave", (g.b("armour"), g.b("wave"), g.b("enemies_left")), (6, 2, 2))
    expect("no errors on the screen", g.errors(), dict(pictures=0, glitches=0, stray=0, code=0))


# --- Campaign ---------------------------------------------------------------------

def missions():
    def fresh(number, keep=False):
        """A mission without enemies and hills, and without its building unless keep is set."""
        g = Game(1, number); m = g.m; site = m.ram[m.sym["site"]:][:E_SIZE].copy(); goal = g.b("goal")
        m.poke("goal", 0); g.field(); m.poke("most", 0)
        if keep: m.ram[m.sym["site"]:][:E_SIZE] = site; g.place(0, 0); [g.setw("site", 30000 + v, o) for v, o in ((0, 2), (4000, 4))]
        m.poke("goal", goal); g.run(8)
        return g
    site = lambda g: g.m.sym["site"]
    state = lambda g: g.m.b(site(g)); health = lambda g: g.m.b(site(g), 17); over = lambda g: g.b("sight") == 1
    # What is there at the start
    for k in range(1, 11):
        g = Game(1, k); m = g.m; n = m.b("enemies_left"); guns = [e for e in enemies(m) if e.kind == m.sym["kind_gun"]]
        g.run(20); good = g.b("mission") == k and g.b("armour") == 8 and not over(g) and (state(g) == 6) == (k in (3, 4, 7, 9, 10)) and len(guns) == {5: 3, 7: 2}.get(k, 0)
        g.run(4, SELECT); g.run(40); good &= g.b("static") == 1; g.run(4, SELECT); g.run(60); good &= g.b("static") == 0
        expect("task %d: the start, and the map" % k, (good, g.clean()), (True, True))
    # Nobody is left
    g = Game(1, 1); g.field(); g.m.poke("to_come", 0); g.run(20); expect("all enemies are gone: won", over(g)); g.run(300)
    expect("... and the next task", (g.b("mission"), g.b("reached"), g.b("static")), (2, 2, 1))
    other = new(5, record=g.m.ram[0x3E00:0x3E06].copy()); [other.frame() for _ in range(40)]; expect("a reset keeps the last task", other.b("reached"), 2)
    other = new(5, record=[1, 2, 3, 4, 5, 6]); [other.frame() for _ in range(40)]; expect("... but not if the memory has changed", (other.b("reached"), other.w("best")), (1, 0))
    # A convoy
    g = fresh(2); m = g.m; a = g.tank(0, 6000, 90, "truck", 1); aims = set()
    g.setw(a, 30000 + 6000, 21); g.setw(a, 30000 + 6000, 23); x = m.w(a + 2)
    for _ in range(200): g.run(); aims.add(m.b(a, 20))
    expect("a truck drives, and does not aim", (m.w(a + 2) - x > 2000, aims), (True, {0})); g.run(300)
    expect("it gets away", (m.b(a), g.b("goal_done"), over(g)), (0, 1, False))
    a = g.tank(0, 6000, 90, "truck", 1); g.setw(a, 30000, 21); g.setw(a, 36000, 23); g.run(10); expect("the second one is too much", (g.b("goal_done"), over(g)), (2, True))
    g.run(300); expect("... lost, and the same task again", g.b("mission"), 2); g.run(4, A); g.run(60); expect("... with a briefing", (g.b("static"), g.b("goal_done"), g.b("armour")), (1, 0, 8))
    g = fresh(2); a = g.tank(0, 5000, 90, "truck", 5, health=1); g.run(8, g.hold(a)); expect("a truck can be hit", g.shoot(a) > 0)
    # The station
    g = fresh(3, True); expect("the gun does not aim at the station", g.b("aim_state"), 0); n = health(g); g.shoot(site(g)); expect("... and cannot damage it", (health(g), state(g)), (n, 6))
    g = fresh(3, True); g.place(0, -20000); a = g.tank(5000, 6000, 180); seen = set(); m = g.m
    for _ in range(1500): g.run(); m.poke("armour", 8); seen.add(m.b(a, 1)); seen.add(10 + g.b("warning"))
    expect("a tank that does not see the player attacks the station", (1 in seen, 10 <= health(g) < 23, g.b("armour")), (True, True, 8))
    expect("... without a warning", {s for s in seen if s >= 10}, {265})
    m.poke(site(g), 1, 17); n = 0
    while not over(g) and n < 1000: g.run(); m.poke("armour", 8); n += 1
    expect("the station is lost", (over(g), state(g) != 6), (True, True))
    # Masts
    g = fresh(4); m = g.m; m.poke(site(g), 6); g.setw(site(g), m.sym["kind_post"], 14); g.setw(site(g), 30000, 2); g.setw(site(g), 31000, 4)
    g.run(60); expect("reading a mast takes time", (g.b("scan_time") > 30, g.b("goal_done")), (True, 0))
    g.place(0, 4000); g.run(4); expect("... and starts again after leaving", g.b("scan_time"), 0); g.place(0, 0); g.run(125); expect("... and then it is done", g.b("goal_done"), 1)
    for n in 1, 2: g.setw("cam_x", m.w(site(g), 2) + 900); g.setw("cam_z", m.w(site(g), 4)); g.run(130)
    expect("the third one: won", (g.b("goal_done"), over(g)), (3, True))
    # The depot
    g = fresh(7, True); g.run(10); expect("the gun aims at the depot", g.b("aim_state"), 2); n = health(g); g.m.poke("reload", 0); g.run(2, A); g.run(75); expect("... and damages it", (n, health(g)), (16, 14))
    g.m.poke(site(g), 1, 17); g.m.poke("reload", 0); g.run(2, A); g.run(40); expect("it is destroyed: won", over(g)); g.run(250); expect("... and the next task", g.b("mission"), 8)
    # Fog
    for fog, far, near in (6, 0, 2), (1, 2, 2):
        g = fresh(fog); g.m.poke("goal", 0); a = g.tank(0, 9000, 90); g.run(10, g.hold(a)); got = g.b("aim_state"); g.field(); a = g.tank(0, 6000, 90); g.run(10, g.hold(a))
        expect("a tank at 56 and at 37 m, %s fog" % ("in" if fog == 6 else "without"), (got, g.b("aim_state")), (far, near))
    g = fresh(6); a = g.tank(0, 9000, 180); m = g.m; aims = set()
    for _ in range(60): m.poke(a, 100, 18); g.run(); aims.add(m.b(a, 20))
    expect("... which does not see the player either", aims, {0})
    # Guns
    g = fresh(5); a = g.tank(0, 7000, 0, "gun"); m = g.m; place = m.w(a + 2), m.w(a + 4); hurt = False
    for _ in range(700): g.run(); hurt |= m.b("armour") < 8
    expect("a gun shoots, but does not move", (hurt, (m.w(a + 2), m.w(a + 4)) == place), (True, True))
    # The end
    g = Game(1, 10); g.m.poke(site(g), 0); g.run(400); expect("the end of the campaign", (g.b("static"), g.b("mission"), g.b("music_on")), (1, 10, 1)); g.run(4, A); g.run(60); expect("... and back to the title", (g.b("demo"), g.b("static"), g.b("reached")), (1, 0, 10))
    g = Game(1); g.run(4, START); g.run(20); g.run(4, B); g.run(100); m = g.m      # The menu
    for k in RIGHT, LEFT, UP, DOWN, DOWN: g.run(4, k); g.run(8)
    expect("the title: no task that has not been reached", (g.b("mission"), g.b("choice")), (1, 1))
    m.poke("reached", 3); g.run(4, UP); g.run(8); [(g.run(4, RIGHT), g.run(8)) for _ in range(5)]; expect("... but all others", (g.b("mission"), g.b("choice")), (3, 0))


# --- Projection and clipping ------------------------------------------------------

CALL = 0x3300                                           # Free memory, for a program that calls routines.


class Routines:
    """Calls routines of the game: an empty picture, and then the addresses in the list."""
    def __init__(s):
        y = load_symbols(SYM); w = lambda a: [a & 255, a >> 8]; code = []
        loop = CALL; code += [0x3A] + w(CALL + 0xF0) + [0xB7, 0x28, 0xFA, 0xCD] + w(y["begin_picture"]) + [0x3A] + w(CALL + 0xF1) + [0x21] + w(CALL + 0x80) + [0xE5, 0x2A] + w(CALL + 0xF2) + [0xE9]
        code = code + [0] * (0x80 - len(code)) + [0xCD] + w(y["end_picture"]) + [0xAF, 0x32] + w(CALL + 0xF0) + [0xC3] + w(loop)
        m = s.m = new(1, program=(CALL, bytes(code + [0] * (0xF8 - len(code)))))
        for _ in range(8): m.frame()

    def call(s, name, a=0):
        m = s.m; v = m.sym[name]; m.ram[CALL + 0xF1:CALL + 0xF4] = [a, v & 255, v >> 8]; m.ram[CALL + 0xF0] = 1
        while m.ram[CALL + 0xF0]: m.frame()

    def point(s, i, p):
        a = s.m.sym["POINTS"] + i * 16
        for k, v in enumerate(p): s.m.ram[a + 2 * k], s.m.ram[a + 2 * k + 1] = v & 255, v >> 8 & 255
        s.m.ram[a + 6] = 0x20


def some_point(r):
    """Anywhere, also near the sides of the window, near the camera, and behind it."""
    z = r.choice((r.randint(-16000, 16000), r.randint(100, 2000), r.randint(2000, 16000), r.randint(120, 140)))
    side = lambda lim: max(-lim, min(lim, r.choice((r.randint(-lim, lim), r.randint(-abs(z), abs(z)), z + r.randint(-9, 9), -z + r.randint(-9, 9), 0))))
    return side(16000), side(3000), z


FAR = 6656                                              # Hills have no lines beyond this, see HILL_FAR.


def clip_exact(p, q, more=0, far=1e9):
    """The visible part of a line, without the top: two points, or None.  The window can be a little
    larger, because the game moves points by up to 4 units to the side of the window."""
    lo, hi = 0., 1.; d = [b - a for a, b in zip(p, q)]
    for f in (lambda v: v[2] - 128, lambda v: v[2] + v[0] + more, lambda v: v[2] - v[0] + more, lambda v: v[2] + v[1] + more, lambda v: far - v[2] + more):
        a, b = f(p), f(q)
        if a < 0 and b < 0: return None
        if a < 0: lo = max(lo, a / (a - b))
        elif b < 0: hi = min(hi, a / (a - b))
    if lo >= hi: return None
    return [(128 + 128 * x / z, 64 - 64 * y / z) for x, y, z in ([a + t * e for a, e in zip(p, d)] for t in (lo, hi))]


def check_math(seed):
    r = random.Random(seed); c = Routines(); m = c.m; res = Counter(); worst = [0.] * 5
    for _ in range(1500):
        p = some_point(r); c.point(0, p); c.point(1, p); far = r.choice((FAR, 1e9)); m.poke("far_limit", 128 - FAR // 256 if far == FAR else 0)
        # edge finds out where its two points are.  They are the same one, so this is a pixel.
        c.call("edge", 0x01)
        a = m.sym["POINTS"]; code, sx, sy = m.ram[a + 6:a + 9].astype(int); x, y, z = p
        res["points"] += 1; near = z < 128
        for bit, d in (2, z + x), (4, z - x), (8, z + y), (16, z - y):
            if not near and bool(code & bit) != (d < 0) and not -5 <= d <= 0: res["wrong side"] += 1
        res["wrong side"] += (code & 1) != near or bool(code & 128) != (z >= far)
        if not code & 159: worst[0] = max(worst[0], abs(sx - max(0, min(255, 128 + 128 * x / z))), abs(sy - max(0, min(127, 64 - 64 * y / z))))
    for _ in range(2500):
        far = r.choice((FAR, 1e9)); m.poke("far_limit", 128 - FAR // 256 if far == FAR else 0)
        p, q = some_point(r), some_point(r); c.point(0, p); c.point(1, q); c.call("edge", 0x01)
        b = m.b("picture") * 256; pic = np.unpackbits(m.ram[b + 0x100:b + 0x1100].copy(), bitorder="little").reshape(128, 256)
        ys, xs = np.nonzero(pic); e = clip_exact(p, q, 0, far); res["lines"] += 1
        if e is None: res["line that should not be there"] += len(xs) > 2 and clip_exact(p, q, 5, far) is None; continue
        res["visible"] += len(xs) > 0
        # Every pixel must be close to the line in a window that is 5 units larger, and every part
        # of the line in a window that is 5 units smaller must be close to a pixel.
        close = 0 if min(p[2], q[2]) >= 160 else 2
        if len(xs):
            (x0, y0), (x1, y1) = clip_exact(p, q, 5, far); dx, dy = x1 - x0, y1 - y0
            t = np.clip(((xs - x0) * dx + (ys - y0) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
            worst[1 + close] = max(worst[1 + close], float(np.hypot(xs - x0 - t * dx, ys - y0 - t * dy).max()))
        e = clip_exact(p, q, -5, far)
        if e is None: continue
        (x0, y0), (x1, y1) = e; want = [(x0 + k / 40 * (x1 - x0), y0 + k / 40 * (y1 - y0)) for k in range(41)]
        want = [(x, y) for x, y in want if y > 1]
        if want and not len(xs): res["line missing"] += math.dist(want[0], want[-1]) > 2
        elif want: worst[2 + close] = max(worst[2 + close], max(float(np.hypot(xs - x, ys - y).min()) for x, y in want))
    return res, worst, m.stat(4) + m.stat(5)


def maths(pool):
    total = Counter(); worst = [0] * 5; bad = 0
    for res, w, b in pool.map(check_math, range(6)): total += res; worst = [max(a, c) for a, c in zip(worst, w)]; bad += b
    print("  %d points, %d lines (%d visible)" % (total["points"], total["lines"], total["visible"]))
    print("  largest errors in pixels: points %.2f, pixels of a line %.2f, missing parts %.2f" % tuple(worst[:3]))
    print("  lines that come closer than 2 m: %.2f and %.2f" % tuple(worst[3:]))
    for k in "wrong side", "line that should not be there", "line missing": expect("no " + k, total[k], 0)
    expect("all points within 1.1 pixels", worst[0] <= 1.1)
    expect("all lines within 3 pixels", max(worst[1:3]) <= 3); expect("... and within 5.5 closer than 2 m", max(worst[3:]) <= 5.5)
    expect("no stray accesses", bad, 0)


# --- Hills ------------------------------------------------------------------------

HILL_EDGES = {(0, 1): "side", (0, 3): "end", (0, 4): "side end", (3, 4): "end back", (1, 5): "side far", (4, 5): "side back",
              (2, 5): "far back", (2, 3): "back", (1, 2): "far"}


def check_hill(seed):
    """One hill from random places.  It is convex, so that it never hides an edge of a side that can
    be seen.  How much of these edges is missing?"""
    r = random.Random(seed); g = Game(seed + 1); m = g.m; found = []
    for _ in range(150):
        l, w, along = r.randint(142, 205), r.randint(95, 119), r.randint(0, 1); L, W = l * 32, w * 32
        u, v = r.choice((r.randint(-L, L), r.randint(-14000, 14000))), r.choice((r.randint(-W, W), r.randint(-14000, 14000)))
        x, z = (v, u) if along else (u, v)              # The player, from the hill
        g.field((0, 0, l, w, along)); angle = math.degrees(math.atan2(-x, -z)) + r.randint(-30, 30)
        g.place(x, z, angle); g.run(7)
        for _ in range(9):
            if not m.b("show"): break
            g.run()
        if not m.b("list_count"): continue              # It is not in the window.
        # Which sides have a plane that is below the camera?
        eye = m.w("cam_y"); top = eye + signed(m.w("hill_top")); k = 2 * top / W
        below = lambda d: k * d / 2 < eye - 60
        side = {"side": below(W - abs(v)), "end": below(L - abs(u)), "far": below(L + abs(u)), "back": below(W + abs(v))}
        a = m.b("picture") ^ 0x20; pic = np.unpackbits(m.ram[a * 256 + 0x100:a * 256 + 0x1100].copy(), bitorder="little").reshape(128, 256)
        ys, xs = np.nonzero(pic); gone = 0
        box = camera_points(x, z, angle, L, W, along, eye, top)
        for (i, j), names in HILL_EDGES.items():
            e = clip_exact(box(u, v)[i], box(u, v)[j], -5, FAR)
            if e is None or not any(side[n] for n in names.split()): continue
            (x0, y0), (x1, y1) = e; n = int(math.dist(*e)) + 1
            for t in range(n + 1):
                px, py = x0 + t / n * (x1 - x0), y0 + t / n * (y1 - y0)
                if 1 < py < 126 and (np.hypot(xs - px, ys - py).min() > 3.5): gone += 1
        found.append((gone, x, z, round(angle), l, w, along))
    return found


def camera_points(x, z, angle, L, W, along, eye, top):
    h = math.radians(angle)
    def points(u, v):
        su, sv = (1 if u >= 0 else -1), (1 if v >= 0 else -1); R = L - W
        out = []
        for a, b, y in (su * L, sv * W, 0), (-su * L, sv * W, 0), (-su * L, -sv * W, 0), (su * L, -sv * W, 0), (su * R, 0, top), (-su * R, 0, top):
            dx, dz = (b - x, a - z) if along else (a - x, b - z)
            out.append((dx * math.cos(h) - dz * math.sin(h), y - eye, (dx * math.sin(h) + dz * math.cos(h)) / 2))
        return out
    return points


def check_mountains(seed):
    """In how many directions is there a gap in the line of the mountains?"""
    g = Game(seed + 1); g.field(); gaps = 0
    for k in range(60):
        g.place(0, 0, k * 6 + seed / 3); g.run(6)
        for _ in range(5):
            if g.b("show"): g.run()
        gaps += not g.m.image()[32:98].any(0).all()
    return gaps


def hills(pool):
    found = sum(pool.map(check_hill, range(4)), []); bad = sorted((f for f in found if f[0] > 6), reverse=True)
    print("  %d hills, %d with missing lines" % (len(found), len(bad)), *bad[:4], sep="\n    ")
    expect("no lines of a hill are missing", len(bad), 0)
    expect("no gaps in the mountains, in 240 directions", sum(pool.map(check_mountains, range(4))), 0)


# --- Cover ------------------------------------------------------------------------

def check_cover(seed):
    """A tank somewhere, with or without hills in between: is any of it drawn?  The lines of a hill
    end at FAR, but it hides what is behind it all the same."""
    g = Game(seed); m = g.m; r = random.Random(seed); a = m.sym["enemies"]; found = Counter()
    def still(m): m.poke(a, 200, 18); m.poke(a, 200, 19); m.poke(a, 2); return 0
    def picture(keys=0):
        for _ in range(6):
            if m.b("show"): g.run(1, keys)
        return m.image()[56:132, 100:156].copy()        # The tank is in the middle.
    for _ in range(90):
        m.ram[a:m.sym["zoom"]] = 0; m.poke("to_come", 1); m.poke("spawn_time", 255); m.poke("armour", 8)
        px, pz, way = r.randint(0, 65535), r.randint(0, 65535), r.randint(6000, 23000); angle = r.random() * 2 * math.pi
        x, z = int(way * math.sin(angle)), int(way * math.cos(angle)); g.place(px - 30000, pz - 30000, math.degrees(angle))
        # The heights of the hills along the way
        t = np.linspace(.002, .995, 500); ground = np.zeros(500); on_hill = False
        for h in m.ram[m.sym["hills"]:][:128].reshape(16, 8).astype(int):
            u, v = signed(h[2] + 256 * h[3] - px), signed(h[4] + 256 * h[5] - pz)
            du, dv = (abs(t * z - v), abs(t * x - u)) if h[6] else (abs(t * x - u), abs(t * z - v))
            ground = np.maximum(ground, np.minimum(h[0] * 32 - du, h[1] * 32 - dv) / 2)
            on_hill |= min(h[0] * 32 - du[-1], h[1] * 32 - dv[-1]) > -300
        if on_hill: continue                            # It may be in front of the ridge.
        g.tank(px + x - 30000, pz + z - 30000, state=2); g.run(14, still); shown = picture(still)
        m.ram[a] = 0; g.run(12); drawn = (shown != picture()).sum() > 2
        eye = m.w("cam_y"); space = (eye + t * (960 - eye) - ground).min()
        if abs(space) > 60: found["far" if way > 17000 else "near", bool(space > 0), bool(drawn)] += 1
    return found


def cover(pool):
    n = sum(pool.map(check_cover, range(1, 9)), Counter())
    for k, what in ("near", "up to 106 m"), ("far", "farther away"):
        print("  %s: %d hidden tanks, %d of them are drawn; %d that can be seen, %d are not drawn" % (what, n[k, False, False] + n[k, False, True], n[k, False, True], n[k, True, True] + n[k, True, False], n[k, True, False]))
    expect("hills hide all tanks up to 106 m", n["near", False, True], 0)
    expect("... and nearly all farther away", n["far", False, True] <= .08 * (n["far", False, True] + n["far", False, False]))
    expect("tanks up to 106 m can be seen", n["near", True, False] <= 1)


# --- Playing -----------------------------------------------------------------------

def rate(times): return "%.1f pictures per second, slowest 1 %%: %.1f, frames per picture: %s" % (
    50 * len(times) / sum(times), 50 / sorted(times)[len(times) * 99 // 100], dict(sorted(Counter(times).items())))


def play_random(seed):
    r = random.Random(seed); g = Game(seed); keys = waves = playing = 0
    for i in range(9000):
        if r.random() < .05: keys = r.choice((UP, UP, UP, DOWN, 0)) | r.choice((LEFT, RIGHT, 0, 0)) | (A if r.random() < .5 else 0) | (B if r.random() < .2 else 0) | (START if r.random() < .003 else 0)
        if g.b("demo") or not i % 200: keys = r.choice((A, START, 0))       # Start, or end a pause
        g.run(1, keys)
        if not g.b("demo"): waves = max(waves, g.b("wave")); playing += 1
    assert playing > 5000
    return seed, waves, g.w("score"), g.clean(), g.errors(), g.times, g.checks


def play_bot(seed):
    g = Game(seed); bot = Bot(); n = 0
    while g.b("armour") and n < 12000: g.run(1, bot.act); n += 1
    return seed, g.b("wave"), g.w("score"), g.clean(), g.errors(), g.times, g.checks


def play_mission(seed):
    """Seeds 1 to 10 are the missions, and then again."""
    k = (seed - 1) % 10 + 1; g = Game(seed, k); bot = Bot(); n = 0
    while g.b("sight") != 1 and n < 9000: g.run(1, bot.act); n += 1
    g.run(40); won = g.b("armour") > 0 and n < 9000; g.run(220)
    return seed, k, g.w("score"), g.clean(), g.errors(), g.times, g.checks, won and (g.b("mission") == k % 10 + 1 or k == 10)


def play(pool, name, run, seeds):
    times, clean, waves, checks, wins = [], True, [], 0, []
    for seed, wave, score, good, errors, t, n, *won in pool.map(run, range(1, seeds + 1)):
        clean &= good; times += t; waves.append(wave); checks += n
        print("  %s %d: %s %d, score %x00%s%s" % (name, seed, "task" if won else "wave", wave, score, ", won" if won and won[0] else "", "" if good else "  WRONG: %s" % errors), flush=True); wins.append((wave, bool(won and won[0])))
    print("  " + rate(times)); expect("%s: no errors in %d pictures" % (name, checks), clean)
    return wins if name == "campaign" else waves, times


if __name__ == "__main__":
    args = sys.argv[1:]
    if not args:
        names = ["rules", "missions", "campaign", "bot", "random", "cover", "hills", "math"]; results = {}
        def work():
            while names:
                n = names.pop(0); p = subprocess.run([sys.executable, __file__, n], capture_output=True, text=True); print(p.stdout + p.stderr, flush=True); results[n] = p.returncode
        both = [threading.Thread(target=work) for _ in range(2)]; [b.start() for b in both]; [b.join() for b in both]
        bad = [n for n in results if results[n]]; print("All tests passed" if not bad else "FAILED: " + ", ".join(bad)); sys.exit(bool(bad))
    seeds = int(args[1]) if len(args) > 1 else 6
    if args[0] == "rules": rules()
    elif args[0] == "missions": missions()
    else:
        with ProcessPoolExecutor(1) as pool:
            if args[0] == "math": maths(pool)
            elif args[0] == "hills": hills(pool)
            elif args[0] == "cover": cover(pool)
            elif args[0] == "random": play(pool, "random", play_random, seeds)
            elif args[0] == "campaign":
                wins, times = play(pool, "campaign", play_mission, int(args[1]) if len(args) > 1 else 20)
                expect("the bot wins more than half of the tasks", 2 * sum(w for _, w in wins) > len(wins)); expect("... and both times the first two", all(w for k, w in wins if k < 3))
                expect("at least 17 pictures per second on average", 50 * len(times) / sum(times) >= 17)
            elif args[0] == "bot":
                waves, times = play(pool, "bot", play_bot, seeds)
                expect("the bot gets to wave 4 or further", sorted(waves)[len(waves) // 2] >= 4)
                expect("at least 18 pictures per second on average", 50 * len(times) / sum(times) >= 18)
                expect("at least 10 in 99 % of the time", sorted(times)[len(times) * 99 // 100] <= 5)
    sys.exit(not ok)
