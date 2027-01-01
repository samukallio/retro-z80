"""Build plumb.bin, a 32K ROM image for the EEPROM and the emulator.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).

plumb.asm contains both the part that loader.asm unpacks into the RAM at $0000, and the part
at $8000 that stays in the ROM, so that they can use each other's labels.
"""
import os, subprocess, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(root, "..", "library", "tools"))
from pack import pack, unpack
from rom import assemble

path = lambda f: os.path.join(root, f)
os.makedirs(path("build"), exist_ok=True)
subprocess.check_call([sys.executable, path("tools/gfx.py")])
assemble(root, "plumb.asm", "build/game.bin", "build/game.sym")
sym = {l.split()[0]: int(l.split()[2].rstrip("H"), 16) for l in open(path("build/game.sym"))}
image = open(path("build/game.bin"), "rb").read()
code, upper = image[:sym["code_end"]], image[0x8000:sym["rom_end"]]
packed = pack(code)
assert unpack(packed) == code
open(path("build/game.lz"), "wb").write(packed)
assemble(root, "loader.asm", "build/rom.bin")
lower = open(path("build/rom.bin"), "rb").read()
assert len(lower) <= 0x4000 and len(upper) <= 0x4000
print("RAM: %d bytes of code (free %d)" % (len(code), sym["RECTS"] - len(code)))
print("ROM: lower half %d bytes (free %d), upper half %d bytes (free %d)" % (len(lower), 0x4000 - len(lower), len(upper), 0x4000 - len(upper)))
open(path("plumb.bin"), "wb").write(lower.ljust(0x4000, b"\xFF") + upper.ljust(0x4000, b"\xFF"))
