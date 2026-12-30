"""Build plumb.bin, an 8K ROM image for the EEPROM and the emulator.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, shutil, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(here, "..")
sys.path.insert(0, here)
from pack import pack, unpack

pasmo = os.environ.get("PASMO") or shutil.which("pasmo") or "pasmo"


def assemble(src, out, *sym):
    r = subprocess.run([pasmo, "--alocal", src, out, *sym], cwd=root, capture_output=True, text=True)
    text = [l for l in (r.stdout + r.stderr).splitlines() if "never used" not in l]
    if text: print("\n".join(text))
    if r.returncode: sys.exit(1)


os.makedirs(os.path.join(root, "build"), exist_ok=True)
subprocess.check_call([sys.executable, os.path.join(here, "gfx.py")])
assemble("plumb.asm", "build/game.bin", "build/game.sym")
size = next(int(l.split()[2].rstrip("H"), 16) for l in open(os.path.join(root, "build/game.sym")) if l.startswith("code_end"))
data = open(os.path.join(root, "build/game.bin"), "rb").read()[:size]
packed = pack(data)
assert unpack(packed) == data
open(os.path.join(root, "build/game.lz"), "wb").write(packed)
assert size <= 0x2F00, "The unpacker needs more room"
assemble("loader.asm", "build/rom.bin")
rom = open(os.path.join(root, "build/rom.bin"), "rb").read()
print("game %d bytes (RAM free %d), packed %d, ROM free %d" % (size, 0x3000 - size, len(packed), 8192 - len(rom)))
if len(rom) > 8192: sys.exit("The game does not fit into the ROM")
open(os.path.join(root, "plumb.bin"), "wb").write(rom.ljust(8192, b"\xFF"))
