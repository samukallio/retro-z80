; --- Caves -------------------------------------------------------------------
;
; A cave is a map of 16 x 15 tiles with 16 x 16 pixels each.  To get rid of the corners, it is
; first turned into a height for every eighth pixel: negative = water.  The middle of a tile always
; keeps its height, and the points in between are averages with some noise.  The coast is where
; the height between these points is 0.
;
; FIELD has one byte for every tile: 255 = rock, otherwise the distance to the last noise, for the
; hunters.  The row below the map is rock as well.

HEIGHT_COLUMNS:     equ 33
HEIGHT_ROWS:        equ 31
HEIGHTS:            equ LIGHT       ; Only while the cave is made.
HEIGHT_WATER:       equ -80
HEIGHT_TILE:        equ 32          ; Is added for each of 4 tiles around a point that is rock.

ROCK_CHANCE:        equ 104         ; Of 256, for a tile.  tools/caves.py makes the same caves.
ARENA_CHANCE:       equ 118

FIELD_ROCK:         equ 255
FIELD_FAR:          equ 254         ; Not reached yet.

; Make a new map in FIELD, for make_cave: random rocks, which are then smoothed once.  An arena is
; the same on all four sides.
grow_cave:
    ld hl, FIELD
_solid:
    ld (hl), FIELD_ROCK
    inc l
    jr nz, _solid
    ld l, $11
_tile:
    call _inside
    jr nc, _next
    ld a, (hunt)
    or a
    ld a, ROCK_CHANCE
    jr z, _random
    ; The tile in the upper left quarter.
    ld e, l
    bit 3, e
    jr z, _left
    ld a, e
    xor $0F
    ld e, a
_left:
    bit 7, e
    jr z, _upper
    ld a, e
    xor $F0
    sub $10
    ld e, a
_upper:
    ld d, h
    ld a, (de)
    ld (hl), a
    ld a, e
    cp l
    jr nz, _next
    ld a, ARENA_CHANCE
_random:
    ld e, a
    call random
    cp e
    jr c, _next
    ld (hl), FIELD_FAR
_next:
    inc l
    ld a, l
    cp $E0
    jr c, _tile
    ; A tile stays or becomes rock if there are at least 5 in the 3 x 3 tiles around it.
    ld l, $11
_smooth:
    call _inside
    jr nc, _done
    ld a, l
    sub 17
    ld l, a
    ld de, $0300                    ; E = rocks
_row:
    ld b, 3
_column:
    ld a, (hl)
    rra
    jr nc, _water
    inc e
_water:
    inc l
    djnz _column
    ld a, l
    add a, 13
    ld l, a
    dec d
    jr nz, _row
    sub 31
    ld l, a
    ld a, e
    cp 5
    ccf
    sbc a, a                        ; 0 or 255
    or FIELD_FAR
    inc h                           ; The result goes to the next page first.
    ld (hl), a
    dec h
_done:
    inc l
    ld a, l
    cp $E0
    jr c, _smooth
    ld l, $11
_copy:
    call _inside
    jr nc, _same
    inc h
    ld a, (hl)
    dec h
    ld (hl), a
_same:
    inc l
    ld a, l
    cp $E0
    jr c, _copy
    ret
_inside:
    ; Carry if the tile L is not at the left or right border.
    ld a, l
    inc a
    and $0F
    cp 2
    ccf
    ret

; Make the cave that grows from seed A.  Leaves everything dark in SHADOW.
make_cave:
    ld hl, (seed)
    push hl
    ld h, a
    ld l, $35
    ld (seed), hl
    call grow_cave
    ; Heights
    ld hl, HEIGHTS
    ld b, 0
_height_row:
    ld c, 0
_height:
    push hl
    call tile_height
    pop hl
    ld (hl), a
    inc hl
    inc c
    ld a, c
    cp HEIGHT_COLUMNS
    jr nz, _height
    inc b
    ld a, b
    cp HEIGHT_ROWS
    jr nz, _height_row
    pop hl
    ld (seed), hl

; Turn HEIGHTS into OUTLINE.
make_outline:
    ld hl, HEIGHTS
    ld de, SHADOW + MAP_TOP * 32
    ld b, HEIGHT_ROWS - 1
_row:
    push bc
    ld b, 32
_cell:
    push bc
    push de
    push hl
    call fill_cell
    pop hl
    pop de
    pop bc
    inc hl
    inc e
    djnz _cell
    inc hl
    inc d                           ; The next 8 rows.
    ld a, e
    sub 32
    ld e, a
    pop bc
    djnz _row
    ld a, (hunt)
    or a
    call nz, mirror_cave
    ; The inside is what is left after removing 2 pixels from every side.  First sideways.
    ld hl, SHADOW + MAP_TOP * 32
    ld de, OUTLINE + MAP_TOP * 32
    ld b, 256 - MAP_TOP
_sideways:
    push bc
    push de
    call shrink_row
    pop de
    ld h, d
    ld l, e
    push de
    call shrink_row
    pop de
    ld hl, 32
    add hl, de
    ld d, h
    ld e, l
    res 5, h                        ; From OUTLINE to SHADOW.
    pop bc
    djnz _sideways
    ; Then up and down.  The result replaces the rocks in SHADOW.
    ld de, SHADOW + (MAP_TOP + 2) * 32
    ld hl, OUTLINE + MAP_TOP * 32
_inside:
    push hl
    ld bc, 32
    ld a, (hl)
    rept 4
    add hl, bc
    and (hl)
    endm
    cpl
    ld b, a
    ld a, (de)
    and b
    ld (de), a
    pop hl
    inc hl
    inc de
    ld a, e                         ; Without the last 2 rows.
    cp $C0
    jr nz, _inside
    ld a, d
    cp (SHADOW + $1F00) / 256
    jr nz, _inside
    ld hl, SHADOW + MAP_TOP * 32
    ld de, OUTLINE + MAP_TOP * 32
    ld bc, $2000 - MAP_TOP * 32
    ldir
    ; The border has no gaps.
    ld hl, OUTLINE + MAP_TOP * 32
    ld b, 64
    call _solid
    ld hl, OUTLINE + 254 * 32
    ld b, 64
    call _solid
    ld hl, OUTLINE + MAP_TOP * 32
    ld b, 256 - MAP_TOP
_side:
    ld a, (hl)
    or $03
    ld (hl), a
    ld de, 31
    add hl, de
    ld a, (hl)
    or $C0
    ld (hl), a
    inc hl
    djnz _side
    jp clear_screen
_solid:
    ld (hl), $FF
    inc hl
    djnz _solid
    ret

; A = height of the point in row B, column C, in units of 8 pixels.  Keeps BC.
tile_height:
    ld d, HEIGHT_WATER
    call _row
    ld a, b
    or a
    jr z, _same
    dec b
    call _row
    inc b
    jr _noise
_same:
    call _row
_noise:
    ; The middle of a tile has an odd row and column.
    ld a, b
    and c
    rra
    ld a, d
    ret c
    call random
    and $3F
    sub $20
    add a, d
    ret
_row:
    ; The tiles on both sides of the point, in row B / 2.  The map ends after 15 rows.
    ld a, b
    srl a
    cp 15
    jr c, _in_map
    ld a, 14
_in_map:
    add a, a
    add a, a
    add a, a
    add a, a
    ld l, a
    ld h, FIELD / 256
    ld a, c
    srl a
    cp 16
    jr c, _right
    ld a, 15
_right:
    or l
    ld e, a
    ld a, c
    or a
    jr z, _left
    dec a
_left:
    srl a
    or l
    ld l, a
    call _tile
    ld l, e
_tile:
    bit 0, (hl)                     ; FIELD_ROCK is odd, and FIELD_FAR is not.
    ret z
    ld a, d
    add a, HEIGHT_TILE
    ld d, a
    ret

; Draw 8 x 8 pixels at DE.  HL = height of the upper left corner.
fill_cell:
    ld a, (hl)
    inc hl
    ld b, (hl)
    push de
    ld de, HEIGHT_COLUMNS - 1
    add hl, de
    pop de
    ld c, (hl)
    inc hl
    ld l, (hl)
    ld h, a                         ; H, B, C, L = the corners.
    ; If they agree, all of it is the same.
    xor b
    ld a, h
    jp m, _mixed
    xor c
    ld a, h
    jp m, _mixed
    xor l
    jp m, _mixed
    ld a, h
    cpl
    rla
    sbc a, a
    ld b, 8
_same:
    ld (de), a
    ex de, hl
    ld de, 32
    add hl, de
    ex de, hl
    djnz _same
    ret
_mixed:
    push de
    ; IX = height at the left end * 8, IY = at the right end, and how they change per row.
    push hl
    push bc
    ld a, h
    call _times8
    push hl
    pop ix
    pop bc
    push bc
    ld a, b
    call _times8
    push hl
    pop iy
    pop bc                          ; B, C = upper right, lower left.
    pop hl                          ; H, L = upper left, lower right.
    ld a, c
    ld c, h
    push bc
    push hl
    call _difference                ; A - C
    pop hl
    pop bc
    push de
    ld a, l
    ld c, b
    call _difference
    push de
    exx
    pop de                          ; DE' = right
    pop bc                          ; BC' = left
    pop hl                          ; HL' = pixels
    exx
    ld a, 8
_row:
    push af
    push iy
    pop hl
    push ix
    pop de
    or a
    sbc hl, de
    ex de, hl                       ; DE = change per pixel, HL = height, both * 8.
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, 8
_pixel:
    ld a, h
    rla
    rr c
    add hl, de
    djnz _pixel
    ld a, c
    cpl
    exx
    ld (hl), a
    push de
    ld de, 32
    add hl, de
    pop de
    add ix, bc
    add iy, de
    exx
    pop af
    dec a
    jr nz, _row
    ret
_times8:
    ld l, a
    rla
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    ret
_difference:
    ; DE = A - C, both with a sign.
    ld l, a
    rla
    sbc a, a
    ld h, a
    ld e, c
    ld a, c
    rla
    sbc a, a
    ld d, a
    or a
    sbc hl, de
    ex de, hl
    ret

; Copy the row at HL to DE without the pixels at the edges of rocks, to the left and right.  The
; pixels outside of the screen count as water.
shrink_row:
    ld c, 0                         ; Last byte
    ld b, 32
_byte:
    ld a, c
    rla                             ; Its last pixel
    ld c, (hl)
    ld a, c
    rla
    and c
    ld (de), a
    inc hl
    ld a, b
    dec a
    jr z, _last
    ld a, (hl)
_last:
    rra                             ; The first pixel of the next byte
    ld a, c
    rra
    ex de, hl
    and (hl)
    ld (hl), a
    ex de, hl
    inc de
    djnz _byte
    ret

; Copy the upper left quarter of the rocks in SHADOW to the other three.
mirror_cave:
    ld hl, SHADOW + MAP_TOP * 32
    ld de, SHADOW + 255 * 32
    ld b, (256 - MAP_TOP) / 2
_row:
    push bc
    push de
    push hl
    ld a, l
    add a, 31
    ld e, a
    ld d, h
    ld b, 16
_byte:
    ld a, (hl)
    ld c, 1
_bit:
    rra
    rl c
    jr nc, _bit
    ex de, hl
    ld (hl), c
    ex de, hl
    inc l
    dec e
    djnz _byte
    pop hl
    pop de
    push de
    ld bc, 32
    ldir
    pop de
    ex de, hl
    ld bc, -32
    add hl, bc
    ex de, hl
    pop bc
    djnz _row
    ret

; --- Noise -------------------------------------------------------------------

; L = address in FIELD of the tile at row B, column C.
tile_at:
    ld a, b
    sub MAP_TOP
    and $F0
    ld l, a
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and $0F
    or l
    ld l, a
    ld h, FIELD / 256
    ret

; Something at row B, column C can be heard: calculate the way there from all tiles.  This takes
; a few frames, see flood.
noise_at:
    call tile_at
    call _open
    jr z, _start
    ; The coast is in the tile of the rock.  Try the nearest neighbours.
    ld d, l
    ld e, 1
    bit 3, c
    jr nz, _right
    ld e, -1
_right:
    ld a, l
    add a, e
    ld l, a
    call _open
    jr z, _start
    ld l, d
    ld e, 16
    ld a, b
    bit 3, a
    jr nz, _down
    ld e, -16
_down:
    ld a, l
    add a, e
    ld l, a
    call _open
    ret nz
_start:
    ld a, l
    ld (noise_tile), a
    ld hl, $0100
    ld (field_head), hl             ; The tail is 1.
    ret
_open:
    ld a, (hl)
    inc a
    jr z, _closed
    xor a
    ret
_closed:
    inc a
    ret

FLOOD_TILES:        equ 24          ; Per frame.

; Go on with the distances.
flood:
    ld hl, (field_head)
    ld a, l
    cp h
    ret z
    ld a, COST_FLOOD
    call spend
    ld hl, noise_tile
    ld a, (hl)
    or a
    jr z, _go_on
    ; Start with the last noise.  There is rock around the map, so that this is never tile 0.
    ld (hl), 0
    ld c, a
    ld hl, FIELD
    ld b, 240
_tile:
    ld a, (hl)
    inc a                           ; FIELD_ROCK
    jr z, _rock
    ld (hl), FIELD_FAR
_rock:
    inc l
    djnz _tile
    ld l, c
    ld (hl), 0
    ld a, c
    ld (FIELD_QUEUE), a
    ret
_go_on:
    ld b, FLOOD_TILES
_next:
    ld hl, (field_head)
    ld a, l
    cp h
    ret z
    inc a
    ld (field_head), a
    ld h, FIELD_QUEUE / 256
    ld e, (hl)
    ld d, FIELD / 256
    ld a, (de)
    inc a
    ld c, a                         ; Distance of its neighbours.
    ld a, e
    sub 16
    call _reach
    ld a, e
    add a, 16
    call _reach
    ld a, e
    and 15
    jr z, _no_left
    ld a, e
    dec a
    call _reach
_no_left:
    ld a, e
    inc a
    and 15
    jr z, _no_right
    ld a, e
    inc a
    call _reach
_no_right:
    djnz _next
    ret
_reach:
    ld h, FIELD / 256
    ld l, a
    ld a, (hl)
    cp FIELD_FAR
    ret nz
    ld (hl), c
    ld a, l
    ld hl, (field_head)
    ld l, h
    ld h, FIELD_QUEUE / 256
    ld (hl), a
    ld hl, field_tail
    inc (hl)
    ret
