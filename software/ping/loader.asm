; Loader for PING: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $2C00
VARS:               equ $3580
VARS_SIZE:          equ $0340
SWITCH:             equ $7E00       ; Above BUFFER.  The stack of the loader is below it.

include "../library/loader.asm"
