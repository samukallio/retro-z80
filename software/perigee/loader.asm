; Loader for PERIGEE: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3C00
VARS:               equ $3C00       ; DIRTY, WIDTHS and the variables, but not the records.
VARS_SIZE:          equ $0350
SWITCH:             equ $3F78

include "../library/loader.asm"
