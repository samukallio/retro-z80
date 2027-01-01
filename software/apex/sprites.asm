; --- Sprites -----------------------------------------------------------------
;
; The cars and everything next to the road are drawn again in every second frame, like the edges
; of the road.  They are not in SHADOW, and have a list of their own.  It is executed after the
; list for the road in every frame, because that writes to the same places.  All of them are
; black rectangles with a picture in it, so the order from the back to the front is enough.
;
; The list grows downwards from SPRITES_END, where the finished one of the player's car begins.
; The nearest sprite comes first, and is executed last.


; Pictures, see tools/art.py.
KIND_CAR:           equ 0 * SIZES
KIND_TRUCK:         equ 1 * SIZES
KIND_TREE:          equ 2 * SIZES
KIND_POST:          equ 3 * SIZES
KIND_LEFT:          equ 4 * SIZES
KIND_RIGHT:         equ 5 * SIZES

; Forget all sprites.
clear_sprites:
    ld hl, boxes
    ld bc, IDS * 4 * 256 + $FF
_box:
    ld (hl), c
    inc hl
    djnz _box
    xor a
    ld (object_count), a
    ld hl, SPRITES_END
    ld (LIST_END + 1), hl
    ret

; Add an object.  A = half of the width of the road there, C = kind, DE = middle of the picture,
; L = its last row, H = number, which has to be the same in every frame.  Keeps the list sorted by
; A, because the nearest one is the first.
add_object:
    ld (new_object), a
    ld a, c
    ld (new_object + 1), a
    ld (new_object + 2), de
    ld (new_object + 4), hl
    ld hl, object_count
    ld a, (hl)
    cp OBJECTS
    ret nc
    inc (hl)
    ld b, a
    add a, a
    ld c, a
    add a, b
    add a, a
    ld e, a
    ld d, objects / 256
    push de
    ld hl, new_object
    push bc
    ld bc, OBJECT_SIZE
    ldir
    pop bc
    ; The order: width and number of every object
    ld a, c
    ld hl, order
    call add_hl_a
    pop de
    ld a, (new_object)
    ld d, a
    inc b
    jr _enter
_compare:
    dec hl
    ld c, (hl)
    dec hl
    ld a, (hl)
    cp d
    jr nc, _insert
    ; The new one is nearer: move the other one to the back.
    inc hl
    inc hl
    ld (hl), a
    inc hl
    ld (hl), c
    dec hl
    dec hl
    dec hl
_enter:
    djnz _compare
    jr _store
_insert:
    inc hl
    inc hl
_store:
    ld (hl), d
    inc hl
    ld (hl), e
    ret

; Make the list for all objects.  The old one must not be in use any more.
draw_sprites:
    ld hl, boxes
    ld de, old_boxes
    ld bc, IDS * 4
    ldir
    ld hl, boxes
    ld bc, IDS * 4 * 256 + $FF
_none:
    ld (hl), c
    inc hl
    djnz _none
    ld (sp_save), sp
    ld sp, SPRITES_END
    ld hl, order
    ld (object), hl
    ld a, (object_count)
    or a
    jp z, _finished
_object:
    ld (objects_left), a
    inc hl
    ld e, (hl)
    ld d, objects / 256
    push de
    pop iy
    ld a, (iy + 5)
    ld (object_side), a
    ; Size of the picture
    ld a, (iy + 0)
    ld hl, size_limits
    ld c, (iy + 1)
_size:
    cp (hl)
    jr nc, _found
    inc hl
    inc c
    jr _size
_found:
    ld b, 0
    ld hl, ART_TABLE
    add hl, bc
    add hl, bc
    add hl, bc
    add hl, bc
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (source), de
    ld b, (hl)                      ; Width
    inc hl
    ld c, (hl)                      ; Height
    ; First pixel
    ld a, b
    srl a
    ld e, a
    ld d, 0
    ld l, (iy + 2)
    ld h, (iy + 3)
    or a
    sbc hl, de
    ld a, l
    or 1                            ; There are only tables for odd numbers.
    and 7
    ld e, a
    rra
    add a, SHIFTS / 256
    ld (_table + 1), a
    ld a, $FF
_mask:
    add a, a
    dec e
    jr nz, _mask
    ld (shift_mask), a
    ; HL = first column
    sra h
    rr l
    sra h
    rr l
    sra h
    rr l
    ld a, h
    or a
    jr z, _right
    inc a
    jp nz, _next                    ; More than 256 pixels to the left
_right:
    ld a, b
    add a, 7
    rrca
    rrca
    rrca
    and $1F
    ld (width), a
    ld b, l
    add a, b
    ld d, a                         ; Last column, from -32 to 63
    ; Rows.  If the last one is below the screen, its number is small again.
    ld a, (iy + 4)
    inc a
    sub c
    cp FIRST_ROW
    jp c, _next
    ld e, a                         ; First row
    neg
    cp c
    jr nc, _inside
    ld c, a
_inside:
    ld a, c
    ld (rows), a
    ; The space that is left: up to 24 bytes for every row
    ld hl, 0
    add hl, sp
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    add a, LIST_END / 256 + 1
    cp h
    jp nc, _next
    ; Address on the screen
    ld a, e
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or VRAM / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ; What is visible?  The picture with its N bytes takes the columns B to D = B + N.
    ld a, b
    or a
    jp m, _cut_left
    cp 32
    jp nc, _next
    ld a, d
    cp 32
    jr nc, _cut_right
    ld a, (width)
    ld c, a
    srl a                           ; Number of whole words
    ld (_words + 2), a
    ld iy, _even                    ; What follows them
    bit 0, c
    jr z, _start_normal
    ld iy, _odd
_start_normal:
    ld ix, _from_start
    jr _visible

_cut_left:
    neg
    ld c, a                         ; Bytes that are not visible
    dec a
    ld (_from_left + 2), a
    ld a, (width)
    inc a
    sub c                           ; Those that are
    jp c, _next
    cp 2
    jp c, _next
    ld b, 0
    rra
    ld iy, _even
    jr c, _odd_number
    dec a
    ld iy, _odd
_odd_number:
    ld (_words + 2), a
    ld ix, _from_left
    jr _visible

_cut_right:
    ld a, 32
    sub b
    and $FE
    jp z, _next
    ld c, a
    ld a, (width)
    sub c
    ld (_cut + 2), a
    ld a, c
    add a, b
    dec a
    ld d, a
    ld a, c
    rra
    ld (_words + 2), a
    ld iy, _cut
    ld ix, _from_start

_visible:
    ld (_begin + 1), ix
    ld (_end + 1), iy
    ; Remember this place.
    push hl
    push de
    ld hl, (object_side)            ; Number, see above.
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, boxes
    add hl, de
    pop de
    ld (hl), b
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld a, (rows)
    add a, e
    dec a
    ld (hl), a
    pop hl
    ld a, l
    or b
    exx
    ld l, a
    exx
    ld a, h
    exx
    ld h, a
    ld b, $22
    ld e, $21
    exx
    ld a, (_words + 2)
    or a
    ld hl, _end
    jr z, _first
    ld hl, _word
_first:
    ld (_start + 1), hl
    add a, a                        ; The words move the address, and _even goes back by 1.
    neg
    add a, 32
    ld (_step + 1), a
    ld a, (shift_mask)
    ld ixl, a
    cpl
    ld (_rest_even + 1), a
    ld (_rest_odd + 1), a
    ld a, (rows)
    ld iyh, a
    ld de, (source)
_table:
    ld h, SHIFTS / 256
_begin:
    jp _from_start
_from_left:
    ; Skip some bytes, but the last one of them is needed.
    ld a, e
    add a, 0
    ld e, a
    jr nc, _no_carry
    inc d
_no_carry:
    ld a, (de)
    inc de
    ld l, a
    ld b, (hl)
    jp _words
_from_start:
    ld b, 0
_words:
    ld ixh, 0
_start:
    jp _word
_word:
    ; Every byte of the picture is rotated with a table, and mixed with the one before it.
    rept 2
    ld a, (de)
    inc de
    ld l, a
    ld a, (hl)
    ld c, a
    xor b
    and ixl
    xor b
    ld b, c
    exx
    ld d, c
    ld c, a
    exx
    endm
    exx
    push hl
    push bc
    push de
    inc l
    inc l
    exx
    dec ixh
    jp nz, _word
_end:
    jp _even
_cut:
    ; The rest is outside of the screen.
    ld a, e
    add a, 0
    ld e, a
    jr nc, _no_carry2
    inc d
_no_carry2:
    exx
    dec l                           ; It may already be in the next page, without a carry.
    ld a, (_step + 1)
    inc a
    jp _add
_even:
    ; One more byte.  The one before it is written again.
    ld a, b
_rest_even:
    and 0
    exx
    ld d, c
    ld c, a
    dec l
    push hl
    push bc
    push de
    inc l
    jp _step
_odd:
    ; Two more bytes
    ld a, (de)
    inc de
    ld l, a
    ld a, (hl)
    ld c, a
    xor b
    and ixl
    xor b
    ld b, c
    exx
    ld d, a
    exx
    ld a, b
_rest_odd:
    and 0
    exx
    ld c, a
    push hl
    push bc
    push de
_step:
    ld a, 0
_add:
    add a, l
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    exx
    dec iyh
    jp nz, _begin
_next:
    ld hl, (object)
    inc hl
    inc hl
    ld (object), hl
    ld a, (objects_left)
    dec a
    jp nz, _object
_finished:
    ld hl, 0
    add hl, sp
    ld (LIST_END + 1), hl           ; The list for the road jumps here.
    ld sp, (sp_save)
    ret

; Smallest width of the road for every size of the pictures
size_limits:
    db 78, 60, 44, 31, 21, 12, 0

; Restore what was behind the sprites, where they are not any more.  Adds to the list, like
; everything in road.asm.
erase_sprites:
    pop hl
    ld (draw_return), hl
    ld ix, old_boxes
    ld a, IDS
_box:
    ld (objects_left), a
    ld iy, _loaded
    jp load_box
_loaded:
    ld a, d
    inc a
    jr z, _next
    ld a, (ix + boxes - old_boxes)
    inc a
    ld iy, _next
    jp z, rectangle
    ; Above the new place
    ld a, (ix + boxes - old_boxes + 1)
    cp b
    jr z, _below
    jr c, _below
    dec a
    cp c
    jr nc, _above
    ld c, a
_above:
    ld iy, _below
    jp rectangle
_below:
    ld a, (ix + boxes - old_boxes + 3)
    cp c
    jr nc, _left
    inc a
    cp b
    jr c, _under
    ld b, a
_under:
    ld iy, _left
    jp rectangle
_left:
    ld a, (ix + boxes - old_boxes)
    cp d
    jr z, _right
    jr c, _right
    dec a
    cp e
    jr nc, _beside
    ld e, a
_beside:
    ld iy, _right
    jp rectangle
_right:
    ld a, (ix + boxes - old_boxes + 2)
    cp e
    jr nc, _next
    inc a
    cp d
    jr c, _last
    ld d, a
_last:
    ld iy, _next
    jp rectangle
_next:
    ld de, 4
    add ix, de
    ld a, (objects_left)
    dec a
    jr nz, _box
    ld hl, (draw_return)
    jp (hl)

; Put the rows B to C, columns D to E of SHADOW into the list, and continue with load_box.
rectangle:
    check_space
    ld a, e
    sub d
    inc a
    bit 0, a
    jr z, _even
    ; Only whole words
    inc a
    ld e, a
    ld a, d
    or a
    jr z, _first
    dec d
_first:
    ld a, e
_even:
    rra
    ld (_width + 1), a
    ld a, c
    sub b
    inc a
    ld (rows), a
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
    or d
    ld l, a
    ld b, $22
    ld e, $21
_row:
    ld (row_start), hl
_width:
    ld a, 0
_word:
    ld d, (hl)
    inc l
    ld c, (hl)
    dec l
    set 7, h
    push hl
    push bc
    push de
    res 7, h
    inc l
    inc l
    dec a
    jr nz, _word
    ld hl, (row_start)
    ld de, 32
    add hl, de
    ld e, $21
    ld a, (rows)
    dec a
    ld (rows), a
    jr nz, _row
; B to C = rows and D to E = columns of the box IX.
load_box:
    ld d, (ix + 0)
    ld b, (ix + 1)
    ld e, (ix + 2)
    ld c, (ix + 3)
    jp (iy)

; --- The car of the player ---------------------------------------------------

PLAYER_ROW:         equ 223         ; First row
PLAYER_ROWS:        equ 29
PLAYER_COLUMN:      equ 13

; Make the last part of the list for sprites: the player's car.  A = 0 for straight on, 1 for a
; curve to the left, 2 for the right, and bit 7 moves it up by one pixel.  Only needed if this changes.
draw_player:
    ld (player_shown), a
    ld (sp_save), sp
    ld sp, LIST_TOP
    ld hl, $C9 * 256                ; NOP, RET
    push hl
    ld hl, VRAM + PLAYER_ROW * 32 + PLAYER_COLUMN
    add a, a
    jr nc, _row_known
    ld hl, VRAM + PLAYER_ROW * 32 - 32 + PLAYER_COLUMN
_row_known:
    exx
    ld b, $22
    ld e, $21
    exx
    ld de, PLAYER_PICTURES
    srl a                           ; 0 to 2
    jr z, _shape
    ld de, PLAYER_PICTURES + PLAYER_ROWS * 6
    dec a
    jr z, _shape
    ld de, PLAYER_PICTURES + PLAYER_ROWS * 12
_shape:
    ld c, PLAYER_ROWS
_row:
    ld b, 3
_word:
    ld a, (de)
    inc de
    exx
    ld d, a
    exx
    ld a, (de)
    inc de
    exx
    ld c, a
    exx
    push hl
    exx
    push bc
    push de
    exx
    inc l
    inc l
    djnz _word
    ld a, l
    add a, 26
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    dec c
    jr nz, _row
    ld sp, (sp_save)
    ret

; --- The sky -----------------------------------------------------------------

SKY_TOP:            equ 148 - SKY_ROWS

; Restore the sky in row E.  The hills at the horizon are shifted by sky_x pixels, a multiple
; of 4, plus 3.
; Adds to the list, and returns to IY.
sky_row:
    check_space
    ld a, e
    ld (row), a
    ld a, STYLE_NONE
    ld d, P_STYLE
    ld (de), a
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    inc d
    ld a, (de)
    ld h, a
    ld (row_start), hl
    ld a, e
    sub SKY_TOP
    jr c, _empty
    cp SKY_ROWS
    jr nc, _empty
    ; Address of the row in the picture
    exx
    rrca
    rrca
    rrca
    ld e, a
    and $1F
    ld d, a
    ld a, e
    and $E0
    ld e, a
    ld hl, SKYLINE
    add hl, de
    ex de, hl                       ; DE' = start of the row.  It is not in two pages.
    exx
    ld a, (sky_x)
    ld b, a
    rrca
    rrca
    rrca
    and $1F
    ld c, a                         ; First column in the picture
    ld a, b
    and 7
    ld b, a
    ld a, 8
    sub b
    ld b, a                         ; Bits that are rotated
    rra
    add a, SHIFTS / 256
    exx
    ld h, a
    exx
    ld a, $FF
_mask:
    add a, a
    djnz _mask
    exx
    ld b, a                         ; Mask of the bits that come from the next byte
    ld a, e
    ld (_row_low + 1), a
    exx
    ld b, 33
    jr _enter
_byte:
    ; A = the next byte, rotated.  C' = the one before it.
    ld (hl), a
    inc l
_enter:
    ld a, c
    inc c
    and $1F
    exx
_row_low:
    or 0
    ld e, a
    ld a, (de)
    ld l, a
    ld a, (hl)
    ld l, a
    xor c
    and b
    xor c
    ld c, l
    exx
    djnz _byte
    jr _list
_empty:
    ld b, 32
    xor a
_zero:
    ld (hl), a
    inc l
    djnz _zero
_list:
    exx
    ld b, $22
    ld e, $21
    exx
    ld hl, (row_start)
    ld a, 16
    jp list_words

; Move the hills at the horizon a little, a few rows in every frame.  Adds to the list.
move_sky:
    pop hl
    ld (draw_return), hl
    ld a, (sky_line)
    or a
    jr nz, _busy
    ld hl, sky_curve
    ld a, (hl)
    ld (hl), 0
    or a
    jr z, _done
    ; Only 4 pixels at a time, because the rows do not move together.
    rla
    ccf
    sbc a, a
    add a, a
    inc a
    add a, a
    add a, a                        ; -4 in a curve to the right, and 4 to the left
    ld hl, sky_x
    add a, (hl)
    ld (hl), a
    ld a, SKY_ROWS
_busy:
    ld b, 4
_next:
    ld (sky_line), a
    add a, SKY_TOP - 1
    ld e, a
    ld a, (top_row)
    dec a
    cp e
    jr c, _hidden
    ld a, b
    ld (objects_left), a
    ld iy, _written
    jp sky_row
_written:
    ld a, (objects_left)
    ld b, a
_hidden:
    ld a, (sky_line)
    dec a
    jr z, _last
    djnz _next
_last:
    ld (sky_line), a
_done:
    ld hl, (draw_return)
    jp (hl)
