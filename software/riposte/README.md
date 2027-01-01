# Riposte

![Gameplay](riposte.png)

A fencing duel for the Retro-Z80, for two players or against the computer. One hit wins the point, so it is
about distance, feints and the right moment.

## Playing

`riposte.bin` is a finished ROM image. The game needs a 32K ROM, which means a Rev B board, or a Rev A board
that was modified for it. The emulator takes the image as an argument:

```
emulator.exe riposte.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| Left, right | Arrow keys | A, D | Step forward and back |
| Down | Down arrow | S | Low line: attack or parry low |
| A | Space | F | Arm out. If A is still held a moment later, a lunge follows |
| B | Enter | G | Parry |
| Start | P | R | Pause |
| Select | Backspace | T | Leave the match while it is paused |

**Attack.** A puts the arm out, and the point is dangerous from then on. Holding A goes on with a lunge, which
reaches much further. Letting go in time takes the arm back: that is a feint, or a thrust if the other one is
close. Down changes the line until the lunge has begun.

**Parry.** B deflects the blade for a quarter of a second, but only in the right line: high against high, low
with down. Who parries can press A at once for a riposte, which is faster than any other attack. The
attacker can still parry it.

**Every move has an answer.** A parry stops a lunge, a feint draws out the parry, and an attack beats the
feint. A lunge that falls short takes long to recover from, so a step back and a lunge of your own hits it. Holding
forward gets up to the front instead, which gains ground but takes a little longer still.

**Who gets the point.** A hit counts where the tip meets the body on the screen. Then the picture stops, the
blade bends, a star marks the place, a lamp lights up, and the reason is shown. If both hit at nearly the same
time, the one who has clearly attacked first gets the point, and otherwise nobody does. Stepping off the
end of the piste also costs a point. A match goes to 5 points, or to whoever leads after two minutes. With a tie,
the next hit decides.

The menu has a tournament against all opponents with three tries, single matches against any of them, a match
against player 2, and matches to 3, 5 or 7 points. The last point of a match is shown again in slow motion,
or every point, or none. After a while, the title shows two of the opponents.

| Opponent | |
| --- | --- |
| Pip | Is slow, and never feints |
| Dora | Parries well |
| Otto | Always runs away, and comes back when you miss |
| Bruno | Never stops attacking |
| Mira | Loves to feint |
| Colette | Puts the arm out while you come closer |
| Vasco | Waits, parries and ripostes |
| Regina | The champion: a bit of everything, and quick |

They see the distance at once, but what you do only 8 to 14 steps (0.16 to 0.28 seconds) later, as a human
would. That is why feints work on them. The better ones also learn which line you prefer. Who only makes short
thrusts, one after the other, soon meets a lunge from further away.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`. The
script compresses the program into the lower half of the ROM, and `loader.asm` unpacks it into the RAM.
Fencers, backdrops, songs and texts are in the upper half, and are read from there. The compressor, the loader,
the sound engine and the model of the computer are in the [library](../library/). About 8800 bytes of the lower
half, 1100 bytes of the upper half, and 2200 bytes of the RAM for the program are free.

| File | Contents |
| --- | --- |
| `riposte.asm` | Memory map, interrupt handler, start |
| `vars.asm` | Variables |
| `duel.asm` | The rules: steps, attacks, parries and hits |
| `ai.asm` | Opponents |
| `match.asm` | Points, pause, replay, camera and court |
| `menus.asm`, `text.asm` | Title, tournament, ending, and text |
| `draw.asm`, `blade.asm` | Draw the fencers and their blades |
| `sound.asm`, `music.txt` | Sound effects, and the songs as text |
| `poses.asm`, `words.asm` | Pictures for every step of a move; opponents and texts |
| `tools/figure.py`, `tools/scenery.py` | Draw the fencers from their joints, and the backdrops |
| `tools/gfx.py` | Writes `data.asm` from all of these and the system font |
| `upper.asm` | The upper half of the ROM |
| `loader.asm` | Unpacks the game after a reset |

## How it works

A fencer is made of legs, body and head, which are drawn separately and can be combined. Each is stored as the
left and right ends of its lines, as changes from one row to the next, so a figure can begin at any column, look
to either side and have any pattern. That is how the opponents get their clothes.

The picture is composed in a copy of the VRAM in RAM, and the vertical blank interrupt writes the changes. Only
one fencer is drawn in each frame, first the one who has just begun something. A button changes the picture
in the next frame. The blades are lines in front of everything, with a dark border where they cross the
other fencer, and remember what they cover.

The changes must be written before the picture begins, about 28800 cycles after the interrupt. The latest list of
changes in the tests ends after about 24700. A fencer who jumps to another place, as at the start of a replay, is
first removed and comes back in the next frame, because both places together would take too long.

The game runs at 50 frames per second. In close combat, a frame takes about 18 ms of 20, and now and then up to
24 ms. Then one picture is shown twice, and the duel makes up for the lost step later. With random buttons this
happens in 1 or 2 of 100 frames. Two opponents of the computer in the demo are close together more often: there it is
7 of 100 on average, and up to 15 in some bouts.

## Testing

`tools/test.py` runs the game in the headless model of the computer, which needs Clang and NumPy. It draws the
fencers again from the original data and compares them with the picture, checks that every hit ends at the body,
and reports slow frames and stray memory accesses.

```
python tools/test.py rules            # Attacks, parries and hits in prepared situations, and the delay of the buttons
python tools/test.py random 1 2 3     # Random buttons for both players, or against the computer
python tools/test.py lists 100 400    # 400 games from number 100, without comparing pictures, for the time of the VRAM writes
python tools/test.py tournament       # All eight bouts to the ending, three defeats, and the demo
python tools/test.py balance          # Simple strategies against the opponents, and all of them against each other
python tools/test.py rules rom        # Use the finished ROM image, also for the other ones
```

`python tools/bouts.py` checks the balance of the rules with more strategies. `python tools/build.py quick` skips
the compression, which is enough for everything without `rom`.
