; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_TICK:           equ 1           ; More important ones come later.
SFX_JUMP:           equ 2
SFX_SHOT_1:         equ 3           ; In the same order as the kinds of shots.
SFX_SHOT_2:         equ 4
SFX_SHOT_3:         equ 5
SFX_FLASH:          equ 6
SFX_MENU:           equ 7
SFX_BOOM_1:         equ 8           ; In the same order as the circles.
SFX_BOOM_2:         equ 9
SFX_BOOM_3:         equ 10
SFX_DEATH:          equ 11
SFX_BOOM_4:         equ 12
SFX_HURT:           equ 13
SFX_BULB:           equ 14
SFX_TAKE:           equ 15
SFX_SPAWN:          equ 16
SFX_END:            equ 17

sfx_table:
    dw sfx_second, sfx_jump, sfx_shot1, sfx_shot2, sfx_shot3, sfx_flash, sfx_menu, sfx_boom1
    dw sfx_boom2, sfx_boom3, sfx_death, sfx_boom4, sfx_hurt, sfx_bulb, sfx_take, sfx_spawn
    dw sfx_end

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_second:
    db 2, 0
    dw 1136, 0
    db 0
sfx_jump:
    db 5, 0
    dw 5200, -500
    db 0
sfx_shot1:
    db 3, 0
    dw 1900, 500
    db 0
sfx_shot2:
    db 5, 0
    dw 2200, 600
    db 0
sfx_shot3:
    db 8, 0
    dw 2600, 700
    db 0
sfx_flash:
    db 12, 0
    dw 900, 300
    db 0
sfx_menu:
    db 2, 0
    dw 1911, 0
    db 0
sfx_boom1:
    db 4, $0F
    dw 4500, 900
    db 0
sfx_boom2:
    db 7, $1F
    dw 6000, 1100
    db 0
sfx_boom3:
    db 12, $1F
    dw 8000, 1300
    db 0
sfx_boom4:
    db 6, $07
    dw 1500, 700
    db 20, $3F
    dw 9000, 1700
    db 0
sfx_hurt:
    db 3, 0
    dw 1400, 500
    db 5, 0
    dw 2000, 800
    db 0
sfx_death:
    db 8, $07
    dw 1500, 500
    db 22, $3F
    dw 9000, 1500
    db 0
sfx_bulb:
    db 3, 0
    dw 1136, 0
    db 3, 0
    dw 851, 0
    db 3, 0
    dw 1136, 0
    db 5, 0
    dw 851, 0
    db 0
sfx_take:
    db 3, 0
    dw 1517, 0
    db 3, 0
    dw 1136, 0
    db 3, 0
    dw 902, 0
    db 6, 0
    dw 758, 0
    db 0
sfx_spawn:
    db 3, 0
    dw 3405, 0
    db 3, 0
    dw 2273, 0
    db 5, 0
    dw 1703, 0
    db 0
sfx_end:
    db 10, 0
    dw 2273, 0
    db 10, 0
    dw 2551, 0
    db 20, 0
    dw 3405, 0
    db 0

include "../library/sound3.asm"
