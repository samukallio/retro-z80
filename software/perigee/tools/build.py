"""Build perigee.bin, a 32K ROM image for the EEPROM and the emulator.

  python tools/build.py [quick]

Packing the game takes a few seconds.  "quick" leaves it out, which is enough for the tests.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, subprocess, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import assemble, build

# perigee.asm contains both halves of the ROM, because they use labels of each other.  The upper one is
# taken from there for upper.asm, and the lower one ends at code_end.
os.makedirs(os.path.join(root, "build"), exist_ok=True)
subprocess.check_call([sys.executable, os.path.join(root, "tools", "gfx.py")])
assemble(root, "perigee.asm", "build/game.bin", "build/game.sym")
open(os.path.join(root, "build", "top.bin"), "wb").write(open(os.path.join(root, "build", "game.bin"), "rb").read()[0x8000:])
build(root, "perigee", limit=0x2600, quick="quick" in sys.argv, upper="upper.asm")
