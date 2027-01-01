; Loader for Sluice: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $2C00
VARS:               equ $3E00
VARS_SIZE:          equ $0180
SWITCH:             equ $7E00

include "../library/loader.asm"
