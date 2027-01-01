; Loader for PONG: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $33C0
VARS:               equ $3C00       ; DIRTY and the variables, but not the records.
VARS_SIZE:          equ $02C0
SWITCH:             equ $7F00

include "../library/loader.asm"
