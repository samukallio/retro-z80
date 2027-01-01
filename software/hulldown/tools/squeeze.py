"""Packer for the loader: LZ77 with adaptive arithmetic coding.

It packs about 4 % better than the packer of the library, which is what this game needs to fit into
the ROM, but it takes the Z80 a few seconds to unpack.

The stream is a sequence of bits, and every bit has a probability, which the loader learns while
it unpacks.  Each belongs to a context, a byte with the probability of a 1:

  M + last    is the next thing a match?  last = 1 after a match
  literal     its 8 bits, from the top.  The context is the bits so far, with a 1 in front
  R           only after a literal: is it a match with the same offset as the last one?
  offset + 1  a number, see below.  1 = the end
  length - 1  a number

A number is the bits after its first 1, from the top: a 1 and the bit for each, and then a 0.  The
coder is rANS with a state of 16 bits, which is written from the end.
"""
import math
from collections import defaultdict

MATCH, SAME, AFTER_MATCH, OFFSET, LENGTH = 0, 1, 2, 3, 40       # Contexts, the same as in loader.asm.
LITERAL = 256
MAX_LENGTH = 255


def number(v, ctx):
    bits = []
    for i in reversed(range(v.bit_length() - 1)):
        bits += [(ctx, 1), (ctx + 1, v >> i & 1)]; ctx += 2
    return bits + [(ctx, 0)]


def literal(b):
    k, bits = 1, []
    for i in range(7, -1, -1):
        bits.append((LITERAL + k, b >> i & 1)); k = k * 2 + (b >> i & 1)
    return bits


def stream(data, parse):
    """The bits with their contexts."""
    last, offset, pos = 0, None, 0
    for length, off in parse:
        yield AFTER_MATCH if last else MATCH, int(length > 0)
        if not length: yield from literal(data[pos]); last = 0; pos += 1; continue
        if not last: yield SAME, int(off == offset)
        if last or off != offset: yield from number(off + 1, OFFSET)
        yield from number(length - 1, LENGTH)
        last, offset = 1, off; pos += length
    yield AFTER_MATCH if last else MATCH, 1
    if not last: yield SAME, 0
    yield from number(1, OFFSET)


def adapt(f):
    """The probability of what has just come, out of 256."""
    return f + ((15 - f & 255) >> 5)


def encode(bits):
    p, steps = defaultdict(lambda: 128), []
    for ctx, b in bits:
        f = p[ctx] if b else 256 - p[ctx]
        steps.append((f, 0 if b else p[ctx]))
        p[ctx] = adapt(f) if b else 256 - adapt(f)
    x, out = 0x8000, []
    for f, start in reversed(steps):
        while x >= f << 8: out.append(x & 1); x >>= 1
        x = (x // f << 8) + x % f + start
    out += [x >> i & 1 for i in range(16)]
    out = out[::-1]; out += [0] * (-len(out) % 8)
    return bytes(sum(b << 7 - j for j, b in enumerate(out[i:i + 8])) for i in range(0, len(out), 8))


def decode(packed):
    pos, x, p, out = 0, 0, defaultdict(lambda: 128), bytearray()
    def bit(ctx):
        nonlocal pos, x
        while x < 0x8000: x = x * 2 + (packed[pos >> 3] >> 7 - (pos & 7) & 1 if pos >> 3 < len(packed) else 0); pos += 1
        q = p[ctx]; b = (x & 255) < q; f = q if b else 256 - q
        x = (x >> 8) * f + (x & 255) - (0 if b else q)
        p[ctx] = adapt(f) if b else 256 - adapt(f)
        return int(b)
    def num(ctx):
        v = 1
        while bit(ctx): v = v * 2 + bit(ctx + 1); ctx += 2
        return v
    last = offset = 0
    while True:
        if not bit(AFTER_MATCH if last else MATCH):
            k = 1
            while k < 256: k = k * 2 + bit(LITERAL + k)
            out.append(k & 255); last = 0; continue
        if last or not bit(SAME):
            offset = num(OFFSET) - 1
            if not offset: return bytes(out)
        for _ in range(num(LENGTH) + 1): out.append(out[-offset])
        last = 1


def matches(data):
    """For every position: (shortest, longest, offset), the nearest offset for every length."""
    seen, res = defaultdict(list), []
    for i in range(len(data)):
        found, top = [], 1
        for j in reversed(seen[data[i:i + 2]]):
            n = 2
            while i + n < len(data) and n < MAX_LENGTH and data[i + n] == data[j + n]: n += 1
            if n > top: found.append((top + 1, n, i - j)); top = n
            if n == MAX_LENGTH: break
        seen[data[i:i + 2]].append(i); res.append(found)
    return res


def find_parse(data, found, count):
    """The cheapest way to write the data, when a bit costs what it does on average (count)."""
    def cost(ctx, b):
        n = count.get(ctx, (1, 1))
        return -math.log2((n[b] + 0.4) / (n[0] + n[1] + 0.8))
    total = lambda bits: sum(cost(*b) for b in bits)
    lit, lengths, offsets = [total(literal(b)) for b in range(256)], [0, 0], {}
    lengths += [total(number(n - 1, LENGTH)) for n in range(2, MAX_LENGTH + 1)]
    lit_flag, match_flag = [[cost(c, b) for c in (MATCH, AFTER_MATCH)] for b in (0, 1)]
    other, same = cost(SAME, 0), cost(SAME, 1)
    n = len(data); none = (1e9, 0, None)
    best = [[none, none] for _ in range(n + 1)]                 # After a literal, and after a match.
    best[0][0] = (0, None, None)
    for i in range(n):
        for last in (0, 1):
            c, offset, _ = best[i][last]
            if c >= 1e9: continue
            x = c + lit_flag[last] + lit[data[i]]
            if x < best[i + 1][0][0]: best[i + 1][0] = (x, offset, (last, 0, 0))
            c += match_flag[last]
            if not last:
                if offset:
                    k = 0
                    while i + k < n and k < MAX_LENGTH and data[i + k] == data[i + k - offset]: k += 1
                    for m in range(2, k + 1):
                        x = c + same + lengths[m]
                        if x < best[i + m][1][0]: best[i + m][1] = (x, offset, (last, m, offset))
                c += other
            for lo, hi, off in found[i]:
                if off not in offsets: offsets[off] = total(number(off + 1, OFFSET))
                d = c + offsets[off]
                for m in range(lo, hi + 1):
                    x = d + lengths[m]
                    if x < best[i + m][1][0]: best[i + m][1] = (x, off, (last, m, off))
    i, s, parse = n, int(best[n][1][0] < best[n][0][0]), []
    while i:
        s, length, off = best[i][s][2]
        parse.append((length, off)); i -= length or 1
    return parse[::-1]


def squeeze(data, passes=6):
    found, count, best = matches(data), {}, None
    for _ in range(passes):
        bits = list(stream(data, find_parse(data, found, count)))
        packed = encode(bits)
        if best is None or len(packed) < len(best): best = packed
        count = defaultdict(lambda: [0, 0])
        for ctx, b in bits: count[ctx][b] += 1
    assert decode(best) == data
    return best
