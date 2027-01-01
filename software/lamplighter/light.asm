; --- Light -------------------------------------------------------------------
;
; A light shines on the floor up to its radius, and everything that is opaque throws a shadow
; that is exact to the pixel.
;
; The picture exists twice: in the dark, and as if there was light everywhere (LIT).  To draw a
; light is to copy the part that it reaches from LIT.  draw_light does this in two halves, above
; and below the light, and goes through the rows of cells from the light to the outside.  What
; is lit in one pixel row is a list of spans.  The ends of a span are rays from the light, so they
; move by the same distance, their slope, from each row to the next.  In each new row of
; cells, the spans are cut where there are walls.  The new ends are rays through the corners of
; these walls.  Beside a wall, a ray stops at the wall, and behind the wall it goes on through its
; last corner.
;
; Horizontal positions are words in 1/256 pixels, relative to the light, plus 128.5.  So the high
; byte is the nearest pixel edge, and can be compared without a sign.  RADIUS_MAX is small
; enough that one step from inside the circle never leaves this range.

RADIUS_MAX:         equ 60
LEFTMOST:           equ 128 - RADIUS_MAX
RIGHTMOST:          equ 128 + RADIUS_MAX
SLOPE_MAX:          equ 63

; A span: left end, its slope, right end, its slope.
SPAN_SIZE:          equ 8

; Draw the light at light_x, light_y with the shape at HL into the picture light_target, which is
; SHADOW / 256 or STATIC / 256.  The shape:
;   radius (byte), address of the widths (word)
;   half above: 1 byte, 0 = nothing, then the slopes of the left and the right end (words)
;   half below: the same
; The cells on both sides of the light must not be opaque.
draw_light:
    ld a, (hl)
    inc hl
    ld (light_radius), a
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (light_widths), de
    ld a, (light_x)
    add a, 128
    ld (light_offset), a
    ld (fill_offset1 + 1), a
    ld (fill_offset2 + 1), a
    ld a, (hl)
    inc hl
    or a
    jr z, _no_upper
    push hl
    call _slopes
    ; The first row is the one above the light.
    ld a, (light_y)
    dec a
    ld c, a
    and 7
    inc a
    ld hl, -32
    ld de, -32
    call light_half
    pop hl
_no_upper:
    ld de, 4
    add hl, de
    ld a, (hl)
    inc hl
    or a
    ret z
    call _slopes
    ld a, (light_y)
    ld c, a
    and 7
    neg
    add a, 8
    ld hl, 32
    ld de, 32
    jr light_half
_slopes:
    ld de, first_slopes
    ldi
    ldi
    ldi
    ldi
    ret

; Draw one half.  C = first pixel row, A = pixel rows up to the end of its cells, HL = step to the
; next pixel row and DE = to the next row of cells, in bytes.
light_half:
    ld (light_rows), a
    ld (fill_step + 1), hl
    ld (light_map_step), de
    ld a, h
    ld (light_up), a
    ; Address of the pixel row.
    ld a, c
    rrca
    rrca
    rrca
    ld b, a
    and $E0
    ld l, a
    push hl
    ld a, b
    and $1F
    ld d, a
    add a, a
    ld hl, (light_extents)
    add a, l
    ld l, a
    ld (light_extent), hl
    pop hl
    ld a, (light_target)
    add a, d
    ld b, d
    ld h, a
    ld (light_row), hl
    ; Address of the row in the map.
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    add a, MAP / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld (light_map), hl
    xor a
    ld (light_near), a
    ld (spans_in), a
    ld hl, SPANS
    ld (spans_end), hl
    call light_distances
    ; The first span: from wall to wall.
    ld a, (light_x)
    dec a
    call pixel_column
    call open_left
    ld (limit_left + 1), a
    ld a, (light_x)
    call pixel_column
    call open_right
    ld (limit_right + 1), a
    ld de, $8080
    ld hl, (first_slopes)
    ld (slope_left), hl
    ld a, h
    cp 256 - SLOPE_MAX                 ; A horizontal ray would only get there after two rows.
    jr nz, _left
    ld a, (limit_left + 1)
    ld d, a
_left:
    ld (span_left), de
    ld d, $80
    ld hl, (first_slopes + 2)
    ld (slope_right), hl
    ld a, h
    cp SLOPE_MAX
    jr nz, _right
    ld a, (limit_right + 1)
    ld d, a
_right:
    ld (span_right), de
    call draw_span

_next_cells:
    ; Nothing goes on?
    ld hl, (spans_end)
    ld a, l
    and $3F
    ret z
    ld (spans_stop), a
    ; The new list is in the other half of SPANS.
    ld a, (spans_in)
    ld (spans_read), a
    xor $40
    ld (spans_in), a
    ld l, a
    ld h, SPANS / 256
    ld (spans_end), hl
    ; Next row of cells.
    ld a, (light_far)
    ld (light_near), a
    ld b, a
    ld a, (light_radius)
    sub b
    ret z
    ret c
    cp 8
    jr c, _last
    ld a, 8
_last:
    ld (light_rows), a
    ld hl, (light_row_next)
    ld (light_row), hl
    ld hl, (light_map)
    ld de, (light_map_step)
    add hl, de
    ld (light_map), hl
    ld hl, light_extent
    ld a, (light_up)                ; 0 or -1
    add a, a
    inc a                           ; 1 or -1
    add a, a
    add a, (hl)
    ld (hl), a
    ld hl, (recip_far)
    ld (recip_near), hl
    call light_distances
    ld b, 0
_span:
    push bc
    ld a, (spans_read)
    add a, b
    ld l, a
    ld h, SPANS / 256
    call cut_span
    pop bc
    ld a, b
    add a, SPAN_SIZE
    ld b, a
    ld a, (spans_stop)
    cp b
    jr nz, _span
    jr _next_cells

; Distance of the far side of this row of cells, and 65536 divided by it.
light_distances:
    ld a, (light_near)
    ld hl, light_rows
    add a, (hl)
    ld (light_far), a
    add a, a
    ld hl, reciprocals
    add a, l
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld (recip_far), de
    ret

; A = column of cells of pixel A, and HL = its address in the map.
pixel_column:
    rrca
    rrca
    rrca
    and $1F
    ld hl, (light_map)
    add a, l
    ld l, a
    ret

; A = relative position where the open cells around HL end on the left.
open_left:
    ld b, 9
_cell:
    dec l
    bit CELL_OPAQUE, (hl)
    jr nz, _wall
    djnz _cell
_wall:
    inc l
    ld a, l
    add a, a
    add a, a
    add a, a
    ld hl, light_offset
    sub (hl)
    ; Not farther than the light shines.
    cp LEFTMOST
    jr c, _far
    cp 129
    ret c
_far:
    ld a, LEFTMOST
    ret

; A = relative position where they end on the right.
open_right:
    ld b, 9
_cell:
    inc l
    bit CELL_OPAQUE, (hl)
    jr nz, _wall
    djnz _cell
_wall:
    ld a, l
    add a, a
    add a, a
    add a, a
    ld hl, light_offset
    sub (hl)
    cp RIGHTMOST
    jr nc, _far
    cp 128
    ret nc
_far:
    ld a, RIGHTMOST
    ret

; HL = slope of the ray through the relative position A in the distance with the reciprocal DE.
slope:
    sub 128
    jr nc, _positive
    neg
    call _positive
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret
_positive:
    add a, a
    add a, a
    ld hl, 0
    rept 6
    add hl, hl
    adc a, a
    jr nc, $ + 5
    add hl, de
    adc a, 0
    endm
    ld l, h
    ld h, a
    ret

; Cut the span at HL where there are walls, and draw the parts.
cut_span:
    ld de, span_in
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ld a, (light_offset)
    ld b, a
    ld a, (span_in + 5)
    add a, b
    dec a
    rrca
    rrca
    rrca
    and $1F
    ld c, a                         ; Last column.
    ld a, (span_in + 1)
    add a, b
    rrca
    rrca
    rrca
    and $1F
    cp c                            ; At least one.
    jr c, _wide
    ld c, a
_wide:
    ld hl, (light_map)
    ld b, l
    add a, l
    ld l, a                         ; HL = first cell
    ld a, c
    add a, b
    ld c, a                         ; C = low byte of the address of the last one
    bit CELL_OPAQUE, (hl)
    jr nz, _blocked
    ; The left end goes on.
    push hl
    push bc
    ld de, (span_in)
    ld (span_left), de
    ld de, (span_in + 2)
    ld (slope_left), de
    ld a, LEFTMOST
    bit 7, d
    call nz, open_left
    ld (limit_left + 1), a
    pop bc
    pop hl
    jr _find_end
_blocked:
    ; Find the end of the wall.
    ld a, l
    cp c
    ret z
    inc l
    bit CELL_OPAQUE, (hl)
    jr nz, _blocked
    push hl
    push bc
    call _corner
    ld (span_left + 1), a
    push af
    ld de, (recip_near)
    call slope
    ld (slope_left), hl
    pop af
    bit 7, h                        ; Only a ray that goes towards the wall can meet it.
    jr nz, _limit_left
    ld a, LEFTMOST
_limit_left:
    ld (limit_left + 1), a
    ld a, $80
    ld (span_left), a
    pop bc
    pop hl
_find_end:
    ld a, l
    cp c
    jr z, _last
    inc l
    bit CELL_OPAQUE, (hl)
    jr z, _find_end
    ; A wall begins here.
    push hl
    push bc
    call _corner
    ld (span_right + 1), a
    push af
    ld de, (recip_near)
    call slope
    ld (slope_right), hl
    pop af
    bit 7, h
    jr z, _limit_right
    ld a, RIGHTMOST
_limit_right:
    ld (limit_right + 1), a
    ld a, $80
    ld (span_right), a
    call draw_span
    pop bc
    pop hl
    jr _blocked
_last:
    ; The right end goes on.
    ld de, (span_in + 4)
    ld (span_right), de
    ld de, (span_in + 6)
    ld (slope_right), de
    ld a, RIGHTMOST
    bit 7, d
    call z, open_right
    ld (limit_right + 1), a
    jr draw_span
; A = relative position of the left side of cell HL.
_corner:
    ld a, l
    add a, a
    add a, a
    add a, a
    ld hl, light_offset
    sub (hl)
    ret

; Draw a span in this row of cells, and add it to the list if it goes on behind it.
draw_span:
    ld a, (span_left + 1)
    ld (near_left), a
    ld a, (span_right + 1)
    ld (near_right), a
    ; Start half a row before the first one.
    ld hl, (slope_right)
    ld b, h
    ld c, l
    sra h
    rr l
    ex de, hl
    ld hl, (span_right)
    or a
    sbc hl, de
    push hl
    pop ix                          ; IX = right end, BC' = its slope
    ld hl, (slope_left)
    ld d, h
    ld e, l
    sra h
    rr l
    push hl
    ld hl, (span_left)
    push bc
    ld b, h
    ld c, l
    pop hl
    ex (sp), hl                     ; HL = half the slope, and the slope on the right is on the stack
    ld a, c
    sub l
    ld l, a
    ld a, b
    sbc a, h
    ld h, a                         ; HL' = left end, DE' = its slope
    pop bc
    exx
    ld hl, (light_near)
    ld h, 0
    ld de, (light_widths)
    add hl, de
    ex de, hl                       ; DE = widths
    ld a, (light_rows)
    ld iyl, a
    ld hl, (light_row)
    jp fill_rows

fill_done:
    ld (light_row_next), hl
    ; The ends at the far side.  If a ray has met a wall, it goes on through the last corner.
    exx
    push bc
    ld a, d
    sra a
    ld b, a
    ld a, e
    rra
    ld c, a
    add hl, bc
    bit 7, d
    jr nz, _to_the_left
    ld a, h
    cp 64
    jr nc, _inside_left
    ld h, 255                       ; Outside, see fill_stop_left.
_inside_left:
    ld (span_left), hl
    jr _left_ok
_to_the_left:
    ld (span_left), hl
    ld a, (limit_left + 1)
    cp h
    jr c, _left_ok
    ld h, a
    ld l, $80
    ld (span_left), hl
    ld de, (recip_far)
    call slope
    ld (slope_left), hl
_left_ok:
    pop bc
    ld d, b
    ld e, c
    sra d
    rr e
    add ix, de
    bit 7, b
    jr z, _to_the_right
    ld a, ixh
    cp 192
    jr c, _right_ok
    ld ixh, 1
    jr _right_ok
_to_the_right:
    ld a, (limit_right + 1)
    ld h, a
    ld a, ixh
    cp h
    jr c, _right_ok
    ld a, h
    ld ixh, a
    ld ixl, $80
    ld de, (recip_far)
    call slope
    ld b, h
    ld c, l
_right_ok:
    ld (slope_right), bc
    ld (span_right), ix

    call mark_span

    ; Forget it if the ends have passed each other at a wall, or if it has left the circle.
    ld a, (span_left + 1)
    ld hl, span_right + 1
    cp (hl)
    jr z, _not_empty
    ret nc
_not_empty:
    ld a, (light_far)
    ld b, a
    ld a, (light_radius)
    dec a
    cp b
    ret c
    ld l, b
    ld h, 0
    ld de, (light_widths)
    add hl, de
    ld a, (hl)
    ld hl, span_right + 1
    cp (hl)
    ret nc                          ; Right end <= 128 - width
    neg
    ld hl, span_left + 1
    cp (hl)
    ret z
    ret c
    ld de, (spans_end)
    ld a, e
    and $3F
    cp 7 * SPAN_SIZE                ; Full.  This does not happen in the levels.
    ret nc
    dec hl
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ldi
    ld (spans_end), de
    ret

; Mark the cells of the span as changed.
mark_span:
    ld a, (light_target)
    cp SHADOW / 256
    ret nz
    ; Widest row: the first one.
    ld hl, (light_near)
    ld h, 0
    ld de, (light_widths)
    add hl, de
    ld c, (hl)                      ; C = 128 - width
    ld a, c
    neg
    ld b, a                         ; B = 128 + width
    ; Left.
    ld a, (near_left)
    ld d, a
    ld a, (span_left + 1)
    cp d
    jr nc, _left
    ld d, a                         ; D = the one on the left
_left:
    ld a, d
    cp c
    jr nc, _left2
    ld d, c
_left2:
    ld a, (near_right)
    ld h, a
    ld a, (span_right + 1)
    cp h
    jr c, _right
    ld h, a                         ; H = the one on the right
_right:
    ld a, h
    cp b
    jr c, _right2
    ld h, b
_right2:
    ld a, d
    cp h
    ret nc                          ; Nothing
    ld a, (light_offset)
    ld c, a
    ld a, h
    add a, c
    dec a
    rrca
    rrca
    rrca
    and $1F
    cp CELL_COLUMNS - 1
    jr nz, _inside
    dec a                           ; The outer wall never changes, and the copy loops cannot end there.
_inside:
    ld b, a
    ld a, d
    add a, c
    rrca
    rrca
    rrca
    and $1F
    ld hl, (light_extent)
    cp (hl)
    jr nc, _left3
    ld (hl), a
_left3:
    inc l
    ld a, (hl)
    cp b
    ret nc
    ld (hl), b
    ret
