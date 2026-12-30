# Software

The software consists of several independent programs and a common library of subroutines, all
written directly in Z80 assembly to make efficient use of the limited resources on the machine.

| Directory | Contents |
| --- | --- |
| [`library/`](library/) | Startup code, common subroutines and character data |
| [`tetris/`](tetris/) | Tetris |
| [`pong/`](pong/) | Pong |
| [`twister/`](twister/) | Twister, an animated graphics effect |
| [`sound/`](sound/) | Test of the audio hardware |
| [`plumb/`](plumb/) | Plumb Bob, a falling shooter, which does not use the library and has its own build script |
| [`shrike/`](shrike/) | Shrike, a vertically scrolling shooter, built like Plumb Bob |

The common library includes routines for basic video handling (clearing the screen, drawing characters
and numbers), controller input, arithmetic, and pseudorandom number generation.

## Assembling

The code is developed using the Pasmo Z80 assembler. The assembled binary image corresponds directly
to the memory map of the system, with the first 8 kilobytes mapped to ROM, and the next 8 kilobytes
mapped to RAM. The code can be built in two modes: ROM mode or RAM mode. In ROM mode, all of the
program code is assembled into the ROM section of the image, and the RAM section is left empty. The
first 8 kilobytes of the image can then be programmed into the EEPROM for standalone operation. To
assemble a program in ROM mode, do this in the `software/` directory (here for Tetris):
```
$ pasmo --alocal tetris/main.asm image.bin
```

In RAM mode, most of the code is placed in the RAM section of the image. The ROM section contains only
the necessary reset and interrupt vectors, and a small bootloader that enables an external programmer
to modify and execute code in RAM by interfacing with the controller input ports. When using the
bootloader, the ROM section of the image need only be programmed once into the EEPROM. Development can
then proceed by using the external programmer to upload the code directly into RAM, without the need to
remove the EEPROM chip for reprogramming. To assemble the code in RAM mode, do:
```
$ pasmo --alocal --equ USE_LOADER tetris/main.asm image.bin
```
