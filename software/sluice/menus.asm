; --- Text --------------------------------------------------------------------

TEXT1:              equ SHADOW + 226 * 32
TEXT2:              equ SHADOW + 236 * 32
TEXT3:              equ SHADOW + 246 * 32

text_digs:
    db "DIGS", 0
text_par:
    db "PAR", 0
text_water:
    db "WATER", 0
text_pause:
    db "A AGAIN  B LEAVE  START GO ON", 0
text_no_digs:
    db "NO DIGS LEFT. SELECT: BACK", 0
text_short:
    db "TOO LITTLE WATER. SELECT: BACK", 0
text_perfect:
    db "PERFECT! THAT IS PAR", 0
text_record:
    db "AMAZING! BETTER THAN PAR", 0
text_good:
    db "ALL FULL! FEWER DIGS WILL DO", 0
text_best:
    db "BEST", 0
text_open:
    db "NOT SOLVED YET", 0
text_solved:
    db "A PLAY      SOLVED", 0
text_of:
    db "OF", 0

; HL = picture of the character A.  Changes DE.
character_picture:
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ret

; Draw the character A at DE in SHADOW, and move on to the next position.  Keeps HL.
draw_character:
    push hl
    push de
    call character_picture
    pop de
    push de
    ld b, 8
_row:
    ld a, (hl)
    inc hl
    ld (de), a
    ld a, e
    add a, 32
    ld e, a
    jr nc, _same
    inc d
_same:
    djnz _row
    pop hl
    ld b, 4
    call touch
    inc hl
    ex de, hl
    pop hl
    ret

; Draw the text at HL.
draw_text:
    ld a, (hl)
    inc hl
    or a
    ret z
    call draw_character
    jr draw_text

; Draw the number A with two digits.
draw_number:
    call to_bcd
draw_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call draw_digit
    pop af
draw_digit:
    and 15
    add a, '0'
    jr draw_character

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

; Clear the line of text at DE, and go back to its first column with text.
clear_line:
    push de
    ld b, 32
_character:
    push bc
    ld a, ' '
    call draw_character
    pop bc
    djnz _character
    pop de
    inc e
    ret

clear_lines:
    ld de, TEXT1
    call clear_line
    ld de, TEXT2
    call clear_line
    ld hl, 0
    ld (message), hl
    ld de, TEXT3
    jr clear_line

; Show the message at HL in the last line, unless it is there already.
show_message:
    ld de, (message)
    or a
    sbc hl, de
    add hl, de
    ret z
    ld (message), hl
    push hl
    ld de, TEXT3
    call clear_line
    pop hl
    jr draw_text

; The text for a level that does not change.
draw_level_text:
    call clear_lines
    ld de, TEXT1 + 1
    call draw_name
    ld de, TEXT1 + 24
    ld hl, text_digs
    call draw_text
    ld de, TEXT2 + 24
    ld hl, text_par
    call draw_text
    inc de
    inc de
    ld a, (par)
    call draw_number
    ld de, TEXT2 + 1
    ld hl, text_water
    call draw_text
    ld hl, (hint)
    call show_message
    ld a, $FF                       ; Draw the others in any case.
    ld (digs_text), a
    ld (water_text), a

; Show the digs and the water that are left, if they have changed.
draw_counters:
    ld a, (level)
    cp LEVEL_COUNT
    ret z
    ld hl, digs_text
    ld a, (digs_left)
    cp (hl)
    jr z, _water
    ld (hl), a
    ld de, TEXT1 + 29
    call draw_number
_water:
    ld a, (ticks)
    and 7
    ret nz
    ; Tens of units, rounded up.
    ld hl, (water_left)
    ld bc, 9
    add hl, bc
    inc c
    ld a, -1 & 255
_ten:
    inc a
    or a
    sbc hl, bc
    jr nc, _ten
    ld hl, water_text
    cp (hl)
    ret z
    ld (hl), a
    ld de, TEXT2 + 7
    ld c, '0'
_hundred:
    cp 100
    jr c, _tens
    sub 100
    inc c
    jr _hundred
_tens:
    push af
    ld a, c
    call draw_character
    pop af
    jp draw_number

; Draw the number and the name of the level in the variable level.
draw_name:
    ld a, (level)
    push af
    inc a
    call draw_number
    inc de
    pop af
    push de
    call find_level
    pop de
    jp draw_text

; --- Records -----------------------------------------------------------------
;
; The least number of digs for every level, plus 1, and 0 = not solved yet.  They survive a reset,
; but not turning off the power, so there is a check sum.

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
    add a, RECORDS & 255
    ld l, a
    ld h, RECORDS / 256
    ret

; --- Menus -------------------------------------------------------------------

pause:
    ld hl, (message)
    push hl
    ld hl, text_pause
    call show_message
    xor a
    ld (cursor_on), a
    ld c, 1 << BTN_A | 1 << BTN_B | 1 << BTN_START
    call wait_event
    pop hl
    ld b, RESULT_AGAIN
    bit BTN_A, a
    jr nz, _leave
    ld b, RESULT_QUIT
    bit BTN_B, a
    jr nz, _leave
    call show_message
    ld a, 1
    ld (cursor_on), a
    ret
_leave:
    ld a, b
    ld (result), a
    ret

; The title page is a level as well.
title:
    ld sp, STACK_TOP
    ld a, (level_choice)
    push af
    ld a, LEVEL_COUNT
    ld (level), a
    xor a
    ld (plan_count), a
    call load_level
    pop af
    ld (level_choice), a
    call clear_lines
    call draw_choice
    ld hl, song_title
    call play_song
    ld a, 1
    ld (water_on), a
_loop:
    ld hl, 999                      ; It never ends.
    ld (water_left), hl
    call play_step
    call take_event
    jr z, _loop
    ld hl, level_choice
    ld c, -1 & 255
    bit BTN_LEFT, a
    jr nz, _change
    ld c, 1
    bit BTN_RIGHT, a
    jr nz, _change
    ld c, -5 & 255
    bit BTN_DOWN, a
    jr nz, _change
    ld c, 5
    bit BTN_UP, a
    jr nz, _change
    and 1 << BTN_A | 1 << BTN_START
    jr z, _loop
    jp start_level
_change:
    ld a, (hl)
    add a, c
    jp m, _last
    cp LEVEL_COUNT
    jr c, _choice
    xor a
    jr _choice
_last:
    ld a, LEVEL_COUNT - 1
_choice:
    ld (hl), a
    ld a, SFX_MOVE
    call play_sfx
    call draw_choice
    jr _loop

; The level that is selected, its record, and the number of levels that have been solved.
draw_choice:
    ld de, TEXT1
    call clear_line
    ld hl, level
    ld a, (hl)
    push af
    ld a, (level_choice)
    ld (hl), a
    call draw_name
    pop af
    ld (level), a
    ld de, TEXT2
    call clear_line
    ld a, (level_choice)
    push de
    call find_level
    call skip_text
    call skip_text
    inc hl
    inc hl
    inc hl
    ld c, (hl)                      ; Par
    ld a, (level_choice)
    call find_record
    pop de
    ld a, (hl)
    or a
    ld hl, text_open
    jr z, _not_solved
    push bc
    push af
    ld hl, text_best
    call draw_text
    inc de
    pop af
    dec a
    call draw_number
    inc de
    inc de
    ld hl, text_par
    call draw_text
    inc de
    pop bc
    ld a, c
    call draw_number
    jr _total
_not_solved:
    call draw_text
_total:
    ld hl, text_solved
    ld de, TEXT3 + 1
    call draw_text
    inc de
    ld hl, RECORDS
    ld bc, LEVEL_COUNT * 256
_level:
    ld a, (hl)
    inc l
    or a
    jr z, _open
    inc c
_open:
    djnz _level
    ld a, c
    call draw_number
    inc de
    ld hl, text_of
    call draw_text
    inc de
    ld a, LEVEL_COUNT
    jp draw_number

; Play the selected level, and the ones after it.
start_level:
    ld a, (level_choice)
    ld (level), a
    ; The songs take turns.
    and 1
    ld hl, song_brook
    jr z, _song
    ld hl, song_mill
_song:
    call play_song
    ld hl, 15 * 256 + 13
    ld (cursor_x), hl
_again:
    xor a
    ld (plan_count), a
_back:
    call load_level
    call draw_level_text
    call play
    ld a, (result)
    cp RESULT_BACK
    jr z, _back
    cp RESULT_AGAIN
    jr z, _again
    cp RESULT_QUIT
    jp z, title
    ; A new record?
    ld a, SFX_WIN
    call play_sfx
    ld a, (digs_made)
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
    ld hl, digs_made
    cp (hl)
    ld hl, text_good
    jr c, _praise
    ld hl, text_perfect
    jr z, _praise
    ld hl, text_record
_praise:
    call show_message
    ; The water goes on until a button is pressed, but not right away.
    ld b, 40
_wait:
    push bc
    call play_step
    call take_event
    pop bc
    jr z, _nothing
    inc b
    dec b
    jr nz, _nothing
    and 1 << BTN_A | 1 << BTN_B | 1 << BTN_START
    jr nz, _next
_nothing:
    ld a, b
    or a
    jr z, _wait
    dec b
    jr _wait
_next:
    ld hl, level_choice
    inc (hl)
    ld a, (hl)
    cp LEVEL_COUNT
    jp c, start_level
    ld (hl), 0
    jp title

; Play the song at HL, unless it is playing already.
play_song:
    ld de, (music_song)
    or a
    sbc hl, de
    add hl, de
    ret z
    jp play_music
