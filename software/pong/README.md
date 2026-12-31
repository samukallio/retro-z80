# Pong

![Gameplay](pong.gif)

Pong for the Retro-Z80, for one or two players, with spin, smashes, items, five courts and a tournament.
It is a new program, independent of the first Pong in the [archive](../archive/).

## Playing

`pong.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

```
emulator.exe pong.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| Up, down | Arrow keys | W, S | Move |
| A or B | Space, Enter | F, G | Swing |
| Start | P | R | Pause. B then leaves the game |

In the menu, up and down select a line, left and right change its option, and A or Start begins. After
20 seconds without a button, the computer shows how to play.

* **Tournament**: eight opponents, each on their own court. You have three tries in total.
* **VS computer**: nine levels.
* **VS player 2**: with the second controller.
* **Solo**: keep the ball in play against a wall, which comes closer after every 8 hits of a rally. You
  have three lives. The record survives a reset, but not turning off the power.

### Hitting the ball

* The **angle** depends on where the ball hits the paddle.
* A **moving paddle** takes the ball with it, and makes it spin, so that it flies in a curve.
* **Swing** right before the ball arrives for a smash, which is one and a half times as fast. If you are too
  early, you have to wait for a moment before the next one.
* The ball gets faster with every hit, and the music follows: a rally starts with only the bass, and
  the chords, the melody and more speed come later.

### Items

They belong to the last player who hit the ball.

| Item | |
| --- | --- |
| Arrows to the outside | Your paddle becomes longer for 12 seconds |
| Arrows to the inside | The other paddle becomes shorter for 12 seconds (in a solo game, yours becomes longer) |
| Three balls | Two more balls. Each one that gets past a paddle is a point |
| Shield | Stops one ball behind your paddle |
| Lightning | Your next hit is a smash |

### Courts

| Court | |
| --- | --- |
| Open | Nothing in the way |
| Bricks | Two walls of bricks, which are built again for every point |
| Pillars | Four solid blocks |
| Vortex | Pulls the ball towards the middle |
| Gates | Two more paddles that move up and down |

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The game is larger than the ROM, so the build script compresses it, and `loader.asm` unpacks it into
the RAM. The compressor, the loader and the sound engine are in the [library](../library/). Only a few
bytes of the ROM are free.

| File | Contents |
| --- | --- |
| `pong.asm` | Memory map, interrupt handler, drawing |
| `game.asm` | Ball, paddles, items, courts |
| `cpu.asm` | Computer player |
| `menus.asm` | Title, tournament, main loop, records |
| `sound.asm` | Sound effects, and how the music follows the rally |
| `gfx.txt`, `music.txt` | Sprites and songs as text |
| `tools/gfx.py` | Draws the logo, the cup and the vortex, and writes `data.asm` |
| `loader.asm` | Unpacks the game after a reset |

## How it works

There are two copies of the picture in RAM: one with everything, and one without the things that move.
To remove a sprite, its area is copied from the second one. This allows sprites with a black outline on
any background. The areas that have changed are collected in a list, which the vertical blank interrupt
writes to the VRAM. Of a paddle that moves, these are only the two ends. All VRAM accesses happen during
the vertical blank. The picture shakes by changing the address where it starts.

The game runs at 50 frames per second. It normally waits for the vertical blank before it reads the
controllers, so that there is no delay. After a frame that was too slow, which can happen with three
balls, it works ahead for two seconds instead, and hardly any more frames are lost.

The ball moves in two steps per frame, so that it cannot jump over anything. The computer lets a copy of
the ball fly ahead with the same code, including spin and the vortex, 9 frames of the flight at a time. It then
presses the same buttons as a human. Weaker levels have a slower paddle, react later and aim worse.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames and stray memory accesses.

```
python tools/test.py rules            # Hits, items, obstacles and so on, in prepared situations
python tools/test.py play 1           # A bot plays against all levels, up to 7 points (0 = 5, 2 = 11)
python tools/test.py tour 3           # The bot plays a tournament, with this seed
python tools/test.py rules rom        # Use the finished ROM image
```

`tools/profile.py` shows how much time every subroutine takes. While working on the game,
`python tools/build.py quick` skips the compression, which is enough for all of them.
