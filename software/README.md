# Software

The software is written directly in Z80 assembly to make efficient use of the limited resources on the
machine.

| Directory | Contents |
| --- | --- |
| [`plumb/`](plumb/) | Plumb Bob, a falling shooter |
| [`shrike/`](shrike/) | Shrike, a vertically scrolling shooter, built like Plumb Bob |
| [`tetris/`](tetris/) | Tetris with music, for one or two players, or against the computer |
| [`pong/`](pong/) | Pong with items, courts and a tournament, for one or two players |
| [`fold/`](fold/) | Fold, a puzzle platformer on a sheet of paper that can be folded |
| [`burrow/`](burrow/) | Burrow, a prototype for two players, or one against the computer: worms with a rope and weapons in an arena that can be dug away |
| [`perigee/`](perigee/) | Perigee, pinball for one to four players on two tables that are two screens high |
| [`negative/`](negative/) | Negative, a fight between black and white about the picture, for two players or against the computer |
| [`ping/`](ping/) | Ping, submarines in the dark that find each other with sonar, for one or two players, or against the computer |
| [`belay/`](belay/) | Belay, a climbing game with two climbers on one rope, for one or two players |
| [`sluice/`](sluice/) | Sluice, a puzzle game about digging channels for falling water |
| [`dispatch/`](dispatch/) | Dispatch, a game about setting the switches of a small railway, for one or two players |
| [`crypt/`](crypt/) | Crypt, a turn-based dungeon crawler where every enemy shows what it will do next |
| [`apex/`](apex/) | Apex, a road race at night with curves, hills and traffic |
| [`hulldown/`](hulldown/) | Hull Down, a tank duel in wireframe 3D, with a campaign of ten tasks |
| [`galley/`](galley/) | Galley, a cooking game for two cooks in a ship's kitchen that tilts, for one or two players |
| [`lamplighter/`](lamplighter/) | Lamplighter, a stealth game about a thief who hides from the light, with real shadows |
| [`riposte/`](riposte/) | Riposte, a fencing duel where one hit wins the point, for two players or against the computer |
| [`library/`](library/) | Code, build tools and the font, shared by the games |
| [`archive/`](archive/) | The original programs: Tetris, Pong, Twister and a test of the audio hardware |

Each game has its own build script, which is described in its `README.md`. Plumb Bob, Shrike, Pong, Perigee,
Ping, Belay, Crypt, Apex, Hull Down, Galley, Lamplighter and Riposte need a 32K ROM, which means a Rev B board,
or a Rev A board modified for it. The other games fit in 8K. The rest of this document is about the programs
in the archive.

## Archive

The archive contains several programs and a common library of subroutines, which are all assembled into
one image. `main.asm` contains the startup code, and starts Tetris. To start another program, change the
jump at the label `main` to `pong_main`, `twister_main` or `sound_main`.

The common library includes routines for basic video handling (clearing the screen, drawing characters
and numbers), controller input, arithmetic, and pseudorandom number generation.

### Assembling

The code is developed using the Pasmo Z80 assembler. The assembled binary image corresponds directly
to the memory map of the system, with the first 8 kilobytes mapped to ROM, and the next 8 kilobytes
mapped to RAM. The code can be built in two modes: ROM mode or RAM mode. In ROM mode, all of the
program code is assembled into the ROM section of the image, and the RAM section is left empty. The
first 8 kilobytes of the image can then be programmed into the EEPROM for standalone operation. To
assemble the code in ROM mode, do this in the `software/archive/` directory:
```
$ pasmo --alocal main.asm ../image.bin
```

In RAM mode, most of the code is placed in the RAM section of the image. The ROM section contains only
the necessary reset and interrupt vectors, and a small bootloader that enables an external programmer
to modify and execute code in RAM by interfacing with the controller input ports. When using the
bootloader, the ROM section of the image need only be programmed once into the EEPROM. Development can
then proceed by using the external programmer to upload the code directly into RAM, without the need to
remove the EEPROM chip for reprogramming. To assemble the code in RAM mode, do:
```
$ pasmo --alocal --equ USE_LOADER main.asm ../image.bin
```

All of the programs together are too large for RAM mode, so first remove the `include` lines of the
programs that you don't need from `main.asm`. Also, the bootloader has not been adapted to the current
controller input hardware yet, so it does not work at the moment.
