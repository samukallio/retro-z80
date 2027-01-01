; --- Start -------------------------------------------------------------------
;
; This is only needed once, and is overwritten by the pictures afterwards.

boot:
    ; Silence the timer, and select square waves.
    xor a
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, LIST - SHADOW - 1
    ld (hl), 0
    ldir
    ld hl, expand_art
    ld de, EXPAND
    ld bc, expand_art_end - expand_art
    ldir
    call make_shifts
    ; The hills at the horizon.  C = column.
    ld c, b
_hill:
    ld a, c
    add a, a
    call fold
    ld b, a
    ld a, c
    add a, a
    add a, a
    add a, c
    call fold
    srl a
    add a, b
    rrca
    rrca
    rrca
    rrca
    and 15                          ; 0 to 11 rows from the top
    cp SKY_ROWS
    jr c, _inside
    dec a
_inside:
    ld d, a
    call sky_pixel
    ld a, c
    add a, a
    xor d
    and 13
    ld a, d
    jr nz, _no_light
    add a, 3
    cp SKY_ROWS
    call c, sky_pixel
_no_light:
    inc c
    jr nz, _hill
    ; Width and height of the pictures
    ld hl, art_sizes
    ld de, ART_TABLE
    ld b, PICTURES
_size:
    inc de
    inc de
    ldi
    ldi
    inc bc
    inc bc
    djnz _size
    ld hl, art_data
    ld de, EXPAND + expand_art_end - expand_art
    ld bc, art_data_end - art_data
    ldir
    ld (source), de
    call make_tables
    ld a, $FF                       ; Not one of the pictures
    ld (player_shown), a
    ld a, 3
    ld (sky_x), a
    jp EXPAND

; A = distance of the signed number A from 0
fold:
    or a
    ret p
    neg
    ret

; Set the pixel in row A and column C of the hills.
sky_pixel:
    add a, a
    add a, a
    add a, a
    ld l, a
    ld h, SKYLINE / 256 / 4
    add hl, hl
    add hl, hl
    ld e, c
    jp set_pixel

; Tables for bytes that are rotated by 1, 3, 5 and 7 bits.
make_shifts:
    ld hl, SHIFTS
_byte:
    ld h, SHIFTS / 256
    ld a, l
    rlca
_table:
    ld (hl), a
    rlca
    rlca
    inc h
    bit 2, h
    jr z, _table
    inc l
    jr nz, _byte
    ret

make_tables:
    ; Distance of the lines, in 1/256 block.
    ld e, 0
_distance:
    ld a, HORIZON
    sub e
    ld c, a
    ld hl, HORIZON * 64 * 8
    call divide
    ld a, h
    ld d, P_ZLOW + 1
    ld (de), a
    dec d
    ld a, l
    ld (de), a
    inc e
    ld a, e
    cp LINES
    jr nz, _distance
    ld hl, P_ZLOW * 256
    ld de, group_table
_group:
    ld a, (hl)
    ld (de), a
    inc h
    inc e
    ld a, (hl)
    ld (de), a
    dec h
    inc e
    ld a, l
    add a, 4
    ld l, a
    cp LINES
    jr nz, _group
    ; Styles: pairs of a number of lines and a style, for every table.
    ld hl, look_runs
    ld d, P_LOOKS
_look:
    ld e, 0
_run:
    ld b, (hl)
    inc hl
    ld a, (hl)
    inc hl
_same:
    ld (de), a
    inc e
    djnz _same
    ld a, e
    cp LINES
    jr nz, _run
    inc d
    ld a, d
    cp P_MARKER + 1
    jr nz, _look
    ; Rows
    ld e, TOP_ROW
_row:
    ld a, e
    rrca
    rrca
    rrca
    ld c, a
    and $E0
    ld d, P_ROWLOW
    ld (de), a
    ld a, c
    and $1F
    or SHADOW / 256
    inc d
    ld (de), a
    ld a, e
    and 1
    add a, P_EDGES
    inc d
    ld (de), a
    xor a
    ld d, P_DASH
    ld a, $1F                       ; None
    ld (de), a
    ld a, STYLE_NONE
    inc d
    ld (de), a                      ; STYLE_NONE
    inc e
    jr nz, _row
    ; The line in the middle: 1 to 4 pixels wide, in 8 positions.
    ld hl, P_DASHES * 256
    ld de, 1
_width:
    push de
    push hl
    ld b, 8
_position:
    ld (hl), e
    inc l
    ld (hl), d
    ld a, l
    add a, 31
    ld l, a
    sla e
    rl d
    djnz _position
    pop hl
    inc l
    inc l
    pop de
    sla e
    inc e
    bit 4, e
    jr z, _width
    ld hl, P_WIDTH * 256 + TOP_ROW
_row_width:
    ld a, l
    sub 255 - HORIZON
    jr nc, _positive
    xor a
_positive:
    rlca
    rlca
    rlca
    and 3
    add a, a
    ld (hl), a
    inc l
    jr nz, _row_width
    ; Ground, and 32 bytes after it the road.  Bit 0 is the row.
    ld hl, row_bytes
    ld de, P_WIDTH * 256
_ground:
    ld a, (hl)
    ld (de), a
    inc hl
    set 5, e
    ld a, (hl)
    ld (de), a
    inc hl
    res 5, e
    inc e
    ld a, e
    cp STYLE_MARKER + 2
    jr nz, _ground
    ; Edges.  The address has the bits 0000 00ER PPPS SSSB: edge, row, position, style and byte.
    ld hl, P_EDGES * 256
_edge:
    ld a, l
    rra
    and 15
    ld e, a
    ld d, 0
    ld ix, edge_widths
    add ix, de
    ld b, (ix + 0)
    add a, a
    bit 0, h                        ; P_EDGES is odd.
    jr nz, _even
    inc a
_even:
    add a, a
    ld e, a
    ld ix, row_bytes
    add ix, de
    ld d, (ix + 0)                  ; Ground
    ld e, (ix + 1)                  ; Road
    ld a, l
    rlca
    rlca
    rlca
    and 7
    ld c, a                         ; First pixel of the right edge
    ld a, h
    inc a
    and 2
    ld a, c
    jr z, _left
    ld a, d
    ld d, e
    ld e, a
    jr _first
_left:
    add a, 8
    sub b
    ld c, a                         ; The left one starts 8 pixels later, and ends there.
_first:
    bit 0, l
    jr z, _first_byte
    ld a, c
    sub 8
    ld c, a
_first_byte:
    ld ixl, 8
_pixel:
    ; D = pattern on the left, E = on the right, and the edge between them is white.
    ld a, c
    dec c
    rrc e
    rrc d
    dec a
    jp p, _put
    add a, b
    jr c, _put
    ld a, e
    rlca
_put:
    rr (hl)
    dec ixl
    jr nz, _pixel
    inc l
    jr nz, _edge
    inc h
    ld a, h
    cp P_EDGES + 4
    jr nz, _edge
    ret

; Number of lines and style, for the lines from the front to the back.
look_runs:
    ; Dark ground with and without a line in the middle, and bright ground without and with
    ; it.  The order is that of block & 3.
    db 11, 1, 28, 3, 29, 5, 19, 7, 21, 6
    db 11, 0, 28, 2, 29, 4, 40, 6
    db 11, 8, 13, 10, 14, 12, 13, 14, 13, 16, 14, 18, 13, 20, 17, 6
    db 11, 9, 13, 11, 14, 13, 13, 15, 13, 17, 14, 19, 9, 21, 4, 20, 17, 6
    db 92, STYLE_MARKER, 16, STYLE_FAR

; For every style, the width of the edge ...
edge_widths:
    db 4, 3, 2, 1, 8, 7, 6, 5, 4, 3, 2, 4
; ... and the ground and the road, in even and odd rows.
row_bytes:
    db 0, 0, 0, 0
    db 0, 0, 0, 0
    db 0, 0, 0, 0
    db 0, 0, 0, 0
    db $11, 0, $44, 0
    db $11, 0, $44, 0
    db $11, 0, $44, 0
    db $11, 0, $44, 0
    db $11, 0, $44, 0
    db 0, 0, $44, 0
    db 0, 0, $44, 0
    db 0, $55, 0, $AA

; Make the whole pictures from their left halves, and start the game.  This runs at EXPAND, where the
; halves follow, because the pictures come to the place of everything here.
EXPAND:             equ LIST
MOVE:               equ EXPAND - expand_art
PICTURES:           equ 6 * SIZES + 3

expand_art:
    ld ix, ART_TABLE + PICTURES * 4 - 4
    ld hl, PAGES
    ld b, PICTURES
_picture:
    push bc
    ld a, (ix + 3)
    ld c, a                         ; Bit 7 = whole, bit 6 = mirrored
    and $3F
    ld (ix + 3), a
    ld b, a
    ld d, (ix + 2)                  ; Width of the data
    bit 7, c
    jr nz, _whole
    srl d
_whole:
_row:
    push bc
    ; Copy the row, because it could be overwritten.
    push hl
    ld a, d
    add a, 7
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld b, 0
    ld hl, (source)
    or a
    sbc hl, bc
    ld (source), hl
    push de
    ld de, new_object
    ldir
    pop de
    pop hl
    ld a, (ix + 2)
    add a, 7
    rrca
    rrca
    rrca
    and $1F
    ld b, a
_clear:
    dec hl
    ld (hl), 0
    djnz _clear
    pop bc
    ld e, 0                         ; Pixel
_pixel:
    push hl
    ld hl, new_object
    call pixel_mask + MOVE
    and (hl)
    pop hl
    jr z, _black
    bit 6, c
    call z, set_pixel + MOVE
    ld a, c
    and $C0
    cp $80
    jr z, _black
    push de
    ld a, (ix + 2)
    dec a
    sub e
    ld e, a
    call set_pixel + MOVE
    pop de
_black:
    inc e
    ld a, e
    cp d
    jr nz, _pixel
    djnz _row
    ld (ix + 0), l
    ld (ix + 1), h
    ld bc, -4
    add ix, bc
    pop bc
    dec b
    jp nz, _picture + MOVE
    jp main

; HL = address and A = mask for the pixel E in the row HL.
pixel_mask:
    ld a, e
    rrca
    rrca
    rrca
    and $1F
    call add_hl_a
    ld a, e
    and 7
    push bc
    ld b, a
    inc b
    ld a, $80
_bit:
    rlca
    djnz _bit
    pop bc
    ret

set_pixel:
    push hl
    call pixel_mask + MOVE
    or (hl)
    ld (hl), a
    pop hl
    ret
expand_art_end:

