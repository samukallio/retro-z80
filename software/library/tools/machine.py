"""Python interface to the headless model of the computer in machine.cpp.

It is compiled with Clang when it is needed, into library/build, or the directory in the
variable MACHINE_BUILD.

The memory map is "old" or "new", see machine.cpp.  The variable MACHINE_MAP selects it for
machines that are created without one, so that the tests of a game can run with both.
"""
import ctypes, os, re, subprocess, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.environ.get("MACHINE_BUILD", os.path.join(HERE, "..", "build"))
DLL = os.path.join(BUILD, "machine.dll")
Z80EX = os.path.join(HERE, "..", "..", "..", "emulator", "z80ex")

LEFT, RIGHT, UP, DOWN, A, B, START, SELECT = (1 << i for i in range(8))


def build_dll():
    os.makedirs(BUILD, exist_ok=True)
    src = os.path.join(HERE, "machine.cpp")
    if os.path.exists(DLL) and os.path.getmtime(DLL) > os.path.getmtime(src):
        return
    defs = ["-DWORDS_LITTLE_ENDIAN", "-DZ80EX_VERSION_STR=1", "-DZ80EX_API_REVISION=1",
            "-DZ80EX_VERSION_MAJOR=1", "-DZ80EX_VERSION_MINOR=21", "-DZ80EX_RELEASE_TYPE=x"]
    obj = os.path.join(BUILD, "z80ex.o")
    subprocess.check_call(["clang", "-O2", "-w", "-c", *defs, "-I" + Z80EX, "-I" + Z80EX + "/include",
                           Z80EX + "/z80ex.c", "-o", obj])
    subprocess.check_call(["clang++", "-O2", "-shared", "-std=c++17", "-I" + Z80EX + "/include", src, obj, "-o", DLL])


def load_symbols(path):
    syms = {}
    for line in open(path):
        m = re.match(r"(\w+)\s+EQU\s+0?([0-9A-F]+)H", line)
        if m:
            syms[m[1]] = int(m[2], 16)
    return syms


_lib = None


def lib():
    global _lib
    if _lib is None:
        build_dll()
        _lib = ctypes.CDLL(DLL)
        P = ctypes.c_void_p
        _lib.machine_create.restype = P
        _lib.machine_create.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int]
        _lib.machine_map.argtypes = [P, ctypes.c_int]
        _lib.machine_destroy.argtypes = [P]
        _lib.machine_frame.argtypes = [P, ctypes.c_int, ctypes.c_int]
        for n in ("ram", "vram", "screen"):
            f = getattr(_lib, "machine_" + n)
            f.restype = ctypes.POINTER(ctypes.c_uint8)
            f.argtypes = [P]
        _lib.machine_samples.restype = ctypes.POINTER(ctypes.c_float)
        _lib.machine_samples.argtypes = [P, ctypes.POINTER(ctypes.c_int)]
        _lib.machine_profile.restype = ctypes.POINTER(ctypes.c_uint)
        _lib.machine_profile.argtypes = [P, ctypes.c_int]
        _lib.machine_stat.argtypes = [P, ctypes.c_int]
        _lib.machine_code_limit.argtypes = [P, ctypes.c_int]
        _lib.machine_debug.argtypes = [P, ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
    return _lib


class Machine:
    def __init__(self, rom, sym=None, seed=1, map=None):
        self.map = map or os.environ.get("MACHINE_MAP") or "old"
        if self.map not in ("old", "new"): raise ValueError("The memory map is old or new, not " + self.map)
        self.l = lib()
        data = open(rom, "rb").read()
        if len(data) > 32768: raise ValueError("The ROM image is larger than 32K")
        self.m = self.l.machine_create(data, len(data), seed)
        self.l.machine_map(self.m, self.map == "new")
        self.ram = np.ctypeslib.as_array(self.l.machine_ram(self.m), (32768,))
        self.vram = np.ctypeslib.as_array(self.l.machine_vram(self.m), (8192,))
        self.scr = np.ctypeslib.as_array(self.l.machine_screen(self.m), (8192,))
        self.sym = load_symbols(sym) if sym else {}
        self.frames = 0

    def close(self):
        self.l.machine_destroy(self.m)

    def frame(self, buttons=0, buttons2=0):
        self.l.machine_frame(self.m, buttons, buttons2)
        self.frames += 1

    def stat(self, i): return self.l.machine_stat(self.m, i)
    halted = property(lambda s: s.stat(0))
    glitches = property(lambda s: s.stat(1))
    bad_accesses = property(lambda s: s.stat(4))    # Since power-up: $8000-$BFFF, but only writes in the new map
    upper_reads = property(lambda s: s.stat(10))    # Since power-up: reads of the upper ROM in the new map

    def b(self, name, off=0):
        return int(self.ram[(self.sym[name] if isinstance(name, str) else name) + off])

    def w(self, name, off=0): return self.b(name, off) | self.b(name, off + 1) << 8

    def poke(self, name, v, off=0):
        self.ram[(self.sym[name] if isinstance(name, str) else name) + off] = v

    def image(self):
        return np.unpackbits(self.scr.copy(), bitorder="little").reshape(256, 256)

    def shadow(self):
        """The copy of the VRAM in RAM, which is at $4000 in all games."""
        return np.unpackbits(self.ram[0x4000:0x6000].copy(), bitorder="little").reshape(256, 256)

    def samples(self):
        n = ctypes.c_int()
        p = self.l.machine_samples(self.m, ctypes.byref(n))
        return np.ctypeslib.as_array(p, (n.value,)).copy() if n.value else np.zeros(0, np.float32)

    def profile(self, on=1):
        return np.ctypeslib.as_array(self.l.machine_profile(self.m, on), (65536,))


def save_png(images, path, scale=1, cols=4):
    from PIL import Image
    if not isinstance(images, list): images = [images]
    n = len(images); cols = min(cols, n); rows = (n + cols - 1) // cols
    h, w = images[0].shape
    out = np.full((rows * (h + 4), cols * (w + 4)), 90, np.uint8)
    for i, im in enumerate(images):
        y, x = divmod(i, cols)
        out[y * (h + 4):y * (h + 4) + h, x * (w + 4):x * (w + 4) + w] = im * 255
    im = Image.fromarray(out)
    if scale != 1: im = im.resize((im.width * scale, im.height * scale), 0)
    im.save(path)
