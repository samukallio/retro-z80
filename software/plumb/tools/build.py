"""Build plumb.bin, an 8K ROM image for the EEPROM and the emulator.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from rom import build

build(root, "plumb")
