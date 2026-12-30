# Plumb Bob

![Gameplay](plumb.gif)

A falling shooter for the Retro-Z80. Bob is a miner made of lead, and the only way is down. Every
stage is generated at random. After each one, you choose one of three upgrades. The shaft has four
areas with three stages each, and something lives at the bottom.

It is inspired by *Downwell* by Moppin. The code, graphics and music are original, except for the
font, which is the system font.

## Playing

`plumb.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe plumb.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Left, right | Arrow keys | Move |
| Down | Down | Drop through a thin platform |
| A | Space | Jump. In the air: shoot downwards, which also slows the fall |
| B | Enter | Spend the combo on a blast that clears the screen |
| Start | P | Pause |

* **Ammunition** is limited. Landing or stomping on something reloads.
* **Stomp** on enemies from above, or shoot them. Spiky urchins can only be shot, and beetles can only
  be stomped.
* **Combos** count kills without touching the ground. Landing with a combo of 5 or more pays out
  gems. From 4 on (`!` in the status line), the B button spends the combo on a blast instead.
* **Gems**: every 100 repair a heart. Bricks with a diamond contain more of them.
* **Crates** contain a different weapon, and sometimes a heart.
* Do not stand still for too long.

Every area has its own layouts and its own hazard:

| Stages | Area | Hazard |
| --- | --- | --- |
| 1-1 to 1-3 | The Diggings | Powder kegs blow up when they are shot, along with everything around them |
| 2-1 to 2-3 | Bat Caverns | Stalactites fall when somebody passes below them |
| 3-1 to 3-3 | The Old Works | Saws run along the floors, and take several shots to destroy |
| 4-1 to 4-3 | The Underside | Some of the platforms have spikes |

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`. The game is
larger than the ROM, so the build script compresses it, and `loader.asm` unpacks it into the RAM. The
loader, the sound engine and most of the build script are in the [library](../library/).

| File | Contents |
| --- | --- |
| `plumb.asm` | Memory map, interrupt handler, renderer, status line |
| `world.asm` | Level generator, map, drawing of the terrain |
| `actors.asm` | Player, weapons, enemies, boss, gems |
| `menus.asm` | Title, main loop, upgrades, end screens |
| `sound.asm` | Sound effects |
| `gfx.txt`, `music.txt` | Sprites, tiles, level templates and songs as text |
| `gfx.asm` | Generated from the two files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

The picture is composed in an 8K copy of the VRAM in RAM. Both are used as a ring of 256 pixel rows:
row Y of the world is always stored in row Y mod 256. Scrolling therefore only changes the address
where the picture starts, and only the rows that come into view have to be drawn.

Sprites are drawn with XOR, so drawing one again removes it, and nothing has to be restored behind
it. Each frame, the areas that changed are collected into a list of addresses and data, which the
vertical blank interrupt writes to the VRAM using the stack pointer. This takes 70 cycles for 4 bytes,
enough for 384 groups per frame. All VRAM accesses happen during the vertical blank.

## Testing

`../library/tools/machine.cpp` is a small model of the computer without a window, which runs at about 40 times
the normal speed. `tools/bot.py` uses it to play the game, with an adjustable reaction delay, and
reports how far it gets, what hurts it, and any slow frames or stray VRAM accesses. It also compares
the picture in the VRAM with what should be there after every frame. It needs Clang and NumPy.

```
python tools/bot.py 36 9      # 36 games with a delay of 9 frames
```

`tools/watch.py` shows the bot playing in a window, without sound. The up and down keys change the
speed, space pauses, and escape quits. It also needs Pillow.

```
python tools/watch.py 5       # Reaction delay of 5 frames
```

`tools/levels.py` checks that there is a way out of every place in every level template. Run it after
changing the layouts in `gfx.txt`.
