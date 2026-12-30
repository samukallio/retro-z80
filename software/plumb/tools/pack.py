"""Compressor for the format described in loader.asm."""


def gamma_bits(n): return 2 * n.bit_length() - 1


def pack(data):
    n = len(data)
    INF = 1 << 60
    # Forward dynamic programming.  Every position remembers the cheapest way to
    # get there, and the offset that was used last on that path.
    cost = [INF] * (n + 1); prev = [None] * (n + 1); last = [0] * (n + 1)
    cost[0] = 0
    table = {}
    for i in range(n):
        c = cost[i]
        if c + 9 < cost[i + 1]:
            cost[i + 1] = c + 9; prev[i + 1] = (i, 0); last[i + 1] = last[i]
        off = last[i]
        if off:
            l = 0
            while i + l < n and data[i + l] == data[i + l - off]:
                l += 1
                k = c + 2 + gamma_bits(l)
                if k < cost[i + l]:
                    cost[i + l] = k; prev[i + l] = (i, off); last[i + l] = off
        if i + 1 < n:
            key = data[i:i + 2]
            best = 1
            for p in reversed(table.get(key, ())):
                o = i - p
                if best > 1 and (i + best >= n or data[i + best] != data[p + best]): continue
                l = 2
                while i + l < n and data[i + l] == data[p + l]: l += 1
                if l > best:
                    base = c + 2 + gamma_bits(((o - 1) >> 8) + 1) + 8
                    for m in range(best + 1, l + 1):
                        k = base + gamma_bits(m - 1)
                        if k < cost[i + m]:
                            cost[i + m] = k; prev[i + m] = (i, o); last[i + m] = o
                    best = l
            table.setdefault(key, []).append(i)
    steps = []
    i = n
    while i:
        j, o = prev[i]; steps.append((j, i - j, o)); i = j
    out = bytearray(); state = [0, 0]      # position of the current bit byte, bits left

    def bit(b):
        if state[1] == 0:
            state[0] = len(out); out.append(0); state[1] = 8
        state[1] -= 1
        out[state[0]] |= b << state[1]

    def gamma(v):
        for k in range(v.bit_length() - 2, -1, -1):
            bit(0); bit(v >> k & 1)
        bit(1)
    lo = 0
    for j, l, o in reversed(steps):
        if not o: bit(0); out.append(data[j])
        elif o == lo: bit(1); bit(1); gamma(l)
        else: bit(1); bit(0); gamma(((o - 1) >> 8) + 1); out.append((o - 1) & 255); gamma(l - 1); lo = o
    bit(1); bit(0); gamma(257)
    return bytes(out)


def unpack(src):
    out = bytearray(); pos = 0; buf = 0; left = 0; last = 0

    def bit():
        nonlocal pos, buf, left
        if not left: buf = src[pos]; pos += 1; left = 8
        left -= 1
        return buf >> left & 1

    def gamma():
        v = 1
        while not bit(): v = v * 2 + bit()
        return v
    while True:
        if not bit(): out.append(src[pos]); pos += 1; continue
        if bit(): l = gamma()
        else:
            h = gamma() - 1
            if h > 255: return bytes(out)
            last = (h << 8 | src[pos]) + 1; pos += 1
            l = gamma() + 1
        for _ in range(l): out.append(out[-last])
