; --- Picture ------------------------------------------------------------------

; Draw everything that has changed since the last frame.
draw_game:
    call erase_all
    ; More cells would take too long, especially when the tape moves as well.
    ld b, 3
    ld a, (tape_wait)
    dec a
    jr z, _cell
    dec b
_cell:
    push bc
    call draw_next_cell
    pop bc
    djnz _cell
    call draw_tape
    call draw_hud
    call draw_water
    ld a, (tilt)
    or a
    call nz, draw_specks
    call draw_broken
    ld ix, cook1
    call draw_front
    ld ix, cook2
    call draw_front
    call draw_movers
    ; The cook who is further up comes first.
    ld ix, cook1
    ld hl, cook2
    ld a, (cook1 + C_Y + 1)
    ld b, a
    ld a, (cook2 + C_Y + 1)
    cp b
    jr nc, _sorted
    ld ix, cook2
    ld hl, cook1
_sorted:
    push hl
    call draw_cook
    pop ix
    call draw_cook
    ld ix, cook1
    call draw_signs
    ld ix, cook2
    jp draw_signs

; --- Cells --------------------------------------------------------------------

; Draw everything in the kitchen.
draw_kitchen:
    ld l, 0
_cell:
    push hl
    call draw_cell
    pop hl
    inc l
    ld a, l
    and $0F
    cp KITCHEN_W
    jr nz, _cell
    inc l
    ld a, l
    cp KITCHEN_H * 16
    jr c, _cell
    ret

; The next cell in the queue
draw_next_cell:
    ld a, (queue_in)
    ld c, a
    ld a, (queue_out)
    cp c
    ret z
    ld c, a
    inc a
    and QUEUE_SIZE - 1
    ld (queue_out), a
    ld a, c
    ld hl, queue
    call add_hl_a
    ld l, (hl)
    ld h, QUEUED / 256
    ld (hl), 0

; Draw the cell L into BACK, and copy it to SHADOW.
draw_cell:
    ld a, l
    ld (drawn_cell), a
    ld c, l
    and $0F
    add a, a
    inc a                           ; KITCHEN_X is one byte.
    ld b, a
    ld a, c
    and $F0
    add a, KITCHEN_Y
    ld c, b
    ld b, a
    push bc
    push hl
    call shadow_address
    set 5, h
    ld (drawn_address), hl
    ex de, hl
    pop hl
    ; The tile: 32 bytes
    ld h, KIND / 256
    ld a, (hl)
    push af
    push hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, gfx_tiles
    add hl, bc
    ld b, 16
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    inc e
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 31
    ld e, a
    jr nc, _same_page
    inc d
_same_page:
    djnz _row
    pop hl
    pop af
    call draw_contents
    ; To the picture
    pop bc
    ld de, $1002
    jp restore_area

; What is in the cell L of the kind A.
draw_contents:
    cp K_SMOOTH
    jp z, draw_edges
    cp K_RACK
    jr z, _plates
    cp K_RETURN
    jr z, _dirty
    cp K_SINK
    jr z, _dirty
    cp K_POT
    jp z, _pot
_item:
    push af
    ld h, ITEM / 256
    ld a, (hl)
    or a
    jr z, _empty
    cp I_RESERVED
    call nz, draw_item
_empty:
    ld a, (drawn_cell)
    ld l, a
    pop af
    cp K_BOARD
    ret c
    ld h, PROG / 256
    ld c, (hl)
    ld b, BOARD_TIME
    cp K_BOARD
    jr z, _bar
    ld b, TABLE_TIME
    cp K_TABLE
    jr z, _bar
    ld b, OVEN_TIME
    cp K_OVEN
    jr z, _bar
    cp K_PAN
    ret nz
    ld b, PAN_TIME
    ld h, ITEM / 256
    ld a, (hl)
    cp I_FRIED
    jr c, _bar
    ld b, PAN_BURN
_burns:
    ; In the last part before it burns, there is a sign that blinks.
    ld a, b
    sub c
    cp 50
    ret nc
    and 4
    ret z
    ld a, SIGN_WARN
    jp draw_sign
_plates:
    ld a, (plates)
    or a
    ld a, I_PLATE
    jr z, _two
    jr _count
_dirty:
    ld a, I_DIRTY
_count:
    ld h, AUX / 256
    ld b, (hl)
    inc b
    dec b
    jr z, _washed
    dec b
    jr z, _one
_two:
    push af
    call draw_item
    pop af
    ; The second one is 4 rows above.
    ld hl, (drawn_address)
    push hl
    ld bc, -128
    add hl, bc
    ld (drawn_address), hl
    call draw_item
    pop hl
    ld (drawn_address), hl
    jr _washed
_one:
    call draw_item
_washed:
    ld a, (drawn_cell)
    ld l, a
    ld h, PROG / 256
    ld c, (hl)
    ld b, SINK_TIME
_bar:
    ld a, c
    or a
    ret z
    jr draw_bar
_pot:
    ld h, PROG / 256
    ld c, (hl)
    ld h, ITEM / 256
    ld a, (hl)
    or a
    ret z
    cp POT_BURNT
    ld a, I_BURNT
    jr z, draw_item
    push bc
    ld a, (hl)
    push af
    sub POT_CARROT
    ld hl, pot_signs
    call add_hl_a
    ld a, (hl)
    call draw_sign
    pop af
    pop bc
    cp POT_COOKS
    ret c
    ld b, POT_TIME
    cp POT_READY
    jr c, _bar
    push bc
    ld a, SIGN_STEAM
    call draw_sign
    pop bc
    ld b, POT_BURN
    jr _burns

; For POT_CARROT and the following ones.
pot_signs:
    db SIGN_POT_C, SIGN_POT_O, SIGN_POT_F
    db SIGN_POT_CC, SIGN_POT_OO, SIGN_POT_FO
    db SIGN_POT_CC, SIGN_POT_OO, SIGN_POT_FO

; Draw the item A in the cell that is being drawn.
draw_item:
    dec a
    ld hl, gfx_items
    jr draw_in_cell
draw_sign:
    ld hl, gfx_signs
draw_in_cell:
    call sprite_address
    ld hl, (drawn_address)
    jp draw_pair

; A bar for C of B steps, at the bottom of the cell.
draw_bar:
    ; 14 * C / B pixels
    ld l, c
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    add hl, hl
    add hl, de
    add hl, hl
    ld e, b
    ld d, 0
    ld a, -1
_divide:
    inc a
    or a
    sbc hl, de
    jr nc, _divide
    ld b, a
    inc b
    ld de, 0
    scf
_pixel:
    rl e
    rl d
    scf
    djnz _pixel
    res 0, e
    ld hl, (drawn_address)
    ld bc, 11 * 32
    add hl, bc
    call _black
    ld c, 2
_white:
    ld (hl), e
    inc l
    ld (hl), d
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    dec c
    jr nz, _white
_black:
    xor a
    ld (hl), a
    inc l
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    ret nc
    inc h
    ret

; The smooth counters have black edges where they end, so that a row of them looks like one.
draw_edges:
    ld h, KIND / 256
    ld b, 0
    ld a, K_SMOOTH
    dec l
    cp (hl)
    jr z, _left
    set 0, b
_left:
    inc l
    inc l
    cp (hl)
    jr z, _right
    set 1, b
_right:
    dec l
    ld c, a
    ld a, l
    sub 16
    ld l, a
    ld a, c
    cp (hl)
    jr z, _top
    set 2, b
_top:
    ld a, l
    add a, 32
    ld l, a
    ld a, c
    cp (hl)
    jr z, _bottom
    set 3, b
_bottom:
    ld a, l
    sub 16
    ld l, a
    push hl
    ld hl, (drawn_address)
    bit 2, b
    call nz, _line
    ld hl, (drawn_address)
    ld de, 15 * 32
    add hl, de
    bit 3, b
    call nz, _line
    bit 3, b
    jr z, _sides
    ; A dark front
    ld de, -64
    add hl, de
    ld (hl), $55
    inc l
    ld (hl), $55
    dec l
_sides:
    ld hl, (drawn_address)
    ld c, 16
    ld de, 31
_row:
    bit 0, b
    jr z, _no_left
    res 0, (hl)
_no_left:
    inc l
    bit 1, b
    jr z, _no_right
    res 7, (hl)
_no_right:
    add hl, de
    dec c
    jr nz, _row
    pop hl
    ld h, ITEM / 256
    ld a, (hl)
    or a
    ret z
    cp I_RESERVED
    ret z
    jp draw_item
_line:
    ld (hl), 0
    inc l
    ld (hl), 0
    dec l
    ret

; --- Above the kitchen --------------------------------------------------------

ORDER_ROW:          equ 2
CLOCK_ROW:          equ 2
CLOCK_COLUMN:       equ 26
SCORE_ROW:          equ 13
SCORE_COLUMN:       equ 21
STARS_ROW:          equ 22
TEXT_ROW:           equ 245

draw_hud:
    ; One order per frame
    ld hl, tickets_changed
    ld a, (hl)
    or a
    jr z, _orders_done
    ld c, 0
    ld de, orders
    ld b, 1
_which:
    ld a, (hl)
    and b
    jr nz, _changed
    sla b
    inc c
    inc de
    inc de
    inc de
    jr _which
_changed:
    xor (hl)
    ld (hl), a
    call draw_order
_orders_done:
    ld hl, clock_changed
    ld a, (hl)
    or a
    jr z, _clock_done
    ld (hl), 0
    ld a, (minutes)
    add a, '0'
    ld bc, CLOCK_ROW * 256 + CLOCK_COLUMN
    call print_char
    ld a, ':'
    call print_char
    ld a, (seconds)
    call print_bcd
    ret
_clock_done:
    ld hl, score_changed
    ld a, (hl)
    or a
    jr z, _score_done
    ld (hl), 0
    jp draw_score
_score_done:
    ld a, (tilt)
    ld hl, ship_shown
    cp (hl)
    ret z
    ld (hl), a

; The ship leans in the direction A.
draw_ship:
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a
    ld c, a
    ld b, 0
    ld hl, ships
    add hl, bc
    add hl, bc
    add hl, bc
    ex de, hl
    ld hl, SHADOW + 34 * 32
    ld b, 12
_row:
    push bc
    ld b, 3
_byte:
    ld a, (de)
    inc de
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc l
    djnz _byte
    ld bc, 29
    add hl, bc
    pop bc
    djnz _row
    ld bc, 34 * 256
    ld de, $0C03
    jp mark_area

; Two digits
print_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call _one
    pop af
_one:
    and $0F
    add a, '0'
    jp print_char

; DE = text for the number HL.
number:
    ld de, digits
    ld bc, -1000
    call _digit
    ld bc, -100
    call _digit
    ld bc, -10
    call _digit
    ld a, l
    add a, '0'
    ld (de), a
    inc de
    xor a
    ld (de), a
    ; Without zeros at the front
    ld de, digits
_zero:
    ld a, (de)
    cp '0'
    ret nz
    inc de
    ld a, (de)
    or a
    jr nz, _zero
    dec de
    ret
_digit:
    ld a, '0' - 1
_subtract:
    inc a
    add hl, bc
    jr c, _subtract
    sbc hl, bc
    ld (de), a
    inc de
    ret

; The score, the goal for the next star, and the stars.
draw_score:
    call count_stars
    ld (stars), a
    ld bc, SCORE_ROW * 256 + SCORE_COLUMN
    ld de, $080B
    push bc
    call clear_area
    ld hl, (score)
    call number
    pop bc
    call print
    ld a, (stars)
    cp 3
    jr z, _all
    ld a, '/'
    call print_char
    push bc
    ld a, (stars)
    ld hl, goals
    call word_at
    call number
    pop bc
    call print
_all:
    ld bc, STARS_ROW * 256 + SCORE_COLUMN
    ld a, (stars)

; A of 3 stars, at row B, byte column C.  They have 11 rows, and are in the middle of 5 bytes.
draw_stars:
    ld hl, gfx_stars
    ld de, 11 * 5
    inc a
    jr _which
_next:
    add hl, de
_which:
    dec a
    jr nz, _next
    ld de, $0B05

; Draw the bytes at HL as D rows of E bytes, at row B, byte column C.
draw_bitmap:
    push hl
    call mark_area
    call shadow_address
    pop bc
_row:
    push de
    push hl
_byte:
    ld a, (bc)
    inc bc
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc l
    dec e
    jr nz, _byte
    pop hl
    ld de, 32
    add hl, de
    pop de
    dec d
    jr nz, _row
    ret

; Draw the 8 bytes at HL at row B, byte column C.  Keeps BC and DE.
print_glyph:
    push bc
    push de
    push hl
    ld de, $0801
    call mark_area
    call shadow_address
    pop de
    ld b, 8
_row:
    ld a, (de)
    inc de
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    pop de
    pop bc
    ret

; A = stars for the score.
count_stars:
    ld hl, goals
    ld b, 3
_goal:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ld hl, (score)
    or a
    sbc hl, de
    pop hl
    jr c, _missed
    djnz _goal
_missed:
    ld a, 3
    sub b
    ret

; Draw the order DE with the number C.
draw_order:
    ld a, c
    add a, a
    add a, a
    ld c, a
    ld b, ORDER_ROW
    push de
    push bc
    ld a, (de)
    or a
    jr nz, _paper
    ld de, $1E04
    call clear_area
    pop bc
    pop de
    ret
_paper:
    ; White paper, 24 x 28 pixels
    ld de, $1C04
    call mark_area
    call shadow_address
    set 5, h
    push hl
    ld b, 28
    ld de, 29
_row:
    ld (hl), $F0
    inc l
    ld (hl), $FF
    inc l
    ld (hl), $FF
    inc l
    ld (hl), $0F
    add hl, de
    djnz _row
    pop hl
    pop bc
    pop de
    push bc
    push hl
    ld a, (de)
    push de
    dec a
    ld bc, 2 * 32 + 1
    add hl, bc
    push hl
    ld hl, gfx_items
    call sprite_address
    pop hl
    call draw_pair
    pop de
    pop hl
    ; The time that is left: a black bar of up to 16 pixels, from a table for the 24 steps.
    inc de
    ld a, (de)
    ld bc, 20 * 32 + 1
    add hl, bc
    ex de, hl
    add a, a
    ld hl, bar_rows
    call add_hl_a
    ld c, (hl)
    inc hl
    ld b, (hl)
    ex de, hl
    ld a, 4
    ld de, 31
_bar_row:
    ld (hl), c
    inc l
    ld (hl), b
    add hl, de
    dec a
    jr nz, _bar_row
    ld (hl), a                      ; A line below it, for the whole time.
    inc l
    ld (hl), a
    pop bc
    ld de, $1C04
    jp restore_area

; Move the tape by one pixel: the upper half in the frame when the game has done it, and the lower
; half in the next one.
draw_tape:
    ld a, (tape_wait)
    cp TAPE_FRAMES - 1
    ret c
    ld hl, TAPE_ROW * 32
    ld b, 0
    jr nz, _half
    ld hl, TAPE_ROW * 32 + 128
    ld b, 4
_half:
    push hl
    push bc
    ; The unit that comes in, and its column of pixels.  After the last one, the tape has gone
    ; on already.
    ld a, (tape_pixel)
    ld b, TAPE_UNITS
    or a
    jr nz, _coming
    dec b
_coming:
    dec a
    and 7
    ld c, a
    ld a, b
    call tape_unit
    add a, a
    add a, a
    add a, a
    ld hl, gfx_wave_level
    call add_hl_a
    ld a, c
    add a, bits
    ld e, a
    ld d, 0
    ld a, (de)
    pop de                          ; D = 0 or 4, the first row of this half.
    ld e, d
    ld d, 0
    add hl, de
    ld c, a                         ; Bit of the column
    ex de, hl
    pop hl
    push hl
    ld a, l
    or 31
    ld l, a
    ld a, h
    add a, BACK / 256
    ld h, a
    ld b, 4
_row:
    ld a, (de)
    inc de
    and c
    jr z, _clear                    ; Carry is clear.
    scf
_clear:
    rept 27
    rr (hl)
    dec l
    endm
    rr (hl)
    ld a, l
    add a, 32 + 27
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    pop hl
    ld a, l
    or TAPE_COLUMN
    ld l, a
    ld e, a
    ld a, h
    add a, SHADOW / 256
    ld d, a
    add a, (BACK - SHADOW) / 256
    ld h, a
    push de
    ld a, 4
_copy:
    rept 28
    ldi
    endm
    ld bc, 4
    add hl, bc
    ex de, hl
    add hl, bc
    ex de, hl
    dec a
    jr nz, _copy
    ; Rows 36 or 40
    pop hl
    ld a, h
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, l
    rlca
    rlca
    rlca
    and 7
    or b
    ld b, a
    ld c, TAPE_COLUMN
    ld de, $0400 + TAPE_UNITS
    jp mark_area

; Everything above and below the kitchen, when it starts.
draw_frame:
    ld a, $1F
    ld (tickets_changed), a
    ; Lines around the tape
    ld bc, 34 * 256 + TAPE_COLUMN
    ld de, $0100 + TAPE_UNITS
    ld a, $FF
    call fill_area
    ld bc, 45 * 256 + TAPE_COLUMN
    ld de, $0100 + TAPE_UNITS
    ld a, $FF
    call fill_area
    ; The left end is what happens now.
    ld bc, 34 * 256 + TAPE_COLUMN - 1
    ld de, $0C01
    ld a, $C0
    call fill_area
    ld c, 0
_unit:
    ld a, c
    call tape_unit
    add a, a
    add a, a
    add a, a
    ld hl, gfx_wave_level
    call add_hl_a
    push bc
    ld a, c
    add a, TAPE_COLUMN
    ld c, a
    ld b, TAPE_ROW
    call print_glyph
    pop bc
    inc c
    ld a, c
    cp TAPE_UNITS
    jr nz, _unit
    xor a
    ld (ship_shown), a
    call draw_ship
    ; The hull at the bottom
    ld bc, 241 * 256
    ld de, $0120
    ld a, $FF
    call fill_area
    ; The water outside
    ld a, WATER_LEVEL
    ld (water_left), a
    ld (water_right), a
    ld b, KITCHEN_Y
_row:
    ld c, 0
    ld a, WATER_LEVEL
    call water_row
    ld c, 31
    ld a, WATER_LEVEL
    call water_row
    inc b
    ld a, b
    cp KITCHEN_Y + KITCHEN_H * 16
    jr nz, _row
    ret

; --- Outside ------------------------------------------------------------------

WATER_LEVEL:        equ 144         ; Row

; The sea rises where the ship goes down.
draw_water:
    ld a, (tilt)
    ld hl, water_levels
    add a, a
    call add_hl_a
    ld b, (hl)
    inc hl
    push hl
    ld hl, water_left
    ld c, 0
    call _side
    pop hl
    ld b, (hl)
    ld hl, water_right
    ld c, 31
_side:
    call _step
_step:
    ld a, (hl)
    cp b
    ret z
    push bc
    jr c, _down
    dec (hl)
    ld b, (hl)
    jr _draw
_down:
    ld b, (hl)
    inc (hl)
_draw:
    ld a, (hl)
    push hl
    call water_row
    pop hl
    pop bc
    ret

; Rows for the left and the right side, for every direction.
water_levels:
    db WATER_LEVEL, WATER_LEVEL
    db WATER_LEVEL - 60, WATER_LEVEL + 60
    db WATER_LEVEL + 60, WATER_LEVEL - 60
    db WATER_LEVEL - 60, WATER_LEVEL - 60
    db WATER_LEVEL + 60, WATER_LEVEL + 60

; Draw row B at the byte column C, with water from row A on.  Keeps BC.
water_row:
    ld d, a
    ld a, b
    cp d
    ld e, 0
    jr c, _air
    and 7
    ld hl, water_bytes
    call add_hl_a
    ld e, (hl)
_air:
    ; The side of the ship
    ld a, c
    or a
    ld a, $C0
    jr z, _left
    ld a, $03
_left:
    or e
    ld d, a
    call shadow_address
    ld (hl), d
    set 5, h
    ld (hl), d
    ld de, $0101
    jp mark_area

water_bytes:
    db $33, $00, $CC, $00, $33, $00, $CC, $00

; Drops run down the floor.
draw_specks:
    ld hl, specks
    ld a, (tilt)
    dec a
    ld e, a
    ld d, 0
    ld b, SPECK_COUNT
_speck:
    push bc
    push hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    ; 2 pixels further
    ld hl, speck_steps
    add hl, de
    add hl, de
    ld a, c
    add a, (hl)
    ld c, a
    inc hl
    ld a, b
    add a, (hl)
    ld b, a
    sub KITCHEN_Y
    cp KITCHEN_H * 16
    jr nc, _again
    ld a, c
    sub KITCHEN_X
    cp KITCHEN_W * 16
    jr nc, _again
    call is_floor
    jr nz, _hidden
    push de
    call plot
    pop de
    jr _hidden
_again:
    call random
    ld b, a
    call random
    ld c, a
    and $7F
    add a, KITCHEN_Y + 30
    ld b, a
_hidden:
    pop hl
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
    pop bc
    djnz _speck
    ret

speck_steps:
    db -3, 0, 3, 0, 0, -3, 0, 3

; --- Things that move ----------------------------------------------------------

; A plate breaks in the cell L.
break_plate:
    ld a, l
    ld (broken_cell), a
    ld a, 25
    ld (broken_time), a
    ret

draw_broken:
    ld hl, broken_time
    call count_down
    ret z
    ld a, (broken_cell)
    ld l, a
    ld a, SIGN_BROKEN

; Draw the sign A over the cell L.
sign_at_cell:
    push af
    ld a, l
    and $0F
    rlca
    rlca
    rlca
    rlca
    add a, KITCHEN_X
    ld c, a
    ld a, l
    and $F0
    add a, KITCHEN_Y
    ld b, a
    pop af
; ... or at row B, column C.
sign_at:
    ld hl, gfx_signs
    call sprite_address
    jp draw_sprite

; The corners around the cell in front of the cook IX, if somebody controls him.
draw_front:
    call is_controlled
    ret nz
    ld a, (ix + C_AIM)
    cp AIM_FRAMES
    jr nc, _aims
    ld l, (ix + C_FRONT)
    ld h, KIND / 256
    ld a, (hl)
    cp K_WALL
    ret z
    ld a, SIGN_TARGET
    jr sign_at_cell
_aims:
    ld a, (ix + C_TARGET)
    cp NONE
    ret z
    ld l, a
    ld a, SIGN_AIM
    jr sign_at_cell

; Z is set if somebody controls the cook IX now.
is_controlled:
    ld a, (players)
    sub 2
    ret z
    ld a, (active)
    cp (ix + C_NUMBER)
    ret

draw_movers:
    ld ix, movers
    ld b, MOVER_COUNT
_mover:
    push bc
    ld a, (ix + M_KIND)
    or a
    jr z, _next
    ld b, (ix + M_Y)
    ld c, (ix + M_X)
    dec a
    jr z, _draw
    ; In the air, it goes up and down again.
    ld a, (ix + M_AGE)
    cp (ix + M_LEFT)
    jr c, _rises
    ld a, (ix + M_LEFT)
_rises:
    cp 8
    jr c, _height
    ld a, 8
_height:
    neg
    add a, b
    ld b, a
_draw:
    ld a, (ix + M_ITEM)
    call item_at
_next:
    ld de, M_SIZE
    add ix, de
    pop bc
    djnz _mover
    ret

; Draw the item A at row B, column C.
item_at:
    dec a
    ld hl, gfx_items
    call sprite_address
    jp draw_sprite

draw_cook:
    ld a, (ix + C_HELD)
    or a
    jr z, _cook
    ld a, (ix + C_DIR)
    cp DIR_UP
    call z, draw_held               ; Behind him
_cook:
    ; 4 pictures for each direction: he stands, walks, and works.
    ld b, 0
    ld a, (ix + C_WORKS)
    or a
    jr z, _no_work
    ld a, (blink)
    and 8
    jr z, _picture
    ld b, 3
    jr _picture
_no_work:
    ld a, (ix + C_MOVES)
    or a
    jr z, _picture
    ld a, (ix + C_STEP)
    rrca
    rrca
    rrca
    and 3
    srl a
    jr nc, _picture                 ; Between two steps
    inc a
    ld b, a
_picture:
    ld a, (ix + C_NUMBER)
    add a, a
    add a, a
    add a, (ix + C_DIR)
    add a, a
    add a, a
    add a, b
    ld hl, gfx_cooks
    call sprite_address
    ld a, (ix + C_Y + 1)
    sub 9
    ld b, a
    ld a, (ix + C_X + 1)
    sub 8
    ld c, a
    call draw_sprite
    ld a, (ix + C_HELD)
    or a
    ret z
    ld a, (ix + C_DIR)
    cp DIR_UP
    ret z
draw_held:
    ld a, (ix + C_DIR)
    add a, a
    ld hl, held_places
    call add_hl_a
    ld a, (ix + C_X + 1)
    add a, (hl)
    ld c, a
    inc hl
    ld a, (ix + C_Y + 1)
    add a, (hl)
    ld b, a
    ld a, (ix + C_HELD)
    jp item_at

; Column and row of what he holds, for every direction.
held_places:
    db -17, -5, 1, -5, -8, -17, -8, 0

; What is above a cook
draw_signs:
    ld a, (ix + C_X + 1)
    sub 8
    ld c, a
    ld a, (ix + C_Y + 1)
    sub 25
    ld b, a
    ld a, (ix + C_SHOUT)
    or a
    ld a, SIGN_SHOUT
    jp nz, sign_at
    ; At the tuna, he waits for the other one.
    ld a, (ix + C_WORKS)
    or a
    jr z, _free
    ld l, (ix + C_FRONT)
    ld h, KIND / 256
    ld a, (hl)
    cp K_TABLE
    jr nz, _free
    ld a, (table_hands)
    cp 2
    ld a, SIGN_TWO
    jp nz, sign_at
_free:
    ; With one player, an arrow shows who it is.
    ld a, (players)
    dec a
    ret nz
    ld a, (active)
    cp (ix + C_NUMBER)
    ret nz
    ld a, (blink)
    rrca
    rrca
    rrca
    rrca
    and 1
    add a, b
    ld b, a
    ld a, SIGN_ARROW
    jp sign_at
