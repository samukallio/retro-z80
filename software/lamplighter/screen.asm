; --- Changing the picture ----------------------------------------------------
;
; A row of cells is one page in each of the pictures, and cell c of it starts at the low byte c.
;
; EXTENTS has the first and the last column that a light has touched in every row of cells, 255 and 0
; if there is nothing: LIGHT_EXTENT bytes for each light.  It exists for the last picture and for
; the new one, and L_PAGE is the page of the newer one.

; Draw the lights that have changed, and those that were under them.
draw_lights:
    ; Remove the changed ones.
    ld ix, lights
    ld b, LIGHTS
    ld c, 0                         ; Low byte of its extent
_erase:
    push bc
    bit 0, (ix + L_CHANGED)
    call nz, erase_light
    pop bc
    call _next
    djnz _erase
    ; Were there any others?
    ld ix, lights
    ld bc, LIGHTS * 256
_under:
    ld a, (ix + L_CHANGED)
    or a
    jr nz, _skip
    ld a, (ix + L_SHAPE + 1)
    or a
    push bc
    call nz, test_overlaps
    pop bc
_skip:
    call _next
    djnz _under
    ld ix, lights
    ld bc, LIGHTS * 256
_draw:
    ld a, (ix + L_CHANGED)
    or a
    jr z, _none
    rra
    jr nc, _same_extent
    ld a, (ix + L_PAGE)
    xor EXTENTS_SWITCH
    ld (ix + L_PAGE), a
_same_extent:
    ld h, (ix + L_PAGE)
    ld l, c
    ld (light_extents), hl
    ld a, (ix + L_X)
    ld (light_x), a
    ld a, (ix + L_Y)
    ld (light_y), a
    ld a, SHADOW / 256
    ld (light_target), a
    ld l, (ix + L_SHAPE)
    ld h, (ix + L_SHAPE + 1)
    ld a, h
    or a
    jr z, _none
    push bc
    push ix
    call draw_light
    pop ix
    pop bc
_none:
    call _next
    djnz _draw
    ret
_next:
    ld a, c
    add a, LIGHT_EXTENT
    ld c, a
    ld de, L_SIZE
    add ix, de
    ret

EXTENTS_SWITCH:     equ 1

; Remove light IX, whose extent has the low byte C, from SHADOW.
erase_light:
    ld h, (ix + L_PAGE)
    ld l, c
    ld bc, CELL_ROWS * 256 + SHADOW / 256
_row:
    ld a, (hl)
    inc l
    inc a
    jr z, _nothing
    push hl
    push bc
    ld e, a                         ; First column + 1
    ld a, (hl)
    sub e
    add a, 2
    dec e
    ld d, c
    call erase_run
    pop bc
    pop hl
_nothing:
    inc l
    inc c
    djnz _row
    ret

; If light IX, with the low byte C, touches one that has been removed, it has to be drawn again.
test_overlaps:
    ld iy, lights
    ld b, LIGHTS
    ld e, 0
_light:
    bit 0, (iy + L_CHANGED)
    jr z, _skip
    ld d, (iy + L_PAGE)
    ld h, (ix + L_PAGE)
    ld l, c
    push bc
    push de
    ld b, CELL_ROWS
_row:
    ld a, (de)                      ; First column of the other one, 255 if there is nothing
    inc l
    cp (hl)
    jr z, _maybe
    jr nc, _nothing
_maybe:
    dec l
    ld a, (hl)
    inc l
    inc e
    ex de, hl
    cp (hl)
    ex de, hl
    jr z, _touch
    jr c, _touch
    dec e
_nothing:
    inc l
    inc e
    inc e
    djnz _row
    pop de
    pop bc
_skip:
    ld a, e
    add a, LIGHT_EXTENT
    ld e, a
    push de
    ld de, L_SIZE
    add iy, de
    pop de
    djnz _light
    ret
_touch:
    pop de
    pop bc
    ld (ix + L_CHANGED), 2
    ret

; Copy A columns of a row of cells from STATIC to DE in SHADOW.  Changes everything except for IX and IY.
erase_run:
    ld b, a
    ld a, d
    xor (STATIC xor SHADOW) / 256
    ld h, a
    ld l, e
    ld a, 32
    sub b
    ld (erase_step + 1), a
    add a, a                        ; The jump goes back over the instructions that are needed.
    add a, erase_chain - erase_end - 4
    ld (erase_end - 1), a
    or a
    jr erase_next
erase_chain:
    rept 30
    ldi
    endm
    ld a, l
erase_step:
    add a, 0
    ld l, a
    ld e, a
erase_next:
    jr nc, erase_chain
erase_end:
    ret

; The list for the interrupt consists of 4 bytes for every run: address in SHADOW, displacement of the
; jump in the interrupt handler, and bytes from the end of the run to the next row.  An address of 0
; ends the part that is for one vertical blank.
begin_list:
    ld hl, LIST
    ld (list_end), hl
    ld a, SEND_COST
    ld (list_left), a
    ld a, 1
    ld (list_parts), a
    ret

end_list:
    ld hl, (list_end)
    ld (hl), 0
    inc l
    ld (hl), 0
    ret

; Add what light IX, with the low byte C, has changed, and forget its old extent.
list_light:
    ld l, c
    ld e, c
    ld a, (ix + L_PAGE)
    ld h, a                         ; HL = new one
    xor EXTENTS_SWITCH
    ld d, a                         ; DE = old one
    ld bc, CELL_ROWS * 256 + SHADOW / 256
_row:
    ld a, (de)
    cp (hl)
    jr c, _left
    ld a, (hl)                      ; A = the smaller one
_left:
    cp 255
    jr z, _nothing
    push bc
    push hl
    push de
    inc l
    inc e
    ld b, a
    ld a, (de)
    cp (hl)
    jr nc, _right
    ld a, (hl)
_right:
    sub b
    inc a
    ld d, c
    ld e, b
    call list_run
    pop de
    pop hl
    pop bc
_nothing:
    ld a, 255
    ld (de), a
    inc e
    inc a
    ld (de), a
    inc e
    inc l
    inc l
    inc c
    djnz _row
    ret

; Add A columns from DE on, in SHADOW.  Without the last column: it only has the outer wall, and the loop in the
; interrupt handler cannot end there.
list_run:
    ld c, a
    add a, e
    cp CELL_COLUMNS
    jr c, _inside
    dec c
_inside:
    ; It takes 8 * (31 + 16 * columns) + 100 cycles, which is a cost of 3 + columns.
    ld a, (list_left)
    sub c
    jr c, _full
    sub 3
    jr nc, _fits
_full:
    ld hl, (list_end)
    ld (hl), 0
    inc l
    ld (hl), 0
    inc hl
    ld (list_end), hl
    ld hl, list_parts
    inc (hl)
    ld a, SEND_COST - 3
    sub c
_fits:
    ld (list_left), a
    ld hl, (list_end)
    ld (hl), e
    inc l
    ld (hl), d
    inc hl
    ld a, 32
    sub c
    ld c, a
    add a, a
    add a, send_chain - send_end - 4
    ld (hl), a
    inc l
    ld (hl), c
    inc hl
    ld (list_end), hl
    ret
