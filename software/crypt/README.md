# Crypt

![Gameplay](crypt.png)

A dungeon crawler for the Retro-Z80, where every enemy shows what it will do next. Nothing moves until
you do, so each turn is a small puzzle without surprises. A run goes through 8 random floors to the king
on the 9th one, and takes about 10 minutes.

## Playing

`crypt.bin` is a finished 8K ROM image for the EEPROM. The emulator takes it as an argument:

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
| Start | P | What is on this floor, and then what you have. Select gives up |

Find the key, which opens the stairs. There are two items on every floor, but you can only take one of
them: the other one disappears. Walk over an item to read what it does. Potions give back one heart, and
coins are worth 10 gold. The gold of the best run is the record, which survives a reset, but not turning
off the power.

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
| Guard | 4 | 2 | Cannot be hurt, except when it hits and in the turn after that |
| Fuse | 4 | 1 | Explodes next to you, or when it is hurt: 2 hearts on 9 squares |
| Witch | 4 | 1 | Hits the square where you are and its corners, from everywhere |
| Ogre | 5 | 3 | Hits 3 squares in front of it for 2 hearts |
| Ghost | 6 | 1 | Walks through walls, and can also be hit there |
| Totem | 6 | 2 | Straight and diagonal rays in turn. Cannot be moved |
| Necromancer | 7 | 2 | Raises bones, which walk and hit like rats |
| King | 9 | 9 | Four squares. Hits everything around it, or a pattern on the whole floor, and raises bones |

Barrels can be pushed, and explode like a fuse when they are hurt. If there is no room to push one, you
change places with it. Spikes hurt in every 4th turn. Nobody walks into a pit, but everyone who does not
fly can be pushed into one.

### Items

| Weapon | |
| --- | --- |
| Sword | Hits one square. You start with it |
| Spear | Hits two squares in a line |
| Axe | Hits all 8 squares around you |
| Hammer | Also pushes. Something in the way hurts both |
| Rapier | With one free square in between, you leap forward and hit for 2 |

| Tool | Uses per floor | |
| --- | --- | --- |
| Knives | 3 | Hit the first thing in a line. You start with them |
| Hook | 3 | Pulls the first thing to you, or you to a wall or a totem |
| Bombs | 2 | Explode in the next turn |
| Swap | 2 | You change places with the first thing in a line |
| Frost | 2 | Everything in a line stops for 3 turns |
| Leap | 3 | Over one square |

You can have 3 tools. Another one replaces the one that is selected.

| Charm | |
| --- | --- |
| Heart | One more heart |
| Shield | Waiting stops one heart of damage |
| Boots | The turn is free if you kill something |
| Thorns | Who hurts you is hurt, like everything else around you |
| Feather | You can walk over pits and spikes |
| Fang | Every 4th kill gives back a heart |

## Building

```
python tools/build.py
```

This needs Python 3 with NumPy, and Pasmo, either in the path or in the environment variable `PASMO`.
The build script compresses the game, and `loader.asm` unpacks it into the RAM. The compressor, the
loader and the model of the computer are in the [library](../library/). The ROM is full, with 10 bytes
left. Almost 4K of the RAM for the program are free.

| File | Contents |
| --- | --- |
| `crypt.asm` | Memory map, interrupt handler, drawing |
| `game.asm` | The run, turns of the hero, damage, items |
| `monsters.asm` | What the monsters do, and how it is shown |
| `floor.asm` | Random floors |
| `menus.asm` | Panel, help, title, end of a run, record |
| `sound.asm` | Music and sound effects |
| `text.asm` | All texts. Only the characters in it are in the font |
| `gfx.txt`, `music.txt` | Pictures and songs as text |
| `data.asm` | Generated from the three files above and the system font |
| `loader.asm` | Unpacks the game after a reset |

## How it works

After every turn, each monster decides what it does next, and this is all that it remembers. One routine
writes the damage of all these plans to a map of the floor. It runs once to show the damage, and again
after the hero has moved to do it, so the two cannot be different. The second time, it only leaves out
monsters that are gone, and shots stop at the hero.

Floors are made from rooms, pillars or a cave. What cannot be reached from the start becomes a wall, and
floors that are too small or too short are thrown away. A pit is only dug where everything else can still
be reached without this square. Barrels can stand anywhere, because the hero can change places with them.
All monsters sleep at the start, at least 7 steps away.

The picture is composed in a copy of the VRAM in RAM. Only squares that have changed are drawn again, and
the vertical blank interrupt writes them to the VRAM. A move takes 4 frames. The longest turn in the tests
took 22 frames until the next one could start, with all animations.

## Testing

`tools/test.py` runs the game in the headless model of the computer from the [library](../library/),
which needs Clang and NumPy. It compares the damage, the moves and the picture with a second program in
`tools/model.py`, which shares no code with the game.

```
python tools/test.py all              # Everything below, about 20 seconds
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
others end on floors 4 to 8. To make the game harder or easier, change `HEARTS_START` in `game.asm`, or
`WAKE_STEPS` in `monsters.asm` and the budget for the monsters in `make_floor`. `python tools/build.py
quick` skips the compression, which is enough for the tests without `rom`.
