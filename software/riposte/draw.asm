; --- Frames ------------------------------------------------------------------

; Show everything that was drawn at the start of the next vertical blank, and wait until then.
present:
    call end_list
    ld hl, blink
    inc (hl)
    ld a, 1
    ld (frame_ready), a
_wait:
    ld a, (frame_ready)
    or a
    jr z, start_list
    halt
    jr _wait

; Begin the list for the next frame.
start_list:
    ld hl, LIST
    ld (list_next), hl
    ld (list_start), hl
    ld hl, 0
    ld (cost), hl
    ret

; The same as present, B times.
present_many:
    push bc
    call present
    pop bc
    djnz present_many
    ret

; Read both controllers at the same time.
read_input:
    in a, (INPUT_LATCH_PORT)
    ld b, 8
_bit:
    in a, (INPUT_DATA_PORT)
    rra
    rl c
    rra
    rl d
    djnz _bit
    ld hl, inputs
    ld a, c
    call _update
    inc hl
    ld a, d
_update:
    cpl
    ld b, (hl)
    ld (hl), a
    ld c, a
    ld a, b
    cpl
    and c
    inc hl
    inc hl
    ld (hl), a
    dec hl
    dec hl
    ret

; A = buttons that were pressed on any controller.
any_press:
    ld hl, (presses)
    ld a, h
    or l
    ret

; HL = address in SHADOW of row B, byte column C.
shadow_address:
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    or c
    ld l, a
    ret

; Go to the next row.  Changes AF.
next_row:
    ld a, l
    add a, 32
    ld l, a
    ret nc
    inc h
    ret

; --- List --------------------------------------------------------------------

; Show D rows from row B on, in E byte columns from C on, as soon as there is time.  Keeps BC
; and DE.  If too many areas wait already, show a frame first.
mark_area:
    ld a, (marks_off)
    or a
    ret nz
    push hl
_again:
    ld a, (areas_next)
    cp 20
    jr nc, _wait
    ld l, a
    inc a
    ld (areas_next), a
    ld a, l
    add a, a
    add a, a
    ld hl, areas
    call add_hl_a
    ld (hl), b
    inc hl
    ld (hl), c
    inc hl
    ld (hl), d
    inc hl
    ld (hl), e
    pop hl
    ret
_wait:
    push bc
    push de
    push ix
    call present
    pop ix
    pop de
    pop bc
    jr _again

; Wait until all areas are shown.
flush:
    call present
    ld a, (areas_next)
    or a
    jr nz, flush
    ret

; Add the areas that wait to the list while the budget lasts, and end it.
end_list:
    ld hl, BUDGET
    ld de, (cost)
    or a
    sbc hl, de
    jr nc, _enough
    ld hl, 0
_enough:
    ld (cost), hl                   ; What is left from here on.
    ld de, (list_next)
_area:
    ld a, (areas_next)
    or a
    jr z, _done
    ld hl, areas
    ld b, (hl)
    inc hl
    ld c, (hl)
    call shadow_address             ; HL = first byte
    ld a, (areas + 3)
    ld c, a                         ; C = columns
_row:
    ; Is there enough time for one more row?
    push hl
    ld hl, (cost)
    ld a, l
    sub c
    ld l, a
    jr nc, _high
    dec h
_high:
    dec hl
    dec hl
    bit 7, h
    jr nz, _full
    ld (cost), hl
    ld a, d
    cp LIST_LIMIT / 256 - 1
    jr nc, _full
    pop hl
    call add_group
    ld a, l
    add a, 32
    ld l, a
    jr nc, _counted
    inc h
_counted:
    push hl
    ld hl, areas
    inc (hl)
    inc hl
    inc hl
    dec (hl)
    pop hl
    jr nz, _row
    ; This one is finished: move the others up.
    push de
    ld hl, areas + 4
    ld de, areas
    ld bc, 4 * 19
    ldir
    pop de
    ld hl, areas_next
    dec (hl)
    jr _area
_full:
    pop hl
_done:
    ld hl, list_end
    ex de, hl
    inc hl
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; Add a group to the list at DE: C bytes at HL in SHADOW.  Keeps HL and BC.
add_group:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ld a, copy_done & 255
    sub c
    sub c
    ld (de), a
    inc de
    ld a, copy_done / 256
    ld (de), a
    inc de
    ret

; --- Fencers -----------------------------------------------------------------

; Make the tables, and clear the picture.
init_picture:
    ld hl, COLUMN
_column:
    ld a, l
    rrca
    rrca
    rrca
    and $1F
    ld (hl), a
    inc l
    jr nz, _column
    ld h, SOLID_LEFT / 256
_solid:
    ld a, l
    and 7
    ld b, a
    ld a, $FF
    jr z, _left
_shift:
    add a, a
    djnz _shift
_left:
    ld (hl), a                      ; Pixels from here to the right
    ld c, a
    add a, a
    cpl
    inc h
    ld (hl), a
    dec h
    inc l
    jr nz, _solid
    ; Changes of 4 bits with a sign
    ld d, DELTA / 256
    ld e, 0
_delta:
    ld a, e
    rrca
    rrca
    rrca
    rrca
    call _sign
    ld c, a
    ld (de), a
    ld a, e
    call _sign
    inc d
    ld (de), a
    neg
    inc d
    ld (de), a
    ld a, c
    neg
    inc d
    ld (de), a
    dec d
    dec d
    dec d
    inc e
    jr nz, _delta
    ld ix, look1
    ld (ix + D_MASKS), MASKS1 / 256
    ld (ix + D_EXTENT), EXTENT1 / 256
    ld ix, look2
    ld (ix + D_MASKS), MASKS2 / 256
    ld (ix + D_EXTENT), EXTENT2 / 256
    ld (ix + D_MIRROR), 1
    call start_list
    jp clear_screen
_sign:
    and 15
    bit 3, a
    ret z
    or $F0
    ret

; Dress the fencer IX: head A, and the pattern of the clothes HL, one byte for even and odd rows.
dress:
    ld (ix + D_PATTERN), l
    ld (ix + D_PATTERN + 1), h
    push hl
    ld hl, heads
    add a, a
    call add_hl_a
    ld a, (hl)
    ld (ix + D_HEAD), a
    inc hl
    ld a, (hl)
    ld (ix + D_HEAD + 1), a
    pop hl
    ld d, (ix + D_MASKS)
    ld e, 0
    call _masks
    inc d
    ld l, h
; Ends of the lines for the pattern L: their last pixel is always white.
_masks:
    ld b, SOLID_LEFT / 256
    ld c, e
_left:
    call _edge
    inc e
    inc c
    jr nz, _left
    inc d
    inc b
_right:
    call _edge
    inc e
    inc c
    jr nz, _right
    ret
_edge:
    ; The edge is where the masks of both sides meet.
    push bc
    ld b, SOLID_LEFT / 256
    ld a, (bc)
    inc b
    push hl
    ld h, a
    ld a, (bc)
    and h
    pop hl
    or l
    pop bc
    push hl
    ld h, a
    ld a, (bc)
    and h
    pop hl
    ld (de), a
    ret

; Forget what has been drawn.
clear_fencers:
    ld hl, EXTENT1
    ld b, 2
_page:
    ld (hl), $FF
    inc l
    jr nz, _page
    inc h
_last:
    ld (hl), 0
    inc l
    jr nz, _last
    inc h
    djnz _page
    ld a, NONE
    ld (look1 + D_SHOWN), a
    ld (look2 + D_SHOWN), a
    ld (look1 + D_WANTED), a
    ld (look2 + D_WANTED), a
    ld (look1 + D_TOP), a
    ld (look2 + D_TOP), a
    jp clear_blades

; Clear everything.
clear_screen:
    call clear_fencers
    xor a
    ld (view), a
    ld (areas_next), a
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $1FFF
    ld (hl), a
    ldir
    ld bc, 0
    ld de, $8020
    call mark_area
    ld b, $80
    jp mark_area

; Draw the fencer IX in the picture.  The blade of the other one stays as it is, unless one of them
; is in the way.
draw_fencer:
    ld a, (ix + D_SHOWN)
    inc a
    jr z, _nobody
    call find_overlap
    jr _found                       ; 0 = stays
_nobody:
    inc a
_found:
    push af
    ld a, (ix + D_WANTED)
    ld c, a
    inc a
    jr z, _all
    ld a, c
    ld hl, legs
    call find_picture
    ld a, FLOOR
    sub (hl)
    ld c, a
    ld b, (ix + D_WANTED + K_X)
    ld a, (ix + D_WANTED + K_BODY)
    ld hl, bodies
    call find_picture
    ld de, 4
    add hl, de
    call find_blade
    pop af
    or a
    call z, find_overlap
    jr _set
_all:
    pop af
    ld a, 1
_set:
    ld (redraw_other), a
    call remove_blades
    call erase_body
    call draw_body
    call list_body
    jp draw_blades

; Remove him from SHADOW.  The stack pointer does this, always soon after an interrupt: the next
; one would leave some bytes in the picture.
erase_body:
    ld a, (ix + D_SHOWN)
    inc a
    ret z
    ld (stack_save), sp
    ld a, (ix + D_TOP)
    and $FC
    call row_address
    ld a, (ix + D_TOP)
    rrca
    rrca
    and $3F
    or (ix + D_HALF)
    ld e, a
    ld a, (ix + D_HALF)
    or FLOOR / 4
    ld (erase_end + 1), a
    ld d, (ix + D_EXTENT)
    ld iyh, clear_done / 256
    ld a, (ix + D_MIRROR)
    ld (erase_side + 1), a
erase_group:
    ld a, (de)
    ld c, a
    inc a
    jr z, erase_next
    inc d
    ld a, (de)
    dec d
    inc a
    ld b, a                         ; Behind the last byte
    sub c
    bit 0, a
    jr z, erase_even
    ; One more byte, on the side of his back, if he is not at the edge of the picture there
    inc a
    ex af, af'
    ld a, c
    sub 1
    ld a, b
erase_side:
    adc a, 0
    cp 33
    jr c, erase_side_done
    dec a
erase_side_done:
    ld b, a
    ex af, af'
erase_even:
    rrca
    cpl
    inc a
    add a, clear_done & 255
    ld iyl, a
    ld a, b
    exx
    ld c, a
    ld b, 0
    exx
    push hl
    exx
    pop hl
    add hl, bc
    ld de, 32
    ld c, b
    ld a, 4
    jr clear_row
; This has to be in one page.
    ds (32 - ($ and 31)) and 31
    rept 16
    push bc
    endm
clear_done:
    dec a
    jr z, erase_done
clear_row:
    ld sp, hl
    add hl, de
    jp (iy)
erase_done:
    ld sp, (stack_save)
    exx
erase_next:
    ld a, l
    add a, 128
    ld l, a
    jr nc, erase_row
    inc h
erase_row:
    inc e
    ld a, e
erase_end:
    cp 0
    jr nz, erase_group
    ret

; HL = address in SHADOW of row A.
row_address:
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ret

; Prepare draw_strips for the side and the clothes of IX.
set_side:
    ; Set up the code for his side.
    ld a, (ix + D_MASKS)
    ld (even_left + 1), a
    ld (even_single + 1), a
    inc a
    ld (even_right + 1), a
    inc a
    ld (odd_left + 1), a
    ld (odd_single + 1), a
    inc a
    ld (odd_right + 1), a
    ld a, (ix + D_PATTERN)
    ld (even_fill + 1), a
    ld a, (ix + D_PATTERN + 1)
    ld (odd_fill + 1), a
    bit 0, (ix + D_MIRROR)
    ld hl, DELTA + $FE              ; cp n
    jr z, _side
    ld hl, DELTA + $200 + $18       ; jr
_side:
    ld a, h
    ld (strip_delta + 1), a
    ld a, l
    ld (strip_side), a
    ret

; Draw what he should look like, without the blade, and remember in his EXTENT where.
draw_body:
    push ix
    pop hl
    ld d, h
    ld e, l
    inc de
    inc de
    inc de
    ldi
    ldi
    ldi
    ld a, (ix + D_HALF)
    xor $80
    ld (ix + D_HALF), a
    ld a, (ix + D_TOP)
    ld (old_top), a
    ld (ix + D_TOP), $FF
    ld a, (ix + D_SHOWN)
    inc a
    ret z                           ; He is not there.
    call set_side
    ; Legs
    ld a, (ix + D_SHOWN + K_LEGS)
    ld hl, legs
    call find_picture
    ld a, FLOOR
    sub (hl)
    ld (hip_row), a
    inc hl
    inc hl
    inc hl
    inc hl
    ld c, a                         ; C = row, B = column of the origin
    ld b, (ix + D_SHOWN + K_X)
    push bc
    call draw_strips
    ; Body
    ld a, (ix + D_SHOWN + K_BODY)
    ld hl, bodies
    call find_picture
    pop bc
    push bc
    ld a, (hl)
    call mirror_a
    add a, b
    ld d, a                         ; Column of the neck
    inc hl
    ld a, c
    sub (hl)
    ld e, a
    push de
    ld de, 7
    add hl, de
    pop de
    pop bc
    push de
    call draw_strips
    pop bc
    ld l, (ix + D_HEAD)
    ld h, (ix + D_HEAD + 1)

; Draw the picture at HL with the origin in row C, column B.  The format is described in
; tools/figure.py.  Keeps IX.
draw_strips:
    ; First the groups of rows, for EXTENT.
    ld a, (hl)
    inc hl
    add a, c
    cp (ix + D_TOP)
    jr nc, _top
    ld (ix + D_TOP), a
_top:
    ld e, a
    and 3
    ld a, $18                       ; jr: the groups are not shifted.
    jr z, _aligned
    ld a, $FE                       ; cp n, which does nothing: each of them is in two groups.
_aligned:
    ld (_one), a
    ld (_one_more), a
    ld (_one2), a
    ld (_one_more2), a
    ld a, e
    rrca
    rrca
    and $3F
    or (ix + D_HALF)
    ld e, a
    ld d, (ix + D_EXTENT)
    ld a, (hl)                      ; Number of groups
    inc hl
    push bc
    ld c, a
    ex de, hl
    bit 0, (ix + D_MIRROR)
    jr nz, _mirrored
_group:
    ; HL = entry in EXTENT, DE = first and last column
    ld a, (de)
    inc de
    add a, b
    rrca
    rrca
    rrca
    and $1F
    cp (hl)
    jr nc, _1
    ld (hl), a
_1:
    inc l
_one:
    jr _2
    cp (hl)
    jr nc, _2
    ld (hl), a
_2:
    inc h
    ld a, (de)
    inc de
    add a, b
    rrca
    rrca
    rrca
    and $1F
_one_more:
    jr _3
    cp (hl)
    jr c, _3
    ld (hl), a
_3:
    dec l
    cp (hl)
    jr c, _4
    ld (hl), a
_4:
    inc l
    dec h
    dec c
    jr nz, _group
    jr _grouped
_mirrored:
    inc de
    ld a, (de)
    dec de
    cpl
    inc a
    add a, b
    rrca
    rrca
    rrca
    and $1F
    cp (hl)
    jr nc, _5
    ld (hl), a
_5:
    inc l
_one2:
    jr _6
    cp (hl)
    jr nc, _6
    ld (hl), a
_6:
    inc h
    ld a, (de)
    inc de
    inc de
    cpl
    inc a
    add a, b
    rrca
    rrca
    rrca
    and $1F
_one_more2:
    jr _7
    cp (hl)
    jr c, _7
    ld (hl), a
_7:
    dec l
    cp (hl)
    jr c, _8
    ld (hl), a
_8:
    inc l
    dec h
    dec c
    jr nz, _mirrored
_grouped:
    ex de, hl
    pop bc

    ; Then the strips.  HL' = data, B' = page of DELTA, IYH = number of strips
    ld a, c
    ld (strip_top + 1), a
    ld a, b
    ld (strip_1 + 1), a
    ld (strip_2 + 1), a
    ld (strip_3 + 1), a
    ld (strip_4 + 1), a
    ld a, (hl)
    inc hl
    ld iyh, a
    exx
next_strip:
    exx
strip_top:
    ld a, 0
    add a, (hl)
    inc hl
    exx
    call row_address                ; HL = start of the row in SHADOW
    exx
    ; C = left end, and E = right end.
strip_side:
    jr strip_mirrored               ; Or cp n, which does nothing.
strip_1:
    ld a, 0
    add a, (hl)
    inc hl
    exx
    ld c, a
    exx
strip_2:
    ld a, 0
    add a, (hl)
    jr strip_ends
strip_mirrored:
    inc hl
strip_3:
    ld a, 0
    sub (hl)
    dec hl
    exx
    ld c, a
    exx
strip_4:
    ld a, 0
    sub (hl)
    inc hl
strip_ends:
    inc hl
    exx
    ld e, a
    exx
    ld a, (hl)                      ; IYL = number of rows
    inc hl
    ld iyl, a
strip_delta:
    ld b, 0                         ; Changes of the left end, and of the right end in the next page
    exx
    bit 5, l
    jp z, even_row
    exx
    inc b
    exx
    jp odd_row

; Draw a line from column C to E in the row at HL, and go on with the next one.  Draw_body sets the
; pages of the masks for both ends, and the pattern between them.  An even row leaves B' at the changes
; of the right end, so the odd one begins with them, and the other way round.
strip_row: macro row, left, right, single, pattern, odd
    local row_single, row_middle, row_last, row_next
if odd = 0
row_single:
    ; Both ends are in the same byte.
single:
    ld b, 0
    ld d, SOLID_RIGHT / 256
    ld a, (bc)
    ex de, hl
    and (hl)
    ex de, hl
    or (hl)
    ld (hl), a
    jr row_next
pattern:
row_middle:
    ld (hl), 0
    inc l
    dec a
    jr nz, row_middle
    jr row_last
endif
row:
    ld b, COLUMN / 256
    ld d, b
    ld a, (bc)
    or l
    ld l, a                         ; First byte
    ld a, (de)
    sub l
    and $1F                         ; Number of bytes, less one
    jr z, row_single
left:
    ld b, 0
    ex af, af'
    ld a, (bc)
    or (hl)
    ld (hl), a
    inc l
    ex af, af'
    dec a
    jr nz, row_middle
row_last:
right:
    ld d, 0
    ld a, (de)
    or (hl)
    ld (hl), a
row_next:
    ld a, l
    or $1F
    ld l, a
    inc hl
    dec iyl
    jp z, strip_done
    exx
    ld c, (hl)
    inc hl
    ld a, (bc)
    exx
if odd
    add a, e
    ld e, a
    exx
    dec b
    ld a, (bc)
    exx
    add a, c
    ld c, a
    jp even_row
row_single:
    ; Both ends are in the same byte.
single:
    ld b, 0
    ld d, SOLID_RIGHT / 256
    ld a, (bc)
    ex de, hl
    and (hl)
    ex de, hl
    or (hl)
    ld (hl), a
    jr row_next
pattern:
row_middle:
    ld (hl), 0
    inc l
    dec a
    jr nz, row_middle
    jr row_last
else
    add a, c
    ld c, a
    exx
    inc b
    ld a, (bc)
    exx
    add a, e
    ld e, a
endif
    endm

    strip_row even_row, even_left, even_right, even_single, even_fill, 0
    strip_row odd_row, odd_left, odd_right, odd_single, odd_fill, 1

strip_done:
    dec iyh
    jp nz, next_strip
    exx
    ret

; HL = address of picture A in the table HL.
find_picture:
    add a, a
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Put the rows of the body into the list: what it covers now, and what it covered before.
list_body:
    ld (stack_save), sp
    ld a, (ix + D_TOP)
    ld hl, old_top
    cp (hl)
    jr c, _top
    ld a, (hl)
_top:
    cp $FF
    ret z
    and $FC
    ld e, a
    exx
    call row_address
    ld b, copy_done / 256
    exx
    srl e
    srl e
    ld a, (ix + D_HALF)
    or FLOOR / 4
    ld (_end + 1), a
    ld a, e
    or (ix + D_HALF)
    ld c, a                         ; C = entry of the current picture, and E = of the last one.
    xor $80
    ld e, a
    ld h, (ix + D_EXTENT)
    ld sp, BODY_LIST_END
_group:
    ; D = last byte, A = first byte
    inc h
    ld l, e
    ld a, (hl)
    ld (hl), 0
    ld l, c
    cp (hl)
    jr nc, _last
    ld a, (hl)
_last:
    ld d, a
    dec h
    ld a, (hl)
    ld l, e
    cp (hl)
    jr c, _first
    ld a, (hl)
_first:
    ld (hl), $FF
    inc e
    inc c
    ld l, a
    inc a
    jr z, _empty
    ld a, l
    sub d
    dec a
    add a, a
    add a, copy_done & 255
    exx
    ld c, a
    exx
    ld a, l
    exx
    add a, l
    ld e, a
    ld d, h
    push bc
    push de
    set 5, e                        ; The next rows
    push bc
    push de
    set 6, e
    push bc
    push de
    res 5, e
    push bc
    push de
    ld a, l
    add a, 128
    ld l, a
    jr nc, _row
    inc h
_row:
    exx
    ld a, c
_end:
    cp 0
    jp nz, _group
    jr _done
_empty:
    exx
    ld a, l
    add a, 128
    ld l, a
    jr nc, _row
    inc h
    jr _row
_done:
    ld (list_start), sp
    ld sp, (stack_save)
    ld hl, BODY_LIST_END
    ld (hl), LIST & 255
    inc hl
    ld (hl), LIST / 256
    inc hl
    ld (hl), list_link & 255
    inc hl
    ld (hl), list_link / 256
    ld hl, (cost)
    ld de, BODY_COST
    add hl, de
    ld (cost), hl
    ret
