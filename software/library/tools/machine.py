"""Python interface to the model of the computer in emulator/machine.cpp, through machine.cpp.

It is compiled with Clang when it is needed, into library/build, or the directory in the
variable MACHINE_BUILD.
"""
import contextlib, ctypes, glob, msvcrt, os, re, subprocess, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.environ.get("MACHINE_BUILD", os.path.join(HERE, "..", "build"))
DLL = os.path.join(BUILD, "machine.dll")
EMULATOR = os.path.join(HERE, "..", "..", "..", "emulator")
Z80EX = os.path.join(EMULATOR, "z80ex")
SAMPLE_RATE = 48000

LEFT, RIGHT, UP, DOWN, A, B, START, SELECT = (1 << i for i in range(8))


def outdated(target, sources):
    """Whether the target is missing, or not newer than all of its sources."""
    return not os.path.exists(target) or os.path.getmtime(target) <= max(map(os.path.getmtime, sources))


@contextlib.contextmanager
def build_lock():
    """Lets only one process build at a time.  Windows frees the lock if the process ends."""
    with open(os.path.join(BUILD, "lock"), "w") as f:
        while True:
            try: msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1); break
            except OSError: time.sleep(0.1)
        try: yield
        finally: f.seek(0); msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)


def build_dll(dll=DLL, src=os.path.join(HERE, "machine.cpp"), *options):
    """Compile the DLL if it is older than its sources.

    A game can build its own DLL, from a source file that includes machine.cpp.  The options are
    for the compiler.
    """
    z80ex = [f for f in glob.glob(Z80EX + "/**", recursive=True) if f.endswith((".c", ".h"))]
    sources = [src, os.path.join(HERE, "machine.cpp"), EMULATOR + "/machine.cpp", EMULATOR + "/machine.h", *z80ex]
    if not outdated(dll, sources): return
    os.makedirs(BUILD, exist_ok=True)
    with build_lock():
        if not outdated(dll, sources): return       # Another process was faster.
        obj = os.path.join(BUILD, "z80ex.o")
        if outdated(obj, z80ex):
            defs = ["-DWORDS_LITTLE_ENDIAN", "-DZ80EX_VERSION_STR=1", "-DZ80EX_API_REVISION=1",
                    "-DZ80EX_VERSION_MAJOR=1", "-DZ80EX_VERSION_MINOR=21", "-DZ80EX_RELEASE_TYPE=x"]
            subprocess.check_call(["clang", "-O2", "-w", "-c", *defs, "-I" + Z80EX, "-I" + Z80EX + "/include",
                                   Z80EX + "/z80ex.c", "-o", obj + ".new"])
            os.replace(obj + ".new", obj)
        new = dll[:-4] + ".new.dll"
        subprocess.check_call(["clang++", "-O2", "-shared", "-std=c++17", *options, "-I" + Z80EX + "/include",
                               src, obj, "-o", new])
        # A DLL that another process uses cannot be replaced, but it can be renamed.
        for old in glob.glob(glob.escape(dll) + ".old*"):
            with contextlib.suppress(OSError): os.remove(old)
        if os.path.exists(dll): os.rename(dll, "%s.old%d" % (dll, time.time_ns()))
        os.rename(new, dll)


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
        _lib.machine_destroy.argtypes = [P]
        _lib.machine_frame.argtypes = [P, ctypes.c_int, ctypes.c_int]
        for n in ("ram", "vram", "screen"):
            f = getattr(_lib, "machine_" + n)
            f.restype = ctypes.POINTER(ctypes.c_uint8)
            f.argtypes = [P]
        _lib.machine_sound.argtypes = [P, ctypes.c_int]
        _lib.machine_samples.restype = ctypes.POINTER(ctypes.c_float)
        _lib.machine_samples.argtypes = [P, ctypes.POINTER(ctypes.c_int)]
        _lib.machine_profile.restype = ctypes.POINTER(ctypes.c_uint)
        _lib.machine_profile.argtypes = [P, ctypes.c_int]
        _lib.machine_stat.argtypes = [P, ctypes.c_int]
        _lib.machine_code_limit.argtypes = [P, ctypes.c_int]
        _lib.machine_debug.argtypes = [P, ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
    return _lib


class Machine:
    def __init__(self, rom, sym=None, seed=1):
        self.l = lib()
        data = open(rom, "rb").read()
        if len(data) > 32768: raise ValueError("The ROM image is larger than 32K")
        self.m = self.l.machine_create(data, len(data), seed)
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
    bad_accesses = property(lambda s: s.stat(4))    # Since power-up: writes to $8000-$BFFF, and reads if the image has less than 32K
    upper_reads = property(lambda s: s.stat(10))    # Since power-up: all reads of $8000-$BFFF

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

    def sound(self, on=True):
        """Generate the sound from the next frame on.  Without it, the frames take less time."""
        self.l.machine_sound(self.m, on)

    def samples(self):
        """The sound of the last frame, at SAMPLE_RATE.  Empty unless sound() was called before it."""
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
