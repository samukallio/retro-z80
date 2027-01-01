# Shrike

![Gameplay](shrike.gif)

A vertically scrolling shooter for the Retro-Z80. Fly nine missions over the coast, the canyon and the
city, shoot everything that moves and most of what does not, and spend the money on a better ship.

It is inspired by *Raptor: Call of the Shadows*. The code, graphics and music are original, except for
the font, which is the system font.

## Playing

`shrike.bin` is a finished ROM image for the EEPROM. It needs a board with a 32K ROM: Rev B, or a Rev A
board modified for it. The emulator takes it as an argument:

```
emulator.exe shrike.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Directions | Arrow keys | Move |
| A | Space | Fire the cannon and the missiles while held. In the hangar: buy |
| B | Enter | Drop a bomb: removes all bullets, and damages everything on the screen |
| Start | P | Pause |

* **Solid shapes** can be shot or collected, except for the small white balls, which are enemy bullets.
  Thin lines and dots are only scenery.
* **Money** comes from everything you destroy, also on the ground. Fuel tanks, turrets, boats and
  buildings all count, and buildings leave something behind.
* **Banknotes** are worth $250, and **plus signs** repair two units of the shield.
* **Bullets** take away one unit of the shield in the first sector, two in the second and three in the
  third. Collisions always cost three. The ship still flies with an empty shield, but the next hit
  destroys it.
* **The hangar** opens before every mission:

| Item | Price | |
| --- | --- | --- |
| Cannon | $3000, $10000, $22000 | Stronger shots. From level 3 on, it also fires to the sides |
| Missiles | $9000, $20000 | Follow the nearest enemy ahead. Level 2 fires them faster |
| Repair | $800 | Two units of the shield |
| More shield | $4000 | Two more units, up to 16 |
| Bomb | $1000 | Up to 5 |

* You have three **ships**. After losing one, you fly the same mission again, with everything that you
  had before it.
* **Every sector has its own enemies.** Over the coast, gliders swoop down and climb away again, and
  balloons are in the way, but always leave something behind. In the canyon, beetles break into two
  darts, and scarabs can only be hurt while they are open to shoot. In the city, drones fly in circles,
  and carriers launch seekers that follow you. Missile silos on the ground fire three shots at a time,
  but not during the fight with a boss.
* Enemies get tougher and shoot more often with every mission, and their bullets get faster.
* The third mission of every sector ends with a **boss**. After the last one, the game starts over
  with faster bullets and tougher enemies, and you keep your ship.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the program, and `loader.asm` unpacks it into the RAM from the lower half of
the ROM. Graphics, terrain, waves and music stay in the upper half, where the game can always read them.
The compressor, the loader and the sound engine are in the [library](../library/).

| File | Contents |
| --- | --- |
| `shrike.asm` | Memory map, interrupt handler, renderer, text |
| `world.asm` | Terrain, and the course of a mission |
| `upper.asm` | Everything in the upper half of the ROM |
| `waves.asm` | Formations, and the waves of every mission |
| `game.asm` | Player, weapons, enemies, bosses, pickups |
| `menus.asm` | Title, main loop, status line, hangar |
| `sound.asm`, `sfx.asm` | Sound effects |
| `gfx.txt`, `levels.txt`, `music.txt` | Sprites, tiles, terrain and songs as text |
| `gfx.asm` | Generated from the three files above |
| `loader.asm` | Unpacks the game after a reset |

## How it works

As in Plumb Bob, the picture is composed in a copy of the VRAM in RAM. Both are a ring of 256 pixel
rows, so scrolling only changes the address where the picture starts. All VRAM accesses happen during
the vertical blank.

The ground consists of tiles of 16 x 16 pixels. It is put together from random pieces, and the game
adds the edges of the land by itself. Sprites have masks with a black outline, so that they stand out
from the ground, and are stored in four shifted versions. A sprite is removed by copying the ground
from the tiles again.

There is not enough time to draw everything in every frame. The ship moves at 50 frames per second, but
all other objects are drawn every other frame, one half of them at a time. Objects that have not moved
are only drawn again if something changed next to them. A frame may also start before the previous one
has been shown, so a single slow one is usually not visible.

The waves of every mission are written down in `waves.asm`, as a list of formations and pauses. They are
the same every time, but the ground is not. At the start of a mission, the game prepares the sprites
of its sector, in place of those of the sector before.

## Testing

`tools/bot.py` plays the game with an adjustable reaction delay, in the headless model of the computer
from the [library](../library/), which needs Clang and NumPy. It reports how every mission went, how long the enemies
live, how much of the shield is lost, and any slow frames or stray VRAM accesses. It also compares the
picture and the sprites with what should be there.

```
python tools/bot.py 8 14              # 8 games with a delay of 14 frames
python tools/bot.py 4 14 7 2          # Start from mission 7, with better equipment (0-3)
python tools/bot.py 2 14 1 0 rom      # Use the finished ROM image
```

It plays two games at a time, or as many as the variable `JOBS` says.

`tools/profile.py` shows how much time every subroutine takes in a mission. While working on the game,
`python tools/build.py quick` skips the compression, which is enough for both of them.
