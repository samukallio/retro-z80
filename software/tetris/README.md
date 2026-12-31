# Tetris

![Gameplay](tetris.gif)

Tetris for the Retro-Z80, with music, for one or two players, or against the computer. It is a new
program, independent of the first Tetris in the [archive](../archive/).

The music is *Korobeiniki*, Mozart's *Rondo alla Turca* and Grieg's *In the Hall of the Mountain King*.

## Playing

`tetris.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe tetris.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Left, right | Arrow keys | Move |
| Down | Arrow key | Fall faster |
| Up | Arrow key | Drop to the floor |
| A | Space | Rotate clockwise |
| B | Enter | Rotate counterclockwise |
| Select | Backspace | Hold: put the piece aside, or swap it with the one that is there |
| Start | P | Pause. B then leaves the game |

In the emulator, the second controller is W, A, S and D for the directions, F for A, G for B, R for
Start, and T for Select.

In the menu, up and down select a line, left and right change its option, and A or Start begins. After
20 seconds without a button, the computer shows how to play.

* **Marathon**: the level goes up every 10 lines, from the selected one up to 20.
* **Sprint**: clear 40 lines as fast as possible.
* **VS computer**: nine levels. After a win, the next opponent is one level better.
* **VS player 2**: with the second controller.

The best score and the best time survive a reset, but not turning off the power.

### Rules

The pieces come in shuffled sets of seven, and rotate as in the current official games, including the
wall kicks. A piece on the floor locks after half a second. Moving it starts that time again, up to 15
times.

| | Points x level | Garbage |
| --- | --- | --- |
| 1, 2, 3, 4 lines | 100, 300, 500, 800 | 0, 1, 2, 4 |
| T-spin with 0, 1, 2, 3 lines | 400, 800, 1200, 1600 | 0, 2, 4, 6 |
| Small T-spin with 0, 1, 2 lines | 100, 200, 400 | 0, 0, 1 |
| Empty playfield | 2000 more | 6 more |
| Combo | 50 more for every clear in a row | Up to 5 more |

Four lines and T-spins with lines are worth one and a half times as much right after another one of them
(*B2B*), and send one more row of garbage. Garbage first cancels the rows that are on their way to you,
which the bar next to the playfield shows. The rest goes to the other player, and arrives when their next
piece locks without clearing a line.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The game is larger than the ROM, so the build script compresses it, and `loader.asm` unpacks it into
the RAM. Both are in the [library](../library/), and so is the sound engine. Only a few bytes of the ROM are free.

| File | Contents |
| --- | --- |
| `tetris.asm` | Memory map, interrupt handler, drawing |
| `game.asm` | Rules, and drawing the playfields |
| `cpu.asm` | Computer player |
| `menus.asm` | Title, main loop, everything around the playfields, records |
| `sound.asm` | Sound effects |
| `music.txt` | Songs as text |
| `tools/gfx.py` | Draws the title picture and the blocks, and writes `data.asm` |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The picture is composed in a copy of the VRAM in RAM. All VRAM accesses happen during the vertical
blank. The rows and columns that have changed are marked, and up to 1504 bytes of them are copied per
frame. The rest follows in the next one. When a piece drops, the whole picture moves by a few pixels,
which only takes another start address.

For every frame, the game makes a list of what each cell of the playfield should look like, with the
falling piece, its ghost and all effects, and only draws the cells that are different from the picture.
Blocks know which of their neighbours belong to the same piece, so pieces have an outline.

The computer rates every place where the current piece and the one on hold can be dropped, by the height,
holes and steps that it leaves, four places per frame. Weaker levels think longer, press the buttons more
slowly and make random mistakes.

Some frames, mostly those where a piece drops, take longer than 1/50 second and are shown one frame late.
The clock and the music are not affected.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames and stray memory accesses.

```
python tools/test.py rules            # Scoring, rotation, garbage and so on, in prepared situations
python tools/test.py play 4           # The computer plays for 4 minutes, at every level
python tools/test.py versus 2         # The same against an opponent
python tools/test.py rules rom        # Use the finished ROM image
```

While working on the game, `python tools/build.py quick` skips the compression.
