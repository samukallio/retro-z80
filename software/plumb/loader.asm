; Loader for PLUMB BOB: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3000
VARS:               equ $6B00
VARS_SIZE:          equ $0100
SWITCH:             equ $7F00

include "../library/loader.asm"
