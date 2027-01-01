; The upper 16K of the ROM, which can always be read: everything that is not code.
;
; Reading it takes one cycle more than reading the RAM, so the tables for the rings and the light
; are not here, but in tables.asm.  The program gets the addresses from build/upper.sym.

org $8000

; Numbers of the sprites, in the order of gfx.txt.
SPRITE_SUB:         equ 1           ; To the right, to the left, and the same for player 2.
SPRITE_HUNTER:      equ 5           ; To the right, and to the left.
SPRITE_MINE:        equ 7
SPRITE_CRATE:       equ 8
SPRITE_HATCH:       equ 9           ; Closed, and open.
SPRITE_BUOY:        equ 11
SPRITE_TORPEDO:     equ 12
SPRITE_BOOM:        equ 13          ; 2 phases
SPRITE_MARK:        equ 15          ; For each player.
SPRITE_SERPENT:     equ 17          ; To the right, and to the left.
SPRITE_BODY:        equ 19

include "data.asm"
include "effects.asm"
include "texts.asm"
