"""Access to HULL DOWN in the headless machine model, see ../library/tools/machine.py."""
import math, os, sys
from types import SimpleNamespace
HERE = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(HERE, "..")
os.environ.setdefault("MACHINE_BUILD", os.path.join(root, "build"))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, load_symbols, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
SYM = os.path.join(root, "build", "game.sym")
ENEMIES, E_SIZE = 3, 34
signed = lambda v: (v + 32768) % 65536 - 32768


def new(seed=1, program=None, record=()):
    """The machine after power-up.  program = (address, bytes) that runs instead of the title.  record = what the
    RAM has at RECORD from before a reset."""
    path = os.path.join(root, "hulldown.bin")
    if program:
        start, code = program
        s = load_symbols(SYM); image = bytearray(open(path, "rb").read()); image[start:start + len(code)] = code
        title = bytes([0xC3, s["title"] & 255, s["title"] >> 8]); a = image.index(title, s["boot"] - 0x4000)
        image[a + 1:a + 3] = start & 255, start >> 8
        path = os.path.join(root, "build", "program%d.bin" % os.getpid()); open(path, "wb").write(image)
    m = Machine(path, SYM, seed)
    if program: os.remove(path)
    m.ram[m.sym["RECORD"]:][:len(record)] = record
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    return m


def wait(m, done, frames=500):
    while not done(): m.frame(); frames -= 1; assert frames, "The game does not go on"


def begin(seed=1, mission=0):
    """The machine at the start of the endless waves, or of a mission."""
    m = new(seed, record=() if not mission else [0, 0, 0x5A, 0xA5, mission, 255 - mission])
    for _ in range(60 + seed * 7): m.frame()
    if not mission:
        for _ in range(4): m.frame(DOWN)
        for _ in range(8): m.frame()
    for _ in range(4): m.frame(A)
    if mission:
        wait(m, lambda: m.b("static"))
        for _ in range(60): m.frame()
        for _ in range(4): m.frame(A)
    wait(m, lambda: not m.b("demo") and not m.b("static") and m.b("wave"))
    return m


def enemies(m, count=ENEMIES):
    found = []
    for i in range(count):
        a = m.sym["enemies"] + i * E_SIZE
        if not m.b(a): continue
        x, z = signed(m.w(a + 2) - m.w("cam_x")), signed(m.w(a + 4) - m.w("cam_z"))
        found.append(SimpleNamespace(
            i=i, state=m.b(a), x=x, z=z, distance=math.hypot(x, z), heading=m.w(a + 6), ground=m.w(a + 10), kind=m.w(a + 14),
            speed=(m.b(a + 16) ^ 128) - 128, health=m.b(a + 17), aim=m.b(a + 20), cover=m.b(a + 29)))
    return found
