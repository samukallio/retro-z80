; --- Sound -------------------------------------------------------------------
;
; Voices 0 and 1 play the music, voice 2 the sound effects.

SFX_DIG:            equ 0
SFX_MOVE:           equ 1
SFX_OPEN:           equ 2
SFX_CLOSE:          equ 3
SFX_GATE:           equ 4
SFX_NO:             equ 5
SFX_FILL:           equ 6
SFX_FULL:           equ 7
SFX_LOST:           equ 8
SFX_DOOR:           equ 9
SFX_WIN:            equ 10

; Priority and length in frames, noise mask, timer count, change per frame.
sfx_data:
    db $24, $1F
    dw 7000, 700
    db $22, $00
    dw 2400, 0
    db $3C, $07
    dw 9000, -500
    db $3C, $07
    dw 3000, 600
    db $35, $00
    dw 5000, -500
    db $38, $00
    dw 12000, 700
    db $12, $00                     ; fill_bucket changes the count.
    dw 4000, -200
    db $4C, $00
    dw 2600, -130
    db $03, $0F
    dw 3000, 900
    db $5F, $0F
    dw 12000, -500
    db $7F, $00
    dw 2800, -140

include "../library/sound.asm"
