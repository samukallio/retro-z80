"""Build hulldown.bin, an 8K ROM image for the EEPROM and the emulator.

  python tools/build.py [quick]

Packing the game takes a few seconds.  "quick" leaves it out, which is enough for the tests.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import assemble, build
from squeeze import squeeze

LIMIT = 0x3400                                          # CODE_LIMIT in hulldown.asm
path = lambda f: os.path.join(root, f)


def main():
    build(root, "hulldown", limit=LIMIT, quick=True)
    if "quick" in sys.argv: return
    size = next(int(l.split()[2].rstrip("H"), 16) for l in open(path("build/game.sym")) if l.startswith("code_end"))
    packed = squeeze(open(path("build/game.bin"), "rb").read()[:size])
    open(path("build/game.squeezed"), "wb").write(packed)
    assemble(root, "loader.asm", "build/rom.bin", "build/loader.sym")
    rom = open(path("build/rom.bin"), "rb").read()
    print("packed %d, loader %d, ROM free %d" % (len(packed), len(rom) - len(packed), 8192 - len(rom)))
    if len(rom) > 8192: sys.exit("The game does not fit into the ROM")
    open(path("hulldown.bin"), "wb").write(rom.ljust(8192, b"\xFF"))


main()
