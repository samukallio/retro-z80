; --- Sound -------------------------------------------------------------------
;
; The music has two voices, melody and bass.  The third one is for the effects, and for the
; engine when there is none.  This is a small relative of sound3.asm in the library, and plays
; the same songs, but without chords.

V_NEXT:             equ 0           ; Address of the next byte
V_WAIT:             equ 2           ; Steps until then
V_LENGTH:           equ 3
V_SIZE:             equ 4

; Every effect is a list of parts: frames, mask for noise, change of the upper byte of the timer
; count per frame, and the timer count.  0 = end.  More important ones come later.
sfx_data:
SFX_SKID:           equ $ - sfx_data
    db 4, 1, 0
    dw 1250
    db 0
SFX_PASS:           equ $ - sfx_data
    db 12, 7, 2
    dw 3000
    db 0
SFX_SELECT:         equ $ - sfx_data
SFX_TICK:           equ $ - sfx_data
    db 3, 0, 0
    dw 1136
    db 0
SFX_COUNT:          equ $ - sfx_data
    db 10, 0, 0
    dw 4545
    db 0
SFX_GO:             equ $ - sfx_data
    db 30, 0, 0
    dw 2273
    db 0
SFX_BUMP:           equ $ - sfx_data
    db 9, $1F, 7
    dw 9000
    db 0
SFX_CHECKPOINT:     equ $ - sfx_data
    db 8, 0, 0
    dw 1517
    db 20, 0, 0
    dw 956
    db 0
SFX_CRASH:          equ $ - sfx_data
    db 40, $3F, 3
    dw 3000
    db 0

; Start the effect A, unless a more important one is playing.
play_sfx:
    ld hl, sfx_number
    ld e, a
    ld a, (sfx_left)
    or a
    jr z, _start
    ld a, e
    cp (hl)
    ret c
_start:
    ld (hl), e
    xor a
    ld (sfx_left), a                ; The interrupt must not see a mixture of two effects.
    ld d, a
    ld hl, sfx_data
    add hl, de
    ld (sfx_next), hl
    inc a
    ld (sfx_left), a
    ret

; Play the song HL.
play_music:
    call stop_music
    ld a, (hl)
    inc hl
    ld (music_speed), a
    ld de, voices
    call _voice
    call _voice
    ld a, 1
    ld (music_frame), a
    ld (music_on), a
    ret
_voice:
    ldi
    ldi
    ld a, 1
    ld (de), a                      ; V_WAIT
    inc de
    inc de
    ret

stop_music:
    xor a
    ld (music_on), a
    ld (music_bits), a
    ret

; Called by the interrupt 50 times per second.
sound_tick:
    ld a, (music_on)
    or a
    jr z, _effects
    ld hl, music_frame
    dec (hl)
    jr nz, _same_step
    ld a, (music_speed)
    ld (hl), a
    ld ix, voices
    ld c, TIMER_PORT
    call next_note
    inc c
    ld de, V_SIZE
    add ix, de
    call next_note
_same_step:
    ld a, (music_frame)
    cp 3
    ld a, (music_bits)
    jr nc, _effects
    and 1                           ; The bass is short.
_effects:
    ld c, a
    ld hl, sfx_left
    ld a, (hl)
    or a
    jr z, _engine
    dec (hl)
    jr nz, _go_on
    ld hl, (sfx_next)
    ld a, (hl)
    or a
    jr z, _engine
    ld (sfx_left), a
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (sfx_noise), de
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (sfx_next), hl
    ex de, hl
    jr _play
_go_on:
    ld hl, (sfx_period)
    ld a, (sfx_noise + 1)
    add a, h
    ld h, a
_play:
    ld (sfx_period), hl
    ld a, (sfx_noise)
    ld b, a
    ld a, r
    xor l
    and b
    xor h
    jr _tone
_engine:
    ; The pitch goes up with the speed, and a little down again in every gear.
    ld a, (engine_on)
    or a
    jr z, _done
    ld hl, (speed)
    add hl, hl
    ld a, h
    and $E0
    rrca
    rrca
    rrca                            ; Gear * 4
    ld b, a
    add a, a
    add a, b
    ld b, a
    ld a, h
    and $1F
    add a, b
    cpl
    add a, 109
    ld b, a
    ld a, (frame_count)
    and 3
    ld a, b
    jr nz, _tone
    add a, 9                        ; A little rough
_tone:
    ld h, a
    ld a, l
    out (TIMER_PORT + 2), a
    ld a, h
    out (TIMER_PORT + 2), a
    set 2, c
_done:
    ld a, c
    out (CONTROL_PORT), a
    ret

; The voice IX, which uses the timer C.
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
    jr z, _rest
    sub $60
    cp $20
    jr c, _length
    jp nz, stop_music               ; End of the song
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    jr _read
_length:
    ld (ix + V_LENGTH), a
    jr _read
_note:
    push hl
    ld hl, note_periods
    ld b, 0
_octave:
    inc b
    sub 12
    jr nc, _octave
    add a, 12
    add a, a
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    jr _shifted
_halve:
    srl d
    rr e
_shifted:
    djnz _halve
    out (c), e
    out (c), d
    ld a, c
    sub TIMER_PORT - 1              ; Bit of this voice
    ld hl, music_bits
    or (hl)
    ld (hl), a
    pop hl
    jr _wait
_rest:
    ld a, c
    sub TIMER_PORT - 1
    cpl
    ld b, a
    ld a, (music_bits)
    and b
    ld (music_bits), a
_wait:
    ld (ix + V_NEXT), l
    ld (ix + V_NEXT + 1), h
    ld a, (ix + V_LENGTH)
    ld (ix + V_WAIT), a
    ret

; C1 to B1
note_periods:
    dw 61156, 57724, 54484, 51426, 48540, 45815
    dw 43244, 40817, 38526, 36364, 34323, 32396
