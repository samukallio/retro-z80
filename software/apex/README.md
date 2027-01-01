# Apex

![Gameplay](apex.png)

A road race at night for the Retro-Z80, with curves, hills and traffic. Overtake seven rivals and a few
trucks, and reach the end of each of the five stages before the time is up.

## Playing

`apex.bin` is a finished 32K ROM image. It needs a board that can use a 32K ROM: Rev B, or a Rev A
board that has been modified for it. The emulator takes the image as an argument:

```
emulator.exe apex.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Left, right | Arrow keys | Steer. On the title screen: choose the first stage |
| A | Space | Accelerate |
| B | Enter | Brake |
| Start | P | Start, pause |
| Select | Backspace | Music on or off |

- In a curve, the car is pushed to the outside, and more so at a high speed. Signs with arrows stand
  outside of the sharp curves. In the sharpest ones, steering alone is not enough at full speed.
- Right behind another car there is less wind, and the car becomes a bit faster than it could be alone.
- After driving into another car, the player has only three quarters of the speed of that car. Touching
  one at the side pushes the player away.
- It is slow next to the road. Posts only cost some speed there, but trees and signs cause a crash.
- At the checkpoint in the middle of a stage, there is more time.

At the end of a stage, there are points for the place (60, 45, 35, 28, 22, 16, 10 and 5), and one for
every second that is left. The tour goes on with the next stage in any place. When the time is up, it is
over. The record survives a reset, but not turning off the power.

| Stage | | Time in seconds | Next to the road | |
| --- | --- | --- | --- | --- |
| 1 | Harbour | 42 + 21 | Street lamps, containers | Cranes and ships |
| 2 | Pine Hills | 40 + 20 | Pines, posts | Wooded hills |
| 3 | Canyon | 43 + 21 | Cacti, rocks | Table mountains |
| 4 | High Pass | 44 + 22 | Snowy pines, poles | Snow: the car steers more slowly |
| 5 | Last Light | 46 + 23 | Towers, signs | A city |

Every stage has its own ground, horizon, moon, trucks and song as well.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game into the lower half of the ROM, and `loader.asm` unpacks it into the
RAM. The compressor and the loader are in the [library](../library/). The upper half can always be read at
`$8000`, and has the pictures, songs and tracks, and the code that prepares the tables. Nothing there is
copied: the cars and the horizon are drawn directly from the ROM. About 9900 bytes are free in the lower
half, 1280 in the upper one, and 3400 bytes of the RAM for the program.

| File | Contents |
| --- | --- |
| `memory.asm` | Hardware, memory map and other constants |
| `apex.asm` | Variables, interrupt handler, the lists for the VRAM |
| `road.asm` | Calculates and draws the road |
| `sprites.asm` | Cars, trees and signs, and the hills at the horizon |
| `game.asm` | Main loop, track, player, other cars |
| `menus.asm` | Texts, title, tour, results |
| `sound.asm` | Music, engine and sound effects |
| `upper.asm` | The upper half of the ROM: makes the tables at the start and the ground of every stage |
| `music.txt` | Songs as text |
| `tools/stages.py` | The stages: tracks, ground, scenery |
| `tools/art.py` | The pictures |
| `data.asm` | Generated from the files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How the road is drawn

The road has 108 lines. Each of them has a fixed distance, and the track is a list of blocks with a curve
and a slope. From the front to the back, the curves are added up twice to get the middle of the road, and
the slopes to get the row on the screen. Lines behind a hill are left out, and rows between two lines show
the one in front of them. Every line then has a left and a right edge, a style (the pattern of the ground
and the width of the white border), and the position of the line in the middle.

There is not enough time to draw all of this again in every frame, and the VRAM can only be written in the
vertical blank, which is long enough for about 2200 bytes. But from one picture to the next, most of a row
stays the same. So the game remembers what every row shows, and compares it with what it should show:

- If an edge or the line in the middle has moved, only the two bytes with the edge are written, and
  those that it has left. They come from tables with the pattern of the ground already in them.
- If the style has changed, the ground is filled up to the edges.
- Only if an edge comes from the border of the screen, or moves very far, the whole row is drawn again.

On a flat road, the nearest 72 rows are calculated in pairs. Far away, there are only edges.

The changes go into a copy of the road in RAM, and into a list for the vertical blank. This list is a
program: it only consists of `ld hl, data` and `ld (address), hl`, and takes 13 cycles per byte. It is made
with `push`, from the end to the start. If it is full, it is shown, and the rest follows in the next
vertical blank. Together with the sprites, it can never become longer than the vertical blank.

The cars, trees and signs are black rectangles with a picture in them. They are not in the copy of the
road, and are written again in every frame, after the road. Where one was before, the list puts the road
back.

The work is divided into two steps. One moves the edges and everything that stands on the
road, and both move the stripes and the line in the middle, because these show the speed. If this takes too much time, the stripes
also stand still in the first step for a while.

Two other ways were tried first. Drawing prepared rows and choosing one for each line while the picture is
displayed, as in Fold, is exact only to 2.5 pixels, needs a third of the time, and leaves no way to put
cars in front of the road. Writing whole rows takes too much time.

## Speed

The speed of the game does not depend on the number of pictures, because everything moves by the time
that has passed. With one of the steps in every frame, there would be 50 per second. Measured with a bot that
drives through a stage:

| Stage | Steps per second |
| --- | --- |
| 1 | 33 |
| 2 | 25 |
| 3 | 30 |
| 4 | 25 |
| 5 | 28 |

The longest list in these races took 23112 of the 28672 cycles of the vertical blank, and the most that fits
into the buffers takes 28288.

## Tests

`python tools/test.py` runs the game in the headless model of the library, and `python tools/test.py rom` does
the same with the finished ROM. A bot drives all stages, and other tests press random buttons or set up
situations by hand, or look for the pictures of every stage on the screen. The road is compared with one that is drawn by another program, `tools/model.py`,
and the VRAM with its copy. The tests also count accesses to the VRAM while the picture is displayed.
They begin after the start: the game clears the screen once without waiting, which may be visible for one or
two frames after a reset.
