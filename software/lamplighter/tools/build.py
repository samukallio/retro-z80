"""Build lamplighter.bin, a 32K ROM image for the EEPROM and the emulator.

  python tools/build.py

The program is assembled in one piece, with the addresses that it has in the computer.  Its lower half is
copied to the RAM by boot.asm.

Needs Python 3, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, subprocess, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import assemble

CODE_LIMIT, VARS, VARS_LIMIT, UPPER, VRAM = 0x2000, 0x7A00, 0x7E00, 0x8000, 0xC000     # As in lamplighter.asm
path = lambda f: os.path.join(root, f)


def main():
    os.makedirs(path("build"), exist_ok=True)
    subprocess.check_call([sys.executable, path("tools/gfx.py")])
    assemble(root, "lamplighter.asm", "build/game.bin", "build/game.sym")
    sym = {l.split()[0]: int(l.split()[2].rstrip("H"), 16) for l in open(path("build/game.sym"))}
    data = open(path("build/game.bin"), "rb").read()
    assert len(data) == sym["upper_end"]
    print("RAM: program %d (free %d), variables %d (free %d).  Upper ROM: %d (free %d)" % (
        sym["code_end"], CODE_LIMIT - sym["code_end"], sym["VARS_END"] - VARS, VARS_LIMIT - sym["VARS_END"],
        sym["upper_end"] - UPPER, VRAM - sym["upper_end"]))
    open(path("lamplighter.bin"), "wb").write(data[:0x4000] + data[UPPER:].ljust(0x4000, b"\xFF"))


main()
