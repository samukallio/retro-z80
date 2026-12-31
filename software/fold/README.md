# Fold

![Gameplay](fold.gif)

A puzzle platformer for the Retro-Z80. Every level is a sheet of paper. If the door is too high, or
something sharp is in the way, fold away the part of the page in between. There are 37 levels.

## Playing

`fold.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe fold.bin
```

The emulator must be able to show effects that change on every scanline. Older builds of it show the
page torn or in the wrong place as soon as it is folded.

| Controller | Emulator | |
| --- | --- | --- |
| Left, right | Arrow keys | Move |
| A | Space | Jump |
| B | Enter | Choose a part of the page to fold away. If no crease is left, open the last fold |
| Select | Backspace | Open the last fold |
| Start | P | Pause. A then starts the level again, and B leaves it |

While choosing, up and down move the part, left and right change its size, A folds, and B goes back. A
part that can be folded moves a little.

* **Folding** takes whole rows out of the page, and everything below moves up. You stay on your part of
  the page, so you can walk over a crease, open the page again, and be somewhere else.
* You can only fold while **standing** on something, and not the row that you stand in.
* **Creases** is the number of folds that you can still make at the same time, and **rows** the largest
  size of one.
* **Jumps** still work for a few frames after running over an edge.
* **Keys**: the door opens when you have all of them.
* **Pins** hold their row flat.
* **Par** is the least number of folds with which the level can be solved. Opening a fold is free.

All levels can be chosen on the title page. The best results survive a reset, but not turning off the
power.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The game is larger than the ROM, so the build script compresses it, and `loader.asm` unpacks it into
the RAM. Both are in the [library](../library/).

| File | Contents |
| --- | --- |
| `fold.asm` | Memory map, interrupt handler, the kernel that folds the picture, text |
| `game.asm` | The page, the player, folding |
| `menus.asm` | Title, main loop, messages, records |
| `sound.asm` | Sound effects |
| `gfx.txt`, `levels.txt`, `music.txt` | Tiles, sprites, levels and songs as text |
| `data.asm` | Generated from the three files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The page in the VRAM is never folded. Every access to the VRAM loads the address counter of the video
circuit, and the picture continues from there. This also works between two scanlines, so reading a
single byte there selects the row that the next line shows. Leaving out rows folds the page, and showing
only some of them makes a part of it lower, which is all of the animation.

There is no way to find out where the beam is, except for the interrupt at the start of the vertical
blank. The interrupt handler therefore takes exactly the same time until the first line, and then 512
cycles for every line, on every path through the code. The byte is read in the middle of the 256 cycles
between the visible parts of two lines, and may be about 90 cycles early or late.

This takes nearly the whole frame. The text at the bottom needs no help, so the game runs while it is
drawn, which is about a tenth of the time. When the page is flat, the VRAM is shown as it is, and the
game has all of the time to itself.

## Levels

`tools/solver.cpp` moves the player in exactly the same way as the game, and tries every possible
movement and fold. This proves that a level can be solved, and finds its par. The first levels and
*Twice as thin* were made by hand. The others were found by changing random pages until they needed
enough folds, and then picking the best ones.

```
python tools/levels.py                      # Check all levels
python tools/levels.py 50 1 4 3 1 0 7       # Look for new ones: see the start of the file
```

If the movement in `game.asm` changes, `solver.cpp` must change as well. The tests notice if it does not.

## Testing

`tools/test.py` plays the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It compares the picture with what the state of the game says, and reports
VRAM accesses that disturb it, stray memory accesses and slow steps.

```
python tools/test.py solve            # Solve every level, and compare every step with the solver
python tools/test.py random           # Press random buttons
python tools/test.py air              # Try to fold just when the ground vanishes
python tools/test.py grace            # Jump a little too late
python tools/test.py again            # Start every level again just before the door
python tools/test.py change           # Watch the page between two levels
python tools/test.py timing           # Solve some levels with the kernel too early and too late
python tools/test.py solve rom        # Use the finished ROM image
```
