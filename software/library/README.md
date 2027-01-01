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

## ROM and RAM

| Addresses | Contents |
| --- | --- |
| `$0000-$3FFF` | Lower 16K of the ROM until port `$1C` is written, then RAM. Writes always go to the RAM |
| `$4000-$7FFF` | RAM |
| `$8000-$BFFF` | Upper 16K of the ROM, always readable |
| `$C000-$FFFF` | VRAM and its mirror |

An 8K chip appears twice in each part of the ROM. `SWITCH` in the `loader.asm` of a game has to be above
`$4000`, with 64 bytes free below it for the stack.

A game can have a ROM of 32K: `build()` in `tools/rom.py` takes the name of a source file for the upper
16K. Do not read this data through the stack pointer outside of the interrupt handler, because an
interrupt would try to save its return address in the ROM.

`tools/machine.py` counts writes to `$8000-$BFFF` as bad accesses. If the image has less than 32K, it
also counts reads, because the game has no data there.

## Tools

The Python tools need NumPy. The scripts of the games add `tools/` to their search path.

| File | Contents |
| --- | --- |
| `tools/rom.py` | Assembles and packs a game, and writes the ROM image |
| `tools/pack.py` | The compressor for `loader.asm` |
| `tools/convert.py` | Converts text art, songs and the font to assembly code |
| `tools/machine.cpp`, `tools/machine.py` | Python interface to the model of the computer in `emulator/machine.cpp`, for automated tests. Needs Clang |

The emulator uses the same model. The tests compile it again when it has changed. The model only generates
the sound after a call of `sound()`, because that takes time.

Shrike fills the RAM and nearly all of its ROM, so code that is shared with it cannot grow. After a
change, build all games that use it: if only the structure has changed, the ROM images stay the same.
