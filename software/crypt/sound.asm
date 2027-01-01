; --- Sound -------------------------------------------------------------------
;
; A small engine for this game: two voices play the music, and the third one the effects.  The
; songs are in the same format as those of ../library/sound3.asm, but without chords.

SFX_STEP:           equ 1           ; More important ones come later.
SFX_WAKE:           equ 2
SFX_MENU:           equ 3
SFX_PUSH:           equ 4
SFX_HIT:            equ 5
SFX_SHOT:           equ 6
SFX_LEAP:           equ 7
SFX_GUST:           equ 8
SFX_FROST:          equ 9
SFX_BLOCK:          equ 10
SFX_COIN:           equ 11
SFX_KILL:           equ 12
SFX_FALL:           equ 13
SFX_BOOM:           equ 14
SFX_HURT:           equ 15
SFX_KEY:            equ 16
SFX_STAIRS:         equ 17

; The effects, one after the other.  Each one consists of parts, and a 0 at the end:
;   frames + 32 * noise (random bits in the high byte of the timer count)
;   note in semitones above C1, or the high byte of the timer count if there is noise
;   change of the timer count per frame, in units of 16
NOISE:              equ 32
sfx_data:
    db 1, 33, 0, 0
    db 3, 50, -19, 0
    db 2, 60, 0, 0
    db 4 * NOISE + 6, 46, 19, 0
    db 4 * NOISE + 4, 10, 56, 0
    db 2 * NOISE + 5, 5, 31, 0
    db 6, 42, -31, 0
    db 4 * NOISE + 12, 11, 22, 0
    db 1 * NOISE + 12, 3, 4, 0
    db 2, 75, 0, 4, 69, 0, 0
    db 2, 67, 0, 4, 72, 0, 0
    db 3 * NOISE + 4, 9, 56, 5 * NOISE + 6, 27, 68, 0
    db 18, 64, 16, 0
    db 6 * NOISE + 5, 23, 94, 5 * NOISE + 14, 46, 94, 0
    db 4, 56, 56, 3 * NOISE + 6, 23, 75, 0
    db 3, 64, 0, 3, 69, 0, 3, 72, 0, 7, 76, 0, 0
    db 4, 52, 0, 4, 48, 0, 4, 45, 0, 8, 40, 0, 0

; The song of this floor.  It changes together with the walls.
start_music:
    ld a, (floor)
    ld hl, song_crypt
    dec a
    jr z, play_music
    cp 8 - 1
    jr z, play_music
    ld hl, song_title
    cp 4 - 1
    jr z, play_music
    cp FLOORS - 1
    ret nz
    call play_music                 ; The last enemy is in a hurry.
    ld a, 5
    ld (music_speed), a
    ret

; Play the song at HL: its speed in frames per step, and the addresses of its voices.
play_music:
    xor a
    ld (music_on), a
    ld a, (hl)
    ld (music_speed), a
    ld (music_on), a
    inc hl
    ld de, voices
    ld c, 2
_voice:
    ldi                             ; These also count C down.
    ldi
    ld a, 1
    ld (de), a                      ; V_WAIT
    inc de
    inc de
    inc de
    ld a, c
    add a, 3
    ld c, a
    dec c
    dec c
    jr nz, _voice
    ld a, 1
    ld (music_frame), a
    ret

V_NEXT:             equ 0           ; Address of the next byte.
V_WAIT:             equ 2           ; Steps until then.
V_LENGTH:           equ 3
V_GATE:             equ 4           ; Frames until the note ends.
V_SIZE:             equ 5

; Start sound effect A, unless a more important one is playing.  Keeps everything else.
play_sfx:
    push hl
    push bc
    ld c, a
    ld hl, sfx_left
    ld a, (hl)
    or a
    jr z, _start
    ld a, (sfx_number)
    dec a
    cp c
    jr nc, _done
_start:
    ld (hl), 0                      ; The interrupt must not see a mixture of two effects.
    ld a, c
    ld (sfx_number), a
    ld hl, sfx_data
_effect:
    dec c
    jr z, _found
_part:
    ld a, (hl)
    inc hl
    or a
    jr z, _effect
    inc hl
    inc hl
    jr _part
_found:
    ld (sfx_next), hl
    ld a, 1
    ld (sfx_left), a
_done:
    pop bc
    pop hl
    ret

; Called by the interrupt 50 times per second.  May use everything except for IY and the second
; register set.
sound_tick:
    ld b, 0                         ; The voices that can be heard.
    ld a, (music_on)
    or a
    jr z, _effects
    ld hl, music_frame
    dec (hl)
    ld ix, voices
    ld c, TIMER_PORT
    call _voice
    inc c
    call _voice
    ld hl, music_frame
    ld a, (hl)
    or a
    jr nz, _effects
    ld a, (music_speed)
    ld (hl), a
_effects:
    ld hl, sfx_left
    ld a, (hl)
    or a
    jr z, _done
    dec (hl)
    ld de, (sfx_change)
    ld hl, (sfx_period)
    add hl, de
    jr nz, _play                    ; Still the flags of dec.
    ; Next part.
    ld hl, (sfx_next)
    ld a, (hl)
    or a
    jr z, _done
    ld c, a
    and NOISE - 1
    ld (sfx_left), a
    inc hl
    ld e, (hl)
    inc hl
    ld a, (hl)
    inc hl
    ld (sfx_next), hl
    ; HL = 16 * A, with its sign.
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld (sfx_change), hl
    ld a, c
    rlca
    rlca
    rlca
    and 7
    ld d, a
    ld c, a
    ld a, 1
    jr z, _tone
_bits:
    add a, a
    dec d
    jr nz, _bits
    dec a
    ld (sfx_noise), a
    ld h, e
    ld l, d
    jr _play
_tone:
    dec a
    ld (sfx_noise), a
    ld a, e
    call note_period
    ex de, hl
_play:
    ld (sfx_period), hl
    ld a, r
    xor l
    ld e, a
    ld a, (sfx_noise)
    and e
    xor h
    ld h, a
    ld c, TIMER_PORT + 2
    out (c), l
    out (c), h
    set 2, b
_done:
    ld a, b
    out (CONTROL_PORT), a
    ret
; Voice IX on port C: the next step if music_frame is 0, and its bit in B.
_voice:
    ld a, (music_frame)
    or a
    call z, next_note
    srl b
    ld a, (ix + V_GATE)
    or a
    jr z, _silent
    dec (ix + V_GATE)
    set 1, b
_silent:
    ld de, V_SIZE
    add ix, de
    ret

; Read the voice at IX up to the next note, and play it on port C.  Keeps B.
next_note:
    dec (ix + V_WAIT)
    ret nz
    ld l, (ix + V_NEXT)
    ld h, (ix + V_NEXT + 1)
_read:
    ld a, (hl)
    inc hl
    cp $60
    jr c, _note
    jr z, _wait                     ; A rest
    sub $80
    jr z, _again
    add a, $20
    ld (ix + V_LENGTH), a
    jr _read
_again:
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    jr _read
_note:
    push hl
    call note_period
    out (c), e
    out (c), d
    ; Length in frames, less a short gap.  The bass is short.
    ld a, (music_speed)
    ld e, a
    ld a, c
    cp TIMER_PORT
    ld a, 10
    jr nz, _gate
    ld d, (ix + V_LENGTH)
    ld a, -2
_multiply:
    add a, e
    dec d
    jr nz, _multiply
_gate:
    ld (ix + V_GATE), a
    pop hl
_wait:
    ld a, (ix + V_LENGTH)
    ld (ix + V_WAIT), a
    ld (ix + V_NEXT), l
    ld (ix + V_NEXT + 1), h
    ret

; DE = timer count of note A.  Changes HL and AF.
note_period:
    ld e, 0
_octave:
    inc e
    sub 12
    jr nc, _octave
    add a, 12
    ld hl, note_periods
    push de
    add a, a
    rst add_hl_a
    pop de
    ld a, e
    ld e, (hl)
    inc hl
    ld d, (hl)
_shift:
    dec a
    ret z
    srl d
    rr e
    jr _shift

; C1 to B1.
note_periods:
    dw 61156, 57724, 54484, 51426, 48540, 45815
    dw 43244, 40817, 38526, 36364, 34323, 32396
