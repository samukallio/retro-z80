; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_MOVE:           equ 1           ; More important ones come later.
SFX_TURN:           equ 2
SFX_HOLD:           equ 3
SFX_LOCK:           equ 4
SFX_SEND:           equ 5
SFX_DROP:           equ 6
SFX_GARBAGE:        equ 7
SFX_CLEAR:          equ 8           ; 1 to 4 rows.
SFX_SPIN:           equ 12
SFX_LEVEL:          equ 13
SFX_DEAD:           equ 14
SFX_COUNT:          equ 15
SFX_GO:             equ 16

sfx_table:
    dw sfx_move, sfx_turn, sfx_hold, sfx_lock, sfx_send, sfx_drop, sfx_garbage
    dw sfx_clear1, sfx_clear2, sfx_clear3, sfx_clear4, sfx_spin, sfx_level, sfx_dead
    dw sfx_count, sfx_go

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_move:
    db 1, 0
    dw 2200, 0
    db 0
sfx_turn:
    db 1, 0
    dw 1700, 0
    db 1, 0
    dw 1270, 0
    db 0
sfx_hold:
    db 5, 0
    dw 3600, -500
    db 0
sfx_lock:
    db 3, 0
    dw 9000, 3500
    db 0
sfx_send:
    db 7, 0
    dw 1000, 260
    db 0
sfx_drop:
    db 2, $1F
    dw 5000, 4000
    db 4, $0F
    dw 14000, 7000
    db 0
sfx_garbage:
    db 9, $3F
    dw 12000, 2500
    db 0
sfx_clear4:
    db 3, $1F
    dw 6000, 1000
    db 4, 0
    dw 956, 0
sfx_clear3:
    db 3, 0
    dw 2551, 0
sfx_clear2:
    db 3, 0
    dw 2025, 0
sfx_clear1:
    db 3, 0
    dw 1703, 0
    db 6, 0
    dw 1276, 0
    db 0
sfx_spin:
    db 8, 0
    dw 3000, -250
    db 8, 0
    dw 2000, -160
    db 0
sfx_level:
    db 4, 0
    dw 1703, 0
    db 4, 0
    dw 1351, 0
    db 4, 0
    dw 1136, 0
    db 10, 0
    dw 851, 0
    db 0
sfx_dead:
    db 40, $1F
    dw 3000, 700
    db 0
sfx_count:
    db 6, 0
    dw 2273, 0
    db 0
sfx_go:
    db 18, 0
    dw 1136, 0
    db 0

include "../library/sound3.asm"
