"""Access to LAMPLIGHTER in the headless machine model, see ../library/tools/machine.py."""
import os, sys
from types import SimpleNamespace
HERE = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(HERE, "..")
os.environ.setdefault("MACHINE_BUILD", os.path.join(root, "build"))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, load_symbols, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
SYM = os.path.join(root, "build", "game.sym")
ROM = os.path.join(root, "lamplighter.bin")
G_SIZE, LAMP_SIZE, THING_SIZE = 40, 6, 3


def records(reached, marks=()):
    """What the RAM has at RECORDS from before a reset."""
    data = [reached, *marks] + [0] * (14 - len(marks))
    total = 0x5A
    for v in data: total = ((total << 1 | total >> 7) + v) & 255
    return data + [total]


def new(seed=1, record=()):
    """The machine after power-up."""
    m = Machine(ROM, SYM, seed)
    m.ram[m.sym["RECORDS"]:][:len(record)] = record
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    return m


def wait(m, done, frames=900):
    while not done(): m.frame(); frames -= 1; assert frames, "The game does not go on"


def press(m, buttons, frames=4):
    for _ in range(frames): m.frame(buttons)
    for _ in range(3): m.frame()


def begin(level=0, seed=1):
    """The machine at the first step of a level."""
    m = new(seed, records(level))
    wait(m, lambda: m.b("ready") > 2)
    while m.b("no_thief"): press(m, A)
    for _ in range(110): m.frame()
    m.poke("ready", 0)
    press(m, A)
    wait(m, lambda: m.b("ready") and m.b("list_ready"))
    return m


def step(m, buttons=0):
    """One step of the game with these buttons.  Afterwards it is finished, and its picture waits for the next vertical
    blank, so that nothing is half done.  Returns the number of frames."""
    n = m.b("ready"); frames = 0
    while m.b("ready") == n or not m.b("list_ready") and not m.b("outcome"):
        m.frame(buttons); frames += 1; assert frames < 60, "No step"
    return frames


def guards(m):
    found = []
    for i in range(4):
        a = m.sym["guards"] + i * G_SIZE
        if m.b(a): found.append(SimpleNamespace(i=i, **{n.lower()[2:]: m.b(a + m.sym[n]) for n in m.sym if n.startswith("G_") and n != "G_SIZE"}))
    return found
