; --- Sound -------------------------------------------------------------------
;
; The effects work like those of sound3.asm in the library.  During the game, there is no music.  Voice
; 0 is then the engine of the player, and voice 1 warns of guns: it beeps faster and faster while an enemy
; aims.  The beep gets higher if it is on the right, and lower on the left.  It is high if it is
; ahead, and low behind.

SFX_SCAN:           equ 1
SFX_DUST:           equ 2           ; More important ones come later.
SFX_ENEMY_SHOT:     equ 3
SFX_SHOT:           equ 4
SFX_WAVE:           equ 5
SFX_CLANG:          equ 6
SFX_CLEAR:          equ 7
SFX_HIT:            equ 8
SFX_BOOM:           equ 9

sfx_table:
    dw sfx_scan, sfx_dust, sfx_enemy_shot, sfx_shot, sfx_wave, sfx_clang, sfx_clear, sfx_hit, sfx_boom

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.
sfx_scan:
    db 3, 0
    dw 1100, 0
    db 0
sfx_dust:
    db 7, $1F
    dw 9000, 1200
    db 0
sfx_enemy_shot:
    db 3, $0F
    dw 3000, 1500
    db 10, $1F
    dw 9000, 900
    db 0
sfx_shot:
    db 4, $0F
    dw 2400, 1700
    db 14, $3F
    dw 12000, 1400
    db 0
sfx_wave:
    db 7, 0
    dw 5102, 0
    db 7, 0
    dw 3822, 0
    db 12, 0
    dw 3405, 0
    db 0
sfx_clang:
    db 3, 0
    dw 900, 60
    db 8, $03
    dw 1500, 140
    db 0
sfx_clear:
    db 7, 0
    dw 3822, 0
    db 7, 0
    dw 3034, 0
    db 7, 0
    dw 2551, 0
    db 14, 0
    dw 1911, 0
    db 0
sfx_hit:
    db 4, $07
    dw 1200, 900
    db 18, $3F
    dw 8000, 1800
    db 0
sfx_boom:
    db 6, $1F
    dw 5000, 1500
    db 30, $3F
    dw 14000, 1300
    db 0

; Set the pitch of the two other voices, once per picture.
sound_game:
    ld a, (demo)
    or a
    jr nz, stop_engine
    ld a, (armour)
    or a
    jr z, stop_engine
    ; The engine: faster with the speed.
    ld a, (speed)
    or a
    jp p, _forward
    neg
_forward:
    ld b, a
    add a, a
    add a, b
    ld b, a                         ; 0 to 126
    ld a, 200
    sub b
    ld (engine_period), a
    ; The gun that is closest to firing.
    ld a, (warning)
    ld (warn_direction), a
    ret

stop_engine:
    xor a
    ld (engine_period), a
    dec a
    ld (warn_direction), a
    ret

; Called by the interrupt 50 times per second.
sound_step:
    xor a
    ld (control), a
    ld a, (music_on)
    or a
    call nz, music_tick
    call sfx_tick
    ld a, (music_on)
    or a
    jr nz, _done
    ld a, (engine_period)
    or a
    jr z, _no_engine
    ld h, a
    ld a, (frame_count)
    ld l, a
    and 3
    cp 2
    jr nc, _no_engine               ; It rattles.
    ld a, l
    out (TIMER_PORT), a
    ld a, h
    out (TIMER_PORT), a
    ld hl, control
    set 0, (hl)
_no_engine:
    ld a, (warn_direction)
    cp 255
    jr z, _silent
    ld b, a
    ld hl, warn_time
    inc (hl)
    ld a, (hl)
    srl a
    srl a
    srl a
    srl a
    srl a
    neg
    add a, 9                        ; Frames from one beep to the next
    jr nc, _done
    cp 5
    jr nc, _interval
    ld a, 5
_interval:
    ld c, a
    ld hl, warn_frame
    inc (hl)
    ld a, (hl)
    cp c
    jr c, _same
    xor a
    ld (hl), a
_same:
    cp 3
    jr nc, _done
    ; The count for the timer: 4 directions of 3 frames each.
    ld c, a
    ld a, b
    add a, a
    add a, a
    add a, c
    ld hl, warn_counts
    call add_hl_a
    xor a
    out (TIMER_PORT + 1), a
    ld a, (hl)
    out (TIMER_PORT + 1), a
    ld hl, control
    set 1, (hl)
    jr _done
_silent:
    xor a
    ld (warn_time), a
    ld (warn_frame), a
_done:
    ld a, (control)
    out (CONTROL_PORT), a
    ret

; High bytes: ahead, right, behind, left
warn_counts:
    db 5, 5, 5, 0
    db 10, 7, 5, 0
    db 18, 18, 18, 0
    db 5, 7, 10, 0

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

; Play the song at HL from the start: the address of the melody, and then the bass.
play_music:
    ld (music_song), hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (music_next), de
    ld (music_bass), hl
    ld a, 1
    ld (music_frame), a
    ld (music_wait), a
    ld (music_on), a
    dec a
    ld (music_step), a
    ret

stop_music:
    xor a
    ld (music_on), a
    ret

MUSIC_SPEED:        equ 7           ; Frames per step.
REST:               equ 63

music_tick:
    ld hl, music_frame
    dec (hl)
    jr nz, _same_step
    ld (hl), MUSIC_SPEED
    ; The bass has a new note every 8 steps.
    ld hl, music_step
    ld a, (hl)
    inc (hl)
    and 7
    jr nz, _same_bass
    ld hl, (music_bass)
    ld a, (hl)
    inc hl
    ld (music_bass), hl
    cp 254                          ; Again, or the end.
    ld hl, (music_song)
    jr z, play_music
    jr nc, stop_music
    ld c, TIMER_PORT + 1
    call play_note
_same_bass:
    ld hl, music_wait
    dec (hl)
    jr nz, _same_step
    ld hl, (music_next)
    ld a, (hl)
    inc hl
    ld (music_next), hl
    ld b, a
    rlca
    rlca
    and 3
    inc a
    add a, a
    ld (music_wait), a
    ld a, b
    and 63
    ld (music_note), a
    ld c, TIMER_PORT
    call play_note
_same_step:
    ; There is a short gap after every note.
    ld a, (music_frame)
    cp 3
    ld c, 0
    jr nc, _open
    inc c
_open:
    ld hl, control
    ld a, (music_note)
    cp REST
    jr z, _bass
    ld a, (music_wait)
    cp 2
    jr nc, _lead
    bit 0, c
    jr nz, _bass
_lead:
    set 0, (hl)
_bass:
    ; The rhythm of the bass.
    dec c
    ret z
    ld a, (music_step)
    dec a
    and 7
    ld b, a
    inc b
    ld a, %01110101
_shift:
    rrca
    djnz _shift
    ret nc
    set 1, (hl)
    ret

; Set the timer at port C to note A.
play_note:
    call note_period
    out (c), e
    out (c), d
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
