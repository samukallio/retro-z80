; --- Levels ------------------------------------------------------------------
;
; tools/gfx.py makes the levels from levels.txt.  Each of them consists of
;
;   vials (byte), place of the thief and the way out in pixels (2 bytes)
;   104 bytes with a bit for every cell, 1 = wall
;   areas: number, then the bit in the cells (byte), column, row, columns, rows
;   lamps: number, then state, column, row, and the node next to it (2 bytes)
;   things: number, then kind, column, row
;   guards: number, then type, key, node (2 bytes), direction, and the address of the route (word)

; Load the level at HL: make its map, and draw it into all three pictures.
load_level:
    push hl
    ; Everything that belongs to the last one.
    ld hl, LEVEL_VARS
    ld bc, GUARDS_END - LEVEL_VARS
    call clear_memory
    ld hl, lights
    ld bc, LIGHTS * L_SIZE + SPRITES * P_SIZE
    call clear_memory
    ld hl, LAMPS
    ld bc, LAMPS_MAX * LAMP_SIZE + THINGS_MAX * THING_SIZE
    call clear_memory
    ld hl, SAVED
    ld bc, 64 * SPRITES
    call clear_memory
    ld hl, EXTENTS
_extent:
    ld (hl), 255
    inc hl
    ld (hl), 0
    inc hl
    ld a, h
    cp SHADOW / 256
    jr nz, _extent
    ld hl, lights + L_PAGE
    ld de, L_SIZE
    ld b, LIGHTS
_light:
    ld (hl), EXTENTS / 256
    add hl, de
    djnz _light
    pop hl
    ld a, (hl)
    ld (vials), a
    inc hl
    ld a, (hl)
    ld (thief_x), a
    ld (exit_x), a
    inc hl
    ld a, (hl)
    ld (thief_y), a
    ld (exit_y), a
    inc hl
    ld a, 3
    ld (thief_dir), a
    ; Walls
    ld de, MAP
    ld b, CELL_ROWS * 4
_walls:
    ld c, (hl)
    inc hl
    push bc
    ld b, 8
_wall:
    xor a
    rr c
    jr nc, _open
    ld a, 1 << CELL_OPAQUE + 1 << CELL_SOLID
_open:
    ld (de), a
    inc de
    djnz _wall
    pop bc
    djnz _walls
    ; Areas
    ld a, (hl)
    inc hl
    or a
    jr z, _no_areas
    ld b, a
_area:
    push bc
    ld a, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    push de
    push af
    call cell_address
    pop af
    pop de
_area_row:
    push hl
    ld b, e
_area_cell:
    ld (hl), a
    inc hl
    djnz _area_cell
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _area_row
    pop hl
    pop bc
    djnz _area
_no_areas:
    push hl
    call draw_cells
    pop hl
    ; Lamps
    ld ix, LAMPS
    ld a, (hl)
    inc hl
    or a
    jr z, _no_lamps
    ld b, a
_lamp:
    push bc
    push ix
    pop de
    ld bc, 5
    ldir
    push hl
    ld b, (ix + LAMP_ROW)
    ld c, (ix + LAMP_COLUMN)
    ld a, (ix + LAMP_STATE)
    cp LAMP_STAR
    jr z, _star                     ; Its picture is a thing.
    push af
    call cell_address
    set CELL_SOLID, (hl)
    pop af
    add a, TILE_LAMP_LIT - LAMP_LIT
    call draw_tile
_star:
    pop hl
    ld bc, LAMP_SIZE
    add ix, bc
    pop bc
    djnz _lamp
_no_lamps:
    ; Things
    ld ix, THINGS
    ld a, (hl)
    inc hl
    or a
    jr z, _no_things
    ld b, a
_thing:
    push bc
    push ix
    pop de
    ld bc, 3
    ldir
    push hl
    call draw_thing
    pop hl
    ld bc, THING_SIZE
    add ix, bc
    pop bc
    djnz _thing
_no_things:
    ; The way out is where the thief begins.
    push hl
    ld a, (no_thief)
    or a
    jr nz, _no_exit
    ld a, (exit_x)
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    dec c
    ld a, (exit_y)
    rrca
    rrca
    rrca
    and $1F
    ld b, a
    dec b
    ld a, TILE_EXIT0
    call draw_four
_no_exit:
    call find_narrow
    pop hl
    ; Guards
    ld ix, guards
    ld a, (hl)
    inc hl
    or a
    jr z, _no_guards
    ld b, a
_guard:
    push bc
    ld a, (hl)
    inc hl
    ld (ix + G_TYPE), a
    ld a, (hl)
    inc hl
    ld (ix + G_KEY), a
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld a, c
    add a, a
    add a, a
    add a, a
    ld (ix + G_X), a
    ld a, b
    add a, a
    add a, a
    add a, a
    ld (ix + G_Y), a
    ld a, (hl)
    inc hl
    ld (ix + G_DIR), a
    ld (ix + G_AIM), a
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (ix + G_ROUTE), e
    ld (ix + G_ROUTE + 1), d
    ld (ix + G_START), e
    ld (ix + G_START + 1), d
    push hl
    call cell_address
    ld (ix + G_HOME), l
    ld (ix + G_HOME + 1), h
    pop hl
    ld bc, G_SIZE
    add ix, bc
    pop bc
    djnz _guard
_no_guards:
    ; All lamps
    ld hl, $0101
    ld (box), hl
    ld hl, 256 * (CELL_ROWS - 2) + CELL_COLUMNS - 2
    ld (box + 2), hl
    call lamp_lights
    ld hl, STATIC
    ld de, SHADOW
    ld bc, CELL_ROWS * 256
    ldir
    ret

; Set BC bytes at HL to 0.
clear_memory:
    ld d, h
    ld e, l
    inc de
    ld (hl), 0
    dec bc
    ldir
    ret

; HL = address in MAP of row B, column C.  Keeps the other registers except for A.
cell_address:
    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add a, c
    ld l, a
    ld a, h
    add a, MAP / 256
    ld h, a
    ret

; Find the nodes where no guard can stand, because one of the four cells around them is solid.
find_narrow:
    ld hl, MAP + 32
    ld b, 32 * (CELL_ROWS - 1) / 8
_eight:
    push bc
    ld b, 8
_node:
    res CELL_NARROW, (hl)
    ld a, (hl)
    dec hl
    or (hl)
    ld de, -32
    add hl, de
    or (hl)
    inc hl
    or (hl)
    ld de, 32
    add hl, de
    bit CELL_SOLID, a
    jr z, _wide
    set CELL_NARROW, (hl)
_wide:
    inc hl
    djnz _node
    pop bc
    djnz _eight
    ret

; --- Drawing it --------------------------------------------------------------

; Draw the walls and the floor into STATIC and LIT.
draw_cells:
    ld b, 0
_row:
    ld c, 0
_cell:
    push bc
    call cell_address
    bit CELL_OPAQUE, (hl)
    jr z, _floor
    call draw_wall
    jr _next
_floor:
    call floor_tile
    call draw_tile
_next:
    pop bc
    inc c
    ld a, c
    cp CELL_COLUMNS
    jr nz, _cell
    inc b
    ld a, b
    cp CELL_ROWS
    jr nz, _row
    ret

; A = tile of the empty floor at row B, column C.
floor_tile:
    call cell_address
    ld a, (hl)
    ld h, TILE_WATER
    add a, a                        ; CELL_WATER
    jr c, _found
    ld h, TILE_GRAVEL
    bit CELL_GRAVEL + 1, a
    jr nz, _found
    ld h, TILE_FLOOR
    ld a, b
    or c
    rra
    jr c, _found
    ld h, TILE_DOT
_found:
    ld a, h
    ret

; HL = picture of tile A.
tile_address:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, tile_data
    add hl, de
    ret

; Draw tile A on the floor at row B, column C: inverted in LIT, because it is black on white there.
draw_tile:
    call tile_address
    ld d, $FF
; Draw the 8 bytes at HL, which are changed by D in LIT.
draw_bytes:
    ex de, hl
    ld a, b
    add a, LIT / 256
    ld b, h                         ; B = change
    ld h, a
    ld l, c
    ld c, b
    ld b, 8
_row:
    ld a, (de)
    res 6, h                        ; STATIC
    ld (hl), a
    xor c
    set 6, h
    ld (hl), a
    inc de
    ld a, l
    add a, 32
    ld l, a
    djnz _row
    ret

; Tiles A to A + 3: upper left, upper right, lower left, lower right.
draw_four:
    push af
    push bc
    call draw_tile
    pop bc
    pop af
    inc a
    inc c
    push af
    push bc
    call draw_tile
    pop bc
    pop af
    inc a
    inc b
    dec c
    push af
    push bc
    call draw_tile
    pop bc
    pop af
    inc a
    inc c
    jr draw_tile

; Draw the wall at row B, column C.  It has a white line, and a black one around it, where there is floor beside it.
; HL = its address in MAP.
draw_wall:
    push bc
    push hl
    ld hl, tile_data + TILE_WALL * 8
    ld de, tile
    ld bc, 8
    ldir
    pop hl
    pop bc
    ; Above
    ld a, b
    or a
    jr z, _no_above
    ld de, -32
    add hl, de
    bit CELL_OPAQUE, (hl)
    jr nz, _wall_above
    xor a
    ld (tile), a
    dec a
    ld (tile + 1), a
_wall_above:
    ld de, 32
    add hl, de
_no_above:
    ld a, b
    cp CELL_ROWS - 1
    jr z, _no_below
    ld de, 32
    add hl, de
    bit CELL_OPAQUE, (hl)
    jr nz, _wall_below
    xor a
    ld (tile + 7), a
    dec a
    ld (tile + 6), a
_wall_below:
    ld de, -32
    add hl, de
_no_below:
    ld a, c
    or a
    jr z, _no_left
    dec hl
    bit CELL_OPAQUE, (hl)
    inc hl
    ld de, $02FE                    ; D = white, E = not black
    call z, _side
_no_left:
    ld a, c
    cp CELL_COLUMNS - 1
    jr z, _no_right
    inc hl
    bit CELL_OPAQUE, (hl)
    ld de, $407F
    call z, _side
_no_right:
    ld hl, tile
    ld d, 0
    jp draw_bytes
_side:
    push hl
    push bc
    ld hl, tile
    ld b, 8
_row:
    ld a, (hl)
    or d
    and e
    ld (hl), a
    inc hl
    djnz _row
    pop bc
    pop hl
    ; Corners stay black.
    push hl
    ld hl, tile
    ld a, (hl)
    cp d
    jr nz, _upper
    ld (hl), 0
_upper:
    ld hl, tile + 7
    ld a, (hl)
    cp d
    jr nz, _lower
    ld (hl), 0
_lower:
    pop hl
    ret

; Draw the thing at IX.
draw_thing:
    ld a, (ix + THING_KIND)
    ld b, (ix + THING_ROW)
    ld c, (ix + THING_COLUMN)
    cp THING_COIN
    ld h, TILE_COIN
    jr z, _one
    cp THING_KEY
    ld h, TILE_KEY
    jr z, _one
    cp THING_TREASURE
    ld h, TILE_TREASURE0
    jr z, _four
    cp THING_STAR
    ld h, TILE_STAR0
    jr z, _four
    cp THING_SHIP
    ld h, TILE_SHIP0
    jr z, _four
    ; A door is like a wall.
    call cell_address
    ld (hl), 1 << CELL_OPAQUE + 1 << CELL_SOLID
    ld hl, tile_data + TILE_DOOR * 8
    ld d, 0
    jp draw_bytes
_one:
    ld a, h
    jp draw_tile
_four:
    ld a, h
    jp draw_four

; --- Changes during the level ------------------------------------------------

; The thief takes the thing at IX.
take_thing:
    ld a, (ix + THING_KIND)
    ld (ix + THING_KIND), 0
    ld b, (ix + THING_ROW)
    ld c, (ix + THING_COLUMN)
    cp THING_TREASURE
    jr nc, _treasure
    push af
    call _floor
    pop af
    cp THING_KEY
    jr z, _key
    ld hl, coins
    inc (hl)
    rst sound
    db SFX_COIN
    ret
_key:
    ld a, 1
    ld (has_key), a
    rst sound
    db SFX_KEY
    ret
_treasure:
    push af
    call _floor
    inc c
    call _floor
    inc b
    call _floor
    dec c
    call _floor
    ld a, 1
    ld (has_treasure), a
    rst sound
    db SFX_TREASURE
    pop af
    cp THING_STAR
    ret nz
    ; The thief carries its light from now on.
    ld a, 1
    ld (thief_star), a
    ld ix, LAMPS
    ld de, LAMP_SIZE
_lamp:
    ld a, (ix + LAMP_STATE)
    cp LAMP_STAR
    jr z, _found
    add ix, de
    jr _lamp
_found:
    ld (ix + LAMP_STATE), 0
    jp relight
_floor:
    push bc
    call floor_tile
    call put_tile
    pop bc
    ret

; The thief opens all doors.
open_doors:
    ld ix, THINGS
    ld b, THINGS_MAX
_thing:
    push bc
    ld a, (ix + THING_KIND)
    cp THING_DOOR
    jr c, _next
    ld b, (ix + THING_ROW)
    ld c, (ix + THING_COLUMN)
    call cell_address
    ld (hl), 0
    push bc
    call floor_tile
    call draw_tile
    pop bc
_next:
    pop bc
    ld de, THING_SIZE
    add ix, de
    djnz _thing
    call find_narrow
    ; The light can go through them now.
    ld ix, THINGS
    ld b, THINGS_MAX
_light:
    push bc
    ld a, (ix + THING_KIND)
    cp THING_DOOR
    jr c, _no_door
    ld (ix + THING_KIND), 0
    push ix
    call z, relight                 ; LAMP_COLUMN = THING_COLUMN
    pop ix
_no_door:
    pop bc
    ld de, THING_SIZE
    add ix, de
    djnz _light
    rst sound
    db SFX_DOOR
    ret
