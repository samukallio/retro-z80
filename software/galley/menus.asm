; --- Title --------------------------------------------------------------------

LETTER_ROW:         equ 12
LETTER_COLUMN:      equ 4
MENU_ROW:           equ 68
MENU_STEP:          equ 14
MENU_COLUMN:        equ 11
MENU_COUNT:         equ 3
PICTURE_ROW:        equ 120

title:
    ld sp, STACK_TOP
    call clear_screen
    ld hl, title_picture
    ld de, SHADOW + PICTURE_ROW * 32
    call show_picture
    ld de, menu_text
    ld bc, MENU_ROW * 256 + MENU_COLUMN
    call print
    ld bc, 256 * (MENU_ROW + MENU_STEP) + MENU_COLUMN
    call print
    ld bc, 256 * (MENU_ROW + 2 * MENU_STEP) + MENU_COLUMN
    call print
    ld hl, song_title
    call play_music
    ; The last choice
    ld a, (choice)
    ld (cursor), a
    ld c, 0
_first:
    push bc
    call wave_letter
    pop bc
    inc c
    ld a, c
    cp 6
    jr nz, _first
_loop:
    call read_input
    call random                     ; The orders are different in every game.
    ; The letters go up and down on the waves, one of them per frame.
    ld a, (blink)
    and 7
    cp 6
    ld c, a
    call c, wave_letter
    ld bc, MENU_ROW * 256 + MENU_COLUMN - 2
    call draw_cursor
    call present
    ld a, MENU_COUNT
    call move_cursor
    jr z, _loop
    ld a, (cursor)
    ld (choice), a
    cp 2
    jp z, help
    inc a
    ld (players), a
    xor a
    ld (cursor), a
    ; Go to the first kitchen without a star.
_next:
    ld a, (cursor)
    inc a
    cp KITCHEN_COUNT
    jr nc, _chosen
    dec a
    call kitchen_stars
    jr z, _chosen
    ld hl, cursor
    inc (hl)
    jr _next
_chosen:
    jp chart

; Letter number C of the name, which has 32 x 32 pixels.
wave_letter:
    ld a, (blink)
    rrca
    rrca
    rrca
    and $1F
    ld b, a
    ld a, c
    add a, a
    add a, a
    add a, b
    and 15
    ld hl, letter_waves
    call add_hl_a
    ld a, LETTER_ROW
    add a, (hl)
    ld b, a
    ld a, c
    ld de, title_text
    add a, e
    ld e, a
    adc a, d
    sub e
    ld d, a
    ld a, (de)
    push af
    ld a, c
    add a, a
    add a, a
    add a, LETTER_COLUMN
    ld c, a
    push bc
    ; 2 empty rows above and below it are enough, because it does not move faster.
    dec b
    dec b
    ld de, $0204
    push bc
    call clear_area
    pop bc
    ld a, b
    add a, 34
    ld b, a
    ld de, $0204
    call clear_area
    pop bc
    pop af

; Draw the character A with 32 x 32 pixels at row B, byte column C.
big_char:
    call glyph
    ex de, hl
; The same for the 8 bytes at DE.
big_glyph:
    push bc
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
    set 5, h
    ld (hl), a
    res 5, h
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
    pop bc
    ld de, $2004
    jp mark_area

wide_pixels:
    db $00, $0F, $F0, $FF
letter_waves:
    db 0, 0, 1, 3, 5, 7, 8, 8, 8, 8, 7, 5, 3, 1, 0, 0

; Unpack HL to DE, and copy everything to BACK.
show_picture:
    call unpack
    ld hl, SHADOW
    ld de, BACK
    ld bc, $2000
    ldir
    ret

; An arrow for the line (cursor) of MENU_COUNT, the first one at row B, byte column C.
draw_cursor:
    ld d, MENU_COUNT
    ld a, (cursor)
    ld e, a
_line:
    ld a, e
    or a
    ld a, '>'
    jr z, _here
    ld a, ' '
_here:
    call print_char
    dec c
    ld a, b
    add a, MENU_STEP
    ld b, a
    dec e
    dec d
    jr nz, _line
    ret

; Move the cursor in a menu with A lines.  Z is clear if A or start was pressed.
move_cursor:
    ld c, a
    call any_press
    ld b, a
    and 1 << BTN_UP | 1 << BTN_DOWN | 1 << BTN_SELECT
    jr z, pressed_start
    bit BTN_UP, b
    ld a, 1
    jr z, _down
    ld a, c
    dec a
_down:
    ld hl, cursor
    add a, (hl)
    cp c
    jr c, _in_menu
    sub c
_in_menu:
    ld (hl), a
    ld a, SFX_CHANGE
    call play_sfx
; Z is clear if B has the bit of A or start.
pressed_start:
    ld a, b
    and 1 << BTN_A | 1 << BTN_START
    ret

; Wait until A or start is pressed.  Somebody may still be busy with the game at first.
wait_for_start:
    ld b, 30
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
    ld b, a
    call pressed_start
    jr z, _wait
    ld a, SFX_TAKE
    jp play_sfx

; --- How to play --------------------------------------------------------------

help:
    call clear_screen
    ld hl, help_lines
_line:
    ld a, (hl)
    or a
    jr z, _pictures
    ld b, a
    inc hl
    ld c, (hl)
    inc hl
    ex de, hl
    call print
    ex de, hl
    jr _line
_pictures:
    inc hl
    ld a, (hl)
    or a
    jr z, _done
    ld b, a
    inc hl
    ld c, (hl)
    inc hl
    ld a, (hl)
    push hl
    call draw_icon
    pop hl
    jr _pictures
_done:
    call wait_for_start
    jp title

; Draw the picture A at row B, byte column C: an item, $80 + a tile, or $C0 + a sign.  Changes
; everything.
draw_icon:
    push bc
    push af
    call shadow_address
    set 5, h
    ld (drawn_address), hl
    pop af
    bit 7, a
    jr z, _item
    bit 6, a
    jr nz, _sign
    and $7F
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, gfx_tiles
    add hl, de
    ex de, hl
    ld hl, (drawn_address)
    ld b, 16
_row:
    ld a, (de)
    inc de
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    ld (hl), a
    push de
    ld de, 31
    add hl, de
    pop de
    djnz _row
    jr _show
_sign:
    and $3F
    call draw_sign
    jr _show
_item:
    call draw_item
_show:
    pop bc
    ld de, $1002
    jp restore_area

; --- Chart --------------------------------------------------------------------

CHART_ROW:          equ 52
CHART_ROWS:         equ 52          ; From one line of kitchens to the next.
CHART_COLUMN:       equ 4
CHART_COLUMNS:      equ 7

; Choose a kitchen.
chart:
    ld sp, STACK_TOP
    call clear_screen
    ld hl, song_title
    ld a, (music_on)
    or a
    call z, play_music
    ld de, chart_text
    ld b, 12
    call print_centred
    ld a, (players)
    dec a
    ld de, menu_text
    call nz, skip_text
    ld b, 26
    call print_centred
    ; The route
    ld c, 0
_kitchen:
    push bc
    call draw_stop
    pop bc
    inc c
    ld a, c
    cp KITCHEN_COUNT
    jr nz, _kitchen
    call show_choice
_loop:
    call read_input
    call random
    ; An arrow over the kitchen
    call erase_all
    ld a, (cursor)
    call stop_place
    ld a, (blink)
    rrca
    rrca
    rrca
    and 3
    bit 1, a
    jr z, _up
    xor 3
_up:
    add a, b
    sub 19
    ld b, a
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, 4
    ld c, a
    ld a, SIGN_ARROW
    call sign_at
    call present
    call any_press
    ld b, a
    and 1 << BTN_B | 1 << BTN_SELECT
    jp nz, title
    ld a, (cursor)
    ld c, a
    bit BTN_LEFT, b
    jr z, _1
    dec c
_1:
    bit BTN_RIGHT, b
    jr z, _2
    inc c
_2:
    bit BTN_UP, b
    jr z, _3
    ld a, c
    sub 4
    ld c, a
_3:
    bit BTN_DOWN, b
    jr z, _4
    ld a, c
    add a, 4
    ld c, a
_4:
    ld a, (cursor)
    cp c
    jr z, _start
    ld a, c
    cp KITCHEN_COUNT
    jr nc, _loop
    push bc
    call is_open
    pop bc
    ld a, SFX_NO
    jr z, _closed
    ld a, (cursor)
    push af
    ld a, c
    ld (cursor), a
    pop af
    ld c, a
    call draw_stop
    ld a, (cursor)
    ld c, a
    call draw_stop
    call show_choice
    ld a, SFX_CHANGE
_closed:
    call play_sfx
    jp _loop
_start:
    call pressed_start
    jp z, _loop
    ld a, (cursor)
    ld (kitchen), a
    jp card

; Row B, byte column C of kitchen number A on the chart.
stop_place:
    ld b, a
    and 3
    ld c, a
    add a, a
    add a, a
    add a, a
    sub c
    add a, CHART_COLUMN
    ld c, a
    ld a, b
    rrca
    rrca
    and 3
    ld b, a
    ld a, CHART_ROW
    jr z, _first
_row:
    add a, CHART_ROWS
    djnz _row
_first:
    ld b, a
    ret

; HL = stars of kitchen number A for this number of players.
record_address:
    ld hl, record_stars
    call add_hl_a
    ld a, (players)
    dec a
    ret z
    ld a, KITCHEN_LIMIT
    jp add_hl_a

; A = stars of kitchen number A.  Z is set if there are none.
kitchen_stars:
    call record_address
    ld a, (hl)
    or a
    ret

; Z is clear if kitchen number A can be played: the one before needs a star.
is_open:
    or a
    jr z, _open
    dec a
    jr kitchen_stars
_open:
    inc a
    ret

; Draw kitchen number C on the chart.
draw_stop:
    ld a, c
    push bc
    call stop_place
    pop de                          ; E = number
    push de
    push bc
    ; The way to the next one: a line, which does not look like the stars.
    ld a, e
    and 3
    cp 3
    jr z, _no_way
    push bc
    push de
    ld a, b
    add a, 11
    ld b, a
    inc c
    inc c
    inc c
    ld de, $0204
    ld a, $FF
    call fill_area
    pop de
    pop bc
_no_way:
    ; A frame if it is open, and white if it is chosen.
    ld a, (cursor)
    cp e
    ld a, $FF
    jr z, _fill
    xor a
_fill:
    push de
    push bc
    ld de, $1803
    call fill_area
    pop bc
    pop de
    push bc
    ld a, e
    call is_open
    pop bc
    push bc
    call nz, _frame
    pop bc
    ; Its number
    ld a, b
    add a, 8
    ld b, a
    inc c
    pop hl
    pop de
    push de
    push hl
    ld a, e
    inc a
    cp 10
    jr c, _one_digit
    add a, '0' - 10
    call _two_digits
    jr _numbered
_one_digit:
    add a, '0'
    call _digit
_numbered:
    pop bc
    pop de
    ; The stars
    ld a, e
    call is_open
    ret z
    ld a, b
    add a, 27
    ld b, a
    ld a, e
    call kitchen_stars
    dec c
    jp draw_stars
; White on black, or black on white.  It is in the middle for one digit.
_digit:
    push bc
    push af
    call shadow_address
    pop af
    push hl
    call glyph
    pop de
    ex de, hl
    ld b, 8
_row:
    ld a, (de)
    xor (hl)
    ld (hl), a
    inc de
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    pop bc
    inc c
    ret
; A 1 and the digit A, half a column further to the left.
_two_digits:
    dec c
    push af
    call shadow_address
    pop af
    push hl
    call glyph
    push hl
    ld a, '1'
    call glyph
    ex de, hl
    pop bc
    pop hl
    ld a, 8
_two_row:
    push af
    ld a, (de)
    inc de
    call _shifted
    ld a, (bc)
    inc bc
    call _shifted
    ld a, l
    add a, 30
    ld l, a
    jr nc, _same
    inc h
_same:
    pop af
    dec a
    jr nz, _two_row
    ret
; The 8 pixels A begin in the middle of the byte HL.
_shifted:
    rlca
    rlca
    rlca
    rlca
    push af
    and $F0
    xor (hl)
    ld (hl), a
    inc l
    pop af
    and $0F
    xor (hl)
    ld (hl), a
    ret
; A frame of 24 x 24 pixels at row B, byte column C.
_frame:
    call shadow_address
    call _line
    ld b, 22
_side:
    ld a, (hl)
    or 1
    ld (hl), a
    inc l
    inc l
    ld a, (hl)
    or $80
    ld (hl), a
    ld de, 30
    add hl, de
    djnz _side
_line:
    ld a, $FF
    ld (hl), a
    inc l
    ld (hl), a
    inc l
    ld (hl), a
    ld de, 30
    add hl, de
    ret

; Name, record and goals of the kitchen at the cursor.
show_choice:
    ld bc, 212 * 256
    ld de, $2820
    call clear_area
    ld a, (cursor)
    ld (kitchen), a
    call kitchen_name
    ld b, 214
    call print_centred
    ld a, (kitchen)
    call kitchen_stars
    ld de, no_record_text
    jr z, _print
    call best_score
    ld de, best_text
    ld bc, 230 * 256 + 11
    push hl
    call print
    pop hl
    push bc
    call number
    pop bc
    jp print
_print:
    ld b, 230
    jp print_centred

; HL = the best score in the kitchen, and DE = its address.
best_score:
    ld a, (kitchen)
    ld b, a
    ld a, (players)
    dec a
    ld a, b
    jr z, _alone
    add a, KITCHEN_LIMIT
_alone:
    add a, a
    ld hl, record_scores
    call add_hl_a
    ld d, h
    ld e, l
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; DE = name of the kitchen, which comes after all other data.  After it come its texts.
kitchen_name:
    call kitchen_dishes
_dish:
    ld a, (hl)
    inc hl
    or a
    jr nz, _dish
    ex de, hl
    ret

; HL = list of the dishes, with a 0 at the end.
kitchen_dishes:
    call kitchen_data
    ld de, 7 + 8 + 12
    add hl, de
_run:
    ld a, (hl)
    inc hl
    inc hl
    or a
    jr nz, _run
    dec hl
_wave:
    ld a, (hl)
    inc hl
    or a
    jr nz, _wave
    ret

; --- Card ---------------------------------------------------------------------

CARD_TEXT_ROW:      equ 26
CARD_ROW:           equ 64
CARD_STEP:          equ 25

; What is new in this kitchen, and how to make the dishes.
card:
    call clear_screen
    call kitchen_name
    ld b, 8
    call print_centred
    ld b, CARD_TEXT_ROW
    call print_centred
    ld b, CARD_TEXT_ROW + 11
    call print_centred
    ld b, CARD_TEXT_ROW + 22
    call print_centred
    call kitchen_dishes
    ld b, CARD_ROW
_dish:
    ld a, (hl)
    inc hl
    or a
    jr z, _goals
    push hl
    push bc
    call draw_recipe
    pop bc
    pop hl
    ld a, b
    add a, CARD_STEP
    ld b, a
    jr _dish
_goals:
    ld a, (kitchen)
    call kitchen_data
    ld de, 7 + 8
    add hl, de
    ld a, (players)
    dec a
    jr z, _alone
    ld de, 6
    add hl, de
_alone:
    ; 1, 2 and 3 stars, and the scores for them
    ld c, 2
    ld a, 1
_goal:
    push af
    ld b, a
_star:
    push bc
    push hl
    ld b, 200
    ld hl, gfx_star
    call print_glyph
    pop hl
    pop bc
    inc c
    djnz _star
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    push bc
    ex de, hl
    call number
    pop bc
    ld b, 200
    inc c
    call print
    pop hl
    pop af
    inc a
    ld c, 11
    cp 2
    jr z, _goal
    ld c, 21
    cp 3
    jr z, _goal
    ld de, start_text
    ld b, 226
    call print_centred
    call wait_for_start
    jp new_game

; Draw how to make the dish A, at row B.
draw_recipe:
    ld (menu), a
    sub I_D_FILLET
    ld hl, recipes
    call word_at
    ld c, 3
_step:
    ld a, (hl)
    or a
    jr z, _dish
    inc hl
    push hl
    push bc
    cp $FE
    jr z, _plus
    call draw_icon
    pop bc
    jr _next
_plus:
    ld a, '+'
    call _symbol
    pop bc
    dec c
_next:
    inc c
    inc c
    inc c
    pop hl
    jr _step
_dish:
    push bc
    ld a, '='
    call _symbol
    pop bc
    inc c
    inc c
    ld a, (menu)
    jp draw_icon
_symbol:
    push af
    ld a, b
    add a, 4
    ld b, a
    pop af
    jp print_char

; --- Game ---------------------------------------------------------------------

READY_FRAMES:       equ 60

new_game:
    call clear_screen
    call load_kitchen
    xor a
    ld (active), a
    ld (broken_time), a
    call draw_frame
    call draw_kitchen
    ld a, (kitchen)
    ld hl, kitchen_songs
    call word_at
    call play_music
    ld de, ready_text
    call show_text
    ld b, READY_FRAMES
_ready:
    push bc
    call read_input
    ld a, 1
    ld (tape_wait), a               ; The tape stands still.
    call draw_game
    call present
    pop bc
    djnz _ready
    ld a, TAPE_FRAMES
    ld (tape_wait), a
    call kitchen_name
    call show_text

game_loop:
    call read_input
    call any_press
    bit BTN_START, a
    call nz, pause
    call game_step
    jr c, time_over
    call draw_game
    call present
    ; The music hurries at the end.
    ld a, (minutes)
    or a
    jr nz, game_loop
    ld a, (seconds)
    cp $20
    jr nc, game_loop
    ld a, 1
    ld (music_fast), a
    jr game_loop

; Show the text DE below the kitchen.
show_text:
    ld bc, TEXT_ROW * 256
    push de
    ld de, $0820
    call clear_area
    pop de
    ld b, TEXT_ROW
    jp print_centred

pause:
    ld de, pause_text
    call show_text
_wait:
    call present
    call read_input
    call any_press
    bit BTN_SELECT, a
    jr nz, _leave
    bit BTN_START, a
    jr z, _wait
    call kitchen_name
    call show_text
    ; Nobody does anything because of this button.
    ld hl, 0
    ld (presses), hl
    ret
_leave:
    ld a, (kitchen)
    ld (cursor), a
    jp chart                        ; This sets the stack pointer.

time_over:
    call stop_music
    ld a, SFX_BELL
    call play_sfx
    ld de, over_text
    call show_text
    ld b, 75
_frame:
    push bc
    call present
    pop bc
    djnz _frame

; --- Result -------------------------------------------------------------------

    call count_stars
    ld (stars), a
    call save_record
    call clear_screen
    ld a, (stars)
    or a
    ld hl, song_win
    jr nz, _song
    ld hl, song_lose
_song:
    call play_music
    call kitchen_name
    ld b, 24
    call print_centred
    ld a, (stars)
    ld de, verdict_texts
    ld b, a
    inc b
    jr _which
_skip:
    call skip_text
_which:
    djnz _skip
    ld b, 44
    call print_centred
    ld hl, (score)
    ld de, score_text
    ld b, 112
    call print_result
    ld a, (served)
    ld l, a
    ld h, 0
    ld de, served_text
    ld b, 130
    call print_result
    ld a, (missed)
    ld l, a
    ld h, 0
    ld de, missed_text
    ld b, 144
    call print_result
    call best_score
    ld de, best_text
    ld b, 162
    call print_result
    ld a, (new_best)
    or a
    jr z, _old
    ld de, new_best_text
    ld b, 180
    call print_centred
_old:
    ; One star after the other
    ld c, 0
_star:
    push bc
    ld b, 25
_wait:
    push bc
    call present
    pop bc
    djnz _wait
    pop bc
    push bc
    ld a, c
    ld hl, stars
    cp (hl)
    ccf
    call big_star
    pop bc
    inc c
    ld a, c
    cp 3
    jr nz, _star
    ld de, start_text
    ld b, 222
    call print_centred
    call wait_for_start
    ld a, (kitchen)
    ld (cursor), a
    ld a, (stars)
    or a
    jp z, chart
    ld a, (cursor)
    inc a
    cp KITCHEN_COUNT
    jr z, ending
    ld (cursor), a
    jp chart

; Star number C of the result, with 32 x 32 pixels.  Carry is set if it is missing.
big_star:
    ld hl, gfx_big_no_star
    jr c, _missing
    ld a, SFX_DONE
    call play_sfx
    ld hl, gfx_big_star
_missing:
    ; Column 8, 14 and 20
    ld a, c
    add a, a
    ld c, a
    add a, a
    add a, c
    add a, 8
    ld c, a
    ld b, 66
    ld de, $2004
    jp draw_bitmap

; The text DE and the number HL at row B.
print_result:
    push hl
    ld c, 9
    call print
    pop hl
    push bc
    call number
    pop bc
    ld c, 20
    jp print

; --- Ending -------------------------------------------------------------------

ending:
    call clear_screen
    ld hl, harbour_picture
    ld de, SHADOW + 128 * 32
    call show_picture
    ld hl, song_ending
    call play_music
    ld de, ending_text
    ld b, 20
    call print_centred
    ld b, 32
    call print_centred
    ; All stars
    ld b, KITCHEN_COUNT
    ld c, 0
_kitchen:
    push bc
    ld a, b
    dec a
    call kitchen_stars
    pop bc
    add a, c
    ld c, a
    djnz _kitchen
    push bc
    ld l, c
    ld h, 0
    call number
    ld bc, 56 * 256 + 11
    call print
    ld de, of_text
    call print
    ld hl, gfx_star
    inc c
    call print_glyph
    pop bc
    ; What the captain says
    ld de, captain_texts
    ld a, c
    cp 20
    jr c, _says
    call skip_text
    call skip_text
    ld a, c
    cp 30
    jr c, _says
    call skip_text
    call skip_text
    ld a, c
    cp 36
    jr c, _says
    call skip_text
    call skip_text
_says:
    ld b, 78
    call print_centred
    ld b, 90
    call print_centred
    call wait_for_start
    jp title

; --- Records ------------------------------------------------------------------

; Keep the score and the stars, if they are better.
save_record:
    xor a
    ld (new_best), a
    call best_score
    push de
    ld de, (score)
    or a
    sbc hl, de
    pop hl
    jr nc, _stars
    ld (hl), e
    inc hl
    ld (hl), d
    ld a, 1
    ld (new_best), a
_stars:
    ld a, (kitchen)
    call record_address
    ld a, (stars)
    cp (hl)
    jr c, _not_better
    ld (hl), a
_not_better:
    call sum_records
    ld (records_sum), a
    ret

sum_records:
    ld hl, record_stars
    ld b, records_sum - record_stars
    ld a, $5A
_byte:
    add a, (hl)
    rlca
    inc hl
    djnz _byte
    ret

; After a reset, the records are still there.  Otherwise, the sum is wrong.
check_records:
    call sum_records
    cp (hl)
    ret z
    ld hl, record_stars
    ld b, records_sum - record_stars
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    call sum_records
    ld (hl), a
    ret
