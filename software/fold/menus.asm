; --- Messages in the last line of text ---------------------------------------

MESSAGE_FOLD:       equ 1
MESSAGE_FEET:       equ 2
MESSAGE_PIN:        equ 3
MESSAGE_PAUSE:      equ 4
MESSAGE_GOOD:       equ 5
MESSAGE_BEST:       equ 6

messages:
    dw text_fold, text_feet, text_pin, text_pause, text_good, text_best

text_fold:
    db "A FOLD  B BACK  ARROWS CHOOSE", 0
text_feet:
    db "YOU ARE STANDING ON THIS PART", 0
text_pin:
    db "A PIN HOLDS THIS PART", 0
text_pause:
    db "A RETRY  B LEAVE  START GO ON", 0
text_good:
    db "DONE! FEWER FOLDS ARE ENOUGH", 0
text_best:
    db "PERFECT! AS FEW AS POSSIBLE", 0
text_folds:
    db "FOLDS ", 0
text_par:
    db "PAR   ", 0
text_creases:
    db "CREASES ", 0
text_rows:
    db "  ROWS ", 0
text_level:
    db "LEVEL ", 0
text_best_is:
    db "  BEST ", 0
text_perfect:
    db "PERFECT LEVELS ", 0
text_none:
    db "--", 0

; Show message A, or the hint of the level if A = 0.
show_message:
    ld hl, message
    cp (hl)
    ret z
    ld (hl), a
    push af
    ld hl, TEXT3
    call clear_text
    pop af
    ld hl, (hint)
    or a
    jr z, _draw
    add a, a
    ld e, a
    ld d, 0
    ld hl, messages - 2
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
_draw:
    ld de, TEXT3 + 1
    call draw_text
    jp show_text3

; Draw everything that can change in the first two lines.
draw_counters:
    ld a, (level)
    inc a
    call to_bcd
    ld de, TEXT1 + 1
    call draw_number
    ld de, TEXT1 + 23
    ld hl, text_folds
    call draw_text
    ld a, (folds_made)
    call draw_number
    ld de, TEXT2 + 23
    ld hl, text_par
    call draw_text
    ld a, (par)
    call draw_number
    ld de, TEXT2 + 1
    ld hl, text_creases
    call draw_text
    ld a, (folds_free)
    call draw_digit
    ld hl, text_rows
    call draw_text
    ld a, (fold_most)
    jp draw_digit

; Convert A to BCD.
to_bcd:
    or a
    ret z
    ld b, a
    xor a
_count:
    add a, 1
    daa
    djnz _count
    ret

; --- Page transitions --------------------------------------------------------

; Fold up the whole page, unless it is closed already.  Only then is band_scale 0.
close_page:
    ld a, (band_scale)
    or a
    ret z
    ld b, 15
_close:
    push bc
    ld a, b
    call squeeze_page
    pop bc
    dec b
    dec b
    jp p, _close
    xor a
; Draw the visible part of the page with A lines for every row.
squeeze_page:
    ld (band_scale), a
    xor a
    ld (band_gap), a
    ld (band_from), a
    ld a, (visible)
    ld (band_size), a
    call build_runs
    jp present

open_page:
    ld b, 2
_open:
    push bc
    ld a, b
    call squeeze_page
    pop bc
    inc b
    inc b
    ld a, b
    cp 17
    jr c, _open
    xor a
    ld (band_size), a
    call build_runs
    jp present

; Show level A while the page is closed, and open it.
show_level:
    push af
    ld a, (visible)
    or a
    call nz, close_page
    pop af
    call load_level
    call place_player
    ld a, (level)
    cp LEVEL_COUNT
    call c, draw_counters
    xor a
    call squeeze_page
    xor a
    ld b, 0
    call list_rows
    call draw_player
    ret

; Go back to the start of the current level.  The page is still in the VRAM, so only the
; things that can change are drawn again.
restart_level:
    call close_page
    ; Remove the player: they are on one or two rows of the page.
    ld a, (old_y)
    rrca
    rrca
    rrca
    rrca
    and 15
    ld l, a
    call _clean
    ld a, l
    inc a
    and 15
    ld l, a
    call _clean
    ld a, (level)
    call find_level
    call skip_text
    call skip_text
    call read_level
    call place_player
    call present
    ld c, 0
_cell:
    ld b, CELLS / 256
    ld a, (bc)
    cp CELL_KEY
    jr z, _again
    cp CELL_DOOR
    jr nz, _next
_again:
    push bc
    call update_cell
    pop bc
_next:
    inc c
    ld a, c
    cp ROWS * 16
    jr c, _cell
    xor a
    call show_message
    call draw_counters
    call show_text
    call present
    jp draw_player
; Show row L of VMAP without the player.
_clean:
    ld h, VMAP / 256
    ld a, (hl)
    cp MAP_CEILING
    ret nc
    push hl
    add a, PAGE_TOP
    ld b, 16
    call list_rows
    pop hl
    ret

; --- Records -----------------------------------------------------------------
;
; The least number of folds for every level, plus 1, and 0 = not solved yet.  They survive a reset, but
; not turning off the power, so there is a check sum.

check_records:
    call sum_records
    cp (hl)
    ret z
    ld hl, RECORDS
    ld b, LEVEL_COUNT
_clear:
    ld (hl), 0
    inc l
    djnz _clear
sign_records:
    call sum_records
    ld (hl), a
    ret

sum_records:
    ld hl, RECORDS
    ld bc, LEVEL_COUNT * 256 + $5A
_add:
    ld a, (hl)
    xor c
    rlca
    add a, 7
    ld c, a
    inc l
    djnz _add
    ret

; HL = record of level A.
find_record:
    ld l, a
    ld h, RECORDS / 256
    ret

; --- Pause -------------------------------------------------------------------

pause:
    ld a, MESSAGE_PAUSE
    call show_message
_wait:
    call present
    call read_input
    ld a, (input_pressed)
    ld b, RESULT_AGAIN
    bit BTN_A, a
    jr nz, _leave
    ld b, RESULT_QUIT
    bit BTN_B, a
    jr nz, _leave
    ld b, 0
    bit BTN_START, a
    jr z, _wait
_leave:
    ld a, b
    ld (result), a
    xor a
    jp show_message

; --- Main loop ---------------------------------------------------------------

; Title page, and choice of the level.
title:
    ld a, LEVEL_COUNT
    ld (level), a
    call show_level
    call draw_choice
    call show_text
    ld hl, song_title
    call play_music
    call open_page
    xor a
    ld (title_time), a
_loop:
    ; Parts of the title fold and unfold.
    ld hl, title_time
    inc (hl)
    ld a, (hl)
    and 63
    cp 32
    jr c, _closing
    cpl
    and 31
_closing:
    ld b, a
    ld a, 32
    sub b
    cp 17
    jr c, _scale
    ld a, 16
_scale:
    ld (band_scale), a
    ld a, (hl)
    rlca
    rlca
    and 3
    ld b, a
    add a, a
    add a, b
    and 3
    add a, 2
    ld (band_from), a
    ld a, 2
    ld (band_size), a
    call build_runs
    call present
    call read_input
    ld a, (input_pressed)
    ld b, a
    ld hl, title_level
    bit BTN_LEFT, b
    jr nz, _less
    bit BTN_RIGHT, b
    jr nz, _more
    ld a, b
    and 1 << BTN_A | 1 << BTN_START
    jr z, _loop
    ld a, SFX_OPEN
    call play_sfx
    ld a, (title_level)
    ld (level), a
    jr run_levels
_less:
    ld a, (hl)
    or a
    jr nz, _back
    ld a, LEVEL_COUNT
_back:
    dec a
    jr _choice
_more:
    ld a, (hl)
    inc a
    cp LEVEL_COUNT
    jr c, _choice
    xor a
_choice:
    ld (hl), a
    ld a, SFX_CURSOR
    call play_sfx
    call draw_choice
    ld a, HUD_ROW + 8
    ld b, 8
    call list_rows
    jr _loop

draw_choice:
    ld de, TEXT2 + 5
    ld hl, text_level
    call draw_text
    ld a, (title_level)
    inc a
    call to_bcd
    call draw_number
    ld hl, text_best_is
    call draw_text
    ld a, (title_level)
    call find_record
    ld a, (hl)
    or a
    jr z, _none
    dec a
    call to_bcd
    jp draw_number
_none:
    ld hl, text_none
    jp draw_text

; Play from the current level on.
run_levels:
    ld a, (level)
    and 1
    ld hl, song_day
    jr z, _song
    ld hl, song_night
_song:
    push hl
    ld a, (level)
    ld (title_level), a
    call show_level
    pop hl
    ld de, (music_song)
    or a
    sbc hl, de
    add hl, de
    call nz, play_music
_again:
    call open_page
    call play
    ld a, (result)
    cp RESULT_QUIT
    jp z, title
    cp RESULT_DOOR
    jr z, _solved
    cp RESULT_DEAD
    jr nz, _restart
    ld a, SFX_DEAD
    call play_sfx
    ld b, 12
    call present_many
_restart:
    call restart_level
    jr _again
_solved:
    ld a, SFX_WIN
    call play_sfx
    ld b, 8
    call present_many
    ; A new record?
    ld a, (folds_count)
    ld b, a
    ld a, (level)
    call find_record
    ld a, (hl)
    dec a                           ; 0 becomes the largest number.
    cp b
    jr c, _no_record
    inc b
    ld (hl), b
    call sign_records
_no_record:
    ld a, (par)
    ld hl, folds_count
    cp (hl)
    ld a, MESSAGE_BEST
    jr nc, _praise
    ld a, MESSAGE_GOOD
_praise:
    call show_message
    call close_page
    ld b, 90
_wait:
    push bc
    call present
    call read_input
    pop bc
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_B | 1 << BTN_START
    jr nz, _next
    djnz _wait
_next:
    ld hl, level
    inc (hl)
    ld a, (hl)
    cp LEVEL_COUNT
    jp c, run_levels

; After the last level.
the_end:
    xor a
    ld (title_level), a
    ld a, LEVEL_COUNT + 1
    ld (level), a
    call show_level
    ; Number of levels that were solved with the least number of folds.
    ld hl, level_table
    ld bc, LEVEL_COUNT * 256
    ld de, RECORDS
_level:
    push bc
    push hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call skip_text
    call skip_text
    inc hl
    inc hl
    ld a, (de)
    inc e
    sub 2                           ; Solved without a fold more than needed?
    cp (hl)
    pop hl
    pop bc
    jr nc, _more
    inc c
_more:
    inc hl
    inc hl
    djnz _level
    push bc
    ld de, TEXT2 + 4
    ld hl, text_perfect
    call draw_text
    pop bc
    ld a, c
    call to_bcd
    call draw_number
    call show_text
    ld hl, song_title
    call play_music
    call open_page
_end:
    call present
    call read_input
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_START
    jr z, _end
    jp title

skip_text:
    ld a, (hl)
    inc hl
    or a
    jr nz, skip_text
    ret

; --- Sprites -----------------------------------------------------------------

; Prepare the pictures of the player: mirrored, and shifted by 0, 2, 4 and 6 pixels.  Every
; row consists of 3 pairs of a mask and white pixels.  In sprite_data, it has 2 bytes with
; the pixels that are not transparent, and 2 bytes with the white ones.
prepare_sprites:
    ld de, SPRITES
    ld c, 0                         ; Not mirrored
_direction:
    ld hl, sprite_data
    ld b, 4
_picture:
    push bc
    xor a
_shift:
    push hl
    push af
    ld b, 16
_row:
    push bc
    push af
    ; The mask first, then the white pixels.
    ld b, a
    push bc
    ld a, $FF
    call _part                      ; Mask to DE, DE + 2, DE + 4
    pop bc
    inc de
    xor a
    call _part
    ld a, e
    add a, 5
    ld e, a
    jr nc, _same
    inc d
_same:
    pop af
    pop bc
    djnz _row
    pop af
    pop hl
    add a, 2
    cp 8
    jr c, _shift
    ld bc, 64
    add hl, bc
    pop bc
    djnz _picture
    inc c
    bit 1, c
    jr z, _direction
    ret

; Shift 2 bytes from HL by B pixels, invert them with A, and store them.  C = 1: mirrored.
_part:
    ld ixl, a
    push de
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    bit 0, c
    jr z, _straight
    ld a, e
    ld e, d
    call reverse_bits
    ld d, a
    ld a, e
    call reverse_bits
    ld e, a
_straight:
    ld c, 0
    ld a, b
    or a
    jr z, _shifted
_left:
    sla e
    rl d
    rl c
    djnz _left
_shifted:
    ex (sp), hl
    ld a, e
    xor ixl
    ld (hl), a
    inc hl
    inc hl
    ld a, d
    xor ixl
    ld (hl), a
    inc hl
    inc hl
    ld a, c
    xor ixl
    ld (hl), a
    ld bc, -4
    add hl, bc
    ex de, hl
    pop hl
    ret
