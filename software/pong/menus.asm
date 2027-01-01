; --- Title -------------------------------------------------------------------

MENU_COURT:         equ 4           ; The items before are the modes.
MENU_ITEMS:         equ 5
MENU_POINTS:        equ 6
MENU_MUSIC:         equ 7
MENU_COUNT:         equ 8

LOGO_ROW:           equ 14
LOGO_COLUMN:        equ 2
MIRROR_ROW:         equ LOGO_ROW + LOGO_ROWS + 2
MIRROR_ROWS:        equ 24
MENU_ROW:           equ 116
MENU_STEP:          equ 14
IDLE_TIME:          equ 50 * 20

ROUNDS:             equ 8
TRIES:              equ 3
RECORD_MARK:        equ $C35A

record_mark:        equ RECORDS
record_hits:        equ RECORDS + 2 ; BCD, as in hits.

menu_names:
    db "TOURNAMENT", 0
    db "VS COMPUTER", 0
    db "VS PLAYER 2", 0
    db "SOLO", 0
    db "COURT", 0
    db "ITEMS", 0
    db "POINTS", 0
    db "MUSIC", 0

; Number of options, and their names.
menu_options:
    db 1
    dw 0
    db 9
    dw level_names
    db 1
    dw 0
    db 1
    dw 0
    db COURTS + 1
    dw court_names
    db 2
    dw switch_names
    db 3
    dw point_names
    db 2
    dw switch_names

level_names:
    db "LEVEL 1", 0, "LEVEL 2", 0, "LEVEL 3", 0, "LEVEL 4", 0, "LEVEL 5", 0
    db "LEVEL 6", 0, "LEVEL 7", 0, "LEVEL 8", 0, "LEVEL 9", 0
court_names:
    db "OPEN   ", 0, "BRICKS ", 0, "PILLARS", 0, "VORTEX ", 0, "GATES  ", 0
    db "PORTALS", 0, "BUMPERS", 0, "RANDOM ", 0
switch_names:
    db "ON     ", 0, "OFF    ", 0
point_names:
    db "5      ", 0, "7      ", 0, "11     ", 0
points:
    db 5, 7, 11
text_arrows:
    db "<>  "
text_best:
    db "BEST ", 0

; After a reset.
init_menu:
    ld hl, menu_values
    ld (hl), 0
    inc hl
    ld (hl), 2
    ld a, 1
    ld (menu_values + MENU_POINTS), a
    ld hl, (record_mark)
    ld de, RECORD_MARK
    or a
    sbc hl, de
    ret z
    ld (record_mark), de
    ld hl, 0
    ld (record_hits), hl
    ret

title:
    xor a
    ld (demo), a
    ld (shake), a
    call stop_music
    call clear_screen
    ; Logo
    ld hl, gfx_logo
    ld bc, LOGO_ROW * 256 + LOGO_COLUMN
    ld de, LOGO_ROWS * 256 + LOGO_WIDTH
    call draw_picture
    call draw_menu
    ld b, 8                         ; Until all of it is shown.
    call present_many
    ld hl, song_title
    call start_music
    ld hl, 0
    ld (idle), hl
_loop:
    call present
    call random                     ; Games depend on the time spent here.
    call read_input
    call erase_sprites
    call draw_mirror
    call update_particles
    ; Sparks from the logo.
    ld a, (blink)
    and 15
    jr nz, _no_sparks
    ld a, 200
    call random_below
    add a, 28
    ld d, a
    ld a, 36
    call random_below
    add a, TOP + 2
    ld e, a
    ld b, 5
    call sparks_at
_no_sparks:
    call draw_particles
    ld a, (menu_cursor)
    call menu_row
    ld c, 22
    ld hl, gfx_ball
    call draw_masked
    ld hl, (idle)
    inc hl
    ld (idle), hl
    ld de, IDLE_TIME
    or a
    sbc hl, de
    jp z, start_demo
    call any_press
    jr z, _loop
    ld hl, 0
    ld (idle), hl
    call _pressed
    jr _loop

_pressed:
    ld hl, menu_cursor
    ld c, (hl)
    bit BTN_UP, a
    jr nz, _up
    bit BTN_DOWN, a
    jr nz, _down
    bit BTN_LEFT, a
    jr nz, _less
    bit BTN_RIGHT, a
    jr nz, _more
    and BUTTONS_GO
    ret z
    ld a, c
    cp MENU_COURT
    jr nc, _more
    pop hl                          ; Leave the loop.
    jp start_game
_up:
    ld a, c
    dec a
    jr _cursor
_down:
    ld a, c
    inc a
_cursor:
    and MENU_COUNT - 1
    ld (hl), a
    ; Everything is drawn again, so no sprites may be left.
    jr _changed
_less:
    call _option
    ld a, (de)
    or a
    jr nz, _lower
    ld a, (hl)
_lower:
    dec a
    jr _value
_more:
    call _option
    ld a, (de)
    inc a
    cp (hl)
    jr c, _value
    xor a
_value:
    ld (de), a
    ld a, c
    cp MENU_MUSIC
    jr nz, _changed
    ld hl, song_title
    call start_music
_changed:
    ld a, SFX_MENU
    call play_sfx
    call erase_sprites
    jp draw_menu
_option:
    ; HL = entry in menu_options, DE = value
    ld a, c
    add a, a
    add a, c
    ld hl, menu_options
    call add_hl_a
    ex de, hl
    ld a, c
    ld hl, menu_values
    call add_hl_a
    ex de, hl
    ret

; B = row of the cursor at item A.
menu_row:
    ld b, MENU_ROW - 1
    or a
    ret z
_next:
    ld c, a
    ld a, b
    add a, MENU_STEP
    ld b, a
    ld a, c
    dec a
    jr nz, _next
    ret

draw_menu:
    xor a
_item:
    push af
    ld h, a
    call menu_row
    inc b
    ld c, 5
    ld a, h
    ld de, menu_names
    call print_choice
    pop af
    push af
    ld c, a
    add a, a
    add a, c
    ld hl, menu_options + 1
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)                      ; DE = names of the options, or 0.
    ld a, d
    or e
    jr z, _done
    push bc
    ld a, c
    ld hl, menu_values
    call add_hl_a
    ld a, (hl)
    ld c, 20
    call print_choice
    pop hl                          ; L = number of the item.
    ld a, (menu_cursor)
    cp l
    ld de, text_arrows
    jr z, _arrows
    inc de
    inc de
_arrows:
    ld c, 18
    ld a, (de)
    call print_char
    inc de
    ld c, 28
    ld a, (de)
    call print_char
_done:
    pop af
    inc a
    cp MENU_COUNT
    jr nz, _item
    ; The record.
    ld bc, 256 * (MENU_ROW + 3 * MENU_STEP) + 20
    ld de, text_best
    call print
    ld hl, record_hits
    jp print_number

; Copy the picture at HL to row B, byte column C: D rows and E columns.
draw_picture:
    push hl
    call mark_area
    call shadow_address
    pop bc                          ; BC = picture
_row:
    push hl
    push de
_byte:
    ld a, (bc)
    inc bc
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc hl
    dec e
    jr nz, _byte
    pop de
    pop hl
    ld a, 32
    call add_hl_a
    dec d
    jr nz, _row
    ret

; The reflection of the logo in water: every second row of it, upside down and with waves.
draw_mirror:
    ld c, 0
_row:
    push bc
    ld a, (blink)
    rrca
    rrca
    and $3F
    sub c
    and 15
    ld hl, waves
    call add_hl_a
    ld a, LOGO_ROW + LOGO_ROWS - 1
    sub c
    sub c
    sub (hl)
    ld b, a
    push bc
    ld c, LOGO_COLUMN
    call shadow_address
    ex de, hl
    pop bc
    ld a, c
    add a, MIRROR_ROW
    ld b, a
    ; Less and less of it, the further away.
    ld a, c
    cp MIRROR_ROWS / 2
    ld h, $55
    jr c, _near
    ld h, $11
_near:
    rrca
    jr nc, _even
    ld a, h
    add a, a
    ld h, a
    cp $22
    jr nz, _even
    add a, a
    ld h, a
_even:
    push de
    push hl
    ld c, LOGO_COLUMN
    ld de, $0100 + LOGO_WIDTH
    call mark_area
    call shadow_address
    pop bc                          ; B = mask
    ld c, b
    pop de
    ld b, LOGO_WIDTH
_byte:
    ld a, (de)
    and c
    ld (hl), a
    inc de
    inc hl
    djnz _byte
    pop bc
    inc c
    ld a, c
    cp MIRROR_ROWS
    jr nz, _row
    ret

waves:
    db 0, 0, 1, 2, 3, 4, 5, 5, 6, 6, 5, 4, 3, 2, 1, 0

; Play the song at HL, unless the music is off.
start_music:
    call stop_music
    ld a, 7
    ld (music_layers), a
    ld a, (menu_values + MENU_MUSIC)
    or a
    ret nz
    jp play_music

; --- Games -------------------------------------------------------------------

; The computer shows how to play.
start_demo:
    ld a, 1
    ld (demo), a
    ld a, MODE_CPU
    ld (mode), a
    ld a, COURTS
    call random_below
    ld (court), a
    call play_match
    jp title

start_game:
    ld (mode), a
    or a
    jr z, tournament
    ld a, (menu_values + MENU_COURT)
    cp COURTS
    jr nz, _court
    call random_below
_court:
    ld (court), a
    call play_match
    jp title

tournament:
    ld (tour_round), a
    ld a, TRIES
    ld (tour_tries), a
_round:
    call show_rounds
    jp c, title
    call find_opponent
    ld a, (hl)
    ld (court), a
    call play_match
    jp c, title
    ld a, (winner)
    or a
    jr nz, _lost
    ld hl, tour_round
    inc (hl)
    ld a, (hl)
    cp ROUNDS
    jr nz, _round
    call show_cup
    jp title
_lost:
    ld hl, tour_tries
    dec (hl)
    jr nz, _round
    jp title

; Opponents: court, level, height of the paddle, trick.
opponents:
    db COURT_OPEN, 1, 32, TRICK_NONE
    db COURT_BRICKS, 2, 32, TRICK_LOB
    db COURT_PILLARS, 3, 32, TRICK_SLICE
    db COURT_VORTEX, 4, 32, TRICK_ORBIT
    db COURT_GATES, 4, 32, TRICK_SHIELD
    db COURT_PORTALS, 8, 20, TRICK_NONE
    db COURT_BUMPERS, 7, 32, TRICK_TURBO
    db COURT_BRICKS, 8, 52, TRICK_NONE
opponent_names:
    db "DOT", 0
    db "LOB", 0
    db "SLICE", 0
    db "ORBIT", 0
    db "SENTRY", 0
    db "NEEDLE", 0
    db "TURBO", 0
    db "THE WALL", 0

; HL = entry of the current opponent.
find_opponent:
    ld a, (tour_round)
    add a, a
    add a, a
    ld hl, opponents
    jp add_hl_a

; HL = portrait of the current opponent, before he is beaten.  The other one is 512 bytes later.
find_portrait:
    ld a, (tour_round)
    add a, a
    add a, a
    ld hl, gfx_portraits
    add a, h
    ld h, a
    ret

text_tournament:
    db "TOURNAMENT", 0
text_tries:
    db "TRIES LEFT: ", 0

; The opponents, with a portrait of the next one.  Carry is set after B was pressed.
show_rounds:
    call stop_music
    call clear_screen
    ld b, 16
    ld de, text_tournament
    call print_centred
    xor a
_opponent:
    push af
    ld c, a
    add a, a
    ld b, a
    add a, a
    add a, a
    add a, a
    sub b                           ; * 14
    add a, 42
    ld b, a
    ld a, (tour_round)
    cp c
    ld a, 0
    jr nz, _colour
    dec a
_colour:
    ld (text_xor), a
    or a
    jr z, _name
    push bc
    ld a, b
    sub 2
    ld b, a
    ld c, 2
    ld de, $0C0D
    ld a, $FF
    call fill_area
    pop bc
_name:
    ld a, c
    push af
    ld c, 5
    ld de, opponent_names
    call print_choice
    pop af
    ; A cross for those who are beaten.
    ld hl, tour_round
    cp (hl)
    jr nc, _next
    ld c, 3
    ld a, 'X'
    call print_char
_next:
    pop af
    inc a
    cp ROUNDS
    jr nz, _opponent
    xor a
    ld (text_xor), a
    call find_portrait
    ld bc, 42 * 256 + 19
    ld de, $4008
    call draw_picture
    call find_opponent
    ld a, (hl)
    ld bc, 116 * 256 + 17
    ld de, text_court
    push af
    call print
    pop af
    ld de, court_names
    call print_choice
    ld b, 168
    ld de, opponent_words
    call _words
    ld b, 184
    ld de, opponent_tricks
    call _words
    ld bc, 212 * 256 + 9
    ld de, text_tries
    call print
    ld a, (tour_tries)
    call print_digit
_wait:
    call present
    call read_input
    call any_press
    bit BTN_B, a
    scf
    ret nz
    and BUTTONS_GO
    jr z, _wait
    ld a, SFX_SERVE
    call play_sfx
    or a
    ret
_words:
    ld a, (tour_round)
    call find_text
    jp print_centred

text_court:
    db "COURT ", 0
text_champion:
    db "YOU ARE THE CHAMPION!", 0

show_cup:
    call clear_screen
    ld hl, gfx_cup
    ld bc, 80 * 256 + 12
    ld de, $4008
    call draw_picture
    ld b, 168
    ld de, text_champion
    call print_centred
    ld hl, song_title
    call start_music
    ld a, 1
    jp celebrate

; Prepare player IX: side A, paddle height C, level B.
init_player:
    push bc
    push af
    push ix
    pop hl
    ld d, h
    ld e, l
    inc de
    ld (hl), 0
    ld bc, P_SIZE - 1
    ldir
    pop af
    pop bc
    ld (ix + P_SIDE), a
    ld (ix + P_CPU), b
    ld (ix + P_HEIGHT), c
    ld (ix + P_GOAL_HEIGHT), c
    ld (ix + P_BASE_HEIGHT), c
    ld a, c
    srl a
    neg
    add a, MIDDLE
    ld (ix + P_Y + 1), a
    ld (ix + P_TARGET), MIDDLE
    ld de, PADDLE_SPEED
    ld a, b
    or a
    jr z, _speed
    call find_level
    ld e, (hl)
    inc hl
    ld d, (hl)
_speed:
    ld (ix + P_TOP_SPEED), e
    ld (ix + P_TOP_SPEED + 1), d
    ret

text_you:
    db "PLAYER 1", 0
text_other:
    db "PLAYER 2", 0
text_computer:
    db "COMPUTER", 0

; DE = name of player 1.
name_left:
    ld de, text_you
    ld a, (demo)
    or a
    ret z
    ld de, text_computer
    ret

; DE = name of player 2.
name_right:
    ld a, (mode)
    cp MODE_HUMAN
    ld de, text_other
    ret z
    ld de, text_computer
    or a
    ret nz
    ld a, (tour_round)
    ld de, opponent_names
    jp find_text

; HL = music for this match.
find_song:
    ld a, (mode)
    or a
    jr nz, _court
    ld a, (tour_round)
    cp ROUNDS - 1
    ld hl, song_final
    ret z
_court:
    ld a, (court)
    add a, a
    ld hl, match_songs
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

match_songs:                        ; For every court.
    dw song_match, song_match, song_march, song_space, song_march, song_space, song_rush

; Play a whole match.  Carry is set if it was left early, or winner is 0 or 1.
play_match:
    ; Players
    ld b, 0
    ld a, (demo)
    or a
    jr z, _human
    ld a, 5
    call random_below
    add a, 5
    ld b, a
_human:
    xor a
    ld c, PADDLE_HEIGHT
    ld ix, player1
    call init_player
    ld bc, PADDLE_HEIGHT
    ld a, (menu_values + MENU_POINTS)
    ld hl, points
    call add_hl_a
    ld d, (hl)
    ld hl, SPEED_START
    ld a, (mode)
    cp MODE_CPU
    jr nz, _no_cpu
    ld a, (menu_values + 1)
    inc a
    ld b, a
    ld a, (demo)
    or a
    jr z, _no_cpu
    ld b, 7
_no_cpu:
    ld a, (mode)
    or a
    jr nz, _no_tour
    ld a, (tour_round)              ; A little faster in every round.
    add a, a
    add a, a
    add a, l
    ld l, a
    push hl
    call find_opponent
    inc hl
    ld b, (hl)
    inc hl
    ld c, (hl)
    pop hl
    ld d, 5
_no_tour:
    ld (speed_start), hl
    ld a, d
    ld (goal_points), a
    ld a, 1
    ld ix, player2
    call init_player
    ld hl, 0
    ld (longest), hl
    ld (hits), hl
    xor a
    ld (item), a
    ld (digits_timer), a
    ld (shake), a
    ld (trick), a
    ld (trick_count), a
    ld a, PULL
    ld (pull), a
    ld a, (mode)
    or a
    jr nz, _no_trick
    call find_opponent
    inc hl
    inc hl
    inc hl
    ld a, (hl)
    ld (trick), a
    cp TRICK_ORBIT
    jr nz, _no_trick
    ld a, PULL_MORE
    ld (pull), a
_no_trick:
    call next_item
    call random
    and 1
    ld (server), a
    ld a, (mode)
    cp MODE_SOLO
    jr nz, _court
    ld a, LIVES
    ld (player1 + P_SCORE), a
    xor a
    ld (server), a
_court:
    call draw_court
    ; Names
    call name_left
    ld bc, HUD_ROW * 256 + 1
    call print
    ld a, (mode)
    cp MODE_SOLO
    jr nz, _versus
    ld a, WALL_START
    ld (wall_x), a
    call draw_wall
    ld bc, HUD_ROW * 256 + 23
    ld de, text_best
    call print
    ld hl, record_hits
    call print_number
    jr _start
_versus:
    call name_right
    push de
    ld c, 32
_align:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _align
    pop de
    ld b, HUD_ROW
    call print
_start:
    call find_song
    call start_music
    call new_ball
_frame:
    call present
    call read_input
    ld a, (demo)
    or a
    jr z, _buttons
    call any_press
    jr z, _run
    scf
    ret
_buttons:
    ld a, (inputs)
    ld (player1 + P_INPUT), a
    ld a, (presses)
    ld (player1 + P_PRESSED), a
    ld a, (inputs + 1)
    ld (player2 + P_INPUT), a
    ld a, (presses + 1)
    ld (player2 + P_PRESSED), a
    call any_press
    bit BTN_START, a
    jr z, _run
    call pause
    ret c
_run:
    call erase_sprites
    call update_match
    call draw_sprites
    ld a, (state)
    cp STATE_OVER
    jr nz, _frame
    ld a, (state_timer)
    dec a
    jr nz, _frame

    ; Over
    call erase_sprites
    ld iy, columns
    ld a, 4
_forget:
    push af
    call forget_column
    ld de, 4
    add iy, de
    pop af
    dec a
    jr nz, _forget
    ld a, (demo)
    or a
    ret nz
    ld a, (mode)
    or a
    jp z, show_result
    ld bc, 96 * 256 + 5
    ld de, $4016
    ld a, $FF
    call fill_area
    ld bc, 98 * 256 + 6
    ld de, $3C14
    xor a
    call fill_area
    ld a, (mode)
    cp MODE_SOLO
    jp z, solo_result
    ld b, 108
    ld a, (winner)
    or a
    push af
    call z, name_left
    pop af
    call nz, name_right
    push bc
    push de
    ld c, 28                        ; 5 more for the second word.
_centre:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _centre
    srl c
    pop de
    pop af
    ld b, a
    call print
    ld de, text_wins
    call print
    ld bc, 132 * 256 + 7
    ld de, text_longest
    call print
    ld hl, longest
    call print_number
    ; It is only sad if a human loses against the computer.
sad_or_good:
    ld a, (winner)
    ld b, a
    ld a, (mode)
    cp MODE_HUMAN
    jr z, good_end
    ld a, b
    or a
    jr z, good_end
sad_end:
    ld hl, song_lost
    call start_music
    xor a
    jr celebrate
solo_result:
    ld b, 108
    ld de, text_over
    call print_centred
    ld hl, record_hits
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    ld hl, hits
    ld de, record_hits
    call keep_larger
    pop de
    ld hl, (record_hits)
    or a
    sbc hl, de
    jr z, sad_end
    ld b, 132
    ld de, text_record
    call print_centred
good_end:
    ld hl, song_won
    call start_music
    ld a, 1

; Wait for a button, with fireworks if A is not 0.  Carry is clear afterwards.
celebrate:
    ld (fireworks), a
    ld hl, 0
    ld (idle), hl
_frame:
    call present
    call read_input
    call erase_sprites
    call update_particles
    ld a, (fireworks)
    or a
    jr z, _none
    ld a, (blink)
    and 15
    jr nz, _none
    ld a, 200
    call random_below
    add a, 28
    ld d, a
    ld a, 160
    call random_below
    add a, TOP + 10
    ld e, a
    ld b, 16
    call sparks_at
_none:
    call draw_particles
    ld hl, (idle)
    inc hl
    ld (idle), hl
    ld a, l
    cp 40                           ; Not by accident.
    jr nc, _ready
    ld a, h
    or a
    jr z, _frame
_ready:
    call any_press
    and BUTTONS_GO
    jr z, _frame
    ret

; The end of a match in the tournament, with the opponent.
show_result:
    ld bc, 88 * 256 + 2
    ld de, $501C
    ld a, $FF
    call fill_area
    ld bc, 90 * 256 + 3
    ld de, $4C1A
    xor a
    call fill_area
    call find_portrait
    ld a, (winner)
    or a
    jr nz, _portrait
    inc h
    inc h
_portrait:
    ld bc, 96 * 256 + 4
    ld de, $4008
    call draw_picture
    ld bc, 106 * 256 + 14
    ld a, (winner)
    or a
    ld de, text_you_win
    jr z, _name
    call name_right
    call print
    ld de, text_wins
_name:
    call print
    ld bc, 130 * 256 + 14
    ld de, text_longest_1
    call print
    ld bc, 142 * 256 + 14
    ld de, text_rally
    call print
    ld hl, longest
    call print_number
    jp sad_or_good

text_you_win:
    db "YOU WIN!", 0
text_longest_1:
    db "LONGEST", 0
text_wins:
    db " WINS", 0
text_longest:
    db "LONGEST RALLY ", 0
text_over:
    db "GAME OVER", 0
text_record:
    db "A NEW RECORD!", 0
text_paused:
    db "PAUSED - B TO QUIT", 0

; Wait until the game goes on.  Carry is set if it does not.
pause:
    ld a, (music_on)
    push af
    call stop_music
    ld b, TEXT_ROW
    ld de, text_paused
    call print_centred
_wait:
    call present
    call read_input
    call any_press
    bit BTN_B, a
    jr nz, _quit
    and BUTTONS_GO
    jr z, _wait
    ld bc, TEXT_ROW * 256
    ld de, $0820
    xor a
    call fill_area
    call draw_rally
    xor a
    ld (player1 + P_PRESSED), a
    ld (player2 + P_PRESSED), a
    pop af
    ld (music_on), a
    or a
    ret
_quit:
    pop af
    scf
    ret
