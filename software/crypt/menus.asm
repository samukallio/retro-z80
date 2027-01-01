; --- Panel below the floor ---------------------------------------------------

MESSAGE_ROW:        equ 208
PANEL_ROW:          equ 221
CHARMS_ROW:         equ 239
ICONS_COLUMN:       equ 13

; DE = text A of those at DE.
find_text:
    or a
    ret z
    ld b, a
_text:
    ld a, (de)
    inc de
    or a
    jr nz, _text
    djnz _text
    ret

; Show the text at HL in the line for messages.
message:
    push hl
    call clear_message
    pop de
    ld b, MESSAGE_ROW
    jp print_centred

clear_message:
    push hl
    ld bc, MESSAGE_ROW * 256
    ld de, 8 * 256 + 32
    call clear_box
    pop hl
    ret

; What item A does.
item_message:
    ld de, text_items
    dec a
    call find_text
    ex de, hl
    jr message

; What the chosen tool does.
tool_message:
    ld a, (tool_chosen)
    ld hl, tools
    rst add_hl_a
    ld a, (hl)
    jr item_message

start_message:
    ld a, (floor)
    ld hl, text_king
    cp FLOORS
    jr z, message
    ld hl, text_first
    dec a
    jr z, message
    jr clear_message

; Everything in the panel, except for the message.
draw_panel:
    call draw_hearts
    ld de, text_floor
    ld bc, 256 * (PANEL_ROW + 13) + 1
    call print
    ld a, (floor)
    call print_digit
    ld bc, 256 * (PANEL_ROW + 25) + 1
    ld a, (floor)
    cp FLOORS
    jr nz, _gold
    ld de, text_health
    call print
    ld a, (FIRST + T_HEALTH)
    call print_digit
    jr _tools
_gold:
    ld de, text_gold
    call print
    call print_gold
_tools:
    ld a, (weapon)
    ld bc, PANEL_ROW * 256 + ICONS_COLUMN
    call draw_icon
    ld hl, tools
    ld e, 0
_tool:
    inc c                           ; Two columns for the picture, one for the number, and one
    ld a, c                         ; between them.
    and $FC
    add a, 4
    ld c, a
    ld a, (hl)
    push hl
    push de
    call draw_icon
    pop de
    ld a, (tool_chosen)
    cp e
    call z, invert_icon
    pop hl
    push bc
    ld a, (hl)
    or a
    ld a, ' '
    jr z, _none
    inc hl
    inc hl
    inc hl
    ld a, (hl)
    dec hl
    dec hl
    dec hl
    add a, '0'
_none:
    inc c
    inc c
    push af
    ld a, b
    add a, 8
    ld b, a
    pop af
    call print_char
    pop bc
    inc hl
    inc e
    ld a, e
    cp 3
    jr nz, _tool
    ld a, (has_key)
    or a
    jr z, _no_key
    ld a, ITEM_KEY
_no_key:
    ld c, 28
    call draw_icon
    ; Charms.
    ld a, (charms)
    ld e, a
    ld d, ITEM_CHARMS + 1
    ld bc, CHARMS_ROW * 256 + ICONS_COLUMN
_charm:
    srl e
    ld a, 0
    jr nc, _no_charm
    ld a, d
_no_charm:
    push de
    call draw_icon
    pop de
    inc c
    inc c
    inc c
    inc d
    ld a, d
    cp ITEM_KEY
    jr nz, _charm
    ret

; Draw the picture of item A at row B, column C, or nothing if it is 0.  Keeps BC.
draw_icon:
    push af
    ld de, 16 * 256 + 2
    push bc
    call clear_box
    pop bc
    pop af
    or a
    ret z
    push bc
    dec a
    ld hl, icon_data
    call picture
    push hl
    call shadow_address
    pop de
    call add_picture
    pop bc
    ret

invert_icon:
    push bc
    call shadow_address
    ld bc, 31
    ld a, 16
_row:
    push af
    ld a, (hl)
    cpl
    ld (hl), a
    inc hl
    ld a, (hl)
    cpl
    ld (hl), a
    add hl, bc
    pop af
    dec a
    jr nz, _row
    pop bc
    ret

print_digit:
    add a, '0'
    jp print_char

print_gold:
    ld hl, gold + 1
; Print 4 digits, from the two bytes that end at HL.
print_number:
    call _byte
    dec hl
_byte:
    ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call _digit
    ld a, (hl)
_digit:
    and $0F
    jr print_digit

; Hearts.  Those that the hero will lose by staying here are blinking.
draw_hearts:
    rst hero_square
    ld h, HARM_SHOWN / 256
    ld a, (blink)
    and 16
    jr z, _shown
    ld a, (hl)
_shown:
    ld e, a
    ld a, (HERO + T_HEALTH)
    sub e
    jr nc, _enough
    xor a
_enough:
    ld e, a
    ld a, (hearts_most)
    ld d, a
    ld bc, 256 * (PANEL_ROW + 1) + 1
_heart:
    ld a, e
    or a
    ld a, '%'                       ; An empty one.
    jr z, _empty
    dec e
    ld a, '&'
_empty:
    call print_char
    dec d
    jr nz, _heart
    ret

; --- Pause -------------------------------------------------------------------
;
; Two pages: what is on this floor, and what the hero has.

pause:
    rst sound
    db SFX_MENU
    ld hl, text_pause
    call message
    call clear_page
    ld e, THING_RAT
_type:
    ld ix, FIRST
_look:
    ld a, (ix + T_TYPE)
    cp e
    jr z, _found
    ld a, ixl
    add a, THING_SIZE
    ld ixl, a
    jr nz, _look
    jr _next
_found:
    push de
    ld c, 8
    ld d, 0
    ld a, e
    dec a
    push af
    push bc
    call draw_sprite
    pop bc
    pop af
    dec a
    ld de, text_things
    call print_line
    pop de
_next:
    inc e
    ld a, e
    cp THING_KING + 1
    jr nz, _type
    call wait_button
    jr nz, _leave
    call clear_page
    ld hl, weapon
    ld e, 4
_item:
    ld a, (hl)
    inc hl
    call _line
    dec e
    jr nz, _item
    ld a, (charms)
    ld e, a
    ld a, ITEM_CHARMS
_charm:
    inc a
    srl e
    push af
    call c, _line
    pop af
    jr nz, _charm
    call wait_button
    jr nz, _leave
    call clear_message
    jp redraw_all
_leave:
    call clear_message
    ld a, OVER_LEFT
    ld (run_over), a
    ret

; Item A, and what it does.  Keeps DE and HL.
_line:
    or a
    ret z
    push hl
    push de
    ld c, 1
    push af
    call draw_icon
    pop af
    dec a
    ld de, text_items
    call print_line
    pop de
    pop hl
    ret

; Print text A of those at DE beside a picture, and go to the next line.
print_line:
    push bc
    call find_text
    pop bc
    ld c, 4
    ld a, b
    add a, 4
    ld b, a
    call print
    ld a, b
    add a, 12
    ld b, a
    ret

; Wait for a button.  NZ if it is Select.
wait_button:
    xor a
    ld (queued), a
_frame:
    call present
    call random                     ; The time makes the floors different.
    ld a, (queued)
    and $F0
    jr z, _frame
    push af
    rst sound
    db SFX_MENU
    pop af
    and 1 << BTN_SELECT
    ret

; Clear everything above the panel, and B = first row.
clear_page:
    push de
    ld bc, 0
    ld de, MESSAGE_ROW * 256 + 32
    call clear_box
    pop de
    ld b, 2
    ret

; --- Title -------------------------------------------------------------------

TITLE_ROW:          equ 22
PARADE_ROW:         equ 66
HELP_ROW:           equ 100
RECORD_ROW:         equ 206

title:
    ld sp, STACK_TOP
    call clear_screen
    ld de, text_title
    ld bc, TITLE_ROW * 256 + 6
_letter:
    ld a, (de)
    inc de
    or a
    jr z, _letters_done
    push de
    push bc
    call big_char
    pop bc
    pop de
    ld a, c
    add a, 4
    ld c, a
    jr _letter
_letters_done:
    ld de, text_help
    ld bc, HELP_ROW * 256 + 5
_line:
    ld a, (de)
    or a
    jr z, _lines_done
    call print
    ld c, 5
    ld a, b
    add a, 15
    ld b, a
    jr _line
_lines_done:
    ld de, text_start
    ld b, RECORD_ROW + 20
    call print_centred
    ld bc, RECORD_ROW * 256 + 7
    ld de, text_record
    call print
    ld hl, RECORDS + 1
    call print_number
    ; Some of the inhabitants.
    ld bc, PARADE_ROW * 256 + 24
    xor a
_monster:
    push af
    push bc
    ld d, 0
    call draw_sprite
    ld de, 16 * 256 + 2
    call mark_area
    pop bc
    ld a, c
    add a, 24
    ld c, a
    pop af
    inc a
    cp 9
    jr nz, _monster
    ld hl, song_title
    call play_music
    call wait_button
    rst sound
    db SFX_STAIRS
    call clear_screen
    call play_run
    ; fall through to the end of the run

run_ends:
    xor a
    ld (music_on), a
    ld a, (run_over)
    cp OVER_WON
    ld hl, song_title
    call z, play_music
    ld bc, 66 * 256
    ld de, 80 * 256 + 32
    call clear_box
    ld a, (run_over)
    ld de, text_dead
    dec a
    jr z, _result
    ld de, text_won
    dec a
    jr z, _result
    ld de, text_left
_result:
    ld b, 80
    call print_centred
    ld bc, 106 * 256 + 7
    ld de, text_floor
    call print
    ld a, (floor)
    call print_digit
    inc c
    inc c
    ld de, text_gold
    call print
    call print_gold
    ; The highest gold counts.
    ld hl, (RECORDS)
    ld de, (gold)
    or a
    sbc hl, de
    jr nc, _no_record
    ld (RECORDS), de
    call sum_records
    ld (hl), a
    ld de, text_new
    ld b, 120
    call print_centred
_no_record:
    ld b, 40                        ; Somebody may still be pressing buttons.
_pause:
    push bc
    call present
    pop bc
    djnz _pause
    call wait_button
    jp title

clear_screen:
    ld bc, 0
    ld de, 32                       ; 256 rows
    jp clear_box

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
    rst add_hl_a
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

; --- Record ------------------------------------------------------------------
;
; The gold of the best run (2 bytes, BCD), and a check sum, because the record
; survives a reset, but not turning off the power.

check_records:
    call sum_records
    cp (hl)
    ret z
    ld b, 3
    xor a
_clear:
    ld (hl), a
    dec l
    djnz _clear
    ret

; A = check sum, and HL = its address.
sum_records:
    ld hl, RECORDS
    xor a
    ld b, 2
_add:
    add a, (hl)
    rlca
    inc l
    djnz _add
    ret
