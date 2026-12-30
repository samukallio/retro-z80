; Loader for SHRIKE: this is what is actually in the ROM.  See ../library/loader.asm.

BUFFER:             equ $4000
CODE_SIZE:          equ $3000
VARS:               equ $3300
VARS_SIZE:          equ $0600          ; Also the objects and the status line.
SWITCH:             equ $7F00

include "../library/loader.asm"
