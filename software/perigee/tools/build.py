"""Build perigee.bin, an 8K ROM image for the EEPROM and the emulator.

  python tools/build.py [quick]

Packing the game takes a few seconds.  "quick" leaves it out, which is enough for the tests.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import build

# The code ends with the setup code, which is where LIST will be.
build(root, "perigee", limit=0x3C00, quick="quick" in sys.argv)
