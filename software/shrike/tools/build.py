"""Build shrike.bin, an 8K ROM image for the EEPROM and the emulator.

  python tools/build.py [quick]

Packing the game takes a while.  "quick" leaves it out, which is enough for the bot.

Needs Python 3 with NumPy, and the Pasmo assembler (in PATH, or in the variable PASMO).
"""
import os, shutil, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(here, "..")
sys.path.insert(0, os.path.join(root, "..", "plumb", "tools"))
from pack import parse

pasmo = os.environ.get("PASMO") or shutil.which("pasmo") or "pasmo"


def assemble(src, out, *sym):
    r = subprocess.run([pasmo, "--alocal", src, out, *sym], cwd=root, capture_output=True, text=True)
    text = [l for l in (r.stdout + r.stderr).splitlines() if "never used" not in l]
    if text: print("\n".join(text))
    if r.returncode: sys.exit(1)


def pack(data):
    """The format is described in loader.asm."""
    out = bytearray(); position = left = 0

    def bit(b):
        nonlocal position, left
        if not left: position = len(out); out.append(0); left = 8
        left -= 1
        out[position] |= b << left

    def gamma(v, skip=0, invert=0):
        bits = [b for k in range(v.bit_length() - 2, -1, -1) for b in (0, v >> k & 1 ^ invert)] + [1]
        for b in bits[skip:]: bit(b)

    last, literals = 1, True
    for start, length, offset in parse(data):
        if not offset:
            if start: bit(0)
            gamma(length); out += data[start:start + length]
        elif offset == last and literals:
            bit(0); gamma(length)
        else:
            bit(1); gamma((offset - 1 >> 7) + 1, 0, 1)
            out.append((~(offset - 1) & 127) << 1 | (length == 2)); gamma(length - 1, 1)
            last = offset
        literals = not offset
    bit(1); gamma(256, 0, 1)
    return bytes(out)


def unpack(src):
    """The same steps as in loader.asm."""
    out = bytearray(); pos = buf = left = 0; last = -1

    def bit():
        nonlocal pos, buf, left
        if not left: buf = src[pos]; pos += 1; left = 8
        left -= 1
        return buf >> left & 1

    def gamma(v, first=None):
        while not (bit() if first is None else first): v = v << 1 | bit(); first = None
        return v

    def copy(length):
        for _ in range(length): out.append(out[last])

    literals = True
    while True:
        if literals:
            l = gamma(1); out += src[pos:pos + l]; pos += l
            new = bit()
            if not new: copy(gamma(1))
        if not literals or new:
            high = gamma(-2) + 1
            if high == -256: return bytes(out)
            low = src[pos]; pos += 1
            last = (high << 8 | low) >> 1
            copy(gamma(1, low & 1) + 1)
        literals = not bit()


os.makedirs(os.path.join(root, "build"), exist_ok=True)
subprocess.check_call([sys.executable, os.path.join(here, "gfx.py")])
assemble("shrike.asm", "build/game.bin", "build/game.sym")
size = next(int(l.split()[2].rstrip("H"), 16) for l in open(os.path.join(root, "build/game.sym")) if l.startswith("code_end"))
if size > 0x3000: sys.exit("The game is %d bytes too large for the RAM" % (size - 0x3000))
if "quick" in sys.argv: print("game %d bytes (RAM free %d)" % (size, 0x3000 - size)); sys.exit()
data = open(os.path.join(root, "build/game.bin"), "rb").read()[:size]
packed = pack(data)
assert unpack(packed) == data
open(os.path.join(root, "build/game.lz"), "wb").write(packed)
assemble("loader.asm", "build/rom.bin")
rom = open(os.path.join(root, "build/rom.bin"), "rb").read()
print("game %d bytes (RAM free %d), packed %d, ROM free %d" % (size, 0x3000 - size, len(packed), 8192 - len(rom)))
if len(rom) > 8192: sys.exit("The game does not fit into the ROM")
open(os.path.join(root, "shrike.bin"), "wb").write(rom.ljust(8192, b"\xFF"))
