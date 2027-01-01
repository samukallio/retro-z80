; Loader for APEX: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3700
VARS:               equ $3700       ; All variables
VARS_SIZE:          equ $0200
SWITCH:             equ $7FC4

include "../library/loader.asm"
