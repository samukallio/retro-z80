"""Access to GALLEY in the headless machine model, see ../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
from gfx import ITEMS, TILES, load_kitchens
root = os.path.join(HERE, "..")
SYM = os.path.join(root, "build", "game.sym")
FRAME = 159744
ITEM = {n: i + 1 for i, n in enumerate(ITEMS)}
KIND = {n: i for i, n in enumerate(TILES)}
LIMIT = 16                                      # KITCHEN_LIMIT


def image():
    """Path of a ROM with a jump to the RAM, and the real upper half."""
    path, top = (os.path.join(root, "build", f) for f in ("stub.bin", "upper.bin"))
    if not os.path.exists(path) or os.path.getmtime(path) < os.path.getmtime(top):
        data = (bytes([0xC3, 0x00, 0x7F]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\0") + open(top, "rb").read()
        new = path + str(os.getpid())
        open(new, "wb").write(data.ljust(0x8000, b"\0"))
        try: os.replace(new, path)
        except PermissionError: return new      # Another process reads the old one.
    return path


class Game:
    """One machine.  It counts everything that should not happen."""
    def __init__(s, seed=1, rom=False, records=None):
        if rom: s.m = Machine(os.path.join(root, "galley.bin"), SYM, seed)
        else:
            # The ROM jumps to a piece of code that replaces it with the RAM.
            s.m = m = Machine(image(), SYM, seed)
            game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
            m.ram[:len(game)] = game
            m.ram[0x3500:0x3E80] = 0
            m.ram[0x7F00:0x7F05] = [0xD3, 0x1C, 0xC3, 0, 0]
        if records is not None: s.m.ram[0x3E80:0x3E80 + len(records)] = records
        s.S = s.m.sym; s.rom = rom
        s.m.l.machine_code_limit(s.m.m, s.S["fixed_end"])
        s.glitches = s.worst = s.checks = 0; s.slow = []; s.wrong = []; s.playing = False; s.log = []; s.check_every = 1
        s.run((460 if rom else 40) + 7 * seed)          # The orders depend on the time in the title.

    b = property(lambda s: s.m.b)
    w = property(lambda s: s.m.w)
    def poke(s, name, v, off=0): s.m.poke(name, v, off)
    def page(s, name): return s.m.ram[s.S[name]:][:256]

    def run(s, n=1, a=0, b=0):
        m = s.m
        for _ in range(n):
            m.frame(a, b); s.glitches += m.glitches
            if s.playing:
                s.log.append((a, b))
                if not m.stat(3): s.slow.append(m.frames)
                else:
                    s.worst = max(s.worst, FRAME - m.halted)
                    if m.frames % s.check_every == 0 and m.b("frame_ready") and m.halted: s.compare()

    def compare(s):
        """Is the picture what it should be after the next interrupt?"""
        m, S = s.m, s.S; s.checks += 1
        vram = m.vram.copy()
        g = m.ram[m.w("list_start"):][:m.b("list_blocks") * 48].reshape(-1, 6).astype(int)
        for i in range(4): vram[((g[:, 0] | g[:, 1] << 8) + i) & 0x1FFF] = g[:, 2 + i]
        shadow, back = (m.ram[a:a + 0x2000].reshape(256, 32) for a in (0x4000, 0x6000)); vram = vram.reshape(256, 32)
        dirty = np.repeat(np.unpackbits(m.ram[S["DIRTY"]:][:256].reshape(256, 1), axis=1, bitorder="little"), 4, 1).astype(bool)
        bad = int(((shadow != vram) & ~dirty).sum())
        # Without the things that move, there is only the background.
        free = np.ones((256, 32), bool)
        for r, c, h, w in m.ram[S["rects"]:m.w("rects_next")].reshape(-1, 4).astype(int): free[r:r + h, c:c + w] = False
        p = m.ram[m.w("plots_next"):S["plots_end"]].reshape(-1, 2).astype(int); free.reshape(-1)[(p[:, 0] | p[:, 1] << 8) - 0x4000] = False
        moved = int(((shadow != back) & free).sum())
        if (bad or moved) and len(s.wrong) < 9: s.wrong.append((m.frames, bad, moved))
        elif bad or moved: s.wrong.append(0)

    def press(s, a=0, b=0, after=3): s.run(2, a, b); s.run(after)

    def start(s, kitchen=0, players=1, orders=None):
        """From the title to the first frame of a kitchen."""
        s.playing = False; m = s.m
        for k in range(kitchen):
            i = k + LIMIT * (players - 1)
            if not m.b("record_stars", i): m.poke("record_stars", 1, i)
        while m.b("cursor") != players - 1: s.press(DOWN)
        s.press(A, after=30)
        n = 0
        while m.b("cursor") != kitchen:
            s.press(RIGHT if m.b("cursor") < kitchen else LEFT, after=12); n += 1; assert n < 40
        s.press(A, after=60); s.press(A, after=8)
        n = 0
        while m.b("tick") == 0: s.run(); n += 1; assert n < 120, n
        s.playing = True

    def read(s, row, column=0, count=32):
        """The text in the picture."""
        m = s.m; top = open(os.path.join(root, "build", "upper.bin"), "rb").read()[s.S["font_data"] - 0x8000:]; font = {}
        for i in range(0x20, 0x60): font.setdefault(top[(i - 0x20) * 8:][:8], chr(i))
        v = m.vram.reshape(256, 32); return "".join(font.get(v[row:row + 8, c].tobytes(), "?") for c in range(column, column + count))

    # The kitchen
    def cook(s, i):
        a = "cook%d" % (i + 1); S = s.S; f = lambda n: s.m.b(a, S["C_" + n])
        return dict(x=f("X") + 0, px=s.m.b(a, 1), py=s.m.b(a, 3), dir=f("DIR"), held=f("HELD"), works=f("WORKS"), front=f("FRONT"), aim=f("AIM"))
    def set_cook(s, i, **k):
        for n, v in k.items(): s.m.poke("cook%d" % (i + 1), v, s.S["C_" + n])
    def place(s, i, cell, dir=3, held=0):
        y, x = divmod(cell, 16); a = s.S["cook%d" % (i + 1)]
        s.m.ram[a:a + 4] = [0, 16 + 16 * x, 0, 56 + 16 * y]; s.set_cook(i, DIR=dir, HELD=held, AIM=0)
    def orders(s): return [tuple(int(v) for v in r) for r in s.m.ram[s.S["orders"]:][:15].reshape(5, 3)]
    def movers(s): return s.m.ram[s.S["movers"]:][:s.S["M_SIZE"] * s.S["MOVER_COUNT"]].reshape(-1, s.S["M_SIZE"]).copy()

    def stray(s): return s.m.bad_accesses + s.m.stat(5)
    def errors(s): return "slow %d/%d, picture %d/%d, glitches %d, stray %d, worst %.1f ms" % (
        len(s.slow), len(s.log), len(s.wrong), s.checks, s.glitches, s.stray(), s.worst / 8000)
    def clean(s, slow=0): return not (len(s.slow) > slow or s.wrong or s.glitches or s.stray())
