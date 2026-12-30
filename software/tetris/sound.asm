; --- Sound -------------------------------------------------------------------
;
; Three voices play the music: melody, bass, and chords as fast arpeggios.  Sound effects
; take the place of the chords.
;
; A voice of a song is a sequence of bytes:
;   $00-$5F     note, in semitones above C1
;   $60         rest
;   $61-$7F     length of the following notes, in steps
;   $80         start again, followed by the address
;   $81         end of the song
;   $C0-$C4     kind of the following chords

V_NEXT:             equ 0           ; Address of the next byte.
V_WAIT:             equ 2           ; Steps until then.
V_LENGTH:           equ 3
V_GATE:             equ 4           ; Frames until the note ends.
V_AGE:              equ 5           ; Frames since it started.
V_PERIOD:           equ 6
V_NOTE:             equ 8
V_CHORD:            equ 9
V_SIZE:             equ 10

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

; Start sound effect A, unless a more important one is playing.
play_sfx:
    push hl
    push de
    ld e, a
    ld a, (demo)
    or a
    jr nz, _done
    ld a, (sfx_left)
    or a
    jr z, _start
    ld a, (sfx_number)
    cp e
    jr z, _start
    jr nc, _done
_start:
    ; The interrupt must not see a mixture of two effects.
    xor a
    ld (sfx_left), a
    ld a, e
    ld (sfx_number), a
    ld d, 0
    ld hl, sfx_table - 2
    add hl, de
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld (sfx_next), hl
    ld hl, 0
    ld (sfx_change), hl
    ld a, 1
    ld (sfx_left), a
_done:
    pop de
    pop hl
    ret

; Play the song at HL from the start.
play_music:
    xor a
    ld (music_on), a
    ld a, (hl)
    ld (music_speed), a
    inc hl
    ld de, voices
    ld b, 3
_voice:
    push bc
    ldi
    ldi
    ld a, 1
    ld (de), a                      ; V_WAIT
    ld b, V_SIZE - 3
    xor a
_clear:
    inc de
    ld (de), a
    djnz _clear
    inc de
    pop bc
    djnz _voice
    xor a
    ld (music_fast), a
    inc a
    ld (music_frame), a
    ld (music_on), a
    ret

stop_music:
    xor a
    ld (music_on), a
    ret

; Called by the interrupt 50 times per second.  May use everything except for IY and the
; second register set.
sound_tick:
    xor a
    ld (control), a
    ld a, (music_on)
    or a
    call nz, music_tick
    call sfx_tick
    ld a, (control)
    out (CONTROL_PORT), a
    ret

sfx_tick:
    ld hl, sfx_left
    ld a, (hl)
    or a
    ret z
    dec (hl)
    jr nz, _go_on
    ; Next part.
    ld hl, (sfx_next)
    ld a, (hl)
    or a
    ret z
    ld (sfx_left), a
    inc hl
    ld a, (hl)
    ld (sfx_noise), a
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld (sfx_next), hl
    ld (sfx_change), bc
    ex de, hl
    jr _play
_go_on:
    ld hl, (sfx_period)
    ld de, (sfx_change)
    add hl, de
_play:
    ld (sfx_period), hl
    ld a, (sfx_noise)
    or a
    jr z, _tone
    ld b, a
    ld a, r
    xor l
    and b
    xor h
    ld h, a
_tone:
    ld a, l
    out (TIMER_PORT + 2), a
    ld a, h
    out (TIMER_PORT + 2), a
    ld hl, control
    set 2, (hl)
    ret

music_tick:
    ; Next step.
    ld hl, music_frame
    dec (hl)
    jr nz, _same_step
    ld a, (music_fast)
    ld b, a
    ld a, (music_speed)
    sub b
    ld (hl), a
    ld ix, voices
    ld c, TIMER_PORT
_voice:
    dec (ix + V_WAIT)
    call z, next_note
    ld de, V_SIZE
    add ix, de
    inc c
    ld a, c
    cp TIMER_PORT + 3
    jr nz, _voice
_same_step:
    ld ix, voices
    ld bc, $0100 + TIMER_PORT       ; B = bit in the control register.
_gate:
    ld a, (ix + V_GATE)
    or a
    jr z, _silent
    dec (ix + V_GATE)
    ld hl, control
    ld a, (hl)
    or b
    ld (hl), a
    inc (ix + V_AGE)
_silent:
    ld de, V_SIZE
    add ix, de
    inc c
    sla b
    bit 3, b
    jr z, _gate
    ; Chords: one note after the other.
    ld ix, voices + 2 * V_SIZE
    ld a, (ix + V_GATE)
    or a
    jr z, _vibrato
    ld a, (sfx_left)
    or a
    jr nz, _vibrato
    ld a, (ix + V_AGE)
_modulo:
    sub 3
    jr nc, _modulo
    add a, 3
    ld b, a
    ld a, (ix + V_CHORD)
    ld c, a
    add a, a
    add a, c
    add a, b
    ld hl, chord_notes
    call add_hl_a
    ld a, (ix + V_NOTE)
    add a, (hl)
    call note_period
    ld c, TIMER_PORT + 2
    out (c), e
    out (c), d
_vibrato:
    ; Long notes of the melody.
    ld ix, voices
    ld a, (ix + V_GATE)
    or a
    ret z
    ld a, (ix + V_AGE)
    cp 14
    ret c
    rra
    ret c
    ; Up and down by period / 128.
    ld l, (ix + V_PERIOD)
    ld h, (ix + V_PERIOD + 1)
    ld e, l
    ld d, h
    ld b, h
    sla e
    rl b
    ld c, b
    ld b, 0
    rra
    jr c, _write
    rra
    jr c, _down
    add hl, bc
    jr _write
_down:
    or a
    sbc hl, bc
_write:
    ld c, TIMER_PORT
    out (c), l
    out (c), h
    ret

chord_notes:
    db 0, 0, 0
    db 0, 4, 7
    db 0, 3, 7
    db 0, 4, 10
    db 0, 3, 6

; Read the voice at IX up to the next note, and play it on port C.
next_note:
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
    jr z, _again
    sub $60
    jr c, _stop
    ld (ix + V_CHORD), a
    jr _read
_length:
    ld (ix + V_LENGTH), a
    jr _read
_again:
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    jr _read
_stop:
    pop hl                          ; Leave music_tick as well.
    xor a
    ld (music_on), a
    ld (control), a
    ret
_rest:
    ld (ix + V_GATE), 0
    jr _wait
_note:
    push hl
    ld (ix + V_NOTE), a
    call note_period
    out (c), e
    out (c), d
    ld (ix + V_PERIOD), e
    ld (ix + V_PERIOD + 1), d
    ld (ix + V_AGE), 0
    ; Length in frames, less a short gap.
    ld a, (music_speed)
    ld b, (ix + V_LENGTH)
    ld e, a
    xor a
_multiply:
    add a, e
    djnz _multiply
    dec a
    dec a
    ld e, a
    ; The bass and the chords are short.
    ld hl, note_lengths - TIMER_PORT
    add hl, bc
    ld a, (hl)
    cp e
    jr c, _gate
    ld a, e
_gate:
    ld (ix + V_GATE), a
    pop hl
_wait:
    ld a, (ix + V_LENGTH)
    ld (ix + V_WAIT), a
    ld (ix + V_NEXT), l
    ld (ix + V_NEXT + 1), h
    ret

note_lengths:
    db 255, 9, 7

; DE = timer count of note A.  Changes HL and AF.
note_period:
    ld hl, note_periods
    ld e, 255
_octave:
    inc e
    sub 12
    jr nc, _octave
    add a, 12
    add a, a
    call add_hl_a
    ld a, e
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc a
    jr _shifted
_halve:
    srl d
    rr e
_shifted:
    dec a
    jr nz, _halve
    ret

; C1 to B1.
note_periods:
    dw 61156, 57724, 54484, 51426, 48540, 45815
    dw 43244, 40817, 38526, 36364, 34323, 32396
