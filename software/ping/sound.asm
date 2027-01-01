; --- Sound -------------------------------------------------------------------
;
; The engine is in sound3.asm, and the effects are in effects.asm.  There is music in the menus.
; During the game, it is silent, and the voices are free: the first one plays the echoes, the second
; one the hydrophone, and the third one all other effects.

SFX_TICK:           equ 1           ; More important ones come later.
SFX_BUMP:           equ 2
SFX_FIX:            equ 3
SFX_BUOY:           equ 4
SFX_HATCH:          equ 5
SFX_HUNTER:         equ 6
SFX_TORPEDO:        equ 7
SFX_PING:           equ 8           ; Player 1, and player 2.
SFX_GROWL:          equ 10
SFX_ALARM:          equ 11
SFX_CRATE:          equ 12
SFX_BOOM:           equ 13
SFX_HURT:           equ 14
SFX_LOST:           equ 15
SFX_DONE:           equ 16

ECHO_ROCK:          equ 0           ; Otherwise the kind of the object, see echo_data.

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
