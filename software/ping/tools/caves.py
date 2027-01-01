"""The same caves that grow_cave in terrain.asm makes, for checking and choosing them.

  python tools/caves.py <seed> [arena]       shows one
"""
import sys
ROCK_CHANCE, ARENA_CHANCE = 104, 118                        # Of 256, as in terrain.asm.


class Random:
    """library/random.asm"""
    def __init__(s, seed): s.h, s.l = seed, 0x35
    def __call__(s):
        h, l = s.h, s.l
        h ^= (h & 1) << 7 | l >> 1
        l ^= (l & 1) << 7 | h >> 1
        s.h, s.l = h ^ l, l
        return s.h


def cave(seed, arena=False):
    """15 rows of 16 tiles, "#" = rock."""
    r = Random(seed); g = [[1] * 16 for _ in range(15)]
    for y in range(1, 14):
        for x in range(1, 15):
            if not arena: g[y][x] = r() < ROCK_CHANCE
            elif y < 8 and x < 8: g[y][x] = g[y][15 - x] = g[14 - y][x] = g[14 - y][15 - x] = r() < ARENA_CHANCE
    g = [[1 if y in (0, 14) or x in (0, 15) else sum(g[v][u] for v in (y - 1, y, y + 1) for u in (x - 1, x, x + 1)) >= 5
          for x in range(16)] for y in range(15)]
    return ["".join("#" if t else "." for t in row) for row in g]


if __name__ == "__main__": print("\n".join(cave(int(sys.argv[1]), "arena" in sys.argv)))
