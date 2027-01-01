"""The pictures of the game: cars, trucks, and what stands next to the road, in all sizes.

They are calculated from the same description for every size.  Everything is symmetrical except for
the arrows, so that only the left half has to be in the ROM.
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


def player(turn):
    """The car of the player, from behind, in a curve to the left or straight on."""
    w, h = 48, 29; r, c = np.arange(h)[:, None], np.arange(w); d = -3 * turn
    x = np.abs(c - 23.5) / 24 + 0 * r; roof = np.abs(c - 23.5 - d * np.clip(11 - r, 0, 9) / 9) / 24
    im = (r < 11) & (roof < .46 + .03 * r)
    im &= ~((r >= 2) & (r < 9) & (roof < .36 + .03 * r))
    im |= (r >= 9) & (r < 12)
    im |= (r >= 12) & (r < 24) & (x < .95)
    im &= ~((r == 12) & (x < .9))
    im &= ~((r >= 14) & (r < 20) & (x > .42) & (x < .9))
    im |= (r >= 15) & (r < 19) & (x > .47) & (x < .85)
    im &= ~((r >= 15) & (r < 19) & (x > .64) & (x < .68))
    im &= ~((r >= 15) & (r < 20) & (x < .22))
    im |= (r >= 16) & (r < 19) & (x < .16) & ((np.minimum(c, 47 - c) + r) % 2 == 0)
    im &= ~((r == 21) & (x < .95))
    tyre = np.abs(c - 23.5 - d * .7) / 24
    im |= (r >= 24) & (tyre > .6) & (tyre < .95) & ((r + np.minimum(c, 47 - c)) % 2 == 0)
    return im


def pack(im):
    """Bytes of all rows, with the leftmost pixel in bit 0."""
    h, w = im.shape; im = np.pad(im, ((0, 0), (0, -w % 8)))
    return np.packbits(im, axis=1, bitorder="little")


if __name__ == "__main__":
    import sys
    from PIL import Image
    rows = [[f(w) for w in SIZES] for f in (car, truck, tree, arrow, post)] + [[player(0), player(1), player(-1)]]
    sheet = np.full((sum(max(i.shape[0] for i in r) + 4 for r in rows), 300), 90, np.uint8); y = 0
    for r in rows:
        h = max(i.shape[0] for i in r); x = 2
        for i in r: sheet[y + h - i.shape[0]:y + h, x:x + i.shape[1]] = i * 255; x += i.shape[1] + 4
        y += h + 4
    Image.fromarray(sheet).resize((sheet.shape[1] * 4, sheet.shape[0] * 4), 0).save(sys.argv[1])
