"""What a row of the road should look like, calculated in a different way than in road.asm."""
import numpy as np
WIDTHS = [4, 3, 2, 1, 8, 7, 6, 5, 4, 3, 2, 4]
COLUMNS = np.arange(256)
HORIZON = 111


def pattern(byte): return (byte >> (COLUMNS & 7)) & 1


def colors(style, y):
    """Ground and road."""
    dense, sparse, marker = 4 <= style <= 8, 9 <= style <= 10, style == 11
    ground = (0x44 if y & 1 else 0x11) if dense else 0x44 if sparse and y & 1 else 0
    return pattern(ground), pattern((0xAA if y & 1 else 0x55) if marker else 0)


def row(y, style, left, right, dash, width):
    """256 pixels.  left is 8 pixels to the left of the edge, or None if it is outside.  So is dash."""
    style >>= 1
    ground, road = colors(style, y); w = WIDTHS[style]
    out = road.copy()
    if left is not None: out = np.where(COLUMNS < left + 8, 1, out); out = np.where(COLUMNS < left + 8 - w, ground, out)
    if left == 255: return ground
    if right != 255:
        out = np.where(COLUMNS >= right, 1, out); out = np.where(COLUMNS >= right + w, ground, out)
    if dash is not None: out[dash:dash + width] = 1
    return out


def dash_width(line): return ((HORIZON - line) >> 5) + 1
