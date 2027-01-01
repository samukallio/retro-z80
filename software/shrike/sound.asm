; --- Sound -------------------------------------------------------------------
;
; Voices 0 and 1 play the music, voice 2 the sound effects.

SFX_SHOOT:          equ 0
SFX_HIT:            equ 1
SFX_KILL:           equ 2
SFX_GROUND:         equ 3
SFX_HURT:           equ 4
SFX_PICKUP:         equ 5
SFX_BOMB:           equ 6
SFX_ESHOT:          equ 7
SFX_MISSILE:        equ 8
SFX_BUY:            equ 9
SFX_NO:             equ 10
SFX_WARNING:        equ 11
SFX_ARMOR:          equ 12
SFX_CURSOR:         equ SFX_ESHOT

; The effects are in sfx.asm, in the upper ROM.

include "../library/sound.asm"
