"""Automated player for SHRIKE, used for balancing and for finding bugs.

  python tools/bot.py [games] [reaction delay in frames] [first mission, 1-9] [equipment, 0-3] [rom]

It looks at the state of the game in the RAM, but only gets to see it after a delay.
"""
import collections, multiprocessing, os, random, sys
from play import *

PART, BOSS_TYPE, GROUND, BOOM = 14, 15, 16, 17
NAMES = "none dart saucer wasp gunship bomber mine glider balloon beetle scarab drone carrier seeker part boss ground boom".split()
WAVES, CLEAR, WARNING, BOSS, LEAVE, DEAD, DONE, LOST = range(8)
FRAMES = 50 * 60 * 3 + 0            # Limit for one mission.


def index(m, name): return (m.sym[name] - m.sym["OBJECTS"]) // 24
def objects(m): return m.ram[m.sym["OBJECTS"]:m.sym["OBJECTS"] + m.sym["OBJECT_COUNT"] * 24].reshape(-1, 24)


def dead_targets(m):
    """Number of targets in the picture that cannot be hit, because there is no object for them."""
    number = m.ram[m.sym["MAP"]:m.sym["MAP"] + 512].reshape(32, 16); tile = number << 3 & 0xFF | number >> 5
    cam = m.w("camera"); alive = {((int(e[14]) | int(e[15]) << 8) & 0x1F0, int(e[2]) >> 4) for e in objects(m) if e[0] == GROUND}
    ys, xs = np.nonzero((tile >= m.sym["TILE_BOAT"]) & (tile <= m.sym["TILE_SILO"]))
    return sum((y * 16, x) not in alive for y, x in zip(ys.tolist(), xs.tolist()) if 8 <= (y * 16 - cam & 0x1FF) < 224)


class View:
    def __init__(s, m):
        o = objects(m); player, pickups = (index(m, k) for k in ("PLAYER", "PICKUPS"))
        s16 = lambda a, i: int(np.int16(int(a[i]) | int(a[i + 1]) << 8))
        p = o[player]
        s.alive, s.x, s.y = int(p[0]), int(p[2]), int(p[5])
        row = lambda e: ((int(e[3]) | int(e[4]) << 8) >> 7) - 32
        s.enemies = [(int(e[0]), int(e[2]), row(e), s16(e, 6) / 256, s16(e, 8) / 128, int(e[11])) for e in o[:pickups] if 0 < e[0] < BOOM]
        s.pickups = [(int(e[2]), row(e)) for e in o[pickups:pickups + 3] if e[0]]
        s.bullets = [(int(e[2]), row(e), s16(e, 6) / 256, s16(e, 8) / 128) for e in o[player + 1:] if e[0]]
        s.hp, s.bombs, s.phase = m.b("shield"), m.b("bombs"), m.b("phase")


class Bot:
    def __init__(s, rng, delay):
        s.rng, s.delay = rng, delay; s.hist = collections.deque(maxlen=delay + 1); s.last = 0; s.bombed = 0; s.hold = 0

    def decide(s, m):
        s.hist.append(View(m)); v, me = s.hist[0], s.hist[-1]
        s.bombed = max(0, s.bombed - 1)
        if not me.alive: return A
        x, y = me.x, me.y
        best = None
        for b in (0, LEFT, RIGHT, UP, DOWN, LEFT | UP, LEFT | DOWN, RIGHT | UP, RIGHT | DOWN):
            dx = 2.25 * (bool(b & RIGHT) - bool(b & LEFT)); dy = 2.25 * (bool(b & DOWN) - bool(b & UP))
            cost = 0 if b == s.last else 1.5
            for t in (4, 9, 15, 22):
                px = min(238, max(0, x + dx * t)); py = min(238, max(24, y + dy * t))
                for ex, ey, vx, vy in v.bullets:
                    u = t + s.delay
                    ax, ay = ex + vx * u - px - 4.5, ey + vy * u - py - 6
                    if abs(ax) < 9 and abs(ay) < 11: cost += 90 - t * 2
                for k, ex, ey, vx, vy, hp in v.enemies:
                    if k == GROUND: continue
                    u = t + s.delay
                    ax, ay = ex + vx * u - px, ey + vy * u - py
                    if abs(ax) < 16 and abs(ay) < 20: cost += 150 - t * 2
            px = min(238, max(0, x + dx * 12)); py = min(238, max(24, y + dy * 12))
            aims = [abs(ex + (8 if k in (5,) else 16 if k == BOSS_TYPE else 0) - px) * (.25 if k != GROUND else .4) + (200 - ey) * .06 + (12 if k == GROUND else 0)
                    for k, ex, ey, vx, vy, hp in v.enemies if k != PART and -8 < ey < y - 20]
            aims += [(abs(ex - px - 4) + abs(ey - py)) * .2 for ex, ey in v.pickups]
            cost += min(aims, default=abs(px - 120) * .1) + abs(py - 195) * .15
            if best is None or cost < best[0]: best = (cost, b)
        s.last = best[1]
        b = s.last | A
        if v.bombs and not s.bombed and (len(v.bullets) > 8 and v.hp < 5 or best[0] > 160 and v.hp <= 2): b |= B; s.bombed = 60
        return b


class PictureCheck:
    """After the interrupt, the VRAM must be equal to SHADOW below the status line, except
    for changes that did not fit.  Without sprites, SHADOW must be equal to the ground."""
    def __init__(s): s.vram = s.shadow = s.checks = s.maxrects = 0; s.log = []

    def expected(s, m):
        cam = m.w("camera"); r = m.ram
        world = (np.arange(256) + cam) & 0x1FF
        number = r[m.sym["MAP"]:m.sym["MAP"] + 512].reshape(32, 16); cells = (number << 3 | number >> 5)[world >> 4]                # 256 x 16
        tiles = m.upper[m.sym["tile_data"] - 0x8000:][:32 * 256].reshape(-1, 2, 16)
        img = tiles[cells, :, (world & 15)[:, None]].reshape(256, 32)
        out = np.empty((256, 32), np.uint8); out[world & 255] = img
        for e in objects(m):
            rows = int(e[22])
            if not rows: continue
            spr, x, y, skip = int(e[18]), int(e[19]), int(e[20]), int(e[23]); sh = x >> 1 & 3; n = 2 if spr & 128 else 3
            a = 0x3B00 + (spr & 127) * 128 + sh * 32 if n == 2 else 0x6780 + spr * 384 + sh * 96
            d = r[a:a + 2 * n * (6 if n == 2 else 16)].reshape(-1, n, 2)[skip:skip + rows]
            c = min(n, 32 - (x >> 3)); ys = (y + np.arange(rows)) & 255; xs = slice(x >> 3, (x >> 3) + c)
            out[ys, xs] = out[ys, xs] & d[:, :c, 0] | d[:, :c, 1]
        return out

    def check(s, m, name):
        # Called right before an interrupt.  Only if the game has finished the next frame,
        # and is waiting to put it into the list, there is something to compare.
        w = m.sym["wait_shown"]
        if not w <= m.stat(8) < w + 8 or m.b("phase") >= DONE: return False
        s.checks += 1; n = m.b("rect_count"); s.maxrects = max(s.maxrects, n)
        sh = m.ram[0x4000:0x6000].reshape(256, 32).copy(); cam = m.b("camera")
        bad = sh != s.expected(m)
        if bad.any():
            s.shadow += 1
            if len(s.log) < 3: s.log.append(("shadow", name, m.frames, (int(np.nonzero(bad)[0][0]) - cam) & 255, int(np.nonzero(bad)[1][0]), int(bad.sum())))
        # The areas in RECTS are not in the VRAM yet.
        s.sh = sh; s.cam = cam; s.wait = np.zeros((256, 32), bool)
        for x, y, h, w in m.ram[0x7F00:0x7F00 + 4 * n].reshape(-1, 4).tolist(): s.wait[(y + np.arange(h)) & 255, x:x + w] = True
        s.wait[(cam + np.arange(9)) & 255] = True
        return True

    def after(s, m, name):
        bad = (m.vram.reshape(256, 32) != s.sh) & ~s.wait
        if bad.any():
            s.vram += 1
            if len(s.log) < 3: s.log.append(("vram", name, m.frames, (int(np.nonzero(bad)[0][0]) - s.cam) & 255, int(np.nonzero(bad)[1][0]), int(bad.sum())))


def wrong_sprites(m):
    """Compare the sprites that the game has prepared with the art: pixels, shifts and masks."""
    r = m.ram; wrong = []

    def compare(name, art, address, rows, columns):
        art = np.pad(art, ((0, rows - len(art)), (0, columns * 8 - art.shape[1])))
        for shift in range(4):
            p = np.pad(art, 1); p[:, 2 * shift:] = p[:, :p.shape[1] - 2 * shift].copy(); p[:, :2 * shift + 1] = 0
            mask = np.zeros_like(p)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1): mask |= np.roll(p, (dy, dx), (0, 1))
            # Pixels of the outline to the left of the sprite itself do not exist.
            mask = mask[1:-1, 1:-1]; mask[:, :2 * shift] = 0
            got = r[address + shift * rows * columns * 2:][:rows * columns * 2].reshape(rows, columns, 2)
            pixels = np.unpackbits(got, axis=1, bitorder="little")
            if (pixels[..., 1] != p[1:-1, 1:-1]).any(): wrong.append((name, shift, "pixels"))
            if (1 - pixels[..., 0] != mask).any(): wrong.append((name, shift, "mask"))

    bits = lambda a, n: np.unpackbits(m.upper[a - 0x8000:][:16 * n].reshape(16, n), axis=1, bitorder="little")
    for n in range(7):
        compare("small %d" % n, np.unpackbits(m.upper[m.sym["small_data"] - 0x8000 + 6 * n:][:6].reshape(6, 1), axis=1, bitorder="little"), m.sym["SMALL"] + 128 * n, 8, 2)
    own = ("saucer glider balloon", "scarab_open beetle scarab", "seeker drone carrier")[m.b("sector")].split()
    for n, name in enumerate(("ship bank -bank boom1 boom2 boom3 dart %s wasp gunship mine bomber -bomber %s %s" % tuple(own)).split()):
        a = m.sym["gfx_" + name.lstrip("-")]
        if name.lstrip("-") in ("bank", "bomber"): art = bits(a, 2)[:, ::-1 if name[0] == "-" else 1]
        else: art = bits(a, 1); art = np.hstack([art, art[:, ::-1]])
        compare(name, art, m.sym["SPRITES"] + 384 * n, 16, 3)
    return wrong


KITS = [dict(cannon=1, missiles=0, shield_max=8, bombs=2), dict(cannon=2, missiles=1, shield_max=10, bombs=3),
        dict(cannon=3, missiles=1, shield_max=12, bombs=3), dict(cannon=4, missiles=2, shield_max=16, bombs=5)]


def press(m, b, n=12):
    m.frame(b); m.frame(b)
    for _ in range(n): m.frame()


def shop(m, rng):
    """Buy something useful, like a player would."""
    price = [[0, 300, 1000, 2200], [900, 2000]]
    bcd = lambda v: int("%x" % v)
    cur = 5
    for _ in range(12):
        money = bcd(m.w("money")); c, k = m.b("cannon"), m.b("missiles")
        want = None
        if m.b("shield") <= m.b("shield_max") - 2 and money >= 80: want = 2
        elif c < 4 and money >= price[0][c]: want = 0
        elif c >= 2 and k < 2 and money >= price[1][k]: want = 1
        elif c >= 2 and m.b("shield_max") < 16 and money >= 400 + 100: want = 3
        elif m.b("bombs") < 2 and money >= 100: want = 4
        if want is None: break
        while m.b("cursor") != want: press(m, UP if want < m.b("cursor") else DOWN)
        press(m, A)
    while m.b("cursor") != 5: press(m, DOWN)


def game(args):
    seed, delay, first, kit, rom = args
    rng = random.Random(seed); m = new(seed, rom); pic = PictureCheck(); bot = Bot(rng, delay)
    res = dict(seed=seed, missions=[], hurt=collections.Counter(), slow=0, total=0, glitch=0, idle=10**9, sp=0xFFFF, slowm=collections.Counter(), dead=0, ground=0, curve=[])
    for _ in range(150 + seed * 7 % 50): m.frame()
    res["sprites"] = wrong_sprites(m)
    press(m, A, 60)
    if first > 1 or kit:
        # Skip to another mission.
        press(m, A, 30)
        for k, v in KITS[kit].items(): m.poke(k, v); m.poke("saved_copy", v, m.sym[k] - m.sym["saved"])
        m.poke("shield", KITS[kit]["shield_max"]); m.poke("mission", max(first, 1) - 2 & 255); m.poke("phase", DONE)
        for _ in range(100): m.frame()
        press(m, A, 60)
    while len(res["missions"]) < 9 and m.b("ships"):
        mission = m.b("mission"); before = int("%x" % m.w("money")); kit_now = (m.b("cannon"), m.b("missiles"), m.b("shield_max"))
        shop(m, rng)
        m.frame(A); m.frame(A)
        t = 0
        while m.b("phase") >= DONE or m.b("PLAYER") == 0 or t < 40: m.frame(); t += 1
        res["sprites"] += wrong_sprites(m)
        bot.hist.clear(); start = int("%x" % m.w("money")); hp = m.b("shield"); tick = m.b("tick"); f = 0; ready = False
        age, kinds, life, escaped, bullets, lost, boss = [0] * 13, [0] * 13, [], 0, 0, 0, 0
        while m.b("phase") < DONE and f < FRAMES:
            b = bot.decide(m); m.frame(b); f += 1
            if ready: pic.after(m, mission + 1)
            ready = pic.check(m, mission + 1)
            res["dead"] = max(res["dead"], dead_targets(m)); res["ground"] += dead_targets(m) > 0
            # How long do the enemies live, and how much do they shoot?
            o = objects(m); bullets += int((o[index(m, "PLAYER") + 1:, 0] != 0).sum()); boss += m.b("phase") == BOSS
            for i in range(index(m, "GROUND")):
                k = int(o[i][0])
                if 1 <= kinds[i] < PART and k in (0, BOOM): life.append(age[i]) if k == BOOM else None; escaped += k == 0
                if k != kinds[i]: age[i] = 0
                kinds[i] = k; age[i] += 8 <= o[i][5] < 250
            t2 = m.b("tick"); res["total"] += 1
            if t2 == tick: res["slow"] += 1; res["slowm"][mission + 1] += 1
            tick = t2; res["idle"] = min(res["idle"], m.halted); res["glitch"] += m.glitches
            h = m.b("shield")
            if m.b("phase") == DEAD and hp < 0: h = hp      # Already counted.
            elif h < hp or m.b("phase") == DEAD:
                v = bot.hist[-1]
                e = min(v.enemies, key=lambda e: abs(e[1] - v.x) + abs(e[2] - v.y), default=(0, 999, 999, 0, 0, 0))
                d = min([abs(x - 4 - v.x) + abs(y - 4 - v.y) for x, y, _, _ in v.bullets] + [999])
                res["hurt"][(mission + 1, "bullet" if d < 30 else NAMES[e[0]])] += 1
                if m.b("phase") == DEAD: h = -1
            lost += max(0, hp - h); hp = h
        res["missions"].append((mission + 1, m.b("phase") == DONE, f, int("%x" % m.w("money")) - start, m.b("shield"), kit_now))
        res["curve"].append((mission + 1, np.mean(life or [0]), 100 * escaped / max(1, escaped + len(life)), bullets / f, lost, m.b("shield_max"), boss / 50))
        res["sp"] = min(res["sp"], m.stat(7))
        if f >= FRAMES: res["stuck"] = (mission + 1, m.b("phase"), m.stat(8)); break
        for _ in range(100): m.frame()
        press(m, A, 60)
        if mission == 8 and m.b("tour"):
            for _ in range(60): m.frame()
            press(m, A, 60); break
    res.update(pic=(pic.checks, pic.shadow, pic.vram, pic.maxrects), log=pic.log, bad=m.stat(4))
    m.close(); return res


if __name__ == "__main__":
    rom = "rom" in sys.argv; a = [int(x) for x in sys.argv[1:] if x != "rom"] + [None] * 4
    n, delay, first, kit = a[0] or 12, 8 if a[1] is None else a[1], a[2] or 1, a[3] or 0
    new(1, rom).close()
    with multiprocessing.Pool(min(n, int(os.environ.get("JOBS", 2)))) as p:
        rs = p.map(game, [(1 + i, delay, first, kit, rom) for i in range(n)], chunksize=1)
    per = collections.defaultdict(list)
    for r in rs:
        for e in r["missions"]: per[e[0]].append(e)
    for k in sorted(per):
        l = per[k]
        print("mission %d: played %d, won %d, %.0f s, earned %.0f, shield left %.1f, slow %.1f%%, cannon %.1f missiles %.1f" % (k, len(l), sum(e[1] for e in l), sum(e[2] for e in l) / len(l) / 50,
              sum(e[3] for e in l) / len(l), sum(e[4] for e in l) / len(l), 100 * sum(r["slowm"][k] for r in rs) / sum(e[2] for e in l), sum(e[5][0] for e in l) / len(l), sum(e[5][1] for e in l) / len(l)))
    print("mission: seconds an enemy lives, % that escape, bullets in the air, shield units lost (of), seconds with the boss")
    for k in sorted(per):
        c = np.mean([e[1:] for r in rs for e in r["curve"] if e[0] == k], 0); print("   %d:  %.1f  %3.0f%%  %4.1f  %5.1f (%.0f)  %.0f" % (k, c[0] / 50, *c[1:]))
    print("won the game:", sum(any(e[0] == 9 and e[1] for e in r["missions"]) for r in rs), "of", n)
    h = collections.Counter()
    for r in rs:
        for (k, w), c in r["hurt"].items(): h[w] += c
    print("hurt by", h.most_common())
    print("slow frames %.2f%%" % (100 * sum(r["slow"] for r in rs) / sum(r["total"] for r in rs)), "glitches", sum(r["glitch"] for r in rs), "min sp", hex(min(r["sp"] for r in rs)), "bad accesses", sum(r["bad"] for r in rs))
    print("sprites that differ from the art:", sorted(set(sum((r["sprites"] for r in rs), []))) or "none")
    print("targets that cannot be hit: in %.1f%% of the frames, at most %d at once" % (100 * sum(r["ground"] for r in rs) / sum(r["total"] for r in rs), max(r["dead"] for r in rs)))
    print("picture: checks, wrong shadow, wrong vram, most areas:", [f(r["pic"][i] for r in rs) for i, f in enumerate((sum, sum, sum, max))])
    for r in rs:
        if r["log"] or "stuck" in r: print("  seed", r["seed"], r.get("stuck", ""), r["log"])
