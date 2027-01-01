"""Access to PING in the headless machine model, see ../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
root = os.path.join(HERE, "..")
SYM = os.path.join(root, "build", "game.sym")
SWITCH = 0x7E00


def new(seed=1, rom=False):
    """The machine after power-up, with the finished ROM, or with the game already unpacked."""
    if rom: m = Machine(os.path.join(root, "ping.bin"), SYM, seed)
    else:
        m = Machine(stub(), SYM, seed)
        game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
        m.ram[:len(game)] = game
        m.ram[m.sym["VARS"]:m.sym["VARS_LIMIT"]] = 0
        m.ram[SWITCH:SWITCH + 5] = [0xD3, 0x1C, 0xC3, 0, 0]
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    return m


def stub():
    """An image with the data of the upper ROM, which only replaces the lower one with the RAM."""
    name = os.path.join(root, "build", "stub.bin")
    image = (bytes([0xC3, SWITCH & 255, SWITCH >> 8]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\xFF")
    image += open(os.path.join(root, "build", "upper.bin"), "rb").read().ljust(0x4000, b"\xFF")
    if not os.path.exists(name) or open(name, "rb").read() != image:
        temp = "%s.%d" % (name, os.getpid())                # Others may be reading it.
        open(temp, "wb").write(image); os.replace(temp, name)
    return name


def upper(sym, name, size):
    """Data in the upper ROM."""
    data = np.fromfile(os.path.join(root, "build", "upper.bin"), np.uint8)
    return data[sym[name] - 0x8000:][:size].copy()
