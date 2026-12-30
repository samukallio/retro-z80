"""Build the ROM image of a game, for its tools/build.py."""
import os, shutil, subprocess, sys
from pack import pack, unpack

pasmo = os.environ.get("PASMO") or shutil.which("pasmo") or "pasmo"


def assemble(root, src, out, *sym):
    r = subprocess.run([pasmo, "--alocal", src, out, *sym], cwd=root, capture_output=True, text=True)
    text = [l for l in (r.stdout + r.stderr).splitlines() if "never used" not in l]
    if text: print("\n".join(text))
    if r.returncode: sys.exit(1)


def build(root, name, limit=0x3000, quick=False):
    """Write <name>.bin, an image of 8K, in the directory root of the game.

    tools/gfx.py converts the data first.  Then <name>.asm is assembled for the RAM at $0000,
    packed, and put into loader.asm.  It must have the label code_end at its end, which cannot
    be above the limit.  quick leaves out everything from packing on.
    """
    path = lambda f: os.path.join(root, f)
    os.makedirs(path("build"), exist_ok=True)
    subprocess.check_call([sys.executable, path("tools/gfx.py")])
    assemble(root, name + ".asm", "build/game.bin", "build/game.sym")
    size = next(int(l.split()[2].rstrip("H"), 16) for l in open(path("build/game.sym")) if l.startswith("code_end"))
    if size > limit: sys.exit("The game is %d bytes too large for the RAM" % (size - limit))
    if quick: print("game %d bytes (RAM free %d)" % (size, limit - size)); return
    data = open(path("build/game.bin"), "rb").read()[:size]
    packed = pack(data)
    assert unpack(packed) == data
    open(path("build/game.lz"), "wb").write(packed)
    assemble(root, "loader.asm", "build/rom.bin")
    rom = open(path("build/rom.bin"), "rb").read()
    print("game %d bytes (RAM free %d), packed %d, ROM free %d" % (size, limit - size, len(packed), 8192 - len(rom)))
    if len(rom) > 8192: sys.exit("The game does not fit into the ROM")
    open(path(name + ".bin"), "wb").write(rom.ljust(8192, b"\xFF"))
