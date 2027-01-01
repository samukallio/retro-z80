# Hull Down

![Gameplay](hulldown.png)

A tank duel in wireframe 3D for the Retro-Z80. The hills decide it: stop just behind a ridge,
where only your turret can be seen, fire, and go back to reload.

## Playing

`hulldown.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe hulldown.bin
```

After a reset, it takes 6 seconds to unpack. A line shows the progress.

| Controller | Emulator | |
| --- | --- | --- |
| Up, down | Arrow keys | Drive, brake, drive back |
| Left, right | Arrow keys | Turn |
| A | Space | Fire |
| B | Enter | Aim: twice the magnification, and slower turning |
| Start | P | Pause. In the pause, B ends the game |

The gun finds the range itself. Turn until the frame appears around the sight, which means that it points
at a tank. A shell takes time to arrive, so aim ahead of tanks that move.

COVER tells what the enemies can see of you: HIDDEN, HULL DOWN (only the turret) or VISIBLE. A hit on
the turret does half the damage, and a tank that you destroy while you are hull down counts twice.
You see the same of them, so only part of a tank behind a ridge can be hit.

An enemy that aims at you is announced by GUN AHEAD, RIGHT, BEHIND or LEFT, and by beeps that get faster
until it fires. They are high for a gun ahead and low for one behind, rise for the right and fall for
the left. The radar shows enemies and hills around you, with ahead at the top and your field of view as
two dotted lines.

| Enemy | From wave | Hits on the hull | Points | |
| --- | --- | --- | --- | --- |
| Tank | 1 | 2 | 200 | Goes from hill to hill, comes out to fire, and goes back |
| Scout | 2 | 1 | 100 | Fast, and drives around you |
| Hunter | 4 | 1 | 300 | Uses cover, and shoots precisely. While it stands still, the radar only shows it when it aims. Its hits do twice the damage |
| Heavy | 6 | 3 | 400 | Slow, and comes at you. Its hits do twice the damage |

Each wave has one more enemy, up to 6, and at most 2 of them are there at once, or 3 from wave 6 on. They
aim faster in every wave, and from wave 4 on they aim ahead of you. After a wave, you get 100 points for
every part of the armour that is left, and 3 parts back. The best score survives a reset, but not
switching off.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
It uses `rom.py` from the [library](../library/), but its own compressor. Only 17 bytes of the ROM are
free, and 1.7K of the RAM for the program. The order of the source files matters for that.

| File | Contents |
| --- | --- |
| `hulldown.asm` | Memory map, interrupt handler, the two pictures |
| `engine.asm` | Arithmetic, projection, clipping, lines |
| `scene.asm` | Ground, hills, mountains, shells and explosions |
| `tank.asm` | Drawing tanks, and the gun of the player |
| `game.asm` | Driving, enemies, shots and hits |
| `hud.asm` | Instruments, radar, messages |
| `menus.asm` | Title, waves, end of a game |
| `sound.asm` | Sound effects, engine, warning, music |
| `gfx.txt`, `music.txt` | Tiles and songs as text |
| `data.asm` | Generated from the two files above and the system font |
| `loader.asm` | Unpacks the game after a reset, without reading the RAM below $4000 |

## How the picture is made

The window has 256 x 128 pixels. A new picture takes 2 or 3 frames, about 18 per second. In heavy fights
it can take 4, and now and then 5 or 6. The game itself always runs at 50 steps per second, and makes up
for slow pictures, so that the speed of everything stays the same.

**Points.** Everything is turned around the camera with 16-bit numbers. The units differ between the
axes, so that a point is visible if |X| and |Y| are not larger than Z. Then the position on the screen
is a single division, X / Z, with 7 bits. Products come from a table of squares.

**Clipping.** Lines are cut at a near plane, for hills also at a far one, and at the sides of the window before the division, so that
nothing can overflow. From 2 m away, lines are within 3 pixels of the exact ones in the tests. Closer
than that, it is up to 5.

**Hidden lines.** The ground is drawn from near to far. For every column, a table holds the highest row that
has been drawn so far, and lines are only drawn above it. So a ridge hides whatever is behind it, without
filling any areas. It works because everything stands on the ground. Within a hill, the order depends on where
you are: if you look along one of its sides, the face in front of you is drawn before the side.

**Hills.** They have four sides and a flat ridge, and their edges are parallel to the axes. That makes the
height of the ground at any point, and the question who can see whom, cheap to calculate.

**View distance.** The lines of hills end at 83 m, which is another plane for clipping. So the foot of a hill
appears first, and its lines grow towards the ridge while you drive closer. The table for hidden lines does not
know the parts that are missing, so for tanks beyond that distance, the game also calculates whether a hill is in
the way. This is exact enough up to 106 m. Farther away, a tank can now and then be visible through the low end of
a hill.

**No flicker.** There are two pictures in RAM. While one is drawn, the other is shown. Each has a list of the
bytes that have been drawn. The vertical blank interrupt erases the old bytes in the VRAM and writes the new
ones, and never touches the rest. If that is too much for one vertical blank, it
draws the new lines in the first one, and erases the old ones in the next. Both are visible for one frame
then, but there is never a part missing.

**Size.** The game is almost 12K. The compressor, `tools/squeeze.py`, combines repeated strings with
an adaptive arithmetic code (rANS). This saves about 300 bytes compared with the one in the library, but it
is slow to unpack.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. In every frame, it also compares the VRAM with the picture that should be
there, and counts stray memory accesses.

```
python tools/test.py                  # Everything, in less than a minute
python tools/test.py math             # Projection and clipping, compared with exact results
python tools/test.py hills            # No missing lines in hills and mountains, from random places
python tools/test.py cover            # Tanks behind hills are not visible, also where the lines of a hill end
python tools/test.py rules            # Driving, cover, shots and enemies, in prepared situations
python tools/test.py random 6         # 6 games of 3 minutes with random buttons
python tools/test.py bot 6            # 6 games of a simple player, and the picture rate
python tools/test.py rules rom        # Use the finished ROM image. "math" always uses the unpacked game
```

`python tools/build.py quick` skips the compression, which is enough for the tests without `rom`.
