"""Access to APEX in the headless machine model, see ../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
root = os.path.join(HERE, "..")
SYM = os.path.join(root, "build", "game.sym")


def new(seed=1, rom=False):
    """The machine after power-up, with the finished ROM, or with the game already unpacked."""
    if rom: return Machine(os.path.join(root, "apex.bin"), SYM, seed)
    # The ROM jumps to a piece of code that replaces it with the RAM.
    stub = os.path.join(root, "build", "stub%d.bin" % os.getpid()); upper = open(os.path.join(root, "build", "upper.bin"), "rb").read()
    open(stub, "wb").write((bytes([0xC3, 0xC4, 0x7F]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\xFF") + upper.ljust(0x4000, b"\xFF"))
    m = Machine(stub, SYM, seed); os.remove(stub)
    game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
    m.ram[:0x7FC0] = 0; m.ram[:len(game)] = game
    m.ram[0x7FC4:0x7FC9] = [0xD3, 0x1C, 0xC3, 0, 0]
    return m
