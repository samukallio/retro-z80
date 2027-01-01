"""Interface to the rules of the game in model.cpp, which is compiled with Clang when needed."""
import ctypes, os, subprocess
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(HERE, "..", "build")
ROWS, COLS, TW, TH = 112, 16, 32, 28


class Level(ctypes.Structure):
    _fields_ = [("map", ctypes.c_uint8 * TW * TH), ("sources", ctypes.c_int), ("source", ctypes.c_int * 2 * 4),
                ("buckets", ctypes.c_int), ("bucket", ctypes.c_int * 5 * 8), ("water", ctypes.c_int), ("digs", ctypes.c_int)]


_lib = None


def lib():
    global _lib
    if _lib: return _lib
    src, dll = os.path.join(HERE, "model.cpp"), os.path.join(BUILD, "model.dll")
    if not os.path.exists(dll) or os.path.getmtime(dll) < os.path.getmtime(src):
        os.makedirs(BUILD, exist_ok=True)
        subprocess.check_call(["clang++", "-O2", "-shared", "-std=c++17", "-Wno-deprecated-declarations", src, "-o", dll])
    _lib = ctypes.CDLL(dll)
    _lib.model_plane.restype = ctypes.POINTER(ctypes.c_uint8)
    return _lib


class Model:
    def __init__(self, level):
        self.l = lib(); self.level = level
        self.m = ctypes.create_string_buffer(self.l.model_size()); self.l.model_load(self.m, ctypes.byref(level))
        plane = lambda i, shape: np.ctypeslib.as_array(self.l.model_plane(self.m, i), shape)
        self.w, self.r, self.s, self.sink = (plane(i, (ROWS, COLS)) for i in (0, 1, 2, 4)); self.awake = np.ctypeslib.as_array(self.l.model_plane(self.m, 5), (ROWS,)); self.map = plane(3, (TH, TW))

    def dig(self, x, y): return self.l.model_dig(self.m, x, y)
    def undo(self, x, y): self.l.model_undo(self.m, x, y)
    def valve(self, on): self.l.model_valve(self.m, on)
    def step(self, n=1):
        for _ in range(n): self.l.model_step(self.m)
    left, digs, steps, lost, need, valve_on, idle = (property(lambda s, i=i: s.l.model_get(s.m, i)) for i in range(7))
    wet = property(lambda s: s.l.model_wet(s.m))
    def fill(self, i): return self.l.model_get(self.m, 8 + i)


def attempt(level, tiles, limit=12000):
    """Dig these tiles (numbers) before the water starts.  See model_try."""
    return lib().model_try(ctypes.byref(level), len(tiles), (ctypes.c_int * len(tiles))(*tiles), limit)


def search(level, tiles, rounds, seed, limit=4000):
    """Fewer digs, all of them before the water starts.  Returns the tiles, or None."""
    t = (ctypes.c_int * 128)(*tiles)
    n = lib().model_search(ctypes.byref(level), t, len(tiles), rounds, seed, limit)
    return sorted(t[:n]) if n < 1000 else None


def luck(level, tiles, games, seed):
    """Play at random.  Returns the number of games that were won, and the fewest digs of these, and that game."""
    best = ctypes.c_int(); log = (ctypes.c_int * 200)(-1); wins = lib().model_luck(ctypes.byref(level), len(tiles), (ctypes.c_int * len(tiles))(*tiles), games, seed, ctypes.byref(best), log)
    end = list(log).index(-1); return wins, best.value, [(log[i], log[i + 1] % TW, log[i + 1] // TW) for i in range(0, end, 2)]
