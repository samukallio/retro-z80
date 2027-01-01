; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_STEP:           equ 1           ; More important ones come later.
SFX_LAND:           equ 2
SFX_JUMP:           equ 3
SFX_GRAB:           equ 4
SFX_CHANGE:         equ 5
SFX_TAUT:           equ 6
SFX_LOOSE:          equ 7
SFX_WIND:           equ 8
SFX_ROCK:           equ 9
SFX_BREAK:          equ 10
SFX_SLIP:           equ 11
SFX_CAMP:           equ 12
SFX_FALL:           equ 13

sfx_table:
    dw sfx_step, sfx_land, sfx_jump, sfx_grab, sfx_switch, sfx_taut
    dw sfx_loose, sfx_wind, sfx_rock, sfx_break, sfx_slip, sfx_camp, sfx_fall

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_step:
    db 1, $07
    dw 3000, 0
    db 0
sfx_land:
    db 3, $07
    dw 9000, 1500
    db 0
sfx_jump:
    db 6, 0
    dw 4800, -420
    db 0
sfx_grab:
    db 2, 0
    dw 2600, 0
    db 2, 0
    dw 1900, 0
    db 0
sfx_switch:
    db 2, 0
    dw 1700, 0
    db 3, 0
    dw 1136, 0
    db 0
sfx_taut:
    db 3, 0
    dw 9000, -1800
    db 5, 0
    dw 5200, 500
    db 0
sfx_loose:
    db 4, $0F
    dw 5000, 300
    db 0
sfx_wind:
    db 30, $03
    dw 2600, -40
    db 30, $03
    dw 1400, 40
    db 0
sfx_rock:
    db 10, $1F
    dw 5000, 900
    db 0
sfx_break:
    db 14, $1F
    dw 9000, 1200
    db 0
sfx_slip:
    db 8, 0
    dw 1500, 260
    db 0
sfx_camp:
    db 5, 0
    dw 3034, 0
    db 5, 0
    dw 2408, 0
    db 5, 0
    dw 2025, 0
    db 12, 0
    dw 1517, 0
    db 0
sfx_fall:
    db 45, 0
    dw 1400, 130
    db 20, $3F
    dw 14000, 1500
    db 0

include "../library/sound3.asm"
