; --- Title -------------------------------------------------------------------

text_shrike:        db "SHRIKE", 0
text_start:         db "PRESS A TO FLY", 0
text_how1:          db "D-PAD   MOVE", 0
text_how2:          db "HOLD A  FIRE", 0
text_how3:          db "B       BOMB", 0
text_how4:          db "START   PAUSE", 0
text_best:          db "BEST ", 0

title:
    ld hl, song_title
    call play_music
    xor a
    ld (sector), a
    ld (hurt_timer), a
    call clear_objects
    call init_ground
    call clear_objects              ; Without the targets on the ground.
    call init_player
    ; A black band for the text.
    ld hl, SHADOW + 5 * 256
    ld bc, 19 * 256 - 1
    call clear_area
    ld hl, text_shrike
    ld bc, 4 * 256 + 6
    call draw_big_text
    ld hl, text_start
    ld bc, 9 * 256 + 20
    call draw_text
    ld hl, text_how1
    ld bc, 10 * 256 + 11
    call draw_text
    ld hl, text_how2
    ld bc, 10 * 256 + 13
    call draw_text
    ld hl, text_how3
    ld bc, 10 * 256 + 15
    call draw_text
    ld hl, text_how4
    ld bc, 10 * 256 + 17
    call draw_text
    ld hl, best
    ld a, (hl)
    inc hl
    or (hl)
    inc hl
    or (hl)
    jr z, _no_best
    ld hl, text_best
    ld bc, 9 * 256 + 22
    call draw_text
    push bc
    pop de
    ld hl, best + 2
    ld b, 3
    call draw_amount
_no_best:
    call show_all
_loop:
    call read_input
    call random
    ld hl, tick
    inc (hl)
    ; The ship swings from side to side.
    ld a, (hl)
    ld bc, $0100 * SPR_BANK_RIGHT + 1
    rlca
    jr nc, _right
    ld bc, $0100 * SPR_BANK_LEFT + 255
_right:
    ld ix, PLAYER
    ld (ix+O_SPR), b
    ld a, (ix+O_X)
    add a, c
    cp 40
    jr c, _turned
    cp 200
    jr nc, _turned
    ld (ix+O_X), a
_turned:
    call render
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_START
    jr z, _loop

    ; A new game.
    ld hl, money
    ld bc, best - money - 1
    call clear_area
    ld a, 1
    ld (cannon), a
    inc a
    ld (bombs), a
    inc a
    ld (ships), a
    ld a, 8
    ld (shield), a
    ld (shield_max), a

; --- Missions ----------------------------------------------------------------

next_mission:
    ld a, (mission)
    ld b, -1
_sector:
    inc b
    sub 3
    jr nc, _sector
    ld a, b
    ld (sector), a
    ld a, (tour)
    add a, a
    add a, a
    ld hl, mission
    add a, (hl)
    ld (level), a
    srl a
    inc a
    cp 8
    jr c, _speed
    ld a, 7
_speed:
    ld (bullet_speed), a
    call hangar

    ; Remember the state of the ship, in case it gets lost.
    ld hl, saved
    ld de, saved_copy
    ld bc, saved_end - saved
    ldir

    call prepare_sprites
    call clear_objects
    call init_ground
    call init_player
    call init_script
    ld a, (mission)
    ld hl, song_sortie
    sub 1
    jr z, _raid
    sub 3
    jr z, _raid
    sub 3
    jr nz, _music
_raid:
    ld hl, song_raid
_music:
    call play_music
    call show_all
    ld a, 2
    ld (hud_change), a

game_loop:
    call read_input
    ld a, (input_pressed)
    bit BTN_START, a
    call nz, pause
    ld hl, tick
    inc (hl)
    ; The ground moves by one row every other frame.
    bit 0, (hl)
    jr z, _no_scroll
    ld hl, (camera)
    dec hl
    ld (camera), hl
    ld a, 1
    ld (scrolled), a
_no_scroll:
    call update_player
    call update_shots
    call list_shots
    call update_enemies
    call update_eshots
    call update_pickups
    call update_script
    ld hl, hud_change
    ld a, (hl)
    or a
    jr z, _no_hud
    ld (hl), 0
    ld (hud_dirty), a
    call update_hud                 ; A = what has changed
_no_hud:
    call render
    ld a, (phase)
    cp PHASE_DONE
    jr c, game_loop
    jr nz, _lost

    ld hl, text_complete
    call message
    ld hl, mission
    inc (hl)
    ld a, (hl)
    cp 9
    jp nz, next_mission
    ; That was the last one.  Start again with faster bullets.
    ld (hl), 0
    ld hl, tour
    inc (hl)
    ld hl, song_title
    call play_music
    ld hl, text_victory
    call message
    jp next_mission

_lost:
    ld hl, ships
    dec (hl)
    jr z, game_over
    ld hl, saved_copy
    ld de, saved
    ld bc, saved_end - saved
    ldir
    ld a, (shield_max)
    ld (shield), a
    ld hl, text_lost
    call message
    jp next_mission

game_over:
    ; Compare the score with the best one, from the highest byte.
    ld hl, score + 2
    ld de, best + 2
    ld b, 3
_compare:
    ld a, (de)
    cp (hl)
    jr c, _better
    jr nz, _worse
    dec hl
    dec de
    djnz _compare
    jr _worse
_better:
    ld hl, score
    ld de, best
    ld bc, 3
    ldir
_worse:
    ld hl, text_over
    call message
    jp title

text_complete:      db "MISSION COMPLETE", 0
text_lost:          db "SHIP LOST", 0
text_over:          db "GAME OVER", 0
text_victory:       db "THE SKY IS YOURS", 0
text_score:         db "SCORE ", 0

; Show the text at HL and the score until A is pressed.
message:
    push hl
    call empty_screen
    pop hl
    ; Centre it.
    push hl
    ld b, 33
_length:
    ld a, (hl)
    inc hl
    dec b
    or a
    jr nz, _length
    srl b
    pop hl
    ld c, 12
    call draw_text
    ld hl, text_score
    ld bc, 9 * 256 + 15
    call draw_text
    push bc
    pop de
    ld hl, score + 2
    ld b, 3
    call draw_amount
    call show_all
    ; Not too fast, because the fire button may still be in use.
    ld b, 30
_wait:
    push bc
    call wait_frame
    pop bc
    djnz _wait
; Wait for A or START to be pressed.
pause:
    call wait_frame
    call read_input
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_START
    jr z, pause
    ret

empty_screen:
    call clear_objects
    call clear_shadow
    ld hl, 0
    ld (camera), hl
    ret

; --- Status line -------------------------------------------------------------

text_warning:       db "    WARNING     ", 0

update_hud:
    rrca
    jr c, _money                    ; Nothing else has changed.
    ld hl, HUD
    ld bc, 255
    call clear_area
    ld b, 0
    ld a, '$'
    call hud_char
    ld b, 5
    ld a, '0'
    call hud_char
    call _others
_money:
    ld b, 1
    ld a, (money + 1)
    call _two_digits
    ld a, (money)
    jp _two_digits
_others:

    ld a, (phase)
    cp PHASE_WARNING
    jr nz, _shield
    ld b, 8
    ld hl, text_warning
_text:
    ld a, (hl)
    inc hl
    or a
    jr z, _bombs
    push hl
    call hud_char
    pop hl
    jr _text

_shield:
    ld hl, shield_max
    ld b, (hl)
    ld a, (shield)
    ld c, a
    ld hl, HUD + 8
_unit:
    push hl
    ld a, c
    or a
    ld d, $42                       ; Empty
    jr z, _empty
    dec c
    ld d, $7E
_empty:
    ld (hl), $7E
    ld a, l
    rept 5
    add a, 32
    ld l, a
    ld (hl), d
    endm
    add a, 32
    ld l, a
    ld (hl), $7E
    pop hl
    inc l
    djnz _unit

_bombs:
    ld hl, small_data + (SPR_MISSILE - $80) * SMALL_ROWS
    ld b, 25
    call hud_glyph
    ld a, (bombs)
    add a, '0'
    call hud_char
    ld b, 29
    ld a, (sector)
    add a, '1'
    call hud_char
    ld a, '-'
    call hud_char
    ld a, (mission)
_modulo:
    sub 3
    jr nc, _modulo
    add a, 3 + '1'
    call hud_char

    ; The boss has a line at the bottom.
    ld a, (phase)
    cp PHASE_BOSS
    ret nz
    ld a, (boss_hp)
    ld hl, HUD + 7 * 32
_line:
    sub 8
    ret c
    ld (hl), $FF
    inc l
    jr _line

_two_digits:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and 15
    add a, '0'
; Draw the character A at column B of the status line.
hud_char:
    call glyph
hud_glyph:
    push bc
    ld d, HUD / 256
    ld e, b
    ld b, 7
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 32
    ld e, a
    djnz _row
    pop bc
    inc b
    ret

; --- Hangar ------------------------------------------------------------------

sector_names:
    dw text_coast, text_canyon, text_city
text_coast:         db "PIRATE COAST", 0
text_canyon:        db "RED CANYON", 0
text_city:          db "IRON CITY", 0
text_hangar:        db "HANGAR", 0
text_money:         db "MONEY  $", 0
text_ships:         db "SHIPS  ", 0
text_max:           db "  MAX  ", 0

item_names:
    db "CANNON      ", 0
    db "MISSILES    ", 0
    db "REPAIR      ", 0
    db "MORE SHIELD ", 0
    db "BOMB        ", 0
    db "FLY MISSION ", 0
ITEM_COUNT:         equ 6
ITEM_ROW:           equ 15          ; Of the first one, two rows for each.

; Variable, highest value, amount, and the prices (BCD, units of 10), from the first
; value on.  Only the first two items get more expensive.
item_info:
    dw cannon
    db 4, 1
    dw $0300, $1000, $2200
    dw missiles
    db 2, 1
    dw $0900, $2000, 0
    dw shield
    db 0, 2
    dw $0080, 0, 0
    dw shield_max
    db 16, 2
    dw $0400, 0, 0
    dw bombs
    db 5, 1
    dw $0100, 0, 0

; Buy equipment, and return when the player wants to fly.
hangar:
    ld hl, song_title
    call play_music
    call empty_screen
    ld hl, text_hangar
    ld bc, 4 * 256 + 1
    call draw_big_text
    ld a, (sector)
    add a, a
    ld e, a
    ld d, 0
    ld hl, sector_names
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld bc, 5 * 256 + 8
    call draw_text
    ld hl, text_ships
    ld bc, 5 * 256 + 12
    call draw_text
    ld a, (ships)
    call draw_digit
    ld a, ITEM_COUNT - 1
    ld (cursor), a
    call draw_items
    call show_all
_loop:
    call wait_frame
    call read_input
    call random
    ld a, (input_pressed)
    ld c, a
    ld hl, cursor
    ld a, (hl)
    bit BTN_UP, c
    jr z, _not_up
    dec a
    jp p, _move
    ld a, ITEM_COUNT - 1
    jr _move
_not_up:
    bit BTN_DOWN, c
    jr z, _not_down
    inc a
    cp ITEM_COUNT
    jr c, _move
    xor a
_move:
    ld (hl), a
    ld a, SFX_CURSOR
    call play_sfx
    jr _redraw
_not_down:
    bit BTN_A, c
    jr z, _loop
    cp ITEM_COUNT - 1
    jr z, _fly
    call buy
_redraw:
    call draw_items
    ld bc, 6 * 256 + 64            ; Everything below the title.
    call show_rows
    jr _loop
_fly:
    ld a, SFX_BUY
    jp play_sfx

; HL = price of the item A in BCD, IY = its information.  Carry is set if there is
; nothing to buy.
item_price:
    push af
    ld hl, item_info
    ld de, 10
    call add_multiple
    push hl
    pop iy
    pop af
    ld l, (iy+0)
    ld h, (iy+1)
    ld c, (hl)                      ; C = what the player has
    ld b, (iy+2)
    cp 2
    jr nz, _limit
    ld hl, shield_max
    ld b, (hl)
_limit:
    ld l, (iy+4)
    ld h, (iy+5)
    jr nc, _one_price
    ; The cannon starts at 1, the missiles at 0.
    xor 1
    neg
    add a, c
    push bc
    add a, a
    ld c, a
    ld b, 0
    push iy
    pop hl
    add hl, bc
    ld bc, 4
    add hl, bc
    pop bc
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
_one_price:
    ld a, c
    cp b
    ccf
    ret

buy:
    ld a, (cursor)
    call item_price
    jr c, _no
    ; Enough money?
    ex de, hl
    ld hl, money
    ld a, (hl)
    sub e
    daa
    ld c, a
    inc hl
    ld a, (hl)
    sbc a, d
    daa
    jr c, _no
    ld (hl), a
    dec hl
    ld (hl), c
    ld l, (iy+0)
    ld h, (iy+1)
    ld a, (hl)
    add a, (iy+3)
    ld (hl), a
    ; A larger shield also gets a little repair.
    ld a, (cursor)
    cp 3
    ld b, 2
    call z, repair
    ld b, 0
    call repair                     ; Not more than the maximum.
    ld a, SFX_BUY
    jp play_sfx
_no:
    ld a, SFX_NO
    jp play_sfx

draw_items:
    ld hl, text_money
    ld bc, 5 * 256 + 10
    call draw_text
    push bc
    pop de
    ld hl, money + 1
    ld b, 2
    call draw_amount

    ld hl, item_names
    xor a
_item:
    push af
    push hl
    ; An arrow in front of the current one.
    add a, a
    add a, ITEM_ROW
    ld c, a
    ld b, 3
    ld hl, cursor
    pop de
    pop af
    push af
    push de
    cp (hl)
    ld a, '<'                       ; This is where the arrow is stored.
    jr z, _arrow
    ld a, ' '
_arrow:
    call draw_char
    inc b
    pop hl
    call draw_text
    pop af
    push af
    push hl
    push bc
    cp ITEM_COUNT - 1
    jr z, _mission
    ; What the player has, and the price.
    call item_price
    push af
    ld a, c
    pop de                          ; Carry in E.
    pop bc
    push hl
    push de
    call draw_number
    pop de
    pop hl
    bit 0, e
    jr nz, _none
    push hl
    ld a, ' '
    call draw_char
    ld a, '$'
    call draw_char
    pop hl
    ld (temp), hl
    push bc
    pop de
    ld hl, temp + 1
    ld b, 2
    call draw_amount
    jr _next
_none:
    ld hl, text_max
    call draw_text
    jr _next
_mission:
    pop bc
    ld a, (mission)
    call draw_mission
_next:
    pop hl
    pop af
    inc a
    cp ITEM_COUNT
    jr nz, _item
    ret

; Draw the number A with up to two digits.
draw_number:
    ld d, ' '
    cp 10
    jr c, _one
    ld d, '1'
    sub 10
_one:
    ld e, a
    push de
    ld a, d
    call draw_char
    pop de
    ld a, e
    jp draw_digit
