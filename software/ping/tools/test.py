"""Automated tests for PING, in the headless machine model of the library.

  python tools/test.py rules            Situations that are set up by hand
  python tools/test.py caves            Every cave: the things in it, and the ways between them
  python tools/test.py solo [n]         Random buttons in every sector, n times
  python tools/test.py hunt [n]         Random buttons of both players in n matches
  python tools/test.py computer [n]     Random buttons against the computer, n matches with every strength
  Add "rom" to use the finished ROM image.

All the time, the VRAM is compared with what should be there, and slow frames, VRAM accesses outside
of the vertical blank, accesses to unused memory and writes to the program are counted.
"""
import os, random, subprocess, sys
from play import *
from caves import cave

ROM = "rom" in sys.argv
UNPACK = 400 if ROM else 0
SUB, MINE, DRIFTER, CRATE, HATCH, HUNTER, BUOY, SERPENT, BODY = range(1, 10)
PROCESSES = 2                                               # At the same time.


class Game:
    def __init__(s, seed, sector=0, hunt=False, rival=0):
        s.m = m = new(seed, ROM); s.S = m.sym
        s.slow = s.glitches = s.checks = s.bad = 0; s.worst = s.stuck = s.fullest = 0; s.playing = False
        s.run(UNPACK + 60 + seed % 50)
        s.patterns = m.ram[s.S["patterns"]:][:56].reshape(-1, 8).copy(); s.sprites = upper(s.S, "sprites", 19 * 16).reshape(-1, 8, 2)
        s.font = upper(s.S, "font_data", 59 * 8).reshape(-1, 8)
        m.profile(1); m.poke("record_rival", rival); s.start(sector, hunt)

    def start(s, sector=0, hunt=False):
        m = s.m; s.playing = False; m.poke("record_sector", s.S["SECTORS"] - 1); m.poke("sector", sector); m.poke("menu_line", int(hunt))
        s.run(1, A); s.wait(); s.playing = True

    def wait(s, press=False):
        """Until a cave is ready.  If press is set, start a new game first."""
        for i in range(900):
            s.run(1, A if press and i % 8 == 0 else 0)
            if s.type(0) == SUB and s.m.b("air") and not s.m.b("outcome") and s.m.b("objects", s.S["O_IMAGE"] + (s.S["O_SIZE"] if s.m.b("hunt") else 0)): break
        else: raise Exception("The game does not start")

    def run(s, n=1, a=0, b=0):
        m = s.m; w = s.S.get("present_wait")
        for _ in range(n):
            h = m.profile(1); h[:] = 0
            m.frame(a, b); s.glitches += m.glitches
            busy = 159744 - int(h[w:w + 8].sum())
            if s.playing:
                s.worst = max(s.worst, busy); s.slow += not m.stat(3); s.check()

    def light(s): return s.m.ram[s.S["LIGHT"]:][:1024].astype(int).copy()
    def outline(s): o = s.m.ram[0x6000:0x8000].reshape(256, 32).copy(); o[:16] = 0; return o

    def expected(s):
        """The picture that the variables describe."""
        m = s.m; light = s.light() & 127; light[:64] = 0
        level = np.minimum(6, (light + 3) // 4).reshape(32, 32); p = s.patterns[level].transpose(0, 2, 1).reshape(256, 32)
        out = np.unpackbits(s.outline() & p, bitorder="little").reshape(256, 256)
        def image(at):
            n, l, x, y = (int(v) for v in m.ram[at:at + 4])
            if n:
                b = np.unpackbits(s.sprites[n - 1] & s.patterns[l][:, None], bitorder="little", axis=1).reshape(8, 16)
                out[y - 4:y + 4, x - 8:x + 8] ^= b
        for i in range(16): image(s.o(i, "IMAGE"))
        for i in range(4): image(s.S["torpedoes"] + i * s.S["T_SIZE"] + s.S["T_IMAGE"])
        for i in range(12): image(s.S["flashes"] + i * s.S["F_SIZE"] + s.S["F_IMAGE"])
        for t, y, x in m.ram[s.S["bubbles"]:][:60].reshape(20, 3).astype(int):
            if t: out[y, x] ^= 1
        for i in range(4):
            r = s.S["rings"] + i * s.S["R_SIZE"]; state, x, y, radius, _, parity = (int(v) for v in m.ram[r:r + 6])
            if not state: continue
            page = s.S["RING_PAGES"] + 256 * i; rays = m.ram[page:page + 128].reshape(4, 2, 16); tables = m.ram[page + 128:page + 256].reshape(2, 2, 16, 2).astype(int)
            for p in 0, 1:
                drawn = radius - 2 * (p != parity)
                if drawn < s.S["RING_DOTS"]: continue
                for q in range(4):
                    for k in np.nonzero(rays[q, p])[0]:
                        down, right = tables[p, p, k]; out[y + (-down if q & 2 else down), x + (-right if q & 1 else right)] ^= 1
        for i, c in enumerate(m.ram[s.S["BAR_SHOWN"]:][:32]): out[:8, i * 8:i * 8 + 8] ^= np.unpackbits(s.font[c - 32], bitorder="little").reshape(8, 8)
        return out

    def check(s):
        """At the end of a frame, the program waits, unless it was slow."""
        m = s.m
        if not m.b("frame_ready"): return
        s.checks += 1; s.fullest = max(s.fullest, (s.S["QUEUE_TOP"] - m.w("queue")) // 2)
        vram = m.vram.copy(); queue = m.ram[m.w("queue"):s.S["QUEUE_TOP"]].reshape(-1, 2)
        at = queue[:, 0].astype(int) | queue[:, 1].astype(int) << 8; vram[at & 0x1FFF] = m.ram[at]
        ok = (vram == m.ram[0x4000:0x6000]).all()
        ok = ok and (s.checks % 3 or (s.expected() == m.shadow()).all())
        s.bad += not ok
        out = np.unpackbits(s.outline(), bitorder="little").reshape(256, 256)
        for i in range(2):
            if s.type(i) == SUB: x, y = s.pos(i); s.stuck += out[y - 3:y + 3, x - 4:x + 5].any()

    # Objects, in pixels.
    def o(s, i, k): return s.S["objects"] + i * s.S["O_SIZE"] + s.S["O_" + k]
    def get(s, i, k): return s.m.b(s.o(i, k))
    def set(s, i, k, v, off=0): s.m.poke(s.o(i, k), v, off)
    def type(s, i): return s.get(i, "TYPE")
    def pos(s, i): return s.m.b(s.o(i, "X"), 1), s.m.b(s.o(i, "Y"), 1)
    def find(s, t): return [i for i in range(16) if s.type(i) == t]
    def rings(s, kind=None): return [i for i in range(4) if s.ring(i, "STATE") and kind in (None, s.ring(i, "KIND"))]
    def ring(s, i, k): return s.m.b(s.S["rings"] + i * s.S["R_SIZE"] + s.S["R_" + k])
    def torpedoes(s): return [i for i in range(4) if s.m.b("torpedoes", i * s.S["T_SIZE"])]

    def put(s, i, t, x, y):
        """Object i is there, and nothing else has happened to it."""
        m = s.m; a = s.o(i, "TYPE"); image = s.S["O_IMAGE"]
        for k in range(s.S["O_SIZE"]):
            if not image <= k < image + 4: m.ram[a + k] = 0
        s.set(i, "TYPE", t); s.set(i, "X", x, 1); s.set(i, "Y", y, 1); s.set(i, "NUMBER", i)
        if t in (HUNTER, SERPENT, BODY): s.set(i, "GOAL_X", x); s.set(i, "GOAL_Y", y)
        if t == HATCH: s.set(i, "TIMER", 1)

    def room(s, rocks=()):
        """A cave without rocks, except for some tiles, and without anything in it but the player."""
        s.run(160); s.playing = False; m = s.m                # Until all rings are gone.
        for i in range(1, 16): s.set(i, "TYPE", 0)
        s.run(260); tiles = np.ones((16, 16), int); tiles[1:14, 1:15] = 0
        for x, y in rocks: tiles[y, x] = 1
        solid = np.ones((256, 256), np.uint8); solid[16:] = np.kron(tiles[:15], np.ones((16, 16), np.uint8))
        deep = np.pad(solid, 2, constant_values=0); inside = np.ones_like(solid)
        for dy in range(5):
            for dx in range(5): inside &= deep[dy:dy + 256, dx:dx + 256]
        out = np.packbits(solid & ~inside & 1, axis=1, bitorder="little"); m.ram[0x6200:0x8000] = out[16:].ravel()
        m.ram[0x6000:0x6100] = np.where(tiles > 0, 255, 254).ravel()
        m.poke("field_head", 0); m.poke("field_tail", 0)
        m.poke("outcome", 0); m.poke("end_timer", 0); m.poke("air", 99); m.poke("hull", 3); m.poke("torpedoes_left", 3); m.poke("crates", 0); m.poke("crates_total", 1)
        s.put(0, SUB, 56, 136); s.playing = True

    def clean(s): return not (s.bad or s.stuck or s.glitches or s.slow or s.m.bad_accesses or s.m.stat(5))
    def errors(s): return "slow %d/%d, longest %d, picture %d/%d, stuck %d, glitches %d, stray %d, queue %d" % (
        s.slow, s.m.frames, s.worst, s.bad, s.checks, s.stuck, s.glitches, s.m.stat(5) + s.m.bad_accesses, s.fullest)


ok = True
def expect(name, got, want=True):
    global ok
    good = got == want; ok &= bool(good)
    print("%-58s %s" % (name, "ok" if good else "WRONG: %s instead of %s" % (got, want)))


def buttons(r, old):
    """Random buttons, which change now and then."""
    if r.random() > .06: return old & ~(A | B | SELECT) | (old & (A | B | SELECT) if r.random() < .5 else 0)
    return r.choice((0, LEFT, RIGHT, UP, DOWN, LEFT | UP, RIGHT | DOWN, RIGHT | UP, LEFT | DOWN)) | r.choice((0, 0, A, A, B, SELECT))


def solo(sector, seed, frames=2500):
    g = Game(seed, sector); r = random.Random(seed * 100 + sector); b = 0; restarts = 0
    for _ in range(frames):
        b = buttons(r, b); g.run(1, b); g.m.poke("air", 90)
        if g.m.b("end_timer") == 2 or not g.type(0) and g.m.b("end_timer") < 2:
            g.playing = False; restarts += 1
            g.run(3); g.wait(True); g.playing = True
    print("sector %2d, seed %d: score %5d, pings %3d. %s%s" % (sector + 1, seed, g.m.w("score"), g.m.w("pings"), g.errors(), "" if g.clean() else "  FAILED"), flush=True)
    return g.clean()


def hunt(seed, rival=0, frames=4000):
    g = Game(seed, 0, True, rival); r = random.Random(seed); b = [0, 0]; rounds = 0
    for _ in range(frames):
        b = [buttons(r, v) for v in b]; g.run(1, *b)
        if g.m.b("end_timer") in (1, 2):
            g.playing = False; rounds += 1
            if max(g.m.b("wins"), g.m.b("wins", 1)) >= 2: g.m.poke("wins", 0); g.m.poke("wins", 0, 1)
            g.run(5); g.wait(); g.playing = True
    print("hunt, player 2 is %d, seed %d: %d rounds. %s%s" % (rival, seed, rounds, g.errors(), "" if g.clean() else "  FAILED"), flush=True)
    return g.clean()


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "rom"]
    if args[0] == "one": sys.exit(not (solo if args[1] == "solo" else hunt)(*map(int, args[2:])))
    if args[0] in ("rules", "caves"):
        import rules; rules.run(args[0]); sys.exit(not rules.test.ok)
    lib(); n = int((args + ["1"])[1]); jobs = [["solo", s, k] for k in range(1, n + 1) for s in range(16)] if args[0] == "solo" else [["hunt", k, r] for k in range(1, n + 1) for r in ((1, 2, 3) if args[0] == "computer" else (0,))]
    running = []
    for j in jobs + [None] * PROCESSES:
        while len(running) >= (PROCESSES if j else 1) : ok &= not running.pop(0).wait()
        if j: running.append(subprocess.Popen([sys.executable, __file__, "one", *map(str, j)] + ["rom"] * ROM))
    print("ALL OK" if ok else "FAILED"); sys.exit(not ok)
