# Dispatch

![Gameplay](dispatch.png)

A game about a small railway for the Retro-Z80. Trains come in from the left, and every one shows the
number of the platform that it wants to go to. They never stop, so set the switches in time, and don't let
them collide. It is for one or two players, and every level has a new railway.

## Playing

`dispatch.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe dispatch.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| D-pad | Arrow keys | W, A, S, D | Go to the nearest switch in this direction |
| A | Space | F | Change the switch |
| B | Enter | G | Go to the next switch that a train will reach |
| Start | P | R | Pause. B leaves the game during a pause |

The tracks ahead of the trains are lit. A train is white if the switches lead it to its platform, and
hollow if they don't, or if it cannot get there any more. Platforms where a train is going to arrive are
white too. Before a train comes, its number blinks at its entry for more than two seconds.

| Train | Points | |
| --- | --- | --- |
| Local | 10 | Two cars |
| Freight | 20 | Four cars, slower. From level 4 on |
| Express | 30 | Three cars, faster. From level 5 on |

The points are multiplied by the level. A train at the wrong platform or a collision costs one of four
lives, and the game stops for a moment to say what went wrong. At the end of a level, one life comes back,
and there are 500 points if nothing went wrong. The record is kept until the power is turned off.

There are three modes:

- **1 player**.
- **2 players together**: each of them has a cursor, and they share the railway and the lives. There is
  more traffic.
- **2 players duel**: each of them has half of the screen, with the same railway. The first one without
  lives loses.

In the menu, left and right choose the first level, from 1 to 9. The railways grow up to level 9. After
that, the trains come more often and become faster. If nobody presses a button, the computer plays.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the sound engine are in the [library](../library/). About 600 bytes of the ROM and 1000 bytes
of the RAM for the program are free.

| File | Contents |
| --- | --- |
| `dispatch.asm` | Memory map, interrupt handler, drawing |
| `map.asm` | Makes the railways, and draws them |
| `game.asm` | Levels, traffic, trains, collisions, messages, status line |
| `cursor.asm` | Cursors, and the computer as a player |
| `menus.asm` | Title, main loop, end of a game |
| `sound.asm` | Sound effects |
| `gfx.txt`, `music.txt` | Sprites and songs as text |
| `data.asm` | Generated from the two files above and the system font. `tools/gfx.py` also draws the tracks and the logo |
| `loader.asm` | Unpacks the game after a reset |

## How it works

A railway is a grid of 9 columns and 9 lanes. From every point, tracks lead to the next column, in the
same lane or one above or below. The game chooses them at random from left to right, and tries again until
the railway fits the level: the number of switches and platforms, how many platforms an entry reaches, and
whether the cursor can get to every switch.

No train comes unless it can be handled. For each new one, the game looks for a way to its platform that
keeps it apart from all other trains, and that leaves time to change the switches between them. If there
is none, it tries another train a bit later. When a train goes another way than planned, the game plans
again.

The picture is composed in a copy of the VRAM in RAM, and a second copy has the railway without trains and
cursors, to remove them. The areas that have changed are collected in a list, which the vertical blank
interrupt writes to the VRAM.

The game runs at 50 frames per second. With many trains, some pictures take two frames. This is the case
for about 1% of them in the first levels, 6% in level 9 and 16% in level 20. To start a level takes up to
a second.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It compares the picture with one that it draws itself, and the VRAM with what
should be there, and reports slow frames and stray memory accesses.

```
python tools/test.py                  # Everything
python tools/test.py rules            # Trains, switches, collisions and lives, in prepared situations
python tools/test.py maps 100         # 100 railways of every level, checked by a second program
python tools/test.py demo             # With perfect play, no train may be lost
python tools/test.py bot              # Bots that press a button every 8 to 32 frames, from level 1 on
python tools/test.py random           # Random buttons in all modes
python tools/test.py rules rom        # Use the finished ROM image
```

A bot with a button every 8 frames makes no mistakes for 14 minutes. With one every 32 frames, it loses
around level 5.

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for both of them.
