; --- Title -------------------------------------------------------------------

BALLS_PER_GAME:     equ 3
RECORD_COUNT:       equ 5
RECORD_SIZE:        equ 7           ; 3 letters and the score.
RECORD_BYTES:       equ RECORD_COUNT * RECORD_SIZE

; The camera wanders over the table, and the status line shows several texts.
title:
    ld sp, STACK_TOP
    call undraw_balls
    call clear_balls
    call reset_well
    ld hl, 0
    ld (title_time), hl
    ld hl, (info_song)
    call play_music
_loop:
    ld hl, (title_time)
    ld a, l
    and 127
    call z, title_text
    ld hl, (title_time)
    inc hl
    ld (title_time), hl
    ; Down and up again.
    srl h
    rr l
    ld a, h
    and 1
    ld h, 0
    ld a, l
    jr z, _downwards
    cpl
_downwards:
    ld l, a
    ld (camera_target), hl
    ; Lights
    ld a, (ticks)
    rrca
    rrca
    ld c, a
    ld hl, light_want
    ld b, LIGHT_COUNT - 5
_light:
    ld a, c
    inc c
    and 6
    ld (hl), 1
    jr z, _on
    ld (hl), 0
_on:
    inc hl
    djnz _light
    call show_frame
    call random
    call read_input
    ld a, (input_pressed)
    ld c, a
    and 1 << BTN_A | 1 << BTN_START
    jp nz, start_game
    ld a, c
    and 1 << BTN_UP | 1 << BTN_DOWN
    jr nz, _table
    ld hl, players
    bit BTN_LEFT, c
    jr nz, _less
    bit BTN_RIGHT, c
    jr z, _loop
    inc (hl)
    inc (hl)
_less:
    dec (hl)
    ld a, (hl)
    dec a
    and 3
    inc a
    ld (hl), a
    ld a, SFX_LANE
    call play_sfx
    ld hl, 3 * 128                  ; Show the number of players.
    ld (title_time), hl
    jr _loop
_table:
    ; The other table.
    ld a, SFX_BANK
    call play_sfx
    call stop_music
    ld a, (table_number)
    xor 1
    call load_table
    ld hl, (info_song)
    call play_music
    ld hl, 128                      ; Show its name.
    ld (title_time), hl
    jp _loop

; Text number title_time / 128, 0 to 15: the title, the table, how to start, the players, 5 records and
; 7 hints.
title_text:
    add hl, hl
    ld a, h
    and 15
    ld de, text_title
    jp z, show_text
    dec a
    jr z, _table
    dec a
    ld de, text_start
    jp z, show_text
    dec a
    jr z, _players
    dec a
    cp RECORD_COUNT
    jr c, _record
    ; Hints
    sub RECORD_COUNT
    add a, a
    ld hl, hints_0
    ld c, a
    ld a, (table_number)
    or a
    jr z, _hint
    ld hl, hints_1
_hint:
    ld a, c
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    jp show_text
_table:
    ld de, text_table_0
    ld a, (table_number)
    or a
    jp z, show_text
    ld de, text_table_1
    jp show_text
_record:
    push af
    call clear_info
    pop af
    push af
    ld c, 12
    inc a
    call print_digit
    pop af
    ld b, a
    ld hl, (records_start)
    ld de, RECORD_SIZE
    inc b
    jr _find
_next:
    add hl, de
_find:
    djnz _next
    ld c, 15
    ld b, 3
_name:
    ld a, (hl)
    inc hl
    call print_char
    djnz _name
    ld c, 20
    jp print_score
_players:
    call clear_info
    ld de, text_players
    ld c, 15
    call print
    ld a, (players)
    call print_digit
    ld de, text_players2
    jp print

text_title:
    db "PERIGEE", 0
text_start:
    db "PRESS A TO START", 0
text_players:
    db "PLAYERS < ", 0
text_players2:
    db " >", 0
text_table_0:
    db "TABLE: SOLAR SYSTEM", 0
text_table_1:
    db "TABLE: EVENT HORIZON", 0

; Up to 20 characters
hints_0:
    dw _1, _2, _3, _4, _5, _6, _7
_1: db "SHOOT UP THE SIDES", 0
_2: db "TO TRAVEL TO PLANETS", 0
_3: db "INLANES COUNT TWICE", 0
_4: db "HIT ALL SIX TARGETS", 0
_5: db "THEN ENTER THE HOLE", 0
_6: db "FOR MULTIBALL", 0
_7: db "UP/DOWN: OTHER TABLE", 0
hints_1:
    dw _1, _2, _3, _4, _5, _6, _7
_1: db "CIRCLE THE HOLE", 0
_2: db "TO REACH LIGHT SPEED", 0
_3: db "TARGETS SPELL ESCAPE", 0
_4: db "ORBITS ADD A LETTER", 0
_5: db "THEN FALL INTO IT", 0
_6: db "HIT THE SATELLITE", 0
_7: db "UP/DOWN: OTHER TABLE", 0

clear_balls:
    xor a
    ld (ball1 + B_STATE), a
    ld (ball1 + B_SIZE + B_STATE), a
    ld (ball1 + 2 * B_SIZE + B_STATE), a
    ret

; --- Game --------------------------------------------------------------------

start_game:
    ld hl, player_data
    ld de, player_data + 1
    ld bc, PLAYER_SIZE * 4 - 1
    ld (hl), 0
    ldir
    xor a
_player:
    ld (player), a
    call load_player
_turn:
    ld hl, extra_balls
    ld a, (hl)
    or a
    jr z, _next_ball
    dec (hl)
    jr _play
_next_ball:
    ld hl, ball_number
    inc (hl)
_play:
    call play_ball
    ld a, (extra_balls)
    or a
    jr nz, _turn
    call save_player
    ld hl, players
    ld a, (player)
    inc a
    cp (hl)
    jr c, _player
    ld a, (ball_number)
    cp BALLS_PER_GAME
    ld a, 0
    jr c, _player
    ; The end.
    ld hl, song_over
    call play_music
    ld de, text_over
    call show_text
    ld b, 160
    call wait_frames
    xor a
_result:
    ld (player), a
    call load_player
    call enter_record
    ld hl, players
    ld a, (player)
    inc a
    cp (hl)
    jr c, _result
    jp title

; HL = data of the current player
player_address:
    ld hl, player_data
    ld a, (player)
    ld b, a
    inc b
    ld de, PLAYER_SIZE
    jr _go
_next:
    add hl, de
_go:
    djnz _next
    ld de, player_vars
    ld bc, PLAYER_SIZE
    ret

load_player:
    call player_address
    ldir
    ld a, 1
    ld (score_dirty), a
    ld (info_dirty), a
    jp sync_targets

save_player:
    call player_address
    ex de, hl
    ldir
    ret

; Play one ball, until it is lost.
play_ball:
    ld hl, lanes
    ld de, lanes + 1
    ld bc, plunger - lanes
    ld (hl), 0
    ldir
    ld a, 1
    ld (factor), a
    ld (saver), a
    ld (info_dirty), a
    ld a, $10
    ld (bumper_value), a
    xor a
    ld (message_time), a
    call random
    and 3
    jr nz, _skill
    inc a
_skill:
    add a, EV_LANE - 1
    ld b, a
    ld a, (table_number)
    or a
    ld a, b
    jr z, _lane
    ld a, SKILL_FRAMES
_lane:
    ld (skill), a
    call reset_well
    ; A complete bank can still be down from the last ball.
    ld a, (targets)
    cp 63
    jr nz, _targets
    ld a, 1
    ld (bank_time), a
_targets:
    call new_ball
    ld a, (music_on)
    or a
    ld hl, (info_song)
    call z, play_music
_frame:
    call game_frame
    ld a, (input_pressed)
    bit BTN_START, a
    call nz, pause
    ld a, (balls)
    ld hl, launches
    or (hl)
    jr nz, _frame
    ; The bonus, one after the other.
    xor a
    ld (flip_held), a
    ld (flip_pos), a
    ld (flip_pos + 1), a
    ld b, 30
    call wait_frames
    ld a, (tilted)
    or a
    ret nz
    call clear_info
    ld c, 14
    ld de, text_bonus
    call print
    ld a, (factor)
    call print_digit
_count:
    ld a, (bonus)
    ld c, 20
    call print_bcd
    ld b, 4
    call wait_frames
    ld hl, bonus
    ld a, (hl)
    or a
    jr z, _counted
    sub 1
    daa
    ld (hl), a
    ld a, (factor)
    ld e, a
    ld d, 0
    call add_thousands
    ld a, SFX_COUNT
    call play_sfx
    jr _count
_counted:
    ld b, 50

; B frames without a ball.
wait_frames:
    push bc
    call undraw_balls
    call read_input
    call set_lights
    call show_frame
    pop bc
    djnz wait_frames
    ret

text_bonus:
    db "BONUS    X ", 0
text_over:
    db "GAME OVER", 0
text_pause:
    db "PAUSED - B QUITS", 0

pause:
    ld a, (music_on)
    push af
    call stop_music
    ld de, text_pause
    call show_text
_wait:
    call undraw_balls
    call read_input
    call show_frame
    ld a, (input_pressed)
    bit BTN_B, a
    jp nz, title
    and 1 << BTN_START | 1 << BTN_A
    jr z, _wait
    pop af
    ld (music_on), a
    xor a
    ld (message_time), a
    inc a
    ld (info_dirty), a
    ret

; --- Records -----------------------------------------------------------------
;
; They survive a reset, but not turning off the power, so there is a check sum behind them.

check_records:
    ld hl, RECORDS + RECORD_BYTES + 1
    ld de, first_records_1
    call _check
    ld hl, RECORDS
    ld de, first_records_0
_check:
    push hl
    call sum_records
    cp (hl)
    pop hl
    ret z
    push hl
    ex de, hl
    ld bc, RECORD_BYTES
    ldir
    pop hl

; Write the check sum of the records at HL.
sign_records:
    call sum_records
    ld (hl), a
    ret

; A = check sum of the records at HL.  Goes to the place where it is.
sum_records:
    ld bc, RECORD_BYTES * 256 + $5A
_add:
    ld a, (hl)
    xor c
    rlca
    add a, 7
    ld c, a
    inc hl
    djnz _add
    ret

first_records_0:
    db "SUN", $00, $00, $10, $00
    db "JUP", $00, $00, $05, $00
    db "SAT", $00, $50, $02, $00
    db "MAR", $00, $00, $01, $00
    db "ION", $00, $50, $00, $00
first_records_1:
    db "SGR", $00, $00, $10, $00
    db "CYG", $00, $00, $05, $00
    db "LMC", $00, $50, $02, $00
    db "VEL", $00, $00, $01, $00
    db "NGC", $00, $50, $00, $00

; If the score is good enough, ask for the name and put it into the list.
enter_record:
    ld hl, (records_start)
    inc hl
    inc hl
    inc hl
    ld b, RECORD_COUNT
_find:
    push hl
    ld de, score
    ld c, 4
    or a
_compare:
    ld a, (de)                      ; Carry if the score is lower.
    sbc a, (hl)
    inc hl
    inc de
    dec c
    jr nz, _compare
    pop hl
    jr nc, _found
    ld de, RECORD_SIZE
    add hl, de
    djnz _find
    ret
_found:
    ; Move the others down.
    dec hl
    dec hl
    dec hl
    push hl
    dec b
    jr z, _last
    ld a, b
    add a, a
    add a, a
    add a, a
    sub b
    ld c, a
    ld b, 0
    push bc
    ld hl, (records_start)
    ld bc, RECORD_BYTES - RECORD_SIZE - 1
    add hl, bc
    ld d, h
    ld e, l
    ld a, RECORD_SIZE
    call add_hl_a
    ex de, hl
    pop bc
    lddr
_last:
    pop de
    push de
    ld a, "A"
    ld (de), a
    inc de
    ld (de), a
    inc de
    ld (de), a
    inc de
    ld hl, score
    ld bc, 4
    ldir
    call clear_info
    ld c, 11
    ld de, text_record
    call print
    ld a, (player)
    inc a
    call print_digit
    pop hl
    ld b, 3
    ld c, 27
_letter:
    push bc
    ld d, 0
_change:
    ; The letter blinks.
    ld a, (ticks)
    and 8
    ld a, (hl)
    jr nz, _show
    ld a, "_"
_show:
    call print_char
    push hl
    push de
    push bc
    ld b, 1
    call wait_frames
    pop bc
    pop de
    pop hl
    dec c
    ld a, (input_pressed)
    ld e, a
    and 1 << BTN_A | 1 << BTN_START
    jr nz, _next
    ; Held buttons repeat.
    ld a, (input_state)
    and 15
    jr z, _reset
    inc d
    ld a, d
    cp 20
    jr c, _pressed
    ld d, 16
    ld a, (input_state)
    ld e, a
    jr _pressed
_reset:
    ld d, 0
_pressed:
    ld a, e
    and 1 << BTN_RIGHT | 1 << BTN_UP
    jr z, _back
    ld a, (hl)
    inc a
    cp "Z" + 1
    jr c, _store
    ld a, "A"
    jr _store
_back:
    ld a, e
    and 1 << BTN_LEFT | 1 << BTN_DOWN
    jr z, _change
    ld a, (hl)
    dec a
    cp "A"
    jr nc, _store
    ld a, "Z"
_store:
    ld (hl), a
    jr _change
_next:
    ld a, (hl)
    call print_char
    ld a, SFX_LANE
    push hl
    call play_sfx
    pop hl
    pop bc
    inc hl
    inc c
    djnz _letter
    ld hl, (records_start)
    call sign_records
    ld b, 40
    jp wait_frames

text_record:
    db "RECORD PLAYER ", 0
