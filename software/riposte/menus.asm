; --- Title -----------------------------------------------------------------------

LOGO_ROW:           equ 10
MENU_ROW:           equ 88
MENU_STEP:          equ 15
MENU_COLUMN:        equ 11
IDLE_TIME:          equ 50 * 15

main:
    ld a, 1
    ld (menu_values + MENU_POINTS), a
title:
    xor a
    ld (fencing), a
    ld sp, STACK_TOP
    call stop_music
    xor a
    ld (demo), a
    ld (fencer1 + F_URGENT), a
    ld (fencer2 + F_URGENT), a
    call dress_players
    call clear_screen
    call flush
    call hide_screen
    call draw_logo
    ld hl, TITLE_PLACE
    ld (fencer1 + F_PLACE), hl
    ld (fencer2 + F_PLACE), hl
    call center_camera
    call draw_floor
    call draw_crowd
    call print_menu
    call show_screen
    ld hl, song_title
    call start_music
    ld hl, 0
    ld (idle), hl
_scene:
    ld hl, scene_title
_step:
    ld a, (hl)
    cp 255
    jr z, _scene
    ld (look1 + D_WANTED + K_LEGS), a
    ld (look2 + D_WANTED + K_LEGS), a
    inc hl
    ld a, (hl)
    ld (look1 + D_WANTED + K_BODY), a
    ld (look2 + D_WANTED + K_BODY), a
    inc hl
    ld a, 30
    ld (look1 + D_WANTED + K_X), a
    ld a, 225
    ld (look2 + D_WANTED + K_X), a
    ld b, (hl)
    inc hl
_frame:
    push hl
    push bc
    call present
    call update_picture
    call random                     ; Matches depend on the time spent here.
    call read_input
    ld hl, (idle)
    inc hl
    ld (idle), hl
    ld de, IDLE_TIME
    or a
    sbc hl, de
    jp z, start_demo
    call any_press
    jr z, _quiet
    ld hl, 0
    ld (idle), hl
    call menu_press
_quiet:
    pop bc
    pop hl
    djnz _frame
    jr _step

; The buttons A were pressed.
menu_press:
    ld c, a
    ld a, SFX_MENU
    call play_sfx
    ld hl, menu_cursor
    bit BTN_UP, c
    jr z, _not_up
    dec (hl)
    jp p, draw_menu
    ld (hl), MENU_ITEMS - 1
    jr draw_menu
_not_up:
    bit BTN_DOWN, c
    jr z, _not_down
    inc (hl)
    ld a, (hl)
    cp MENU_ITEMS
    jr nz, draw_menu
    ld (hl), 0
    jr draw_menu
_not_down:
    ld a, (hl)
    ld hl, menu_counts
    call add_hl_a
    ld b, (hl)                      ; Number of choices
    ld a, (menu_cursor)
    ld hl, menu_values
    call add_hl_a
    bit BTN_LEFT, c
    jr nz, _less
    bit BTN_RIGHT, c
    jr nz, _more
    ld a, c
    and BUTTONS_GO
    ret z
    ld a, (menu_cursor)
    cp MENU_HELP
    jp z, help
    cp MENU_POINTS
    jr nc, _more
    or a
    jp z, tournament
    jp single
_less:
    ld a, (hl)
    or a
    jr nz, _lower
    ld a, b
_lower:
    dec a
    jr _set
_more:
    ld a, (hl)
    inc a
    cp b
    jr nz, _set
    xor a
_set:
    ld (hl), a
    ld a, (menu_cursor)
    cp MENU_MUSIC
    jr nz, draw_menu
    ld hl, song_title
    call start_music
draw_menu:
    call hide_screen
    call print_menu
    xor a
    ld (marks_off), a
    ld bc, MENU_ROW * 256 + MENU_COLUMN - 1
    ld de, 256 * (MENU_ITEMS * MENU_STEP - 7) + 12
    jp mark_area
print_menu:
    ld b, MENU_ROW
    xor a
_item:
    push af
    push bc
    ld c, MENU_COLUMN - 1
    ld e, a
    ld a, (menu_cursor)
    cp e
    ld a, ' '
    jr nz, _plain
    ld a, '>'
_plain:
    push de
    call print_char
    pop de
    ld a, e
    push de
    ld hl, menu_names
    push bc
    call find_text
    pop bc
    ex de, hl
    call print
    pop de
    ; The choice
    ld a, e
    ld hl, menu_values
    call add_hl_a
    ld d, (hl)
    ld a, e
    ld hl, replay_names
    cp MENU_REPLAY
    jr z, _choice
    ld hl, music_names
    cp MENU_MUSIC
    jr z, _choice
    ld hl, point_names
    cp MENU_POINTS
    jr z, _choice
    cp MENU_COMPUTER
    jr nz, _blank
    ld a, d
    call find_opponent
    ld de, P_NAME
    add hl, de
    jr _print
_choice:
    ld a, d
    push bc
    call find_text
    pop bc
_print:
    ex de, hl
    call print
_blank:
    ld a, c
    cp MENU_COLUMN + 11
    jr nc, _done
    ld a, ' '
    call print_char
    jr _blank
_done:
    pop bc
    ld a, b
    add a, MENU_STEP
    ld b, a
    pop af
    inc a
    cp MENU_ITEMS
    jr nz, _item
    ret

; HL = data of opponent A.  Keeps BC.
find_opponent:
    ld hl, opponents
    or a
    ret z
    ld de, P_SIZE
_next:
    add hl, de
    dec a
    jr nz, _next
    ret

draw_logo:
    ld ix, look1
    call set_side
    ld (ix + D_TOP), $FF
    ld hl, logo
_letter:
    ld a, (hl)
    or a
    jr z, _shown
    ld b, a
    ld c, LOGO_ROW
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
    call draw_strips
    pop hl
    jr _letter
_shown:
    jp clear_fencers

; The two fencers of a match between players, and of the title
dress_players:
    ld ix, look1
    ld hl, $FFFF
    ld a, HEAD_PLAIN
    call dress
    ld ix, look2
    ld hl, $AA55
    ld a, HEAD_TAIL
    jp dress

; Play the song at HL, unless the music is off.
start_music:
    call stop_music
    ld a, (menu_values + MENU_MUSIC)
    or a
    ret nz
    jp play_music

help:
    call clear_screen
    call flush
    call hide_screen
    ld de, page_help
    call print_page
    call show_screen
    call wait_button
    jp title

; Wait for a button, but not for one that is still held.
wait_button:
    ld hl, 50 * 60
_frame:
    push hl
    call present
    call update_picture
    call read_input
    call any_press
    pop hl
    ret nz
    dec hl
    ld a, h
    or l
    jr nz, _frame
    ret

; --- Modes -------------------------------------------------------------------------

; Against the computer, or against the other player
single:
    ld (mode), a
    ld a, (menu_values + MENU_COMPUTER)
    call choose_opponent
    ld a, (mode)
    cp MODE_PLAYERS
    jr nz, _start
    xor a
    ld (computer2), a
    ld hl, word_one
    ld (name1), hl
    ld hl, word_two
    ld (name2), hl
    call dress_players
    call random
    and 3
    ld (back), a
_start:
    call start_match
    jp title

start_demo:
    ld a, 1
    ld (demo), a
    ld a, MODE_DEMO
    ld (mode), a
_other:
    call random
    and OPPONENTS - 1
    ld b, a
    push bc
    call choose_opponent
    pop bc
    ; Another one for the other side
    call random
    and 3
    inc a
    add a, b
    and OPPONENTS - 1
    call find_opponent
    ld (ai1 + AI_DATA), hl
    ld ix, look1
    call dress_opponent
    ld (name1), hl
    ld a, 1
    ld (computer1), a
    ld a, 3
    ld (win_points), a
    call match
    jp title

; Get ready for opponent A.
choose_opponent:
    ld (opponent), a
    call find_opponent
    ld (opponent_data), hl
    ld (ai2 + AI_DATA), hl
    xor a
    ld (computer1), a
    inc a
    ld (computer2), a
    ld ix, look2
    call dress_opponent
    ld (back), a
    ld (name2), hl
    ld hl, word_you
    ld (name1), hl
    ld ix, look1
    ld hl, $FFFF
    ld a, HEAD_PLAIN
    jp dress
; Dress the fencer IX like the opponent with the data at HL.  Returns with HL = name, A = backdrop.
dress_opponent:
    ld de, P_HEAD
    add hl, de
    ld b, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
    ld a, b
    call dress
    pop hl
    ld a, (hl)
    inc hl
    ret

; A match with its end.  Returns with A = winner, or goes back to the title.
start_match:
    ld a, (menu_values + MENU_POINTS)
    ld hl, points_to_win
    call add_hl_a
    ld a, (hl)
    ld (win_points), a
    ld hl, song_match
    call start_music
    call match
    ld b, a
    ld a, (quit)
    or a
    jp nz, title
    push bc
    call stop_music
    ; <NAME> WINS
    ld hl, (name1)
    dec b
    ld a, b
    ld (swap_scene), a
    jr z, _name
    ld hl, (name2)
_name:
    ld de, text_buffer
    call copy_text
    ; "YOU WIN", but "PIP WINS"
    ld hl, word_wins
    call copy_text
    ld hl, (name1)
    ld bc, word_you
    or a
    sbc hl, bc
    jr nz, _wins
    ld a, (swap_scene)
    or a
    jr nz, _wins
    dec de
    ld (de), a
_wins:
    ld de, text_buffer
    call message
    pop bc
    push bc
    ld hl, song_won
    dec b
    jr z, _song
    ld a, (mode)
    cp MODE_PLAYERS
    jr z, _song
    ld hl, song_lost
_song:
    call start_music
    ld hl, scene_win
    call play_scene
    xor a
    ld (swap_scene), a
    call wait_button
    call stop_music
    pop af
    ret

; Copy the text at HL to DE, and leave DE at its end.
copy_text:
    ld a, (hl)
    ld (de), a
    inc hl
    or a
    ret z
    inc de
    jr copy_text

tournament:
    xor a                           ; MODE_TOURNAMENT
    ld (mode), a
    ld a, 3
    ld (tries), a
    xor a
_bout:
    call choose_opponent
    call show_card
    call start_match
    dec a
    jr nz, _lost
    ld a, (opponent)
    inc a
    cp OPPONENTS
    jr nz, _bout
    jp ending
_lost:
    ld hl, tries
    dec (hl)
    ld a, (opponent)
    jr nz, _bout
    ; No more tries
    call clear_screen
    ld de, word_over
    ld b, 96
    call big_text
    ld de, word_over2
    ld b, 120
    call big_text
    call wait_button
    jp title

; Who is next?
show_card:
    call clear_screen
    call flush
    call hide_screen
    ld hl, word_bout
    ld de, text_buffer
    call copy_text
    ld a, (opponent)
    add a, '1'
    ld (text_buffer + 5), a
    ld de, text_buffer
    ld b, 16
    call big_text
    ld de, (name2)
    ld b, 52
    call big_text
    ld hl, (opponent_data)
    ld de, P_HINT
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld bc, 130 * 256 + 4
    call print
    ld de, word_tries
    ld bc, 150 * 256 + 4
    call print
    inc c
    ld a, (tries)
    add a, '0'
    call print_char
    call draw_floor
    call draw_crowd
    call show_screen
    ld hl, 200
    call stand_alone
    jp wait_button

draw_crowd:
    ld hl, crowd
    ld b, CROWD_ROW
    ld d, CROWD_ROWS
    jp draw_tiles

; Only the second fencer, in column HL
stand_alone:
    ld a, l
    ld (look2 + D_WANTED + K_X), a
    ld hl, BODY_DOWN * 256 + LEGS_STAND
    ld (look2 + D_WANTED), hl
    ret

ending:
    call clear_screen
    call flush
    call hide_screen
    ld de, word_champion
    ld b, 24
    call big_text
    ld de, page_ending
    call print_page
    call draw_floor
    call draw_crowd
    call show_screen
    ld hl, song_ending
    call start_music
    ; The winner cheers again and again.
_cheer:
    ld hl, scene_champion
_step:
    ld a, (hl)
    cp 255
    jr z, _cheer
    ld (look1 + D_WANTED + K_LEGS), a
    inc hl
    ld a, (hl)
    ld (look1 + D_WANTED + K_BODY), a
    inc hl
    ld a, 200
    ld (look1 + D_WANTED + K_X), a
    ld b, (hl)
    inc hl
_frame:
    push hl
    push bc
    call present
    call update_picture
    call read_input
    call any_press
    pop bc
    pop hl
    jp nz, title
    djnz _frame
    jr _step
