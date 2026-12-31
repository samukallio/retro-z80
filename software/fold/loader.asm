; Loader for FOLD: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3000
VARS:               equ $3000
VARS_SIZE:          equ $0F00       ; Not the stack of the loader, and not the records.
SWITCH:             equ $7E00

include "../library/loader.asm"
