; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_BELLOWS:        equ 1           ; More important ones come later.
SFX_CHOP:           equ 2
SFX_SAW:            equ 3
SFX_SLIDE:          equ 4
SFX_PUT:            equ 5
SFX_TAKE:           equ 6
SFX_CHANGE:         equ 7
SFX_THROW:          equ 8
SFX_NO:             equ 9
SFX_HAND:           equ 10
SFX_CATCH:          equ 11
SFX_SHOUT:          equ 12
SFX_LEVEL:          equ 13
SFX_PLATE:          equ 14
SFX_CREAK:          equ 15
SFX_WAVE:           equ 16
SFX_TICK:           equ 17
SFX_ORDER:          equ 18
SFX_SPLASH:         equ 19
SFX_WARN:           equ 20
SFX_DONE:           equ 21
SFX_HURRY:          equ 22
SFX_BREAK:          equ 23
SFX_BURNT:          equ 24
SFX_MISSED:         equ 25
SFX_SERVE:          equ 26
SFX_BELL:           equ 27

sfx_table:
    dw sfx_bellows, sfx_chop, sfx_saw, sfx_slide, sfx_put, sfx_got, sfx_switch
    dw sfx_throw, sfx_refuse, sfx_hand, sfx_catch, sfx_shout, sfx_level, sfx_plate
    dw sfx_creak, sfx_wave, sfx_clock, sfx_order, sfx_splash, sfx_warn, sfx_done
    dw sfx_hurry, sfx_break, sfx_burnt, sfx_missed, sfx_serve, sfx_bell

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_bellows:
    db 12, $07
    dw 2200, 120
    db 0
sfx_chop:
    db 1, $0F
    dw 2600, 0
    db 2, $07
    dw 7000, 900
    db 0
sfx_saw:
    db 6, $03
    dw 2400, 220
    db 0
sfx_slide:
    db 3, $07
    dw 5200, -300
    db 0
sfx_put:
    db 3, $03
    dw 7600, 1400
    db 0
sfx_got:
    db 4, 0
    dw 3600, -350
    db 0
sfx_switch:
    db 2, 0
    dw 1700, 0
    db 3, 0
    dw 1136, 0
    db 0
sfx_throw:
    db 9, 0
    dw 3000, -190
    db 0
sfx_refuse:
    db 3, 0
    dw 9500, 0
    db 2, $01
    dw 20000, 0
    db 4, 0
    dw 11000, 0
    db 0
sfx_hand:
    db 3, 0
    dw 3034, 0
    db 3, 0
    dw 2273, 0
    db 0
sfx_catch:
    db 2, $07
    dw 4000, 0
    db 4, 0
    dw 2273, -100
    db 0
sfx_shout:
    db 4, 0
    dw 2200, -150
    db 7, 0
    dw 1500, 60
    db 0
sfx_level:
    db 10, $03
    dw 5000, 160
    db 0
sfx_plate:
    db 2, 0
    dw 1100, 0
    db 2, 0
    dw 900, 0
    db 4, 0
    dw 1010, 0
    db 0
sfx_creak:
    db 7, 0
    dw 12500, -420
    db 3, 0
    dw 9800, 300
    db 8, 0
    dw 11500, -520
    db 0
sfx_wave:
    db 14, $1F
    dw 3200, 320
    db 18, $0F
    dw 7600, -130
    db 0
sfx_clock:
    db 2, 0
    dw 1517, 0
    db 0
sfx_order:
    db 3, 0
    dw 1804, 0
    db 3, 0
    dw 1351, 0
    db 3, 0
    dw 1804, 0
    db 0
sfx_splash:
    db 4, $0F
    dw 2400, 500
    db 12, $1F
    dw 4200, 350
    db 0
sfx_warn:
    db 3, 0
    dw 1204, 0
    db 0
sfx_done:
    db 3, 0
    dw 1517, 0
    db 7, 0
    dw 1136, 0
    db 0
sfx_hurry:
    db 3, 0
    dw 1607, 0
    db 3, 0
    dw 1704, 0
    db 3, 0
    dw 1607, 0
    db 3, 0
    dw 1704, 0
    db 0
sfx_break:
    db 3, $07
    dw 1400, 0
    db 5, $07
    dw 800, 130
    db 12, $0F
    dw 2200, 300
    db 0
sfx_burnt:
    db 10, 0
    dw 5000, 500
    db 12, $0F
    dw 9000, 500
    db 0
sfx_missed:
    db 7, 0
    dw 5102, 0
    db 7, 0
    dw 5405, 0
    db 12, 0
    dw 6068, 60
    db 0
sfx_serve:
    db 3, 0
    dw 2025, 0
    db 3, 0
    dw 1607, 0
    db 3, 0
    dw 1351, 0
    db 9, 0
    dw 1012, 0
    db 0
sfx_bell:
    db 9, 0
    dw 1136, 0
    db 9, 0
    dw 1140, 30
    db 9, 0
    dw 1136, 0
    db 25, 0
    dw 1140, 30
    db 0

include "../library/sound3.asm"
