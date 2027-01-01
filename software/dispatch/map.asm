; --- Generator ---------------------------------------------------------------
;
; A railway is made from left to right.  Every node that has a track coming in gets one or two
; going out.  These rules make it look like a real one, and easy to read:
;   - A track never turns back: after going up it does not go down in the next stage.
;   - There is at least one stage between two switches on the same track.
;   - Tracks never cross without a node.
; Then the result is compared with the parameters of the level.  If it does not fit, the
; generator starts again, which takes a few frames at most.
;
; Every node can be reached, and has a way out.  So no train can get stuck, and every platform
; can be reached from at least one entry.

; Parameters of a level.
G_ENTRIES:          equ 0
G_SPLIT:            equ 1           ; Chance of a switch, where it is allowed, of 256.
G_PLATFORMS:        equ 2           ; Smallest and largest number.
G_SWITCHES:         equ 4           ; The same.
G_REACH:            equ 6           ; Platforms that every entry can reach, at least.
G_SAME:             equ 7           ; Switches with the same platforms on both sides, at most.
G_TRAINS:           equ 8           ; The last ones are for the traffic, see game.asm.
G_INTERVAL:         equ 9
G_PAIRS:            equ 10
G_SPEED:            equ 11
G_MARGIN:           equ 12
G_KINDS:            equ 13
G_SIZE:             equ 14

; WORK contains what comes into a node.
IN_UP:              equ 0           ; Bits: from a track that goes up,
IN_DOWN:            equ 2           ; or down.
IN_SWITCH:          equ 6           ; The last node was a switch.
IN_USED:            equ 7

; Make the railway in the lanes up to lane_last, from the parameters.
make_map:
    call _try
    jr c, make_map
    call check_cursor
    jr c, make_map
    ; Set every switch to one side.
    ld h, EDGES / 256
    ld d, DIRS / 256
    ld b, NODES
    ld l, 0
_set:
    ld e, l
    ld a, (hl)
    ld c, a
    neg
    and c                           ; Lowest bit
    ld (de), a
    cp c
    jr z, _next
    call random
    rra
    jr c, _next
    ld a, (de)
    xor c
    ld (de), a
_next:
    inc l
    djnz _set
    ret

; One attempt.  Carry is set if the result does not fit.
_try:
    ; The random numbers alone would lead to the same few railways again and again.
    ld hl, seed
    ld a, r
    xor (hl)
    jr z, _not_zero
    ld (hl), a
_not_zero:
    ld h, EDGES / 256
    call clear_nodes
    ld h, WORK / 256
    call clear_nodes
    ; Entries.  Between two of them, there is at least one free lane.
    ld a, (parameters + G_ENTRIES)
    ld b, a
    cp 1
    ld de, entries
    jr nz, _entry
    ; A single one is near the middle.
    ld a, 3
    call random_below
    ld c, a
    ld a, (lane_last)
    inc a
    rra
    add a, c
    dec a
    jr _enter
_entry:
    ld a, (lane_last)
    inc a
    call random_below
_enter:
    ld l, a
    ld a, (hl)
    inc l
    or (hl)
    dec l
    dec l
    or (hl)
    inc l
    or a
    jp nz, _fail                    ; Next to another one, or the same.
    ld (hl), 1 << IN_USED
    djnz _entry

    ; HL = node in WORK.
    ld l, 0
_node:
    bit IN_USED, (hl)
    call nz, grow_node
    inc l
    ld a, l
    and 15
    cp LANES
    jr nz, _node
    ld a, l
    add a, 16 - LANES
    ld l, a
    cp STAGES * 16
    jr nz, _node

    ; Number the platforms, from top to bottom.  C = their number, B = bit of the next one.
    ld d, REACH / 256
    ld e, l
    ld bc, $0100
_platform:
    xor a
    bit IN_USED, (hl)
    jr z, _none
    or b
    jp z, _fail                     ; More than 8.
    sla b
    inc c
_none:
    ld (de), a
    inc l
    inc e
    ld a, l
    cp STAGES * 16 + LANES
    jr nz, _platform
    ld a, c
    ld (platform_count), a
    ld hl, parameters + G_PLATFORMS
    call in_range
    ret c

    call number_platforms
    ; REACH for the other nodes, from right to left.  C = switches, B = useless ones.
    ld bc, 0
    ld d, REACH / 256
    ld hl, EDGES + STAGES * 16
_reach:
    dec l
    push bc
    ld b, (hl)
    ld a, l
    add a, 15
    ld e, a
    ld c, 0
    call add_reach                 ; The result is the same if both sides of a switch have the
    call add_reach                 ; same platforms.
    call add_reach
    ld e, l
    ld a, c
    ld (de), a
    pop bc
    ld a, (hl)
    call is_switch
    jr z, _no_switch
    inc c
    call same_sides
    jr nz, _no_switch
    inc b
_no_switch:
    ld a, l
    or a
    jr nz, _reach
    ld a, (parameters + G_SAME)
    cp b
    ret c
    ld a, c
    ld (switch_count), a
    ld hl, parameters + G_SWITCHES
    call in_range
    ret c
    ; The tracks in front of the platforms.
    ld hl, EDGES + STAGES * 16
    ld d, WORK / 256
_end:
    ld e, l
    ld a, (de)
    rlca                            ; IN_USED
    rlca
    and GO_STRAIGHT
    ld (hl), a
    inc l
    ld a, l
    cp STAGES * 16 + LANES
    jr nz, _end
    ; Every entry needs enough platforms.
    ld hl, WORK
_check:
    bit IN_USED, (hl)
    jr z, _not_used
    ld h, REACH / 256
    ld a, (hl)
    ld h, WORK / 256
    ld c, 0
_count:
    add a, a
    jr nc, _zero
    inc c
_zero:
    or a
    jr nz, _count
    ld a, (parameters + G_REACH)
    dec a
    cp c
    ccf
    ret c
_not_used:
    inc l
    ld a, l
    cp LANES
    jr nz, _check
    or a
    ret
_fail:
    scf
    ret

; Fill the table platforms.  In a duel, both halves start from 1.
number_platforms:
    ld hl, WORK + STAGES * 16
    ld de, platforms
    ld bc, LANES * 256
_lane:
    ld a, b
    cp 4
    jr nz, _same_half
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _same_half
    ld c, 0
_same_half:
    ld a, $FF
    bit IN_USED, (hl)
    jr z, _no_platform
    ld a, c
    inc c
_no_platform:
    ld (de), a
    inc hl
    inc de
    djnz _lane
    ret

; Carry is set if C is not between the two values at HL.
in_range:
    ld a, c
    cp (hl)
    ret c
    inc hl
    ld a, (hl)
    cp c
    ret

; Add what node DE can reach to C, if the lowest bit of B is set.  Then go on with the next one.
add_reach:
    srl b
    jr nc, _no_track
    ld a, (de)
    or c
    ld c, a
_no_track:
    inc e
    ret

; Lay the tracks that start at node HL in WORK.
grow_node:
    push hl
    ; C = directions that are possible.
    ld c, GO_UP | GO_STRAIGHT | GO_DOWN
    bit IN_DOWN, (hl)
    jr z, _may_go_up
    res 0, c
_may_go_up:
    bit IN_UP, (hl)
    jr z, _may_go_down
    res 2, c
_may_go_down:
    ld a, l
    and 15
    ld b, a
    or a
    jr nz, _not_first
    res 0, c
_not_first:
    ld a, (lane_last)
    cp b
    jr nz, _not_last
    res 2, c
_not_last:
    ld b, (hl)
    ld h, EDGES / 256
    dec l
    ld a, (hl)                      ; The track above may come down here.
    inc l
    and GO_DOWN
    jr z, _no_crossing
    res 0, c
_no_crossing:
    ; The first track: straight half of the time.
    call random
    ld d, GO_STRAIGHT
    or a
    jp p, _first
    ld d, GO_UP
    rra
    jr c, _first
    ld d, GO_DOWN
_first:
    ld a, d
    and c
    jr nz, _valid
    ld a, GO_STRAIGHT
_valid:
    ld (hl), a
    bit IN_SWITCH, b
    jr nz, _spread
    ld a, (parameters + G_SPLIT)
    ld d, a
    call random
    cp d
    jr nc, _spread
    ; The second one.
    call random
    and 3
    jr z, _spread
    cp 3
    jr nz, _second
    inc a                           ; GO_DOWN
_second:
    and c
    or (hl)
    ld (hl), a
_spread:
    ; Tell the nodes at the other ends.
    ld a, (hl)
    call is_switch
    ld b, 1 << IN_USED
    jr z, _one
    ld b, 0 + (1 << IN_USED) | (1 << IN_SWITCH)
_one:
    ld a, (hl)
    ld c, a
    ld h, WORK / 256
    ld a, l
    add a, 15
    ld l, a
    bit 0, c
    jr z, _not_up
    ld a, (hl)
    or b
    or 1 << IN_UP
    ld (hl), a
_not_up:
    inc l
    bit 1, c
    jr z, _not_straight
    ld a, (hl)
    or b
    ld (hl), a
_not_straight:
    inc l
    bit 2, c
    jr z, _not_down
    ld a, (hl)
    or b
    or 1 << IN_DOWN
    ld (hl), a
_not_down:
    pop hl
    ret

; Clear the page of nodes H.  Returns A = 0.
clear_nodes:
    xor a
    ld l, a
    ld b, NODES
_clear:
    ld (hl), a
    inc l
    djnz _clear
    ret

; NZ if A = (EDGES) has two tracks.  Keeps everything except for AF.
is_switch:
    push bc
    ld c, a
    dec a
    and c
    pop bc
    ret

; Z if both tracks of the switch HL in EDGES lead to the same platforms.  Keeps BC and HL.
same_sides:
    push bc
    push hl
    ld b, (hl)
    ld a, l
    add a, 15
    ld l, a
    ld h, REACH / 256
    ld c, 0                         ; The first side; no node has 0.
_side:
    srl b
    jr nc, _no_side
    ld a, c
    or a
    jr z, _found
    cp (hl)
    jr _compared
_found:
    ld c, (hl)
_no_side:
    inc l
    jr _side
_compared:
    pop hl
    pop bc
    ret

; --- Drawing the railway -----------------------------------------------------
;
; The picture of the tracks consists of fields: the 24 x 24 pixels to the right of a node, from 4
; rows above it.  Diagonal tracks are 32 rows high, and reach into the field below.

; Draw everything.
draw_map:
    ld hl, SHOWN
    ld b, NODES
_forget:
    ld (hl), $FF
    inc l
    djnz _forget
    ld a, 72
    ld b, a
_part:
    push bc
    ld a, 1
    call update_some
    pop bc
    djnz _part
    ret

; Update the picture of the nodes that have changed, but only 2 of them.
update_tracks:
    ld a, 2
update_some:
    ld ixl, a
    ld a, (redraw_next)
    ld l, a
    ld b, 9 * 16
_node:
    ld h, EDGES / 256
    ld a, (hl)
    or a
    jr z, _skip
    ld h, LIT / 256
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    ld h, DIRS / 256
    or (hl)
    ld h, SHOWN / 256
    cp (hl)
    jr z, _skip
    ld (hl), a
    push bc
    push hl
    call draw_node
    pop hl
    pop bc
    dec ixl
    jr z, _enough
_skip:
    inc l
    ld a, l
    cp NODES
    jr nz, _go_on
    ld l, 0
_go_on:
    djnz _node
_enough:
    ld a, l
    ld (redraw_next), a
    ret

; Draw the fields that show the tracks from node L.
draw_node:
    ld a, l
    cp STAGES * 16
    jp nc, draw_platform
    ld h, EDGES / 256
    push hl
    ld a, (hl)
    dec l
    rra
    call c, draw_field
    pop hl
    push hl
    call draw_field
    pop hl
    bit 2, (hl)
    ret z
    inc l

; Draw the field of node L.
draw_field:
    ; Row and byte column
    ld a, l
    and 15
    add a, lane_rows
    ld e, a
    ld d, 0
    ld a, (de)
    sub 4
    ld b, a
    ld a, l
    rrca
    rrca
    rrca
    rrca
    and 15
    ld c, a
    add a, a
    add a, c
    add a, 4
    ld c, a
    push bc
    push hl
    call shadow_address
    set 5, h
    ex de, hl                       ; DE = address in GROUND
    ld h, d
    ld l, e
    ld bc, 30
    ld a, 24
_clear:
    ld (hl), b
    inc l
    ld (hl), b
    inc l
    ld (hl), b
    add hl, bc
    dec a
    jr nz, _clear
    pop hl
    push hl

    ; This node: going up, only the end of the track is here.
    ld h, EDGES / 256
    ld a, GO_UP
    call track_style
    jr c, _no_up
    ld hl, track_diagonal + 7 * 3
    call _add_style
    ld bc, 8 * 256 + 256 - 6
    call _draw
_no_up:
    pop hl
    push hl
    ld a, GO_STRAIGHT
    call track_style
    jr c, _no_straight
    push de
    ld hl, 64
    add hl, de
    ex de, hl
    ld hl, track_straight
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a
    call add_hl_a
    ld bc, 4 * 256
    call _draw
    pop de
_no_straight:
    pop hl
    push hl
    ld a, GO_DOWN
    call track_style
    jr c, _no_down
    ld hl, track_diagonal
    call _add_style
    ld bc, 24 * 256
    call _draw
_no_down:
    ; The node below, if its track goes up through this field.
    pop hl
    push hl
    inc l
    ld a, GO_UP
    call track_style
    jr c, _not_from_below
    ld hl, track_diagonal + 31 * 3
    call _add_style
    ld bc, 24 * 256 + 256 - 6
    call _draw
_not_from_below:
    ; The node above: the end of its track.
    pop hl
    push hl
    dec l
    ld a, GO_DOWN
    call track_style
    jr c, _not_from_above
    ld hl, track_diagonal + 24 * 3
    call _add_style
    ld bc, 8 * 256
    call _draw
_not_from_above:
    ; A disc for a switch.
    pop hl
    ld a, (hl)
    call is_switch
    jr z, _no_switch
    ld hl, disc
    ld bc, 32
    ld a, 8
_disc:
    push af
    ld a, (de)
    or (hl)
    inc hl
    and (hl)
    inc hl
    ld (de), a
    ex de, hl
    add hl, bc
    ex de, hl
    pop af
    dec a
    jr nz, _disc
_no_switch:
    pop bc
    ld de, 24 * 256 + 3
    jp restore_area

; Add the offset of style A to HL.
_add_style:
    ld bc, 96
    or a
_add:
    ret z
    add hl, bc
    dec a
    jr _add

; Draw B rows from HL at DE.  C is added to HL after every row.  Keeps DE.
_draw:
    push de
_row:
    ld a, (de)
    or (hl)
    ld (de), a
    inc hl
    inc e
    ld a, (de)
    or (hl)
    ld (de), a
    inc hl
    inc e
    ld a, (de)
    or (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 30
    ld e, a
    jr nc, _same_page
    inc d
_same_page:
    push bc
    ld b, c
    sla b
    sbc a, a
    ld b, a
    add hl, bc
    pop bc
    djnz _row
    pop de
    ret

; A = style of the track in direction A from node L: 0 = normal, 1 = lit, 2 = with a gap, because
; the switch is set to the other side.  Carry is set if there is no such track.  Keeps DE.
track_style:
    ld h, EDGES / 256
    ld c, a
    and (hl)
    scf
    ret z
    ld h, LIT / 256
    ld a, (hl)
    and c
    ld a, 1
    ret nz
    ld h, DIRS / 256
    ld a, (hl)
    ld h, EDGES / 256
    and c
    ld a, 0
    ret nz
    ld a, 2
    ret

; Draw the platform of node L, and the end of the track in front of it.
draw_platform:
    ld a, l
    and 15
    ld e, a
    add a, lane_rows
    ld l, a
    ld h, 0
    ld b, (hl)
    ld hl, platforms
    ld d, h
    ld a, e
    add a, l
    ld l, a
    ld a, (hl)
    add a, '1'
    ld (text_buffer), a
    ld hl, LIT + STAGES * 16
    ld d, 0
    add hl, de
    ld a, (hl)
    or a
    ld hl, gfx_platform
    jr z, _not_lit
    ld hl, gfx_platform_lit
_not_lit:
    ld a, b
    sub 8
    ld b, a
    ld c, 28
    ld de, 17 * 256 + 3
    call draw_bitmap
    call restore_area
    inc c
    jr number_in_box

; Draw the sign of the entry in lane A.  C = 0 if nothing comes, or else the number of the
; platform + 1.  Bit 7 makes the sign dark, and bit 6 lights the track behind it.
draw_sign:
    add a, lane_rows
    ld l, a
    ld h, 0
    ld a, (hl)
    sub 8
    ld b, a
    ld a, c
    and $3F
    add a, '0'
    ld (text_buffer), a
    ld a, c
    ld hl, gfx_sign_idle
    and $3F
    jr z, _bitmap
    ld hl, gfx_sign_light
    bit 7, c
    jr z, _bitmap
    ld hl, gfx_sign_dark
_bitmap:
    push bc
    ld c, 0
    ld de, 17 * 256 + 2
    call draw_bitmap
    call restore_area
    pop de
    ; The track.
    push bc
    push de
    ld a, b
    add a, 6
    ld b, a
    ld c, 2
    ld hl, track_straight
    bit 6, e
    jr z, _not_lit
    ld hl, track_straight + 12
_not_lit:
    ld de, 4 * 256 + 2
    call draw_end
    call restore_area
    pop de
    pop bc
    ld a, e
    and $3F
    ret z

; Draw the character in text_buffer in the middle of the box, 2 bytes wide, with its upper left
; corner at row B, byte column C.
number_in_box:
    ld a, b
    add a, 5
    ld b, a
    ld a, (text_buffer)
    ld de, font_data - 32 * 8
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de
    ex de, hl
    call shadow_address
    set 5, h
    push bc
    ld b, 7
_row:
    ld a, (de)
    inc de
    rlca
    rlca
    rlca
    rlca
    ld c, a
    and $F0
    xor (hl)
    ld (hl), a
    inc l
    ld a, c
    and $0F
    xor (hl)
    ld (hl), a
    ld a, 31
    call add_hl_a
    djnz _row
    pop bc
    ld de, 7 * 256 + 2
    jp restore_area

; Copy the bitmap HL to GROUND at row B, byte column C, D rows with E bytes.  Keeps BC and DE.
draw_bitmap:
    push bc
    push de
    push hl
    call shadow_address
    set 5, h
    ex (sp), hl
    ld a, d
    pop bc                          ; Address
    push de
    ld d, b
    ld b, e
    ld e, c
    ld c, b
_row:
    push bc
    push de
    ld b, 0
    ldir
    pop de
    ex de, hl
    ld bc, 32
    add hl, bc
    ex de, hl
    pop bc
    dec a
    jr nz, _row
    pop de
    pop de
    pop bc
    ret

; Copy 2 bytes of the 3 in every row of a track, D rows.  Otherwise like draw_bitmap.
draw_end:
    push bc
    push de
    push hl
    call shadow_address
    set 5, h
    pop de
    ld a, 4
    ld bc, 31
_row:
    push af
    ld a, (de)
    inc de
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    inc de
    ld (hl), a
    add hl, bc
    pop af
    dec a
    jr nz, _row
    pop de
    pop bc
    ret
