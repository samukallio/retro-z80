; --- Terrain -----------------------------------------------------------------

; Cells of the terrain.  From C_LAND on, they are land.
C_SEA:              equ 0
C_BOAT:             equ 1
C_LAND:             equ 3
C_TURRET:           equ 4
C_HANGAR:           equ 5
C_TANK:             equ 6
C_DECORATION:       equ 7

; Chunks and their number, tile of the land without edges, decoration, bits of the
; random number that choose the tile for the sea, and the four tiles for the sea.
sector_info:
    dw chunks_coast
    db CHUNKS_COAST, TILE_COAST_EDGE, TILE_PALMS, 3
    db TILE_EMPTY, TILE_WAVE1, TILE_EMPTY, TILE_WAVE2
    dw chunks_canyon
    db CHUNKS_CANYON, TILE_CANYON_EDGE, TILE_ROCKS, 3
    db TILE_SAND, TILE_SAND, TILE_SAND, TILE_SAND
    dw chunks_city
    db CHUNKS_CITY, TILE_CITY_EDGE, TILE_BLOCKS, 0
    db TILE_LANE, TILE_EMPTY, TILE_LANE, TILE_EMPTY

; IY = information about this sector.
get_sector:
    ld a, (sector)
    ld hl, sector_info
    ld de, 10
    call add_multiple
    push hl
    pop iy
    ret

; Fill the screen with ground.
init_ground:
    xor a
    ld (chunk_rows), a
    dec a
    ld (chunk_last), a
    ld hl, row_below
    ld bc, 47
    call clear_area
    call next_terrain_row
    ld hl, $8100
    ld (camera), hl
    ld b, 0
_row:
    push bc
    ld hl, (camera)
    dec hl
    ld (camera), hl
    call draw_ground_row
    pop bc
    djnz _row
    ret

; Draw the row of the ground at the top of the screen.
draw_ground_row:
    ld a, (camera)
    and 15
    cp 15
    call z, make_map_row
    ld hl, (camera)
    ld a, l
    and $F0
    ld e, a
    ld a, h
    and 1
    add a, MAP / 256
    ld d, a                         ; DE = cells
    ld c, l
    ld b, 0
    call shadow_address
    push hl
    pop iy
    ld a, c
    and 15
    ld (_offset + 1), a
    ld b, 16
_cell:
    ld a, (de)
    inc e
    ld c, a
    and $1F
    add a, tile_data / 256
    ld h, a
    ld a, c
    and $E0
_offset:
    or 0
    ld l, a
    ld a, (hl)
    ld (iy+0), a
    set 4, l
    ld a, (hl)
    ld (iy+1), a
    inc iy
    inc iy
    djnz _cell
    ret

; Move on by one row of terrain, and read the row after the next one.
next_terrain_row:
    ld hl, row_here
    ld de, row_below
    ld bc, 32
    ldir
    ld hl, chunk_rows
    ld a, (hl)
    or a
    jr nz, _read
    ; Choose the next chunk, but not the same as before.
    ld (hl), 8
    call get_sector
_choose:
    ld b, (iy+2)
    call random_below
    ld hl, chunk_last
    cp (hl)
    jr z, _choose
    ld (hl), a
    ld l, (iy+0)
    ld h, (iy+1)
    ld de, 64
    call add_multiple
    ld (chunk_pos), hl
    call random
    ld (chunk_flip), a
_read:
    ld hl, chunk_rows
    dec (hl)
    ld hl, (chunk_pos)
    ld de, row_above
    ld a, (chunk_flip)
    rrca
    ld a, $13                       ; INC DE
    jr nc, _direction
    ld e, (row_above + 15) & 255    ; Mirror it.
    ld a, $1B                       ; DEC DE
_direction:
    ld (_step1), a
    ld (_step2), a
    ld b, 8
_cells:
    ld a, (hl)
    and 15
    ld (de), a
_step1:
    inc de
    ld a, (hl)
    inc hl
    rrca
    rrca
    rrca
    rrca
    and 15
    ld (de), a
_step2:
    inc de
    djnz _cells
    ld (chunk_pos), hl
    ret

; Make the row of the map at the top of the screen.
make_map_row:
    call next_terrain_row
    call get_sector
    ld hl, (camera)
    ld a, l
    and $F0
    ld e, a
    ld a, h
    and 1
    add a, MAP / 256
    ld d, a                         ; DE = map
    ld hl, row_here
    ld b, 0                         ; B = column
_cell:
    ld a, (hl)
    cp C_LAND
    jr z, _land
    jr nc, _feature
    or a
    jr nz, _feature
    ; Sea: choose one of four tiles.
    call random
    and (iy+5)
    xor b
    and 3
    push hl
    push iy
    pop hl
    add a, 6
    add a, l
    ld l, a
    jr nc, _page
    inc h
_page:
    ld a, (hl)
    pop hl
    jr _store
_land:
    call edges
    push hl
    ld hl, edge_tiles
    add a, l
    ld l, a
    jr nc, _page3
    inc h
_page3:
    ld a, (hl)
    pop hl
    add a, (iy+3)
    jr _store
_feature:
    ld c, a
    cp C_DECORATION
    call nz, spawn_ground           ; Something to shoot at.
    ld a, TILE_EMPTY                ; Leave it out if there are too many.
    jr nz, _store
    ld a, c
    cp C_DECORATION
    ld a, (iy+4)
    jr z, _store
    push hl
    ld hl, feature_tiles - 1
    ld a, c
    add a, l
    ld l, a
    jr nc, _page2
    inc h
_page2:
    ld a, (hl)
    pop hl
_store:
    ; Rotated, because that makes it easier to get the address of the tile.
    rrca
    rrca
    rrca
    ld (de), a
    inc de
    inc hl
    inc b
    bit 4, b
    jr z, _cell
    ret

; Tile for every combination of edges.  The others do not appear.
edge_tiles:
    db 0, 1, 2, 3, 4, 0, 5, 0, 6, 7, 0, 0, 8

feature_tiles:
    db TILE_BOAT, TILE_EMPTY, TILE_EMPTY, TILE_TURRET, TILE_HANGAR, TILE_TANK

; A = edges of the land at HL, column B: 1 = north, 2 = east, 4 = south, 8 = west.
edges:
    push de
    push hl
    ld c, 0
    ld a, b
    or a
    jr z, _no_west
    dec hl
    ld a, (hl)
    inc hl
    cp C_LAND
_no_west:
    rl c                            ; Carry is clear at the border.
    push hl
    ld de, -16
    add hl, de
    ld a, (hl)
    pop hl
    cp C_LAND
    rl c
    ld a, b
    cp 15
    jr z, _no_east                  ; Carry is clear.
    inc hl
    ld a, (hl)
    dec hl
    cp C_LAND
_no_east:
    rl c
    ld de, 16
    add hl, de
    ld a, (hl)
    cp C_LAND
    rl c
    ld a, c
    pop hl
    pop de
    ret

; --- Missions ----------------------------------------------------------------

; Formations: enemy, number, frames between them, X of the first, distance between them.
; The later ones are more dangerous.
formations:
    db T_DART, 3, 14, 60, 28
    db T_SAUCER, 5, 16, 40, 0
    db T_DART, 4, 1, 40, 50
    db T_MINE, 3, 8, 50, 60
    db T_DART, 5, 10, 24, 44
    db T_SAUCER, 6, 12, 190, -24
    db T_WASP, 2, 20, 60, 100
    db T_GUNSHIP, 1, 1, 110, 0
    db T_SAUCER, 4, 1, 30, 50
    db T_DART, 6, 9, 118, 0
    db T_MINE, 5, 20, 20, 48
    db T_BOMBER, 1, 1, 100, 0
    db T_WASP, 4, 24, 30, 56
    db T_GUNSHIP, 2, 30, 50, 120
    db T_BOMBER, 2, 50, 40, 120

WAVE_COUNT:         equ 22

PHASE_WAVES:        equ 0
PHASE_CLEAR:        equ 1           ; All waves are done: wait for an empty sky.
PHASE_WARNING:      equ 2
PHASE_BOSS:         equ 3
PHASE_LEAVE:        equ 4           ; The ship flies away.
PHASE_DEAD:         equ 5
PHASE_DONE:         equ 6           ; Back to the hangar.
PHASE_LOST:         equ 7

; A mission is a sequence of random formations.  It is always the same one, because it
; only depends on this number.
init_script:
    ld a, (mission)
    add a, 200                      ; With this one, they get harder at a steady rate.
    ld (script), a
    ld a, WAVE_COUNT
    ld (script_left), a
    xor a
    ld (phase), a
    ld (wave_left), a
    ld (boss_hp), a
    ld a, 60
    ld (wave_wait), a
    ret

; Next number of the sequence in A.
next_script:
    ld hl, script
    ld a, (hl)
    add a, a
    add a, a
    add a, (hl)
    add a, 57
    ld (hl), a
    rrca
    rrca
    rrca
    rrca
    ret

; Decide what comes next.
update_script:
    ld a, (phase)
    or a
    jp nz, _after
    ld hl, wave_wait
    call count_down
    ret nz
    ld hl, wave_left
    ld a, (hl)
    or a
    jr z, _next_wave

    ; Next enemy of the formation.
    dec (hl)
    ld hl, (wave_info)
    push hl
    pop iy
    ld a, (wave_flip)
    or a
    ld a, (wave_x)
    jr z, _not_flipped
    neg
    add a, X_MAX
_not_flipped:
    ld c, a
    ld a, (iy+0)
    push iy
    call spawn_flying
    pop iy
    ld a, (wave_x)
    add a, (iy+4)
    ld (wave_x), a
    ld a, (wave_left)
    or a
    ld a, (iy+2)
    jr nz, _wait
    ld a, (wave_gap)
_wait:
    ld (wave_wait), a
    ret

_next_wave:
    ld hl, script_left
    ld a, (hl)
    or a
    jr z, _finished
    dec (hl)
    ; One of 8 formations.  Half of them get more difficult with every mission, the
    ; other half more slowly.
    call next_script
    ld b, a
    ld a, (mission)
    cp 7
    jr c, _window
    ld a, 7
_window:
    bit 7, b
    jr z, _harder
    srl a
_harder:
    ld c, a
    ld a, b
    and 7
    add a, c
    ld hl, formations
    ld de, 5
    call add_multiple
    ld (wave_info), hl
    inc hl
    ld a, (hl)
    ld (wave_left), a
    inc hl
    inc hl
    ld a, (hl)
    ld (wave_x), a
    ; Mirror image, and pause after it.
    call next_script
    ld c, a
    and 1
    ld (wave_flip), a
    ld a, c
    and $7E
    add a, 24
    ld (wave_gap), a
    ret
_finished:
    ld a, PHASE_CLEAR
    ld (phase), a
    ret

_after:
    ld hl, phase_timer
    dec a
    jr z, _clear
    dec a
    jr z, _warning
    dec a
    jr z, _boss
    dec a
    ret z                           ; The ship is flying away by itself.
    dec a
    ret nz
    ; Dead.
    call count_down
    ret nz
    ld a, PHASE_LOST
    ld (phase), a
    ret

_clear:
    ; Wait until nothing is flying any more.
    ld hl, ENEMIES
    ld de, O_SIZE
    ld b, ENEMY_COUNT
_look:
    ld a, (hl)
    or a
    jr z, _empty
    cp T_GROUND
    ret nz
_empty:
    add hl, de
    djnz _look
    ld a, (mission)
_modulo:
    sub 3
    jr nc, _modulo
    inc a                           ; -1: third mission of the sector
    jr nz, leave_mission
    ld a, PHASE_WARNING
    ld (phase), a
    ld a, 150
    ld (phase_timer), a
    ld hl, song_boss
    call play_music
    ld a, 2
    ld (hud_change), a
    jp prepare_boss
_warning:
    ld a, (hl)
    and 31
    jr nz, _quiet
    ld a, SFX_WARNING
    call play_sfx
_quiet:
    call count_down
    ret nz
    ld a, PHASE_BOSS
    ld (phase), a
    ld a, 2
    ld (hud_change), a
    jp spawn_boss
_boss:
    ld a, (boss_hp)
    or a
    ret nz
    ; Wait for the last explosion.
    ld a, (ENEMIES+O_TYPE)
    cp T_BOSS
    ret z
leave_mission:
    ld a, (PLAYER+O_TYPE)
    or a
    ret z
    ld a, PHASE_LEAVE
    ld (phase), a
    ret
