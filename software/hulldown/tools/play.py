"""Access to HULL DOWN in the headless machine model, see ../library/tools/machine.py."""
import math, os, sys
from types import SimpleNamespace
HERE = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(HERE, "..")
os.environ.setdefault("MACHINE_BUILD", os.path.join(root, "build"))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
SYM = os.path.join(root, "build", "game.sym")
ENEMIES, E_SIZE = 3, 34
signed = lambda v: (v + 32768) % 65536 - 32768


def new(seed=1, rom=False, start=0, record=()):
    """The machine after power-up, with the finished ROM, or with the game already unpacked.  start =
    address at which it starts then.  record = what the RAM has at $3E00 from before a reset."""
    if rom:
        m = Machine(os.path.join(root, "hulldown.bin"), SYM, seed)
        m.ram[0x3E00:0x3E00 + len(record)] = record
        while not m.b("music_on") or m.b("demo") != 1 or m.ram[0x66] != 0xF5 or m.ram[0] != 0x31: m.frame()
    else:
        # The ROM jumps to a piece of code that replaces it with the RAM.
        stub = os.path.join(root, "build", "start.bin")
        if not os.path.exists(stub): open(stub, "wb").write(bytes([0xC3, 0x80, 0x7F]).ljust(0x66, b"\0") + b"\xED\x45")
        m = Machine(stub, SYM, seed)
        game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
        m.ram[:len(game)] = game
        m.ram[0x3800:0x3F80] = 0
        m.ram[0x3E00:0x3E00 + len(record)] = record
        m.ram[0x7F80:0x7F85] = [0xD3, 0x1C, 0xC3, start & 255, start >> 8]
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    return m


def begin(seed=1, rom=False):
    """The machine at the start of a game."""
    m = new(seed, rom)
    for _ in range(60 + seed * 7): m.frame()
    for _ in range(4): m.frame(A)
    while m.b("demo") or not m.b("wave"): m.frame()
    return m


def enemies(m):
    found = []
    for i in range(ENEMIES):
        a = m.sym["enemies"] + i * E_SIZE
        if not m.b(a): continue
        x, z = signed(m.w(a + 2) - m.w("cam_x")), signed(m.w(a + 4) - m.w("cam_z"))
        found.append(SimpleNamespace(
            i=i, state=m.b(a), x=x, z=z, distance=math.hypot(x, z), heading=m.w(a + 6), ground=m.w(a + 10), kind=m.w(a + 14),
            speed=(m.b(a + 16) ^ 128) - 128, health=m.b(a + 17), aim=m.b(a + 20), cover=m.b(a + 29)))
    return found
