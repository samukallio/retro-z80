; --- Sound -------------------------------------------------------------------
;
; Voices 0 and 1 play the music, voice 2 the sound effects.

SFX_JUMP:           equ 0
SFX_SHOOT:          equ 1
SFX_EMPTY:          equ 2
SFX_BREAK:          equ 3
SFX_HIT:            equ 4
SFX_KILL:           equ 5
SFX_STOMP:          equ 6
SFX_GEM:            equ 7
SFX_HURT:           equ 8
SFX_BANK:           equ 9
SFX_NOVA:           equ 10
SFX_ESHOT:          equ 11
SFX_LAND:           equ 12

; Priority and length in frames, noise mask, timer count, change per frame.
sfx_data:
    db $08, $00
    dw 5000, -400
    db $06, $1F
    dw 2500, 900
    db $02, $00
    dw 1200, 0
    db $18, $3F
    dw 6000, 1200
    db $13, $00
    dw 1800, 300
    db $2A, $1F
    dw 3000, 1500
    db $3A, $00
    dw 9000, -800
    db $15, $00
    dw 1400, -120
    db $6E, $3F
    dw 9000, 1700
    db $4C, $00
    dw 3200, -190
    db $7F, $7F
    dw 4000, 2500
    db $16, $00
    dw 3000, 500
    db $03, $1F
    dw 12000, 3000

include "../library/sound.asm"
