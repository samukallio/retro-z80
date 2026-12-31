# Perigee

![Gameplay](perigee.gif)

Pinball for the Retro-Z80, for one to four players. The table is two screens high, and follows the
ball. It has three bumpers, two banks of targets, orbits, a hole and multiball.

## Playing

`perigee.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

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

On the title page, left and right change the number of players, and A starts. Everyone has three balls.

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
* **Saver**: while the light between the flippers flashes, a lost ball comes back.
* **Tilt**: pushing the table too often costs the ball and its bonus.

The five best scores survive a reset, but not turning off the power.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the sound engine are in the [library](../library/). About 300 bytes of the ROM are free.

| File | Contents |
| --- | --- |
| `perigee.asm` | Memory map, interrupt handler, scrolling, drawing |
| `physics.asm` | Balls, walls, flippers |
| `game.asm` | Rules, lights, status line |
| `menus.asm` | Title, turns of the players, records |
| `setup.asm` | Builds the table when the game starts |
| `sound.asm` | Sound effects |
| `tools/table.py` | The table: walls, targets, lights and decoration as points |
| `music.txt` | Songs as text |
| `data.asm` | Generated from the two files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The picture of the table takes 16K, and does not fit into the ROM, not even compressed. The ROM only has
the corners of the walls, and a list of discs and patterns. When the game starts, it draws the table from
them, and calculates the direction of every wall.

Row R of the table is always in row R modulo 256 of the VRAM. The table scrolls by changing the address
where the picture starts, and only the rows that appear have to be written, together with the status line,
which moves along through the VRAM. Balls, flippers and lights are drawn right into the picture of the
table, and the areas that have changed are collected in a list for the vertical blank interrupt.

The balls and flippers move in four steps per frame. A list for every 32 rows and each half of the table
says which walls are near, and every wall has a box around it, so that the exact distance is only
calculated for a few. The flippers are not just walls: the speed of their surface at the place where
they hit the ball is added to it, so aiming works as on a real table.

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
```

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for all of them.
