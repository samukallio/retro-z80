; Loader for GALLEY: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $2E00
VARS:               equ $3500       ; DIRTY, the kitchen and the variables, but not the records.
VARS_SIZE:          equ $0980
SWITCH:             equ $7F00       ; In BACK, which the game clears.

include "../library/loader.asm"
