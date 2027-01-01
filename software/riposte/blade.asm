; --- Blades ------------------------------------------------------------------
;
; The blades are lines with a black border, so that they can be seen in front of a white fencer
; too.  There are four of them: one per fencer, and two more for the front half of a bent one.
; Every blade keeps the bytes that it covers, and the list of its rows, which grows from its end
; down.  All blades are removed in reverse order before anything else is drawn.

BLADES:             equ 4
NEAR:               equ 54          ; The body of a fencer and his hand end before this, with the other
                                    ; pixels in the same byte.
NEAR_TIP:           equ 12          ; The same for the border of a blade
B_ENDS:             equ 0           ; Ends of two lists, for this picture and the last one.
B_SAVE:             equ 4           ; What was there before, in the order in which it was drawn.
B_SIZE:             equ 6

BLADE_SAVES:        equ BLADE_BUFFERS + 4 * BLADE_LIST
BEND_LISTS:         equ BLADE_SAVES + 2 * BLADE_SAVE
BEND_SAVES:         equ BEND_LISTS + 4 * BEND_LIST

blade_table:
    dw BLADE_BUFFERS + BLADE_LIST - 4
    dw BLADE_BUFFERS + 2 * BLADE_LIST - 4
    dw BLADE_SAVES
    dw BLADE_BUFFERS + 3 * BLADE_LIST - 4
    dw BLADE_BUFFERS + 4 * BLADE_LIST - 4
    dw BLADE_SAVES + BLADE_SAVE
    dw BEND_LISTS + BEND_LIST - 4
    dw BEND_LISTS + 2 * BEND_LIST - 4
    dw BEND_SAVES
    dw BEND_LISTS + 3 * BEND_LIST - 4
    dw BEND_LISTS + 4 * BEND_LIST - 4
    dw BEND_SAVES + BEND_SAVE

if BEND_SAVES + 2 * BEND_SAVE > VARS
    .error "No space for the blades"
endif

; L = which of its lists blade A uses for the current picture, or for the last one with the carry set.
blade_list:
    push af
    ld hl, blade_side
    rra
    jr nc, _first
    inc hl
_first:
    ld l, (hl)
    pop af
    ret nc
    inc l
    ret

; A = 1 if the blade of the other fencer is near the blade or the body of the fencer IX at his
; old or new place in D_WANTED, or if blades can be bent now.
find_overlap:
    push ix
    pop hl
    ld iy, look1
    bit 0, (ix + D_MIRROR)
    jr nz, _other
    ld iy, look2
_other:
    ld a, (iy + D_SHOWN)
    inc a
    jp z, _yes
    ld a, (blade_count)
    cp BLADES
    jp z, _yes
    ; Distance from his hip to the nearest end of the other blade
    ld d, (iy + D_BLADE)
    ld a, d
    add a, (iy + D_BLADE + 2)
    ld e, a                         ; D = guard, E = tip
    bit 0, (ix + D_MIRROR)
    jr nz, _left
    ; He looks to the right, and the other blade comes from there.
    ld a, d
    cp e
    jr c, _near1
    ld a, e
_near1:
    ld b, a                         ; Nearest column
    ld a, (ix + D_SHOWN + K_X)
    call _max
    add a, NEAR
    cp b
    jr nc, _yes
    ld a, (ix + D_BLADE)
    ld c, a
    add a, (ix + D_BLADE + 2)
    call _max_c
    add a, NEAR_TIP
    cp b
    jr c, _no
    jr _rows
_left:
    ld a, e
    cp d
    jr nc, _near2
    ld a, d
_near2:
    ld b, a
    ld a, (ix + D_WANTED + K_X)
    ld c, (ix + D_SHOWN + K_X)
    cp c
    jr c, _min
    ld a, c
_min:
    sub NEAR
    jr c, _yes
    cp b
    jr c, _yes
    ld a, (ix + D_BLADE)
    ld c, a
    add a, (ix + D_BLADE + 2)
    cp c
    jr c, _min2
    ld a, c
_min2:
    sub NEAR_TIP
    jr c, _yes
    cp b
    jr z, _rows
    jr nc, _no
_rows:
    ; The columns meet.  What about the rows?
    ld a, (ix + D_BLADE + 1)
    ld b, (ix + D_BLADE + 3)
    call _order                     ; B = top, C = bottom
    push bc
    ld a, (iy + D_BLADE + 1)
    ld b, (iy + D_BLADE + 3)
    call _order
    pop de
    ld a, e
    add a, 4
    cp b
    jr c, _no
    ld a, c
    add a, 4
    cp d
    jr c, _no
_yes:
    ld a, 1
    or a
    ret
_no:
    xor a
    ret
_max:
    ld c, (ix + D_WANTED + K_X)
_max_c:
    cp c
    ret nc
    ld a, c
    ret
_order:
    ld c, a
    add a, b
    ld b, a
    cp c
    ret c
    ld b, c
    ld c, a
    ret

; HL = end of the list of blade A for the current picture, or for the last one with the carry set.
blade_end:
    call blade_list
_this:
    add a, a
    ld h, a
    add a, a
    add a, h                        ; * B_SIZE
    bit 0, l
    jr z, _first
    add a, 2
_first:
    ld hl, blade_table
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; HL = where the start of the list of blade A is, in blade_starts.  The same for the carry.
blade_start:
    call blade_list
_this:
    add a, a
    add a, a
    bit 0, l
    jr z, _first
    add a, 2
_first:
    ld hl, blade_starts
    jp add_hl_a

; From now on, blades can be bent.
allow_bends:
    ld a, BLADES
    ld (blade_count), a
    ld a, 2
    jr clear_from
; There are no blades, and there were none.
clear_blades:
    ld a, 2
    ld (blade_count), a
    xor a
clear_from:
    push af
    or a
    call empty_blade
    pop af
    push af
    scf
    call empty_blade
    pop af
    inc a
    cp BLADES
    jr nz, clear_from
    ret
empty_blade:
    push af
    call blade_end
    ld e, l
    ld d, h
    inc hl
    inc hl
    ld (hl), list_link & 255
    inc hl
    ld (hl), list_link / 256
    pop af
    call blade_start
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; Put back what the blades cover.  The stack pointer reads the lists, soon after an interrupt: the
; next one would destroy them.
remove_blades:
    ld (stack_save), sp
    ld a, (blade_count)
    dec a
_blade:
    ld (blade_number), a
    call is_kept
    jr z, _next
    ld hl, blade_side
    rra
    jr nc, _side
    inc hl
_side:
    ld a, (hl)
    add a, a
    ld c, a
    ld a, (blade_number)
    add a, a
    ld e, a
    ld d, 0
    ld hl, blade_saves
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    push hl
    ld a, e
    add a, a
    add a, c
    ld e, a
    ld hl, blade_starts
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    pop de                          ; DE = end of the saved bytes
    ld sp, hl
_row:
    pop hl
    pop bc
    ld a, c
    cp copy_one & 255
    jr nz, _more
    dec de
    ld a, (de)
    ld (hl), a
    jr _row
_more:
    cp list_link & 255
    jr z, _done
    ld a, copy_done & 255
    sub c
    rrca
    ld b, a
    dec a
    add a, l
    ld l, a                         ; Last byte
_byte:
    dec de
    ld a, (de)
    ld (hl), a
    dec l
    djnz _byte
    jr _row
_done:
    ld sp, (stack_save)
_next:
    ; They were drawn in the order 0, 2, 1, 3, so they are removed as 3, 1, 2, 0.
    ld a, (blade_number)
    sub 2
    jp nc, _blade                   ; 3, 1    2, 0
    inc a
    ret nz                          ; It was 0.
    ld a, (blade_count)
    sub 2
    jp _blade                       ; 1, and 2 or 0

; Zero if blade A is not drawn again, because it belongs to the other fencer, and nothing touches it.
is_kept:
    ld b, a
    xor (ix + D_MIRROR)
    and 1
    jr z, _his
    ld a, (redraw_other)
    or a
    ld a, b
    ret
_his:
    inc a
    ld a, b
    ret

; Draw all blades again after the fencer IX has changed, and add them to the list: his old ones,
; to remove them, and all new ones.
draw_blades:
    ld a, (ix + D_MIRROR)
    ld (_his + 1), a
    ld (drawn_side), a
    ld hl, blade_side
    call add_hl_a
    ld a, (hl)
    xor 1
    ld (hl), a
    xor a
    call is_kept
    push ix
    ld ix, look1
    call nz, fencer_blade
    pop ix
    ld a, 1
    call is_kept
    push ix
    ld ix, look2
    call nz, fencer_blade
    pop ix
    ; Link the lists.
    ld hl, (list_next)
    ld (_at + 1), hl
    ld de, 4
    add hl, de
    ld (list_next), hl
_his:
    ld a, 0
    push af
    scf
    call _link
    pop af
    add a, 2
    ld hl, blade_count
    cp (hl)
    call c, _link                   ; With the carry set
    xor a
_list:
    push af
    call is_kept
    jr z, _kept
    or a
    call _link
_kept:
    pop af
    inc a
    ld hl, blade_count
    cp (hl)
    jr nz, _list
    ld de, (list_next)
    ld hl, 0
    jr _write
_link:
    push af
    call blade_start
    ld e, (hl)
    inc hl
    ld d, (hl)
    pop af
    call blade_end                  ; HL = end, DE = start
    ; The cost of a row is about 6.
    push hl
    or a
    sbc hl, de
    ld b, h
    ld c, l
    srl b
    rr c
    add hl, bc
    ld bc, (cost)
    add hl, bc
    ld (cost), hl
    pop hl
_write:
    ; Continue at DE, and then at HL.
    push hl
_at:
    ld hl, 0
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld (hl), list_link & 255
    inc hl
    ld (hl), list_link / 256
    pop hl
    ld (_at + 1), hl
    ret

; The blade of fencer IX, number A.
fencer_blade:
    push af
    ld c, a
    ld a, (ix + D_SHOWN)
    inc a
    jr z, _none
    call find_border
    ; A blade that is only drawn again keeps its border: the list covers the same bytes.
    ld hl, had_border
    ld a, c
    call add_hl_a
    ld a, (drawn_side)
    cp c
    jr z, _own
    ld a, (hl)
    or a
    jr z, _own
    ld (blade_border), a
_own:
    ld a, (blade_border)
    ld (hl), a
    ld a, (ix + D_BEND)
    or a
    jr nz, bent_blade
    ld a, c
    ld b, (ix + D_BLADE)
    ld c, (ix + D_BLADE + 1)
    ld d, (ix + D_BLADE + 2)
    ld e, (ix + D_BLADE + 3)
    call draw_blade
    pop af
    add a, 2
    jr no_blade
_none:
    pop af
    push af
    call no_blade
    pop af
    add a, 2
no_blade:
    ld hl, blade_count
    cp (hl)
    ret nc
    or a
    jp empty_blade
bent_blade:
    ; The middle is higher.
    ld a, (ix + D_TIP)
    sub (ix + D_BLADE)
    sra a
    ld d, a
    ld a, (ix + D_BLADE + 3)
    sra a
    sub 8
    ld e, a
    ld b, (ix + D_BLADE)
    ld c, (ix + D_BLADE + 1)
    push bc
    push de
    ld a, (ix + D_MIRROR)
    call draw_blade
    pop de
    pop bc
    ld a, b
    add a, d
    ld b, a
    ld a, c
    add a, e
    ld c, a
    ld a, (ix + D_TIP)
    sub b
    ld d, a
    ld a, (ix + D_BLADE + 1)
    add a, (ix + D_BLADE + 3)
    sub c
    ld e, a
    pop af
    add a, 2
    jp draw_blade

; Does the blade of the fencer IX reach the other one?  Keeps BC and DE.
find_border:
    push bc
    push de
    push ix
    ld b, (ix + D_BLADE)
    ld a, b
    add a, (ix + D_BLADE + 2)
    ld c, a                         ; Tip
    bit 0, (ix + D_MIRROR)
    ld ix, look2
    jr z, _other
    ld ix, look1
_other:
    ld d, 0
    ld a, (ix + D_SHOWN)
    inc a
    jr z, _set                      ; There is nobody.
    ld a, (ix + D_SHOWN + K_X)
    sub c
    bit 0, (ix + D_MIRROR)
    jr nz, _distance
    neg
_distance:
    jr c, _found                    ; Behind him
    cp 40
    jr c, _found
    ; His hand
    ld a, (ix + D_BLADE)
    sub c
    bit 0, (ix + D_MIRROR)
    jr nz, _hand
    neg
_hand:
    sub 6
    jp p, _set
_found:
    ld d, 1
_set:
    ld a, d
    ld (blade_border), a
    pop ix
    pop de
    pop bc
    ret

; Work out D_BLADE for the fencer IX from the header of his body at HL, with the hip in row C,
; column B.
find_blade:
    ld a, (hl)
    inc hl
    call mirror_a
    add a, b
    ld (ix + D_BLADE), a
    ld a, c
    dec a
    sub (hl)
    inc hl
    ld (ix + D_BLADE + 1), a
    ld a, (hl)
    inc hl
    call mirror_a
    ld (ix + D_BLADE + 2), a
    xor a
    sub (hl)
    ld (ix + D_BLADE + 3), a
    ret

; Draw blade A from column B, row C: D columns to the right, and E rows down.
draw_blade:
    ld (blade_number), a
    ; Start at the top.
    bit 7, e
    jr z, _down
    ld a, b
    add a, d
    ld b, a
    ld a, c
    add a, e
    ld c, a
    xor a
    sub d
    ld d, a
    xor a
    sub e
    ld e, a
_down:
    inc e                           ; Rows
    ld a, e
    ld (blade_rows), a
    ld a, b
    ld (blade_x + 1), a
    ld a, 128
    ld (blade_x), a
    ; Columns per row = D * 256 / E
    push bc
    push de
    ld a, d
    or a
    jp p, _positive
    neg
_positive:
    ld h, a
    ld l, 0
    ld b, 16
    xor a
_divide:
    add hl, hl
    rla
    cp e
    jr c, _bit
    sub e
    inc l
_bit:
    djnz _divide
    pop de
    push hl                         ; Steep up to 2 columns per row.
    bit 7, d
    jr z, _step
    ex de, hl
    ld hl, 0
    or a
    sbc hl, de
_step:
    ld (blade_step), hl
    pop hl
    pop bc
    ld a, h
    ld (blade_flat), a
    push ix
    push bc
    ld a, (blade_number)
    add a, a
    ld e, a
    add a, a
    add a, e
    add a, B_SAVE
    ld hl, blade_table
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)                      ; DE = for the bytes that it covers
    ld a, (blade_number)
    or a
    call blade_end
    pop bc
    ld (stack_save), sp
    ld a, (blade_flat)
    cp 2
    jp nc, flat_blade

; One row after the other, with 2 pixels and a border of 1 on both sides.  The list is on the stack.
steep_blade:
    ld sp, hl
    ld a, (blade_rows)
    ld b, a
    ; Leave out what is above the field of the fencers, or in the floor.
_above:
    ld a, c
    cp FIGURE_TOP
    jr nc, _visible
    ld hl, (blade_x)
    push de
    ld de, (blade_step)
    add hl, de
    pop de
    ld (blade_x), hl
    inc c
    djnz _above
    jp blade_done
_visible:
    add a, b
    sub FLOOR
    jr c, _rows
    ld l, a
    ld a, b
    sub l
    jp z, blade_done
    jp c, blade_done
    ld b, a
_rows:
    ld a, c
    call row_address
    ld c, l                         ; HL = row with the first byte of the blade in it
    ld ixl, b
    exx
    ld hl, (blade_x)
    dec h                           ; The border
    ld de, (blade_step)
    ld a, h
    exx
_column:
    ; The masks for column A of the picture
    ld c, a
    rrca
    rrca
    rrca
    xor l
    and $1F
    xor l
    ld l, a
    ld a, c
    and 7
    cp 5
    jr nc, _two
    add a, a
    add a, a
    exx
    add a, blade_dots & 255
    ld iyl, a
    ld iyh, blade_dots / 256
    ld b, (iy)
    ld c, (iy + 1)
    push bc
    exx
    pop bc                          ; C = pixels to add, B = pixels to keep
    ld iy, copy_one
_one_row:
    push iy
    push hl
    ld a, (hl)
    ld (de), a
    inc de
    and b
    or c
    ld (hl), a
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same1
    inc h
_same1:
    dec ixl
    jr z, blade_done
    exx
    ld a, h
    add hl, de
    cp h
    ld a, h
    exx
    jr z, _one_row
    jr _column
_two:
    add a, a
    add a, a
    add a, blade_dots & 255
    ld c, a
    ld b, blade_dots / 256
    ld iy, copy_two
_two_rows:
    push iy
    push hl
    ld a, (hl)
    ld (de), a
    inc de
    ld a, (bc)
    and (hl)
    inc c
    ld (hl), a
    ld a, (bc)
    or (hl)
    ld (hl), a
    inc l
    inc c
    ld a, (hl)
    ld (de), a
    inc de
    ld a, (bc)
    and (hl)
    inc c
    ld (hl), a
    ld a, (bc)
    or (hl)
    ld (hl), a
    dec c
    dec c
    dec c
    dec l
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same2
    inc h
_same2:
    dec ixl
    jr z, blade_done
    exx
    ld a, h
    add hl, de
    cp h
    ld a, h
    exx
    jr z, _two_rows
    jp _column

; The list starts at the stack pointer, and the bytes that the blade covers end at DE.
blade_done:
    ld (blade_x), sp
    ld sp, (stack_save)
    pop ix
    ld a, (blade_number)
    add a, a
    ld hl, blade_saves
    call add_hl_a
    ld (hl), e
    inc hl
    ld (hl), d
    ld a, (blade_number)
    or a
    call blade_start
    ld de, (blade_x)
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; For every first column: bytes to keep, and bytes to add, for two bytes.  In one page.
    ds (32 - ($ and 31)) and 31
blade_dots:
    db $F0, $06, $FF, $00
    db $E1, $0C, $FF, $00
    db $C3, $18, $FF, $00
    db $87, $30, $FF, $00
    db $0F, $60, $FF, $00
    db $1F, $C0, $FE, $00
    db $3F, $80, $FC, $01
    db $7F, $00, $F8, $03

; Blades that are almost level have long lines in every row.  In front of a body, they also need a
; border above and below.
flat_blade:
    ld sp, hl
    push de
    ; The columns where the rows begin, with the first and the last one three times more.
    push bc
    ld a, (blade_rows)
    ld c, a
    ld de, (blade_step)
    ld ix, blade_edges
    ld hl, (blade_x)
    ld (ix), h
    ld (ix + 1), h
    ld (ix + 2), h
_edge:
    ld (ix + 3), h
    inc ix
    add hl, de
    dec c
    jr nz, _edge
    ld (ix + 3), h
    ld (ix + 4), h
    ld (ix + 5), h
    ld (ix + 6), h
    ld (ix + 7), h
    pop bc
    ; Which of them is on the left depends on the direction.
    ld hl, $0103
    bit 7, d
    jr z, _right
    ld hl, $0301
_right:
    ld a, h
    ld (flat_left + 2), a
    ld (line_left + 2), a
    ld a, l
    ld (flat_right + 2), a
    ld (line_right + 2), a
    dec h
    inc l
    bit 7, d
    jr z, _wide
    inc h
    inc h
    dec l
    dec l
_wide:
    ld a, h
    ld (border_left + 2), a
    ld a, l
    ld (border_right + 2), a

    ld a, (blade_border)
    or a
    jr nz, flat_border
    ; Without a border
    ld a, (blade_rows)
    inc a
    ld b, a
    ld a, FLOOR
    sub c
    cp b
    jr nc, _rows
    ld b, a
_rows:
    ld iyl, b
    ld a, c
    call row_address
    pop de
    ld ix, blade_edges + 1          ; From the second row on
flat_row:
    exx
flat_left:
    ld a, (ix + 1)
    ld l, a
    ld h, COLUMN / 256
    ld b, (hl)                      ; B' = first byte
    ld h, SOLID_LEFT / 256
    ld c, (hl)                      ; C' = its pixels
flat_right:
    ld a, (ix + 3)
    ld l, a
    ld h, SOLID_RIGHT / 256
    ld e, (hl)                      ; E' = pixels of the last byte
    ld h, COLUMN / 256
    ld a, (hl)
    sub b
    ld d, a                         ; D' = bytes after the first one
    ld a, b
    exx
    or l
    ld l, a
    exx
    ld a, copy_one & 255
    sub d
    sub d
    exx
    ld c, a
    ld b, copy_one / 256
    push bc
    push hl
    exx
    ld a, d
    or a
    ld a, c
    jr z, _last
    exx
    ld b, a
    ld a, (hl)
    ld (de), a
    inc de
    or b
    ld (hl), a
    inc l
    exx
    dec d
    ld a, $FF
    jr z, _last
_middle:
    exx
    ld a, (hl)
    ld (de), a
    inc de
    ld (hl), $FF
    inc l
    exx
    dec d
    jr nz, _middle
    ld a, $FF
_last:
    and e
    exx
    ld b, a
    ld a, (hl)
    ld (de), a
    inc de
    or b
    ld (hl), a
    ld a, l
    or $1F
    ld l, a
    inc hl
    inc ix
    dec iyl
    jr nz, flat_row
    jp blade_done

flat_border:
    dec c                           ; The border above
    ld a, (blade_rows)
    add a, 3
    ld b, a
    ld a, FLOOR
    sub c
    cp b
    jr nc, _rows
    ld b, a
_rows:
    ld iyl, b
    ld iyh, 0                       ; Number of the row
    ld a, c
    call row_address
    pop de
    ld ix, blade_edges
border_row:
    exx
border_left:
    ld a, (ix)
    dec a
    ld l, a
    ld h, COLUMN / 256
    ld b, (hl)
    ld h, SOLID_LEFT / 256
    ld a, (hl)
    cpl
    ld c, a                         ; C' = pixels to keep in the first byte
border_right:
    ld a, (ix + 4)
    inc a
    ld l, a
    ld h, SOLID_RIGHT / 256
    ld a, (hl)
    cpl
    ld e, a                         ; E' = ... and in the last one
    ld h, COLUMN / 256
    ld a, (hl)
    sub b
    ld d, a
    ld a, b
    exx
    or l
    ld l, a
    exx
    ld a, copy_one & 255
    sub d
    sub d
    exx
    ld c, a
    ld b, copy_one / 256
    push bc
    push hl
    exx
    ld a, d
    or a
    ld a, c
    jr z, _last
    exx
    ld b, a
    ld a, (hl)
    ld (de), a
    inc de
    and b
    ld (hl), a
    inc l
    exx
    dec d
    ld a, 0
    jr z, _last
_middle:
    exx
    ld a, (hl)
    ld (de), a
    inc de
    ld (hl), 0
    inc l
    exx
    dec d
    jr nz, _middle
    xor a
_last:
    or e
    exx
    ld b, a
    ld a, (hl)
    ld (de), a
    inc de
    and b
    ld (hl), a
    ld a, l
    and $E0
    ld l, a
    ; The white line, except for the borders at the top and at the bottom
    ld a, iyh
    or a
    jr z, line_done
    ld b, a
    ld a, (blade_rows)
    add a, 2
    cp b
    jr z, line_done
    exx
line_left:
    ld a, (ix + 1)
    ld l, a
    ld h, COLUMN / 256
    ld b, (hl)
    ld h, SOLID_LEFT / 256
    ld c, (hl)
line_right:
    ld a, (ix + 3)
    ld l, a
    ld h, SOLID_RIGHT / 256
    ld e, (hl)
    ld h, COLUMN / 256
    ld a, (hl)
    sub b
    ld d, a
    ld a, b
    exx
    or l
    ld l, a
    exx
    ld a, c
    inc d
    dec d
    jr z, _last
_more:
    exx
    or (hl)
    ld (hl), a
    inc l
    exx
    ld a, $FF
    dec d
    jr nz, _more
_last:
    and e
    exx
    or (hl)
    ld (hl), a
line_done:
    ld a, l
    or $1F
    ld l, a
    inc hl
    inc ix
    inc iyh
    dec iyl
    jp nz, border_row
    jp blade_done
