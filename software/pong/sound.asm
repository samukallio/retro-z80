; --- Sound -------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.  The longer a rally lasts, the more
; voices of the music can be heard.

MUSIC_LAYERS:       equ 1

SFX_WALL:           equ 1           ; More important ones come later.
SFX_SWING:          equ 2
SFX_HIT:            equ 3
SFX_BRICK:          equ 4
SFX_SERVE:          equ 5
SFX_MENU:           equ 6
SFX_SMASH:          equ 7
SFX_PORTAL:         equ 8
SFX_BUMPER:         equ 9
SFX_ITEM:           equ 10
SFX_SHIELD:         equ 11
SFX_LOST:           equ 12

sfx_table:
    dw sfx_wall, sfx_swing, sfx_tuned, sfx_brick, sfx_serve, sfx_menu, sfx_smash, sfx_portal
    dw sfx_bumper, sfx_item, sfx_shield, sfx_lost

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_wall:
    db 2, 0
    dw 6810, 0
    db 0
sfx_swing:
    db 4, $07
    dw 2600, 500
    db 0
sfx_brick:
    db 2, $0F
    dw 1800, 0
    db 5, $1F
    dw 3000, 1800
    db 0
sfx_serve:
    db 3, 0
    dw 2273, 0
    db 5, 0
    dw 1517, 0
    db 0
sfx_menu:
    db 2, 0
    dw 1911, 0
    db 0
sfx_smash:
    db 3, $1F
    dw 2000, 1500
    db 9, $07
    dw 1500, 700
    db 0
sfx_portal:
    db 6, 0
    dw 1000, 450
    db 7, 0
    dw 3600, -430
    db 0
sfx_bumper:
    db 2, 0
    dw 1276, 0
    db 2, 0
    dw 851, 0
    db 2, 0
    dw 1276, 0
    db 4, 0
    dw 851, 0
    db 0
sfx_item:
    db 3, 0
    dw 2273, 0
    db 3, 0
    dw 1911, 0
    db 3, 0
    dw 1517, 0
    db 7, 0
    dw 1136, 0
    db 0
sfx_shield:
    db 12, 0
    dw 1200, 420
    db 0
sfx_lost:
    db 5, $3F
    dw 9000, 1500
    db 22, $0F
    dw 5000, 1700
    db 0

; Every hit of a rally is one step higher.
tune_hit:
    ld a, (rally)
    cp HIT_NOTES
    jr c, _found
    ld a, HIT_NOTES
_found:
    dec a
    add a, a
    ld hl, hit_notes
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, sfx_tuned
    ld (hl), 5                      ; The rest of it is always 0.
    inc hl
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; Pentatonic, from A3 to A6.
hit_notes:
    dw 9091, 7645, 6810, 6067, 5102, 4545, 3822, 3405, 3034, 2551, 2273, 1911, 1703, 1517, 1276, 1136
HIT_NOTES:          equ ($ - hit_notes) / 2

; Choose the voices and the speed of the music for this rally.
update_music:
    ld a, (rally)
    ld bc, $0002                    ; Only the bass.
    cp 3
    jr c, _set
    ld c, 6                         ; Chords
    cp 7
    jr c, _set
    ld c, 7                         ; Melody
    cp 16
    jr c, _set
    inc b                           ; Faster
    cp 32
    jr c, _set
    inc b
_set:
    ld a, c
    ld (music_layers), a
    ld a, b
    ld (music_fast), a
    ret

include "../library/sound3.asm"
