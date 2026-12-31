# Library

Code and tools that the games share. The games include the assembly files in the places where they
need them. Paths are relative to the directory of the game, where Pasmo runs:

```
include "../library/random.asm"
```

There are no other dependencies than the ones listed here, and variables always belong to the game.
Every file describes in a comment what it needs and which registers it changes.

| File | Contents | Needs |
| --- | --- | --- |
| `loader.asm` | Unpacks a game that is larger than the ROM, and starts it | Definitions of the memory areas |
| `sound.asm` | Small sound engine: music in two voices from repeated patterns, and simple sound effects | `count_down.asm`, ports, variables, `sfx_data` |
| `sound3.asm` | Larger sound engine: music in three voices with free melodies and chords, and sound effects made of several parts | Ports, `add_hl_a`, variables, `sfx_table` |
| `random.asm` | Pseudorandom numbers | `seed` |
| `read_input.asm` | Reads one controller | Ports, `input_state`, `input_pressed` |
| `count_down.asm` | Decreases a counter down to 0 | |
| `reverse_bits.asm` | Mirrors a byte | |
| `font.asm` | The system font, which `tools/convert.py` reads | |

A game uses one of the two sound engines. Plumb Bob and Shrike use `sound.asm`, with songs from `songs()` in
`tools/convert.py`. Tetris, Pong, Burrow and Perigee use `sound3.asm`, with songs from `tracks()`.

The Python tools need NumPy. The scripts of the games add `tools/` to their search path.

| File | Contents |
| --- | --- |
| `tools/rom.py` | Assembles and packs a game, and writes the ROM image |
| `tools/pack.py` | The compressor for `loader.asm` |
| `tools/convert.py` | Converts text art, songs and the font to assembly code |
| `tools/machine.cpp`, `tools/machine.py` | Model of the computer without a window, for automated tests. Needs Clang |

Shrike fills the RAM and nearly all of its ROM, so code that is shared with it cannot grow. After a
change, build both games: if only the structure has changed, the ROM images stay the same.
