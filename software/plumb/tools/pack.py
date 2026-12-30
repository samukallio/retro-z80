"""Compressor for the format described in loader.asm.  Needs NumPy.

It finds the smallest possible result, in the same way as the optimal parser of
ZX0: for every offset, it keeps the cheapest path that ends with a copy from there.
"""
import numpy as np

LOW = 7                                     # Bits of the offset outside of the gamma code.


def gamma_bits(n): return 2 * n.bit_length() - 1


def parse(data):
    """Returns a list of (start, length, offset), with offset 0 for literals."""
    n = len(data); d = np.frombuffer(data, np.uint8); INF = 1 << 40
    G = np.array([0] + [gamma_bits(i) for i in range(1, n + 2)], np.int64)
    offsets = np.arange(n + 1)
    new_cost = 1 + LOW + G[(np.maximum(offsets, 1) - 1 >> LOW) + 1]
    full = lambda v: np.full(n + 1, v, np.int64)
    # For every offset: the cheapest path that ends with a copy from it ...
    bits, end, node, length = full(INF), full(0), full(-1), full(0)
    # ... and the same path followed by literals up to the current match.
    lit_bits, lit_end, lit_node = full(INF), full(0), full(-1)
    best, best_node = full(INF), full(-1)   # For every position.
    # Nodes are copies: end, offset, end of the literals before it or -1, previous
    # node.  A node with offset 0 stands for literals that something else follows.
    chunks = []; count = 0

    def add(e, o, l, p):
        nonlocal count
        chunks.append((count, np.broadcast_to(e, o.shape), o, l, p)); count += len(o)
        return np.arange(count - len(o), count)

    one = np.ones(1, np.int64)
    bits[1] = -1; node[1] = add(0, one, -one, -one)[0]      # The first literals have no flag.
    for i in range(1, n + 1):
        o = offsets[1:max(i, 2)]
        same = d[i - 1 - o] == d[i - 1] if i > 1 else np.zeros(1, bool)
        c = o[~same]; run = i - end[c]
        cost = np.where(bits[c] < INF, bits[c] + 1 + G[run] + 8 * run, INF)
        lit_bits[c] = cost; lit_end[c] = i; lit_node[c] = node[c]; length[c] = 0
        if len(c):
            k = cost.argmin()
            if cost[k] < best[i]: best[i] = cost[k]; best_node[i] = add(i, one * 0, -one, node[c[k:k + 1]])[0]
        m = o[same]
        if not len(m): continue
        length[m] += 1; l = length[m]
        new, size, top = full(INF)[:len(m)], np.ones(len(m), np.int64), int(l.max())
        if top > 1:
            sizes = np.arange(2, top + 1); cost = best[i - sizes] + G[sizes - 1]
            low = np.minimum.accumulate(cost)
            index = np.maximum.accumulate(np.where(np.r_[True, cost[1:] < low[:-1]], sizes - 2, 0))
            ok = l > 1
            new[ok] = low[l[ok] - 2] + new_cost[m[ok]]; size[ok] = sizes[index[l[ok] - 2]]
        again = np.where(lit_bits[m] < INF, lit_bits[m] + 1 + G[l], INF)
        use = again <= new; cost = np.where(use, again, new)
        ok = cost < INF
        m, use, cost, size = m[ok], use[ok], cost[ok], size[ok]
        if not len(m): continue
        ids = add(i, m, np.where(use, lit_end[m], -1), np.where(use, lit_node[m], best_node[i - size]))
        bits[m] = cost; end[m] = i; node[m] = ids
        k = cost.argmin()
        if cost[k] < best[i]: best[i] = cost[k]; best_node[i] = ids[k]
    starts = [c[0] for c in chunks]
    steps = []; k = int(best_node[n])
    while k > 0:
        c = chunks[np.searchsorted(starts, k, "right") - 1]; e, o, l, p = (int(x[k - c[0]]) for x in c[1:])
        q = chunks[np.searchsorted(starts, p, "right") - 1]; before = int(q[1][p - q[0]])
        if l >= 0: steps += [(l, e - l, o), (before, l - before, 0)]
        else: steps.append((before, e - before, o))
        k = p
    return steps[::-1]


def pack(data):
    out = bytearray(); position = left = 0

    def bit(b):
        nonlocal position, left
        if not left: position = len(out); out.append(0); left = 8
        left -= 1
        out[position] |= b << left

    def gamma(v, skip=0):
        bits = [b for k in range(v.bit_length() - 2, -1, -1) for b in (0, v >> k & 1)] + [1]
        for b in bits[skip:]: bit(b)
        return bits[0]

    last, literals = 1, True
    for start, length, offset in parse(data):
        if not offset:
            if start: bit(0)
            gamma(length); out += data[start:start + length]
        elif offset == last and literals:
            bit(0); gamma(length)
        else:
            bit(1); gamma((offset - 1 >> LOW) + 1)
            if LOW == 7: out.append((offset - 1 & 127) << 1 | (length == 2)); gamma(length - 1, 1)
            else: out.append(offset - 1 & 255); gamma(length - 1)
            last = offset
        literals = not offset
    bit(1); gamma(256 if LOW == 7 else 256)
    return bytes(out)


def unpack(src):
    out = bytearray(); pos = buf = left = 0; last = 1

    def bit():
        nonlocal pos, buf, left
        if not left: buf = src[pos]; pos += 1; left = 8
        left -= 1
        return buf >> left & 1

    def gamma(first=None):
        v = 1
        while not (bit() if first is None else first): v = v * 2 + bit(); first = None
        return v
    literals = True
    while True:
        if literals:
            l = gamma(); out += src[pos:pos + l]; pos += l
            new = bit()
            if not new:
                for _ in range(gamma()): out.append(out[-last])
        if not literals or new:
            h = gamma() - 1
            if h == 255: return bytes(out)
            low = src[pos]; pos += 1
            if LOW == 7: last = (h << 7 | low >> 1) + 1; l = gamma(low & 1) + 1
            else: last = (h << 8 | low) + 1; l = gamma() + 1
            for _ in range(l): out.append(out[-last])
        literals = not bit()
