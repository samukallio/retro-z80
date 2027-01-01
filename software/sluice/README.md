# Sluice

![Gameplay](sluice.png)

A puzzle game about falling water for the Retro-Z80. Dig channels through the ground, and lead the
water into the buckets before it runs out. There are 24 levels.

## Playing

`sluice.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe sluice.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Directions | Arrow keys | Move the cursor |
| A | Space | Dig, also while moving. Open or close a gate |
| B | Enter | Turn the water on and off |
| Select | Backspace | Before the water: take back the last dig. After that: go back to the digging |
| Start | P | Pause. A then starts the level again, B leaves it, and Start goes on |

* **Digging**: every level has a limit, and most of the later ones do not allow a single dig too many.
  Going back with Select keeps what was dug before the water was turned on for the first time, so a plan
  can be changed a little and tried again.
* **Water** falls as long as it can, and then runs to the side. It keeps its direction until something
  is in the way. Water from a spring goes to both sides in equal parts.
* **Buckets** show how much they still need, in tens of units like the water that is left. Full ones
  spill over.
* **Rock** cannot be dug away. Where it is thick, only its edge is drawn with bricks.
* **Lava** and **drains** swallow the water.
* **Gates** can be turned at any time, and this is free. Closed ones carry water like a floor.
* **Doors** open when all **switches**, the small buckets with a lock, are full.
* **Par** is the least number of digs that is known for the level.

All levels can be chosen on the title page: left and right change the level by one, and up and down by
five. The best results survive a reset, but not turning off the power.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The game is larger than the ROM, so the build script compresses it, and `loader.asm` unpacks it into
the RAM. Both are in the [library](../library/).

| File | Contents |
| --- | --- |
| `sluice.asm` | Memory map, interrupt handler, cursor, changes of the picture |
| `water.asm` | The movement of the water |
| `game.asm` | Levels, digging, buckets, gates and doors |
| `menus.asm` | Text, title, pause, records |
| `sound.asm` | Sound effects |
| `gfx.txt`, `levels.txt`, `music.txt` | Tiles, levels and songs as text |
| `data.asm` | Generated from the three files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The field has 128 x 112 cells of 2 x 2 pixels. A cell is empty, solid, or contains one unit of water
with a direction. These are three planes with one bit per cell, so the Z80 moves eight cells at once.

In every step, the rows are processed from the bottom to the top. Water falls if the cell below is free.
Otherwise it moves to the side, to the right in even steps and to the left in odd ones, and a whole run
of water moves together. If it is blocked, it turns around. Every move clears one cell and sets
another, so water can neither appear nor vanish. To the left, the same code runs with mirrored bytes.

Parts of a row where nothing has moved for a while are skipped until something changes next to them.
This is why a full basin costs nearly no time.

The program compares the result with what is on the screen, and writes a list of all changes. The
interrupt handler copies it into the VRAM in the next vertical blank. If the list is full, the rest
follows one frame later, and the water waits for it. The cursor belongs to the interrupt handler and
never waits.

A step takes one frame most of the time, and two if much water is moving at once. Solving the levels
runs at 81 to 100 % of 50 steps per second. No step has taken longer than three frames in the tests.

## Levels

`levels.txt` contains the levels as text, with a solution for each. `tools/model.cpp` contains the rules
once more, and plays all of the solutions.

```
python tools/levels.py                      # Check all levels
python tools/levels.py search 11            # Look for a solution of level 11 with fewer digs
```

The search starts from the known solution and from tunnels along other routes, changes them at random, and
only digs before the water is turned on. It does not prove that par is the minimum.

The first seven levels were made by hand, and teach the rules. The others come from `tools/design.cpp`.
It connects caves with plugs of earth, gates and doors at random, tries the possible ways to solve them,
and then changes the level to make it better:

* Nothing is there without a reason. A plug or a gate that is not part of the solution is part of a game
  that fills all buckets but one. Water reaches every cave and every door, the switches are needed, and
  lava and drains rule out something that would work without them.
* There are few solutions. Opening everything, or always filling the nearest bucket, is not one of them.
* Most levels are solved by thinking before the water is turned on. Only three of the later ones need
  something to be done while it flows, and then there is at least about a second of time for it.

The best ones were picked by hand.

```
python tools/levels.py luck                 # Solve them by digging and turning gates at random
clang++ -O2 -march=native -std=c++17 tools/design.cpp -o build/design.exe
build/design.exe 1 600 6                    # Look for six new levels for 10 minutes, with seed 1
```

If the rules in `water.asm` change, `model.cpp` must change as well. The tests notice if it does not.

## Testing

`tools/test.py` plays the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It compares every unit of water with `model.cpp` and the picture with the
state of the game, and checks that no water appears or vanishes. It also reports VRAM accesses that
disturb the picture, stray memory accesses and slow steps.

```
python tools/test.py solve            # Solve every level
python tools/test.py random           # Dig and press buttons at random
python tools/test.py menus            # Title, pause, taking back digs, records, reset
python tools/test.py symmetry         # Pour water on tables, and compare both sides
python tools/test.py solve rom        # Use the finished ROM image
```
