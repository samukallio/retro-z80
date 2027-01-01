; Loader for CRYPT: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3C00
VARS:               equ $3C00       ; DIRTY and the variables.
VARS_SIZE:          equ $0300
SWITCH:             equ $7E00       ; Above BUFFER, below the records.

include "../library/loader.asm"
