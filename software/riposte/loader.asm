; Loader for RIPOSTE: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3000
VARS:               equ $3C00
VARS_SIZE:          equ $0380
SWITCH:             equ $7F00       ; In LIST, which is not used yet.

include "../library/loader.asm"
