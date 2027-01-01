"""Drawing helpers for the cartridge labels.  Everything is SVG text, in units of 0.1 mm."""

import math, random, re
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOFTWARE = HERE.parent.parent / "software"

W, H, BLEED = 510, 230, 10          # The finished label is 51 x 23 mm.  The picture goes 1 mm beyond it.
BAND = 52                           # Width of the band with the name of the console, on the left.

CREAM, RED, AMBER, BLUE, INK = "#e6dfcd", "#a63a32", "#e2a33b", "#4d6f8f", "#1c1f2b"    # Colours of the case.


def n(v): return f"{v:.2f}".rstrip("0").rstrip(".")
def attrs(a): return "".join(f' {k.rstrip("_").replace("_", "-")}="{n(v) if isinstance(v, float) else v}"' for k, v in a.items())
def rect(x, y, w, h, fill, **a): return f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" fill="{fill}"{attrs(a)}/>'
def circle(x, y, r, fill="none", **a): return f'<circle cx="{n(x)}" cy="{n(y)}" r="{n(r)}" fill="{fill}"{attrs(a)}/>'
def ellipse(x, y, rx, ry, fill="none", **a): return f'<ellipse cx="{n(x)}" cy="{n(y)}" rx="{n(rx)}" ry="{n(ry)}" fill="{fill}"{attrs(a)}/>'
def path(d, fill="none", **a): return f'<path d="{d}" fill="{fill}"{attrs(a)}/>'
def poly(points, fill, **a): return path("M" + "L".join(f"{n(x)} {n(y)}" for x, y in points) + "Z", fill, **a)
def line(x0, y0, x1, y1, stroke, width, **a): return path(f"M{n(x0)} {n(y0)}L{n(x1)} {n(y1)}", stroke=stroke, stroke_width=width, **a)
def group(*items, **a): return f"<g{attrs(a)}>" + "".join(items) + "</g>"
def clip(name, shape): return f'<clipPath id="{name}">{shape}</clipPath>'
def mirror(x, *items): return "".join(items) + group(*items, transform=f"translate({n(2 * x)} 0) scale(-1 1)")


def cells(rows, x, y, size, grow=0.15):
    """The lit cells of a pixel picture, as path data.  They overlap a little, so that no seams show."""
    out = []
    for j, row in enumerate(rows):
        for m in re.finditer("#+", row):
            x0, x1 = x + m.start() * size - grow, x + m.end() * size + grow
            out.append(f"M{n(x0)} {n(y + j * size - grow)}H{n(x1)}V{n(y + (j + 1) * size + grow)}H{n(x0)}Z")
    return "".join(out)


def system_font():
    data = []
    for l in (SOFTWARE / "library/font.asm").read_text(encoding="latin-1").splitlines():
        code = l.split(";")[0]
        if re.match(r"\s*db\b", code): data += [int(v, 16) for v in re.findall(r"\$([0-9A-Fa-f]{2})", code)]
    return data


FONT = system_font()


def text_rows(text):
    """A line in the font of the console, but with the same gap after every letter.  The lowest bit is the leftmost pixel."""
    glyphs = []
    for c in text:
        if c == " ": glyphs.append(["..."] * 8); continue
        g = [f"{v:08b}"[::-1].replace("0", ".").replace("1", "#") for v in FONT[ord(c) * 8:ord(c) * 8 + 8]]
        x0, x1 = min(r.index("#") for r in g if "#" in r), max(r.rindex("#") for r in g if "#" in r)
        glyphs.append([r[x0:x1 + 1] for r in g])
    rows = [".".join(r) for r in zip(*glyphs)]
    while "#" not in rows[-1]: rows.pop()
    while "#" not in rows[0]: rows.pop(0)
    return rows


# --- Small lettering, as outlines, so that the files do not depend on installed fonts ---

_sans = None

def sans(text, x, y, height, fill, anchor="start", tracking=0.06, **a):
    """Bold capitals.  height is that of a capital, and y the baseline."""
    global _sans
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont
    from fontTools.pens.svgPathPen import SVGPathPen
    if not _sans: _sans = instantiateVariableFont(TTFont("C:/Windows/Fonts/bahnschrift.ttf"), {"wght": 700, "wdth": 100})
    glyphs, cmap = _sans.getGlyphSet(), _sans.getBestCmap()
    scale = height / _sans["OS/2"].sCapHeight
    pos, parts = 0, []
    for c in text:
        g = cmap[ord(c)]
        pen = SVGPathPen(glyphs); glyphs[g].draw(pen)
        if pen.getCommands(): parts.append(f'<path transform="translate({n(pos)} 0)" d="{pen.getCommands()}"/>')
        pos += glyphs[g].width + tracking * height / scale
    width = (pos - tracking * height / scale) * scale
    x -= {"start": 0, "middle": width / 2, "end": width}[anchor]
    return f'<g transform="translate({n(x)} {n(y)}) scale({scale:.5f} {-scale:.5f})" fill="{fill}"{attrs(a)}>' + "".join(parts) + "</g>"


def label(name, picture, players, defs=""):
    """The picture of a game with the band that all labels share."""
    b = BLEED
    band = rect(-b, -b, BAND + b, H + 2 * b, CREAM)
    for i, c in enumerate((RED, AMBER, "#2f4a66")): band += rect(BAND - 15 + i * 5, -b, 5.1, H + 2 * b, c)
    band += group(sans("RETRO-Z80", 0, 0, 17, INK, tracking=.09), transform=f"translate(27.5 {H - 47}) rotate(-90)")
    # Number of players: a figure and the digits, upright.
    x, y = 18.5, H - 33
    band += circle(x, y, 4.2, INK) + path(f"M{x - 7} {y + 12.5}a7 7 0 0 1 14 0z", INK)
    band += sans(players, x, H - 9, 8.5, INK, "middle")
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-b} {-b} {W + 2 * b} {H + 2 * b}" width="{(W + 2 * b) / 10}mm" height="{(H + 2 * b) / 10}mm">'
            f"<title>{name}</title><defs>{clip('art', rect(BAND - 1, -b, W + b - BAND + 1, H + 2 * b, '#000'))}{defs}</defs>"
            f'<g clip-path="url(#art)">{picture}</g>{band}</svg>\n')
