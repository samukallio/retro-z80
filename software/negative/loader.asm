; Loader for NEGATIVE: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $2500
VARS:               equ $3C00       ; DIRTY and the variables.
VARS_SIZE:          equ $0380
SWITCH:             equ $7F00       ; In GROUND, which the game fills itself.  The stack is below it.

include "../library/loader.asm"
