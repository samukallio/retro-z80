; Loader for TETRIS: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3800
VARS:               equ $3800
VARS_SIZE:          equ $07C0       ; The variables, see the end of them in tetris.asm.  Not the records at $7F00.
SWITCH:             equ $7E00

include "../library/loader.asm"
