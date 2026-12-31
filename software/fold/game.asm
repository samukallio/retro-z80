; --- The page ----------------------------------------------------------------

; Read level A: fill CELLS and the variables, and draw the page and the text into SHADOW.
; A level contains its name, a hint, and LEVEL_SIZE bytes: number of folds at the same time,
; largest number of rows, par, X and row of the start, and 4 bits for every cell.
load_level:
    call find_level
    push hl
    ; Text above the hint.
    ld hl, TEXT1
    call clear_text
    ld hl, TEXT2
    call clear_text
    ld hl, TEXT3
    call clear_text
    pop hl
    xor a
    ld (text_xor), a
    ld (message), a
    ld de, TEXT1 + 4
    call draw_text
    ld (hint), hl
    ld de, TEXT3 + 1
    call draw_text
    call read_level
    jr draw_page

; HL = level A.
find_level:
    ld l, a
    ld h, 0
    add hl, hl
    ld de, level_table
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Set everything to the start of the level, without drawing it.  HL = data after the texts.
read_level:
    ld de, folds_free
    ld bc, 3
    ldir
    ld de, start_x
    ldi
    ldi
    ; Cells.
    ld de, CELLS
    ld b, ROWS * 8
    ld c, 0
_cell:
    ld a, (hl)
    and 15
    ld (de), a
    call _count
    inc e
    ld a, (hl)
    inc hl
    rrca
    rrca
    rrca
    rrca
    and 15
    ld (de), a
    call _count
    inc e
    djnz _cell
    ld a, c
    ld (keys_left), a
    ld a, CELL_SOLID
    ld b, 16
_ceiling:
    ld (de), a
    inc e
    djnz _ceiling
    ld b, 15
    xor a
_below:
    ld (de), a
    inc e
    djnz _below
    inc a
    ld (de), a
    ; All of the page is visible.
    xor a
    ld (fold_depth), a
    ld (folds_made), a
    ld (folds_count), a
    ld (band_size), a
    ld (band_gap), a
    ld a, ROWS
    ld (visible), a
    ld hl, VMAP
    ld (hl), MAP_CEILING
    inc l
    ld b, ROWS
_row:
    ld a, ROWS
    sub b
    add a, a
    add a, a
    add a, a
    add a, a
    ld (hl), a
    inc l
    djnz _row
    ld (hl), MAP_BELOW
    ret

; Count the keys in C.
_count:
    cp CELL_KEY
    ret nz
    inc c
    ret

; Draw the page into SHADOW: white paper with an empty margin, and a dot in the corner of
; every cell.
draw_page:
    ld hl, SHADOW + PAGE_TOP * 32
    ld b, ROWS * 16
_paper:
    ld (hl), 0
    inc l
    ld a, b
    and 15                          ; 0 in the first row of a cell.
    ld a, $FF
    jr nz, _white
    dec a
_white:
    rept COLUMNS
    ld (hl), a
    inc l
    ld (hl), $FF
    inc l
    endm
    ld (hl), 0
    inc hl
    dec b
    jp nz, _paper
    ld c, b
_draw:
    push bc
    ld b, CELLS / 256
    ld a, (bc)
    or a
    call nz, draw_cell
    pop bc
    inc c
    ld a, c
    cp ROWS * 16
    jr c, _draw
    ret

; Draw cell C into SHADOW.
draw_cell:
    ld a, c
    and 15
    cp COLUMNS
    ret z
    ; Address: each row of the page has 512 bytes.
    add a, a
    inc a
    add a, PAGE_TOP * 32
    ld e, a
    ld a, c
    and $F0
    rrca
    rrca
    rrca
    add a, SHADOW / 256
    ld d, a
    ld b, CELLS / 256
    ld a, (bc)
    cp CELL_DOOR
    jr nz, _not_open
    ld hl, keys_left
    inc (hl)
    dec (hl)
    jr nz, _not_open
    ld a, TILE_OPEN
_not_open:
    ; Graphics
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, c
    ld bc, tile_data
    add hl, bc
    ld c, a
    push de
    ld b, 16
_copy:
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
    jr nc, _same
    inc d
_same:
    djnz _copy
    pop de
    ld b, CELLS / 256
    ld a, (bc)
    dec a
    ret nz
    ; Outlines where solid cells end.
    ld h, b
    ld a, c
    sub 16
    ld l, a
    bit 0, (hl)
    jr nz, _no_top
    ld a, (hl)
    dec a
    call nz, _line
_no_top:
    ld a, c
    add a, 16
    ld l, a
    ld a, (hl)
    dec a
    jr z, _no_bottom
    push de
    ld a, d
    inc a                           ; 14 rows further down.
    ld d, a
    ld a, e
    add a, $C0
    ld e, a
    jr nc, _bottom
    inc d
_bottom:
    call _line
    pop de
_no_bottom:
    ld l, c
    dec l
    ld a, (hl)
    dec a
    ld b, $FC
    call nz, _side
    ld l, c
    inc l
    inc e
    ld a, (hl)
    dec a
    ret z
    ld b, $3F
; 16 rows with the bits that are 0 in B.
_side:
    push de
    ld l, 16
_down:
    ld a, (de)
    and b
    ld (de), a
    ld a, e
    add a, 32
    ld e, a
    jr nc, _still
    inc d
_still:
    dec l
    jr nz, _down
    pop de
    ret
; Two black rows.
_line:
    push de
    call _black
    ld a, e
    add a, 31
    ld e, a
    jr nc, _near
    inc d
_near:
    call _black
    pop de
    ret
_black:
    xor a
    ld (de), a
    inc e
    ld (de), a
    ret

; Show cell C again.
update_cell:
    push bc
    call draw_cell
    pop bc
    ld a, c
    and 15
    add a, a
    inc a
    cp 28
    jr c, _fits
    ld a, 28
_fits:
    add a, PAGE_TOP * 32
    ld l, a
    ld a, c
    and $F0
    rrca
    rrca
    rrca
    add a, SHADOW / 256
    ld h, a
    ld b, 16
_row:
    push bc
    push hl
    call list_group
    pop hl
    ld de, 32
    add hl, de
    pop bc
    djnz _row
    ret

; --- The player --------------------------------------------------------------

GROUND:             equ 23          ; Player phase: stands on something.
APEX:               equ 13          ; Phase where a fall starts.
LEDGE:              equ 24          ; The same after walking over an edge.  For LEDGE_TIME frames,
LEDGE_TIME:         equ 4           ; it is still possible to jump.

RESULT_DEAD:        equ 1
RESULT_DOOR:        equ 2
RESULT_AGAIN:       equ 3
RESULT_QUIT:        equ 4

; Movement up and down in every frame of a jump.  tools/solver.cpp has the same table, and
; moves the player in the same way.  It has to be changed together with this file.
jump_table:
    db -3, -3, -3, -3, -2, -2, -2, -1, -1, -1, -1, 0, 0
    db 1, 1, 1, 2, 2, 2, 3, 3, 3, 4
    db 0                            ; GROUND
    db 1, 1, 1, 2                   ; LEDGE, goes on at APEX + LEDGE_TIME.

place_player:
    ld hl, start_x
    ld a, (hl)
    ld (player_x), a
    inc hl
    ld a, (hl)
    inc a
    add a, a
    add a, a
    add a, a
    add a, a
    ld (player_y), a
    ld a, GROUND
    ld (player_phase), a
    xor a
    ld (player_left), a
    ld (player_pose), a
    ld (jump_wait), a
    ld (fold_wait), a
    ld (result), a
    dec a
    ld (old_pose), a
    ld a, (player_x)
    ld (old_x), a
    ld a, (player_y)
    ld (old_y), a
    ret

; A = contents of the cell at X = C, Y = B.  Keeps BC and DE.  Z is set if it is solid.
cell_at:
    ld a, b
    rrca
    rrca
    rrca
    rrca
    and 15
    ld l, a
    ld h, VMAP / 256
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 15
    or (hl)
    ld l, a
    ld h, CELLS / 256
    ld a, (hl)
    cp CELL_SOLID
    ret

; Is there something solid at X + 3 or X + 12, and Y = B?  Z is set if so.
solid_row:
    ld a, (player_x)
    add a, 3
    ld c, a
    call cell_at
    ret z
    ld a, c
    add a, 9
    ld c, a
    jr cell_at

; Move the player by one frame.
move_player:
    ; Start a jump?
    ld hl, player_phase
    ld a, (hl)
    cp GROUND
    jr c, _no_jump
    ld a, (jump_wait)
    or a
    jr z, _no_jump
    ld (hl), 0
    ; From the height of the edge, if the player has already fallen a little.
    ld hl, player_y
    ld a, (hl)
    and $F0
    ld (hl), a
    xor a
    ld (jump_wait), a
    ld a, SFX_JUMP
    call play_sfx
_no_jump:
    ; To the side.
    ld a, (player_x)
    ld d, a
    ld a, (player_y)
    ld e, a
    ld a, (input_state)
    rra
    jr c, _left
    rra
    jr c, _right
    xor a
    ld (player_walk), a
    jr _vertical
_left:
    ld a, 1
    ld (player_left), a
    ld a, d
    or a
    jr z, _vertical
    ld c, 1
    ld d, -2
    jr _side
_right:
    xor a
    ld (player_left), a
    ld a, d
    cp COLUMNS * 16 - 16
    jr nc, _vertical
    ld c, 14
    ld d, 2
_side:
    add a, c
    ld c, a
    ld a, e
    add a, 2
    ld b, a
    call cell_at
    jr z, _vertical
    ld a, e
    add a, 15
    ld b, a
    call cell_at
    jr z, _vertical
    ld hl, player_x
    ld a, (hl)
    add a, d
    ld (hl), a
    ld hl, player_walk
    inc (hl)
_vertical:
    ld hl, player_phase
    ld a, (hl)
    cp GROUND
    jr nz, _flying
    ; Still on something?
    ld a, e
    add a, 16
    ld b, a
    push hl
    call solid_row
    pop hl
    jr z, _hazards
    ld (hl), LEDGE
    jr _hazards
_flying:
    ld c, a
    cp GROUND - 1
    jr z, _fastest
    inc (hl)
    cp LEDGE + LEDGE_TIME - 1
    jr nz, _fastest
    ld (hl), APEX + LEDGE_TIME
_fastest:
    ld b, 0
    ld hl, jump_table
    add hl, bc
    ld a, (hl)
    ld d, a
    add a, e
    ld e, a
    ld (player_y), a
    ld a, d
    or a
    jr z, _moved
    jp p, _down
    ld a, e
    add a, 2
    ld b, a
    call solid_row
    jr nz, _moved
    ; Hit the ceiling.
    ld a, e
    add a, 2
    and $F0
    add a, 14
    ld (player_y), a
    ld a, APEX
    ld (player_phase), a
    jr _moved
_down:
    ld a, e
    add a, 15
    ld b, a
    call solid_row
    jr nz, _moved
    ld a, e
    add a, 15
    and $F0
    sub 16
    ld (player_y), a
    ld a, GROUND
    ld (player_phase), a
    ld a, SFX_LAND
    call play_sfx
_moved:
    ; Below the page?
    ld a, (visible)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, 11
    ld b, a
    ld a, (player_y)
    cp b
    jr z, _hazards
    jr nc, _dead
_hazards:
    ; Spikes only hurt in the lower half of their cell.
    ld a, (player_x)
    add a, 5
    ld c, a
    ld a, (player_y)
    ld e, a
    add a, 15
    ld b, a
    and 8
    call nz, _spikes
    ; With the head as well, if it is in another cell.
    ld a, e
    add a, 2
    ld b, a
    ld a, e
    add a, 15
    xor b
    and $F0
    call nz, _spikes
    ; Keys and the door count in the middle of the player.
    ld a, (player_x)
    add a, 8
    ld c, a
    ld a, e
    add a, 8
    ld b, a
    call cell_at
    cp CELL_KEY
    jr z, _key
    cp CELL_DOOR
    ret nz
    ld a, (keys_left)
    or a
    ret nz
    ld a, RESULT_DOOR
    ld (result), a
    ret
_spikes:
    call cell_at
    cp CELL_SPIKE
    jr z, _hit
    ld a, c
    add a, 5
    ld c, a
    call cell_at
    ld d, a
    ld a, c
    sub 5
    ld c, a
    ld a, d
    cp CELL_SPIKE
    ret nz
_hit:
    pop hl                          ; Return from move_player.
_dead:
    ld a, RESULT_DEAD
    ld (result), a
    ret
_key:
    ld (hl), CELL_EMPTY
    ld c, l
    push bc
    ld a, SFX_KEY
    call play_sfx
    ld hl, keys_left
    dec (hl)
    pop bc
    call update_cell
    ld a, (keys_left)
    or a
    ret nz
    ; The door opens.
    ld hl, CELLS
_find:
    ld a, (hl)
    cp CELL_DOOR
    jr z, _found
    inc l
    jr _find
_found:
    ld c, l
    ld a, SFX_OPEN
    call play_sfx
    jp update_cell

; Choose the picture of the player: standing, walking (2), jumping, + 4 to the left.
choose_pose:
    ld a, (player_phase)
    cp GROUND
    ld c, 3
    jr nz, _done
    ld a, (player_walk)
    ld c, 0
    or a
    jr z, _done
    and 12
    rrca
    rrca
    ld c, a
    cp 3
    jr nz, _done
    ld c, 0
_done:
    ld a, (player_left)
    add a, a
    add a, a
    or c
    ld (player_pose), a
    ret

; Remove the player from the old place, and draw them at the new one.  Every line of the
; player belongs to the row of the page that is visible there.
draw_player:
    ; Anything new?
    ld hl, (player_x)               ; And player_y
    ld de, (old_x)
    or a
    sbc hl, de
    jr nz, _changed
    ld a, (old_pose)
    ld b, a
    ld a, (player_pose)
    cp b
    ret z
_changed:
    ; Address of the picture, and the first byte column.
    ld a, (player_pose)
    ld (old_pose), a
    add a, a
    add a, a
    ld c, a
    ld a, (player_x)
    rra
    and 3
    or c
    ld l, a                         ; Number of the picture, times 96.
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    ld de, SPRITES
    add hl, de
    push hl
    ld a, (player_x)
    call byte_column
    ld c, a
    ld a, (old_x)
    call byte_column
    cp c
    jr c, _smaller
    ld a, c
_smaller:
    cp 28
    jr c, _fits
    ld a, 28
_fits:
    ld b, a                         ; First column that is copied.
    ld a, c
    sub b
    add a, 2
    ld hl, (list_pos)
    add a, l
    ld e, a
    ld d, h
    jr nc, _same
    inc d
_same:
    pop hl
    push bc
    exx                             ; DE' = where the picture goes in LIST, HL' = picture.
    pop bc
    ; Rows from the smaller Y to the larger one + 15.
    ld a, (player_y)
    ld e, a
    ld a, (old_y)
    ld c, a
    sub e
    jr nc, _up
    neg
    ld d, a
    ld a, c
    jr _size
_up:
    ld d, a
    ld a, e
_size:
    ld c, a                         ; C = row.
    ld a, d
    add a, 16
    ld iyh, a                       ; Number of rows.
    ld a, b
    ld (draw_column), a
    ld a, (player_x)
    ld (old_x), a
    ld a, e
    ld (old_y), a
    sub c
    ld ixl, a                       ; Rows before the picture starts.
    ld ixh, 16                      ; Rows of the picture.
    ld de, (list_pos)
_address:
    ; Address of row C in SHADOW, and number of rows until the next cell.
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 15
    ld l, a
    ld h, VMAP / 256
    ld b, (hl)
    ld a, c
    and 15
    ld l, a
    ld a, 16
    sub l
    ld iyl, a
    add a, c
    ld c, a                         ; Next cell.
    ld a, b
    cp MAP_CEILING
    jr nc, _hidden
    add a, l
    add a, PAGE_TOP
    ld l, 0
    srl a
    rr l
    srl a
    rr l
    srl a
    rr l
    or SHADOW / 256
    ld h, a
    ld a, (draw_column)
    or l
    ld l, a
    ld a, c
    ld (draw_row), a
_line:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    or VRAM / 256
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    ld bc, 28
    add hl, bc
    ld a, ixl
    or a
    jr nz, _before
    or ixh
    jr z, _next
    dec ixh
    exx
    rept 3
    ld a, (de)
    and (hl)
    inc hl
    or (hl)
    inc hl
    ld (de), a
    inc de
    endm
    inc de
    inc de
    inc de
    exx
_next:
    dec iyh
    jr z, _drawn
    dec iyl
    jp nz, _line
    ld a, (draw_row)
    ld c, a
    jr _address
_before:
    dec ixl
    exx
    ld a, e
    add a, 6
    ld e, a
    jr nc, _no_carry
    inc d
_no_carry:
    exx
    jr _next
_hidden:
    ; Not on the page: leave out these lines of the picture.
    ld a, ixl
    or a
    jr z, _skip
    dec ixl
    jr _skipped
_skip:
    or ixh
    jr z, _skipped
    dec ixh
    exx
    ld bc, 6
    add hl, bc
    exx
_skipped:
    dec iyh
    jr z, _drawn
    dec iyl
    jr nz, _hidden
    jp _address
_drawn:
    ; Count the groups: a multiple of 6 bytes, and always less than 256.
    ld hl, (list_pos)
    ld (list_pos), de
    ex de, hl
    or a
    sbc hl, de
    ld a, l
    ld hl, list_groups
_group:
    sub 6
    ret c
    inc (hl)
    jr _group

byte_column:
    add a, 8
    rrca
    rrca
    rrca
    and 31
    ret

; --- Folding -----------------------------------------------------------------

; HL = entry of the player's row in VMAP.  They must be standing.
player_row:
    ld a, (player_y)
    rrca
    rrca
    rrca
    rrca
    and 15
    ld l, a
    ld h, VMAP / 256
    ret

; Remove the band under the cursor from VMAP, and remember it.
remove_rows:
    call player_row
    ld a, (hl)
    push af                         ; Row of the page on which the player stands.
    ; Next entry of fold_stack.
    ld a, (fold_depth)
    ld l, a
    inc a
    ld (fold_depth), a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, fold_stack
    add hl, de
    ex de, hl
    ld a, (cursor_from)
    ld (de), a
    inc de
    ld l, a
    inc l
    ld h, VMAP / 256
    ld a, (cursor_size)
    ld (de), a
    inc de
    ld b, 0
    ld c, a
    push hl
    ldir                            ; HL = first entry below the band.
    pop de
    ld a, 16
    sub l
    ld c, a
    jr z, _none
    ldir
_none:
    ld a, MAP_BELOW
_fill:
    ld (de), a
    inc e
    bit 4, e
    jr z, _fill
    ld hl, cursor_size
    ld a, (visible)
    sub (hl)
    ld (visible), a
    pop af

; Put the player on the visible row A of the page.
find_player:
    ld hl, VMAP + 1
_find:
    cp (hl)
    jr z, _found
    inc l
    jr _find
_found:
    ld a, l
    add a, a
    add a, a
    add a, a
    add a, a
    ld (player_y), a
    ld (old_y), a
    ret

; Put the last band back into VMAP, and set the cursor to it.
insert_rows:
    call player_row
    ld a, (hl)
    push af
    ld hl, fold_depth
    dec (hl)
    ld l, (hl)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, fold_stack
    add hl, de
    ld a, (hl)
    ld (cursor_from), a
    ld b, a
    inc hl
    ld a, (hl)
    ld (cursor_size), a
    ld c, a
    inc hl
    push hl
    ld hl, visible
    add a, (hl)
    ld (hl), a
    ; Move the rows below it down, from the end on: 15 - from - size of them.
    ld a, 15
    sub b
    sub c
    ld de, VMAP + 15
    ld l, 15
    ld h, d
    push bc
    push af
    ld a, l
    sub c
    ld l, a
    pop af
    ld c, a
    ld b, 0
    or a
    jr z, _none
    lddr
_none:
    pop bc
    pop hl
    ld e, b
    inc e
    ld d, VMAP / 256
    ld b, 0
    ldir
    pop af
    jr find_player

; Is the band under the cursor possible?  A = message with the reason, or 0 and Z.
check_band:
    call player_row
    ld c, (hl)
    ld a, (cursor_from)
    inc a
    ld l, a
    ld a, (cursor_size)
    ld b, a
_row:
    ld a, (hl)
    cp c
    ld a, MESSAGE_FEET
    jr z, _no
    push hl
    push bc
    ld l, (hl)
    ld h, CELLS / 256
    ld b, COLUMNS
_cell:
    ld a, (hl)
    cp CELL_PIN
    jr z, _pin
    inc l
    djnz _cell
    pop bc
    pop hl
    inc l
    djnz _row
    xor a
    ret
_pin:
    pop bc
    pop hl
    ld a, MESSAGE_PIN
_no:
    or a
    ret

; The cursor becomes the band that is drawn differently.
band_from_cursor:
    ld hl, (cursor_from)            ; And cursor_size
    ld (band_from), hl
    ret

; Let the player choose a band, and fold it away.
fold_mode:
    ; Start with the rows above the player, or below if there are not enough.
    ld a, (fold_most)
    ld b, a
    ld a, (cursor_size)
    or a
    jr z, _too_large
    cp b
    jr c, _size
_too_large:
    ld a, b
    cp 3
    jr c, _size
    ld a, 2
_size:
    ld hl, visible
    cp (hl)
    jr c, _fits
    ld a, 1
_fits:
    ld (cursor_size), a
    ld b, a
    call player_row
    ld a, l
    dec a
    sub b
    jr nc, _above
    ld a, l
    ld c, a
    ld a, (visible)
    sub b
    cp c
    jr c, _above
    ld a, c
_above:
    ld (cursor_from), a
    ld a, SFX_SELECT
    call play_sfx
    ld a, 1
    ld (band_gap), a
_choose:
    call check_band
    push af
    jr nz, _reason
    ld a, MESSAGE_FOLD
_reason:
    call show_message
    ; A band that can be folded moves a little.
    pop af
    ld a, 16
    jr nz, _still
    ld a, (frame_count)
    rrca
    rrca
    rrca
    and 7
    cp 4
    jr c, _breathe
    cpl
    and 7
_breathe:
    ld b, a
    ld a, 16
    sub b
_still:
    ld (band_scale), a
    call band_from_cursor
    call build_runs
    call present
    ; The gap opens.
    ld hl, band_gap
    ld a, (hl)
    cp 3                            ; There must be at least one line above the page.
    jr nc, _open
    inc (hl)
_open:
    call read_input
    ld a, (input_pressed)
    bit BTN_A, a
    jr nz, _fold
    and 1 << BTN_B | 1 << BTN_SELECT | 1 << BTN_START
    jr nz, _cancel
    ; Buttons repeat while they are held.
    ld a, (input_pressed)
    and 15
    ld b, 14
    jr nz, _press
    ld a, (input_state)
    and 15
    jr z, _choose
    ld hl, repeat_time
    dec (hl)
    jr nz, _choose
    ld b, 5
_press:
    ld c, a
    ld a, b
    ld (repeat_time), a
    ld hl, cursor_from
    ld de, cursor_size
    ld a, (de)
    add a, (hl)
    ld b, a                         ; First row below the band.
    ld a, (visible)
    sub b
    ld b, a                         ; Number of rows below the band.
    rr c
    jr c, _shrink
    rr c
    jr c, _grow
    rr c
    jr c, _up
    ld a, b
    or a
    jr z, _choose_near
    inc (hl)
    jr _click
_up:
    ld a, (hl)
    or a
    jr z, _choose_near
    dec (hl)
    jr _click
_shrink:
    ld a, (de)
    dec a
    jr z, _choose_near
    ld (de), a
    jr _click
_grow:
    ld a, (fold_most)
    ex de, hl
    cp (hl)
    ex de, hl
    jr z, _choose_near
    ld a, b
    or a
    jr nz, _below
    ; At the end of the page, it grows upwards.
    or (hl)
    jr z, _choose_near
    dec (hl)
_below:
    ex de, hl
    inc (hl)
_click:
    ld a, SFX_CURSOR
    call play_sfx
_choose_near:
    jp _choose

_cancel:
    xor a
    ld (band_size), a
    ld (band_gap), a
    call show_message
    call build_runs
    jp present

_fold:
    call check_band
    jr z, _possible
    ld a, SFX_NO
    call play_sfx
    jr _choose_near
_possible:
    ld a, SFX_FOLD
    call play_sfx
    xor a
    call show_message
    ld b, 15
_close:
    push bc
    ld a, b
    ld (band_scale), a
    ld hl, band_gap
    call count_down
    call build_runs
    call present
    call release_input
    pop bc
    dec b
    jr nz, _close
    xor a
    ld (band_size), a
    ld (band_gap), a
    call remove_rows
    ld hl, folds_free
    dec (hl)
    ld hl, folds_count
    inc (hl)
    ld a, (folds_made)
    add a, 1
    daa
    ld (folds_made), a
    call draw_counters
    call show_text
    call build_runs
    jp present

; Open the last fold.
unfold:
    ld a, (fold_depth)
    or a
    ret z
    ld a, SFX_UNFOLD
    call play_sfx
    call insert_rows
    ld hl, folds_free
    inc (hl)
    call band_from_cursor
    ld b, 1
_open:
    push bc
    ld a, b
    ld (band_scale), a
    call build_runs
    call present
    call release_input
    pop bc
    inc b
    ld a, b
    cp 17
    jr c, _open
    xor a
    ld (band_size), a
    call draw_counters
    call show_text
    call build_runs
    jp present

; While the player has to wait, only notice when buttons are released.  Those that are pressed
; then still count as new ones afterwards.
release_input:
    ld a, (input_state)
    push af
    call read_input
    pop af
    ld hl, input_state
    and (hl)
    ld (hl), a
    ret

; --- Playing -----------------------------------------------------------------

; Play the level that is loaded and visible.  Returns when result is set.
play:
    call read_input
    ld hl, ticks
    inc (hl)
    ld a, (input_pressed)
    ld b, a
    bit BTN_START, b
    jr z, _no_pause
    call pause
    ld a, (result)
    or a
    ret nz
    jr play
_no_pause:
    ld hl, jump_wait
    ld de, fold_wait
    push hl
    call count_down
    ex de, hl
    call count_down
    ex de, hl
    pop hl
    bit BTN_A, b
    jr z, _no_jump
    ld (hl), 5
_no_jump:
    ld a, b
    and 1 << BTN_B | 1 << BTN_SELECT
    jr z, _no_fold
    ld c, a
    ; Remember which button it was.
    ld a, 12
    ld (de), a
    ld a, c
    ld (repeat_time), a
_no_fold:
    ld a, (player_phase)
    cp GROUND
    jr nz, _move
    ld a, (de)
    or a
    jr z, _move
    ; There may be nothing below the player after the page has changed.
    ld a, (player_y)
    add a, 16
    ld b, a
    call solid_row
    jr nz, _move
    xor a
    ld (de), a
    ld (jump_wait), a
    ld (player_walk), a
    call choose_pose
    call draw_player
    ld a, (repeat_time)
    bit BTN_SELECT, a
    jr nz, _unfold
    ld a, (folds_free)
    or a
    jr z, _unfold
    call fold_mode
    jr play
_unfold:
    call unfold
    jr play
_move:
    call move_player
    call choose_pose
    call draw_player
    call present
    ld a, (result)
    or a
    jp z, play
    ret
