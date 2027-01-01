; --- Title -------------------------------------------------------------------

TITLE_MIDDLE:       equ 64          ; Here the picture changes from white to black.
LOGO_ROW:           equ TITLE_MIDDLE - 24
MENU_ROW:           equ 112
MENU_COLUMN:        equ 4
CHOICE_COLUMN:      equ 12
HELP_ROW:           equ 160
START_ROW:          equ 232
IDLE_TIME:          equ 768         ; Frames until the computer plays against itself.
DEMO_LEVEL:         equ 2

title_text:
    db "NEGATIVE"
menu_text:
    db "NIGHT", 0
    db "TIME", 0
rival_names:
    db "< PLAYER 2   >", 0
    db "< CPU EASY   >", 0
    db "< CPU NORMAL >", 0
    db "< CPU HARD   >", 0
NAME_SIZE:          equ 15
length_names:
    db "< 1 MINUTE   >", 0
    db "< 2 MINUTES  >", 0
    db "< 3 MINUTES  >", 0
help_text:
    db "A     SHOOT OR DIG", 0
    db "      LARGER AFTER A PAUSE", 0
    db "B     JUMP, ALSO OFF WALLS", 0
    db "START PAUSE", 0
    db 0
start_text:
    db "PRESS A", 0

title:
    ld sp, STACK_TOP
    call stop_music
    ld hl, rects
    ld (rects_next), hl
    call reset_players
    ; Half white and half black.
    ld hl, SHADOW
    call _background
    ld hl, GROUND
    call _background
    call clear_objects
    ld bc, 0
    ld de, 32                       ; 256 rows
    call mark_area
    ; The letters are inverted as well.
    ld de, title_text
    ld bc, LOGO_ROW * 256 + 4
_letter:
    push de
    push bc
    ld a, (de)
    call big_char
    pop bc
    pop de
    inc de
    inc c
    inc c
    inc c
    ld a, c
    cp 4 + 8 * 3
    jr nz, _letter
    ld de, menu_text
    ld bc, MENU_ROW * 256 + MENU_COLUMN
    call print
    ld bc, 256 * (MENU_ROW + 16) + MENU_COLUMN
    call print
    ld de, help_text
    ld b, HELP_ROW
_line:
    ld c, 3
    ld a, (de)
    or a
    jr z, _lines_done
    call print
    ld a, b
    add a, 14
    ld b, a
    jr _line
_lines_done:
    ld de, start_text
    ld b, START_ROW
    call print_centred
    ; Both players stand on the same line.
    ld ix, player1
    ld (ix + P_X + 1), 16
    ld (ix + P_Y + 1), TITLE_MIDDLE - 6
    ld (ix + P_GROUNDED), 1
    ld ix, player2
    ld (ix + P_X + 1), 239
    ld (ix + P_Y + 1), TITLE_MIDDLE + 5
    ld (ix + P_GROUNDED), 1
    ld (ix + P_LEFT), 1
    ld hl, song_title
    call play_music
_changed:
    ld hl, 0
    ld (idle), hl
    ld a, (rival)
    ld hl, rival_names
    ld b, MENU_ROW
    call _choice
    ld a, (length)
    ld hl, length_names
    ld b, MENU_ROW + 16
    call _choice
_wait:
    call erase_sprites
    ld hl, player1 + P_STEP
    inc (hl)
    ld hl, player2 + P_STEP
    inc (hl)
    call draw_players
    call present
    call random                     ; Every arena is different.
    call read_input
    call any_press
    ld e, a
    or a
    jr nz, _pressed
    ld hl, (idle)
    inc hl
    ld (idle), hl
    ld a, h
    cp IDLE_TIME / 256
    jr nz, _wait
    ld a, 1
    jp match
_pressed:
    and BUTTONS_GO
    ld a, 0
    jp nz, match
    ld hl, menu_row
    ld a, e
    and $0C
    jr z, _not_row
    ld a, (hl)
    xor 1
    ld (hl), a
    jr _sound
_not_row:
    ld a, (hl)
    ld c, 4                         ; Number of choices
    or a
    jr z, _first
    dec c
_first:
    ld hl, choices
    call add_hl_a
    ld a, (hl)
    bit BTN_LEFT, e
    jr nz, _less
    bit BTN_RIGHT, e
    jr z, _wait
    inc a
    cp c
    jr c, _set
    xor a
    jr _set
_less:
    sub 1
    jr nc, _set
    ld a, c
    dec a
_set:
    ld (hl), a
_sound:
    ld a, SFX_MENU
    call play_sfx
    jp _changed
_background:
    ld d, h
    ld e, l
    inc e
    ld bc, TITLE_MIDDLE * 32
    ld (hl), $FF
    ldir
    ld bc, 32 * (256 - TITLE_MIDDLE) - 1
    ld (hl), 0
    ldir
    ret
_choice:
    ; Print name A from HL in row B.  The selected row is inverted.
    ld d, a
    add a, a
    add a, a
    add a, a
    add a, a
    sub d                           ; * NAME_SIZE
    call add_hl_a
    ex de, hl
    ld a, (menu_row)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, MENU_ROW
    cp b
    ld a, 0
    jr nz, _not_selected
    dec a
_not_selected:
    ld (text_xor), a
    ld c, CHOICE_COLUMN
    call print
    xor a
    ld (text_xor), a
    ret

; Invert the pixels of the character A with 24 x 48 pixels at row B, byte column C.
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
    ld b, 8
_font_row:
    push bc
    push de
    ld a, (de)
    ; Every pixel 3 times, in CDE.
    ld b, 8
_pixel:
    rra
    push af
    rr c
    rr d
    rr e
    pop af
    push af
    rr c
    rr d
    rr e
    pop af
    push af
    rr c
    rr d
    rr e
    pop af
    djnz _pixel
    ld b, 6
_line:
    push bc
    ld a, (hl)
    xor e
    ld (hl), a
    inc hl
    ld a, (hl)
    xor d
    ld (hl), a
    inc hl
    ld a, (hl)
    xor c
    ld (hl), a
    ld bc, 30
    add hl, bc
    pop bc
    djnz _line
    pop de
    inc de
    pop bc
    djnz _font_row
    ret

; Black box with a white frame: D rows from row B on, in E byte columns from C on.  Keeps BC
; and DE.
box:
    push bc
    push de
    call mark_area
    call shadow_address
    push hl
    ld b, d
_row:
    push bc
    ld a, b
    ld bc, $0240                    ; The frame at the sides,
    cp 2
    jr z, _white
    inc a
    cp d
    jr z, _white
    dec a
    jr _not_second
_white:
    ld bc, $FE7F                    ; or the whole row,
    jr _draw
_not_second:
    cp d
    jr z, _black
    dec a
    jr nz, _draw
_black:
    ld bc, 0                        ; or nothing at the outer edge.
_draw:
    push hl
    push de
    ld (hl), b
    inc l
    ld a, b                         ; Inside
    inc a
    inc a
    ld a, 0
    jr nz, _inside
    dec a
_inside:
    dec e
    dec e
_byte:
    ld (hl), a
    inc l
    dec e
    jr nz, _byte
    ld (hl), c
    pop de
    pop hl
    ld bc, 32
    add hl, bc
    pop bc
    djnz _row
    pop hl
    pop de
    pop bc
    ret

; --- Match -------------------------------------------------------------------

END_FRAMES:         equ 60
RESULT_TIME:        equ 400         ; Frames, when the computer plays against itself.
BOX_ROW:            equ 112

; A = 1 if the computer plays against itself.
match:
    ld (demo), a
    call stop_music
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
    call start_players
    ld a, (demo)
    or a
    ld a, (rival)
    jr z, _game
    ld a, DEMO_LEVEL
    ld (player1 + P_CPU), a
_game:
    ld (player2 + P_CPU), a
    xor a
    ld (bulb), a
    ld hl, BULB_FIRST
    ld (bulb_time), hl
    ld a, (length)
    inc a
    ld b, a
    xor a
_minutes:
    add a, 60
    djnz _minutes
    ld l, a
    ld h, 50
    ld (time_left), hl
    call reset_bar
    call draw_bar
    call draw_objects
    ld de, ready_text
    call show_message
    ld b, 60
    call wait_frames
    call hide_message
    ld a, SFX_SPAWN
    call play_sfx
    ld a, (demo)
    or a
    ld hl, song_match
    call z, play_music
_frame:
    call read_input
    call any_press
    ld b, a
    ld a, (demo)
    or a
    jr z, _no_demo
    ld a, b
    or a
    jp nz, leave
_no_demo:
    bit BTN_START, b
    call nz, pause
    call match_frame
    ld a, (time_left)
    or a
    jr nz, _frame
    call draw_bar
    call stop_music
    ld a, SFX_END
    call play_sfx
    ld de, time_text
    call show_message
    ld b, END_FRAMES
    call wait_frames
    call hide_message
    jp result

match_frame:
    call erase_sprites
    call update_players
    call update_shots
    call update_bulb
    ; Time
    ld hl, time_left + 1
    dec (hl)
    jr nz, _same_second
    ld (hl), 50
    dec hl
    dec (hl)
    ld a, (hl)
    cp 11
    ld a, SFX_TICK
    call c, play_sfx
_same_second:
    call draw_objects
    ; This is not urgent.
    ld a, (blink)
    rra
    call c, draw_bar
    jp present

leave:
    xor a
    ld (demo), a
    jp title                        ; This sets the stack pointer.

pause:
    ld a, (music_on)
    push af
    call stop_music
    ld bc, BOX_ROW * 256 + 8
    ld de, 48 * 256 + 16
    call box
    ld de, pause_text
    ld b, BOX_ROW + 12
    call print_centred
    ld de, quit_text
    ld b, BOX_ROW + 28
    call print_centred
_wait:
    call present
    call read_input
    call any_press
    bit BTN_SELECT, a
    jr nz, leave
    bit BTN_START, a
    jr z, _wait
    pop af
    ld (music_on), a
    call hide_message
    ; The inputs are old now.
    jp read_input

pause_text:
    db "PAUSE", 0
quit_text:
    db "SELECT: QUIT", 0
ready_text:
    db "READY", 0
time_text:
    db "TIME UP", 0

; The text at DE in a box.
show_message:
    push de
    ld bc, 256 * (BOX_ROW + 8) + 11
    ld de, 24 * 256 + 9
    call box
    pop de
    ld b, BOX_ROW + 16
    jp print_centred

; Remove all kinds of boxes.  The sprites there come back in the next frame.
hide_message:
    ld bc, BOX_ROW * 256 + 8
    ld de, 48 * 256 + 16
    call restore_area
    jp mark_area

wait_frames:
    push bc
    call present
    call read_input
    pop bc
    djnz wait_frames
    ret

; --- Result ------------------------------------------------------------------

RESULT_ROW:         equ 92

result:
    ld bc, RESULT_ROW * 256 + 5
    ld de, 84 * 256 + 22
    call box
    ; The difference to one half decides.
    ld hl, (white)
    ld de, 128 * ARENA_ROWS
    or a
    sbc hl, de
    ld de, draw_text
    jr z, _winner
    ld de, day_text
    jr nc, _winner
    xor a                           ; HL = -HL
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ld de, night_text
_winner:
    push hl
    ld b, RESULT_ROW + 12
    call print_centred
    ; Percent
    ld hl, share_text
    ld de, bar
    ld bc, SHARE_SIZE
    ldir
    call percent
    ld de, bar + 4
    call two_digits
    ld a, 100
    sub b
    ld de, bar + 16
    call two_digits
    ld de, bar
    ld b, RESULT_ROW + 30
    call print_centred
    ; The lead is twice the difference.
    pop hl
    add hl, hl
    ld de, bar
    call five_digits
    ld hl, lead_text
    ld bc, LEAD_SIZE
    ldir
    ld de, bar
    ld b, RESULT_ROW + 44
    call print_centred
    ld de, start_text
    ld b, RESULT_ROW + 64
    call print_centred
    ld a, (demo)
    or a
    ld hl, song_won
    call z, play_music
    ld b, 30                        ; Someone may still be shooting.
    call wait_frames
    ld hl, RESULT_TIME
_wait:
    push hl
    call present
    call read_input
    pop hl
    call any_press_keep
    and BUTTONS_GO
    jp nz, leave
    ld a, (demo)
    or a
    jr z, _wait
    dec hl
    ld a, h
    or l
    jr nz, _wait
    jp leave

day_text:
    db "DAY WINS", 0
night_text:
    db "NIGHT WINS", 0
draw_text:
    db "A DRAW", 0
share_text:
    db "DAY   %   NIGHT   %", 0
SHARE_SIZE:         equ $ - share_text
lead_text:
    db " PIXELS AHEAD", 0
LEAD_SIZE:          equ $ - lead_text

any_press_keep:
    push hl
    call any_press
    pop hl
    ret

; Write HL to DE, without leading zeros.
five_digits:
    ld b, 5
    ld c, 0                         ; Not 0 after the first digit.
    push de
    ld de, powers
_digit:
    push bc
    ex de, hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ex de, hl
    ld a, -1
    or a
_count:
    inc a
    or a
    sbc hl, bc
    jr nc, _count
    add hl, bc
    pop bc
    push af
    or c
    jr z, _skip
    ld c, 1
_show:
    pop af
    add a, '0'
    ex (sp), hl
    ld (hl), a
    inc hl
    ex (sp), hl
    jr _next
_skip:
    ld a, b
    dec a
    jr z, _show                     ; The last digit is always there.
    pop af
_next:
    djnz _digit
    pop de
    ret
powers:
    dw 10000, 1000, 100, 10, 1

