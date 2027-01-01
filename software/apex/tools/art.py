"""The pictures of the game: cars, trucks, and what stands next to the road, in all sizes.

They are calculated from the same description for every size.  The hills at the horizon, the moons and
the title are here as well.
"""
import numpy as np

SIZES = [40, 32, 24, 16, 12, 8, 4]                      # Width of a car


def grid(w, h):
    """For every pixel, the distance from the middle (1 = side), and the height from the top (0 to 1)."""
    return np.meshgrid(np.abs(np.arange(w) - (w - 1) / 2) / (w / 2), (np.arange(h) + .5) / h)


def car(w):
    h = max(2, round(.56 * w)); x, y = grid(w, h); line = 1.01 / h; pixel = 2 / w
    im = np.zeros((h, w), bool)
    if w >= 12:
        im |= (np.abs(x - .56 - .5 * y) < pixel * (.75 if w < 40 else 1.1)) & (y < .4)          # Window
        im |= (y < line * (1 if w < 40 else 2)) & (x < .58)
        im |= (y >= .36) & (y < .36 + line) & (x < .94)
    top, bottom = (.46, .68) if w >= 12 else (.3, .85) if w >= 6 else (0, 1)
    im |= (y >= top) & (y < max(bottom, top + line)) & (x > (.5 if w >= 12 else .4)) & (x < .96)  # Lights
    if w >= 16: im |= (y >= .8) & (y < .8 + line * (1 if w < 40 else 2)) & (x < .94)
    if w >= 20: im |= (y >= .54) & (y < .68) & (x < .2)
    if w >= 32: im |= (y >= .9) & (x > .62) & (x < .9) & (np.arange(h)[:, None] % 2 == 0)
    return im


def truck(w):
    h = max(2, round(1.02 * w)); x, y = grid(w, h); line = 1.01 / h; pixel = 2 / w
    im = np.zeros((h, w), bool); thick = 1 if w < 32 else 2
    if w >= 8: im |= (y < line * thick) | ((x > 1 - pixel * thick) & (y < .8)) | ((y >= .76) & (y < .76 + line * thick))
    if w >= 16:
        im |= (x < pixel * .9) & (y < .76)
        im |= (y > .1) & (y < .1 + line * max(1, w // 12)) & (x > .7) & (x < .88)
        slope = np.abs(np.arange(w) - (w - 1) / 2).astype(int) + np.arange(h)[:, None]
        im |= (y > .44) & (y < .62) & (slope // max(2, w // 10) % 2 == 0) & (x < .84) & (x > .1)
    im |= (y >= (.84 if w >= 8 else .5)) & (y < (.94 if w >= 12 else 1)) & (x > .55) & (x < .95)
    return im


def tanker(w):
    """A truck with a round tank."""
    h = max(2, round(.95 * w)); x, y = grid(w, h); line = 1.01 / h; im = np.zeros((h, w), bool)
    r = np.hypot(x, (y - .42) / .42); t = 2.4 / w if w < 32 else 3.6 / w
    im |= (r < 1) & (r > 1 - t) if w >= 8 else r < 1
    if w >= 12: im |= (r < .5) & (r > .5 - t) | (x < 1 / w + .01) & (y < .42) & (r > .5)
    if w >= 16: im |= (y > .6) & (y < .6 + line * max(1, w // 16)) & (x < .5)
    im |= (y >= .84) & (y < .84 + line) & (x < .96)
    im |= (y >= .84) & (y < (.95 if w >= 12 else 1)) & (x > .55) & (x < .95)
    return im


def bus(w):
    """A bus with lit windows."""
    h = max(2, round(.92 * w)); x, y = grid(w, h); line = 1.01 / h; im = np.ones((h, w), bool)
    im &= ~((y < line) & (x > .9))
    if w < 8: return im
    im &= ~((y > .14) & (y < .5) & (x < .86))
    if w >= 12:
        im |= (y > .22) & (y < .5) & (x < .78) & (x > .08) & ((np.arange(h)[:, None] + np.arange(w)) % 2 == 0)
        im &= ~((y > .6) & (y < .74) & (x > .6) & (x < .9)); im |= (y > .63) & (y < .7) & (x > .66) & (x < .84)
    if w >= 24: im &= ~((y > .6) & (y < .76) & (x < .3))
    im &= ~((y > .84) & ((x < .55) | (x > .92)))
    return im


def tree(w):
    """A pine.  Every second row is black, which makes it grey, and easy to pack."""
    w = max(2, round(.6 * w / 2) * 2); h = max(3, round(1.7 * w)); x, y = grid(w, h)
    im = np.zeros((h, w), bool)
    part = np.minimum(y / .88 * 3, 2.999); edge = .12 + (part % 1) * .55 + part.astype(int) * .165
    solid = (x < edge) & (y < .88)
    im |= solid & (np.arange(h)[:, None] % 2 == 0 if w > 6 else True)
    im |= (y >= .88) & (x < .14)
    return im


def post(w):
    """A white post with a reflector."""
    n = 4 if w >= 32 else 2; h = max(2, round(.62 * w)); im = np.ones((h, n), bool)
    if h > 8: im[h // 5:h // 5 + max(1, h // 8)] = False
    return im


def pole(w):
    """A tall pole with stripes, which marks the road in the snow."""
    n = 4 if w >= 24 else 2; h = max(3, round(1.25 * w)); im = np.ones((h, n), bool)
    if h > 8: im[(np.arange(h) * 7 // h) % 2 == 1] = False; im[:, 0] = im[:, -1] = True
    return im


def lamp(w):
    """A street lamp with two arms, and its light."""
    n = max(4, round(.6 * w / 2) * 2); h = max(4, round(1.4 * w)); x, y = grid(n, h); line = 1.01 / h; pixel = 2 / n
    im = (x < pixel * (1.1 if w >= 24 else .6)) & (y > .03)
    im |= (y < line * (2 if w >= 24 else 1)) & (x < .9)
    im |= (y < .09 if w >= 12 else y < 1.5 * line) & (x > .5)
    if w >= 16: im |= (y >= .09) & (y < .2) & (x > .5 - (y - .09)) & ((np.arange(h)[:, None] + np.minimum(np.arange(n), n - 1 - np.arange(n))) % 2 == 0)
    im |= (y > 1 - 1.5 * line) & (x < .35)
    return im


def containers(w):
    """Two containers on top of each other."""
    n = max(4, round(.8 * w / 2) * 2); h = max(3, round(.9 * w)); im = np.zeros((h, n), bool); r, c = np.arange(h)[:, None], np.minimum(np.arange(n), n - 1 - np.arange(n)); m = h // 2
    ribs = c % (3 if w >= 24 else 2) == 0
    im |= (r < m) & ribs; im |= (r >= m) & ((r - m) % 2 == 0)
    im |= (c == 0) | (r == 0) | (r == m) | (r == h - 1)
    if w >= 16: im &= ~(r == m - 1)
    if w >= 24: im &= ~((r > m + 2) & (r < h - 3) & (c > n // 2 - 5)); im |= (r > m + 3) & (r < h - 4) & (c > n // 2 - 4)
    return im


def cactus(w):
    n = max(4, round(.6 * w / 2) * 2); h = max(4, round(1.3 * w)); x, y = grid(n, h); side = np.arange(n) < n / 2
    im = (x < .24) & (y > .03) | (x < .14)
    for left, top, low in ((True, .22, .55), (False, .38, .68)):
        half = side if left else ~side
        im |= half & (x > .62) & (x < .96) & (y > top) & (y < low) | half & (x < .9) & (y > low - .11) & (y < low)
    if w >= 16: im &= ~((np.arange(n) == n // 2) & (np.arange(h)[:, None] % 3 != 0) & (y > .1))
    return im


def rock(w):
    n = max(4, round(.9 * w / 2) * 2); h = max(2, round(.6 * w)); im = np.zeros((h, n), bool); c = (np.arange(n) + .5) / n
    top = np.interp(c, [0, .12, .3, .45, .62, .8, 1], [.95, .45, .2, 0, .12, .5, 1]); r = (np.arange(h) + .5)[:, None] / h
    solid = r >= top; light = c < .42 + .2 * r
    im |= solid & light & (r < top + .95); dither = (np.arange(n) + np.arange(h)[:, None] * 2) % 4 == 0
    im |= solid & ~light & dither; im |= solid & (r < top + 1.1 / h)
    return im


def snowtree(w):
    """A pine with snow on its branches."""
    n = max(2, round(.6 * w / 2) * 2); h = max(3, round(1.4 * w)); x, y = grid(n, h); part = np.minimum(y / .88 * 3, 2.999)
    edge = .1 + (part % 1) * .6 + part.astype(int) * .14; im = (x < edge) & (y < .88)
    if w > 6: im &= (part % 1 < .6) | (np.arange(h)[:, None] % 2 == 0)
    im |= (y >= .88) & (x < .14)
    return im


def tower(w):
    """A tall building with lit windows."""
    n = max(4, round(.6 * w / 2) * 2); h = max(4, round(1.5 * w)); im = np.zeros((h, n), bool); r, c = np.arange(h)[:, None], np.arange(n)
    im |= (c == 0) | (c == n - 1) | (r == 0)
    if w >= 12:
        sx, sy = (4, 5) if w >= 32 else (3, 4) if w >= 20 else (2, 3)
        lit = ((c // sx * 7 + r // sy * 5 + c // sx * (r // sy)) % 4 != 0)
        im |= lit & (c % sx >= (2 if sx > 2 else 1)) & (r % sy >= sy - (3 if sy > 4 else 2)) & (c < n - 2) & (r < h - 2)
    else: im |= (r % 2 == 0) & (c % 3 != 2)
    return im


def sign(w):
    """A board with light bulbs around it, on one leg."""
    n = max(4, round(.8 * w / 2) * 2); h = max(4, round(1.3 * w)); b = round(.55 * h); r, c = np.arange(h)[:, None], np.minimum(np.arange(n), n - 1 - np.arange(n))
    im = (r < b) & ((r == 0) | (r == b - 1) | (c == 0))
    if w >= 16: im = (r < b) & ((r == 0) | (r == b - 1) | (c == 0)) & ((r + c) % 2 == 0)
    if w >= 12:
        x = np.abs(c - (n - 1) / 2) / (n / 2); y = (r + .5 - b / 2) / (b / 2)
        star = np.abs(x) ** .6 + np.abs(y) ** .6 < .84; im |= (r < b) & star
    else: im |= (r < b) & (r % 2 == 0)
    im |= (r >= b) & (c >= n // 2 - max(1, w // 20))
    return im


def arrow(w):
    """A board with an arrow to the left."""
    w = max(4, round(.6 * w / 2) * 2); h = max(3, round(.95 * w)); im = np.zeros((h, w), bool); b = round(.68 * h)
    im[:b] = True
    if w >= 10:
        t = 1 if w < 24 else 2; c, r = np.meshgrid(np.arange(w), np.arange(b)); m = np.abs(r - (b - 1) / 2)
        im[t:b - t, t:w - t] = False
        for s in range(3): im[:b] |= (r >= 2 * t) & (r < b - 2 * t) & (np.abs(c - m * .75 - w * (.17 + .24 * s)) < max(.8, w / 22))
    legs = max(1, w // 12)
    im[b:, w // 5:w // 5 + legs] = True; im[b:, w - w // 5 - legs:w - w // 5] = True
    return im


def player(turn, brake=False):
    """The car of the player, from behind, in a curve to the left or straight on.  The brake lights are white."""
    w, h = 48, 29; r, c = np.arange(h)[:, None], np.arange(w); d = -3 * turn
    x = np.abs(c - 23.5) / 24 + 0 * r; roof = np.abs(c - 23.5 - d * np.clip(11 - r, 0, 9) / 9) / 24
    im = (r < 11) & (roof < .46 + .03 * r)
    im &= ~((r >= 2) & (r < 9) & (roof < .36 + .03 * r))
    im |= (r >= 9) & (r < 12)
    im |= (r >= 12) & (r < 24) & (x < .95)
    im &= ~((r == 12) & (x < .9))
    im &= ~((r >= 14) & (r < 20) & (x > .42) & (x < .9))
    im |= (r >= 15) & (r < 19) & (x > .47) & (x < .85)
    if not brake: im &= ~((r >= 15) & (r < 19) & (x > .47) & (x < .85) & ((np.minimum(c, 47 - c) + r) % 2 == 0))
    im &= ~((r >= 15) & (r < 20) & (x < .22))
    im |= (r >= 16) & (r < 19) & (x < .16) & ((np.minimum(c, 47 - c) + r) % 2 == 0)
    im &= ~((r == 21) & (x < .95))
    tyre = np.abs(c - 23.5 - d * .7) / 24
    im |= (r >= 24) & (tyre > .6) & (tyre < .95) & ((r + np.minimum(c, 47 - c)) % 2 == 0)
    return im


def player_side():
    """The same car from the side, while it turns around: its front is on the left."""
    w, h = 48, 29; r, c = np.arange(h)[:, None], np.arange(w); im = np.zeros((h, w), bool)
    roof = np.interp(c, [0, 12, 19, 32, 41, 47], [15, 12, 4, 4, 11, 12]); im |= (r >= roof) & (r < 23)
    im &= ~((r >= roof + 2) & (r < 11) & (c > 15) & (c < 40) & (np.abs(c - 27) > .6))
    im &= ~((r == 16) & (c > 3) & (c < 45)); im &= ~((r >= 17) & (r < 20) & (c < 3)) ; im &= ~((r > 12) & (r < 22) & (c == 29))
    for m in (10, 37):
        d = np.hypot(c - m, r - 22.5); im &= d > 6.4; im |= (d < 5.5) & (d > 3.4) | (d < 1.6)
    return im


def player_front():
    """And from the front."""
    w, h = 48, 29; r, c = np.arange(h)[:, None], np.arange(w); x = np.abs(c - 23.5) / 24 + 0 * r
    im = (r < 11) & (x < .46 + .03 * r); im &= ~((r >= 2) & (r < 10) & (x < .38 + .03 * r)); im |= (r >= 10) & (r < 23) & (x < .95)
    im &= ~((r == 13) & (x < .9)); im &= ~((r >= 15) & (r < 21) & (x > .5) & (x < .92)); im |= (r >= 16) & (r < 20) & (x > .55) & (x < .87)
    im &= ~((r >= 16) & (r < 21) & (x < .4) & (r % 2 == 0)); im |= (r >= 23) & (x > .6) & (x < .92) & ((r + np.minimum(c, 47 - c)) % 2 == 0)
    return im


# --- The sky ---

SKY = 16                                                # Rows of the hills


def skyline(name):
    """256 pixels that go around: what is at the horizon."""
    r, x = np.arange(SKY)[:, None], np.arange(256); im = np.zeros((SKY, 256), bool); rng = np.random.default_rng(5)
    a = x * 2 * np.pi / 256
    def outline(top, fill=None):
        nonlocal im
        t = np.clip(np.round(top), 0, SKY - 1).astype(int); near = np.minimum(t, np.maximum(np.roll(t, 1), np.roll(t, -1)))
        solid = r >= t; im &= ~solid; im |= (r == t) | solid & (r <= np.maximum(np.roll(t, 1), np.roll(t, -1)) - 1)
        if fill is not None: im |= solid & fill
    def box(x0, w, top, windows=0):
        c = (x - x0) % 256; inside = (c < w) & (r >= top); im[inside] = False
        im[inside & ((c == 0) | (c == w - 1) | (r == top))] = True
        if windows: im[inside & (c % windows == windows // 2) & (r % 2 == top % 2) & (r > top + 1) & (c > 0) & (c < w - 1) & (rng.random(im.shape) < .7)] = True
    def line(x0, y0, x1, y1):
        n = max(abs(x1 - x0), abs(y1 - y0)); i = np.arange(n + 1)
        im[np.round(y0 + (y1 - y0) * i / n).astype(int), np.round(x0 + (x1 - x0) * i / n).astype(int) % 256] = True
    if name == "HARBOUR":
        im[13:, :] = (x + r[13:] * 3) % 8 < 2                                          # Water
        for x0 in (18, 62, 150, 204):                                                   # Cranes
            line(x0, 15, x0 + 3, 2); line(x0 + 10, 15, x0 + 7, 2); line(x0 - 12, 3, x0 + 18, 3); line(x0 + 5, 0, x0 - 12, 3); line(x0 + 5, 0, x0 + 18, 3); line(x0 - 8, 3, x0 - 8, 8); line(x0 + 2, 9, x0 + 8, 9)
        for x0, n in ((92, 44), (222, 30)):                                            # Ships
            c = (x - x0) % 256; hull = (r >= 10) & (r < 15) & (c >= r - 10) & (c < n - (r - 10)); im[hull] = True; im[(r == 12) & hull & (c % 4 != 0) & (c > 4) & (c < n - 5)] = False
            box(x0 + n - 12, 9, 5, 2); box(x0 + 6, 6, 7); box(x0 + 13, 6, 7)
    elif name == "PINE HILLS":
        top = 7 + 3.2 * np.sin(a * 2 + .6) + 1.8 * np.sin(a * 5); outline(top)
        size = np.array([7, 9, 6, 11, 8, 6, 10, 7])[x // 16 % 8]                        # Trees in front of them
        for shift in (8, 0):
            tree = 16 - np.roll(size, shift) + np.abs((x - shift) % 16 - 7.5) * 1.5; im &= ~(r >= tree - 1); im |= (r >= tree) & (r % 2 == 0)
    elif name == "CANYON":
        top = np.full(256, 13.)
        for x0, w, t in ((8, 46, 3), (70, 18, 6), (104, 60, 1), (182, 12, 4), (206, 40, 5)):
            c = (x - x0) % 256; side = np.minimum(c, w - 1 - c); top = np.where(c < w, np.minimum(top, t + np.maximum(0, 4 - side) * 2.2), top)
        outline(top, (r % 4 == 2) & ((x + r) % 2 == 0))
    elif name == "HIGH PASS":
        peaks = [(20, 1), (58, 6), (92, 0), (128, 4), (170, 1), (214, 5), (240, 8)]
        top = np.min([t + np.abs((x - c + 128) % 256 - 128) * .62 for c, t in peaks], axis=0) + np.array([0, 0, 1, 0, 0, 0, 1, 1] * 32) * .5
        snow = top + 3 + np.array([0, 2, 3, 1, 0, 1, 3, 2] * 32); outline(top, r < snow); im |= (r >= snow) & (r >= top) & ((x + r * 2) % 8 == 0)
    else:
        x0 = 0
        for w, t in ((14, 6), (10, 1), (16, 8), (12, 4), (18, 9), (9, 2), (13, 5), (20, 10), (11, 0), (15, 7), (12, 3), (18, 9), (10, 5), (14, 1), (17, 8), (11, 4), (16, 10), (20, 6)): box(x0, w, t, 3); x0 += w
        assert x0 == 256
    return im


def moon(kind):
    """The moon or the sun, with the black around it."""
    n = 24; r, c = np.arange(n)[:, None] - 11.5, np.arange(32) - 15.5; d = np.hypot(r, c); im = d < 11.5
    spots = sum((np.hypot(r - y, c - x) < s) for x, y, s in ((-4, -4, 2.6), (4, 1, 3.2), (-3, 5, 1.8), (3, -7, 1.5)))
    if kind == "full": im &= ~((spots > 0) & ((np.arange(n)[:, None] + np.arange(32)) % 2 == 0))
    elif kind == "crescent": im &= np.hypot(r + 2, c - 5) > 10.5
    elif kind == "waning": im &= np.hypot(r - 2, c + 6) > 11
    elif kind == "half": im &= c + .25 * np.sqrt(np.maximum(0, 132 - r * r)) < 0
    elif kind == "sun": k = np.arange(n)[:, None]; im &= ~((k == 12) | (k == 15) | (k == 18) | (k == 19) | (k == 21) | (k == 22))
    return im


def logo():
    """The title: 192 x 32 pixels, with stripes that become thinner."""
    im = np.zeros((32, 192), bool); k, c = np.arange(32)[:, None], np.arange(192); t = 9
    slant = c - (31 - k) * .35
    def cell(i): return slant - 2 - i * 46
    u = cell(0); m = k * .62; im |= (u >= 0) & (u < 40) & (((u >= 20 - m) & (u < 20 - m + t + 1)) | ((u >= 20 + m - t - 1 + 4) & (u < 20 + m + 4)) | (k > 18) & (k < 24) & (u > 20 - m) & (u < 20 + m))
    u = cell(1); im |= (u >= 0) & (u < t) | (u >= 0) & (u < 34) & ((k < 6) | (k > 13) & (k < 20)) | (u >= 34 - t) & (u < 34) & (k < 20)
    u = cell(2); im |= (u >= 0) & (u < t) | (u >= 0) & (u < 34) & ((k < 6) | (k > 25)) | (u >= 0) & (u < 28) & (k > 12) & (k < 19)
    u = cell(3); m = k * 29 / 31; im |= (u >= m) & (u < m + t + 2) | (u >= 29 - m) & (u < 29 - m + t + 2)
    im &= ~((k == 21) | (k == 25) | (k == 28) | (k == 30))
    return im


def cup():
    """What the winner gets: 32 x 32 pixels."""
    k, c = np.arange(32)[:, None], np.abs(np.arange(32) - 15.5)
    bowl = np.where(k < 17, 9.5 - np.maximum(0, k - 9) ** 1.5 * .32, 0); im = (k < 17) & (c < bowl)
    ring = np.hypot((c - 9) * 1.1, k - 6); im |= (ring < 5.5) & (ring > 3.4) & (c > 9)
    im |= (k >= 17) & (k < 23) & (c < 1.6) | (k >= 23) & (k < 25) & (c < 5) | (k >= 26) & (k < 31) & (c < 8)
    im &= ~((k == 2) & (c < 9)); im &= ~((np.arange(32) > 9) & (np.arange(32) < 12) & (k > 4) & (k < 11)); im &= ~((k == 28) & (c < 5))
    return im


def pack(im):
    """Bytes of all rows, with the leftmost pixel in bit 0."""
    h, w = im.shape; im = np.pad(im, ((0, 0), (0, -w % 8)))
    return np.packbits(im, axis=1, bitorder="little")


KINDS = [("CAR", car), ("TRUCK", truck), ("TANKER", tanker), ("BUS", bus),
         ("POST", post), ("POLE", pole),                # These only cost some speed, and the following ones are a crash.
         ("LEFT", arrow), ("RIGHT", lambda w: arrow(w)[:, ::-1]), ("TREE", tree), ("LAMP", lamp), ("CONTAINERS", containers),
         ("CACTUS", cactus), ("ROCK", rock), ("SNOWTREE", snowtree), ("TOWER", tower), ("SIGN", sign)]
PLAYERS = [player(0), player(1), player(1)[:, ::-1], player_side(), player_front(), player_side()[:, ::-1],
           player(0, True), player(1, True), player(1, True)[:, ::-1]]


if __name__ == "__main__":
    import sys
    from PIL import Image
    rows = [[f(w) for w in SIZES] for _, f in KINDS]; rows = [a + b for a, b in zip(rows[::2], rows[1::2])]
    rows += [PLAYERS[:5], PLAYERS[5:], [logo(), cup()], [moon(k) for k in ("full", "crescent", "waning", "half", "sun")]]
    rows += [[skyline(n)] for n in ("HARBOUR", "PINE HILLS", "CANYON", "HIGH PASS", "LAST LIGHT")]
    sheet = np.full((sum(max(i.shape[0] for i in r) + 4 for r in rows), 340), 90, np.uint8); y = 0
    for r in rows:
        h = max(i.shape[0] for i in r); x = 2
        for i in r: sheet[y + h - i.shape[0]:y + h, x:x + i.shape[1]] = i * 255; x += i.shape[1] + 4
        y += h + 4
    Image.fromarray(sheet).resize((sheet.shape[1] * 3, sheet.shape[0] * 3), 0).save(sys.argv[1])
