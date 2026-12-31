; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.  There is music in the menu, and a match
; only has sound effects.

SFX_BOUNCE:         equ 1           ; More important ones come later.
SFX_JUMP:           equ 2
SFX_DIG:            equ 3
SFX_HIT:            equ 4
SFX_ROPE:           equ 5
SFX_HOOK:           equ 6
SFX_CHANGE:         equ 7
SFX_GUN:            equ 8
SFX_THROW:          equ 9
SFX_ROCKET:         equ 10
SFX_HURT:           equ 11
SFX_SPAWN:          equ 12
SFX_BOOM:           equ 13
SFX_DEATH:          equ 14

sfx_table:
    dw sfx_bounce, sfx_jump, sfx_dig, sfx_hit, sfx_rope, sfx_hook, sfx_menu, sfx_gun
    dw sfx_throw, sfx_rocket, sfx_hurt, sfx_spawn, sfx_boom, sfx_death

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_bounce:
    db 2, 0
    dw 5000, 800
    db 0
sfx_jump:
    db 5, 0
    dw 5200, -500
    db 0
sfx_dig:
    db 4, $1F
    dw 7000, 700
    db 0
sfx_hit:
    db 2, $0F
    dw 4500, 500
    db 0
sfx_rope:
    db 6, 0
    dw 2600, -180
    db 0
sfx_hook:
    db 2, 0
    dw 1200, 0
    db 2, 0
    dw 1700, 0
    db 0
sfx_menu:
    db 2, 0
    dw 1911, 0
    db 0
sfx_gun:
    db 3, $0F
    dw 2200, 1300
    db 0
sfx_throw:
    db 5, 0
    dw 3400, 350
    db 0
sfx_rocket:
    db 14, $07
    dw 1800, 420
    db 0
sfx_hurt:
    db 4, 0
    dw 1400, 500
    db 0
sfx_spawn:
    db 3, 0
    dw 3034, 0
    db 3, 0
    dw 2273, 0
    db 5, 0
    dw 1517, 0
    db 0
sfx_boom:
    db 5, $3F
    dw 6000, 1500
    db 16, $1F
    dw 12000, 1500
    db 0
sfx_death:
    db 8, $07
    dw 1500, 500
    db 22, $3F
    dw 9000, 1500
    db 0

include "../library/sound3.asm"
