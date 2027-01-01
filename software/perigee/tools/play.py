"""Access to PERIGEE in the headless machine model, see ../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
root = os.path.join(HERE, "..")
SYM = os.path.join(root, "build", "game.sym")
SETUP_FRAMES = 200                  # Until the title is there.


def new(seed=1, rom=False):
    """The machine after power-up, with the finished ROM, or with the game already unpacked."""
    if rom: m = Machine(os.path.join(root, "perigee.bin"), SYM, seed)
    else:
        # The ROM jumps to a piece of code that replaces it with the RAM.
        stub = os.path.join(root, "build", "stub.bin")
        upper = open(os.path.join(root, "build", "upper.bin"), "rb").read()
        image = (bytes([0xC3, 0x00, 0x7E]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\xFF") + upper.ljust(0x4000, b"\xFF")
        if not os.path.exists(stub) or open(stub, "rb").read() != image: open(stub, "wb").write(image)
        m = Machine(stub, SYM, seed)
        game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
        m.ram[:len(game)] = game
        m.ram[0x3C00:0x3F38] = 0
        m.ram[0x7E00:0x7E05] = [0xD3, 0x1C, 0xC3, 0, 0]
    m.l.machine_code_limit(m.m, m.sym["BALL_SHAPES"])
    return m


def table(m):
    """The picture of the whole table."""
    return np.unpackbits(m.ram[0x4000:0x8000].copy(), bitorder="little").reshape(512, 256)
