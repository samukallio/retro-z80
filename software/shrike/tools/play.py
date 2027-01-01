"""Access to SHRIKE in the headless machine model, see ../../library/tools/machine.py."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "..", "library", "tools"))
from machine import Machine, save_png, lib, LEFT, RIGHT, UP, DOWN, A, B, START, SELECT
import numpy as np
root = os.path.join(HERE, "..")
SYM = os.path.join(root, "build", "game.sym")


def upper():
    """The upper 16K of the ROM."""
    return open(os.path.join(root, "build", "upper.bin"), "rb").read().ljust(0x4000, b"\xFF")


def new(seed=1, rom=False):
    """The machine after power-up, with the finished ROM, or with the game already unpacked."""
    if rom: m = Machine(os.path.join(root, "shrike.bin"), SYM, seed)
    else:
        # The ROM jumps to a piece of code that replaces it with the RAM.
        stub = os.path.join(root, "build", "stub.bin")
        image = (bytes([0xC3, 0, 0x7F]).ljust(0x66, b"\0") + b"\xED\x45").ljust(0x4000, b"\xFF") + upper()
        if not os.path.exists(stub) or open(stub, "rb").read() != image: open(stub, "wb").write(image)
        m = Machine(stub, SYM, seed)
        game = np.fromfile(os.path.join(root, "build", "game.bin"), np.uint8)[:m.sym["code_end"]]
        m.ram[:len(game)] = game
        m.ram[0x3300:0x3900] = 0
        m.ram[0x7F00:0x7F05] = [0xD3, 0x1C, 0xC3, 0, 0]
    m.upper = np.frombuffer(upper(), np.uint8)      # Starts at $8000.
    m.l.machine_code_limit(m.m, m.sym["code_end"])
    return m
