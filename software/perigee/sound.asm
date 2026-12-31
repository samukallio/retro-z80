; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_FLIPPER:        equ 1           ; More important ones come later.
SFX_COUNT:          equ 2
SFX_SLING:          equ 3
SFX_BUMPER:         equ 4
SFX_LANE:           equ 5
SFX_NUDGE:          equ 6
SFX_TARGET:         equ 7
SFX_LAUNCH:         equ 8
SFX_OUTLANE:        equ 9
SFX_HOLE:           equ 10
SFX_BANK:           equ 11
SFX_PLANET:         equ 12
SFX_DRAIN:          equ 13
SFX_JACKPOT:        equ 14
SFX_TILT:           equ 15

sfx_table:
    dw sfx_flipper, sfx_count, sfx_sling, sfx_bumper, sfx_lane, sfx_nudge, sfx_target, sfx_launch
    dw sfx_outlane, sfx_hole, sfx_bank, sfx_planet, sfx_drain, sfx_jackpot, sfx_tilt

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_flipper:
    db 2, $0F
    dw 9000, 2500
    db 0
sfx_count:
    db 2, 0
    dw 1500, 0
    db 0
sfx_sling:
    db 3, $07
    dw 3000, 1200
    db 0
sfx_bumper:
    db 7, 0
    dw 1300, 420
    db 0
sfx_lane:
    db 2, 0
    dw 1700, 0
    db 3, 0
    dw 1136, 0
    db 0
sfx_nudge:
    db 6, $3F
    dw 14000, 1500
    db 0
sfx_target:
    db 3, 0
    dw 2273, 0
    db 4, 0
    dw 1517, 0
    db 0
sfx_launch:
    db 14, $03
    dw 7000, -430
    db 0
sfx_outlane:
    db 12, 0
    dw 1800, 250
    db 0
sfx_hole:
    db 30, 0
    dw 900, 230
    db 0
sfx_bank:
    db 4, 0
    dw 1911, 0
    db 4, 0
    dw 1517, 0
    db 4, 0
    dw 1276, 0
    db 8, 0
    dw 956, 0
    db 0
sfx_planet:
    db 5, 0
    dw 3034, 0
    db 5, 0
    dw 2273, 0
    db 5, 0
    dw 1517, 0
    db 14, 0
    dw 1136, -8
    db 0
sfx_drain:
    db 34, 0
    dw 2400, 190
    db 0
sfx_jackpot:
    db 5, 0
    dw 1517, -30
    db 5, 0
    dw 1276, -30
    db 5, 0
    dw 1136, -30
    db 5, 0
    dw 956, -30
    db 20, 0
    dw 758, -6
    db 0
sfx_tilt:
    db 40, $1F
    dw 12000, 700
    db 0

include "../library/sound3.asm"
