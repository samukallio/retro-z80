; Data of SHRIKE in the upper 16K of the ROM, which is always readable at $8000-$BFFF.
; The game gets the labels from build/upper.sym.
;
; Nothing here may be read through the stack pointer, except by the interrupt handler.

org $8000

include "gfx.asm"                   ; Starts with the tiles, which must not cross a page.
include "sfx.asm"
include "waves.asm"

upper_end:
