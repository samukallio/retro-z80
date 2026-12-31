; --- Sound -------------------------------------------------------------------
;
; Voices 0 and 1 play the music, voice 2 the sound effects.

SFX_JUMP:           equ 0
SFX_LAND:           equ 1
SFX_KEY:            equ 2
SFX_OPEN:           equ 3
SFX_DEAD:           equ 4
SFX_WIN:            equ 5
SFX_SELECT:         equ 6
SFX_CURSOR:         equ 7
SFX_NO:             equ 8
SFX_FOLD:           equ 9
SFX_UNFOLD:         equ 10

; Priority and length in frames, noise mask, timer count, change per frame.
sfx_data:
    db $19, $00
    dw 6500, -420
    db $02, $0F
    dw 9000, 2500
    db $47, $00
    dw 1900, -150
    db $4D, $00
    dw 3400, -200
    db $6F, $0F
    dw 4000, 1500
    db $7F, $00
    dw 2800, -140
    db $26, $00
    dw 4200, -300
    db $22, $00
    dw 2400, 0
    db $38, $00
    dw 12000, 700
    db $3F, $07
    dw 2500, 750
    db $3F, $07
    dw 13000, -750

include "../library/sound.asm"
