# Galley

![Gameplay](galley.png)

A cooking game for the Retro-Z80. Two cooks in the kitchen of a small ship serve what the crew orders, while the
floor tilts and everything slides. It can be played alone or by two players, who have to work together.

## Playing

`galley.bin` is a finished 32K ROM image for the EEPROM. It needs a board with a 32K ROM: Rev B, or a Rev A
board that was modified for it. The emulator takes the image as an argument:

```
emulator.exe galley.bin
```

| Controller | Emulator | Player 2 | |
| --- | --- | --- | --- |
| D-pad | Arrow keys | W, A, S, D | Walk |
| A | Space | F | Take, put down, hand over. On the floor, hold it to throw |
| B | Enter | G | Alone: change the cook. With two players: shout |
| Start | P | R | Pause |
| Select | Backspace | T | Leave the kitchen while it is paused. Alone, it also changes the cook |

The corners of a square show what is in front of a cook. A takes what is there, or puts down what the cook holds.
If the other cook stands there, A hands it over, or takes it from them.

**Work** needs no button: a cook who stands at a board, a sink or the bellows with free hands does what there is
to do. Pans, pots and ovens go on alone. Something that is cooked has a pattern, and something burnt is black and
smokes. A warning sign blinks before things burn, and then only the bin is left for them.

**Throwing:** with something in their hands and the floor in front of them, a cook puts it down after a short press of
A. As long as A is held, a mark shows where it would land, and letting go throws it there: over 4 cells, or on to the next
place that takes it. It flies over counters and over the open hatches in the floor. The other cook catches it
with free hands. Plates look for a counter, because they break on the floor.

**The waves** come from the tape at the top, which shows the next 13 seconds. An arrow is half a second in which the
ship leans that way. One second before, it creaks. While it leans, things slide on the floor and on smooth counters.
Counters with a rim hold them. Boards, pans, pots, the bin and even the serving hatch take
what slides into them, if it fits, so the waves can do a part of the work. What falls into an open hatch in the floor is
lost. Cooks do not slide, but they are slower uphill and faster downhill.

**Orders** hang at the top with a bar for the time that is left. A dish brings 20 to 70 points, and up to 12 more if it
is served soon. An order that nobody serves in time costs 10 points. The hatch with the bell only takes what
was ordered.

**With two players**, each of them controls one cook. **Alone**, you control the cook with the arrow, and B changes to the
other one. The cook you leave goes on with their work until it is done, so cut, saw or pump with one of them while
the other one walks.

There are 12 kitchens, with up to three stars in each of them. One star opens the next kitchen:

| Kitchen | |
| --- | --- |
| Harbour | Calm water. Cut fish and carrots, and put them on plates |
| First Swell | Things slide, and plates fall down |
| The Long Counter | Two rooms. Hand things over the counter between them |
| Hot Pans | Fried fish, which must not burn |
| The Slide | Only the waves bring things to the other room |
| Open Cargo | An open hatch between the cooks. Throw things across |
| Soup of the Day | Two things in a pot make a soup |
| The Great Tuna | Two cooks saw a tuna, one on each side |
| Bellows | An oven only bakes while somebody works the bellows |
| Head Sea | The ship also leans up and down |
| Washing Up | Only four plates, which come back dirty |
| The Storm | All hands |

The best scores and the stars stay after a reset, until the console is switched off. They are kept separately for one and for
two players, who also need different scores for the stars.

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the program into the lower half of the ROM, and `loader.asm` unpacks it into
the RAM. Graphics, kitchens, pictures, texts and songs are in the upper half, and are read from there.
The compressor, the loader and the sound engine are in the [library](../library/). About 8500 bytes of
the lower half, 4000 bytes of the upper half, and 1700 bytes of the RAM for the program are free.

| File | Contents |
| --- | --- |
| `galley.asm` | Memory map, interrupt handler, drawing |
| `kitchen.asm` | The cells of a kitchen, dishes, cooking, orders and the clock |
| `cooks.asm` | Walking, working, hands and throwing |
| `waves.asm` | The tape, and everything that slides or flies |
| `picture.asm` | Draws the kitchen, the cooks, the orders and the tape |
| `menus.asm` | Title, help, chart, cards, main loop, result, ending and records |
| `sound.asm` | Sound effects |
| `kitchens.txt` | The kitchens as text, with their waves, orders and goals |
| `gfx.txt`, `music.txt` | Sprites and songs as text |
| `tools/pictures.py` | Draws the pictures of the title and the ending |
| `data.asm` | Generated from all of these and the system font |
| `upper.asm` | The upper half of the ROM: `data.asm` and the texts |
| `loader.asm` | Unpacks the game after a reset |

## How it works

A kitchen has 15 x 12 cells. There is a page of memory for each thing that is known about the cells: what kind it is, what
lies there, how far the work is. The number of a cell is the low byte of the address in all of them. Something that
slides moves from one cell to the next one, and keeps its new place free from the start, so two things never end up
in one cell. Up to 4 things slide at the same time, and the others wait for their turn.

The waves of a kitchen are always the same. They are a row of letters in `kitchens.txt`, one for each half second,
which starts again at the end.

`tools/bot.py` is a player that plans one errand for each cook at a time and only uses the buttons, with one or with both
controllers. `tools/goals.py` lets it play every kitchen, and sets the scores for the stars to 35, 60 and 85 percent of
what it reaches on average.

The picture is composed in a copy of the VRAM in RAM. A second copy has only the kitchen, and is used
to remove everything that moves. Changes are marked with one bit for 4 bytes, and the vertical blank interrupt
writes them to the VRAM. When there are too many for one frame, the rest follows in the next one.

The game runs at 50 frames per second. In the games of the bot, no frame takes too long. When random buttons litter the whole
floor during a wave, up to 4 of 100 frames do, and then one picture is shown twice.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It also compares the VRAM with what should be there, and reports slow
frames, cooks inside of walls, plates that got lost, and stray memory accesses. Four games run at
the same time.

```
python tools/test.py rules            # Hands, dishes, cooking, orders, waves and throwing, in prepared situations
python tools/test.py menus            # All menus, results, records and endings
python tools/test.py random 3         # Random buttons in every kitchen, with one and with two players
python tools/test.py bot 1            # The bot plays every kitchen to the end
python tools/test.py rules rom        # Use the finished ROM image, also for the other ones
python tools/goals.py 3 write         # Set the scores for the stars again
```

`tools/profile.py` shows how much time every subroutine takes. `python tools/build.py quick` skips the
compression, which is enough for everything without `rom`.
