; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.  During a game there is a quieter song, and it
; becomes faster with the levels.

SFX_STEP:           equ 1           ; More important ones come later.
SFX_SWITCH:         equ 2
SFX_BELL:           equ 3
SFX_ARRIVE:         equ 4
SFX_CLEAR:          equ 5
SFX_WRONG:          equ 6
SFX_CRASH:          equ 7

sfx_table:
    dw sfx_step, sfx_switch, sfx_bell, sfx_arrive, sfx_clear, sfx_wrong, sfx_crash

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_step:
    db 1, 0
    dw 1400, 0
    db 0
sfx_switch:
    db 1, $07
    dw 2600, 0
    db 2, 0
    dw 1700, 0
    db 0
sfx_bell:
    db 5, 0
    dw 1276, 0
    db 7, 0
    dw 1607, 0
    db 0
sfx_arrive:
    db 3, 0
    dw 1911, 0
    db 3, 0
    dw 1517, 0
    db 5, 0
    dw 1276, 0
    db 0
sfx_clear:
    db 5, 0
    dw 1911, 0
    db 5, 0
    dw 1517, 0
    db 5, 0
    dw 1276, 0
    db 12, 0
    dw 956, 0
    db 0
sfx_wrong:
    db 9, 0
    dw 9000, 0
    db 3, 0
    dw 40, 0
    db 20, 0
    dw 11000, 60
    db 0
sfx_crash:
    db 4, $0F
    dw 2000, 900
    db 8, $3F
    dw 6000, 1500
    db 24, $3F
    dw 14000, 1200
    db 0

include "../library/sound3.asm"
