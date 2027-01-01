# Perigee

![Gameplay](perigee.gif)

Pinball for the Retro-Z80, for one to four players. There are two tables, which are two screens high and
follow the ball. Both have bumpers, two banks of targets, orbits and multiball. On the second one, a black
hole bends the paths of the balls.

![The second table](horizon.gif)

## Playing

`perigee.bin` is a finished 32K ROM image for the EEPROM. It needs a Rev B board, or a Rev A board modified
for a 32K ROM. The emulator takes it as an argument:

```
emulator.exe perigee.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Left | Left arrow | Left flipper |
| Right or A | Right arrow or Space | Right flipper |
| Down or B | Down arrow or Enter | Hold it to pull the plunger, and let go to launch the ball |
| Up | Up arrow | Push the table, and the ball to the right |
| B | Enter | Push the ball to the left |
| Start | P | Pause. B then leaves the game |

On the title page, up and down change the table, left and right the number of players, and A starts.
Everyone has three balls.

### Solar System

* **Journey**: shoot the ball up one side of the table and around, so that it comes down the other side.
  Every such orbit leads to the next planet, and is worth more than the last. Saturn has an extra ball,
  and Neptune completes the solar system for 500000 points.
* **Inlanes**, next to the flippers, make an orbit count twice for five seconds.
* **Targets**: hit all six to open the hole. Shoot the ball into it to start multiball with three balls.
  Every orbit is then a jackpot, and after a jackpot, the hole has a super jackpot.
* **The hole** has a surprise if it is not open.
* **Lanes** at the top: light all three to increase the bonus multiplier, and the value of the bumpers.
  The flippers move the lights.
* **Skill shot**: launch the ball through the lane that flashes.

### Event Horizon

* **The black hole** pulls every ball that is near it. A ball that falls in comes out below, with a
  surprise.
* **Turns**: every full turn of a ball around the hole brings it closer to the speed of light, and is worth
  more than the last. The sixth has an extra ball, and the eighth reaches light speed for 250000 points.
  Inlanes make a turn count twice for five seconds.
* **Skill shot**: a full turn within five seconds after the launch.
* **Satellite**: it circles the hole. Every third hit increases the bonus multiplier.
* **ESCAPE**: each of the six targets is a letter, and every orbit along the sides of the table adds one
  that is missing. With all of them, the next ball that falls into the black hole makes it a white hole,
  which pushes the balls away, and starts multiball with three balls. Every hit of the satellite and every
  orbit is then a jackpot.

### Both tables

* **Saver**: while the light between the flippers flashes, a lost ball comes back.
* **Tilt**: pushing the table too often costs the ball and its bonus.

The five best scores of each table survive a reset, but not turning off the power.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the program, and `loader.asm` unpacks it from the lower half of the ROM into the
RAM. The upper half is always readable, and has the menus and the data. The compressor, the loader and the
sound engine are in the [library](../library/). About 10K of the lower half and 9K of the upper half of the
ROM are free.

| File | Contents |
| --- | --- |
| `perigee.asm` | Memory map, interrupt handler, scrolling, drawing |
| `physics.asm` | Balls, walls, flippers |
| `game.asm` | Rules, lights, status line |
| `menus.asm` | Title, turns of the players, records |
| `horizon.asm` | The black hole, the satellite, and the other rules of the second table |
| `setup.asm`, `setup_vars.asm` | Builds a table when it is selected |
| `sound.asm`, `effects.asm` | Sound effects |
| `texts.asm` | Messages |
| `upper.asm` | The upper half of the ROM, from `perigee.asm` |
| `tools/table.py`, `tools/table2.py` | The tables: walls, targets, lights and decoration as points |
| `music.txt` | Songs as text |
| `data.asm` | Generated from the tables, the songs and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The picture of a table takes 16K, so the ROM only has the corners of the walls, and a list of discs and
patterns. When a table is selected, the game draws it from them, and calculates the direction of every
wall. This takes about a second.

Row R of the table is always in row R modulo 256 of the VRAM. The table scrolls by changing the address
where the picture starts, and only the rows that appear have to be written, together with the status line,
which moves along through the VRAM. Balls, flippers and lights are drawn right into the picture of the
table, and the areas that have changed are collected in a list for the vertical blank interrupt.

The balls and flippers move in four steps per frame. A list for every 32 rows and each half of the table
says which walls are near, and every wall has a box around it, so that the exact distance is only
calculated for a few. The flippers are not just walls: the speed of their surface at the place where
they hit the ball is added to it, so aiming works as on a real table.

The pull of the black hole comes from a table with its strength for every 4 x 4 pixels. Near the hole, most
of the normal gravity is taken away, because balls could not circle it otherwise.

The game runs at 50 frames per second. After a frame that was too slow, which is most likely with three
balls, it works ahead for two seconds, so that hardly any more frames are lost.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames, balls inside of walls and stray memory accesses.

```
python tools/test.py rules            # Launches, flippers, targets, orbits and so on, in prepared situations
python tools/test.py play 1 3         # A bot plays 3 games, starting with this seed
python tools/test.py rules rom        # Use the finished ROM image
python tools/test.py rules horizon    # The second table
```

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for all of them.
