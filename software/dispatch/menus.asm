; --- Title -------------------------------------------------------------------

LOGO_ROW:           equ 28
MENU_ROW:           equ 112
MENU_STEP:          equ 20
MENU_LINES:         equ 4

text_menu:
    db "1 PLAYER", 0
    db "2 PLAYERS TOGETHER", 0
    db "2 PLAYERS DUEL", 0
text_start_level:
    db "FIRST LEVEL  < ", 0
text_record:
    db "RECORD ", 0
text_goal:
    db "TAKE EACH TRAIN TO ITS NUMBER", 0
text_help:
    db "D-PAD: CHOOSE    A: SWITCH", 0
text_help_2:
    db "B: NEXT TRAIN", 0

title:
    ld sp, STACK_TOP
    xor a
    ld (demo), a
    call clear_screen
    ld hl, song_title
    call play_music
    ; The logo.
    ld hl, gfx_logo
    ld bc, LOGO_ROW * 256 + 2
    ld de, LOGO_ROWS * 256 + LOGO_BYTES
    call draw_bitmap
    call restore_area
    ; A track below it.
    ld b, 76
    ld c, 0
_track:
    ld hl, track_straight + 12
    ld de, 4 * 256 + 2
    call draw_end
    call restore_area
    inc c
    inc c
    ld a, c
    cp 32
    jr nz, _track
    ; A train on it.
    ld de, gfx_cars
    ld bc, 71 * 256 + 196
    ld a, 4
_car:
    push af
    push bc
    push de
    push bc
    ld a, c
    add a, 8
    ld c, a
    ld a, b
    add a, CAR_UP
    ld b, a
    call car_area
    call mark_area
    pop bc
    pop de
    call draw_car
    ld de, gfx_wagons
    pop bc
    ld a, c
    sub CAR_PITCH
    ld c, a
    pop af
    dec a
    jr nz, _car
    ; The menu.
    ld de, text_menu
    ld bc, MENU_ROW * 256 + 7
    call _line
    call _line
    call _line
    ld de, text_goal
    ld b, 200
    call print_centred
    ld de, text_help
    ld b, 216
    call print_centred
    ld de, text_help_2
    ld b, 230
    call print_centred
    ld de, text_record
    ld bc, 92 * 256 + 9
    call print
    push bc
    ld hl, text_buffer
    ld de, RECORD + 2
    call six_digits
    ld (hl), 0
    pop bc
    ld de, text_buffer
    call print
_changed:
    ld hl, 50 * 20
    ld (title_timer), hl
    ; The level, and a cursor in front of the line.
    ld de, text_start_level
    ld bc, 256 * (MENU_ROW + 3 * MENU_STEP) + 7
    call print
    ld hl, text_buffer
    ld a, (start_level)
    push bc
    call two_digits
    ld (hl), ' '
    inc hl
    ld (hl), '>'
    inc hl
    ld (hl), 0
    pop bc
    ld de, text_buffer
    call print
    ld bc, MENU_ROW * 256 + 4
    ld e, 0
_mark:
    ld a, (menu_line)
    cp e
    ld a, '>'
    jr z, _here
    ld a, ' '
_here:
    call print_char
    dec c
    ld a, b
    add a, MENU_STEP
    ld b, a
    inc e
    ld a, e
    cp MENU_LINES
    jr nz, _mark
_wait:
    call present
    call random                     ; Every game is different.
    call read_input
    ld hl, (title_timer)
    dec hl
    ld (title_timer), hl
    ld a, h
    or l
    jr z, start_demo
    call any_press
    jr z, _wait
    ld e, a
    and BUTTONS_GO
    jr nz, _go
    ld hl, menu_line
    bit BTN_UP, e
    jr nz, _up
    bit BTN_DOWN, e
    jr z, _sideways
    inc (hl)
    inc (hl)
_up:
    dec (hl)
    ld a, (hl)
    and MENU_LINES - 1
    ld (hl), a
    jr _tick
_sideways:
    ld hl, start_level
    bit BTN_RIGHT, e
    jr z, _not_right
    ld a, (hl)
    cp LEVELS
    jr nc, _tick
    inc (hl)
_not_right:
    bit BTN_LEFT, e
    jr z, _tick
    ld a, (hl)
    dec a
    jr z, _tick
    ld (hl), a
_tick:
    ld a, SFX_STEP
    call play_sfx
    jp _changed
_go:
    ld a, (menu_line)
    cp MENU_LINES - 1
    jr nz, _mode
    xor a                           ; On the line with the level, one player starts.
_mode:
    jr new_game
_line:
    push bc
    call print
    pop bc
    ld a, b
    add a, MENU_STEP
    ld b, a
    ret

start_demo:
    ld a, 1
    ld (demo), a
    ld a, 3
    call random_below
    add a, 3
    ld (level), a
    xor a
    jr start_game

; Start a game in mode A.
new_game:
    ld e, a
    ld a, (start_level)
    ld (level), a
    ld a, e
start_game:
    ld (mode), a
    or a
    ld a, 1
    jr z, _one
    inc a
_one:
    ld (player_count), a
    ld hl, players
    ld b, PLAYERS_END - players
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ld a, MAX_LIVES
    ld (players + P_LIVES), a
    ld (players + P_SIZE + P_LIVES), a

; --- A level -----------------------------------------------------------------

next_level:
    call stop_music
    ld a, (level)
    call start_map
    ld hl, text_buffer
    ld de, text_level
    call copy_text
    ld a, (level)
    call two_digits
    ld (hl), 0
    call show_message
    ld a, 90
    ld (freeze), a
    ld a, (demo)
    or a
    jr nz, game_loop
    ld hl, song_game
    call play_music
    ; One frame per step faster from level 4 on.
    ld a, (level)
    cp 4
    ccf
    ld a, 0
    adc a, a
    ld (music_fast), a

game_loop:
    call present
    call read_input
    ld a, (demo)
    or a
    jr z, _not_demo
    call any_press
    jp nz, title
    ld hl, (title_timer)
    inc hl
    ld (title_timer), hl
    ld a, h
    cp 7                            ; 36 seconds
    jp z, title
_not_demo:
    call any_press
    bit BTN_START, a
    jr z, _no_pause
    ld a, (paused)
    xor 1
    ld (paused), a
    ld de, text_paused
    call nz, message
    ld a, (paused)
    or a
    call z, no_message
_no_pause:
    ld a, (paused)
    or a
    jr z, _not_paused
    call any_press
    bit BTN_B, a
    jp nz, game_over
    jr game_loop
_not_paused:
    ld a, (demo)
    or a
    jr nz, _auto
    call move_cursors
    jr _moved
_auto:
    call move_auto
_moved:
    ld hl, freeze
    ld a, (hl)
    or a
    jr z, _run
    dec (hl)
    jr nz, _draw
    ; Go on after a mistake, or at the start of a level.
    ld hl, remove_crashed
    ld c, TRAIN_CRASHED
    call for_trains
    ld hl, 0
    ld (crash_place), hl
    ld a, $FF
    ld (flash_lane), a
    call no_message
    ld a, (players + P_LIVES)
    or a
    jp z, game_over
    ld a, (players + P_SIZE + P_LIVES)
    or a
    jp z, game_over
    jr _draw
_run:
    ld hl, (clock)
    ld de, 4
    add hl, de
    ld (clock), hl
    ld hl, move_train
    ld c, TRAIN_WAITS
    call for_trains
    ld a, (freeze)
    or a
    jr nz, _draw
    ld hl, check_collisions
    ld c, TRAIN_RUNS
    call for_trains
    call spawn_trains
_draw:
    call draw_frame
    ; Done when the last train is gone.
    ld hl, freeze
    ld a, (trains_left)
    or (hl)
    jp nz, game_loop
    ld hl, trains
    ld de, T_SIZE
    ld b, TRAIN_COUNT
_busy:
    or (hl)
    add hl, de
    djnz _busy
    jp nz, game_loop

; The level is complete.
    ld de, text_perfect
    ld a, (mistakes)
    or a
    jr nz, _not_perfect
    ld hl, players + P_SCORE + 1
    ld a, 5                         ; 500 points
    call add_decimal
    ld hl, players + P_SIZE + P_SCORE + 1
    ld a, 5
    call add_decimal
    jr _message
_not_perfect:
    ld de, text_clear
_message:
    call message
    ; One train back.
    ld hl, players + P_LIVES
    call _life
    ld hl, players + P_SIZE + P_LIVES
    call _life
    ld a, SFX_CLEAR
    call play_sfx
    ld b, 110
_wait:
    push bc
    call draw_frame
    call present
    pop bc
    djnz _wait
    ld a, (demo)
    or a
    jp nz, title
    ld hl, level
    inc (hl)
    ld a, (hl)
    cp 100
    jr c, _next
    dec (hl)
_next:
    jp next_level
_life:
    ld a, (hl)
    cp MAX_LIVES
    ret nc
    inc (hl)
    ret

text_paused:
    db "PAUSED    B: QUIT", 0
text_perfect:
    db "NO MISTAKES: 500 POINTS", 0
text_clear:
    db "LEVEL COMPLETE", 0

; Bring the picture up to date.
draw_frame:
    ld hl, erase_train
    ld c, TRAIN_FREE
    call for_trains
    ld ix, players
    call erase_cursor
    ld a, (player_count)
    dec a
    ld ix, players + P_SIZE
    call nz, erase_cursor
    ; Take turns with what does not change in every frame.
    ld hl, phase
    ld a, (hl)
    xor 1
    ld (hl), a
    jr z, _tracks
    call trace_routes
    call update_signs
    jr _cars
_tracks:
    call update_tracks
    call update_bar
_cars:
    ld hl, draw_train
    ld c, TRAIN_RUNS
    call for_trains
    ld hl, remember_train
    ld c, TRAIN_FREE
    call for_trains
    ; An explosion, in turn with the trains.
    ld bc, (crash_place)
    ld a, c
    or a
    jr z, _no_crash
    ld a, (freeze)
    and 4
    jr z, _no_crash
    ld a, c
    sub CAR_UP
    ld c, b
    ld b, a
    ld a, c
    sub 8
    ld c, a
    ld de, gfx_blast
    call draw_car
_no_crash:
    ld a, (player_count)
    dec a
    ld ix, players + P_SIZE
    ld hl, gfx_cursor2
    call nz, draw_cursor
    ld ix, players
    ld hl, gfx_cursor1
    jp draw_cursor

; --- End of a game -----------------------------------------------------------

text_over:
    db "GAME OVER", 0
text_wins:
    db "PLAYER ", 0, " WINS", 0
text_report:
    db "LEVEL", 0
    db "SCORE", 0
    db "TRAINS ARRIVED", 0
    db "WRONG PLATFORM", 0
    db "COLLISIONS", 0
text_new_record:
    db "NEW RECORD", 0

REPORT_ROW:         equ 84

game_over:
    call stop_music
    call clear_screen
    ld de, text_over
    ld b, 40
    call print_centred
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _no_winner
    ld hl, text_buffer
    ld de, text_wins
    call copy_text
    ld a, (players + P_LIVES)
    or a
    ld a, 1
    jr z, _winner
    ld a, (players + P_SIZE + P_LIVES)
    or a
    ld a, 0
    jr nz, _no_winner               ; They have left the game.
_winner:
    call message_number
    call copy_text
    ld de, text_buffer
    ld b, 58
    call print_centred
_no_winner:
    ld de, text_report
    ld bc, REPORT_ROW * 256 + 5
    ld a, 5
_line:
    push af
    push bc
    call print
    pop bc
    ld a, b
    add a, 18
    ld b, a
    pop af
    dec a
    jr nz, _line
    ; The numbers, right-aligned.
    ld hl, text_buffer
    ld a, (level)
    call two_digits
    ld (hl), 0
    ld b, REPORT_ROW
    call _value
    push bc
    ld hl, text_buffer
    ld de, players + P_SCORE
    call six_digits
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _one_score
    ld (hl), ' '
    inc hl
    ld de, players + P_SIZE + P_SCORE
    call six_digits
_one_score:
    ld (hl), 0
    pop bc
    call _value
    ld hl, count_arrived
    call _count
    ld hl, count_wrong
    call _count
    ld hl, count_crash
    call _count
    ; Is it a record?
    ld a, (mode)
    cp MODE_DUEL
    jr z, _no_record
    ld hl, players + P_SCORE
    ld de, RECORD + 2
    ld b, 3
    or a
_compare:
    ld a, (de)
    sbc a, (hl)
    inc hl
    inc de
    djnz _compare
    jr nc, _no_record
    ld hl, players + P_SCORE
    ld de, RECORD + 2
    ld bc, 3
    ldir
    call sum_record
    ld (de), a
    ld de, text_new_record
    ld b, 190
    call print_centred
    ld a, SFX_CLEAR
    call play_sfx
_no_record:
    ld b, 40                        ; Do not leave by accident.
_pause:
    push bc
    call present
    pop bc
    djnz _pause
_wait:
    call present
    call read_input
    call any_press
    and BUTTONS_GO
    jr z, _wait
    jp title
_count:
    ld de, text_buffer
    ex de, hl
    inc de
    ld a, (de)
    or a
    call nz, decimal_byte
    dec de
    ld a, (de)
    call decimal_byte
    ld (hl), 0
    ld hl, text_buffer              ; Without zeros in front.
_zero:
    ld a, (hl)
    inc hl
    cp '0'
    jr nz, _first
    ld a, (hl)
    or a
    jr nz, _zero
_first:
    dec hl
    jr _text
; Print text_buffer up to column 27, and go to the next line.
_value:
    ld hl, text_buffer
_text:
    push bc
    push hl
    ld c, 27
_length:
    ld a, (hl)
    inc hl
    or a
    jr z, _print
    dec c
    jr _length
_print:
    pop de
    call print
    pop bc
    ld a, b
    add a, 18
    ld b, a
    ret

; The record has 2 bytes with a mark in front of it and a sum behind it, because the RAM contains
; garbage after power-up.
RECORD_MARK:        equ $D15B

check_record:
    xor a
    ld (EDGES + $FF), a             ; Above lane 0, see draw_field.
    call sum_record
    ld hl, (RECORD)
    ld bc, RECORD_MARK
    or a
    sbc hl, bc
    jr nz, _clear
    ex de, hl
    cp (hl)
    ret z
_clear:
    ld hl, RECORD_MARK
    ld (RECORD), hl
    ld hl, RECORD + 2
    ld b, 3
_byte:
    ld (hl), 0
    inc hl
    djnz _byte
    ld (hl), $5A
    ret

; A = sum of the record, DE = where it belongs.
sum_record:
    ld de, RECORD + 2
    ld b, 3
    ld a, $5A
_add:
    ld c, a
    ld a, (de)
    add a, c
    inc de
    djnz _add
    ret
