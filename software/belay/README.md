# Belay

![Gameplay](belay.png)

A climbing game for the Retro-Z80. Two climbers share one rope: while one of them holds on to the wall,
the other one climbs, swings or falls, and then they change. It can be played alone or by two players.

## Playing

`belay.bin` is a finished 32K ROM image for the EEPROM. It needs a board with a 32K ROM: Rev B, or a Rev A
board that was modified for it. The emulator takes the image as an argument:

```
emulator.exe belay.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| Left, right | Arrow keys | A, D | Walk, swing on the rope, or move along a hold |
| Up, down | Arrow keys | W, S | Climb a crack, or the rope |
| A | Space | F | Jump. Longer is higher. Down + A drops through a ledge |
| B | Enter | G | Hold on |
| Start | P | R | Pause |
| Select | Backspace | T | Leave the game while it is paused |

Ledges can be climbed through from below. In the air, B grabs a ledge, a hold or a crack. Holding on to
the wall takes strength, which the bars in the status line show, and standing brings it back. A climber
on a ledge has to hold on as well if the other one hangs on the rope, or both of them fall.

A fall is no problem as long as somebody holds on: the rope catches it. To get up again, climb the rope
with up, or swing with left and right and grab something. From right below the other climber, a jump
takes you past them.

**With two players**, each of them controls one climber, and B has to be held down to hold on.

**Alone**, you control the climber with the arrow. The other one holds on without your help. B
grabs the wall, and B again changes to the other climber, which is only possible while the first one
stands or holds on.

**Practice** in the menu is a short climb with five lessons: jumping, holding on, cracks, swinging, and
ground that gives way or throws you up. The instructions are on the wall, and a fall costs nothing.

The mountain has five parts with a camp after each of the first four, and the summit at the end:

| Part | |
| --- | --- |
| Foothills | Ledges, holds and cracks. Branches throw up who lands on them, except while holding on |
| Loose rock | Ledges and holds that break after a while, branches, and falling rocks. A blinking mark shows where |
| Windy ridge | Gusts push everybody who is in the air. An arrow in the status line shows them. Rising air carries climbers up |
| Glacier | Ice: climbers slip on it, and it takes more strength. Some rising air, too |
| Storm peak | All of it |

There are three ropes, which is the number of attempts. After a fall, the climb goes on from the last
camp, and every camp brings one rope back. The game remembers the greatest height, or the shortest time
to the summit, until it is switched off.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the program into the lower half of the ROM, and `loader.asm` unpacks it into
the RAM. Graphics, pieces, pictures, texts and songs are in the upper half, and are read from there.
The compressor, the loader and the sound engine are in the [library](../library/). About 9700 bytes of
the lower half, 4900 bytes of the upper half, and 2500 bytes of the RAM for the program are free.

| File | Contents |
| --- | --- |
| `belay.asm` | Memory map, interrupt handler, drawing |
| `climb.asm` | Climbers and rope |
| `mountain.asm` | Puts the mountain together and draws it, loose ledges, wind, rocks, camera |
| `picture.asm` | Climbers, rope, rocks, snow and the status line |
| `menus.asm` | Title, main loop, practice, fall and end |
| `sound.asm` | Sound effects |
| `mountain.txt` | The pieces of the mountain as text |
| `gfx.txt`, `music.txt` | Sprites and songs as text |
| `tools/relief.py`, `tools/pictures.py` | Draw the rock of every part, and the pictures of the title and the summit |
| `data.asm` | Generated from all of these and the system font |
| `upper.asm` | The upper half of the ROM: `data.asm` and the texts |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The mountain is new in every game. Each part consists of four pieces, which are picked at random from
eight, and then a camp. All of them begin above a ledge at one side of the picture and end with
one, so that they fit together, and they can be mirrored. `tools/solve.py` shows that each piece can be
climbed, in both directions: it searches for the buttons with the code of the game itself. The lessons
are pieces as well, with texts.

The rope only limits how fast the climbers can move away from each other: in one frame, they can use up
a quarter of the length that is left. It gets tight softly this way, and never stretches or shakes. What
it takes away from the speed of a climber goes to the other one, if that one is in the air too. Close to
the bottom of the picture the rope gets shorter, so that whoever hangs on it stays visible. The camera
only moves up, and follows the higher one.

The picture is composed in a copy of the VRAM in RAM. A second copy has only the mountain, and is used
to remove everything that moves. Both of them, and the VRAM, are rings of 256 rows: to scroll, only the
address where the picture starts changes, and the new rows are drawn behind the status line. Changes are
marked with one bit for 4 bytes, and the vertical blank interrupt writes them to the VRAM.

The game runs at 50 frames per second. When the picture scrolls while everything else moves as well, a
frame can take a little too long. In whole climbs, this happens in 1 to 3 of 1000 frames, and then one
picture is shown twice.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames, climbers inside of walls, a rope that is too long and stray memory accesses. Two games run at
the same time.

```
python tools/test.py rules            # Climbing, rope, weather and camps, in prepared situations
python tools/test.py random 6         # 6 games of 3 minutes with random buttons
python tools/test.py practice         # The solver does the practice climb
python tools/test.py climb 2          # The solver climbs 2 whole mountains in the running game
python tools/test.py rules rom        # Use the finished ROM image, also for the other ones
python tools/solve.py                 # Is there a way up through every piece of the mountain?
```

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for everything without `rom`.
