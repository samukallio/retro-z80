"""Checks the balance of RIPOSTE: many points between computer opponents and simple strategies.

  python tools/bouts.py [points]

It runs the rules of the game itself, see bouts.cpp.  Three processes run at the same time.
"""
import ctypes, multiprocessing, os, sys
from play import *
import machine

NAMES = "duel_start duel_tick ai_start ai_first ai_second fencer1 fencer2 duel_result duel_distance seed ai1 ai2".split()
BOTS = ["", "still", "mash", "lunge", "lunge2", "parry", "parry2", "retreat", "stop", "jab", "rush", "dance", "counter", "parrier", "jab9", "jab13", "jab18", "jabs", "answer", "chain", "chains", "chainb"]
DATA = 0x3F90                       # Free RAM for two lists of habits

# Lag, distance, sway, attack, parry, retreat, stop, feint, change, low, punish, riposte, learn
STYLES = dict(
    even=(11, 142, 20, 10, 130, 110, 10, 90, 50, 128, 60, 130, 128),
    attacker=(11, 138, 16, 20, 100, 100, 30, 40, 40, 128, 70, 150, 128),
    feinter=(11, 142, 20, 14, 110, 120, 10, 190, 60, 128, 60, 120, 180),
    defender=(11, 146, 20, 4, 180, 76, 0, 90, 30, 128, 120, 200, 128),
    runner=(11, 150, 20, 5, 50, 206, 0, 60, 40, 128, 160, 150, 128),
    stopper=(11, 142, 20, 9, 80, 70, 100, 60, 40, 128, 80, 130, 128),
    master=(8, 146, 16, 12, 200, 46, 6, 90, 60, 128, 200, 230, 200),
    simple=(11, 142, 20, 12, 140, 90, 0, 0, 0, 128, 60, 100, 0),
)


def opponents():
    """The habits of the opponents in the game."""
    s = machine.load_symbols(SYM); rom = open(os.path.join(root, "build", "upper.bin"), "rb").read(); at = s["opponents"] - 0x8000
    return [tuple(rom[at + i * s["P_SIZE"]:][:s["O_SIZE"]]) for i in range(s["OPPONENTS"])]


def names():
    s = machine.load_symbols(SYM); rom = open(os.path.join(root, "build", "upper.bin"), "rb").read(); at = s["opponents"] - 0x8000 + s["P_NAME"]
    return [rom[at + i * s["P_SIZE"]:][:8].split(b"\0")[0].decode() for i in range(s["OPPONENTS"])]


def play(job):
    a, b, points, seed = job
    dll = os.path.join(root, "build", "bouts.dll"); machine.build_dll(dll, os.path.join(HERE, "bouts.cpp"))
    m = new(); l = ctypes.CDLL(dll); l.bouts.argtypes = [ctypes.c_void_p, ctypes.c_void_p] + [ctypes.c_int] * 4 + [ctypes.c_void_p]
    l.machine_create.restype = ctypes.c_void_p; l.machine_create.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int]
    l.machine_ram.restype = ctypes.POINTER(ctypes.c_uint8); l.machine_ram.argtypes = [ctypes.c_void_p]
    rom = open(image(), "rb").read(); x = l.machine_create(rom, len(rom), 1); ram = np.ctypeslib.as_array(l.machine_ram(x), (32768,)); ram[:] = m.ram
    kinds = []
    for i, k in enumerate((a, b)):
        at = DATA + 16 * i; ram[m.sym["ai%d" % (i + 1)]] = at & 255; ram[m.sym["ai%d" % (i + 1)] + 1] = at >> 8
        if k in BOTS: kinds.append(BOTS.index(k))
        else: kinds.append(0); d = STYLES[k] if isinstance(k, str) else k; ram[at:at + len(d)] = d
    out = (ctypes.c_int * 15)()
    l.bouts(x, (ctypes.c_int * 12)(*[m.sym[n] for n in NAMES]), *kinds, points, seed, out)
    return list(out)


if __name__ == "__main__":
    points = int(sys.argv[1]) if len(sys.argv) > 1 else 200
    rows = [*STYLES, *BOTS[1:]]; cols = list(STYLES); jobs = [(a, b, points, 1 + i) for i, (a, b) in enumerate((a, b) for a in rows for b in cols)]
    machine.build_dll(os.path.join(root, "build", "bouts.dll"), os.path.join(HERE, "bouts.cpp")); image()
    with multiprocessing.Pool(3) as p: res = dict(zip([j[:2] for j in jobs], p.map(play, jobs, 1)))
    print("Points won by the row, without double hits, in percent\n%-9s" % "" + "".join("%9s" % c for c in cols) + "      all")
    for a in rows:
        w = [100 * res[a, b][0] / max(1, sum(res[a, b][:2])) for b in cols]; print("%-9s" % a + "".join("%9.0f" % k for k in w) + "%9.0f" % (sum(w) / len(w)))
    print("\n%-9s  seconds per point, double hits, first attack, off the piste, no result; lunges, thrusts, ripostes, stop hits" % "")
    for a in rows:
        t = np.sum([np.array(res[a, b]) for b in cols], 0); n = points * len(cols); k = t[6:10] + t[10:14]
        print("%-9s %6.1f %5.0f%% %5.0f%% %5.0f%% %5.0f%%   " % (a, t[5] / n / 50, 100 * t[2] / n, 100 * t[14] / n, 100 * t[3] / n, 100 * t[4] / n) + "".join("%6.0f%%" % (100 * v / max(1, k.sum())) for v in k))
