"""Show that every piece of the mountain can be climbed, with the code of the game.

  python tools/solve.py [piece ...]     Every piece, in both directions, or only these numbers

The climbers start on the ledge below the piece, and both have to get to the ledge at its top.
One player controls both of them, which is also possible with two controllers.  Every piece is
solved by its own process.
"""
import ctypes, multiprocessing, os, subprocess, sys, time
import numpy as np
from play import HERE, new, root
from machine import Z80EX, BUILD, lib
import machine

DLL = os.path.join(BUILD, "solve.dll")
NAMES = "game_step MAP _ VARS _ climber1 climber2 top_height camera active rope_length lost inputs presses new_row scrolled players wind camp_reached rope_distance".split()
PROCESSES = 7
LIMIT = 4000


def build():
    lib(); src = os.path.join(HERE, "solve.cpp")
    if os.path.exists(DLL) and os.path.getmtime(DLL) > os.path.getmtime(src): return
    subprocess.check_call(["clang++", "-O2", "-shared", "-std=c++17", "-D_CRT_SECURE_NO_WARNINGS", "-I" + Z80EX + "/include", src,
                           os.path.join(BUILD, "z80ex.o"), "-o", DLL])


_solver = None
def solver():
    global _solver
    if _solver is None:
        build(); _solver = s = ctypes.CDLL(DLL); P = ctypes.c_void_p
        s.machine_create.restype = P; s.machine_create.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int]
        s.machine_ram.restype = ctypes.POINTER(ctypes.c_uint8); s.machine_ram.argtypes = [P]
        s.machine_call.argtypes = [P, ctypes.c_int, ctypes.c_int]
        s.solve.argtypes = [P, P, ctypes.c_int, ctypes.c_int, P, ctypes.c_int, ctypes.c_int, ctypes.c_double, P, P, ctypes.c_int]
    return _solver


class Solver:
    """A machine that only runs subroutines of the game, with a copy of the RAM."""
    def __init__(s, ram, sym):
        s.l = solver(); s.m = s.l.machine_create(b"\0", 1, 1); s.sym = sym
        s.ram = np.ctypeslib.as_array(s.l.machine_ram(s.m), (32768,)); s.ram[:] = ram
        v = [sym.get(n, 0) for n in NAMES]
        v[2] = 0x700                            # MAP and PIECE
        v[4] = sym["seed"] + 2 - sym["VARS"]
        s.s = (ctypes.c_int * len(v))(*v)
    def call(s, name, a=0): s.l.machine_call(s.m, s.sym[name], a)
    def b(s, n, o=0): return int(s.ram[s.sym[n] + o])
    def w(s, n, o=0): return s.b(n, o) | s.b(n, o + 1) << 8
    def grid(s):
        """The cells from the top of the current piece down to the bottom of the picture, and the height of its first row."""
        left = s.b("piece_left"); cam = s.b("camera"); S = s.sym
        m = s.ram[S["MAP"]:][:1024].reshape(32, 32); p = s.ram[S["PIECE"]:][:left * 32].reshape(left, 32)
        return np.vstack([p] + [m[(cam // 8 + i) % 32] for i in range(31)]), s.w("top_height") + cam % 8 + left * 8
    def solve(s, limit=LIMIT, weight=25.0, size=20000):
        """Buttons for both controllers up to the next ledge that ends a piece, or the number of situations that were tried."""
        g, top = s.grid(); feet = min((top - height(s, c)) // 8 for c in CLIMBERS)
        row, camp = max((r, camp) for r in range(feet) for k, camp in ((1, 0), (9, 1)) if (g[r] == k).sum() == 8 or camp and k in g[r])
        f = field(g, row).astype(np.float32).copy(); a = np.zeros(size, np.uint8); b = a.copy()
        n = s.l.solve(s.m, s.s, top - row * 8 + 6, camp, f.ctypes.data, len(f), limit, weight, a.ctypes.data, b.ctypes.data, size)
        return (a[:n], b[:n]) if n > 0 else -n


CLIMBERS = "climber1", "climber2"
def height(s, c): return s.w("top_height") - ((s.b(c, 3) - s.b("camera")) & 255)


def field(grid, goal):
    """Estimate of the way from every cell to the ledge in the row of the goal, in cells.  The first row is the one above it."""
    y, x = np.nonzero((grid > 0) & (grid < 10) & ~((grid == 8) & ((np.arange(32) < 2) | (np.arange(32) > 29))))
    up = y[:, None] - y; dx = abs(x[:, None] - x); far = dx + abs(up)           # From the first index to the second one.
    step = np.where((up <= 5) & (dx <= 6 + np.maximum(0, -up) // 2), 2 + far, np.where((up <= 3) & (dx <= 10), 14 + far, 1e6))
    step = np.where(far == 1, 1, step)
    cost = np.where(y == goal, 0, 1e9)
    for _ in range(40): cost = np.minimum(cost, (step + cost).min(1))
    out = np.full((len(grid) - goal + 1, 32), 1e9); r, c = np.mgrid[goal - 1:len(grid), 0:32]
    for y0, x0, k in zip(y, x, cost): out = np.minimum(out, abs(c - x0) + np.where(r >= y0, (r - y0) * 5, y0 - 1 - r) + k)
    return np.minimum(out, 300)


def start(players=1, seed=1):
    """RAM at the start of a game, and the symbols."""
    m = new(seed)
    for _ in range(60): m.frame()
    if m.b("active") != players - 1:
        m.frame(8); m.frame()
    m.frame(16)
    for _ in range(40): m.frame()
    assert m.b("players") == players
    return m


def camps():
    from gfx import load_mountain
    return [i for i, p in enumerate(load_mountain()) if p[0] in ("camp", "summit")]


def prepare(ram, sym, piece, side, zone):
    """Put the climbers on a ledge below a piece."""
    s = Solver(ram, sym); S = sym; r = s.ram
    LEDGE = 17
    r[S["zone"]] = zone; r[S["zone_left"]] = 3
    r[S["zone_made"]] = zone + (piece in camps())        # It is already the next one while a camp is in view.
    m = r[S["MAP"]:][:1024].reshape(32, 32); m[:] = 0; m[:, 0] = m[:, 31] = 8
    col = 20 if side else 4; m[LEDGE, col:col + 8] = 1
    r[S["piece_side"]] = side
    r[S["PIECE"]:][:24 * 32] = 0
    s.call("load_piece", piece)
    for y in range(LEDGE - 1, -1, -1): s.call("make_row", y)
    for c, x in ("climber1", col * 8 + 24), ("climber2", col * 8 + 40):
        a = S[c]; r[a:a + 8] = [0, x, 0, LEDGE * 8 - 6, 0, 0, 0, 0]; r[a + 8] = 1; r[a + 10] = 255
    r[S["camera"]] = 0
    return s


def describe(s):
    """Where the climbers are, as text."""
    m = s.ram[s.sym["MAP"]:][:1024].reshape(32, 32); cam = s.b("camera"); out = []
    at = {}
    for i, c in enumerate(("climber1", "climber2")):
        x, y = s.b(c, 1), (s.b(c, 3) - cam) & 255
        at[(y + cam) // 8 % 32, x // 8] = "12"[i]
        out.append("climber %d: %d,%d state %d grip %d" % (i + 1, x, y, s.b(c, 8), s.b(c, 10)))
    for k in range(31):
        r = (cam // 8 + k) % 32; out.append("".join(at.get((r, x), ".=-~o|*c#KTtFf"[m[r, x]]) for x in range(32)))
    return "\n".join(out + ["rope %d, active %d" % (s.b("rope_length"), s.b("active") + 1)])


def task(job):
    piece, side, zone, name = job; t = time.time(); m = start()
    r = prepare(m.ram.copy(), m.sym, piece, side, zone).solve()
    return job, (len(r[0]) if isinstance(r, tuple) else -r), time.time() - t


def main():
    sys.path.insert(0, HERE); from gfx import load_mountain
    only = [int(a) for a in sys.argv[1:]]; jobs = []
    for i, (name, cross, rows) in enumerate(load_mountain()):
        if name == "sky" or only and i not in only: continue
        zone = int(name) - 1 if name.isdigit() else 4 if name == "summit" else 0
        jobs += [(i, side, zone, name) for side in (0, 1)]
    build(); bad = 0
    with multiprocessing.Pool(PROCESSES) as pool:
        for (i, side, zone, name), n, t in pool.imap_unordered(task, jobs, chunksize=1):
            bad += n <= 0
            print("piece %2d (%s)%s: %s  (%.0f s)" % (i, name, " mirrored" if side else "", "%.1f seconds" % (n / 50) if n > 0 else "NO WAY, tried %d" % -n, t), flush=True)
    print("ALL OK" if not bad else "%d FAILED" % bad); sys.exit(bool(bad))


if __name__ == "__main__": main()
