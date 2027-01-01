; --- Levels ------------------------------------------------------------------
;
; A level in data.asm consists of:
;
;   its name and a hint, both with a 0 at the end
;   units of water (word), number of digs, and the least number of them that is known to be enough
;   number of sources, and the column and row of each of them
;   number of buckets, and for each of them: column (even), row, 0 = bucket or 1 = switch, and goal
;   the tiles without the border: bytes with the kind in bits 7-5, and how often it follows, less 1

RESULT_WON:         equ 1
RESULT_AGAIN:       equ 2           ; Start again from the beginning,
RESULT_BACK:        equ 3           ; ... or with everything that was dug before the water came.
RESULT_QUIT:        equ 4

SINK_LAVA:          equ $80
SINK_DRAIN:         equ $81

; Buckets and switches.
B_ADDRESS:          equ 0           ; In SHADOW.
B_SWITCH:           equ 2
B_GOAL:             equ 3
B_FILL:             equ 4
B_HEIGHT:           equ 5           ; How high it is filled on the screen, in pixels.
B_PART:             equ 6           ; Fraction of the next pixel, in units of 1 / goal.
B_NUMBER:           equ 7           ; What is missing, in units of 10, rounded up.
B_SIZE:             equ 8

BUCKET_PIXELS:      equ 14          ; Height of the contents.

; HL = level A.
find_level:
    add a, a
    ld hl, level_table
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

skip_text:
    ld a, (hl)
    inc hl
    or a
    jr nz, skip_text
    ret

; Prepare the current level, and draw it in SHADOW.
load_level:
    ; No water, and nothing in the planes.  Their last pages stay as they are.
    ld hl, WATER
    call _clear
    ld hl, RIGHT
    call _clear
    ld hl, SOLID
    call _clear
    ld hl, SHOWN
    call _clear
    ld hl, AWAKE
    ld bc, 2                        ; AWAKE, RECENT and MOVED.
    call _page
    ld hl, ticks
    ld b, level - ticks             ; These variables, and the following ones.
    ld a, (plan_count)
    ld c, a
    call _clear_page
    ld a, c
    ld (plan_count), a
    ld a, SINKS & 255
    ld (sinks_end), a
    ld a, (level)
    call find_level
    call skip_text
    ld (hint), hl
    call skip_text
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (water_left), de
    ld (spare), de
    ld a, (hl)
    inc hl
    ld (digs_left), a
    ld a, (hl)
    inc hl
    ld (par), a
    ; The tiles come last, but the other things are drawn over them.
    push hl
    ld a, (hl)
    inc hl
    add a, a
    call add_hl_a
    ld a, (hl)
    inc hl
    add a, a
    add a, a
    call add_hl_a
    ex de, hl
    ld hl, MAP
    ld bc, TILE_ROWS * 4            ; B = 0: 256 times
_rock:
    rept 8
    ld (hl), TILE_ROCK
    inc hl
    endm
    dec c
    jr nz, _rock
    ld hl, MAP + TILE_COLUMNS + 1
_run:
    ld a, (de)
    inc de
    ld c, a
    and 31
    inc a
    ld b, a
    ld a, c
    rlca
    rlca
    rlca
    and 7
_tile:
    ld (hl), a
    inc hl
    ld c, a
    ld a, l
    and 31
    cp 31
    ld a, c
    jr nz, _same_row
    inc hl
    inc hl
_same_row:
    djnz _tile
    ld a, h
    cp (MAP + 27 * 32) / 256
    jr c, _run
    ld a, l
    cp (MAP + 27 * 32) & 255
    jr c, _run
    pop hl
    ld b, (hl)
    inc hl
    ld a, b
    ld (source_count), a
    ld ix, sources
    call _sources
    ld a, (hl)
    inc hl
    ld (bucket_count), a
    ld b, a
    or a
    ld ix, buckets
    call nz, _buckets
    ; Everything else.
    ld de, 0
_all:
    call make_solid
    call draw_tile
    inc e
    bit 5, e
    jr z, _all
    ld e, 0
    inc d
    ld a, d
    cp TILE_ROWS
    jr c, _all
    call finish_buckets
    ; Do again what was done before the water came.
    ld hl, plan
    ld a, (plan_count)
    or a
    ret z
    ld b, a
_again:
    push bc
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    call dig_tile
    pop hl
    pop bc
    djnz _again
    ret
_clear:
    ld c, ROWS / 16
    ld b, 0
_page:
    call _clear_page
    dec c
    jr nz, _page
    ret
_clear_page:
    ld (hl), 0
    inc hl
    djnz _clear_page
    ret

; B sources at HL.
_sources:
    push bc
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    call map_address
    ld (hl), TILE_OBJECT + 1
    call solid_address
    ld a, h
    sub (SOLID - WATER) / 256
    ld h, a
    ld a, l
    add a, 64                       ; The cells below it.
    ld l, a
    jr nc, _page_ok
    inc h
_page_ok:
    ld (ix), l
    ld (ix + 1), h
    ld a, e
    and 1
    ld (ix + 2), a
    ld bc, 3
    add ix, bc
    pop hl
    pop bc
    djnz _sources
    ret

; B buckets at HL.
_buckets:
    push bc
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (ix + B_ADDRESS), e
    ld a, d
    or SHADOW / 256
    ld (ix + B_ADDRESS + 1), a
    ld a, (hl)
    inc hl
    ld (ix + B_SWITCH), a
    ld c, (hl)
    inc hl
    ld (ix + B_GOAL), c
    push hl
    or a
    jr nz, _switch
    ld hl, buckets_left
    inc (hl)
    ld hl, (spare)
    ld b, 0
    sbc hl, bc                      ; Carry is clear.
    ld (spare), hl
    ld b, 4
    jr _columns
_switch:
    ld hl, switches_left
    inc (hl)
    ld b, 2
_columns:
    push de
    ld c, 3
_mark:
    push bc
    push de
_mark_tile:
    call map_address
    ld (hl), TILE_OBJECT
    inc e
    djnz _mark_tile
    pop de
    inc d
    pop bc
    dec c
    jr nz, _mark
    pop de
    xor a
    ld (ix + B_FILL), a
    ld (ix + B_HEIGHT), a
    ld (ix + B_PART), a
    ld bc, B_SIZE
    add ix, bc
    pop hl
    pop bc
    djnz _buckets
    ret

; --- Tiles -------------------------------------------------------------------
;
; E = column and D = row of a tile in all of these.  They keep DE, and change the rest.

; HL = address of the tile in MAP.
map_address:
    ld a, d
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or MAP / 256
    ld h, a
    ld a, l
    and $E0
    or e
    ld l, a
    ret

; HL = address of its first row in SOLID, A = the cells in it.
solid_address:
    ld a, d
    rrca
    rrca
    ld l, a
    and 7
    or SOLID / 256
    ld h, a
    ld a, l
    and $C0
    ld l, a
    ld a, e
    rra
    and 15
    or l
    ld l, a
    bit 0, e
    ld a, $0F
    ret z
    ld a, $F0
    ret

; Z is set if the tile above is the same, which means that this one is not the surface of the lava.
is_deep:
    call map_address
    ld a, (hl)
    ld bc, -32
    add hl, bc
    cp (hl)
    ret

; Set the cells of the tile in SOLID.  Lava and drains swallow what reaches their second row.
make_solid:
    call map_address
    ld a, (hl)
    cp TILE_OBJECT
    ret z                           ; See finish_buckets.
    ld b, 0
    or a
    jr z, _set
    cp TILE_OPEN
    jr z, _set
    ld b, $F
    cp TILE_LAVA
    jr z, _liquid
    cp TILE_DRAIN
    jr nz, _set
_liquid:
    push bc
    call is_deep
    pop bc
    jr z, _set
    ld b, $C
    add a, SINK_LAVA - TILE_LAVA
    push af
    call solid_address
    ld c, a
    ld a, l
    add a, 16
    ld l, a
    ld a, h
    sub (SOLID - WATER) / 256
    ld h, a
    pop af
    call add_sink
_set:
    call solid_address
    ld c, a
_row:
    srl b
    ld a, (hl)
    jr c, _solid
    or c
    xor c
    jr _store
_solid:
    or c
_store:
    ld (hl), a
    ld a, l
    add a, 16
    ld l, a
    and $30
    jr nz, _row
    ret

; Water in the cells C of the byte at HL goes to A: a bucket, or SINK_*.
add_sink:
    push de
    ex de, hl
    ld hl, sinks_end
    ld l, (hl)
    ld h, SINKS / 256
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld (hl), c
    inc l
    ld (hl), a
    inc l
    ld a, l
    ld (sinks_end), a
    pop de
    ret

; Draw the tile, and mark it as changed.
draw_tile:
    call map_address
    ld a, (hl)
    cp TILE_OBJECT
    ret z
    cp TILE_ROCK
    jr z, _rock
    cp TILE_LAVA
    jr nz, _picture
    push af
    call is_deep
    pop hl
    ld a, h
    jr z, _picture
    ld a, TILE_OBJECT               ; The picture of the surface.
    jr _picture
    ; Rock with nothing but rock around it is nearly black, so that the caves stand out.
_rock:
    ld a, e
    sub 2
    cp TILE_COLUMNS - 4
    jr nc, _bricks                  ; The edge of the field is always shown.
    ld a, d
    sub 2
    cp TILE_ROWS - 4
    jr nc, _bricks
    ld bc, -(TILE_COLUMNS + 1)
    add hl, bc
    ld c, 3
_line:
    ld b, 3
_near:
    ld a, (hl)
    inc hl
    cp TILE_ROCK
    jr nz, _bricks
    djnz _near
    ld a, TILE_COLUMNS - 3
    call add_hl_a
    dec c
    jr nz, _line
    ld a, TILE_DEEP
    jr _picture
_bricks:
    ld a, TILE_ROCK
_picture:
    push af
    add a, a
    add a, a
    add a, a
    ld hl, tile_pictures
    call add_hl_a
    push de
    push hl
    call shadow_address
    pop de
    ld b, 4
    push hl
    call touch
    ld bc, 8 * 256 + 32
_row:
    ld a, (de)
    inc de
    ld (hl), a
    ld a, l
    add a, c
    ld l, a
    djnz _row
    pop hl
    pop de
    pop af
    cp TILE_EARTH
    ret nz
    ; The edge of the ground, where there is nothing beside it.
    push hl
    call map_address
    ex (sp), hl
    pop ix
    ld a, (ix - 32)
    call is_free
    jr nz, _below
    ld a, (hl)
    or $DB
    ld (hl), a
_below:
    ld a, (ix + 32)
    call is_free
    jr nz, _left
    push hl
    ld a, l
    add a, 7 * 32
    ld l, a
    ld a, (hl)
    or $DB
    ld (hl), a
    pop hl
_left:
    ld a, (ix - 1)
    ld c, $01
    call is_free
    call z, _side
    ld a, (ix + 1)
    ld c, $80
    call is_free
    ret nz
_side:
    push hl
    ld b, 8
_pixel:
    ld a, b
    cp 3
    jr z, _gap
    cp 6
    jr z, _gap
    ld a, (hl)
    or c
    ld (hl), a
_gap:
    ld a, l
    add a, 32
    ld l, a
    djnz _pixel
    pop hl
    ret

; Z is set if the tile A is empty.
is_free:
    or a
    ret z
    cp TILE_OPEN
    ret

; HL = address of the tile in SHADOW.
shadow_address:
    ld a, d
    or SHADOW / 256
    ld h, a
    ld l, e
    ret

; Change the tile to A, and show it.  The water around it wakes up.
change_tile:
    push af
    call map_address
    pop af
    ld (hl), a
    call make_solid
    call draw_tile
    dec e
    call draw_tile
    inc e
    inc e
    call draw_tile
    dec e
    dec d
    call draw_tile
    inc d
    inc d
    call draw_tile
    dec d
    ; The pair of bytes, and those beside it, from the row above on.
    ld a, e
    rra
    push de
    call wake_bit
    pop de
    ld c, a
    add a, a
    or c
    srl c
    or c
    ld c, a
    ld a, d
    add a, a
    add a, a
    dec a
    ld l, a
    ld h, AWAKE / 256
    ld b, 5
_row:
    call wake
    inc l
    djnz _row
    ret

; Dig at a tile that is earth.
dig_tile:
    ld hl, digs_left
    dec (hl)
    ld hl, digs_made
    inc (hl)
    xor a
    jr change_tile

; Open all doors.
open_doors:
    ld de, $0101
_tile:
    call map_address
    ld a, (hl)
    cp TILE_DOOR
    ld a, TILE_EMPTY
    call z, change_tile
    inc e
    ld a, e
    cp TILE_COLUMNS - 1
    jr c, _tile
    ld e, 1
    inc d
    ld a, d
    cp TILE_ROWS - 1
    jr c, _tile
    ld a, SFX_DOOR
    jp play_sfx

; --- Buckets -----------------------------------------------------------------
;
; A bucket is 32 x 24 pixels large, and a switch 16 x 24.  Water falls into the opening between the
; walls, 3 cells high, and the third row takes it.  Below that are the contents.

; IX = bucket A.  Changes DE.
find_bucket:
    add a, a
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld ix, buckets
    add ix, de
    ret

; Set the cells and sinks of all buckets, and draw them.
finish_buckets:
    ld hl, bucket_count
    ld b, (hl)
    inc b
    jr _next
_bucket:
    push bc
    ld a, (bucket_count)
    sub b
    push af
    call find_bucket
    ld e, (ix + B_ADDRESS)
    ld a, (ix + B_ADDRESS + 1)
    and $1F
    ld d, a
    call solid_address
    pop de                          ; D = number of the bucket.
    ld a, (ix + B_SWITCH)
    or a
    ld e, $81                       ; The walls.
    jr nz, _last
    ld e, $01
    push hl
    call _column
    pop hl
    inc l
    ld e, $80
_last:
    call _column
    call draw_bucket
    pop bc
_next:
    djnz _bucket
    ret

; One byte column at HL.
_column:
    ld b, 12
_row:
    ld a, b
    cp 10
    ld a, e
    jr nc, _wall
    ld a, $FF
_wall:
    ld (hl), a
    ld a, b
    cp 10
    jr nz, _no_sink
    push hl
    ld a, h
    sub (SOLID - WATER) / 256
    ld h, a
    ld a, e
    cpl
    ld c, a
    ld a, d
    call add_sink
    pop hl
_no_sink:
    push bc
    ld bc, 16
    add hl, bc
    pop bc
    djnz _row
    ret

; Another unit for bucket IX, which is not full.
fill_bucket:
    ld a, (ix + B_SWITCH)
    or a
    jr z, _counts
    ld hl, (spare)
    dec hl
    ld (spare), hl
_counts:
    inc (ix + B_FILL)
    ld b, (ix + B_HEIGHT)
    ld a, (ix + B_PART)
    add a, BUCKET_PIXELS
_pixel:
    cp (ix + B_GOAL)
    jr c, _part
    sub (ix + B_GOAL)
    inc b
    jr _pixel
_part:
    ld (ix + B_PART), a
    ld a, b
    cp (ix + B_HEIGHT)
    ld (ix + B_HEIGHT), a
    jr z, _number
    ; The tone rises with the water.
    add a, a
    cpl
    add a, 40
    ld (sfx_data + SFX_FILL * 6 + 3), a
    ld a, SFX_FILL
    call play_sfx
    call draw_bucket
    ld a, (ix + B_FILL)
    cp (ix + B_GOAL)
    ret nz
    ld a, SFX_FULL
    call play_sfx
    ld hl, buckets_left
    ld a, (ix + B_SWITCH)
    or a
    jr z, _full
    ld hl, switches_left
_full:
    dec (hl)
    ret nz
    or a
    ret z
    jp open_doors
_number:
    call count_tens
    cp (ix + B_NUMBER)
    ret z
    jr draw_bucket

; A = tens of units that bucket IX still needs, rounded up.
count_tens:
    ld a, (ix + B_GOAL)
    sub (ix + B_FILL)
    ld b, 0
_ten:
    jr z, _done
    jr c, _done
    inc b
    sub 10
    jr _ten
_done:
    ld a, b
    ret

; Draw bucket IX.
draw_bucket:
    call count_tens
    ld (ix + B_NUMBER), a
    ld l, (ix + B_ADDRESS)
    ld h, (ix + B_ADDRESS + 1)
    push hl
    ld b, 12
    call touch
    inc l
    bit 0, (ix + B_SWITCH)
    jr nz, _narrow
    inc l
    inc l
_narrow:
    ld b, 12
    call touch
    pop hl
    push hl
    ld b, 24
_row:
    push hl
    ld a, b
    cp 3
    ld e, $FF
    ld a, e
    ld d, e
    jr c, _left                     ; The bottom,
    ld a, b
    sub 5
    jr c, _empty                    ; a gap,
    cp (ix + B_HEIGHT)              ; and the contents.
    jr c, _wet
_empty:
    inc e
_wet:
    ld a, e
    and $0F
    or $C0
    ld d, a
    ld a, e
    and $F0
    or $03
_left:
    ld (hl), a
    inc l
    bit 0, (ix + B_SWITCH)
    jr nz, _right
    ld (hl), e
    inc l
    ld (hl), e
    inc l
_right:
    ld (hl), d
    pop hl
    ld de, 32
    add hl, de
    djnz _row
    pop hl
    ld de, 9 * 32
    add hl, de
    ld de, switch_picture
    ld a, (ix + B_SWITCH)
    or a
    jr nz, _two
    inc l
    ; What is missing, in tens of units, or a check mark.
    ld de, check_picture
    ld a, (ix + B_NUMBER)
    or a
    jr z, _two
    call to_bcd
    push af
    rrca
    rrca
    rrca
    rrca
    and 15
    call nz, _digit
    inc l
    pop af
    and 15
_digit:
    push hl
    add a, '0'
    call character_picture
    ex de, hl
    pop hl
    jr _invert
_two:
    call _invert
    inc l
_invert:
    push hl
    ld b, 8
_line:
    ld a, (de)
    inc de
    xor (hl)
    ld (hl), a
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same
    inc h
_same:
    djnz _line
    pop hl
    ret

; --- Playing -----------------------------------------------------------------

; One step of the water, and everything that is shown because of it.  If the last one had more to show
; than fits into the list, this only shows the rest.
play_step:
    ld a, (unfinished)
    or a
    call z, water_step
    call wait_list
    call draw_counters
    call move_lava
    call build_list
    ld a, (unfinished)
    or a
    ret nz
    jp finish_step

; Play the current level, which has been loaded, until result is set.
play:
    xor a
    ld (result), a
    inc a
    ld (cursor_on), a
_step:
    ld a, (unfinished)
    or a
    call z, _events
    call play_step
    ld a, (buckets_left)
    or a
    jr nz, _not_won
    ld a, RESULT_WON
    ld (result), a
_not_won:
    ld a, (spare + 1)
    rla
    ld hl, text_short
    call c, show_message
    ld a, (result)
    or a
    jr z, _step
    xor a
    ld (cursor_on), a
    ret

_events:
    call take_event
    ret z
    ld hl, (ticks)
    ld (acted), hl
    ld hl, _events
    push hl
    or a
    jr z, _dig                      ; A is still held.
    bit BTN_A, a
    jr nz, _dig
    bit BTN_B, a
    jr nz, _water
    bit BTN_START, a
    jp nz, pause
    bit BTN_SELECT, a
    ret z
    ; Go back to the digging, or take back the last tile.
    ld a, (opened)
    or a
    ld a, RESULT_BACK
    jr nz, _leave
    ld hl, plan_count
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ld a, (hl)
    add a, a
    ld hl, plan
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, digs_left
    inc (hl)
    ld hl, digs_made
    dec (hl)
    ld a, TILE_EARTH
    call change_tile
    ld a, SFX_MOVE
    jp play_sfx
_leave:
    ld (result), a
    ret
_water:
    ld a, 1
    ld (opened), a
    ld hl, water_on
    xor (hl)
    ld (hl), a
    ld a, SFX_OPEN
    jr nz, _sound
    ld a, SFX_CLOSE
_sound:
    jp play_sfx
_dig:
    call map_address
    ld a, (hl)
    cp TILE_EARTH
    jr nz, _gate
    ld a, (digs_left)
    or a
    jr z, _no
    ld a, (opened)
    or a
    jr nz, _no_plan
    ld hl, plan_count
    ld a, (hl)
    inc (hl)
    add a, a
    ld hl, plan
    call add_hl_a
    ld (hl), e
    inc hl
    ld (hl), d
_no_plan:
    call dig_tile
    ld a, SFX_DIG
    jr _sound
_no:
    ld hl, text_no_digs
    call show_message
    ld a, SFX_NO
    jr _sound
_gate:
    ld b, a
    ld a, (event)
    or a
    ret z
    ld a, b
    xor TILE_OPEN xor TILE_CLOSED
    cp TILE_OPEN
    jr z, _turn
    cp TILE_CLOSED
    ret nz
_turn:
    call change_tile
    ld a, SFX_GATE
    jr _sound

; The surface of the lava moves: every 8 steps, it is shifted by a pixel.
move_lava:
    ld a, (frame_count)
    and $F8
    ld hl, lava_phase
    cp (hl)
    ret z
    ld (hl), a
    ; Change the picture of the surface itself.
    ld hl, tile_pictures + TILE_OBJECT * 8
    ld b, 2
_shift:
    rlc (hl)
    inc hl
    djnz _shift
    inc hl
    rrc (hl)
    ld hl, SINKS
_sink:
    ld a, (sinks_end)
    cp l
    ret z
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    ld c, (hl)
    inc l
    ld a, (hl)
    inc l
    cp SINK_LAVA
    jr nz, _sink
    push hl
    ; Column and row of the tile.
    ex de, hl
    ld a, l
    and 15
    add a, a
    ld e, a
    bit 0, c
    jr nz, _even
    inc e
_even:
    call row_of_address
    rrca
    rrca
    and $1F
    ld d, a
    call draw_tile
    pop hl
    jr _sink
