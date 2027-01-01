; --- The mountain ------------------------------------------------------------
;
; The mountain is a chain of pieces from mountain.txt.  Every piece starts above the last ledge
; of the one before, and ends with a ledge in its own top row, on the left or on the right.
; Pieces that start on the right are mirrored.  tools/solve.py shows that every one of them can
; be climbed.

PIECES_PER_ZONE:    equ 4

; Zone 5 is the summit, and then come the lessons of the practice climb: one piece and a camp each.
PRACTICE:           equ ZONE_COUNT + 1
PRACTICE_END:       equ PRACTICE + LESSON_COUNT
GROUND_ROWS:        equ 7           ; At the start, with the black rows at the bottom.
CAMERA_LINE:        equ 88          ; The higher climber stays below this row.
LOST_LINE:          equ 243         ; Who gets below this one is gone.

LOOSE_TIME:         equ 90          ; Frames until something loose breaks,
GONE_TIME:          equ 150         ; and until it is back.

WEATHER_ROCKS:      equ 1
WEATHER_WIND:       equ 2
WEATHER_SNOW:       equ 4

; Make the part of the mountain that starts in the current zone.  The climbers stand on the
; ground, at start_height.
new_mountain:
    call clear_screen
    ld hl, climber1
    ld de, climber1 + 1
    ld bc, rope_length - climber1 - 1
    ld (hl), 0
    ldir
    xor a
    ld (piece_left), a
    ld (camp_reached), a
    ld (lost), a
    ld (wind), a
    ld (active), a
    call random
    and 1
    ld (piece_side), a
    ld a, ROW_PARTS
    ld (row_part), a
    ld a, NONE
    ld (piece_last), a
    ld (new_row), a
    ld a, (zone)
    ld (zone_made), a
    call count_pieces
    ld (zone_left), a
    ld a, 150
    ld (wind_timer), a
    ld (rock_timer), a
    call random
    call new_wind

    ld hl, PIECE
    ld de, PIECE + 1
    ld bc, PIECE_ROWS * 32 - 1
    ld (hl), CELL_EMPTY
    ldir

    ; The ground.
    ld hl, MAP + (32 - GROUND_ROWS) * 32
    ld de, MAP + (32 - GROUND_ROWS) * 32 + 1
    ld bc, GROUND_ROWS * 32 - 1
    ld (hl), CELL_ROCK
    ldir
    ld b, 32 - GROUND_ROWS
_make:
    push bc
    ld a, b
    dec a
    call make_row
    pop bc
    djnz _make
    ld b, 32
_draw:
    push bc
    ld a, b
    dec a
    call draw_row
    pop bc
    djnz _draw

    ld ix, climber1
    ld b, 2
    ld c, 120
_climber:
    ld (ix + C_X + 1), c
    ld (ix + C_Y + 1), 8 * (32 - GROUND_ROWS) - 6
    ld (ix + C_STATE), STATE_STAND
    ld (ix + C_GRIP), GRIP_MAX
    ld a, 2
    sub b
    ld (ix + C_NUMBER), a
    ld de, C_SIZE
    add ix, de
    ld c, 138
    djnz _climber
    ld a, 1
    ld (climber2 + C_LEFT), a
    ld a, ROPE_MAX
    ld (rope_length), a
    ld (rope_limit), a
    ld hl, (start_height)
    ld de, 8 * (32 - GROUND_ROWS) - 6
    add hl, de
    ld (top_height), hl
    ld hl, 0
    ld (rope_sag), hl
    jp start_hud

; Put the next row of the mountain into row A of MAP.
make_row:
    push af
    ld a, (piece_left)
    or a
    call z, next_piece
    ld hl, piece_left
    dec (hl)
    ld l, (hl)
    ld h, 0
    call times_32
    ld de, PIECE
    add hl, de
    pop af
    push hl
    ld l, a
    ld h, 0
    call times_32
    ld de, MAP
    add hl, de
    ; Forget about loose cells in the row that was here.
    ld ix, looses
    ld b, LOOSE_COUNT
    ld de, L_SIZE
_loose:
    ld a, (ix + L_ADDRESS + 1)
    cp h
    jr nz, _keep
    ld a, (ix + L_ADDRESS)
    xor l
    and $E0
    jr nz, _keep
    ld (ix + L_ADDRESS + 1), a
    ld (ix + L_DRAW), a
_keep:
    add ix, de
    djnz _loose
    ex de, hl
    pop hl
    ld bc, 32
    ldir
    ; The next piece needs an empty buffer.
    ld b, 32
_clear:
    dec hl
    ld (hl), CELL_EMPTY
    djnz _clear
    ret

times_32:
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ret

; The graphics belong to the zone that is being made.  Keeps HL.
choose_look:
    ld a, (zone_made)
    cp ZONE_COUNT
    jr c, _set
    ld a, ZONE_COUNT - 1
    jr z, _set
    ld a, LOOK_COUNT - 1             ; Without much of a relief, for the instructions.
_set:
    ld (look), a
    ret

; A = pieces in zone A, without the camp.
count_pieces:
    cp PRACTICE
    ld a, PIECES_PER_ZONE
    ret c
    ld a, 1
    ret

; Choose the next piece.
next_piece:
    ld a, (zone_made)
    cp ZONE_COUNT
    jr z, _sky
    cp PRACTICE_END
    jr z, _sky
    ld hl, zone_left
    ld a, (hl)
    or a
    jr nz, _normal
    ; The end of this zone.
    ld hl, zone_made
    inc (hl)
    ld a, (hl)
    call count_pieces
    ld (zone_left), a
    call choose_look
    ld a, (hl)
    cp ZONE_COUNT
    ld a, PIECE_CAMP
    jr nz, load_piece
    ld a, PIECE_SUMMIT
    jr load_piece
_sky:
    ld a, PIECE_SKY
    jr load_piece
_normal:
    dec (hl)
    call choose_look
_again:
    call random
    and 7
    ld hl, zone_made
    ld b, (hl)
    inc b
    ld hl, zone_pieces - 8
    ld de, 8
_zone:
    add hl, de
    djnz _zone
    call add_hl_a
    ld a, (hl)
    ld hl, piece_last
    cp (hl)
    jr nz, _take
    ld c, a                         ; Not the same one twice, but a lesson has only one.
    ld a, (zone_made)
    cp PRACTICE
    ld a, c
    jr c, _again
_take:
    ld (hl), a

; Unpack piece A into PIECE, which is empty.
load_piece:
    add a, a
    ld hl, pieces
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld a, (hl)                      ; Rows, and three flags.
    inc hl
    push af
    and $1F
    ld (piece_left), a
    ld b, a
    pop af
    push af
    bit 6, a
    jr nz, _open
    ; Walls on both sides, with some edges.
    push hl
    ld hl, PIECE
    ld de, 30
    ld a, %01101001
_wall:
    ld (hl), CELL_ROCK
    inc l
    rrca
    jr nc, _smooth1
    ld (hl), CELL_ROCK
_smooth1:
    dec l
    add hl, de
    bit 2, a
    jr z, _smooth2
    ld (hl), CELL_ROCK
_smooth2:
    inc hl
    ld (hl), CELL_ROCK
    inc hl
    djnz _wall
    pop hl
_open:
    ld b, (hl)                      ; Rectangles
    inc hl
    inc b
    dec b
    jr z, _done
_rect:
    push bc
    call unpack_rect
    pop bc
    djnz _rect
_done:
    pop af
    push af
    bit 5, a
    call nz, unpack_texts
    pop af
    rlca
    ret nc
    ld hl, piece_side               ; It ends on the other side.
    ld a, (hl)
    xor 1
    ld (hl), a
    ret

; Put the texts at HL into PIECE: how many, and then row, column, length and characters for each.
unpack_texts:
    ld b, (hl)
    inc hl
_text:
    push bc
    ld a, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ld l, a
    ld h, 0
    call times_32
    ld a, (piece_side)
    or a
    jr z, _not_mirrored
    ld a, 32
    sub c
    sub b
    ld c, a
_not_mirrored:
    ld a, l
    or c
    ld l, a
    ld de, PIECE
    add hl, de
    ex de, hl
    pop hl
    ld c, b
    ld b, 0
    ldir
    pop bc
    djnz _text
    ret

; Put the rectangle at HL into PIECE, and go to the next one:
;   column + (height - 1) * 32, width - 1 + (kind and 7) * 32, row + (kind / 8) * 32
unpack_rect:
    ld a, (hl)
    inc hl
    ld c, a
    rlca
    rlca
    rlca
    and 7
    inc a
    ld ixh, a                       ; Height
    ld a, c
    and $1F
    ld c, a                         ; Column
    ld a, (hl)
    inc hl
    ld e, a
    and $1F
    ld b, a                         ; Width, less 1
    ld a, e
    rlca
    rlca
    rlca
    and 7
    ld e, a
    ld a, (hl)
    inc hl
    push hl
    ld d, a
    and $E0
    rrca
    rrca
    or e
    ld ixl, a                       ; Kind
    ld a, (piece_side)
    or a
    jr z, _not_mirrored
    ld a, 31
    sub c
    sub b
    ld c, a
_not_mirrored:
    inc b
    ld a, d
    and $1F
    ld l, a
    ld h, 0
    call times_32
    ld a, l
    or c
    ld l, a
    ld de, PIECE
    add hl, de
    ld a, ixl
_row:
    push hl
    push bc
_cell:
    ld (hl), a
    inc hl
    djnz _cell
    pop bc
    pop hl
    ld de, 32
    add hl, de
    dec ixh
    jr nz, _row
    pop hl
    ret

; --- Drawing it --------------------------------------------------------------

; Draw the row that has just been made.  This takes 4 frames, one for each quarter: it stays
; below the status line until the camera has moved by 8 more pixels, and that takes as long.
ROW_PARTS:          equ 4
draw_new_row:
    ld hl, row_part
    ld a, (hl)
    cp ROW_PARTS
    jr z, _wait
    inc (hl)
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, (row_drawn)
    call draw_part
    ld hl, row_part
    ld a, (hl)
    cp ROW_PARTS
    ret nz
_wait:
    ; The next one starts in the next frame, because making it also takes time.
    ld a, (new_row)
    cp NONE
    ret z
    ld (row_drawn), a
    ld (hl), 0
    ld a, NONE
    ld (new_row), a
    ret

; Draw row A of MAP.
draw_row:
    ld c, 0
_part:
    push af
    call draw_part
    pop af
    bit 5, c
    jr z, _part
    ret

; Draw 8 cells of row A, from byte column C on.  C goes to the next ones.
draw_part:
    ld l, a
    add a, a
    add a, a
    add a, a
    ld b, a
    push hl
    ld de, $0808
    call mark_area
    pop hl
    ld h, 0
    call times_32
    ld a, l
    or c
    ld l, a
    ld de, MAP
    add hl, de
_cell:
    call draw_cell
    inc hl
    inc c
    ld a, c
    and 7
    jr nz, _cell
    ret

; Draw the cell HL of MAP at row B, byte column C, which are marked by the caller.  Keeps BC and HL.
draw_cell:
    push hl
    push bc
    push hl
    ; The cell below
    ld a, h
    and 3
    ld h, a
    ld de, 32
    add hl, de
    ld a, h
    and 3
    or MAP / 256
    ld h, a
    ld a, (hl)
    ld (cell_below), a
    pop hl
    ld a, (hl)
    or a
    jr z, _empty
    cp CELL_LETTERS
    jr nc, _letter
    ; The ends look different from the middle.
    ld d, a
    ld e, 0
    dec hl
    ld a, (hl)
    inc hl
    cp d
    jr nz, _left_end
    ld e, 8
_left_end:
    inc hl
    ld a, (hl)
    dec hl
    cp d
    jr nz, _right_end
    set 4, e
_right_end:
    push hl
    ld a, (look)
    rrca
    rrca
    rrca
    add a, d
    add a, d
    ld hl, looks
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    add a, e                        ; The tiles of one kind are in the same page.
    ld l, a
    jr _tile
_letter:
    push hl
    sub CELL_LETTERS
    ld l, a
    ld h, 0
    ld de, font_data
    jr _times_8
_empty:
    push hl
    ; Plants or stones grow on some of the ledges.
    ld a, (cell_below)
    dec a                           ; CELL_LEDGE
    jr nz, _bare
    call speck_random
    and 7
    cp 3
    jr nc, _bare
    ld e, a
    ld a, (look)
    ld d, a
    add a, a
    add a, d
    add a, e                        ; 3 for every look
    ld l, a
    ld h, 0
    ld de, plants
    jr _times_8
_bare:
    ; Nothing next to a hold or a ledge, or right above it, so that they are easy to see.
    ld a, (cell_below)
    or a
    jr nz, _blank
    dec hl
    ld a, (hl)
    inc hl
    inc hl
    or (hl)
    jr z, _relief
_blank:
    ld hl, 0                        ; The first tile is empty.
    ld de, relief_tiles
    jr _tile_at
_relief:
    ; The relief repeats after 16 columns and 8 rows, but not at the same place.
    ld a, b
    rlca
    rlca
    and 3
    ld d, a
    add a, a
    add a, a
    add a, d
    add a, c
    and $0F
    ld e, a
    ld a, b
    and $38
    add a, a
    or e
    ld e, a
    ld a, (look)
    srl a
    ld d, a
    jr nc, _even
    set 7, e
_even:
    ld hl, relief_maps
    add hl, de
    ld l, (hl)
    ld h, 0
    ld de, relief_tiles
_times_8:
    add hl, hl
    add hl, hl
    add hl, hl
_tile_at:
    add hl, de
_tile:
    ex de, hl
    call shadow_address
    push hl
    rept 8
    ld a, (de)
    inc de
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    ld a, l                         ; Cells do not cross the end of a page.
    add a, 32
    ld l, a
    endm
    pop de                          ; Address in SHADOW
    pop hl
    ; Lines between rock and everything else.
    ld a, (cell_below)
    ld b, a
    ld a, (hl)
    cp CELL_ROCK
    jr nz, _not_rock
    cp b
    jr z, _done
    ld a, e
    add a, 7 * 32
    ld e, a
    jr _line
_not_rock:
    ld a, b
    cp CELL_ROCK
    jr nz, _done
    inc d                           ; First row of the next cell.
    res 5, d
_line:
    ld a, $FF
    ld (de), a
    set 5, d
    ld (de), a
    ; Mark it.
    pop bc
    push bc
    ld a, d
    and $1F
    ld d, a
    ld a, e
    and $E0
    or d
    rlca
    rlca
    rlca
    ld b, a
    ld de, $0101
    call mark_area
_done:
    pop bc
    pop hl
    ret

; --- Loose ledges and holds --------------------------------------------------

; Somebody holds on to, or stands on, the loose cell at row B, column C.  Keeps BC and DE.
loosen:
    push bc
    push de
    call map_address
    ld a, (hl)
_first:
    dec hl                          ; Find its left end.
    cp (hl)
    jr z, _first
    inc hl
    ld c, a
    ex de, hl
    ld hl, looses
    ld b, LOOSE_COUNT
_known:
    ld a, (hl)
    inc hl
    cp e
    jr nz, _other
    ld a, (hl)
    cp d
    jr z, _return
_other:
    push de
    ld de, L_SIZE - 1
    add hl, de
    pop de
    djnz _known
    ld hl, looses + 1
    ld b, LOOSE_COUNT
_find:
    ld a, (hl)
    or a
    jr z, _free
    push de
    ld de, L_SIZE
    add hl, de
    pop de
    djnz _find
    jr _return
_free:
    ld (hl), d
    dec hl
    ld (hl), e
    inc hl
    inc hl
    ld (hl), c                      ; L_CELL
    ld b, 0
    ld a, c
_count:
    inc b
    inc e
    ld c, a
    ld a, (de)
    cp c
    jr z, _count
    inc hl
    ld (hl), b                      ; L_WIDTH
    inc hl
    ld (hl), LOOSE_TIME
    inc hl
    ld (hl), 0
    inc hl
    ld (hl), 0
    ld a, SFX_LOOSE
    call play_sfx
_return:
    pop de
    pop bc
    ret

update_looses:
    ld ix, looses
    ld b, LOOSE_COUNT
_loose:
    push bc
    ld a, (ix + L_ADDRESS + 1)
    or a
    jr z, _next
    dec (ix + L_TIMER)
    jr z, _change
    ; It crumbles first.
    ld a, (ix + L_GONE)
    or a
    jr nz, _next
    ld a, (ix + L_TIMER)
    and 15
    call z, loose_dust
    jr _next
_change:
    ld (ix + L_DRAW), 1
    ld l, (ix + L_ADDRESS)
    ld h, (ix + L_ADDRESS + 1)
    ld b, (ix + L_WIDTH)
    ld a, (ix + L_GONE)
    or a
    ld a, (ix + L_CELL)
    jr nz, _back
    ld (ix + L_GONE), 1
    ld (ix + L_TIMER), GONE_TIME
    xor a
    call _fill
    call loose_dust
    ld a, SFX_BREAK
    call play_sfx
    jr _next
_back:
    call _fill
    ld (ix + L_ADDRESS + 1), 0      ; The address stays in L_DRAW until it is drawn.
    ld (ix + L_DRAW), h
_next:
    pop bc
    ld de, L_SIZE
    add ix, de
    djnz _loose
    ret
_fill:
    ld (hl), a
    inc l
    djnz _fill
    ret

; Dust below the loose cells IX.
loose_dust:
    ld a, (ix + L_ADDRESS + 1)
    ld h, a
    ld a, (ix + L_ADDRESS)
    ld l, a
    and $1F
    add a, a
    add a, (ix + L_WIDTH)
    add a, a
    add a, a
    ld c, a
    ld a, l
    srl h
    rra
    srl h
    rra
    and $F8
    add a, 4
    ld b, a

; Dust at row B, column C.
make_burst:
    ld a, b
    ld (burst_y), a
    ld a, c
    ld (burst_x), a
    ld a, 1
    ld (burst), a
    ret

; Draw the loose cells that have changed.
draw_looses:
    ld ix, looses
    ld b, LOOSE_COUNT
_loose:
    push bc
    ld a, (ix + L_DRAW)
    or a
    jr z, _next
    ld h, (ix + L_ADDRESS + 1)
    cp 1
    jr z, _broken
    ld h, a                         ; It is back.
_broken:
    ld (ix + L_DRAW), 0
    ld l, (ix + L_ADDRESS)
    ld a, l
    and $1F
    ld c, a
    push hl
    ld a, l
    srl h
    rra
    srl h
    rra
    and $F8
    ld b, a
    pop hl
    ld e, (ix + L_WIDTH)
    ld d, 8
    push hl
    call mark_area
    pop hl
_cell:
    push de
    call draw_cell
    pop de
    inc hl
    inc c
    dec e
    jr nz, _cell
_next:
    pop bc
    ld de, L_SIZE
    add ix, de
    djnz _loose
    ret

; --- Weather -----------------------------------------------------------------

; A = WEATHER_* of the current zone.
weather:
    ld a, (zone)
    ld hl, _zones
    call add_hl_a
    ld a, (hl)
    ret
_zones:
    db 0, WEATHER_ROCKS, WEATHER_WIND, WEATHER_SNOW
    db WEATHER_ROCKS | WEATHER_WIND | WEATHER_SNOW, 0
    ds LESSON_COUNT + 1, 0

WIND:               equ 6
WIND_TIME:          equ 160
CALM_TIME:          equ 220
WIND_WARNING:       equ 60

update_wind:
    call weather
    and WEATHER_WIND
    jr nz, _windy
    ld (wind), a
    ret
_windy:
    ld hl, wind_timer
    dec (hl)
    ret nz
    ld a, (wind)
    or a
    jr nz, _calm
    ld (hl), WIND_TIME
    ld a, (wind_next)
    ld (wind), a
    ld a, SFX_WIND
    jp play_sfx
_calm:
    ld (hl), CALM_TIME
    xor a
    ld (wind), a
    call random

; Bit 7 of A decides which way it blows next.
new_wind:
    rla
    ld a, WIND
    jr nc, _right
    neg
_right:
    ld (wind_next), a
    ret

ROCK_WARNING:       equ 50          ; Frames
ROCK_TOP:           equ 14

update_rocks:
    call weather
    and WEATHER_ROCKS
    jr z, _no_new_ones
    ld hl, rock_timer
    dec (hl)
    jr nz, _no_new_ones
    call random
    and 127
    add a, 110
    ld (hl), a
    ld ix, rocks
    ld b, ROCK_COUNT
    ld de, R_SIZE
_find:
    ld a, (ix + R_STATE)
    or a
    jr z, _free
    add ix, de
    djnz _find
    jr _no_new_ones
_free:
    ; Above one of the climbers.
    ld (ix + R_STATE), 1
    ld (ix + R_TIMER), ROCK_WARNING
    ld (ix + R_VY), a
    ld (ix + R_VY + 1), a
    call random
    ld b, a
    ld a, (climber1 + C_X + 1)
    bit 7, b
    jr z, _first
    ld a, (climber2 + C_X + 1)
_first:
    ld c, a
    ld a, b
    and 31
    add a, c
    sub 16
    cp 20
    jr nc, _not_left
    ld a, 20
_not_left:
    cp 236
    jr c, _not_right
    ld a, 236
_not_right:
    ld (ix + R_X), a
_no_new_ones:
    ld ix, rocks
    ld b, ROCK_COUNT
_rock:
    push bc
    ld a, (ix + R_STATE)
    or a
    call nz, update_rock
    pop bc
    ld de, R_SIZE
    add ix, de
    djnz _rock
    ret

update_rock:
    dec a
    jr nz, _falls
    ld a, (camera)
    add a, ROCK_TOP
    ld (ix + R_Y + 1), a
    dec (ix + R_TIMER)
    ret nz
    ld (ix + R_STATE), 2
    ret
_falls:
    ld l, (ix + R_VY)
    ld h, (ix + R_VY + 1)
    ld de, 14
    add hl, de
    ld a, h
    cp 3
    jr nc, _fast
    ld (ix + R_VY), l
    ld (ix + R_VY + 1), h
_fast:
    ld e, (ix + R_Y)
    ld d, (ix + R_Y + 1)
    add hl, de
    ld (ix + R_Y), l
    ld (ix + R_Y + 1), h
    ld a, (camera)
    ld b, a
    ld a, h
    sub b
    cp 238
    jr nc, _gone
    ; It breaks on ledges.
    ld b, h
    ld c, (ix + R_X)
    call cell_at
    and F_SUPPORT
    jr nz, _breaks
    ld iy, climber1
    call rock_hits
    jr c, _breaks
    ld iy, climber2
    call rock_hits
    ret nc
_breaks:
    ld b, (ix + R_Y + 1)
    ld c, (ix + R_X)
    call make_burst
    ld a, SFX_ROCK
    call play_sfx
_gone:
    ld (ix + R_STATE), 0
    ret

; Carry if the rock IX hits climber IY.  Holding on tight helps, but costs strength.
rock_hits:
    ld a, (ix + R_X)
    sub (iy + C_X + 1)
    ld c, a
    add a, 7
    cp 15
    ret nc
    ld a, (ix + R_Y + 1)
    sub (iy + C_Y + 1)
    add a, 9
    cp 18
    ret nc
    ld a, (iy + C_STATE)
    cp STATE_AIR
    jr z, _falls
    ld a, (iy + C_HOLDS)
    or a
    jr z, _falls
    ld a, (iy + C_GRIP)
    sub 50
    jr nc, _strong
    ld a, 1
_strong:
    ld (iy + C_GRIP), a
    scf
    ret
_falls:
    ld (iy + C_STATE), STATE_AIR
    ld (iy + C_STUN), 25
    ld (iy + C_THROUGH), 10
    ld (iy + C_VY), 0
    ld (iy + C_VY + 1), 1
    ; Away from the rock.
    ld hl, -$C0
    bit 7, c
    jr z, _side
    ld hl, $C0
_side:
    ld (iy + C_VX), l
    ld (iy + C_VX + 1), h
    scf
    ret

; --- Camera ------------------------------------------------------------------

; The camera only goes up.  As the climbers are never further apart than the rope allows,
; both of them stay in the picture as long as one of them holds on.
update_camera:
    ld a, (camera)
    ld c, a
    ld a, (climber1 + C_Y + 1)
    sub c
    ld b, a
    ld a, (climber2 + C_Y + 1)
    sub c
    cp b
    jr c, _higher
    ld a, b
_higher:
    ld b, a
    ld a, CAMERA_LINE
    sub b
    ret c
    ret z
    ; Faster if there is more left.
    dec a
    srl a
    srl a
    srl a
    inc a
    cp 3
    jr c, _rows
    ld a, 2                         ; See draw_new_row.
_rows:
    ld b, a
    ld hl, scrolled
    add a, (hl)
    ld (hl), a
    ld hl, (top_height)
    ld e, b
    ld d, 0
    add hl, de
    ld (top_height), hl
    ld a, c
    sub b
    ld (camera), a
    ld b, a
    xor c
    and $F8
    ret z
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    ld (new_row), a
    jp make_row

; Find the highest safe place so far, and see whether somebody is gone or both are in a camp.
update_height:
    ld ix, climber1
    call _climber
    ld ix, climber2
    call _climber
    ld a, (climber1 + C_STATE)
    dec a
    ret nz
    ld a, (climber2 + C_STATE)
    dec a
    ret nz
    ld hl, climber1 + C_FLAGS
    ld a, (climber2 + C_FLAGS)
    and (hl)
    and F_CAMP
    ret z
    ; Every camp counts once.
    ld a, (zone)
    ld hl, zone_made
    cp (hl)
    ret nc
    ld a, 1
    ld (camp_reached), a
    ret
_climber:
    ld a, (camera)
    ld b, a
    ld a, (ix + C_Y + 1)
    sub b
    cp LOST_LINE
    jr c, _visible
    ld hl, lost
    ld (hl), 1
_visible:
    ld e, a
    ld d, 0
    ld a, (ix + C_STATE)
    or a
    ret z
    ld hl, (top_height)
    sbc hl, de
    ld de, (height)
    or a
    sbc hl, de
    ret c
    add hl, de
    ld (height), hl
    ret
