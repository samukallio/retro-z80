; --- Title -------------------------------------------------------------------

TITLE_ROW:          equ 32
TITLE_COLUMN:       equ 4
HELP_ROW:           equ 92
PLAYERS_ROW:        equ 188
GOAL_ROW:           equ 200
GOALS:              equ 4

title_text:
    db "BURROW", 0
help_text:
    db "UP DOWN    AIM", 0
    db "A          FIRE", 0
    db "B          JUMP", 0
    db "START      NEXT WEAPON", 0
    db "START + A  DIG", 0
    db "START + B  ROPE", 0
    db 0
players_text:
    db "PLAYERS       ", 0
goal_text:
    db "KILLS TO WIN  ", 0
start_text:
    db "PRESS A", 0
goals:
    db 5, 10, 15, 25

title:
    ld sp, STACK_TOP
    call new_arena
    ld bc, 256 * (TITLE_ROW - 8) + 3
    ld de, 48 * 256 + 26
    call clear_box
    ld de, title_text
    ld bc, TITLE_ROW * 256 + TITLE_COLUMN
_letter:
    ld a, (de)
    inc de
    or a
    jr z, _help
    push de
    push bc
    call big_char
    pop bc
    pop de
    ld a, c
    add a, 4
    ld c, a
    jr _letter
_help:
    ld bc, 256 * (HELP_ROW - 8) + 3
    ld de, 148 * 256 + 26
    call clear_box
    ld de, help_text
    ld bc, HELP_ROW * 256 + 5
_line:
    ld a, (de)
    or a
    jr z, _lines_done
    call print
    ld c, 5
    ld a, b
    add a, 16
    ld b, a
    jr _line
_lines_done:
    ld de, start_text
    ld bc, 256 * (GOAL_ROW + 16)
    call print_centred
    ld bc, 32                       ; The status line.
    ld e, c
    ld c, 0
    ld d, 8
    call clear_box
    ld hl, song_title
    call play_music
_loop:
    ld a, (goal_choice)
    ld hl, goals
    call add_hl_a
    ld a, (hl)
    ld (goal), a
    ld c, 1
    ld de, goal_text
    ld b, GOAL_ROW
    call show_line
    ld a, (two_players)
    inc a
    ld c, 0
    ld de, players_text
    ld b, PLAYERS_ROW
    call show_line
_wait:
    call present
    call random                     ; Every arena is different.
    call read_input
    call any_press
    ld e, a
    and BUTTONS_GO
    jp nz, match
    ld hl, menu_line
    ld a, e
    and BUTTONS_UP_DOWN
    jr nz, _flip
    ld a, e
    and BUTTONS_LEFT_RIGHT
    jr z, _wait
    ld a, (hl)
    or a
    ld hl, two_players
    jr z, _flip
    ld hl, goal_choice
    bit BTN_LEFT, e
    jr nz, _less
    inc (hl)
    inc (hl)
_less:
    dec (hl)
    ld a, (hl)
    and GOALS - 1
    jr _set
_flip:
    ld a, (hl)
    xor 1
_set:
    ld (hl), a
    ld a, SFX_CHANGE
    call play_sfx
    jp _loop

; Line C of the menu in row B: the text at DE and the number A, which is marked if the line is
; selected.
show_line:
    push af
    ld a, (menu_line)
    cp c
    ld hl, '<' * 256 + '>'
    jr z, _selected
    ld hl, ' ' * 256 + ' '
_selected:
    ld c, 6
    push hl
    call print
    pop hl
    ld a, h
    call print_char
    ld a, ' '
    call print_char
    pop af
    push hl
    push bc
    ld de, bar
    call two_digits
    pop bc
    ld a, (bar)
    call print_char
    ld a, (bar + 1)
    call print_char
    ld a, ' '
    call print_char
    pop hl
    ld a, l
    jp print_char

; Draw the character A with 32 x 32 pixels at row B, byte column C.
big_char:
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex de, hl
    call shadow_address
    ld c, 8
_font_row:
    ld b, 4
_line:
    push bc
    push hl
    ld a, (de)
    ld b, 4
_column:
    ; Two pixels of the font are one byte.
    push af
    and 3
    push hl
    ld hl, wide_pixels
    call add_hl_a
    ld a, (hl)
    pop hl
    ld (hl), a
    inc hl
    pop af
    rrca
    rrca
    djnz _column
    pop hl
    ld bc, 32
    add hl, bc
    pop bc
    djnz _line
    inc de
    dec c
    jr nz, _font_row
    ret

wide_pixels:
    db $00, $0F, $F0, $FF

; Make D rows from row B on black, in E byte columns from C on.
clear_box:
    call mark_area
    call shadow_address
_row:
    push hl
    ld b, e
_byte:
    ld (hl), 0
    inc hl
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _row
    ret

; --- Match -------------------------------------------------------------------

END_FRAMES:         equ 70          ; After the last kill.

match:
    call stop_music
    ld a, SFX_SPAWN
    call play_sfx
    ; The time at which it starts makes the arena different.
    ld hl, (seed)
    ld a, (frame_count)
    xor h
    ld h, a
    or l
    jr nz, _seeded
    inc l
_seeded:
    ld (seed), hl
    call new_arena
    call start_worms
    call reset_bar
_frame:
    call match_frame
    ld a, (goal)
    ld b, a
    ld a, (worm1 + W_KILLS)
    cp b
    jr nc, _over
    ld a, (worm2 + W_KILLS)
    cp b
    jr c, _frame
_over:
    ld b, END_FRAMES
_end:
    push bc
    call match_frame
    pop bc
    djnz _end
    ; The winner is the one with more kills.
    ld bc, 104 * 256 + 6
    ld de, 48 * 256 + 20
    call clear_box
    ld a, (worm2 + W_KILLS)
    ld b, a
    ld a, (worm1 + W_KILLS)
    cp b
    ld de, draw_text
    jr z, _winner
    ld de, win1_text
    jr nc, _winner
    ld de, win2_text
    ld a, (two_players)
    or a
    jr nz, _winner
    ld de, bot_text
_winner:
    ld b, 116
    call print_centred
    ld de, start_text
    ld b, 132
    call print_centred
    ld hl, song_won
    call play_music
    ld b, 25                        ; Someone may still be shooting.
_pause:
    push bc
    call present
    call read_input
    pop bc
    djnz _pause
_wait:
    call present
    call read_input
    call any_press
    and BUTTONS_GO
    jr z, _wait
    jp title

win1_text:
    db "PLAYER 1 WINS", 0
win2_text:
    db "PLAYER 2 WINS", 0
bot_text:
    db "COMPUTER WINS", 0
draw_text:
    db "A DRAW", 0

match_frame:
    call read_input
    ; Start and Select together leave the match.
    ld hl, inputs
    ld a, (hl)
    call _leave
    inc hl
    ld a, (hl)
    call _leave
    call erase_sprites
    call bot
    call update_worms
    call update_shots
    call draw_objects
    call draw_bar
    jp present
_leave:
    and BUTTONS_SHIFT
    cp BUTTONS_SHIFT
    ret nz
    jp title                        ; This sets the stack pointer.
