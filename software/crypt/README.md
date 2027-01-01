# Crypt

![Gameplay](crypt.png)

A dungeon crawler for the Retro-Z80, where every enemy shows what it will do next. Nothing moves until
you do, so each turn is a small puzzle without surprises. A run goes through 12 floors in three regions:
the crypt, the garden and the depths. Each of them has a rule of its own, and a boss at its end. A run
takes about 15 minutes.

## Playing

`crypt.bin` is a finished ROM image. The game needs a 32K ROM, which means a Rev B board, or a Rev A board
that has been modified for it. The emulator takes the image as an argument:

```
emulator.exe crypt.bin
```

| Controller | Emulator | |
| --- | --- | --- |
| Arrows | Arrow keys | Walk, or hit what is there. Hold them to go on, while nobody is awake |
| A | Space | Take the item under you. This does not take a turn |
| A + arrow | Space + arrow | Use the tool that is selected |
| Select | Backspace | Next tool |
| B | Enter | Wait for a turn |
| Start | P | What is on this floor, what you have, and what the signs mean. Select gives up |

Find the key, which opens the stairs. There are two items on every floor, but you can only take one of
them: the other one disappears. Walk over an item to read what it does. Potions give back one heart, and
coins are worth 10 gold.

After the first two bosses comes a merchant. The price is above each thing, and A buys it. Every hero has
a record: all the gold of the best run, also what was spent. The records survive a reset, but not turning
off the power.

### Heroes

Left and right choose one on the title. Start explains the controls and the signs there.

| Hero | Hearts | Starts with |
| --- | --- | --- |
| Knight | 5 | Sword, knives, shield |
| Hunter | 4 | Spear, knives, bombs |
| Thief | 4 | Rapier, hook, leap, purse |
| Wizard | 3 | Sword, frost, swap, gust, pouch |

### Regions

| Floors | Region | |
| --- | --- | --- |
| 1-4 | Crypt | Spikes hurt in every 4th turn. At the end: the queen of the slimes |
| 5-8 | Garden | Grass burns. At the end: the dragon |
| 9-12 | Depths | A portal leads to the other one. At the end: the king |

Explosions, flames and the dragon set fire to grass. It hurts in the next turn, and then goes on to all
the grass beside it, so fire is as fast as you are. Monsters burn as well.

### What the signs mean

| Sign | |
| --- | --- |
| Striped square | Everything on it will lose a heart at the end of this turn, monsters as well |
| Number on a striped square | It will lose that many hearts |
| Triangle at the edge of a square | Someone will enter it from there |
| Grave | Bones will rise here |
| ! | This monster attacks in this turn |
| z | It sleeps until you come close |
| \* | It is frozen |
| Small shield | A priest protects it: it cannot be hurt |
| Bars at the left of a monster | Its health, if it is more than 1 |
| Blinking hearts | What you will lose if you stay where you are |

First you move, then all of the damage happens at the same time, and then the monsters walk. So you can
leave a striped square, lure monsters into the attacks of others, or kill a monster before it attacks. A
monster does not change its plan, but something can be in its way.

### Monsters

| Monster | From floor | Health | |
| --- | --- | --- | --- |
| Rat | 1 | 1 | Walks to you and hits |
| Bat | 1 | 1 | The same, but only diagonally, also over pits |
| Archer | 2 | 1 | Shoots along a line, and then needs a turn |
| Slime | 2 | 1 | Hits all 4 sides in every second turn. Becomes two small ones |
| Toad | 3 | 2 | Leaps over one square, and hits where it lands |
| Boar | 3 | 2 | Runs until something is in the way. Falls into pits |
| Guard | 5 | 2 | Cannot be hurt, except when it hits and in the turn after that |
| Fuse | 5 | 1 | Explodes next to you, or when it is hurt: 2 hearts on 9 squares |
| Imp | 5 | 1 | Sets fire to the square where you are |
| Witch | 6 | 1 | Hits the square where you are and its corners, from everywhere |
| Ogre | 6 | 3 | Hits 3 squares in front of it for 2 hearts |
| Priest | 6 | 2 | Protects everyone next to it, except for other priests |
| Ghost | 7 | 1 | Walks through walls, and can also be hit there |
| Totem | 7 | 2 | Straight and diagonal rays in turn. Cannot be moved |
| Necromancer | 9 | 2 | Raises bones, which walk and hit like rats |
| Golem | 9 | 4 | Hits all 8 squares around it for 2 hearts, in every second turn |
| Queen | 4 | 7 | Lands on you for 2 hearts, hits everything around her, and leaves small slimes |
| Dragon | 8 | 11 | Breathes fire in a wide cone, and hits everything around it |
| King | 12 | 12 | Hits everything around him, a pattern on the whole floor, or in 4 directions. Raises bones |

A boss covers four squares. With less than half of its health, it does not rest any more.

Barrels can be pushed, and explode like a fuse when they are hurt. If there is no room to push one, you
change places with it. Nobody walks into a pit, but everyone who does not
fly can be pushed into one.

### Items

| Weapon | |
| --- | --- |
| Sword | Hits one square |
| Spear | Hits two squares in a line |
| Axe | Hits all 8 squares around you |
| Hammer | Also pushes. Something in the way hurts both |
| Rapier | With one free square in between, you leap forward and hit for 2 |

| Tool | Uses per floor | |
| --- | --- | --- |
| Knives | 3 | Hit the first thing in a line |
| Hook | 3 | Pulls the first thing to you, or you to a wall or a totem |
| Bombs | 2 | Explode in the next turn |
| Swap | 2 | You change places with the first thing in a line |
| Frost | 2 | Everything in a line stops for 3 turns |
| Leap | 3 | Over one square |
| Gust | 3 | Pushes the first thing in a line 3 squares away |
| Crates | 3 | Block the way, also for arrows |
| Flame | 2 | Burns 3 squares in a line, and sets fire to grass |

You can have 3 tools. Another one replaces the one that is selected.

| Charm | |
| --- | --- |
| Heart | One more heart |
| Shield | Waiting stops one heart of damage |
| Boots | The turn is free if you kill something |
| Thorns | Who hurts you is hurt, like everything else around you |
| Feather | You can walk over pits and spikes |
| Fang | Every 4th kill gives back a heart |
| Pouch | Every tool can be used once more per floor |
| Purse | Coins count twice |
| Cloak | Fire cannot hurt you |

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the model of the computer are in the [library](../library/).

The lower half of the ROM contains the packed program, and the upper half the pictures, texts and music,
which are read directly from there. About 8K and 7K of them are free, and 5K of the RAM for the program.

| File | Contents |
| --- | --- |
| `crypt.asm` | Memory map, interrupt handler, drawing |
| `game.asm` | The run, turns of the hero, damage, items |
| `monsters.asm` | What the monsters do, and how it is shown |
| `floor.asm` | Random floors |
| `menus.asm` | Panel, help, title, end of a run, record |
| `sound.asm` | Which song is played |
| `upper.asm` | The upper half of the ROM: `data.asm` and `text.asm` |
| `text.asm` | All texts. Only the characters in it are in the font |
| `gfx.txt`, `music.txt` | Pictures and songs as text |
| `data.asm` | Generated from the three files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

After every turn, each monster decides what it does next, and this is all that it remembers. One routine
writes the damage of all these plans to a map of the floor. It runs once to show the damage, and again
after the hero has moved to do it, so the two cannot be different. The second time, it only leaves out
monsters that are gone, and shots stop at the hero.

Floors are made from rooms, pillars, a cave, or walls that are the same on both sides. What cannot be
reached from the start becomes a wall, and floors that are too small or too short are thrown away. A pit
is only dug where everything else can still be reached without this square. Barrels can stand anywhere, because the hero can change places with them.
All monsters sleep at the start, at least 7 steps away.

A square with fire is marked as fresh at first, so it cannot hurt in the same turn, before it was shown.

The picture is composed in a copy of the VRAM in RAM. Only squares that have changed are drawn again, and
the vertical blank interrupt writes them to the VRAM. A move takes 4 frames. The longest turn in the tests
took 20 frames until the next one could start, with all animations.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It compares the damage, the moves and the picture with a second program in
`tools/model.py`, which shares no code with the game.

```
python tools/test.py all              # Everything below, about half a minute
python tools/test.py rules            # Every monster and item, in prepared situations
python tools/test.py floors 2000      # 2000 random floors
python tools/test.py runs 24          # 24 whole runs by a bot, with a check of every turn
python tools/test.py random 24        # Random buttons, also in the menus
python tools/test.py all rom          # Use the finished ROM image
```

`tools/bot.py` plays whole runs, to see how difficult the game is:

```
python tools/bot.py 96                # How many runs it wins, and where it dies
```

The bot looks at all possible moves, but only one turn ahead. It wins about 7 of 10 runs, and most of the
others end on floors 4 to 8. To make the game harder or easier, change `hero_data` in `game.asm`, or
`WAKE_STEPS` and `boss_health` in `monsters.asm`, and `budgets` in `floor.asm`. `python tools/build.py
quick` skips the compression, which is enough for the tests without `rom`.
