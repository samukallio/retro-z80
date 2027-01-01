; --- Sound -------------------------------------------------------------------
;
; The engine is in sound3.asm.  There is music in the menus.  During the
; game, it is silent, and the voices are free: the first one plays the echoes, the second one the
; hydrophone, and the third one all other effects.

SFX_TICK:           equ 1           ; More important ones come later.
SFX_BUMP:           equ 2
SFX_FIX:            equ 3
SFX_BUOY:           equ 4
SFX_HATCH:          equ 5
SFX_HUNTER:         equ 6
SFX_TORPEDO:        equ 7
SFX_PING:           equ 8           ; Player 1, and player 2.
SFX_ALARM:          equ 10
SFX_CRATE:          equ 11
SFX_BOOM:           equ 12
SFX_HURT:           equ 13
SFX_LOST:           equ 14
SFX_DONE:           equ 15

sfx_table:
    dw sfx_second, sfx_bump, sfx_fix, sfx_buoy, sfx_hatch, sfx_hunter, sfx_torpedo, sfx_ping
    dw sfx_ping2, sfx_alarm, sfx_crate, sfx_boom, sfx_hurt, sfx_lost, sfx_done

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.  A count of
; 50 is too high to be heard.
sfx_second:
    db 2, 0
    dw 1517, 0
    db 0
sfx_bump:
    db 2, $0F
    dw 9000, 2000
    db 5, 0
    dw 17000, 2500
    db 0
sfx_fix:
    db 2, 0
    dw 1136, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1136, 0
    db 0
sfx_buoy:
    db 8, 0
    dw 2863, 0
    db 2, 0
    dw 50, 0
    db 3, 0
    dw 2863, 0
    db 0
sfx_hatch:
    db 4, 0
    dw 2551, 0
    db 4, 0
    dw 2025, 0
    db 4, 0
    dw 1703, 0
    db 0
sfx_hunter:
    db 10, 0
    dw 4050, -12
    db 3, 0
    dw 50, 0
    db 4, 0
    dw 3930, 0
    db 0
sfx_torpedo:
    db 18, $07
    dw 2400, 260
    db 0
sfx_ping:
    db 7, 0
    dw 1432, 0
    db 1, 0
    dw 50, 0
    db 3, 0
    dw 1432, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1432, 0
    db 3, 0
    dw 50, 0
    db 1, 0
    dw 1432, 0
    db 0
sfx_ping2:
    db 7, 0
    dw 1911, 0
    db 1, 0
    dw 50, 0
    db 3, 0
    dw 1911, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1911, 0
    db 0
sfx_alarm:
    db 6, 0
    dw 1700, 0
    db 6, 0
    dw 2270, 0
    db 6, 0
    dw 1700, 0
    db 6, 0
    dw 2270, 0
    db 0
sfx_crate:
    db 3, 0
    dw 1911, 0
    db 3, 0
    dw 1517, 0
    db 3, 0
    dw 1276, 0
    db 7, 0
    dw 955, 0
    db 0
sfx_boom:
    db 6, $3F
    dw 7000, 2000
    db 26, $1F
    dw 16000, 1100
    db 0
sfx_hurt:
    db 6, $0F
    dw 3000, 900
    db 20, $3F
    dw 12000, 1400
    db 0
sfx_lost:
    db 10, $1F
    dw 4000, 1200
    db 40, $3F
    dw 14000, 1000
    db 0
sfx_done:
    db 5, 0
    dw 1703, 0
    db 5, 0
    dw 1276, 0
    db 5, 0
    dw 1014, 0
    db 14, 0
    dw 851, 0
    db 0

; Echoes, by the kind of the object that was hit: timer count next to the ping, count for 8 pixels
; of distance, change per frame, one bit for every frame in which it can be heard, frames.
ECHO_ROCK:          equ 0
echo_data:
    dw 1800, 190, 0                 ; Rock: a crackle
    db $01, 1
    dw 1100, 90, 0                  ; Submarine
    db $FF, 12
    dw 2400, 200, 300               ; Mine
    db $55, 8
    dw 2400, 200, 300               ; Drifting mine
    db $55, 8
    dw 1400, 110, -60               ; Crate
    db $77, 10
    dw 1700, 130, -40               ; Hatch
    db $7F, 15
    dw 2000, 170, 90                ; Hunter
    db $33, 14
    dw 1700, 130, 0                 ; Buoy
    db $0F, 4

; Play echo A for the distance E.  Rocks do not interrupt the others.
play_echo:
    or a
    ld d, a
    ld a, (echo_left)
    jr nz, _object
    or a
    ret nz
_object:
    xor a
    ld (echo_left), a               ; The interrupt must not see a mixture.
    ld l, d
    ld h, a
    ld d, a
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, echo_data
    add hl, bc
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push bc
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ; BC * E / 8
    ld a, e
    rrca
    rrca
    rrca
    and $1F
    ld hl, 0
    jr z, _near
_multiply:
    add hl, bc
    dec a
    jr nz, _multiply
_near:
    ex de, hl
    pop hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld (echo_change), bc
    ld a, (hl)
    ld (echo_mask), a
    inc hl
    ld a, (hl)
    pop hl
    add hl, de
    ld (echo_period), hl
    ld (echo_left), a
    ret

; Called by the interrupt 50 times per second, for all of the sound.
sound_frame:
    xor a
    ld (control), a
    ld a, (music_on)
    or a
    call nz, music_tick
    call sfx_tick
    ; Echo
    ld hl, echo_left
    ld a, (hl)
    or a
    jr z, _no_echo
    dec (hl)
    ld hl, echo_mask
    rrc (hl)
    jr nc, _no_echo
    ld hl, (echo_period)
    ld de, (echo_change)
    ld a, l
    out (TIMER_PORT), a
    ld a, h
    out (TIMER_PORT), a
    add hl, de
    ld (echo_period), hl
    ld hl, control
    set 0, (hl)
_no_echo:
    ld hl, throb_left
    ld a, (hl)
    or a
    jr z, _silent
    dec (hl)
    ld hl, (throb_period)
    ld a, l
    out (TIMER_PORT + 1), a
    ld a, h
    out (TIMER_PORT + 1), a
    ld hl, control
    set 1, (hl)
_silent:
    ld a, (control)
    out (CONTROL_PORT), a
    ret

include "sound3.asm"
