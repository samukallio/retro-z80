"""Run CRYPT in the headless machine model of the library, and read its state."""
import os, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(ROOT, "..", "library", "tools"))
import numpy as np
from machine import *

ROM = "rom" in sys.argv
NAMES = ("none hero rat bat archer slime blob toad boar guard open fuse witch ogre ghost totem necro imp priest golem bones barrel crate bomb "
         "king king1 king2 king3").split()
TYPE = {n: i for i, n in enumerate(NAMES)}
ITEMS = ("none sword spear axe hammer rapier knives hook bombs swap frost leap gust crate flame heart shield boots thorns feather "
         "fang pouch purse cloak key potion coin merchant price15 price25 price40 price60").split()
ITEM = {n: i for i, n in enumerate(ITEMS)}
STEP = [-1, 1, -16, 16, -17, -15, 15, 17]
FLOOR, GRASS, SPIKES, STAIRS, PORTAL, PIT, WALL, EDGE = range(8)
HEROES = "knight", "hunter", "thief", "wizard"
CHARMS = ITEMS[16:24]
PAGES = dict(map=0x6000, occ=0x6100, harm=0x6300, marks=0x6400, taken=0x6500, steps=0x6600, items=0x6700, hot=0x6C00, fire=0x6D00)
FIELDS = "type square health sleep phase intent dir arg x y dx dy shield boom".split()


class Thing:
    def __init__(s, slot, data):
        s.slot = slot; s.name = NAMES[data[0]]
        for k, v in zip(FIELDS, data): setattr(s, k, int(v))


class Game:
    """One machine.  It counts everything that should not happen."""
    def __init__(s, seed=1, rom=ROM):
        path = lambda f: os.path.join(ROOT, f)
        if rom: s.m = Machine(path("crypt.bin"), path("build/game.sym"), seed)
        else:
            # The ROM jumps to a piece of code that replaces it with the RAM, where the game already is.
            stub = path("build/stub.bin")
            upper = open(path("build/upper.bin"), "rb").read(); rom = (bytes([0xC3, 0x00, 0x7E]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\xFF") + upper.ljust(0x4000, b"\xFF")
            if not os.path.exists(stub) or open(stub, "rb").read() != rom: open(stub, "wb").write(rom)
            s.m = Machine(stub, path("build/game.sym"), seed)
            game = np.fromfile(path("build/game.bin"), np.uint8)[:s.m.sym["code_end"]]
            s.m.ram[:len(game)] = game
            s.m.ram[0x3C00:0x3F80] = 0
            s.m.ram[0x7E00:0x7E05] = [0xD3, 0x1C, 0xC3, 0, 0]
        s.S = s.m.sym; s.glitches = s.late = 0; s.worst = 0
        for _ in range(450 if rom else 30): s.m.frame()
        s.m.l.machine_code_limit(s.m.m, s.S["code_end"])

    def frame(s, buttons=0):
        s.m.frame(buttons); s.glitches += s.m.glitches
        return s

    def frames(s, n, buttons=0):
        for _ in range(n): s.frame(buttons)

    def press(s, buttons, after=1):
        """Press for two frames.  One is not enough while the game makes up for a slow frame."""
        s.frames(2, buttons); s.frames(after)

    def start(s, seed=None, floor=1, hero=0):
        s.poke("hero_kind", hero)
        if seed is not None: s.m.poke("seed", seed & 255); s.m.poke("seed", (seed >> 8) | 1, 1)
        s.press(A, 30)
        s.settle()
        if floor > 1: s.go_to(floor)

    def go_to(s, floor):
        """Leave the current floor by its stairs."""
        s.poke("floor", floor - 1); s.poke("has_key", 1); s.poke("shop", int(floor > 1 and floor % 4 == 1))      # The merchant comes before.
        s.poke("stairs_square", s.hero.square); s.act(B); s.settle()

    def settle(s, most=200):
        """Until the game waits for the player.  Returns the number of frames."""
        for n in range(most):
            s.frame()
            if s.waiting(): s.worst = max(s.worst, n); return n
        raise RuntimeError("the game does not wait for the player")

    def waiting(s):
        """Everything is shown, and the game waits for the player."""
        return bool(s.b("ready") and s.b("frame_ready") and not s.m.ram[0x3C00:0x3D00].any() and not s.m.ram[0x6800:0x68D0].any()) or s.over

    def act(s, buttons, aim=0):
        """One action, and everything that follows.  With aim, A is held before the direction."""
        if aim: s.frames(3, A); s.frames(2, A | buttons); s.frame(A); s.settle(); s.settle()
        else: s.frames(2, buttons); s.settle()
        while s.b("input_state") and not s.over: s.settle()      # Or the next one would not be a new press.

    def b(s, n, o=0): return s.m.b(n, o)
    def poke(s, n, v, o=0): s.m.poke(n, v, o)
    def page(s, n): return s.m.ram[PAGES[n]:PAGES[n] + 256]
    over = property(lambda s: s.b("run_over"))
    gold = property(lambda s: int("%04x" % s.m.w("gold")))
    health = property(lambda s: s.hero.health)
    hero = property(lambda s: Thing(0x10, s.m.ram[0x6A10:0x6A20]))

    def things(s):
        return [Thing(i, s.m.ram[0x6A00 + i:0x6A10 + i]) for i in range(0x20, 0x100, 16) if s.m.ram[0x6A00 + i]]

    def room(s, *rows):
        """An empty floor, where the things are put by hand.  The hero is in the middle, at square $57."""
        m = np.full((16, 16), EDGE, np.uint8); m[1:12, 1:15] = FLOOR
        s.page("map")[:] = m.ravel()
        for p in "occ", "harm", "marks", "taken", "items", "hot", "fire": s.page(p)[:] = 0
        for n in "burning", "portals", "region", "boss", "shop": s.poke(n, 0)
        s.poke("portals", 0, 1)
        s.m.ram[0x6A20:0x6B00] = 0; s.poke("spike_time", 0); s.poke("has_key", 0); s.poke("stairs_square", 0xB1)
        s.page("map")[0xB1] = STAIRS
        s.place_hero(0x57); s.redraw()

    def redraw(s):
        """Show what was changed by hand."""
        s.m.ram[0x6800:0x68D0] = 1; s.settle(); s.settle()

    def place_hero(s, q):
        s.page("occ")[s.hero.square] = 0; s.page("occ")[q] = 0x10
        r = s.m.ram[0x6A10:0x6A20]; r[1] = q; r[8] = (q & 15) * 16; r[9] = q & 0xF0

    def put(s, name, q, **fields):
        for i in range(0x20, 0x100, 16):
            r = s.m.ram[0x6A00 + i:0x6A10 + i]
            if not r[0]: break
        r[:] = 0; r[0] = TYPE[name]; r[1] = q; r[2] = s.b("thing_data", (TYPE[name] - 1) * 4)
        r[8] = (q & 15) * 16; r[9] = q & 0xF0; s.page("occ")[q] = i
        for k, v in fields.items(): r[FIELDS.index(k)] = v
        return i

    def at(s, q):
        return next((t for t in s.things() if t.square == q), None)

    def find(s, name): return [t for t in s.things() if t.name == name]

    def errors(s):
        """Stray memory accesses."""
        return s.glitches, s.m.stat(4), s.m.stat(5)
