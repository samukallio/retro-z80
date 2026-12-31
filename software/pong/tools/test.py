"""Automated tests for PONG, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py play [points]    A bot plays against every level of the computer
  python tools/test.py tour [seed]      ... and a tournament
  Add "rom" to use the finished ROM image.

The bot sees everything late, and aims badly.  While it plays, the picture is compared with what
should be there, and slow frames, stray VRAM accesses and writes to the program are counted.
"""
import random, subprocess, sys
from play import *

ROM = "rom" in sys.argv
TOUR, CPU, HUMAN, SOLO = range(4)
OPEN, BRICKS, PILLARS, VORTEX, GATES, RANDOM = range(6)
SERVE, PLAY, POINT, OVER = range(4)


class Game:
    def __init__(s, seed, mode=CPU, level=3, court=OPEN, items=False, points=1):
        s.m = m = new(seed, ROM); s.r = random.Random(seed)
        s.slow = s.glitches = s.checks = s.bad = s.playing = 0; s.past = []
        s.run((400 if ROM else 60) + seed)
        for i, v in enumerate((0, level - 1, 0, 0, court, int(not items), points, 0)): m.poke("menu_values", v, i)
        m.poke("menu_cursor", mode); s.tap(A)

    def run(s, n=1, b=0, b2=0):
        for _ in range(n):
            s.m.frame(b, b2); s.glitches += s.m.glitches
            if s.playing: s.slow += not s.m.stat(3); s.check()

    def tap(s, b): s.run(2, b); s.run(3)
    def serve(s):
        while s.m.b("state") != PLAY: s.run()

    def check(s):
        """The VRAM is equal to SHADOW right after an interrupt, if nothing is left in DIRTY."""
        m = s.m; late, s.late = s.late, m.b("late")
        if m.frames % 5 or late or s.late or not m.b("frame_ready"): return
        dirty = np.unpackbits(m.ram[m.sym["DIRTY"]:][:256], bitorder="little").reshape(256, 8).astype(bool)
        vram = m.vram.copy()
        for g in m.ram[m.sym["LIST"]:][:m.b("list_blocks") * 48].reshape(-1, 6): vram[(int(g[0]) | int(g[1]) << 8) & 0x1FFF:][:4] = g[2:]
        s.checks += 1; s.bad += bool(((m.ram[0x4000:0x6000] != vram).reshape(256, 8, 4).any(2) & ~dirty).any())

    # Players and balls.  Positions in pixels, speeds in pixels per step.
    def p(s, who, k): return s.m.b(s.m.sym["player%d" % (who + 1)] + s.m.sym["P_" + k])
    def setp(s, who, k, v): s.m.poke(s.m.sym["player%d" % (who + 1)] + s.m.sym["P_" + k], v & 255)
    def paddle(s, who, y): s.setp(who, "Y", 0); s.m.poke(s.m.sym["player%d" % (who + 1)] + s.m.sym["P_Y"] + 1, y)
    def word(s, a): v = s.m.w(a); return (v - 65536 if v > 32767 else v) / 256
    def ball(s, i=0):
        a = s.m.sym["balls"] + i * s.m.sym["B_SIZE"]
        return s.m.b(a) and (s.m.b(a + 2), s.m.b(a + 4), s.word(a + 5), s.word(a + 7))
    def setb(s, x, y, vx, vy=0, last=2, spin=0, i=0):
        a = s.m.sym["balls"] + i * s.m.sym["B_SIZE"]; vx, vy = int(vx * 256) & 65535, int(vy * 256) & 65535
        for o, v in enumerate((1, 0, x, 0, y, vx & 255, vx >> 8, vy & 255, vy >> 8, spin & 255, last, 0)): s.m.poke(a + o, v)
    def balls(s): return [b for b in map(s.ball, range(3)) if b]
    def scores(s): return s.p(0, "SCORE"), s.p(1, "SCORE")

    def bot(s, delay, error):
        """Buttons of player 1, for a reaction delay in frames and an error in pixels."""
        s.past.append(s.balls()); s.past = s.past[-delay - 1:]
        seen = [b for b in s.past[0] if b[2] < 0]
        y, goal = s.m.b(s.m.sym["player1"] + s.m.sym["P_Y"] + 1) + s.p(0, "HEIGHT") / 2, 128
        if seen:
            x, by, vx, vy = min(seen)
            if s.last != (vx, s.m.b("rally")): s.last = (vx, s.m.b("rally")); s.aim = s.r.gauss(0, error); s.hard = s.r.random() < .3
            t = max(0, x - 22) / -vx; goal = (by - 28 + vy * t) % 384; goal = min(goal, 384 - goal) + 32 + s.aim
            if x < 50 and s.hard: s.hard = False; return A
        return UP if goal < y - 4 else DOWN if goal > y + 4 else 0
    last = None; aim = late = 0; hard = False

    def match(s, delay, error, limit=30000):
        s.playing = 1; n = 0
        while s.m.b("state") != OVER and n < limit: s.run(1, s.bot(delay, error)); n += 1
        s.playing = 0; return n
    def errors(s): return "slow %d/%d, picture %d/%d, glitches %d, stray writes %d" % (s.slow, s.m.frames, s.bad, s.checks, s.glitches, s.m.stat(5) + s.m.stat(4))


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= good
    print("%-52s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


def rules():
    g = Game(1, HUMAN); g.serve(); g.playing = 1
    g.paddle(0, 100); g.setb(60, 112, -1); g.run(30); b = g.ball()
    expect("hit in the centre goes straight back", (b[2] > 1, abs(b[3]) < .05), (True, True))
    g.paddle(0, 100); g.setb(60, 98, -1); g.run(30); up = g.ball()[3]
    g.paddle(0, 100); g.setb(60, 126, -1); g.run(30); expect("the ends of the paddle change the angle", (up < -.3, g.ball()[3] > .3), (True, True))
    g.paddle(0, 60); g.setb(60, 112, -1); g.run(10); g.run(14, DOWN); g.run(10); b = g.ball()
    expect("a moving paddle makes the ball spin", b[3] > .3)
    g.paddle(0, 100); g.setb(44, 112, -1); g.run(3); g.run(2, A); g.run(9); v = g.ball()[2]; s = g.word("speed")
    expect("smash", abs(v - 1.5 * s) < .03)
    g.paddle(0, 100); g.setb(90, 112, -1); g.run(2, A); g.run(40); expect("too early: no smash", abs(g.ball()[2] - g.word("speed")) < .02)
    g.setb(100, 40, 1, -1); g.run(12); b = g.ball(); expect("wall at the top", (b[3] > 0, b[1] >= 28), (True, True))
    g.setb(100, 210, 1, 1); g.run(12); b = g.ball(); expect("wall at the bottom", (b[3] < 0, b[1] <= 220), (True, True))
    g.paddle(0, 30); g.setb(40, 200, -2); g.run(20); expect("point for the other one", (g.scores(), g.m.b("state")), ((0, 1), POINT))
    g.serve(); expect("the ball goes to the one who lost it", g.ball()[2] < 0)
    g.setp(0, "SHIELD", 1); g.paddle(0, 30); g.setb(40, 200, -2); g.run(20); expect("shield", (g.ball()[2] > 0, g.p(0, "SHIELD"), g.scores()), (True, 0, (0, 1)))
    # Items
    def item(n, who=0):
        g.setb(100, 100, 1, 0, who); g.m.poke("menu_values", 0, 5); g.m.poke("item", n); g.m.poke("item_x", 112); g.m.poke("item_y", 96); g.m.poke("item_timer", 1, 1)
        g.run(12); g.m.poke("item", 0); g.m.poke("item_timer", 200)
    item(3); expect("three balls", len(g.balls()), 3)
    g.m.poke("menu_values", 1, 5)
    for i in range(2): g.setb(230, 40, 2, i=i)
    g.paddle(1, 180); g.setb(100, 100, .2, i=2); g.run(20)
    expect("two of them lost, the game goes on", (g.scores(), g.m.b("state"), len(g.balls())), ((2, 1), PLAY, 1))
    item(1); g.run(20); expect("grow", g.p(0, "HEIGHT"), 48)
    item(2); g.run(20); expect("shrink", g.p(1, "HEIGHT"), 18)
    item(4, 1); expect("shield for player 2", g.p(1, "SHIELD"), 1); item(5, 1); expect("power", g.p(1, "POWER"), 1)
    g.m.poke("menu_values", 1, 5)
    for _ in range(620): g.setb(100, 100, 0); g.run()
    expect("normal size again", (g.p(0, "HEIGHT"), g.p(1, "HEIGHT")), (32, 32))
    g.setp(0, "SCORE", 6); g.paddle(1, 30); g.setp(1, "SHIELD", 0); g.setb(210, 200, 2); g.run(30); expect("7 points win", (g.m.b("state"), g.m.b("winner")), (OVER, 0))
    expect("picture (%d checks)" % g.checks, (g.bad, g.glitches, g.m.stat(5)), (0, 0, 0))
    g = Game(2, HUMAN, court=BRICKS); g.serve(); n = g.m.b("obstacle_count"); g.setb(80, 100, 1); g.run(30)
    expect("bricks", (n, g.ball()[2] < 0, sum(g.m.ram[0x7F00 + 5 * i] > 0 for i in range(n))), (24, True, 23))
    g = Game(3, HUMAN, court=PILLARS); g.serve(); g.setb(70, 104, 1); g.run(20); expect("pillar", g.ball()[2] < 0)
    g.setb(97, 60, 0, 1); g.run(30); expect("pillar from above", g.ball()[3] < 0)
    g = Game(4, HUMAN, court=VORTEX); g.serve(); g.setb(80, 60, 1); g.run(30); expect("the vortex pulls the ball", g.ball()[3] > .3)
    g = Game(5, SOLO); g.serve(); g.paddle(0, 100); g.setb(200, 112, 1); g.run(50); expect("solo: the wall sends it back", g.ball()[2] < 0)
    g.setp(0, "SCORE", 1); g.m.poke("hits", 0x23); g.m.poke("hits", 1, 1); g.paddle(0, 30); g.setb(30, 200, -2); g.run(100)
    expect("solo: record", (g.m.b("state"), g.m.w("record_hits")), (OVER, 0x123))
    print("ALL OK" if ok else "FAILED")


def play(level, court, points, seed):
    g = Game(seed, CPU, level, court, True, points); n = g.match(9, 11)
    return "level %d, court %d: %2d-%-2d in %4d s, longest rally %3x. %s" % (level, court, *g.scores(), n / 50, g.m.w("longest"), g.errors())


def tour(seed):
    g = Game(seed, TOUR, items=True); g.run(30); g.tap(A)
    for _ in range(12):
        r = g.m.b("tour_round"); g.match(6, 8)
        print("round %d: %d-%d. %s" % (r + 1, *g.scores(), g.errors()), flush=True)
        g.run(120); g.tap(A); g.run(20)
        if g.m.b("tour_round") == 8 or not g.m.b("tour_tries"): break
        g.tap(A)
    print("champion" if g.m.b("tour_round") == 8 else "lost")
    return g


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "rules": rules()
    elif args[0] == "tour": tour(int((args + ["1"])[1]))
    elif len(args) > 2: print(play(*map(int, args[1:])))
    else:
        lib(); p = (args + ["1"])[1]                        # One process for every level.
        for seed in range(10, 60, 10):
            for q in [subprocess.Popen([sys.executable, __file__, "play", str(l), str((l + seed // 10) % 5), p, str(seed + l)] + ["rom"] * ROM) for l in range(1, 10)]: q.wait()
