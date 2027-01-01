"""Check the parts of the game that the bot rarely gets to see, with the finished ROM.

  python tools/test.py
"""
import random, sys
from bot import *

failed = 0


def check(name, ok, *info):
    global failed
    failed += not ok
    print("ok    " if ok else "FAILED", name, *info)


def start(seed=1, **values):
    """A new game, with some variables changed."""
    m = new(seed)
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    for _ in range(150): m.frame()
    m.frame(A); m.frame()
    for _ in range(40): m.frame()
    for k, v in values.items(): m.poke(k, v)
    return m


def until(m, done, limit=4000, bot=None, each=None):
    for i in range(limit):
        if done(): return True
        if each: each()
        m.frame(bot.decide(m) if bot else 0)
    return False


def press(m, b):
    for _ in range(3): m.frame(b)
    for _ in range(12): m.frame()


def in_menu(m): return m.b("perk_choice") or m.b("perk_choice", 1)


def to_shop(m, stage=3):
    """Play to the end of a stage with a boss, and win quickly."""
    m.poke("stage", stage - 2); m.poke("rows_left", 1)
    def help():
        m.poke("hp", 4)
        if m.b("boss_phase") == 2 and m.b("boss_hp") > 1: m.poke("boss_hp", 1)
    bot = Bot(random.Random(stage), 5, .01)
    assert until(m, lambda: in_menu(m), 9000, bot, help), "no end of the first stage"
    for _ in range(60): m.frame()
    press(m, A)
    for k in range(3): m.poke("perk_choice", 0, k)
    assert until(m, lambda: m.b("in_shop"), 20000, bot, help), "no end of the boss"
    for _ in range(60): m.frame()


def gems(m): return int("%x" % m.w("gems"))


def test_shop():
    m = start(7); to_shop(m)
    def put(n): v = int(str(n), 16); m.poke("gems", v & 255); m.poke("gems", v >> 8, 1)
    put(19); m.poke("hp", 2); press(m, A)
    check("shop: too poor for a repair", m.b("hp") == 2 and gems(m) == 19)
    put(300); press(m, A); press(m, 0)
    for _ in range(50): m.frame()
    check("shop: repair", m.b("hp") == 3 and gems(m) == 280, m.b("hp"), gems(m))
    press(m, A)
    for _ in range(50): m.frame()
    check("shop: repair again", m.b("hp") == 4 and gems(m) == 260)
    press(m, A)
    check("shop: nothing to repair", m.b("hp") == 4 and gems(m) == 260)
    press(m, DOWN); want = m.b("shop_weapon"); before = m.b("weapon"); press(m, A)
    for _ in range(50): m.frame()
    check("shop: weapon", m.b("weapon") == want != before and gems(m) == 225)
    press(m, DOWN); press(m, DOWN)
    c = m.b("cursor"); press(m, UP)
    while m.b("cursor") < 2: press(m, DOWN)
    while m.b("cursor") > 2: press(m, UP)
    top = m.b("hp_max"); press(m, A)
    for _ in range(50): m.frame()
    check("shop: lunch box", m.b("hp_max") == top + 1 and gems(m) == 155, gems(m))
    while m.b("cursor") < 2: press(m, DOWN)
    press(m, A)
    check("shop: only once", m.b("hp_max") == top + 1 and gems(m) == 155)
    press(m, DOWN); press(m, A)
    for _ in range(50): m.frame()
    check("shop: upgrade", gems(m) == 95 and m.b("shop_sold", 3) == 1)
    while m.b("cursor") < 4: press(m, DOWN)
    press(m, A)
    check("shop: leave", until(m, lambda: in_menu(m), 100))
    m.close()


PERKS = [("ammo_max", 16), ("hp_max", 8), ("perk_magnet", 1), ("perk_spring", 1), ("perk_heavy", 1), ("perk_recycle", 1), ("perk_shrapnel", 1), ("perk_rich", 2),
         ("nova_combo", 2), None, ("perk_hat", 1), ("perk_rivets", 2), ("perk_oil", 2), ("perk_spare", 1), ("perk_coffee", 1), ("perk_cutter", 1)]


def test_few_upgrades():
    """The menus must not hang when nearly everything has been taken."""
    for left in range(0, 4):
        m = start(11 + left)
        for p in [p for p in PERKS if p][left:]: m.poke(*p)
        m.poke("rows_left", 1); bot = Bot(random.Random(left), 5, .01)
        ok = until(m, lambda: in_menu(m), 9000, bot, lambda: m.poke("hp", 4))
        for _ in range(60): m.frame()
        n = m.b("perk_count"); s = m.b("stage"); press(m, A)
        check("upgrades: %d left and the first aid" % left, ok and n == min(3, left + 1) and m.b("stage") == s + 1, n)
        m.close()
    m = start(5)
    for p in PERKS:
        if p: m.poke(*p)
    m.poke("hp_max", 4)
    try: to_shop(m); ok = m.b("shop_perk") == 9
    except AssertionError as e: ok = False; print(e)
    check("shop: everything taken", ok)
    m.close()


def test_hits():
    m = start(3, hat_on=1)
    hit = lambda: (m.poke("hurt_timer", 0), m.poke("freeze", 0))
    def hurt():
        """Put a ghost onto the player."""
        o = m.sym["OBJECTS"]; h = (m.b("hp"), m.b("hat_on")); hit()
        for _ in range(8):
            r = m.ram; r[o + 16:o + 32] = [7, 0, r[o + 2], 0, r[o + 4], 0, 0, 0, 0, 0, 1, 16, 255, 0, 0, 0]
            m.frame()
            if (m.b("hp"), m.b("hat_on")) != h: break
        r[o + 16] = 0
        for _ in range(4): m.frame()
    m.poke("hp", 4); hurt()
    check("hard hat", m.b("hp") == 4 and m.b("hat_on") == 0)
    hurt(); check("no hat", m.b("hp") == 3)
    m.poke("hp", 1); m.poke("perk_spare", 1); hurt()
    check("spare Bob", m.b("hp") == 2 and m.b("perk_spare") == 0, m.b("hp"))
    m.close()


def test_first_boss():
    """One heart before the first boss, but not more than fit, and not before the others."""
    for stage, hp, want in (2, 1, 2), (2, 4, 4), (5, 1, 1):
        m = start(31, stage=stage, boss_stage=1, hp_max=4)
        m.poke("hp", hp); m.poke("rows_left", 50)
        ok = until(m, lambda: m.b("boss_phase") == 1, 300, None, lambda: m.poke("hurt_timer", 50))
        m.frame()
        check("first boss: stage %d with %d hearts" % (stage + 1, hp), ok and m.b("hp") == want, m.b("hp"))
        m.close()


def test_weapons():
    for w in range(7):
        m = start(20 + w, weapon=w, perk_oil=2, perk_rivets=2); p = PictureCheck(); rng = random.Random(w); most = 0; kills = 0
        bot = Bot(rng, 5, .01)
        for f in range(1500):
            m.poke("hp", 4); m.poke("weapon", w); m.poke("ammo", 8); m.poke("rows_left", 60)
            m.frame(A if f % 30 < 24 else bot.decide(m)); p.check(m)
            most = max(most, int((m.ram[m.sym["SHOTS"]:m.sym["SHOTS"] + 128:16] != 0).sum())); kills = max(kills, m.b("combo_best"))
        check("weapon %d" % w, most > 0 and not p.events and m.stat(4) == 0 and m.stat(5) == 0, "shots", most, "combo", kills, dict(p.events))
        m.close()


def test_late():
    """The areas start over after the fourth, and the bosses get stronger."""
    for stage, name in (15, 0), (24, 3), (255, 2):
        m = start(stage); hp = []
        m.poke("stage", stage - 1 - (stage != 255)); m.poke("rows_left", 1)
        m.poke("hp_max", 8); bot = Bot(random.Random(stage), 5, .01)
        def help():
            m.poke("hp", 8)
            if m.b("boss_phase") == 2 and m.b("boss_hp") > 1: hp.append(m.b("boss_hp")); m.poke("boss_hp", 1)
        if stage != 255:
            until(m, lambda: in_menu(m), 9000, bot, help)
            for _ in range(60): m.frame()
            press(m, A)
            for k in range(3): m.poke("perk_choice", 0, k)
        else: m.poke("boss_stage", 1); m.poke("area", 0)
        ok = until(m, lambda: m.b("in_shop"), 40000, bot, help)
        check("stage %d" % stage, ok and m.stat(5) == 0 and m.stat(4) == 0, "hit points of the boss", max(hp or [0]), "area", m.b("area"))
        m.close()


def test_gems():
    m = start(9); r = m.ram
    for name in ("gems", "gems_total"): m.poke(name, 0x98); m.poke(name, 0x99, 1)
    bot = Bot(random.Random(9), 5, .01)
    until(m, lambda: m.w("gems") == 0x9999 and m.frames > 3000, 6000, bot, lambda: (m.poke("hp", 4), m.poke("rows_left", 60)))
    check("gems stop at 9999", m.w("gems") == 0x9999 and m.w("gems_total") == 0x9999, "%x" % m.w("gems"))
    m.close()


if __name__ == "__main__":
    for t in (test_shop, test_few_upgrades, test_hits, test_first_boss, test_weapons, test_gems, test_late): t()
    print("%d problems" % failed)
    sys.exit(bool(failed))
