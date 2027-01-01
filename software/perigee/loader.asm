; Loader for PERIGEE: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $2600
VARS:               equ $3C00       ; DIRTY, WIDTHS and the variables, but not the records.
VARS_SIZE:          equ $0338
SWITCH:             equ $7E00       ; Above BUFFER + CODE_SIZE, with the stack of the loader below it.

include "../library/loader.asm"
