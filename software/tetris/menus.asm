; --- Title -------------------------------------------------------------------

MODE_MARATHON:      equ 0
MODE_SPRINT:        equ 1
MODE_CPU:           equ 2
MODE_HUMAN:         equ 3
MENU_MUSIC:         equ 4
MENU_ITEMS:         equ 5
MUSIC_OFF:          equ 3

LOGO_ROW:           equ 8
MENU_ROW:           equ 82
MENU_STEP:          equ 12
PICTURE_ROW:        equ 256 - PICTURE_ROWS
SNOW_COUNT:         equ 24
SNOW_ROW:           equ PICTURE_ROW - 6
SNOW_END:           equ 246
IDLE_TIME:          equ 50 * 20

WELL_TOP_LARGE:     equ 8
WELL_TOP_SMALL:     equ 72

menu_names:
    db "MARATHON", 0
    db "SPRINT", 0
    db "VS COMPUTER", 0
    db "VS PLAYER 2", 0
    db "MUSIC", 0
music_names:
    db "KOROBEINIKI", 0
    db "ALLA TURCA", 0
    db "MOUNTAIN KING", 0
    db "OFF", 0
text_level:
    db "LEVEL ", 0
text_rows:
    db "40 LINES", 0
songs:
    dw song_korobeiniki, song_turca, song_king

title:
    xor a
    ld (demo), a
    call stop_music
    call clear_screen
    ld a, 12
    call build_tiles
    ld b, 6                         ; Until all of it is shown.
    call present_many
    ; The letters fall down one by one.  A button skips this.
    ld hl, LOGO
    ld c, 0                         ; Set after a button was pressed.
_letter:
    ld b, LOGO_ROW - 72
_fall:
    ld a, b
    add a, 12
    ld b, a
    push bc
    push hl
    call draw_letter
    pop hl
    pop bc
    ld a, b
    cp LOGO_ROW
    jr z, _landed
    ld a, c
    or a
    jr nz, _erase
    push bc
    push hl
    call present
    call read_input
    call any_press
    pop hl
    pop bc
    ld c, a
_erase:
    push bc
    push hl
    call erase_letter
    pop hl
    pop bc
    jr _fall
_landed:
    ld a, (hl)
    add a, a
    inc a
    call add_hl_a
    push bc
    push hl
    ld a, c
    or a
    jr nz, _quick
    ld a, 3
    ld (thump), a
    ld a, SFX_DROP
    call play_sfx
    ld b, 6
    call present_many
_quick:
    pop hl
    pop bc
    ld a, (hl)
    or a
    jr nz, _letter

    call draw_picture
    ld hl, flakes
    ld b, SNOW_COUNT
_flake:
    call random
    ld (hl), a                      ; Row, see move_snow.
    inc hl
    call random
    ld (hl), a
    inc hl
    ld (hl), b
    inc hl
    ld (hl), 0
    inc hl
    djnz _flake
    call menu_song
    call draw_menu
    ld hl, 0
    ld (idle), hl

_loop:
    call present
    call move_snow
    call random                     ; Games depend on the time spent here.
    call read_input
    ld hl, (idle)
    inc hl
    ld (idle), hl
    ld de, IDLE_TIME
    or a
    sbc hl, de
    jp z, start_demo
    call any_press
    jr z, _loop
    ld c, a
    ld hl, 0
    ld (idle), hl
    ld hl, menu_cursor
    bit BTN_UP, c
    jr z, _not_up
    ld a, (hl)
    dec a
    jp p, _move
    ld a, MENU_ITEMS - 1
    jr _move
_not_up:
    bit BTN_DOWN, c
    jr z, _not_down
    ld a, (hl)
    inc a
    cp MENU_ITEMS
    jr c, _move
    xor a
_move:
    ld (hl), a
    jr _changed
_not_down:
    ld a, c
    and 1 << BTN_START | 1 << BTN_A
    jr nz, _start
    ld a, c
    and 3
    jr z, _loop
    cp 3
    jr z, _loop
    sub 2                           ; Left: -1, right: 1
    jr nz, _change
    inc a
_change:
    call change_option
_changed:
    ld a, SFX_MOVE
    call play_sfx
    call draw_menu
    jr _loop
_start:
    ld a, (hl)
    cp MENU_MUSIC
    ld a, 1
    jr z, _change
    ld a, (hl)
    ld (mode), a
    ld a, SFX_GO
    call play_sfx
    jp play_game

; Add A to the option of the current item.
change_option:
    ld b, a
    ld a, (menu_cursor)
    ld hl, menu_level
    ld c, 20
    or a
    jr z, _add
    cp MODE_CPU
    ld hl, menu_cpu
    ld c, 9
    jr z, _add
    cp MENU_MUSIC
    ret nz
    ld hl, menu_music
    ld c, MUSIC_OFF + 1
    call _add
    jp menu_song
_add:
    ld a, (hl)
    add a, b
    jp p, _positive
    ld a, c
    dec a
_positive:
    cp c
    jr c, _store
    xor a
_store:
    ld (hl), a
    ret

; Play the selected song.
menu_song:
    ld a, (menu_music)
    add a, a
    ld hl, songs
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
; Play the song at HL, or none if the music is off.
play_song:
    push hl
    call stop_music
    pop hl
    ld a, (menu_music)
    cp MUSIC_OFF
    ret z
    jp play_music

draw_menu:
    ld b, MENU_ROW
    xor a
_item:
    push af
    push bc
    ld hl, menu_cursor
    cp (hl)
    ld hl, text_xor
    ld (hl), 0
    jr nz, _plain
    ld (hl), $FF
_plain:
    push af
    ; The selected one has a bar behind it.
    push bc
    dec b
    ld c, 3
    ld de, $0A1A
    ld a, (hl)
    call fill_area
    pop bc
    pop af
    push af
    ld c, 4
    ld de, menu_names
    call print_choice
    pop af
    ld c, 16
    or a
    jr nz, _not_level
    ld de, text_level
    call print
    ld a, (menu_level)
    jr _level
_not_level:
    dec a
    jr nz, _not_sprint
    ld de, text_rows
    call print
    jr _next
_not_sprint:
    dec a
    jr nz, _not_cpu
    ld de, text_level
    call print
    ld a, (menu_cpu)
_level:
    call print_level
    jr _next
_not_cpu:
    cp MENU_MUSIC - MODE_CPU
    jr nz, _next
    ld a, (menu_music)
    ld de, music_names
    call print_choice
_next:
    pop bc
    ld a, b
    add a, MENU_STEP
    ld b, a
    pop af
    inc a
    cp MENU_ITEMS
    jr nz, _item
    xor a
    ld (text_xor), a
    ret

; Draw the letter at HL at row B.  Parts above the picture are left out.
draw_letter:
    ld e, $FF
    jr letter_tiles
erase_letter:
    ld e, 0
letter_tiles:
    ld d, (hl)                      ; Number of blocks.
    inc hl
_block:
    ld a, (hl)                      ; 32 * Y + X
    inc hl
    push hl
    push de
    push bc
    push af
    ld d, (hl)
    and $1F
    ld c, a
    add a, a
    add a, c
    inc a
    ld c, a
    pop af
    rlca
    rlca
    rlca
    and 7
    ld h, a
    add a, a
    add a, h
    add a, a
    add a, a
    add a, b
    cp LOGO_ROW + 60
    jr nc, _above
    ld b, a
    ld a, d
    and e
    call draw_tile
_above:
    pop bc
    pop de
    pop hl
    inc hl
    dec d
    jr nz, _block
    ret

; Draw the picture, which is stored column by column, and its mirror image.
draw_picture:
    ld bc, PICTURE_ROW * 256
    ld de, PICTURE_ROWS * 256 + 32
    call mark_area
    ld de, picture_data
_column:
    ld b, PICTURE_ROW
    push bc
    call shadow_address
    ld a, c
    cpl
    and $1F
    ld c, a
    push hl
    call shadow_address
    ex (sp), hl                     ; The mirror image is on the stack.
    ld b, PICTURE_ROWS
_row:
    ld a, (de)
    inc de
    ld (hl), a
    call reverse_bits
    push af
    ld a, 32
    call add_hl_a
    pop af
    ex (sp), hl
    ld (hl), a
    ld a, 32
    call add_hl_a
    ex (sp), hl
    djnz _row
    pop hl
    pop bc
    inc c
    bit 4, c
    jr z, _column
    ret

; HL = address in SHADOW, A = bit of the pixel in row B, column C.
pixel_address:
    push bc
    ld a, c
    and 7
    push af
    srl c
    srl c
    srl c
    call shadow_address
    pop bc                          ; Its number.
    inc b
    ld a, $80
_shift:
    rlca
    djnz _shift
    pop bc
    ret

; Snow in front of the sky.  Pixels of the picture are left alone.
move_snow:
    ld ix, flakes
    ld d, SNOW_COUNT
_flake:
    ld b, (ix)
    ld c, (ix + 1)
    ; Some are slower than others.
    ld a, d
    and 3
    add a, 2
    ld e, a
    add a, a
    add a, a
    add a, a
    add a, a
    add a, a
    add a, (ix + 2)
    ld (ix + 2), a
    jr nc, _next
    ld a, (ix + 3)
    or a
    jr z, _erased
    call pixel_address
    cpl
    and (hl)
    ld (hl), a
    call _mark
_erased:
    inc b
    ld a, b
    cp SNOW_ROW
    jr c, _new
    cp SNOW_END
    jr c, _drift
_new:
    ld b, SNOW_ROW
    call random
    ld c, a
_drift:
    call random
    and 7
    jr nz, _not_right
    inc c
_not_right:
    dec a
    jr nz, _not_left
    dec c
_not_left:
    ld (ix), b
    ld (ix + 1), c
    call pixel_address
    ld e, a
    and (hl)
    ld a, 0
    jr nz, _covered
    ld a, e
    or (hl)
    ld (hl), a
    call _mark
    ld a, 1
_covered:
    ld (ix + 3), a
_next:
    ld bc, 4
    add ix, bc
    dec d
    jr nz, _flake
    ret
_mark:
    push de
    push bc
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld de, $0101
    call mark_area
    pop bc
    pop de
    ret

; --- Game --------------------------------------------------------------------

text_ready:         db "READY", 0
text_go:            db " GO! ", 0
text_paused:        db "PAUSED", 0
text_demo:          db 240, 0, "DEMO", 0
text_player:        db "PLAYER ", 0
text_computer:      db "COMPUTER ", 0
text_over:          db 104, 11, "GAME OVER", 0
text_finished:      db 104, 11, "FINISHED!", 0
text_record:        db 118, 10, "NEW RECORD", 0
text_leave:         db 136, 12, "B  MENU", 0
text_winner:        db "WINNER", 0
text_loser:         db "LOSER", 0
text_none:          db "-:--.--", 0

start_demo:
    call stop_music
    ld a, 1
    ld (demo), a
    xor a
    ld (mode), a

play_game:
    ; Clear both players, except for the number of wins.
    ld ix, player1
    call reset_player
    ld (ix + P_CELLS), CELLS / 256
    ld (ix + P_DRAWN), DRAWN / 256
    ld (ix + P_WELL), 16
    ld ix, player2
    call reset_player
    ld (ix + P_CELLS), CELLS / 256 + 1
    ld (ix + P_DRAWN), DRAWN / 256 + 1
    ld (ix + P_WELL), 42
    ld ix, player1
    ld hl, CELLS
    ld de, CELLS + 1
    ld bc, 511
    ld (hl), 0
    ldir
    xor a
    ld (over), a
    ld (paused), a
    ld (versus), a
    ld h, a
    ld l, a
    ld (clock), hl
    ld (clock + 1), hl
    ld (versus_time), hl
    call clear_screen
    ld a, (mode)
    cp MODE_CPU
    jr nc, _versus
    ld a, 12
    call build_tiles
    ld ix, player1
    ld a, (demo)
    or a
    jr z, _no_demo
    ld (ix + P_CPU), 7
    ld (ix + P_LEVEL), 4
    jr _single
_no_demo:
    ld a, (mode)
    or a
    jr nz, _single
    ld a, (menu_level)
    ld (ix + P_LEVEL), a
_single:
    call draw_single
    jr _prepared
_versus:
    ld (ix + P_WELL), 2
    ld a, 1
    ld (versus), a
    ld a, 8
    call build_tiles
    ld ix, player1
    ld a, (mode)
    cp MODE_CPU
    jr nz, _human
    ld a, (menu_cpu)
    inc a
    ld (player2 + P_CPU), a
_human:
    call draw_versus
_prepared:
    ld a, (demo)
    or a
    jr nz, _go
    ld de, text_ready
    call start_text
    ld b, 3
_count:
    push bc
    ld a, SFX_COUNT
    call play_sfx
    ld b, 25
    call present_many
    pop bc
    djnz _count
    ld de, text_go
    call start_text
    ld a, SFX_GO
    call play_sfx
    ld b, 20
    call present_many
    call menu_song
_go:
    call redraw_wells
    ld a, (frame_count)
    ld (frame_last), a

game_loop:
    call read_input
    ld a, (demo)
    or a
    jr z, _playing
    call any_press
    jp nz, title
    jr _run
_playing:
    call any_press
    bit BTN_START, a
    call nz, toggle_pause
    ld a, (paused)
    or a
    jr z, _run
    ; The B button leaves the game.
    call any_press
    bit BTN_B, a
    jp nz, leave_game
    call present
    ld a, (frame_count)
    ld (frame_last), a
    jr game_loop
_run:
    ld ix, player1
    ld a, (inputs)
    ld (ix + P_INPUT), a
    ld a, (presses)
    ld (ix + P_PRESSED), a
    call run_player
    ld a, (versus)
    or a
    jr z, _one
    ld ix, player2
    ld a, (inputs + 1)
    ld (ix + P_INPUT), a
    ld a, (presses + 1)
    ld (ix + P_PRESSED), a
    call run_player
    call versus_clock
_one:
    call check_danger
    call run_clock
    call present
    ld a, (over)
    or a
    jr nz, _over
    ; The sprint ends after 40 lines.
    ld a, (mode)
    cp MODE_SPRINT
    jr nz, game_loop
    ld a, (player1 + P_LINES)
    cp $40
    jr c, game_loop
    ld a, (player1 + P_STATE)
    cp ST_CLEAR
    jp z, game_loop
    jp sprint_finished
_over:
    ld a, (demo)
    or a
    jp z, game_over
    jp title

run_player:
    ld a, (ix + P_CPU)
    or a
    call nz, cpu_think
    ld a, (over)
    or a
    call z, update_player
draw_player:
    call render_player
    jp draw_hud

; Prepare player IX.
reset_player:
    push ix
    pop hl
    ld b, P_SIZE
    ld c, (ix + P_WINS)
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ld (ix + P_WINS), c
    ld (ix + P_TIMER), 1
    ld (ix + P_TO_NEXT), 10
    ld (ix + P_COMBO), $FF
    ld (ix + P_HUD), $FF
    jp fill_queue

; Print DE in the middle of the playfields.
start_text:
    ld a, (versus)
    or a
    ld bc, 120 * 256 + 13
    jr z, print_wide
    push de
    ld bc, 144 * 256 + 3
    call print_wide
    pop de
    ld bc, 144 * 256 + 23
; Print DE, with some black around it.
print_wide:
    push bc
    push de
    ld a, b
    sub 3
    ld b, a
    ld de, $0E06
    xor a
    call fill_area
    pop de
    pop bc
    jp print

; Draw all cells again.
redraw_wells:
    ld hl, DRAWN
    ld de, DRAWN + 1
    ld bc, 511
    ld (hl), $FF
    ldir
    ret

toggle_pause:
    ld a, SFX_HOLD
    call play_sfx
    ld hl, paused
    ld a, (hl)
    xor 1
    ld (hl), a
    jr z, _resume
    call stop_music
    ld ix, player1
    call render_player
    ld a, (versus)
    or a
    ld ix, player2
    call nz, render_player
    ld de, text_paused
    call start_text
    ld de, text_leave
    ld a, (versus)
    or a
    ret nz
    jp print_at
_resume:
    ld a, (menu_music)
    cp MUSIC_OFF
    jp z, redraw_wells
    ld a, 1
    ld (music_on), a
    jp redraw_wells

; Play faster when a human player is close to the top.
check_danger:
    ld ix, player1
    ld b, 0
    call _check
    ld ix, player2
    call _check
    ld a, b
    ld (music_fast), a
    ret
_check:
    ld a, (ix + P_CPU)
    or a
    ret nz
    ld h, (ix + P_CELLS)
    ld l, HIDDEN * 10
    ld c, 60
_cell:
    ld a, (hl)
    or a
    jr nz, _used
    inc l
    dec c
    jr nz, _cell
    ret
_used:
    ld b, 1
    ret

; Both players get faster every 30 seconds.
versus_clock:
    ld hl, (versus_time)
    inc hl
    ld (versus_time), hl
    ld de, 1500
    or a
    sbc hl, de
    ret nz
    ld (versus_time), hl
    ld ix, player1
    call level_up
    ld ix, player2
    jp level_up

; Two hundredths for every frame since the last time.
run_clock:
    ld a, (frame_count)
    ld hl, frame_last
    ld b, a
    sub (hl)
    ld (hl), b
    ret z
    ld b, a
_frame:
    ld hl, clock
    ld a, (hl)
    add a, 2
    daa
    ld (hl), a
    jr nc, _next
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    cp $60
    jr nz, _next
    ld (hl), 0
    inc hl
    ld a, (hl)
    inc a
    cp 10
    jr c, _minute
    ld hl, $5998                    ; Stay at 9:59.98.
    ld (clock), hl
    jr _next
_minute:
    ld (hl), a
_next:
    djnz _frame
    ld a, (mode)
    cp MODE_SPRINT
    ret nz
    ld hl, clock + 2
    ld bc, 72 * 256
; Print the time that ends at HL.
print_time:
    ld a, (hl)
    and $0F
    or '0'
    call print_char
    ld a, ':'
    call print_char
    dec hl
    ld a, (hl)
    call print_two
    ld a, '.'
    call print_char
    dec hl
    ld a, (hl)
    jp print_two

; --- Screens -----------------------------------------------------------------

; Print a list of texts, each with its row and column before it.  Row 0 ends the list.
print_list:
    ld a, (de)
    or a
    ret z
    call print_at
    jr print_list

; Print the text at DE, which starts with its row and column.
print_at:
    ld a, (de)
    ld b, a
    inc de
    ld a, (de)
    ld c, a
    inc de
    jp print

labels_marathon:
    db 8, 0, "HOLD", 0
    db 8, 25, "NEXT", 0
    db 64, 0, "SCORE", 0
    db 88, 0, "LEVEL", 0
    db 112, 0, "LINES", 0
    db 136, 0, "BEST", 0
    db 0
labels_sprint:
    db 8, 0, "HOLD", 0
    db 8, 25, "NEXT", 0
    db 64, 0, "TIME", 0
    db 88, 0, "LEFT", 0
    db 136, 0, "BEST", 0
    db 0
labels_versus:
    db 72, 14, "NEXT", 0
    db 160, 14, "HOLD", 0
    db 40, 1, "SENT", 0
    db 40, 21, "SENT", 0
    db 28, 1, "WINS", 0
    db 28, 21, "WINS", 0
    db 0
labels_again:
    db 134, 11, "A  AGAIN", 0
    db 146, 11, "B  MENU", 0
    db 0
labels_rematch:
    db 208, 12, "A  AGAIN", 0
    db 220, 12, "B  MENU", 0
    db 0

draw_single:
    ld bc, 6 * 256 + 7
    ld de, 244 * 256 + 23
    call draw_well
    ld de, labels_marathon
    ld a, (mode)
    or a
    jr z, _labels
    ld de, labels_sprint
_labels:
    call print_list
    ld a, (mode)
    or a
    jr nz, _time
    ld hl, RECORD_SCORE + 3
    ld bc, 144 * 256
    call print_score
    ld a, (demo)
    or a
    ret z
    ld de, text_demo
    jp print_at
_time:
    ld bc, 144 * 256
; Print the best time of the sprint.
print_record:
    ld hl, RECORD_TIME + 2
    ld a, (hl)
    inc a
    jp nz, print_time
    ld de, text_none
    jp print

draw_versus:
    ld bc, 70 * 256
    ld de, 164 * 256 + 11
    call draw_well
    ld bc, 70 * 256 + 20
    ld de, 164 * 256 + 31
    call draw_well
    ld de, labels_versus
    call print_list
    ld bc, 12 * 256 + 1
    ld a, '1'
    call print_player
    ld bc, 12 * 256 + 21
    ld a, (player2 + P_CPU)
    or a
    ld a, '2'
    jr z, _second
    ld de, text_computer
    call print
    ld a, (player2 + P_CPU)
    or '0'
    call print_char
    jr print_wins
_second:
    call print_player
print_wins:
    ld a, (player1 + P_WINS)
    ld bc, 28 * 256 + 9
    call print_two
    ld a, (player2 + P_WINS)
    ld bc, 28 * 256 + 29
    jp print_two
print_player:
    push af
    ld de, text_player
    call print
    pop af
    jp print_char

; Draw the walls and the floor of a playfield: D rows from row B on, in byte columns C and E.
draw_well:
    push bc
    push de
    ld e, 1
    ld a, $C0
    call fill_area
    pop de
    pop bc
    push bc
    push de
    ld c, e
    ld e, 1
    ld a, $03
    call fill_area
    pop de
    pop bc
    ld a, b
    add a, d
    sub 2
    ld b, a
    ld a, e
    sub c
    dec a
    ld e, a
    inc c
    ld d, 2
    ld a, $FF
    jp fill_area

; Draw everything of player IX that has changed, outside of the playfield.
draw_hud:
    ld a, (ix + P_MESSAGE)
    or a
    jr z, _flags
    dec (ix + P_MESSAGE)
    jr nz, _flags
    set HUD_MESSAGE, (ix + P_HUD)
_flags:
    ld a, (ix + P_HUD)
    or a
    ret z
    ld (ix + P_HUD), 0
    ld c, a
    ld hl, _single
    ld a, (versus)
    or a
    jr z, _all
    ld hl, _double
_all:
    ld b, 7
_part:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    rrc c
    jr nc, _skip
    push hl
    push bc
    call _call
    pop bc
    pop hl
_skip:
    djnz _part
    ret
_call:
    push de
    ; B = byte column of the left half of the playfield in versus games.
    ld b, 0
    ld a, ixl
    cp player1 & 255
    ret z
    ld b, 20
    ret

; In the order of the bits in P_HUD.
_single:
    dw _score, _level, _lines, _next, _hold, _message, _none
_double:
    dw _none, _none, _sent, _next2, _hold2, _message2, _incoming

_message:
    ld bc, 168 * 256
    ld de, 40 * 256 + 7
    jp draw_message
_score:
    ld a, (mode)
    or a
    ret nz
    ld hl, player1 + P_SCORE + 3
    ld bc, 72 * 256
    jp print_score
_level:
    ld a, (mode)
    or a
    ret nz
    ld a, (ix + P_LEVEL)
    ld bc, 96 * 256 + 5
    jp print_level
_lines:
    ld a, (mode)
    or a
    jr nz, _left
    ld hl, player1 + P_LINES + 1
    ld bc, 120 * 256 + 3
    ld e, 2
    jp print_number
_left:
    ld a, (ix + P_LINES)
    ld b, a
    ld a, $40
    sub b
    daa
    jr nc, _positive
    xor a
_positive:
    ld bc, 96 * 256 + 5
    jp print_two
_next:
    ld a, P_QUEUE
    call player_field
    ld bc, 24 * 256 + 48
    ld d, 5
    jp draw_list
_hold:
    ld bc, 24 * 256
    jp draw_hold

_none:
    ret

; Bar next to the playfield, one block per row of garbage.
_incoming:
    ld a, b
    or a
    ld c, 11
    ld de, $03 * 256 + $F3
    jr z, _bar
    ld c, 20
    ld de, $C0 * 256 + $CF
_bar:
    ld b, WELL_TOP_SMALL + 152
    ld h, (ix + P_INCOMING)
    ld l, 20
_block:
    ld a, h
    or a
    ld a, d
    jr z, _empty
    dec h
    ld a, e
_empty:
    push hl
    push de
    push bc
    ld de, $0701
    call fill_area
    pop bc
    pop de
    pop hl
    ld a, b
    sub 8
    ld b, a
    dec l
    jr nz, _block
    ret
_sent:
    ld a, P_SENT + 1
    call player_field
    ld a, b
    add a, 7
    ld c, a
    ld b, 40
    ld e, 2
    jp print_number
_next2:
    ld a, P_QUEUE
    call player_field
    call _column
    ld b, 84
    ld d, 3
    jp draw_list
_hold2:
    call _column
    ld b, 172
    jp draw_hold
_message2:
    ld c, b
    inc c
    ld b, 50
    ld de, 20 * 256 + 10
    jp draw_message
; C = column of the previews, in units of 4 pixels.
_column:
    ld a, b
    or a
    ld c, 24
    ret z
    ld c, 32
    ret

; Draw the piece on hold, as a ghost while it cannot be used.
draw_hold:
    ld a, (ix + P_HELD)
    or a
    ld e, 0
    jr z, _free
    ld e, TILE_GHOST
_free:
    ld a, (ix + P_HOLD)
    jp draw_preview

; Draw D pieces from HL on below each other.
draw_list:
    ld a, (hl)
    inc hl
    push hl
    push de
    push bc
    ld e, 0
    call draw_preview
    pop bc
    pop de
    pop hl
    ld a, (tile_size)
    ld e, a
    add a, a
    add a, e
    add a, b
    ld b, a
    dec d
    jr nz, draw_list
    ret

; Draw piece A, or nothing if it is 0, in an area of 4 x 2 blocks at row B, column C (in
; units of 4 pixels).  E = tile for the ghost, or 0.
draw_preview:
    ld (temp), a
    ld a, e
    ld (temp + 1), a
    push bc
    srl c
    ld a, (tile_size)
    add a, a
    ld d, a
    ld e, 4
    cp 24
    jr nz, _clear
    ld e, 7
    ld a, c
    or a
    jr z, _clear
    inc e
_clear:
    xor a
    call fill_area
    pop bc
    ld a, (temp)
    or a
    ret z
    ; Put it into the middle.
    ld d, a
    ld a, (tile_size)
    cp 12
    jr nz, _middle
    inc c
    inc c
    ld a, d
    cp PIECE_T
    jr c, _middle
    inc c
_middle:
    ld a, d
    cp PIECE_I
    jr nz, _blocks
    ld a, (tile_size)
    srl a
    neg
    add a, b
    ld b, a
_blocks:
    ld a, d
    push bc
    ld d, 0
    call piece_blocks
    pop bc
    ld a, 4
_block:
    push af
    push bc
    ld a, (hl)
    inc hl
    ld e, a
    push hl
    and $0F
    ld h, a
    ld a, (tile_size)
    rrca
    rrca
    ld l, a                         ; Units of 4 pixels per block.
    ld a, c
    inc h
    jr _x
_add_x:
    add a, l
_x:
    dec h
    jr nz, _add_x
    ld c, a
    ld a, e
    and $F0
    ld a, (tile_size)
    jr nz, _lower
    xor a
_lower:
    add a, b
    ld b, a
    pop hl
    ld a, (temp + 1)
    or a
    ld a, (hl)
    jr z, _normal
    and $0F
    or TILE_GHOST
_normal:
    inc hl
    push hl
    call draw_tile
    pop hl
    pop bc
    pop af
    dec a
    jr nz, _block
    ret

text_b2b:           db "B2B", 0
text_spins:
    db "MINI", 0
    db "T-SPIN", 0
text_clears:
    db "SINGLE", 0
    db "DOUBLE", 0
    db "TRIPLE", 0
    db "TETRIS!", 0
    db "PERFECT", 0
text_combo:         db "COMBO", 0

; Draw the message about the last clear, in an area of D rows and E columns from row B,
; column C on.
draw_message:
    push bc
    xor a
    call fill_area
    pop bc
    ld a, (ix + P_MESSAGE)
    or a
    ret z
    ld a, (ix + P_M_B2B)
    or a
    ld de, text_b2b
    call nz, _line
    ld a, (ix + P_M_SPIN)
    or a
    jr z, _no_spin
    dec a
    ld de, text_spins
    call _choice
_no_spin:
    ld a, (ix + P_M_CLEAR)
    or a
    jr z, _no_clear
    dec a
    ld de, text_clears
    call _choice
_no_clear:
    ld a, (ix + P_M_COMBO)
    or a
    ret z
    ld a, (versus)
    or a
    jr z, _combo
    ; There are only two lines.
    ld a, b
    cp 70
    ret nc
_combo:
    ld de, text_combo
    push bc
    call print
    ld a, (ix + P_M_COMBO)
    call to_bcd
    call print_two
    pop bc
    ret
_choice:
    push bc
    call print_choice
    pop bc
    jr _down
_line:
    push bc
    call print
    pop bc
_down:
    ld a, b
    add a, 10
    ld b, a
    ret

; --- End of a game -----------------------------------------------------------

; Print the lower 7 digits of the 4 bytes that end at HL.
print_score:
    ld e, 4
    ld d, ' '
    jp print_low_digit

leave_game:
    call clear_wins
    jp title

clear_wins:
    xor a
    ld (player1 + P_WINS), a
    ld (player2 + P_WINS), a
    ret

game_over:
    ld hl, song_over
    ld a, (versus)
    or a
    jr z, _music
    ld a, (player1 + P_STATE)
    cp ST_DEAD
    jr nz, _win
    ld a, (player2 + P_CPU)
    or a
    jr nz, _music
_win:
    ld hl, song_win
_music:
    call play_song
    ; Show the end for a while.
    ld b, 60
_end:
    push bc
    ld ix, player1
    call end_player
    ld a, (versus)
    or a
    ld ix, player2
    call nz, end_player
    call present
    pop bc
    djnz _end
    ld a, (versus)
    or a
    jp nz, versus_over
    ld de, text_over
    call draw_panel
    ld hl, player1 + P_SCORE + 3
    ld de, RECORD_SCORE + 3
    ld b, 4
    call compare_numbers
    jr nc, ask_again
    ld hl, player1 + P_SCORE
    ld de, RECORD_SCORE
    ld bc, 4
    ldir
    ld hl, RECORD_SCORE + 3
    ld bc, 144 * 256
    call print_score
new_record:
    ld de, text_record
    call print_at
    ld a, SFX_LEVEL
    call play_sfx

; Wait for a decision: A starts the same game again, and B goes back to the title.
ask_again:
    ld de, labels_again
ask_decision:
    call print_list
wait_decision:
    call present
    call read_input
    call any_press
    bit BTN_B, a
    jp nz, leave_game
    and 1 << BTN_A | 1 << BTN_START
    jr z, wait_decision
    call stop_music
    jp play_game

; Only the animation of the end.
end_player:
    ld a, (ix + P_STATE)
    cp ST_DEAD
    call z, update_player
    jp draw_player

; A black panel in the playfield, with title DE.
draw_panel:
    push de
    ld bc, 98 * 256 + 8
    ld de, 62 * 256 + 15
    xor a
    call fill_area
    pop de
    jp print_at

sprint_finished:
    ld hl, song_win
    call play_song
    ld de, text_finished
    call draw_panel
    ld hl, RECORD_TIME + 2
    ld de, clock + 2
    ld b, 3
    call compare_numbers
    jr nc, ask_again
    ld hl, clock
    ld de, RECORD_TIME
    ld bc, 3
    ldir
    ld bc, 144 * 256
    call print_record
    jp new_record

; Compare two BCD numbers of B bytes that end at HL and DE.  Carry: the one at HL is greater.
compare_numbers:
    ld a, (de)
    cp (hl)
    ret c
    ret nz
    dec hl
    dec de
    djnz compare_numbers
    or a
    ret

versus_over:
    ; Player 1 wins if player 2 is dead, and the other way round.
    ld a, (player1 + P_STATE)
    cp ST_DEAD
    ld hl, player2 + P_WINS
    ld bc, 3 * 256 + 23             ; Columns of the loser and the winner.
    jr z, _found
    ld hl, player1 + P_WINS
    ld bc, 23 * 256 + 3
    ; Go on with a better computer.
    ld a, (mode)
    cp MODE_HUMAN
    jr z, _found
    ld a, (menu_cpu)
    cp 8
    jr z, _found
    inc a
    ld (menu_cpu), a
_found:
    ld a, (hl)
    cp $99
    jr z, _shown
    add a, 1
    daa
    ld (hl), a
_shown:
    ld a, b
    ld b, 120
    push af
    ld de, text_winner
    call print_wide
    pop af
    ld c, a
    ld b, 120
    ld de, text_loser
    call print_wide
    call print_wins
    ld de, labels_rematch
    jp ask_decision

; --- Records -----------------------------------------------------------------
;
; They are not in the area that the loader uses, so they survive a reset, but not when the
; power is turned off.

RECORD_SCORE:       equ RECORDS     ; BCD, 4 bytes.
RECORD_TIME:        equ RECORDS + 4 ; BCD, 3 bytes, $FF = none.
RECORD_MARK:        equ RECORDS + 7 ; 2 bytes, RECORDS_VALID if there are records.
RECORDS_VALID:      equ $5AC3

; Start with empty records if there are none in the memory.
check_records:
    ld hl, (RECORD_MARK)
    ld de, RECORDS_VALID
    or a
    sbc hl, de
    ret z
    ld (RECORD_MARK), de
    ld hl, RECORDS
    ld b, 4
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ld b, 3
_none:
    ld (hl), $FF
    inc hl
    djnz _none
    ret
