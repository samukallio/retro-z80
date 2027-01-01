# Lamplighter

![Gameplay](lamplighter.png)

A stealth game for the Retro-Z80, for one player. You are a thief, and light is your enemy: whoever stands in it can
be seen, and in the dark you are nobody. Put out the lamps, and stay out of the lanterns of the guards. Their
light throws real shadows, which move with them. There are 12 nights, and then an ending.

## Playing

`lamplighter.bin` is a finished ROM image. The game needs a 32K ROM, which means a Rev B board, or a Rev A board
that has been modified for it. The emulator takes the image as an argument:

```
emulator.exe lamplighter.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| D-pad | Arrow keys | Walk |
| A | Space | Put out a lamp beside you, or take a key from the belt of a guard. Otherwise, throw a vial |
| B | Enter | Hold it to run, which is loud |
| Start | P | Pause. Then A goes on, and B gives up |

Take the crown, or in the last night the star, and return to the square where you came in. The eye in the panel
shows whether you are hidden, in the light, or seen. In the dark you are an outline, and in the light a black shape.

Left and right on the title choose a night, up to the first one that you have not finished. Each night has three
marks: for all coins, for not being seen by a guard that began to run, and for the time. All three coins of a night
also give one more life. You begin with three, and a guard who touches you takes one. The progress survives a
reset, but not turning off the power.

### Light and noise

| | |
| --- | --- |
| Lamp | By hand, it costs nothing, but a guard who sees that it is out lights it again |
| Vial of water | Flies straight ahead. It makes a lamp wet, and nobody can light it again. Glass breaks loudly, and guards come to look. There are only a few |
| Running, gravel | Guards who are near hear the steps |
| Walls, pillars | Stop light, and the eyes of the guards. Water only stops your feet |
| Star | Shines by itself. Once you carry it, you are always in the light |

### Guards

| Guard | |
| --- | --- |
| Lantern | Looks where it shines. It also sees you in the light of a lamp, up to half a screen away |
| Watchman | His lantern shines all around him, but he only sees what is in front of him |
| Dog | Does not need light: it smells you when you are close, unless there is a wall between you. It does not bite, but its barking calls the guards |

Guards walk the same way all the time. With a **?**, a guard has noticed something, goes there, looks around and
returns. With a **!**, it has seen you, calls the others and runs after you, as fast as you walk. It sees you
from far away only after a moment. To escape, leave the light: it only goes to where it has lost you. The
bass plays alone as long as you are hidden. Chords join it in the light, and the melody when a guard runs.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.

The lower half of the ROM contains the program, which runs in the RAM, and the upper half the levels, texts, music and
the code that is not needed while you play. About 1K of the RAM for the program is free, and 3.5K of the upper half.

| File | Contents |
| --- | --- |
| `lamplighter.asm` | Memory map, variables, interrupt handler |
| `game.asm` | The rules: thief, lamps, vials, things |
| `guards.asm` | What the guards notice and do, and how they find their way |
| `light.asm`, `fill.asm` | Light and shadows |
| `screen.asm`, `sprites.asm` | What has changed in the picture |
| `level.asm` | Unpacks and draws a level |
| `menus.asm`, `panel.asm`, `texts.asm` | Everything around a level |
| `sound.asm` | Which voices are heard |
| `boot.asm` | Copies the program to the RAM after a reset |
| `levels.txt`, `gfx.txt`, `music.txt` | Levels, pictures and songs as text |
| `data.asm` | Generated from the three files above and the system font |

## How it works

There are two pictures of each level in RAM: one in the dark, and one as if there was light everywhere. To
draw a light is to copy the part that it reaches from one to the other, so the light does not need its own colors.

A light goes through the rows of cells from its middle to the outside. What is lit in one row of pixels is a list
of spans. Their ends are rays, so they only move by a constant from row to row, and where there is a wall, a span is cut,
and the new ends are rays through the corners of the wall. This makes shadows that are exact to the pixel.
One lantern takes about 50,000 cycles, and a full circle 110,000 to 130,000. A frame has 159,744.

The game makes 25 steps per second. Only half of the guards move in each of them, so at most two lanterns have to be
drawn again. The vertical blank interrupt writes the changed parts to the VRAM. A step has 2 frames. Most
nights are almost never late. In the worst ones, the watchman and the treasury, about 1 step of 10 takes 3 frames. Opening the
doors takes 6 frames once, because all lamps are drawn again.

The thief is in the light if two of five points under the feet are lit in the picture. So what you see is also
what the guards see. They find their way with a search from the goal, a few nodes in every step.

## Testing

`tools/test.py` runs the finished ROM image in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy.

```
python tools/test.py all              # Everything below, about a minute
python tools/test.py rules            # Lamps, noises, guards, doors, lives, records
python tools/test.py levels           # Plays a solution of every level
python tools/test.py random 28        # Random buttons, also in the menus
```

The light is compared with a second model, which follows a ray to every pixel, and the VRAM with the picture in
RAM. The tests also look for memory accesses at the wrong time, and for changes in the program.

`tools/solve.py` proves that every level can be finished, with all coins and without being seen. A plan in
`tools/plans.txt` says what to do in which order. The solver finds the fastest way between these places on
which no guard notices the thief, and writes the buttons to `tools/solutions.txt`. They have to be
solved again after a change of the levels, the speeds or the guards:

```
python tools/solve.py 3 5             # Only levels 3 and 5
```

To change the difficulty, see `time`, `vials` and the routes in `levels.txt`, and `ALARM_MAX`, `SIGHT` and
`LOSE_TIME` in `guards.asm`.
