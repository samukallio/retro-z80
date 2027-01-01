"""Automated player for PLUMB BOB, used for balancing and for finding bugs.

  python tools/bot.py [games] [reaction delay in frames] [first stage] [1: cannot die] [first seed]

The bot looks at the state of the game in the RAM, but only gets to see it after
a delay, and sometimes does the wrong thing, so that it plays roughly like a human.
"""
import collections, multiprocessing, os, random, sys
from play import *

SLUG, BAT, URCHIN, BEETLE, JELLY, TURRET, GHOST, CRATE, BOOM, BOSS, STALACTITE, SAW, FUSE, SPIDER, HOPPER, EYE = range(1, 17)
NAMES = "none slug bat urchin beetle jelly turret ghost crate boom boss stalactite saw fuse spider hopper eye".split()
SHOTS_KILL = (SLUG, BAT, URCHIN, JELLY, TURRET, SAW, FUSE, SPIDER, HOPPER, EYE)
BOSSES = "mole bat grinder skull".split()


class View:
    def __init__(s, m):
        o = m.sym["OBJECTS"]
        r = m.ram
        s.cam = m.b("camera")
        p = r[o:o + 16]
        s.x, s.sy = int(p[2]), (int(p[4]) - s.cam) & 255
        s.vy = int.from_bytes(bytes(p[7:9]), "little", signed=True) / 256
        s.enemies = []
        for i in range(1, 15):
            e = r[o + 16 * i:o + 16 * i + 16]
            if e[0] == BOSS and m.b("boss_under") and m.b("boss_timer") & 127 < 24: continue    # Later there is dust above the mole.
            if e[0]: s.enemies.append((int(e[0]), int(e[2]), (int(e[4]) - s.cam) & 255))
        base = 1 + 14 + 8 + 12
        s.shots = []
        for i in range(base, base + 6):
            e = r[o + 16 * i:o + 16 * i + 16]
            if e[0]: s.shots.append((int(e[2]), (int(e[4]) - s.cam) & 255))
        s.map = r[0x6A00:0x6B00].reshape(16, 16).copy()
        s.ammo, s.combo, s.nova, s.hp = m.b("ammo"), m.b("combo"), m.b("nova_combo"), m.b("hp")
        s.ground = m.b("grounded") == 5
        s.weapon = m.b("weapon")

    def cell(s, x, sy):
        if sy >= 250: return 0
        return int(s.map[((sy + s.cam) & 255) >> 4, x >> 4])


class Bot:
    def __init__(s, rng, delay=9, slip=0.02):
        s.rng, s.delay, s.slip = rng, delay, slip
        s.hist = collections.deque(maxlen=delay + 1)
        s.t = 0; s.hold = 0; s.a_until = 0; s.a_from = 0; s.noise = 0; s.noise_until = 0
        s.dir_until = 0; s.stuck = 0; s.last_cam = 0; s.roam = 0

    def decide(s, m):
        s.t += 1
        s.hist.append(View(m))
        v = s.hist[0]
        me = s.hist[-1]          # A player knows where his own character is.
        v.x, v.sy, v.vy, v.ground = me.x, me.sy, me.vy, me.ground
        s.stuck = 0 if me.cam != s.last_cam else s.stuck + 1
        s.last_cam = me.cam
        cx = v.x + 8
        # Find the best column to go to.
        best, goal = 1e9, cx
        for c in range(2, 14):
            x = c * 16 + 8
            cost = abs(x - cx) * 0.6
            # How far can we fall there?
            depth = 0
            for d in range(16, 150, 16):
                t = v.cell(x, v.sy + d)
                if t == 1: cost += 60 - d / 3 + (60 if v.ground and d < 40 else 0); break
                if t in (2, 4): cost += 14
                if t == 5: cost += 14 if d > 48 else 60     # Keg
                if t == 3: cost += 12
                if t == 6: cost += 50                       # Spikes
            # Is the way there blocked?
            step = 16 if x > cx else -16
            for xx in range(cx, x, step):
                if v.cell(xx + step if abs(xx + step - x) > 8 else x, v.sy + 8) in (1, 2, 4, 5): cost += 90
            for (k, ex, ey) in v.enemies:
                if k in (BOOM,): continue
                dx, dy = abs(ex + 8 - x), ey - v.sy
                if k == CRATE:
                    if dx < 12 and -20 < dy < 100: cost -= 25
                elif k == BOSS:
                    if dx < 20 and dy > 30: cost -= 15
                    elif dx < 30 and abs(dy) <= 24: cost += 60
                elif 0 < dy < 100 and dx < 18:
                    cost += -12 if k in (SLUG, BAT, BEETLE, JELLY, SPIDER, HOPPER, EYE) else (15 if v.ammo > 2 else 45)
                elif abs(dy) <= 16 and dx < 30: cost += 40
            if s.stuck > 120: cost += s.rng.random() * 100
            if cost < best: best, goal = cost, x
        b = 0
        if goal < cx - 3: b |= LEFT
        elif goal > cx + 3: b |= RIGHT
        # Dodge things at the same height.
        near = None
        for (k, ex, ey) in v.enemies:
            if k in (CRATE, BOOM): continue
            dx, dy = ex + 8 - cx, ey - v.sy
            if abs(dx) < 34 and -26 < dy < 12: near = (k, dx, dy)
        for (ex, ey) in v.shots:
            dx, dy = ex + 4 - cx, ey - v.sy
            if abs(dx) < 34 and -14 < dy < 30: near = (0, dx, dy)
        if near: b = LEFT if near[1] > 0 else RIGHT
        # Shoot at what is below.
        want = False
        # Jump over saws, and do not run away from them.
        for (k, ex, ey) in v.enemies:
            if k == SAW and v.ground and abs(ey - v.sy) < 14 and abs(ex + 8 - cx) < 34: want = True; b = LEFT if ex + 8 < cx else RIGHT
        if not v.ground:
            for (k, ex, ey) in v.enemies:
                dx, dy = abs(ex + 8 - cx), ey - v.sy
                if k == BOSS and dx < 22 and 30 < dy < 150: want = True
                if k in SHOTS_KILL and dx < 13 and 14 < dy < 110: want = True
                if k == BEETLE and dx < 16 and 0 < dy < 60: want = False
            t = [v.cell(cx, v.sy + d) for d in (24, 40)]
            if 2 in t or 4 in t: want = True
            if v.cell(cx, v.sy + 72) == 5 or v.cell(cx, v.sy + 56) == 5: want = True
            if v.vy > 3.4 and s.rng.random() < .1: want = True
        else:
            below = [v.cell(cx, v.sy + 20)]
            if near or any(t in (2, 4, 5) for t in below) and abs(goal - cx) < 8: want = True
            if v.cell(cx, v.sy + 20) == 3 and abs(goal - cx) < 8: b |= DOWN
            side = v.cell(cx + (14 if goal > cx else -14), v.sy + 10)
            if side in (1, 2, 4, 5) and goal != cx: want = True
            if s.stuck > 60 and s.rng.random() < .05: want = True
        if want and s.t >= s.a_until + 4:
            s.a_until = s.t + (s.rng.randint(6, 14) if v.ground else s.rng.randint(8, 30))
        if s.t < s.a_until: b |= A
        if v.combo >= v.nova and (v.hp <= 1 or v.combo > 8 and len([e for e in v.enemies if e[0] in SHOTS_KILL]) > 3): b |= B
        # Mistakes.
        if s.rng.random() < s.slip: s.noise = s.rng.choice([LEFT, RIGHT, A, 0]); s.noise_until = s.t + s.rng.randint(4, 14)
        if s.t < s.noise_until: b = b & ~(LEFT | RIGHT) | s.noise
        return b


class PictureCheck:
    """Compares the picture with what it should be, whenever the game has finished a
    frame.  After the interrupt, the VRAM must be equal to SHADOW, and in an empty cell
    SHADOW must not contain anything but sprites."""

    def __init__(s):
        s.pixels = collections.Counter(); s.events = collections.Counter(); s.log = []
        s.rom = np.frombuffer(open(os.path.join(root, "plumb.bin"), "rb").read(), np.uint8)
        s.checks = 0; s.late = 0; s.latest = 0; s.torn = 0; s.reset()

    def reset(s):
        s.prev = None; s.cam = None; s.scrolled = 0; s.run = 0; s.old = {}

    def sprites(s, m):
        out = np.zeros((256, 256), np.uint8); r = m.ram; rom = s.rom[0x4000:]; o = m.sym["OBJECTS"]
        for i in range(53):
            spr, x, y = (int(v) for v in r[o + i * 16 + 12:o + i * 16 + 15])
            if spr == 255: continue
            n = 8 if spr & 128 else 16
            a = (m.sym["spr8_data"] + (spr - 128) * 8 if n == 8 else m.sym["spr16_data"] + spr * 32) - 0x8000
            bits = np.unpackbits(rom[a:a + n * n // 8], bitorder="little").reshape(n, n)
            out[np.ix_((y + np.arange(n)) & 255, (x + np.arange(n)) & 255)] ^= bits
        return out

    def report(s, m, kind, bad, row):
        new = bad & ~s.old.get(kind, np.zeros_like(bad)); s.old[kind] = bad
        if not new.any(): return
        s.events[kind] += 1; s.pixels[kind] += int(new.sum())
        ys, xs = row[np.nonzero(new)[0]], np.nonzero(new)[1]
        s.log.append((kind, m.frames, m.b("stage") + 1, m.b("hp"), m.b("boss_phase"), int(new.sum()), xs.min(), xs.max(), ys.min(), ys.max()))

    def check(s, m):
        cam = m.b("camera")
        if s.cam is not None: s.scrolled += (cam - s.cam) & 255
        s.cam = cam
        if s.prev:
            sh, row = s.prev; s.prev = None; s.checks += 1
            if not m.b("frame_ready") or m.b("tick") != s.tick:
                s.report(m, "vram", (np.unpackbits(m.vram, bitorder="little").reshape(256, 256) != sh) & (row >= 8)[:, None], row)
        if not m.b("frame_ready"): return
        sh = m.shadow(); row = (np.arange(256) - cam) & 255
        # The parts of the boss are visible or hidden together, and in their places.
        if m.b("boss_phase") == 2:
            p = [m.ram[a:a + 16] for a in range(m.sym["ENEMIES"] + 160, m.sym["ENEMIES"] + 224, 16)]
            if len({int(q[12]) == 255 for q in p}) > 1 or any((int(q[13]) - int(p[0][13]), (int(q[14]) - int(p[0][14])) & 255) != (i % 2 * 16, i // 2 * 16) for i, q in enumerate(p) if q[12] != 255): s.torn += 1
        # Changes that did not fit into this frame are late, but not lost.
        if m.b("rect_count"): s.late += 1; s.run += 1; s.latest = max(s.latest, s.run)
        else: s.run = 0; s.prev = (sh, row); s.tick = m.b("tick")
        empty = np.kron(m.ram[0x6A00:0x6B00].reshape(16, 16) == 0, np.ones((16, 16), bool))
        # The name of the area is at the top of the shaft.  The map row at the top of the
        # screen may already have been replaced by the one that comes in at the bottom.
        if s.scrolled > 110:
            s.report(m, "shadow", ((sh ^ s.sprites(m)) != 0) & empty & ((row >= 16) & (row < 232))[:, None], row)


def game(args):
    seed, delay, first, god = args
    rng = random.Random(seed)
    m = new(seed)
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    for _ in range(90 + seed * 7 % 50): m.frame()
    m.frame(A); m.frame(A)
    if first: m.poke("stage", first - 1); m.poke("rows_left", 1)
    bot = Bot(rng, delay, 0.004 if delay < 6 else 0.02)
    res = dict(seed=seed, frames=[], hurt=collections.Counter(), slow=0, glitch=0, total=0, combo=0, perks=[], minidle=10**9, combos=[], weapons=collections.Counter(), won=False, bought=collections.Counter(), fights=collections.Counter(), busy=collections.Counter(), frames_by=collections.Counter(), boss=collections.defaultdict(list), heavy=0)
    stage, t0, hp, combo = 0, 0, 4, 0
    menu = 0; shop = 0; fight = None
    pic = PictureCheck()
    for f in range(50 * 60 * 14):
        if m.b("in_shop"):
            shop += 1
            if shop < 60: m.frame(); continue
            hurt, gems, c = m.b("hp") < m.b("hp_max"), int("%x" % m.w("gems")), m.b("cursor")
            want = 0 if hurt and gems >= 20 else 3 if gems >= 60 and not m.b("shop_sold", 3) else 1 if gems >= 90 and not m.b("shop_sold", 1) else 2 if gems >= 70 and m.b("hp_max") < 8 and not m.b("shop_sold", 2) else 4
            if shop % 10 == 0:
                if c == want: res["bought"][("heart", "weapon", "lunch", "perk", "left")[c]] += 1; shop = 30 if c != 4 else shop
                m.frame(A if c == want else DOWN if c < want else UP)
            else: m.frame()
            hp = m.b("hp"); pic.reset(); continue
        shop = 0
        # The perk screen is recognised by its choices.
        if m.b("perk_choice") != 0 or m.b("perk_choice", 1) != 0:
            menu += 1
            if menu == 1: res["frames"].append(f - t0)
            if menu == 40: pick = rng.randrange(3)
            b = 0
            if menu > 60: b = DOWN if menu % 10 < 3 and m.b("cursor") < pick else 0
            if menu > 100 and menu % 20 < 3: b = A
            fc = m.b("frame_count"); m.frame(b)
            if m.b("stage") != stage:
                res["perks"].append(m.b("perk_choice", pick))
                m.poke("perk_choice", 0); m.poke("perk_choice", 0, 1); m.poke("perk_choice", 0, 2)
                stage = m.b("stage"); t0 = f; menu = 0; bot.hist.clear(); hp = m.b("hp")
            continue
        tick = m.b("tick")
        if m.b("best_stage"): break
        m.frame(bot.decide(m))
        res["total"] += 1
        res["frames_by"][(m.b("weapon"), m.b("boss_phase"), int((m.ram[m.sym["OBJECTS"]:m.sym["OBJECTS"] + 53 * 16:16] != 0).sum()) // 6 * 6)] += 1
        if m.b("boss_phase") == 3 and m.b("tail_rows") >= 20: pic.reset(); continue      # The ending
        if f - t0 < 40: pic.reset()
        else: pic.check(m)
        # How long the bosses live, and how much they hurt.
        if m.b("boss_phase") == 2 and fight is None: fight = (f, sum(res["hurt"].values()))
        if m.b("boss_phase") == 3 and fight: res["boss"][m.b("boss_kind")].append(((f - fight[0]) / 50, sum(res["hurt"].values()) - fight[1])); fight = None
        if f - t0 < 40: pass                # Drawing the first screen.
        elif m.b("tick") == tick:
            res["slow"] += 1
            r = m.ram; o = m.sym["OBJECTS"]
            res["busy"][(m.b("weapon"), m.b("boss_phase"), int((r[o:o + 53 * 16:16] != 0).sum()) // 6 * 6)] += 1
        else: res["minidle"] = min(res["minidle"], m.halted)
        res["glitch"] += m.glitches
        res["weapons"][m.b("weapon")] += 1
        c = m.b("combo")
        if c < combo and combo > 1: res["combos"].append(combo)
        combo = c
        h = m.b("hp")
        if h < hp:
            if god: m.poke("hp", hp)
            v = View(m)
            e = min(v.enemies, key=lambda e: abs(e[1] - v.x) + abs(e[2] - v.sy), default=(0, 0, 0))
            if min([abs(x - 4 - v.x) + abs(y - 4 - v.sy) for x, y in v.shots] + [99]) < 24: e = (0, 0, 0)
            res["hurt"][(stage + 1, NAMES[e[0]] if e[0] else "shot")] += 1
            res["fights"][(m.b("area") if m.b("boss_stage") else -1, m.b("boss_phase"), NAMES[e[0]] if e[0] else "shot")] += 1
            if h == 0 and not god: break
        hp = m.b("hp")
        s2 = m.b("stage")
        if s2 != stage:
            if s2 == 12: res["won"] = True; res["frames"].append(f - t0); break
            stage = s2; t0 = f; hp = m.b("hp")
    res.update(stage=stage + 1, gems=m.w("gems"), codew=m.stat(5), pc=m.stat(8), sp=m.stat(7), bad=m.stat(4), pic=pic)
    m.close()
    return res


def run(n=40, delay=9, first=0, god=0, base=1):
    lib()
    with multiprocessing.Pool(int(os.environ.get("BOT_PROCESSES", min(12, os.cpu_count() - 2)))) as p:
        return p.map(game, [(base + i, delay, first, god) for i in range(n)], chunksize=1)


if __name__ == "__main__":
    a = [int(x) for x in sys.argv[1:]] + [None] * 5
    rs = run(a[0] or 40, 9 if a[1] is None else a[1], a[2] or 0, a[3] or 0, a[4] or 1)
    print("stage reached:", sorted(collections.Counter(r["stage"] for r in rs).items()), "won", sum(r["won"] for r in rs))
    per = collections.defaultdict(list)
    for r in rs:
        for i, f in enumerate(r["frames"]): per[i + (a[2] or 1)].append(f / 50)
    print("seconds per stage:", {k: round(sum(v) / len(v)) for k, v in per.items()})
    h = collections.Counter(); hs = collections.Counter()
    for r in rs:
        for (s, n), c in r["hurt"].items(): h[n] += c; hs[s] += c
    for k in range(4):
        b = [x for r in rs for x in r["boss"][k]]
        if b: print("boss %s: beaten %d times, %.0f seconds (longest %.0f), hurt %.1f times" % (BOSSES[k], len(b), sum(x[0] for x in b) / len(b), max(x[0] for x in b), sum(x[1] for x in b) / len(b)))
    f = sum((r["fights"] for r in rs), collections.Counter())
    for k in range(4):
        for p, when in enumerate(("before", "warning", "fight", "after")):
            c = {n: v for (a, q, n), v in f.most_common() if a == k and q == p}
            if c: print("  %s, %s: hurt %d times by" % (BOSSES[k], when, sum(c.values())), c)
    print("bought:", dict(sum((r["bought"] for r in rs), collections.Counter())), "upgrades:", collections.Counter(p for r in rs for p in r["perks"]).most_common())
    print("hurt by:", h.most_common()); print("hurt in stage:", sorted(hs.items()))
    combos = sorted(c for r in rs for c in r["combos"])
    print("combos: n", len(combos), "median", combos[len(combos) // 2] if combos else 0, "p90", combos[len(combos) * 9 // 10] if combos else 0, "max", combos[-1:] )
    print("slow frames %.3f%%" % (100 * sum(r["slow"] for r in rs) / max(1, sum(r["total"] for r in rs))), "min idle", min(r["minidle"] for r in rs))
    for i, name in enumerate(("weapon", "boss phase", "objects")):
        a, b = collections.Counter(), collections.Counter()
        for r in rs:
            for k, n in r["busy"].items(): a[k[i]] += n
            for k, n in r["frames_by"].items(): b[k[i]] += n
        print("  slow by", name + ":", ", ".join("%d: %.1f%% of %d" % (k, 100 * a[k] / b[k], b[k]) for k in sorted(b)))
    print("glitches", sum(r["glitch"] for r in rs), "code writes", sum(r["codew"] for r in rs), "min sp", hex(min(r["sp"] for r in rs)), "unused segment", sum(r["bad"] for r in rs))
    print("gems (mean)", sum(int("%x" % r["gems"]) for r in rs) / len(rs), "weapons", sum((r["weapons"] for r in rs), collections.Counter()).most_common())
    pics = [r["pic"] for r in rs]
    print("picture: checks", sum(p.checks for p in pics), "wrong in vram", sum(p.events["vram"] for p in pics), "in shadow", sum(p.events["shadow"] for p in pics),
          "late frames", sum(p.late for p in pics), "longest", max(p.latest for p in pics), "boss torn", sum(p.torn for p in pics))
    for r in rs:
        for e in r["pic"].log[:2]: print("  seed", r["seed"], "%s: frame %d stage %d hp %d tail %d: %d pixels, x %d-%d, rows %d-%d" % e)
