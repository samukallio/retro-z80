"""Build the ROM image of a game, for its tools/build.py."""
import os, shutil, subprocess, sys
from pack import pack, unpack

pasmo = os.environ.get("PASMO") or shutil.which("pasmo") or "pasmo"


def assemble(root, src, out, *sym):
    r = subprocess.run([pasmo, "--alocal", src, out, *sym], cwd=root, capture_output=True, text=True)
    text = [l for l in (r.stdout + r.stderr).splitlines() if "never used" not in l]
    if text: print("\n".join(text))
    if r.returncode: sys.exit(1)


def build(root, name, limit=0x3000, quick=False, upper=None):
    """Write <name>.bin, an image of 8K, in the directory root of the game.

    tools/gfx.py converts the data first.  Then <name>.asm is assembled for the RAM at $0000,
    packed, and put into loader.asm.  It must have the label code_end at its end, which cannot
    be above the limit.  quick leaves out everything from packing on.

    With upper, the name of another source file, the image has 32K.
    That file starts with org $8000, and is in the upper 16K of the ROM, which the game can always
    read there.  It is assembled before the game, which gets its labels with
    include "build/upper.sym".  The loader with the packed game can then have up to 16K.
    """
    path = lambda f: os.path.join(root, f)
    os.makedirs(path("build"), exist_ok=True)
    subprocess.check_call([sys.executable, path("tools/gfx.py")])
    if upper:
        assemble(root, upper, "build/upper.bin", "build/upper.sym")
        # Pasmo writes local labels as numbers, which it cannot read.
        labels = [l for l in open(path("build/upper.sym")) if not l[0].isdigit()]
        open(path("build/upper.sym"), "w").writelines(labels)
        top = open(path("build/upper.bin"), "rb").read()
        print("upper ROM %d bytes (free %d)" % (len(top), 0x4000 - len(top)))
        if len(top) > 0x4000: sys.exit("The data does not fit into the upper ROM")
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
    space = 0x4000 if upper else 0x2000
    print("game %d bytes (RAM free %d), packed %d, ROM free %d" % (size, limit - size, len(packed), space - len(rom)))
    if len(rom) > space: sys.exit("The game does not fit into the ROM")
    image = rom.ljust(space, b"\xFF")
    if upper: image += top.ljust(0x4000, b"\xFF")
    open(path(name + ".bin"), "wb").write(image)
