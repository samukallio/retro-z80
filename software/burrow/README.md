# Burrow

![Gameplay](burrow.png)

A prototype of a game like Liero for the Retro-Z80: two worms fight in an arena that can be dug and
blown away, pixel by pixel. It is for two players, or for one against the computer.

## Playing

`burrow.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe burrow.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| Left, right | Arrow keys | A, D | Walk |
| Up, down | Arrow keys | W, S | Aim |
| A | Space | F | Fire |
| B | Enter | G | Jump, or let go of the rope |
| Start | P | R | Next weapon |
| Start + A | P + Space | R + F | Dig where you aim. Hold them to go on |
| Start + B | P + Enter | R + G | Throw the rope where you aim |
| Start + Select | P + Backspace | R + T | Leave the match |

Select does the same as Start in combination with A and B, and on its own.

In the menu, up and down select a line. Left and right change it: 1 or 2 players, and the number of kills
that win, 5, 10, 15 or 25. With 1 player, the computer plays worm 2. If you kill yourself, the point goes
to the other player. The status line shows, for each player, the kills, the health, the
weapon and its ammunition. While a weapon reloads, you can use the others.

| Weapon | Shots | |
| --- | --- | --- |
| Gun | 30 | Fast, makes small holes |
| Rocket | 4 | Flies straight, and explodes when it hits something |
| Bomb | 3 | Bounces, and explodes after about two seconds, with splinters |

Dirt is dotted and can be removed. White rock and the border cannot. The rope pulls like a spring, and
holds until you let go or the ground at its end is gone.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the sound engine are in the [library](../library/). About 1.6K of the ROM and 0.5K of
the RAM for the program are free.

| File | Contents |
| --- | --- |
| `burrow.asm` | Memory map, interrupt handler, ground, drawing |
| `game.asm` | Arena, worms, rope, shots, explosions, status line |
| `bot.asm` | Computer player: finds its way through the arena, aims and shoots |
| `menus.asm` | Title, main loop, end of a match |
| `sound.asm` | Sound effects |
| `gfx.txt`, `music.txt` | Sprites and songs as text |
| `data.asm` | Generated from the two files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The arena has 256 x 248 pixels, below a status line of 8 rows. One bit per pixel says whether the ground
is solid, and everything that moves is compared with these bits. A table with one byte for every 8 x 8
pixels says what the ground consists of, which selects its pattern and whether it can be destroyed.

The picture is composed in a copy of the VRAM in RAM. To remove a sprite, the ground under it is drawn
again from the bits and the pattern. As in Pong, the areas that have changed are collected in a list,
which the vertical blank interrupt writes to the VRAM.

Explosions shake the picture by changing the address where it starts. It only moves down, by up to 2 rows,
so that the status line stays whole. The rows that appear above it are the white border at the bottom.

The game runs at 50 frames per second. An explosion while both ropes are out can take longer than a
frame. After that, the game works ahead for two seconds, so that the next ones are less visible.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames, worms inside of the ground and stray memory accesses.

```
python tools/test.py rules            # Walking, digging, weapons, rope and score, in prepared situations
python tools/test.py random 6         # 6 matches of 3 minutes with random buttons
python tools/test.py computer 6       # The same against the computer
python tools/test.py rules rom        # Use the finished ROM image
```

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for both of them.
