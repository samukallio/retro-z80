; --- Setup -------------------------------------------------------------------
;
; Builds a table from its points in data.asm, see tools/table.py and tools/table2.py: the picture, and
; the elements for physics.asm.

; Make table A the current one, and draw it with the flippers and without any lights.  This takes
; nearly a second.
load_table:
    ld (table_number), a
    ld hl, tables
    ld de, RECORDS
    or a
    jr z, _first
    ld hl, tables + TABLE_INFO_SIZE
    ld de, RECORDS + RECORD_BYTES + 1
_first:
    ld (records_start), de
    ld de, table_info
    ld bc, TABLE_INFO_SIZE
    ldir
_shown:
    ld a, (frame_ready)             ; LIST must be free.
    or a
    jr nz, _shown
    ld hl, light_want
    ld de, light_want + 1
    ld bc, 2 * LIGHT_COUNT - 1
    ld (hl), a
    ldir
    ld (flip_pos), a
    ld (flip_pos + 1), a
    ld (flip_shown), a
    ld (flip_shown + 1), a
    ld (plunger), a
    ld (satellite_shown), a
    call clear_balls
    call build_table
    ; The status line is empty, except for the line below it.
    ld hl, STATUS
    ld de, STATUS + 1
    ld bc, 9 * 32
    ld (hl), 0
    ldir
    ld (hl), $FF
    ld c, 31
    ldir
    ; The flippers are not in the picture yet.
    ld b, 0
    call toggle_flipper
    ld b, 1
    call toggle_flipper
    ld hl, DIRTY
_dirty:
    ld (hl), $FF
    inc l
    jr nz, _dirty
    ld a, 1
    ld (status_dirty), a
    ld a, $FF
    ld (plunger_shown), a
    jp reset_well

build_table:
    ld hl, TABLE
    ld de, TABLE + 1
    ld bc, $3FFF
    ld (hl), 0
    ldir
    call make_widths
    call make_balls
    ; Stars
    ld c, 45
_star:
    call random
    ld b, a
    call random
    ld e, a
    call random
    and 1
    ld d, a
    ld a, b
    cp 118
    call c, plot
    dec c
    jr nz, _star
    ; What is the same on both sides is only drawn on the left.
    ld hl, ELEMENTS
    ld (heap), hl
    xor a
    ld (element_count), a
    ld hl, (info_symmetrical)
    call build_shapes
    xor a                           ; Diagonal lines
    ld (fill_mask), a
    ld a, (info_fill_count)
    ld b, a
    ld hl, (info_fills)
    call fill_all
    call mirror_table
    ld hl, (info_dots)
    ld a, (info_dot_count)
    ld b, a
_dot:
    push bc
    ld b, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    call plot
    pop hl
    pop bc
    djnz _dot
    ld hl, (info_others)
    call build_shapes
    ld a, 3                         ; Dots
    ld (fill_mask), a
    ld hl, fills_others
    ld b, 3
    call fill_all
    ld hl, (info_rings)
_ring:
    ld a, (hl)
    or a
    jr z, _logo
    push hl
    call draw_ring
    pop hl
    push hl
    bit 6, (hl)
    jr z, _solid
    ld a, (hl)
    dec a
    call draw_ring
_solid:
    pop hl
    inc hl
    inc hl
    inc hl
    jr _ring
_logo:
    ld de, (info_logo)
    ld hl, TABLE + 256 * 32 + 8
_letter:
    ld a, (de)
    inc de
    or a
    jr z, _digits
    push de
    push hl
    call big_char
    pop hl
    inc hl
    inc hl
    pop de
    jr _letter
_digits:
    ld hl, factor_digits
    ld b, 4
_digit:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push bc
    ld a, "6"
    sub b
    call draw_char
    pop bc
    djnz _digit

; The table is divided into 16 bands with 32 rows, and these into two halves.  Make a list of the
; elements in each of them.
make_bands:
    ld hl, BANDS
    ld bc, 0                        ; Start of the area: B = column, C = row / 2.
_band:
    ld de, (heap)
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    push hl
    ld hl, ELEMENTS
    ld a, (element_count)
_element:
    push af
    push hl
    ld ixl, 128
    ld a, b
    call _overlaps
    jr nc, _skip
    inc hl
    ld ixl, 16
    ld a, c
    call _overlaps
    jr nc, _skip
    pop hl
    push hl
    ex de, hl
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ex de, hl
_skip:
    pop hl
    push de
    ld de, ELEMENT_SIZE
    add hl, de
    pop de
    pop af
    dec a
    jr nz, _element
    ex de, hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (heap), hl
    pop hl
    ld a, b
    add a, 128
    ld b, a
    jr nz, _band
    ld a, c
    add a, 16
    ld c, a
    jr nz, _band
    ret
; Carry if the area that starts at A, with the size IXL, overlaps with the start and size at HL.
; Goes to the size.
_overlaps:
    sub (hl)
    inc hl
    jr c, _starts_later
    cp (hl)
    ret
_starts_later:
    neg
    cp ixl
    ret

; Draw the disc A at the position after HL, see rings.  Bit 7 is the highest bit of the row.
draw_ring:
    ld c, a
    call read_position
    ld a, c
    and 15
    jp xor_shape

; Half widths of discs with a radius from 0 to 13, and of the other shapes.
make_widths:
    ld hl, WIDTHS
    ld c, 0
_radius:
    ld a, c
    neg
    ld (circle_row), a
_row:
    push hl
    ld a, c
    call square
    ld b, 0
    add hl, bc
    push hl
    ld a, (circle_row)
    bit 7, a
    jr z, _positive
    neg
_positive:
    call square
    pop de
    ex de, hl
    or a
    sbc hl, de
    call square_root
    pop hl
    ld (hl), a
    inc hl
    ld a, (circle_row)
    ld b, a
    inc a
    ld (circle_row), a
    ld a, b
    cp c
    jr nz, _row
    inc c
    ld a, c
    cp ARROW
    jr nz, _radius
    xor a
_arrow:
    ld (hl), a
    srl (hl)
    inc hl
    inc a
    cp 14
    jr nz, _arrow
_bar:
    ld (hl), 1
    inc hl
    dec a
    jr nz, _bar
    ret

; Shift the ball by 0 to 7 pixels, and combine for every byte the pixels that stay and those that
; are white.
make_balls:
    ld de, BALL_SHAPES
    ld c, 0
_position:
    ld ix, gfx_ball
    ld b, 12
_row:
    push bc
    ld l, (ix + 0)
    ld h, (ix + 1)
    call _shift
    push af
    push hl
    ld l, (ix + 2)
    ld h, (ix + 3)
    call _shift
    ld b, a
    exx
    pop hl
    pop af
    ld b, a
    ld a, l
    call _stay
    exx
    ld a, l
    call _put
    exx
    ld a, h
    call _stay
    exx
    ld a, h
    call _put
    exx
    ld a, b
    call _stay
    exx
    ld a, b
    call _put
    ld bc, 4
    add ix, bc
    pop bc
    djnz _row
    inc c
    bit 3, c
    jr z, _position
    ret
; A:HL = HL shifted by C
_shift:
    xor a
    ld b, c
    inc b
    jr _next
_bit:
    add hl, hl
    rla
_next:
    djnz _bit
    ret
_stay:
    cpl
    exx
    call _put
    exx
    ret
_put:
    ld (de), a
    inc de
    ret

; HL = address of the pixel in row DE, column B, and A = its bit.
pixel:
    ld a, b
    and 7
    ld hl, pixel_bits
    call add_hl_a
    ld a, (hl)
    push af
    call row_address
    ld a, b
    rrca
    rrca
    rrca
    and 31
    or l
    ld l, a
    pop af
    ret

pixel_bits:
    db $01, $02, $04, $08, $10, $20, $40, $80

plot:
    call pixel
    or (hl)
    ld (hl), a
    ret

; Copy the left half to the right.
mirror_table:
    ld de, TABLE
_row:
    push de
    ld hl, 29
    add hl, de
    ld bc, 15 * 256 + MIRRORED / 256
_column:
    ld a, (de)
    inc de
    push de
    ld d, c
    ld e, a
    ld a, (de)
    pop de
    or (hl)
    ld (hl), a
    dec hl
    djnz _column
    pop hl
    ld de, 32
    add hl, de
    ex de, hl
    ld a, d
    cp $7F                          ; Row 504
    jr nz, _row
    ret

; Fill B areas with a pattern: column, row, number of rows and direction at HL.  In every row, it
; goes up to the first white pixel.
fill_all:
    push bc
    ld b, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push de
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ex (sp), hl
    ex de, hl                       ; DE = row, HL = rows
    ld a, (fill_mask)
    ld ixl, a
_row:
    push hl
    push bc
    push de
    call pixel
    ld d, a
_pixel:
    ld a, (hl)
    and d
    jr nz, _end
    ld a, b
    add a, e
    and 3
    jr nz, _black
    ld a, b
    sub e
    and ixl
    jr nz, _black
    ld a, (hl)
    or d
    ld (hl), a
_black:
    ld a, b
    add a, c
    ld b, a
    jr z, _end                      ; Beyond column 255
    bit 7, c
    jr nz, _to_left
    rlc d
    jr nc, _pixel
    inc l
    jr _pixel
_to_left:
    rrc d
    jr nc, _pixel
    dec l
    jr _pixel
_end:
    pop de
    pop bc
    pop hl
    inc de
    dec hl
    ld a, h
    or l
    jr nz, _row
    pop hl
    pop bc
    djnz fill_all
    ret

; Draw character A with 16 x 16 pixels at HL.
big_char:
    ex de, hl
    call char_address
    ex de, hl
    ld c, 8
_row:
    call _line
    call _line
    inc de
    dec c
    jr nz, _row
    ret
_line:
    push bc
    ld a, (de)
    call _half
    inc hl
    call _half
    ld bc, 31
    add hl, bc
    pop bc
    ret
_half:
    ld b, 4
_bit:
    rrca
    rr c
    sra c
    djnz _bit
    ld (hl), c
    ret

; --- Shapes ------------------------------------------------------------------

; Make elements from the shapes at HL, and draw them.
build_shapes:
    ld a, (hl)
    ld (point_kind), a
    inc hl
    ld a, (hl)
    inc hl
    or a
    ret z
    ld (shape_flags), a
    and 31
    ld b, a
    ld e, (hl)
    inc hl
    ld d, 0
    ex de, hl
    add hl, hl
    ld (shape_base), hl
    ex de, hl
    ld a, (hl)
    inc hl
    ld (shape_event), a
    ld a, (hl)
    inc hl
    ld (shape_step), a
    ld a, (point_kind)
    rra
    jr c, _circle
    dec b
    call _read
_segment:
    push bc
    call _advance
    call _read
    push hl
    call make_elements
    pop hl
    pop bc
    djnz _segment
    jr build_shapes
_circle:
    push bc
    call _read
    call _advance
    push hl
    call make_elements
    pop hl
    pop bc
    djnz _circle
    jr build_shapes
; Read the next point.
_read:
    ld a, (hl)
    inc hl
    ld (next_x), a
    ld e, (hl)
    inc hl
    ld d, 0
    push hl
    ld hl, (shape_base)
    add hl, de
    ld (next_y), hl
    pop hl
    ret
; The next point becomes the first one.
_advance:
    push hl
    ld a, (next_x)
    ld (point_x), a
    ld hl, (next_y)
    ld (point_y), hl
    pop hl
    ret

; Make an element from the two points, and its mirror image.
make_elements:
    ld a, (shape_event)
    ld (point_event), a
    call make_element
    ld a, (shape_flags)
    rla
    ret nc
    ; The points change places, so that the ball is on the correct side.
    ld a, (shape_event)
    or a
    jr z, _no_event
    ld b, a
    ld a, (shape_step)
    add a, b
_no_event:
    ld (point_event), a
    ld hl, (point_y)
    ld de, (next_y)
    ld (point_y), de
    ld (next_y), hl
    ld a, (point_x)
    ld b, a
    ld a, 240
    sub b
    ld c, a
    ld a, (next_x)
    ld b, a
    ld a, 240
    sub b
    ld (point_x), a
    ld a, c
    ld (next_x), a
    ld hl, shape_flags
    ld a, (hl)
    push af
    and $1F
    ld (hl), a                      ; It is not drawn.
    call make_element
    pop af
    ld (shape_flags), a
    ; Back again, because the next segment starts there.
    ld a, (point_x)
    ld b, a
    ld a, 240
    sub b
    ld (next_x), a
    ld hl, (point_y)
    ld (next_y), hl
    ret

make_element:
    ld iy, (heap)
    ld a, (point_kind)
    ld c, 0                         ; Margin
    bit KIND_SENSOR, a
    jr nz, _box
    ld (iy + E_LENGTH), c
    rra
    jr nc, _segment
    ; Circle: only the bumpers are not just points.
    ld a, (point_kind)
    and $1C
    ld a, 5 * 4
    jr z, _radius
    ld a, 4 * (13 + 5)
_radius:
    ld (iy + E_NORMAL), a
    rrca
    rrca
    inc a
    ld c, a
    jr _box
_segment:
    ; Normal = (dy, -dx)
    ld hl, (next_y)
    ld de, (point_y)
    or a
    sbc hl, de
    ld (delta_x), hl
    ld a, l
    call c, _negate
    ld (normal_x), a
    ld a, (next_x)
    ld l, a
    ld a, (point_x)
    sub l
    ld h, 0
    jr nc, _to_left
    dec h
    ld l, a
    ld (delta_y), hl
    call _negate
    jr _known
_to_left:
    ld l, a
    ld (delta_y), hl
_known:
    ld (normal_y), a
    call set_normal                 ; Returns the length.
    ld (iy + E_LENGTH), a
    ld bc, (normal_x)
    ld (iy + E_NORMAL), c
    ld (iy + E_NORMAL + 1), b
    ld a, (shape_flags)
    ld b, a
    bit 6, b
    call nz, draw_line
    bit 5, b
    ret nz                          ; Only a picture.
    ld c, 6
_box:
    ld a, (point_event)
    ld (iy + E_EVENT), a
    ld a, (point_x)
    ld (iy + E_X), a
    ld hl, (point_y)
    ld (iy + E_Y), l
    ld a, h
    rrca
    ld hl, point_kind
    or (hl)
    ld (iy + E_KIND), a
    ; Columns
    ld a, (point_x)
    ld b, a
    ld a, (next_x)
    cp b
    jr nc, _order_x
    ld d, a
    ld a, b
    ld b, d
_order_x:
    add a, c                        ; B = left, A = right
    jr nc, _right
    ld a, 255
_right:
    ld d, a
    ld a, b
    sub c
    jr nc, _left
    xor a
_left:
    ld (iy + E_LEFT), a
    ld b, a
    ld a, d
    sub b
    inc a
    ld (iy + E_WIDTH), a
    ; Rows, in units of 2 pixels
    ld hl, (point_y)
    ld de, (next_y)
    or a
    sbc hl, de
    add hl, de
    jr c, _order_y
    ex de, hl
_order_y:
    ld b, 0                         ; HL = top, DE = bottom
    ex de, hl
    add hl, bc
    srl h
    rr l
    ex de, hl
    or a
    sbc hl, bc
    srl h
    rr l
    ld (iy + E_TOP), l
    ld a, e
    sub l
    inc a
    ld (iy + E_HEIGHT), a
    ld de, ELEMENT_SIZE
    add iy, de
    ld (heap), iy
    ld hl, element_count
    inc (hl)
    ret
_negate:
    neg
    ret

; Draw a line from the point along the normal, 2 pixels thick and next to it.  Keeps B.
draw_line:
    push bc
    ld a, (iy + E_LENGTH)
    add a, 2
    ld (line_count), a
    ld a, (normal_y)
    neg
    call _step
    ld (line_step_x), hl
    ld a, (normal_x)
    call _step
    ld (line_step_y), hl
    ld b, 1
    call _line
    ld b, 3
    call _line
    pop bc
    ret
; HL = A * 2 + A / 64, so that 127 becomes 255.
_step:
    ld l, a
    rla
    sbc a, a
    ld h, a
    ld a, l
    rlca
    rlca
    and 1
    add hl, hl
    or l
    ld l, a
    ret
_line:
    ; Start: B / 2 pixels behind it.
    ld a, (point_x)
    ld h, a
    ld a, (normal_x)
    call _offset
    ld (line_x), hl
    ld hl, (shape_base)
    ld de, (point_y)
    ex de, hl
    or a
    sbc hl, de
    ld h, l
    ld a, (normal_y)
    call _offset
    ld (line_y), hl
    ld a, (line_count)
    ld b, a
_pixel:
    push bc
    ld hl, (line_x)
    ld b, h
    ld de, (line_step_x)
    add hl, de
    ld (line_x), hl
    ld hl, (line_y)
    ld a, h
    ld de, (line_step_y)
    add hl, de
    ld (line_y), hl
    ld hl, (shape_base)
    call add_hl_a
    ex de, hl
    call plot
    pop bc
    djnz _pixel
    ret
; HL = H.0 - A * B / 256
_offset:
    ld l, 0
    ld e, a
    rla
    sbc a, a
    ld d, a
    push bc
_subtract:
    or a
    sbc hl, de
    djnz _subtract
    pop bc
    ret
