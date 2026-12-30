SOUND_ROM_BASE:         equ $
SOUND_RAM_BASE:         equ GAME_RAM_BASE

; Timer counts for the fundamental frequencies.  These divide evenly by many
; small numbers, so that the harmonics are (almost) exact.
SOUND_108HZ:            equ 18480
SOUND_96HZ:             equ 20790
SOUND_72HZ:             equ 27720
SOUND_36HZ:             equ 55440

; --- RAM ---------------------------------------------------------------------

org SOUND_RAM_BASE

sound_cursor:           ds 2    ; Next byte in the score.
sound_base:             ds 2    ; Timer count of the fundamental frequency.
sound_duration:         ds 1    ; Length of the current step in frames.
sound_control:          ds 1    ; Voices that are on in the current step.
sound_harmonics:        ds 3    ; Harmonic played by each voice (0 = off).

; --- Score -------------------------------------------------------------------

org SOUND_ROM_BASE

; The score is a sequence of steps:
;
;   db <duration in frames>, <harmonic for voice 1>, <voice 2>, <voice 3>
;
; A duration of 0 starts a new section, or ends the score if the text is 0:
;
;   db 0
;   dw <text>, <timer count of the fundamental>
;
sound_score:
    ; Climb up the harmonic series, first alone and then against a constant tone.
    db 0
    dw sound_text_series, SOUND_108HZ
    db 20,  1, 0, 0
    db 20,  2, 0, 0
    db 20,  3, 0, 0
    db 20,  4, 0, 0
    db 20,  5, 0, 0
    db 20,  6, 0, 0
    db 20,  7, 0, 0
    db 40,  8, 0, 0
    db 0
    dw sound_text_drone, SOUND_108HZ
    db 50,  1, 0, 0
    db 20,  1, 2, 0
    db 20,  1, 3, 0
    db 20,  1, 4, 0
    db 20,  1, 5, 0
    db 20,  1, 6, 0
    db 20,  1, 7, 0
    db 20,  1, 8, 0
    db 20,  1, 9, 0
    db 20,  1, 10, 0
    db 20,  1, 11, 0
    db 20,  1, 12, 0
    db 20,  1, 13, 0
    db 20,  1, 14, 0
    db 20,  1, 15, 0
    db 50,  1, 16, 0
    db 25,  0, 0, 0

    ; Add harmonics on top of each other.
    db 0
    dw sound_text_stack, SOUND_108HZ
    db 50,  1, 0, 0
    db 50,  1, 2, 0
    db 75,  1, 2, 3
    db 75,  1, 3, 5
    db 75,  1, 2, 4
    db 25,  0, 0, 0

    ; Chords are harmonics of a common fundamental that is not played itself.
    db 0
    dw sound_text_major, SOUND_72HZ
    db 25,  4, 0, 0
    db 25,  4, 5, 0
    db 100, 4, 5, 6
    db 25,  0, 0, 0
    db 0
    dw sound_text_seventh, SOUND_72HZ
    db 25,  4, 0, 0
    db 25,  4, 6, 0
    db 100, 4, 6, 7
    db 25,  0, 0, 0
    db 0
    dw sound_text_minor, SOUND_36HZ
    db 25,  10, 0, 0
    db 25,  10, 12, 0
    db 100, 10, 12, 15
    db 25,  0, 0, 0

    ; I - IV - V - I, with the chords inverted to keep the voices close.
    db 0
    dw sound_text_cadence, SOUND_72HZ
    db 50,  4, 5, 6
    db 0
    dw sound_text_cadence, SOUND_96HZ
    db 50,  3, 4, 5
    db 0
    dw sound_text_cadence, SOUND_108HZ
    db 50,  3, 4, 5
    db 0
    dw sound_text_cadence, SOUND_72HZ
    db 100, 4, 5, 6
    db 100, 0, 0, 0
    db 0
    dw 0

; All section names have the same length, so that they replace each other.
sound_text_title:       db "SOUND TEST", 0
sound_text_voice1:      db "VOICE 1  HARMONIC", 0
sound_text_voice2:      db "VOICE 2  HARMONIC", 0
sound_text_voice3:      db "VOICE 3  HARMONIC", 0
sound_text_series:      db "HARMONIC SERIES     ", 0
sound_text_drone:       db "SERIES OVER A DRONE ", 0
sound_text_stack:       db "STACKED HARMONICS   ", 0
sound_text_major:       db "MAJOR CHORD  4 5 6  ", 0
sound_text_seventh:     db "SEVENTH      4 6 7  ", 0
sound_text_minor:       db "MINOR CHORD 10 12 15", 0
sound_text_cadence:     db "CHORD PROGRESSION   ", 0

; --- Program -----------------------------------------------------------------

;
;   Set the frequency of a voice, and mark it as being on.
;
;   Inputs:
;       A   Harmonic to play (0 = off).
;       B   Voice (0-2).
;
;   Destroys:
;       AF, C, DE, HL
;
sound_set_voice:
    or a
    ret z

    ; HL = sound_base / A, rounded to the nearest integer.
    push bc
    ld e, a
    ld c, a
    srl c
    ld b, 0
    ld hl, (sound_base)
    add hl, bc
    xor a
    ld b, 16
_divide:
    add hl, hl
    rla
    cp e
    jr c, _next
    sub e
    inc l
_next:
    djnz _divide
    pop bc

    ld a, b
    add a, TIMER_PORT
    ld c, a
    out (c), l
    out (c), h

    ; Set the bit corresponding to the voice.
    push bc
    inc b
    xor a
    scf
_shift:
    rla
    djnz _shift
    ld hl, sound_control
    or (hl)
    ld (hl), a
    pop bc
    ret

;
;   Draw the harmonic number of a voice.
;
;   Inputs:
;       A   Harmonic (0-19, 0 = off).
;       H   Row.
;
;   Destroys:
;       AF, BC, L, IX
;
sound_draw_harmonic:
    ld bc, '  '
    or a
    jr z, _draw
    sub 10
    jr c, _one_digit
    ld b, '1'
    add a, '0'
    ld c, a
    jr _draw
_one_digit:
    add a, 10 + '0'
    ld c, a
_draw:
    ld l, 24
    ld a, b
    call draw_character
    inc l
    ld a, c
    call draw_character
    ret

;
;   Main program.
;
sound_main:
    call clear_screen
    call wait_for_vblank
    ld de, sound_text_title
    ld hl, $080B
    call draw_text
    ld de, sound_text_voice1
    ld hl, $1006
    call draw_text
    ld de, sound_text_voice2
    ld hl, $1206
    call draw_text
    ld de, sound_text_voice3
    ld hl, $1406
    call draw_text
    ld a, (VRAM_BASE)

_restart:
    ld hl, sound_score
    ld (sound_cursor), hl

_step:
    call wait_for_vblank
_read:
    ld hl, (sound_cursor)
    ld a, (hl)
    inc hl
    or a
    jr z, _section

    ; Read the step.
    ld (sound_duration), a
    ld de, sound_harmonics
    ld bc, 3
    ldir
    ld (sound_cursor), hl

    ; Set the frequencies first, and then turn all voices on at the same time.
    xor a
    ld (sound_control), a
    ld b, a
    ld a, (sound_harmonics+0)
    call sound_set_voice
    inc b
    ld a, (sound_harmonics+1)
    call sound_set_voice
    inc b
    ld a, (sound_harmonics+2)
    call sound_set_voice
    ld a, (sound_control)
    out (CONTROL_PORT), a

    ld h, $10
    ld a, (sound_harmonics+0)
    call sound_draw_harmonic
    ld h, $12
    ld a, (sound_harmonics+1)
    call sound_draw_harmonic
    ld h, $14
    ld a, (sound_harmonics+2)
    call sound_draw_harmonic

    ; Accessing the VRAM moves the start of the screen, so reset it.  All of the
    ; drawing is done during vertical blanking.
    ld a, (VRAM_BASE)

    ; The start of the next step waits for the last frame.
    ld a, (sound_duration)
    dec a
    jr z, _step
    ld b, a
_wait:
    call wait_for_vblank
    djnz _wait
    jr _step

_section:
    ; Read the text and the fundamental frequency.
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld a, d
    or e
    jr z, _restart
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld (sound_base), bc
    ld (sound_cursor), hl
    ld hl, $0C06
    call draw_text
    jr _read
