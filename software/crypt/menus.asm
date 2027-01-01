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
    or a
    ret z
    jr item_message

start_message:
    ld hl, text_shop
    ld a, (shop)
    or a
    jr nz, message
    ld a, (floor)
    ld hl, text_first
    dec a
    jr z, message
    ld hl, text_garden
    cp 5 - 1
    jr z, message
    ld hl, text_depths
    cp 9 - 1
    jr z, message
    inc a
    and 3
    jr nz, clear_message
    ld de, text_bosses
    ld a, (boss)
    call find_text
    ex de, hl
    jr message

; Everything in the panel, except for the message.
draw_panel:
    call draw_hearts
    ld bc, 256 * (PANEL_ROW + 13) + 1
    ld a, (shop)
    or a
    ld de, text_merchant
    jr z, _floor
    call print
    jr _below
_floor:
    call print_floor
    ld de, text_blank
    call print
_below:
    ld bc, 256 * (PANEL_ROW + 25) + 1
    ld a, (FIRST + T_TYPE)
    cp THING_KING
    jr nz, _gold
    ld de, text_health
    call print
    ld a, (FIRST + T_HEALTH)
    ld d, ' '
    cp 10
    jr c, _one
    ld d, '1'
    sub 10
_one:
    push af
    dec c
    ld a, d
    call print_char
    pop af
    call print_digit
    jr _tools
_gold:
    ld de, text_gold
    call print
    ld hl, gold + 1
    call print_number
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

; "FLOOR" and its number, with 1 or 2 digits.
print_floor:
    ld de, text_floor
    call print
    ld a, (floor)
    cp 10
    jr c, print_digit
    push af
    ld a, '1'
    call print_char
    pop af
    sub 10
    jr print_digit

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
; Three pages: what is on this floor, what the hero has, and what the signs mean.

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
    ld a, b                         ; Is there still room?
    cp 12 * 16
    jr nc, _next
    push de
    ld a, e
    cp THING_KING
    jr nz, _no_boss
    ld a, (boss)
    add a, e
_no_boss:
    dec a
    push af
    ld a, e
    dec a
    cp THING_KING - 1               ; A boss is too large for a picture.
    jr z, _no_picture
    ld c, 8
    ld d, 0
    push bc
    call draw_sprite
    pop bc
_no_picture:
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
    call show_signs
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

; A page that explains the signs.
show_signs:
    call clear_page
    ld hl, sign_pictures
    ld de, text_signs
_sign:
    ld a, (hl)
    inc hl
    push hl
    push de
    push bc
    bit 7, a
    jr nz, _tile
    ld c, 8
    ld d, 0
    call draw_sprite
    jr _text
_tile:
    and $7F
    ld hl, tile_data
    call picture
    push hl
    ld c, 1
    call shadow_address
    pop de
    call add_picture
_text:
    pop bc
    pop de
    ld c, 4
    ld a, b
    add a, 4
    ld b, a
    call print                      ; DE goes on to the next text.
    ld a, b
    add a, 12
    ld b, a
    pop hl
    cp 2 + SIGNS * 16
    jr nz, _sign
    ret
SIGNS:              equ 12
sign_pictures:
    db $80 + TILE_STRIPES, SPRITE_DAMAGE0, SPRITE_ARROW0, SPRITE_GRAVE, SPRITE_AWAKE, SPRITE_ASLEEP
    db SPRITE_STUNNED, SPRITE_SHIELDED, SPRITE_HEALTH1, $80 + TILE_SPIKES, $80 + TILE_FIRE, $80 + TILE_PORTAL

; Wait for a button.  NZ if it is Select.
wait_button:
    call wait_press
    push af
    rst sound
    db SFX_MENU
    pop af
    and 1 << BTN_SELECT
    ret
; A = the next button that is pressed: A, B, Start or Select.
wait_press:
    ld e, $F0
; ... or one of those in E.
wait_for:
    xor a
    ld (queued), a
_frame:
    push de
    call present
    call random                     ; The time makes the floors different.
    pop de
    ld a, (queued)
    and e
    jr z, _frame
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

TITLE_ROW:          equ 14
PARADE_ROW:         equ 54
HEROES_ROW:         equ 90
NAME_ROW:           equ 116
SPECIAL_ROW:        equ 130
EQUIPMENT_ROW:      equ 146
START_HEARTS_ROW:   equ 170
RECORD_ROW:         equ 190

title:
    ld sp, STACK_TOP
    ld hl, song_title
    call go_on_music
title_page:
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
    ld de, text_start
    ld b, RECORD_ROW + 24
    call print_centred
    ld de, text_play
    ld b, RECORD_ROW + 42
    call print_centred
    ; Some of the inhabitants.
    ld bc, PARADE_ROW * 256 + 24
    ld a, SPRITE_RAT
_monster:
    push af
    push bc
    ld d, 0
    call draw_sprite
    pop bc
    ld a, c
    add a, 24
    ld c, a
    pop af
    inc a
    cp SPRITE_RAT + 9
    jr nz, _monster
_choice:
    call draw_heroes
    ld e, $F3                       ; Also left and right
    call wait_for
    bit BTN_A, a
    jr nz, _start
    bit BTN_START, a
    jr nz, _help
    and 3
    jr z, _choice
    dec a                           ; Left is 1, right is 2.
    add a, a
    dec a
    ld hl, hero_kind
    add a, (hl)
    and HEROES - 1
    ld (hl), a
    rst sound
    db SFX_MENU
    jr _choice
_help:
    rst sound
    db SFX_MENU
    call show_controls
    call wait_button
    call clear_screen
    call show_signs
    call wait_button
    jp title_page
_start:
    rst sound
    db SFX_STAIRS
    call clear_screen
    call play_run
    jp run_ends

; How to play.
show_controls:
    call clear_screen
    ld de, text_controls
    ld bc, 20 * 256 + 2
_line:
    ld a, (de)
    or a
    ret z
    call print
    ld c, 2
    ld a, b
    add a, 18
    ld b, a
    jr _line

; The heroes, and everything about the one that is chosen.
draw_heroes:
    ld bc, HEROES_ROW * 256
    ld de, 256 * (RECORD_ROW + 8 - HEROES_ROW) + 32
    call clear_box
    ld bc, HEROES_ROW * 256 + 56
    xor a
_hero:
    push af
    push bc
    call hero_sprite
    ld d, 0
    call draw_sprite
    pop bc
    pop af
    ld hl, hero_kind
    cp (hl)
    jr nz, _other
    push af
    push bc
    ld a, c
    rrca
    rrca
    rrca
    ld c, a
    call invert_icon
    pop bc
    pop af
_other:
    push af
    ld a, c
    add a, 40
    ld c, a
    pop af
    inc a
    cp HEROES
    jr nz, _hero
    ld a, (hero_kind)
    add a, a
    ld de, text_heroes
    call find_text
    push de
    ld b, NAME_ROW
    call print_centred
    pop de
    ld a, 1
    call find_text
    ld b, SPECIAL_ROW
    call print_centred
    call hero_row
    ld e, (hl)                      ; Hearts
    inc hl
    push de
    ; Weapon, tools and charm.
    ld bc, EQUIPMENT_ROW * 256 + 9
    ld e, 4
_item:
    ld a, (hl)
    inc hl
    push hl
    push de
    or a
    call nz, _icon
    pop de
    pop hl
    dec e
    jr nz, _item
    ld a, (hl)
    ld d, ITEM_CHARMS
_charm:
    or a
    jr z, _charms_done
    inc d
    srl a
    jr nc, _charm
    push af
    ld a, d
    push de
    call _icon
    pop de
    pop af
    jr _charm
_charms_done:
    pop de
    ld bc, START_HEARTS_ROW * 256 + 9
_heart:
    ld a, '&'
    call print_char
    dec e
    jr nz, _heart
    ld bc, RECORD_ROW * 256 + 7
    ld de, text_record
    call print
    call hero_record
    inc hl
    jp print_number
_icon:
    call draw_icon
    inc c
    inc c
    inc c
    ret

run_ends:
    call stop_music
    ld a, (run_over)
    ld hl, song_death
    cp OVER_WON
    jr c, _song
    ld hl, song_win
_song:
    cp OVER_LEFT
    call nz, start_song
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
    ld bc, 104 * 256 + 12
    call print_floor
    ld bc, 118 * 256 + 8
    ld de, text_found
    call print
    ld hl, earned + 1
    call print_number
    ; The highest gold of each hero counts.
    call hero_record
    ld e, (hl)
    inc hl
    ld d, (hl)
    push hl
    ld hl, (earned)
    or a
    ex de, hl
    sbc hl, de
    pop hl
    jr nc, _no_record
    ld (hl), d
    dec hl
    ld (hl), e
    call sum_records
    ld (hl), a
    ld de, text_new
    ld b, 132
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

; HL = record of the chosen hero.
hero_record:
    ld hl, RECORDS
    ld a, (hero_kind)
    add a, a
    jp add_hl_a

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
; The gold of the best run of every hero (2 bytes each, BCD), a check sum, and a byte that is always
; the same, because the records survive a reset, but not turning off the power.

RECORDS_SIGN:       equ $C5

check_records:
    call sum_records
    cp (hl)
    inc l
    ld a, RECORDS_SIGN
    jr nz, _bad
    cp (hl)
    ret z
_bad:
    ld (hl), a
    dec l
    ld b, HEROES * 2 + 1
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
    ld b, HEROES * 2
_add:
    add a, (hl)
    rlca
    inc l
    djnz _add
    ret
