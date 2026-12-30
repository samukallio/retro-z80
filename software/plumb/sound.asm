; --- Sound -------------------------------------------------------------------
;
; Voices 0 and 1 play the music, voice 2 the sound effects.

SFX_JUMP:           equ 0
SFX_SHOOT:          equ 1
SFX_EMPTY:          equ 2
SFX_BREAK:          equ 3
SFX_HIT:            equ 4
SFX_KILL:           equ 5
SFX_STOMP:          equ 6
SFX_GEM:            equ 7
SFX_HURT:           equ 8
SFX_BANK:           equ 9
SFX_NOVA:           equ 10
SFX_ESHOT:          equ 11
SFX_LAND:           equ 12

; Priority and length in frames, noise mask, timer count, change per frame.
sfx_data:
    db $08, $00
    dw 5000, -400
    db $06, $1F
    dw 2500, 900
    db $02, $00
    dw 1200, 0
    db $18, $3F
    dw 6000, 1200
    db $13, $00
    dw 1800, 300
    db $2A, $1F
    dw 3000, 1500
    db $3A, $00
    dw 9000, -800
    db $15, $00
    dw 1400, -120
    db $6E, $3F
    dw 9000, 1700
    db $4C, $00
    dw 3200, -190
    db $7F, $7F
    dw 4000, 2500
    db $16, $00
    dw 3000, 500
    db $03, $1F
    dw 12000, 3000

; Start sound effect A, unless a more important one is playing.
play_sfx:
    push hl
    push de
    ld e, a
    add a, a
    add a, e
    add a, a
    ld e, a
    ld d, 0
    ld hl, sfx_data
    add hl, de
    ld d, (hl)
    ld a, (sfx_time)
    or a
    jr z, _start
    ld a, (sfx_priority)
    ld e, a
    ld a, d
    and $70
    cp e
    jr c, _done
_start:
    ; The interrupt must not see a mixture of two effects.
    xor a
    ld (sfx_time), a
    ld a, d
    and $70
    ld (sfx_priority), a
    inc hl
    ld a, (hl)
    ld (sfx_noise), a
    inc hl
    ld e, (hl)
    inc hl
    ld a, (hl)
    ld (sfx_period+1), a
    ld a, e
    ld (sfx_period), a
    inc hl
    ld e, (hl)
    inc hl
    ld a, (hl)
    ld (sfx_delta+1), a
    ld a, e
    ld (sfx_delta), a
    ld a, d
    and $0F
    ld (sfx_time), a
_done:
    pop de
    pop hl
    ret

; Called by the interrupt 50 times per second.  May use AF, BC, DE and HL.
sound_tick:
    ld a, (control)
    ld c, a
    ld a, (sfx_time)
    or a
    jr z, _quiet
    dec a
    ld (sfx_time), a
    ld hl, (sfx_period)
    ld de, (sfx_delta)
    add hl, de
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
    set 2, c
    jr _music
_quiet:
    res 2, c
_music:
    ld a, (music_on)
    or a
    jr z, _no_music
    call music_tick
    jr _output
_no_music:
    ld a, c
    and 4
    ld c, a
_output:
    ld a, c
    ld (control), a
    out (CONTROL_PORT), a
    ret

; Play the song at HL from the start, or stop if HL = 0.
play_music:
    xor a
    ld (music_on), a
    ld (music_step), a
    ld (music_bar), a
    ld a, h
    or l
    ret z
    ld (music_song), hl
    ld a, 1
    ld (music_wait), a
    ld (music_on), a
    ret

; Advance the song by one frame.  C = control register.
music_tick:
    ; End the notes that have been playing for long enough.
    ld hl, music_gate
    call count_down
    jr nz, _bass_on
    res 0, c
_bass_on:
    inc hl
    call count_down
    jr nz, _lead_on
    res 1, c
_lead_on:
    ld hl, music_wait
    dec (hl)
    ret nz
    ld de, (music_song)
    ld a, (de)
    ld (hl), a
    ; Chord of this bar.
    inc de
    ld a, (music_bar)
    ld l, a
    ld h, 0
    add hl, de
    ld b, (hl)
    ; Bass.
    ld a, (music_step)
    ld l, a
    ld h, 0
    add hl, de
    ld de, 8
    add hl, de
    ld a, (hl)
    inc a
    jr z, _no_bass
    dec a
    add a, b
    push hl
    ld de, music_gate
    ld h, TIMER_PORT
    ld l, 5
    set 0, c
    call _play
    pop hl
_no_bass:
    ; Melody in the second half, if there is one, or arpeggio.
    ld de, 16
    add hl, de
    ld a, (music_bar)
    sub 4
    jr c, _arpeggio
    push hl
    ld hl, (music_song)
    ld de, 41
    add hl, de
    ld d, a
    ld a, (hl)
    or a
    jr nz, _melody
    pop hl
    jr _arpeggio
_melody:
    pop af
    ld a, d
    rrca
    rrca
    rrca
    rrca
    ld b, a
    ld a, (music_step)
    or b
    inc a
    ld e, a
    ld d, 0
    add hl, de
    ld b, 0
    jr _lead
_arpeggio:
_lead:
    ld a, (hl)
    inc a
    jr z, _no_lead
    dec a
    add a, b
    ld de, music_gate + 1
    ld h, TIMER_PORT + 1
    ld l, 8
    set 1, c
    call _play
_no_lead:
    ld hl, music_step
    ld a, (hl)
    inc a
    and 15
    ld (hl), a
    ret nz
    ld hl, music_bar
    ld a, (hl)
    inc a
    and 7
    ld (hl), a
    ret

; Play note A on port H for L frames.  DE = gate counter of the voice.
_play:
    push bc
    push af
    ld a, l
    ld (de), a
    ld c, h
    pop af
    ; Split it into octave and note.
    ld b, 1
_octave:
    sub 12
    jr c, _found
    inc b
    jr _octave
_found:
    add a, 12
    add a, a
    ld e, a
    ld d, 0
    ld hl, note_periods
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    jr _shift
_halve:
    srl d
    rr e
_shift:
    djnz _halve
    out (c), e
    out (c), d
    pop bc
    ret

; Timer counts for C1 to B1.
note_periods:
    dw 61156, 57724, 54484, 51426, 48540, 45815
    dw 43244, 40817, 38526, 36364, 34323, 32396
