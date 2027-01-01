; --- The shaft ---------------------------------------------------------------

; Start a new stage.
init_world:
    call clear_shadow
    call clear_objects
    ld hl, MAP
    ld de, MAP + 1
    ld bc, 255
    ld (hl), 0
    ldir
    xor a
    ld (camera), a
    ld (camera_step), a
    ld (gen_row), a
    ld (tmpl_rows), a
    ld (broken_count), a
    ld (rect_count), a
    ld (tail_rows), a
    ld hl, 0
    ld (idle_timer), hl
    ld a, 11                    ; Empty rows at the top.
    ld (tmpl_gap), a
    ld a, (no_rows)
    dec a
    jr z, _no_rows
    ld a, (stage)
    cp STAGE_LONGEST
    jr c, _shorter
    ld a, STAGE_LONGEST
_shorter:
    add a, a
    add a, STAGE_ROWS
_no_rows:
    ld (rows_left), a

    ; Every area has its own kind of rock.
    ld a, (stage)
    call area_of_stage
    ld (area), a
    add a, a
    add a, a
    add a, a
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, tile_data
    add hl, de
    ld (rock_tile), hl

    call make_row               ; Into next_row.
    ; Draw one screen of cells.
    xor a
    ld (gen_y), a
    ld b, 32
_draw:
    push bc
    call draw_half_row
    pop bc
    djnz _draw
    xor a
    ld (gen_lead), a
    ret

; A = area (0-3) of stage A.
area_of_stage:
    ld b, -1
_loop:
    inc b
    sub 3
    jr nc, _loop
    ld a, b
    and 3
    ret

; HL = map cell at X = B, Y = C, A = its contents.
cell_at:
    ld a, b
    rrca
    rrca
    rrca
    rrca
    xor c
    and $0F
    xor c
    ld l, a
    ld h, MAP / 256
    ld a, (hl)
    ret

; Z is clear if the cell at X = B, Y = C is solid from all sides.
solid_at:
    call cell_at
    or a
    ret z
    cp C_PLATFORM
    ret z
    cp C_SPIKES
    ret

; Draw the cells that are about to scroll into view.
draw_new_cells:
    ld a, (camera_step)
    ld b, a
    ld a, (gen_lead)
    sub b
    ld (gen_lead), a
_loop:
    ld a, (gen_lead)
    or a
    ret p
    add a, 8
    ld (gen_lead), a
    call draw_half_row
    jr _loop

; Draw the 8 pixel rows from gen_y on.
draw_half_row:
    ld a, (gen_y)
    and 8
    call z, advance_map

    ld a, (gen_y)
    ld c, a
    ld b, 0
    call shadow_address
    ex de, hl                   ; DE = destination
    ld a, (gen_y)
    ld c, a
    call cell_at                ; HL = map
    ld b, 16
_cell:
    push bc
    push hl
    push de
    ld a, (hl)
    or a
    jr z, _empty
    call tile_address
    ld a, (gen_y)
    and 8
    jr z, _top
    ld bc, 16
    add hl, bc
_top:
    ld b, 8
_row:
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
    djnz _row
    pop de
    pop hl
    push hl
    push de
    ld a, (hl)
    cp C_ROCK
    call z, draw_edges
    jr _next
_empty:
    ld b, 8
_clear:
    xor a
    ld (de), a
    inc e
    ld (de), a
    ld a, e
    add a, 31
    ld e, a
    djnz _clear
_next:
    pop de
    pop hl
    pop bc
    inc l
    inc e
    inc e
    djnz _cell
    ld a, (gen_y)
    add a, 8
    ld (gen_y), a
    ret

; HL = picture of cell type A.
tile_address:
    cp C_ROCK
    jr z, _rock
    cp C_BRICK
    jr z, _brick
    add a, 4 - C_BRICK          ; The other tiles follow the four kinds of rock.
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, tile_data
    add hl, bc
    ret
_rock:
    ld hl, (rock_tile)
    ret
_brick:
    ; The bricks of the first area are among the other tiles, the rest follow them.
    ld a, (area)
    or a
    ld hl, tile_data + 4 * 32
    ret z
    add a, a
    add a, a
    add a, a
    add a, a
    add a, a
    ld c, a
    ld b, 0
    ld hl, tile_data + 8 * 32
    add hl, bc
    ret

; Outline the rock cell HL where it borders on something else.  DE = address of
; the half cell in SHADOW.
draw_edges:
    ld a, (gen_y)
    and 8
    jr nz, _lower
    ; Upper edge.
    ld a, l
    sub 16
    ld c, a
    ld b, h
    ld a, (bc)
    cp C_ROCK
    jr z, _sides
    push de
    ld a, $FF
    ld (de), a
    inc e
    ld (de), a
    pop de
    push de
    ld a, e
    add a, 32
    ld e, a
    ld a, $FF
    ld (de), a
    inc e
    ld (de), a
    pop de
    jr _sides
_lower:
    push hl
    ld a, l
    and $0F
    add a, next_row & 255
    ld l, a
    ld h, next_row / 256
    ld a, (hl)
    pop hl
    cp C_ROCK
    jr z, _sides
    push de
    ld a, e
    add a, 7 * 32
    ld e, a
    ld a, $FF
    ld (de), a
    inc e
    ld (de), a
    pop de
_sides:
    ld a, l
    and $0F
    jr z, _right
    dec l
    ld a, (hl)
    inc l
    cp C_ROCK
    ld c, $03
    call nz, _column
_right:
    ld a, l
    and $0F
    cp $0F
    ret z
    inc l
    ld a, (hl)
    cp C_ROCK
    ret z
    inc e
    ld c, $C0
_column:
    push de
    ld b, 8
_loop:
    ld a, (de)
    or c
    ld (de), a
    ld a, e
    add a, 32
    ld e, a
    djnz _loop
    pop de
    ret

; Move next_row into the map at gen_y, and make up the row after it.
advance_map:
    ld a, (gen_y)
    ld e, a
    ld d, MAP / 256
    ld hl, next_row
    ld bc, 16
    ldir
    call populate_row
    ; Fall through.

; Make up the contents of next_row.
make_row:
    ld hl, gen_row
    inc (hl)
    ; Walls on both sides.
    ld hl, next_row
    ld b, 16
_clear:
    ld (hl), C_EMPTY
    inc hl
    djnz _clear
    ld a, C_ROCK
    ld (next_row + 0), a
    ld (next_row + 1), a
    ld (next_row + 14), a
    ld (next_row + 15), a

    ld a, (rows_left)
    or a
    jr nz, _more
    ld hl, tail_rows
    inc (hl)
    ret
_more:
    dec a
    ld (rows_left), a

    ; Rows between the templates are empty except for bumps on the walls.
    ld a, (tmpl_gap)
    or a
    jr z, _no_gap
    dec a
    ld (tmpl_gap), a
    call random
    cp 90
    ret nc
    ; Not under a gap between a pillar and the wall, because nobody could get out.
    rrca
    ld bc, 3 * 256 + 2
    jr nc, _bump
    ld bc, 12 * 256 + 13
_bump:
    ld a, (gen_y)
    or b
    ld l, a
    ld h, MAP / 256
    ld a, (hl)
    cp C_ROCK
    ret z
    ld b, 0
    ld hl, next_row
    add hl, bc
    ld (hl), C_ROCK
    ret

_no_gap:
    ld a, (tmpl_rows)
    or a
    jr nz, _row
    ; Choose a new template.
    ld b, LEVELS_PER_AREA
    ; There is no rock where a boss lives: all of them use the last area.
    ld a, (boss_arena)
    or a
    ld a, (area)
    jr z, _any
    ld b, 4
    ld a, 3
_any:
    ld c, a
    call random_below
    ld b, a
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, c
    add a, b
    ld b, a
    ld hl, level_data
    inc b
    jr _find
_skip:
    ; Skip 3 bytes per row.
    ld a, (hl)
    ld e, a
    add a, a
    add a, e
    inc a
    ld e, a
    ld d, 0
    add hl, de
_find:
    djnz _skip
    ld a, (hl)
    ld (tmpl_rows), a
    inc hl
    ld (tmpl_ptr), hl
    call random
    and 1
    ld (tmpl_flip), a
_row:
    ld hl, (tmpl_ptr)
    ld de, next_row + 2
    ld a, (tmpl_flip)
    or a
    ld c, 1
    jr z, _forward
    ld de, next_row + 13
    ld c, -1
_forward:
    ld b, 3
_byte:
    push bc
    ld a, (hl)
    inc hl
    ld b, 4
_cell:
    push af
    and 3
    cp C_PLATFORM
    jr z, _platform
    cp C_BRICK
    jr nz, _store
    ; Some of the bricks contain gems, and others are kegs.
    call random
    cp 36
    jr c, _ore
    cp 36 + KEG_RATE
    ld a, C_BRICK
    jr nc, _store
    ld a, (area)
    or a
    ld a, C_BRICK
    jr nz, _store
    ld a, C_KEG
    jr _store
_ore:
    ld a, C_ORE
    jr _store
_platform:
    ; Spikes, but not where a boss lives.
    ld a, (boss_arena)
    or a
    jr nz, _plain
    ld a, (area)
    cp 3
    jr nz, _plain
    call random
    cp SPIKE_RATE
    ld a, C_SPIKES
    jr c, _store
_plain:
    ld a, C_PLATFORM
_store:
    ld (de), a
    ld a, e
    add a, c
    ld e, a
    pop af
    rrca
    rrca
    djnz _cell
    pop bc
    djnz _byte
    ld (tmpl_ptr), hl
    ld hl, tmpl_rows
    dec (hl)
    ret nz
    ; Leave 2 or 3 empty rows after a template.
    call random
    and 1
    add a, 2
    ld (tmpl_gap), a
    ret

KEG_RATE:           equ 28
KEG_RADIUS:         equ 38
SPIKE_RATE:         equ 56

; Break the cell HL if it can be broken.  Carry is set if it was.
break_cell:
    ld a, (hl)
    cp C_BRICK
    jr z, _break
    cp C_ORE
    jr z, _break
    cp C_KEG
    jr z, _break
    or a
    ret
_break:
    push bc
    push de
    push hl
    ld b, a
    ld a, (broken_count)
    cp BROKEN_MAX
    jr nc, _busy
    ld e, a
    ld d, 0
    inc a
    ld (broken_count), a
    ld (hl), C_EMPTY
    ld a, l
    ld hl, broken_cells
    add hl, de
    ; Remember the kind of cell in the free bit of the queue: the type is needed
    ; to remove the picture.
    ld (hl), a
    ld hl, broken_types
    add hl, de
    ld (hl), b
    ; Centre of the cell.
    ld c, a
    and $F0
    add a, 4
    ld d, a
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    add a, 4
    ld e, a
    push bc
    ld a, b
    cp C_KEG
    call z, blow_up
    call spawn_dust
    ld a, SFX_BREAK
    call play_sfx
    pop bc
    ld a, b
    cp C_ORE
    ld b, 4
    call z, spawn_gems
    ld a, (perk_shrapnel)
    or a
    call nz, spawn_shrapnel
    scf
_busy:
    pop hl
    pop de
    pop bc
    ret

; A keg at E, D explodes, and takes the cells and enemies around it along.  C = its cell.
blow_up:
    push bc
    ld a, (PLAYER+O_X)
    add a, 4
    sub e
    add a, KEG_RADIUS
    cp 2 * KEG_RADIUS + 1
    jr nc, _far
    ld a, (PLAYER+O_Y)
    add a, 4
    sub d
    add a, KEG_RADIUS
    cp 2 * KEG_RADIUS + 1
    call c, hurt_player
_far:
    pop bc
; The same, but without hurting the player.
blow_up_safe:
    ld a, 12
    ld (shake), a
    ld a, SFX_NOVA
    call play_sfx
    push bc
    ld c, 34
    call kill_around
    ; Not at the edge of the map, because the rows are a ring.
    ld a, (camera)
    ld b, a
    ld a, d
    sub b
    sub 24
    cp 184
    pop bc
    ret nc
    push bc
    ld b, 8
    ld hl, cells_around
_cell:
    push hl
    ld a, (hl)
    add a, c
    ld l, a
    ld h, MAP / 256
    call break_cell
    pop hl
    inc hl
    djnz _cell
    pop bc
    ret
; C = cell that contains the 8 x 8 pixels at E, D.
cell_of:
    ld a, e
    add a, 4
    rrca
    rrca
    rrca
    rrca
    ld c, a
    ld a, d
    add a, 4
    xor c
    and $F0
    xor c
    ld c, a
    ret
cells_around:
    db -17, -16, -15, -1, 1, 15, 16, 17

remove_broken_cells:
    ld a, (broken_count)
    or a
    ret z
    ld b, a
    ld hl, broken_cells
_cell:
    push bc
    push hl
    ld a, (hl)
    ld c, a
    ld de, broken_types - broken_cells
    add hl, de
    ld e, (hl)
    add a, a
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, c
    and $F0
    ld c, a
    push bc
    ld d, 16
    push de
    call add_rect
    pop de
    ld a, e
    call tile_address
    ex de, hl
    pop bc
    call shadow_address
    ld b, 16
_row:
    ld a, (de)
    inc de
    xor (hl)
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    xor (hl)
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    jr nc, _next
    inc h
_next:
    djnz _row
    pop hl
    pop bc
    inc hl
    djnz _cell
    xor a
    ld (broken_count), a
    ret

; Put enemies and crates into the row above the one that was just finished.
populate_row:
    ld a, (gen_row)
    cp 13
    ret c
    ld a, (rows_left)
    or a
    ret z
    ; More attempts in the later stages.
    ld a, (stage)
    cp STAGE_FULL
    jr c, _not_full
    ld a, STAGE_FULL
_not_full:
    ld b, a
    srl a
    add a, b
    add a, a
    add a, a
    add a, 108
    jr nc, _rate
    ld a, 255
_rate:
    ld c, a
    ld a, (boss_arena)
    or a
    jr z, _no_boss
    ld c, 80
_no_boss:
    call random
    cp c
    ret nc
    ld b, 12
    call random_below
    add a, 2
    ld c, a
    ; Look at the cell in this row and the one above it.
    ld a, (gen_y)
    or c
    ld l, a
    ld h, MAP / 256
    ld b, (hl)
    sub 16
    ld l, a
    ld a, (hl)
    or a
    ret nz
    ld a, l
    and $F0
    ld d, a                     ; Y
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    ld e, a                     ; X
    ld a, b
    or a
    jr z, _air
    ; On the ground: sometimes a crate, otherwise something that walks.
    call random
    ld hl, boss_arena
    bit 0, (hl)
    jr z, _shaft
    srl a                       ; More of them in the arena.
_shaft:
    cp 30
    ld a, T_CRATE
    jr c, spawn_enemy
    ld hl, ground_types
    jr _pick
_air:
    ; Stalactites hang from the ceilings of the caverns.
    ld a, (area)
    dec a
    jr nz, _no_ceiling
    ld a, l
    sub 16
    ld l, a
    ld a, (hl)
    cp C_ROCK
    ld a, T_STALACTITE
    jr z, spawn_enemy
_no_ceiling:
    ; Next to a wall there may be a turret or a spider.
    ld a, c
    cp 2
    jr z, _wall
    cp 13
    jr z, _wall
_fly:
    ld hl, air_types
_pick:
    push de
    ld a, (area)
    add a, a
    add a, a
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    call random
    and 7
    ld e, a
    add hl, de
    ld a, (hl)
    pop de
    jr spawn_enemy
_wall:
    ld a, (boss_arena)
    or a
    jr nz, _fly
    ld a, (area)
    or a
    jr z, _fly
    dec a
    ld a, T_SPIDER
    jr z, spawn_enemy
    ld a, T_TURRET
    ; Fall through.

; Create an enemy of type A at X = E, Y = D.
spawn_enemy:
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call find_free
    ret nz
    push hl
    pop iy
    ld (iy+O_TYPE), a
    ld (iy+O_X), e
    ld (iy+O_Y), d
    push af
    call clear_motion
    call random
    ld (iy+O_TIMER), a
    pop af
    ld hl, enemy_info - 4
    add a, a
    add a, a
    ld c, a
    ld b, 0
    add hl, bc
    ld a, (hl)
    ld (iy+O_HP), a
    inc hl
    inc hl
    ld a, (hl)
    ld (iy+O_SPR), a
    ret

; Find a free object among the B objects from HL on.  Z is set if there is one.
find_free:
    push af
    push de
    ld de, O_SIZE
_loop:
    ld a, (hl)
    or a
    jr z, _found
    add hl, de
    djnz _loop
    pop de
    pop af
    inc b                       ; Clear Z.
    ret
_found:
    pop de
    pop af
    cp a                        ; Set Z.
    ret

clear_motion:
    xor a
    ld (iy+O_XF), a
    ld (iy+O_YF), a
    ld (iy+O_VX), a
    ld (iy+O_VX+1), a
    ld (iy+O_VY), a
    ld (iy+O_VY+1), a
    ld (iy+O_TIMER), a
    ret

; Eight choices for every area.
ground_types:
    db T_SLUG, T_SLUG, T_SLUG, T_SLUG, T_SLUG, T_URCHIN, T_FUSE, T_FUSE
    db T_SLUG, T_SLUG, T_SLUG, T_BEETLE, T_BEETLE, T_URCHIN, T_URCHIN, T_BEETLE
    db T_SAW, T_SAW, T_BEETLE, T_SLUG, T_HOPPER, T_HOPPER, T_HOPPER, T_HOPPER
    db T_BEETLE, T_BEETLE, T_BEETLE, T_URCHIN, T_URCHIN, T_HOPPER, T_FUSE, T_URCHIN
air_types:
    db T_BAT, T_JELLY, T_BAT, T_JELLY, T_BAT, T_JELLY, T_BAT, T_JELLY
    db T_BAT, T_BAT, T_JELLY, T_BAT, T_BAT, T_BAT, T_JELLY, T_BAT
    db T_BAT, T_JELLY, T_BAT, T_JELLY, T_BAT, T_JELLY, T_BAT, T_JELLY
    db T_BAT, T_EYE, T_JELLY, T_BAT, T_EYE, T_BAT, T_JELLY, T_EYE

; Hit points, gems, sprite, flags: what can kill it.
F_STOMP:            equ 1
F_SHOT:             equ 2
F_BLAST:            equ 4           ; Lead boots, kegs and dynamite.
F_NOVA:             equ 8           ; The B button.
F_ALL:              equ 15
enemy_info:
    db 2, 2, SPR_SLUG1, F_ALL
    db 1, 2, SPR_BAT1, F_ALL
    db 2, 3, SPR_URCHIN1, F_ALL - F_STOMP
    db 1, 4, SPR_BEETLE1, F_ALL - F_SHOT
    db 2, 3, SPR_JELLY1, F_ALL
    db 3, 4, SPR_TURRET, F_ALL
    db 1, 0, SPR_GHOST1, F_NOVA
    db 1, 0, SPR_CRATE, 0
    db 1, 0, SPR_BOOM1, 0
    db 1, 0, SPR_GHOST1, F_STOMP + F_SHOT + F_BLAST
    db 1, 0, SPR_STALACTITE, 0
    db 3, 3, SPR_SAW, F_SHOT + F_BLAST
    db 1, 3, SPR_FUSE1, F_ALL
    db 2, 3, SPR_SPIDER1, F_ALL
    db 3, 4, SPR_HOPPER1, F_ALL
    db 3, 5, SPR_EYE1, F_ALL
