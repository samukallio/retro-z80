# Negative

![Gameplay](negative.png)

A fight about the picture for the Retro-Z80, for two players or against the computer. Day is a black
figure that lives in the white, and night is a white figure that lives in the black. What is air for
one of them is solid ground for the other. Shots turn a part of the picture to the colour that the
shooter can move through, and who has more of it at the end wins.

## Playing

`negative.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe negative.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| Left, right | Arrow keys | A, D | Walk |
| All directions | Arrow keys | W, A, S, D | Aim, also diagonally |
| A | Space | F | Shoot. Hold it to go on |
| B | Enter | G | Jump, from the ground or off a wall |
| Start | P | R | Pause, then Select leaves the match |

In the menu, up and down select a row, and left and right change it: who plays the night, and how long
the match is. Player 1 is always the day. Without a button for about 15 seconds, the computer plays
against itself.

Both players stand on the same ground, from opposite sides. Night falls up, and its feet are at the top.

Shots are free, and there is no other tool for digging. They get larger when you wait: the mark next to
the player shows the size of the next one. Holding A gives the small ones, which are fast enough to
dig a tunnel while you walk.

| Time since the last shot | Radius |
| --- | --- |
| 0.2 seconds | 7 pixels |
| 0.6 seconds | 10 pixels |
| 1.2 seconds | 14 pixels |
| With a flashbulb | 24 pixels |

If a shot takes the ground away from around the other player, it is a hit. The third one turns the
player into a hole with a radius of 20 pixels, and it takes about two seconds until the player is back in
a new place. Your own shots do not hurt you. From time to time there is a flashbulb in the arena, which
makes the next shot of whoever takes it much larger.

The status line is as white as the arena. It also shows the share of both players in percent, the hits
that they have left, the flashbulb if they have it, and the time.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the sound engine are in the [library](../library/). Almost 2K of the ROM are free, and more
than 1K of the RAM for the program.

| File | Contents |
| --- | --- |
| `negative.asm` | Memory map, interrupt handler, ground, drawing |
| `game.asm` | Arena, players, shots, flashbulb, status line |
| `cpu.asm` | The computer as a player |
| `menus.asm` | Title, main loop, end of a match |
| `sound.asm` | Sound effects |
| `gfx.txt`, `music.txt` | Graphics and songs as text |
| `data.asm` | Generated from the two files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The game started as a copy of [Burrow](../burrow/). The arena has 256 x 246 pixels with one bit each, and
these bits are also the picture. There is one routine that checks if a player has room somewhere. It
compares the bits with the colour that belongs to the player, so day and night use the same code.

The upper half of a new arena is random, and the lower half is the same, turned by 180 degrees and
inverted. So both players start with the same arena, and with exactly half of it.

Nobody can be locked in. Shots never run out, they start inside of the player, and a horizontal shot also
explodes where there is only too little room for the body. A wall is enough to jump, so every hole has
a way out. After a hit, the pixels of the body go back to the player. Who comes back after the third
hit and finds no room gets a new hole.

The white pixels are counted while they change. To paint a byte, the game compares it with the new
colour, looks up the number of different bits in a table, and adds it to a sum. The arena is never
counted as a whole, except by the tests.

Players have an outline in the colour that they live in, so they never touch the ground. Everything small
inverts what is behind it. Explosions are grey for a moment, because nothing else is.

The computer looks in one of eight directions in every frame, and gives points for the ground that a shot
would change there, and for the other player. It knows nothing that is not in the picture, except for
the position of the other player. The three levels differ in how long they wait between shots, and the
easy one often shoots in a random direction.

The title song and the chords in it are mirrored in the second half: the melody of the night is the one
of the day, upside down.

The game runs at 50 frames per second. Only one shot can explode in every frame, the others wait. Large
explosions can still take two frames, and rarely three. After that, the game works ahead for two
seconds, so that the next ones are less visible.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, counts the white pixels,
and reports slow frames, players inside of the ground and stray memory accesses.

```
python tools/test.py rules            # Moving, digging, shots, hits and results, in prepared situations
python tools/test.py random 6         # 6 matches with random buttons, or the computer, on both sides
python tools/test.py levels 4         # The levels of the computer against each other
python tools/test.py rules rom        # Use the finished ROM image
```

`tools/profile.py` shows how much time every subroutine takes, and `tools/times.py` how long the frames
take. `python tools/build.py quick` skips the compression, which is enough for all of them.
