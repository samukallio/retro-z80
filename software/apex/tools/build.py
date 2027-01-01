"""Build apex.bin, a 32K ROM image.

It runs in the emulator, and on a Rev B board or a Rev A board modified for a 32K ROM.

  python tools/build.py [quick]

Packing the game takes a few seconds.  "quick" leaves it out, which is enough for the tests.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import build

build(root, "apex", limit=0x3000, quick="quick" in sys.argv, upper="upper.asm")        # CODE_SIZE in loader.asm
