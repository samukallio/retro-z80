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
SFX_CURSOR:         equ SFX_ESHOT

; Priority and length in frames, noise mask, timer count, change per frame.
sfx_data:
    db $04, $00
    dw 1500, 700
    db $12, $00
    dw 1200, 500
    db $29, $1F
    dw 3000, 1500
    db $2D, $3F
    dw 7000, 1300
    db $5E, $3F
    dw 9000, 1700
    db $4A, $00
    dw 2200, -170
    db $7F, $7F
    dw 4000, 2500
    db $15, $00
    dw 2600, 400
    db $17, $1F
    dw 8000, -700
    db $4C, $00
    dw 3200, -190
    db $48, $00
    dw 9000, 500
    db $6F, $00
    dw 2400, -60

include "../library/sound.asm"
