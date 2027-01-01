"""Access to RIPOSTE in the headless machine model, see ../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); root = os.path.join(HERE, "..")
os.environ.setdefault("MACHINE_BUILD", os.path.join(root, "build"))
sys.path.append(os.path.join(root, "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
SYM = os.path.join(root, "build", "game.sym")
FRAME = 159744


def image():
    """Path of a ROM with a jump to the RAM, and the real upper half."""
    path, top = (os.path.join(root, "build", f) for f in ("stub.bin", "upper.bin"))
    if not os.path.exists(path) or os.path.getmtime(path) < os.path.getmtime(top):
        data = (bytes([0xC3, 0x00, 0x7F]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\0") + open(top, "rb").read()
        open(path + str(os.getpid()), "wb").write(data.ljust(0x8000, b"\0")); os.replace(path + str(os.getpid()), path)
    return path


def new(seed=1, rom=False):
    """The machine after power-up, with the finished ROM, or with the game already unpacked."""
    if rom: m = Machine(os.path.join(root, "riposte.bin"), SYM, seed)
    else:
        # The ROM jumps to a piece of code that replaces it with the RAM.
        m = Machine(image(), SYM, seed)
        game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
        m.ram[:len(game)] = game
        m.ram[0x3C00:0x3F80] = 0
        m.ram[0x7F00:0x7F05] = [0xD3, 0x1C, 0xC3, 0, 0]
    m.l.machine_code_limit(m.m, m.sym["fixed_end"])
    return m
