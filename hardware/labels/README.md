# Cartridge labels

![Labels](overview.png)

![Black and white labels](mono/overview.png)

A label for the front of the cartridge of every game, in colour and in black and white. `sheet.pdf` has two of each, to print on A4 at 100 %, and
`mono/sheet.pdf` the same in black and white. The line at the bottom of every page must be 50 mm long.

* **Size**: 51 x 23 mm with corners of 1 mm, for the recess of 52 x 24 mm in the shell. The pictures go 1 mm
  beyond the edge. The label must not be thicker than 0.3 mm, including laminate.
* **Band** on the left: the name of the console, stripes in the colours of the case, and the number of players.
* **Titles** use the font of the console, or the lettering of the title screen.

`python labels.py` draws everything again, and `python labels.py ping` only the label of Ping, with the sheet and
the overview. It needs `fonttools`, Chrome or Edge, and the font Bahnschrift, which
comes with Windows. `labels.py` has the pictures, and `art.py` the helpers and the band. For every game, there is
an SVG with the bleed, and a PNG at the finished size.

`python mono.py` draws the black and white ones into `mono/`, in the same way. It also needs `numpy` and `pillow`. They consist
of the graphics of the games, read from `software/`, and a pixel is 0.2 mm.
