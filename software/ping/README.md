# Ping

![Gameplay](ping.gif)

Submarines in the dark for the Retro-Z80, for one or two players. The screen is black. A ping is a ring
that grows, and lights up what it touches for a few seconds: rocks, mines, and other submarines. But
everyone can see and hear where it came from.

## Playing

`ping.bin` is a finished ROM image of 32K. It needs a board with a 32K ROM: Rev B, or a Rev A board that
was modified for it. The emulator takes it as an argument:

```
emulator.exe ping.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| All directions | Arrow keys | W, A, S, D | Steer |
| A | Space | F | Ping |
| B | Enter | G | Torpedo, in the direction that is held, or straight ahead |
| Select | Backspace | T | In a hunt: where am I? |
| Start | P | R | Pause. B then leaves the game |

On the title page, up and down select a line. Left and right change the sector where a solo game starts,
how many rounds win a hunt, or who steers the second submarine. Every sector that was reached can be
chosen, until the power is turned off.

"Listen" plays the sounds of all things, from near and from far away.

The engine is silent at first. After holding a direction for a second, the submarine gets twice as fast,
but it leaves bubbles, and can be heard. A bump into a rock makes a small ring. Torpedoes can be seen on
their way, and an explosion is a large ring. It is also noise, so a torpedo works as a decoy.

### Solo

There are 16 sectors. Collect all crates in a cave, then the hatch opens, and pings so that you can find
it. Your own submarine can always be seen.

* **Crates** have a torpedo and air for 15 seconds.
* **Mines** explode when you get too near. Some of them drift up and down. An explosion sets off others.
* **Hunters** go to the last noise that they have heard, and ping when they are there. If that ping finds
  you, they fire a torpedo. They only hear a noise if its ring comes as far as they are.
* **Buoys** ping on their own. They light up their surroundings, but if they find you, they call all
  hunters.
* **Serpents** live in the last four sectors. They go to noises as well, growl when they hear one, and
  bite. Nothing else can be heard of them. Every torpedo costs a serpent the last part of its body, which
  is worth 100 points, and its head 500.

The hull can take three hits, and one of them is repaired after every sector. The first ring of a sector
is free: the hunters do not hear it. A crate is worth 100 points, a hunter 250, and a sector 200 and 5 for
every second of air that is left. The best score survives a reset, but not turning off the power.

### Hunt

Two submarines look for each other on the same screen, and neither of them can be seen. One hit wins the
round. If both are hit, nobody gets a point.

Both can see for a moment where they start. After that, Select shows where you are, without telling the
other player: the arena is the same on all four sides, and there is a mark in all four places where you
could be. Only you know which one is right, if you have paid attention.

A buoy in the middle pings every 12 seconds, so waiting in a corner does not help forever. The status
line counts down to it, and shows whose torpedo is ready. There is a mine in every quarter.

The second submarine belongs to another player, or to the computer in one of three strengths. The
computer does not cheat: it only knows what can be seen and heard. The stronger ones react faster, listen
for your engine, and remember longer where you were. The strongest one gets out of the way of torpedoes.

### Listening

* The echo of a ping comes back when the ring touches something: later and lower when it is further
  away. Rocks crackle, and everything else has a sound of its own.
* The slow beat is the engine of the nearest hunter, or of the other player. It gets faster and higher
  when they come nearer.
* Two tones in turn mean that a hunter or a buoy has found you.

There is only music in the menus and after a game.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the program, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the font are in the [library](../library/). Texts, graphics, songs and other data are not
packed, and stay in the upper 16K of the ROM. About 8.8K of the lower half and 12.9K of the upper half are
free, and about 1600 bytes of the RAM for the program.

| File | Contents |
| --- | --- |
| `ping.asm` | Memory map, interrupt handler, text, light, rings, sprites |
| `terrain.asm` | Caves, and the way to a noise |
| `game.asm` | Submarines, mines, hunters, torpedoes, echoes, status line |
| `rival.asm` | The computer as the second player |
| `menus.asm` | Title, help, sounds, solo game, hunt, results |
| `sound.asm` | Echoes, engines |
| `sound3.asm` | The sound engine of the library, without what the game does not need |
| `gfx.txt`, `levels.txt`, `music.txt` | Graphics, caves and songs as text |
| `upper.asm` | The upper half of the ROM, with the next three files |
| `texts.asm`, `effects.asm` | All texts, and the sound effects |
| `data.asm`, `tables.asm` | Generated from the three text files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

A ring has 128 rays, or 64 if it is a small one. Every ray moves by 2 pixels per frame, and draws a dot.
When it meets a rock, it ends there, and the 8 x 8 pixels around that place light up. So rocks cast
shadows. The rays are mirrored in all four directions, so there are only 32 angles to calculate. Half of
the rays draw their dots in even frames and the other half in odd ones, and a dot stays for two frames.

The RAM has a picture of all rocks that is never shown as a whole. It only contains their outlines, 2
pixels wide, which is enough to stop everything that moves, because nothing moves by more than that at
once. Every cell of 8 x 8 pixels has a brightness. With only one bit per pixel, a dark outline has fewer
dots: every level has a pattern, which is a part of the next brighter one.

Everything on the screen is combined with XOR: outlines, dots, sprites and text. Nothing has to be
restored, and the order does not matter. The addresses of the bytes that have changed are collected in a
list, and the vertical blank interrupt copies them to the VRAM.

The caves are not in the ROM, only a number for each, from which a random generator makes it. Tiles
of rock are smoothed once, and then turned into heights with some noise, so that the coast has no
corners. `tools/caves.py` does the same, and the build script checks with it that all crates and the
hatch can be reached without passing a mine. The name on the title page is such a cave as well, with the
letters as rocks.

A noise spreads through the cave, tile by tile, and a few of them in every frame. Every tile gets its
distance, and hunters always go to a neighbour that is nearer.

A serpent consists of four objects. Whenever its head goes on to another tile, every other part goes to the
tile of the one before it. As all of them are equally fast, they stay in a row.

The computer finds its way with the same distances, from a place where it has noticed the player, or from
any other one. It presses the same buttons as a player, and fires when that place is in one of the eight
directions without a rock in between.

The game runs at 50 frames per second. Rings take most of the time. Every frame has a budget, and when it
is used up, some of the rings wait for the next one, so they grow slower when there are many.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames, submarines inside of rocks and stray memory accesses.

```
python tools/test.py rules            # Prepared situations: pings, torpedoes, hunters, rounds and so on
python tools/test.py caves            # A player who knows the caves finishes all sectors
python tools/test.py solo 2           # Random buttons in every sector, twice
python tools/test.py hunt 4           # Random buttons of both players in 4 matches
python tools/test.py computer 2       # Random buttons against the computer, twice with every strength
python tools/test.py rules rom        # Use the finished ROM image
```

`tools/player.py` lets a simple player, who only uses what is on the screen, play against the computer, to
compare its strengths. `tools/profile.py` shows how much time every subroutine takes.
`python tools/build.py quick` skips the compression, which is enough for all of them.
