; --- The road ----------------------------------------------------------------
;
; The road is calculated again in every frame, but only the bytes that are different are
; written.  LINES lines are drawn, from the front to the back.  Line I is at the distance
; 64 * HORIZON / (HORIZON - I).  On a flat road it is I rows above the bottom of the
; picture, and the road has a width of 2 * (HORIZON - I) pixels.
;
; Curves are added up from line to line: every line is moved a little further than the one
; before it.  Hills are the same thing in the vertical direction.  A line that is not
; higher than the ones in front of it is hidden, and if it is much higher, it fills several rows.
;
; For every row, there are three positions: the left and the right edge, and the line in the
; middle.  One pass for each of them compares them with what is on the screen.  A position P
; is stored with its bits rotated, so that the lower 5 bits are the column of the byte, and the
; upper 3 bits are the pixel in it.  $1F means that the left edge is too far to the left.
;
; In the front, where the rows are all different in every frame when the player steers, two
; rows always have the same positions.  This is only possible without hills.

; --- The track ahead of the player -------------------------------------------

; The next part of the track is always prepared in TRACK_CURVE, TRACK_HILL, TRACK_LOOK
; and TRACK_OBJECT.  Each has one byte for every block of 32 units.

AHEAD:              equ 48
RING:               equ 63          ; Number of a block & RING = place in the smaller tables

; Put the next block into the ring.
next_block:
    ld hl, segment_left
    dec (hl)
    jr nz, _same
    ; The next part: curve (4 bits), down, up, and length (2 bits).  A 0 is the end: straight on.
    ld de, (track_next)
    ld a, (de)
    or a
    jr z, _end
    inc de
    ld (track_next), de
_end:
    ld c, a
    and 3
    ld b, a
    add a, a
    add a, a
    add a, b
    add a, a
    add a, 20
    ld (hl), a                      ; 20 to 50 blocks
    ld a, c
    sra a
    sra a
    sra a
    sra a
    ld hl, curve_target
    ld (hl), a
    inc hl
    inc hl
    xor a
    bit 2, c
    jr z, _not_up
    ld a, 6
_not_up:
    bit 3, c
    jr z, _not_down
    ld a, -6
_not_down:
    ld (hl), a
_same:
    ; Both change slowly.
    ld hl, curve_target
    call approach
    ld a, (block_ahead)
    and RING
    ld e, a
    ld d, TRACK_CURVE / 256
    ld a, (hl)
    ld (de), a
    inc hl
    call approach
    dec hl
    call approach
    set 6, e                        ; TRACK_HILL
    ld a, (hl)
    ld (de), a
    or a
    ld hl, hills_ahead
    jr z, _flat
    inc (hl)
_flat:
    ; Stripes, and the line in the middle.
    call is_marker                  ; E = block
    ld c, P_MARKER
    jr z, _look
    ld a, e
    and 3
    add a, P_LOOKS
    ld c, a
_look:
    ld d, TRACK_LOOK / 256
    ld a, c
    ld (de), a
    call choose_object
    ld d, a
    ld a, e
    and RING
    add a, TRACK_OBJECT & 255
    ld l, a
    ld h, TRACK_OBJECT / 256
    ld (hl), d
    ld hl, (block_ahead)
    inc hl
    ld (block_ahead), hl
    ret

; HL = target, followed by the value, which moves one step towards it.  Returns HL + 1.
approach:
    ld a, (hl)
    inc hl
    cp (hl)
    ret z
    sub (hl)
    jp m, _less
    inc (hl)
    ret
_less:
    dec (hl)
    ret

; --- Lines -------------------------------------------------------------------

; Calculate where the road will be.  This is the larger part of the work if the player steers,
; so it is only done in every second frame, after the last one was drawn.
calc_road:
    call calc_rows
    call calc_edges
    ld h, P_NEW_LEFT
    call fill_rows
    ld h, P_NEW_RIGHT
    jp fill_rows

; Calculate both edges for every line.  The unit is 1/128 pixel, and values from $8000 on are
; outside of the screen: $8000-$BFFF on the right, and $C000-$FFFF on the left.
; In the front, only every second line is needed, see draw_edges.
calc_edges:
    ; From the front to the back, the road goes from -player_x to the middle.
    ld hl, (player_x)
    ld d, h
    ld e, l
    sra d
    rr e
    sra d
    rr e
    sra d
    rr e
    add hl, de
    sra d
    rr e
    sra d
    rr e
    add hl, de                      ; * 1.156, and then / 128 gives player_x / 111
    add hl, hl
    ld e, h
    sbc a, a
    ld d, a
    push de
    ld hl, 128                      ; The left edge moves to the right by one pixel per line,
    add hl, de
    ex de, hl
    ld bc, (player_x)
    ld hl, 128 * (128 - HORIZON - 8)
    or a
    sbc hl, bc
    ld bc, P_NEW_LEFT * 256 + 255
    exx
    pop hl
    ld de, -128                     ; and the right edge to the left.
    add hl, de
    ex de, hl
    ld bc, (player_x)
    ld hl, 128 * (128 + HORIZON)
    or a
    sbc hl, bc
    ld bc, P_NEW_RIGHT * 256 + 255
    exx
    ld a, (pos + 1)
    ld (_frac + 1), a
    ld a, (pos + 2)
    ld (_block + 1), a
    ld ix, group_table
_group:
    ; The curve changes every 4 lines.
    ld a, (ix + 0)
_frac:
    add a, 0
    ld a, (ix + 1)
_block:
    adc a, 0
    inc ix
    inc ix
    and RING
    ld (_curve + 1), a
_curve:
    ld a, (TRACK_CURVE)
    or a
    jr z, _straight
    ld iyl, a
    rla
    sbc a, a
    ld iyh, a                       ; Sign
    rept 2
    ld a, iyl
    add a, e
    ld e, a
    ld a, iyh
    adc a, d
    ld d, a
    exx
    endm
_straight:
    ld a, (rows_flat)
    or a
    jp z, _hilly
    ld a, c
    cp NEAR_ROW
    jr c, _hilly
    rept 2
    ld a, l
    rla
    ld a, h
    rla                             ; Bits 7 to 14, and bit 15 in the carry.
    jr nc, $ + 10
    ld a, $FF                       ; Too far to the right
    bit 6, h
    jr z, $ + 4
    ld a, $F8                       ; or to the left
    rrca
    rrca
    rrca
    ld (bc), a
    dec c
    dec c
    add hl, de
    add hl, de
    exx
    ld a, l
    rla
    ld a, h
    rla                             ; Bits 7 to 14, and bit 15 in the carry.
    jr nc, $ + 10
    ld a, $FF                       ; Too far to the right
    bit 6, h
    jr z, $ + 4
    ld a, $00                       ; or to the left
    rrca
    rrca
    rrca
    ld (bc), a
    dec c
    dec c
    add hl, de
    add hl, de
    exx
    endm
    jp _group
    ; Further away, or with hills, every line has its own row.
_hilly:
    ld a, ixl
    sub (group_table & 255) + 2
    add a, a
    ld iyl, a                       ; Line
    ld iyh, P_TARGET
_hilly_line:
    ld c, (iy + 0)
    ld a, c
    exx
    ld c, a
    exx
    inc iyl
    ld a, l
    rla
    ld a, h
    rla                             ; Bits 7 to 14, and bit 15 in the carry.
    jr nc, $ + 10
    ld a, $FF                       ; Too far to the right
    bit 6, h
    jr z, $ + 4
    ld a, $F8                       ; or to the left
    rrca
    rrca
    rrca
    ld (bc), a
    add hl, de
    exx
    ld a, l
    rla
    ld a, h
    rla                             ; Bits 7 to 14, and bit 15 in the carry.
    jr nc, $ + 10
    ld a, $FF                       ; Too far to the right
    bit 6, h
    jr z, $ + 4
    ld a, $00                       ; or to the left
    rrca
    rrca
    rrca
    ld (bc), a
    add hl, de
    exx
    ld a, iyl
    and 3
    jp nz, _hilly_line
    ld a, iyl
    cp LINES
    jp nz, _group
    ret

; Calculate the row of every line, and the row that it has to be stored in: lines
; that are hidden go to row 0, which is not used.
calc_rows:
    ld a, (hills_ahead)
    or a
    jr nz, _hills
    ; Flat: this is usually still there from the last frame.
    ld hl, pairs
    ld a, (rows_flat)
    cp (hl)
    ld (hl), a                      ; Not in the first frame after a hill
    jr z, _as_before
    ret
_as_before:
    or a
    ret nz
    ld (heavy), a                   ; All rows need their stripes now.
    inc a
    ld (rows_flat), a
    ld hl, P_ROW * 256
    ld a, 255
_flat:
    ld (hl), a                      ; P_ROW
    inc h
    ld (hl), a                      ; P_TARGET
    dec h
    dec a
    inc l
    cp 255 - LINES
    jr nz, _flat
    ld a, 255 - FAR_LINE
    ld (far_row), a
    ld a, 256 - LINES
    ld (top_row), a
    ret
_hills:
    xor a
    ld (rows_flat), a
    ld hl, pairs
    or (hl)
    ld (hl), 0
    ld h, P_LEFT
    call nz, split_pairs
    ld h, P_RIGHT
    call nz, split_pairs
    ld h, P_DASH
    call nz, split_pairs
    ld hl, -1
    ld de, -256
    ld bc, P_ROW * 256
    ld ix, group_table
    ld a, (pos + 1)
    ld (_frac + 1), a
    ld a, (pos + 2)
    ld (_block + 1), a
_group:
    ld a, (ix + 0)
_frac:
    add a, 0
    ld a, (ix + 1)
_block:
    adc a, 0
    inc ix
    inc ix
    and RING
    or TRACK_HILL & 255
    ld (_hill + 1), a
_hill:
    ld a, (TRACK_HILL)
    ; A positive number makes the road go up.
    neg
    jp m, _up
    add a, e
    ld e, a
    jr nc, _same
    inc d
    jr _same
_up:
    add a, e
    ld e, a
    jr c, _same
    dec d
_same:
    rept 4
    ld a, h
    ld (bc), a
    inc c
    add hl, de
    endm
    ; Stop at the top of the picture.
    cp TOP_ROW
    jr c, _limit
    ld a, c
    cp LINES
    jp nz, _group
    jr _targets
_limit:
    ld a, c
    sub 4
    ld c, a
_rest:
    ld a, (bc)
    cp TOP_ROW
    jr nc, _below
    ld a, TOP_ROW
_below:
    ld (bc), a
    inc c
    ld a, c
    cp LINES
    jr nz, _rest
_targets:
    ld hl, P_ROW * 256
    ld d, P_TARGET
    ld c, 0                         ; The last row, from 256 on downwards.
    ld b, FAR_LINE
    call _visible
    ld a, c
    dec a
    ld (far_row), a
    ld b, LINES - FAR_LINE
    call _visible
    ld a, c
    ld (top_row), a
    jp find_gaps
_visible:
    ld e, l
    ld a, (hl)
    dec c
    cp c
    jr nz, _other
_store:
    ld c, a
    ld (de), a
    inc l
    djnz _visible
    ret
_other:
    jr c, _store                    ; Rows are missing, see fill_gaps.
    inc c
    xor a
    ld (de), a
    inc l
    djnz _visible
    ret

; Copy the values in page H to the second row of every pair.  Keeps the zero flag.
split_pairs:
    ex af, af'
    ld l, 255
_row:
    ld a, (hl)
    dec l
    ld (hl), a
    dec l
    ld a, l
    cp NEAR_ROW - 1
    jr nz, _row
    ex af, af'
    ret

; With hills, some rows are between two lines.  They show the line in front of them.  GAPS gets
; the first row and the number of rows for each of these places.
find_gaps:
    ld hl, P_ROW * 256
    ld de, GAPS
    ld c, 0
    ld b, LINES
_line:
    ld a, (hl)
    dec c
    cp c
    jr nz, _other
_next:
    inc l
    djnz _line
    xor a
    ld (de), a
    ret
_other:
    jr c, _gap
    inc c                           ; Hidden
    jr _next
_gap:
    ld (de), a
    inc e
    push af
    sub c
    neg
    ld (de), a
    inc e
    pop af
    ld c, a
    jr _next

; Complete the rows in page H.
fill_rows:
    ld a, (pairs)
    or a
    ret nz
    ld a, (rows_flat)
    or a
    jr nz, split_pairs
    ld de, GAPS
_gap:
    ld a, (de)
    or a
    ret z
    ld l, a
    inc e
    ld a, (de)
    ld b, a
    inc e
    ld a, (hl)
_row:
    inc l
    ld (hl), a
    djnz _row
    jr _gap

; Find out the style of every line in front of FAR_LINE.  The others never change.
calc_styles:
    ld a, (pos + 1)
    ld c, a
    ld a, (pos + 2)
    ld b, a
    ld de, P_ZLOW * 256
    ld h, TRACK_LOOK / 256
    ld a, (rows_flat)
    or a
    jr z, _hilly
    exx
    ld hl, P_NEW_STYLE * 256 + 255
    exx
_near:
    rept 2
    ld a, (de)
    add a, c
    inc d
    ld a, (de)
    adc a, b
    ld l, a
    ld d, (hl)                      ; Table for this kind of block.
    ld a, (de)
    exx
    ld (hl), a
    dec l
    dec l
    exx
    ld d, P_ZLOW
    inc e
    inc e
    endm
    ld a, e
    cp 256 - NEAR_ROW
    jp nz, _near
_hilly:
    ld a, e
    exx
    ld d, P_TARGET
    ld e, a
    ld h, P_NEW_STYLE
    exx
_line:
    ld a, (de)
    add a, c
    inc d
    ld a, (de)
    adc a, b
    ld l, a
    ld d, (hl)
    ld a, (de)
    ex af, af'
    exx
    ld a, (de)
    inc e
    ld l, a
    ex af, af'
    ld (hl), a
    exx
    ld d, P_ZLOW
    inc e
    ld a, e
    cp FAR_LINE
    jp nz, _line
    exx
    ld b, LINES - FAR_LINE
_far_hilly:
    ld a, (de)
    inc e
    ld l, a
    ld (hl), STYLE_FAR
    djnz _far_hilly
    exx
    ret

; Find the position of the line in the middle, for every row that has one.  It is in the
; middle between the edges, or if one is not on the screen, at the right distance from the
; other one.
calc_dashes:
    ld a, (pairs)
    or a
    ld a, 255                       ; Every row, or
    jr z, _limit
    ld a, NEAR_ROW                  ; only every second one in the front
_limit:
    ld (_near + 1), a
    ld hl, P_TARGET * 256
    ld (half_line), hl
    ld h, P_NEW_STYLE
    ld l, 255
_row:
    ld a, (hl)
    rra
    jr nc, _none
    dec (hl)                        ; This bit is not needed any more.
    ld d, P_NEW_LEFT
    ld e, l
    ld a, (de)
    cp $1F
    jr z, _only_right
    rlca
    rlca
    rlca
    ld c, a                         ; 8 less than the real position
    ld d, P_NEW_RIGHT
    ld a, (de)
    inc a
    jr z, _only_left
    dec a
    rlca
    rlca
    rlca
    add a, c
    rra
    add a, 3
_found:
    cp 244
    jr nc, _none
    rrca
    rrca
    rrca
_store:
    ld h, P_NEW_DASH
    ld (hl), a
    ld h, P_NEW_STYLE
    dec l
    ld a, l
_near:
    cp NEAR_ROW
    jr c, _middle
    dec l
    jp _row
_middle:
    ld a, (far_row)
    cp l
    jr c, _row
    ret
_none:
    ld a, $1F
    jp _store
_only_right:
    call half_width
    ld d, P_NEW_RIGHT
    ld c, a
    ld a, (de)
    rlca
    rlca
    rlca
    sub c
    jr nc, _found
    jr _none
_only_left:
    call half_width
    add a, c
    jr c, _none
    add a, 7
    jr nc, _found
    jr _none

; A = half of the width of the road in row L.  Changes DE.
half_width:
    ; The rows come from the front to the back, so it goes on where it was.
    ld de, (half_line)
_line:
    ld a, (de)
    or a
    jr z, _hidden
    cp l
    jr z, _this
    jr c, _this
_hidden:
    inc e
    jr _line
_this:
    ld (half_line), de
    ld a, HORIZON
    sub e
    ld e, l
    ret

; --- Drawing -----------------------------------------------------------------

; Everything that changes is written to SHADOW, and into the list for the vertical blank
; interrupt.  SP is the position in this list, so nothing here can use the stack in the
; usual way.  Routines get their return address in IY, or jump back.
;
; One entry is  ld hl, <data> / ld (<address>), hl  and consists of the words
; ($21, data low), (data high, $22) and the address.  The list is executed in the opposite
; order, so what has to come first is added last.
;
; The second set of registers has HL = address, B = $22, E = $21, and the data in D and C.

; Add the word D, C at HL to the list.
emit: macro
    set 7, h
    push hl
    push bc
    push de
    endm

; Write the word at (BC) in the main registers to SHADOW, and into the list.
emit_table: macro
    ld a, (bc)
    inc c
    exx
    ld d, a
    ld (hl), a
    inc l
    exx
    ld a, (bc)
    exx
    ld c, a
    ld (hl), a
    dec l
    emit
    endm

; HL' = address of column A in row L.  Returns H = P_ROWHIGH.
row_address: macro
    ld h, P_ROWLOW
    or (hl)
    inc h
    exx
    ld l, a
    exx
    ld a, (hl)
    exx
    ld h, a
    exx
    endm

; One pass over all rows from FIRST on, for one of the positions.  At the row LAST, the old
; position is replaced so that it is always different, and the routine SPECIAL ends the pass.
; SPECIAL gets B = new position, C = old one.  TABLE = page for even rows.
edge_pass: macro newpage, oldpage, table, step, special
    local next, loop
    ld d, newpage
    ld h, oldpage
    jp loop
next:
    rept step
    dec l
    dec e
    endm
loop:
    ld a, (de)
    cp (hl)
    jp z, next
    ld iy, next
    ld c, (hl)
    ld (hl), a
    ld b, a
    xor c
    and $1F
    jp nz, special                  ; Another byte
    ld a, b
    and $1F
    cp $1F
    jp z, special
    row_address
    ld a, b
    and $E0
    ld h, P_STYLE
    or (hl)
    ld c, a
    if step = 2
    ld b, table + 1
    else
    ld h, P_PARITY
    ld a, (hl)
    add a, table - P_EDGES
    ld b, a
    endif
    emit_table
    if step = 2
    ; The row above it
    res 7, h
    res 5, l
    exx
    dec b
    ld a, (bc)
    exx
    ld c, a
    inc l
    ld (hl), a
    dec l
    exx
    dec c
    ld a, (bc)
    exx
    ld d, a
    ld (hl), a
    emit
    endif
    exx
    ld h, oldpage
    jp next
    endm

; The same for the line in the middle.
dash_pass: macro step, special
    local next, loop
    ld d, P_NEW_DASH
    ld h, P_DASH
    jp loop
next:
    rept step
    dec l
    dec e
    endm
loop:
    ld a, (de)
    cp (hl)
    jp z, next
    ld iy, next
    ld c, (hl)
    ld (hl), a
    ld b, a
    xor c
    and $1F
    jp nz, special
    ld a, b
    and $1F
    cp $1F
    jp z, special
    row_address
    ld a, b
    and $E0
    ld h, P_WIDTH
    or (hl)
    ld c, a
    ld b, P_DASHES
    emit_table
    if step = 2
    res 7, h
    res 5, l
    ld (hl), d
    inc l
    ld (hl), c
    dec l
    emit
    endif
    exx
    ld h, P_DASH
    jp next
    endm

; Start a pass over the page NEWPAGE that ends at row A.
start_pass: macro newpage, oldpage
    ld (last_row), a
    ld h, newpage
    ld l, a
    ld a, (hl)
    xor $10
    ld h, oldpage
    ld c, (hl)
    ld (hl), a
    ld a, c
    ld (last_value), a
    endm

; End a pass if this is the last row.
end_pass: macro target
    ld a, (last_row)
    cp l
    jp z, target
    endm

finish_pass: macro
    ld a, (last_value)
    ld (hl), a
    endm

; Use the routine for both rows of a pair.
call_pair: macro target
    local second, third, done
    ld (done + 1), iy
    ld iy, second
    jp target
second:
    dec e
    ld iy, third
    jp target
third:
    inc e
done:
    jp 0
    endm

; Write the word for the edge at position A to (HL), and go on after it.  D = table.
edge_word: macro
    and $E0
    ld e, a
    ld a, (row_style)
    or e
    ld e, a
    ld a, (de)
    ld (hl), a
    inc l
    inc e
    ld a, (de)
    ld (hl), a
    inc l
    endm

; Write the edge at position A to row HL, if it is on the screen.  B = table.  Returns A = column,
; and the carry if it is.
far_edge: macro
    local none
    ld c, a
    and $1F
    cp $1F
    jr z, none
    ld d, a
    ld a, l
    and $E0
    or d
    ld l, a
    ld a, c
    and $E0
    or STYLE_FAR
    ld c, a
    ld a, (bc)
    or (hl)
    ld (hl), a
    inc l
    inc c
    ld a, (bc)
    or (hl)
    ld (hl), a
    dec l
    ld a, d
    scf
none:
    endm

; Draw the road.
draw_road:
    pop hl
    ld (draw_return), hl
    exx
    ld b, $22
    ld e, $21
    exx
    ld a, (pairs)
    or a
    jp z, pass_singles

    ; --- Rows in the front, in pairs
    ld a, 1
    ld (pair_bit), a
    ld a, NEAR_ROW - 1
    start_pass P_NEW_STYLE, P_STYLE
    ld l, 255
pass_style:
    ld h, P_NEW_STYLE
    ld a, (hl)
    ld h, P_STYLE
    cp (hl)
    jr nz, pass_style_changed
    dec l
    dec l
    jp pass_style
pass_style_changed:
    end_pass pass_left
    ld (save_row), hl
    ld e, l
    dec e
    ld iy, pass_style_second
    jp change_row
pass_style_second:
    ld hl, (save_row)
    ld e, l
    ld iy, pass_style_done
    jp change_row
pass_style_done:
    ld hl, (save_row)
    dec l
    dec l
    jp pass_style
pass_left:
    finish_pass
    ld a, NEAR_ROW - 1
    start_pass P_NEW_LEFT, P_LEFT
    ld l, 255
    ld e, l
    edge_pass P_NEW_LEFT, P_LEFT, P_EDGES, 2, pass_special_left
pass_special_left:
    end_pass pass_right
    ld ixh, 0
    call_pair slow_edge
pass_right:
    finish_pass
    check_space
    ld a, NEAR_ROW - 1
    start_pass P_NEW_RIGHT, P_RIGHT
    ld l, 255
    ld e, l
    edge_pass P_NEW_RIGHT, P_RIGHT, P_EDGES + 2, 2, pass_special_right
pass_special_right:
    end_pass pass_dash
    ld ixh, 2
    call_pair slow_edge
pass_dash:
    finish_pass
    check_space
    ld a, NEAR_ROW - 1
    start_pass P_NEW_DASH, P_DASH
    ld l, 255
    ld e, l
    dash_pass 2, pass_special_dash
pass_special_dash:
    end_pass pass_dashes_done
    call_pair slow_dash
pass_dashes_done:
    finish_pass
    xor a
    ld (pair_bit), a
    ld a, NEAR_ROW - 1
    jr pass_start_row
pass_singles:
    xor a
    ld (pair_bit), a
    ld a, 255
pass_start_row:
    ld (start_row), a

    ; --- The others
    ld a, (far_row)
    start_pass P_NEW_STYLE, P_STYLE
    ld a, (start_row)
    ld l, a
pass_single_style:
    ld h, P_NEW_STYLE
    ld a, (hl)
    ld h, P_STYLE
    cp (hl)
    jr nz, pass_single_changed
    dec l
    jp pass_single_style
pass_single_changed:
    end_pass pass_single_left
    ld (save_row), hl
    ld e, l
    ld iy, pass_single_done
    jp change_row
pass_single_done:
    ld hl, (save_row)
    dec l
    jp pass_single_style
pass_single_left:
    finish_pass
    check_space
    ld a, (far_row)
    start_pass P_NEW_LEFT, P_LEFT
    ld a, (start_row)
    ld l, a
    ld e, a
    edge_pass P_NEW_LEFT, P_LEFT, P_EDGES, 1, pass_single_special_left
pass_single_special_left:
    end_pass pass_single_right
    ld ixh, 0
    jp slow_edge
pass_single_right:
    finish_pass
    check_space
    ld a, (far_row)
    start_pass P_NEW_RIGHT, P_RIGHT
    ld a, (start_row)
    ld l, a
    ld e, a
    edge_pass P_NEW_RIGHT, P_RIGHT, P_EDGES + 2, 1, pass_single_special_right
pass_single_special_right:
    end_pass pass_single_dash
    ld ixh, 2
    jp slow_edge
pass_single_dash:
    finish_pass
    check_space
    ld a, (far_row)
    start_pass P_NEW_DASH, P_DASH
    ld a, (start_row)
    ld l, a
    ld e, a
    dash_pass 1, pass_single_special_dash
pass_single_special_dash:
    end_pass pass_far
    jp slow_dash
pass_far:
    finish_pass
    jp draw_far

; Draw a whole row.  E = row, and L = the one that has its positions.  This is what
; happens if an edge moves too far, or comes from or goes to the border of the screen.
redraw_row:
    check_space
    ld h, P_NEW_LEFT
    ld a, (hl)
    ld d, P_LEFT
    ld (de), a
    ld (new_left), a
    ld h, P_NEW_RIGHT
    ld a, (hl)
    ld d, P_RIGHT
    ld (de), a
    ld (new_right), a
    ld h, P_NEW_DASH
    ld a, (hl)
    ld d, P_DASH
    ld (de), a
    ld (new_dash), a
    ld h, P_NEW_STYLE
    ld a, (hl)
    ld d, P_STYLE
    ld (de), a
    ld b, a
    ld a, e
    ld (row), a
    ld a, b
    ld (row_style), a
    ld c, a
    ld a, e
    and 1
    or c
    ld c, a
    ld b, P_WIDTH
    ld a, (bc)
    ld ixl, a                       ; Ground
    set 5, c
    ld a, (bc)
    ld ixh, a                       ; Road
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    inc d
    ld a, (de)
    ld h, a
    inc d
    ld a, (de)
    ld d, a                         ; Edges for this row
    ld c, 32                        ; Bytes that are left
    ld a, (new_left)
    cp $1F
    jr nz, _ground
    ld a, (new_right)
    inc a
    jr nz, _road
    jr _outside                     ; Only ground
_ground:
    and $1F
    cp $1F
    jr z, _outside
    ld b, a
    ld a, 30
    sub b
    ld c, a
    ld a, b
    or a
    jr z, _left
    ld a, ixl
_ground_left:
    ld (hl), a
    inc l
    djnz _ground_left
_left:
    ld a, (new_left)
    edge_word
_road:
    ; From here to the right edge
    ld a, (new_right)
    and $1F
    ld b, a
    add a, c
    sub 32
    jr z, _right
    jr c, _right
    ld b, a
    ld a, c
    sub b
    ld c, a
    ld a, ixh
_road_byte:
    ld (hl), a
    inc l
    djnz _road_byte
_right:
    ld a, (new_right)
    inc a
    jr nz, _edge
    ld a, ixh
    ld (hl), a
    jr _dash
_edge:
    dec a
    ld b, a
    and $1F
    cp $1F
    ld a, b
    jr nz, _inside
    ; Only the first half
    and $E0
    ld c, a
    ld a, (row_style)
    or c
    ld c, a
    ld b, d
    inc b
    inc b
    ld a, (bc)
    ld (hl), a
    jr _dash
_inside:
    inc d
    inc d
    edge_word
    dec c
    dec c
    jr z, _dash
_outside:
    ld b, c
    ld a, ixl
_ground_right:
    ld (hl), a
    inc l
    djnz _ground_right
_dash:
    ld a, (row)
    ld e, a
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    inc d
    ld a, (de)
    ld h, a
    ld a, (new_dash)
    ld b, a
    and $1F
    cp $1F
    jr z, _list
    or l
    ld l, a
    ld a, b
    and $E0
    ld d, P_WIDTH
    ex de, hl
    or (hl)
    ex de, hl
    ld c, a
    ld b, P_DASHES
    ld a, (bc)
    or (hl)                         ; There may be an edge.
    ld (hl), a
    inc c
    inc l
    ld a, (bc)
    or (hl)
    ld (hl), a
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
_list:
    ld a, 16
; Put A words from HL in SHADOW on into the list.
list_words:
    ld b, $22
    ld e, $21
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
    jp (iy)

; The style of row E has changed, but the line in the middle does not matter here.  L = row that
; has its positions.  Keeps nothing.
change_row:
    check_space
    ld h, P_NEW_STYLE
    ld a, (hl)
    cp STYLE_MARKER
    jp z, redraw_row
    ld c, a
    ld d, P_STYLE
    ld a, (de)
    cp STYLE_MARKER
    jp nc, redraw_row
    ld a, c
    ld (de), a
    ld a, e
    and 1
    ld d, a
    or c
    ld c, a
    ld b, P_WIDTH
    ld a, (bc)
    ld ixl, a                       ; Ground
    ld a, d
    add a, P_EDGES
    ld (_left_table + 1), a
    add a, 2
    ld (_right_table + 1), a
    ld d, P_ROWLOW
    ld a, (de)
    ld ixh, a                       ; Start of the row
    inc d
    ld a, (de)
    exx
    ld h, a
    exx

    ; Left side
    ld h, P_NEW_LEFT
    ld b, (hl)
    ld h, P_LEFT
    ld a, (hl)
    ld d, h
    and $1F
    ld c, a                         ; Old column
    ld a, b
    ld (de), a
    and $1F
    cp $1F
    jp z, _left_border
    ld d, a                         ; New column
    ld a, c
    cp $1F
    jp z, redraw_row
    ld a, d
    sub c
    add a, 2
    cp 5
    jp nc, redraw_row
    ld a, b
    and $E0
    ld h, P_NEW_STYLE
    or (hl)
    ld l, a
_left_table:
    ld h, P_EDGES
    ld a, ixh
    or d
    exx
    ld l, a
    exx
    ld a, (hl)
    inc l
    exx
    ld d, a
    ld (hl), a
    inc l
    exx
    ld a, (hl)
    exx
    ld c, a
    ld (hl), a
    dec l
    emit
    res 7, h
    exx
    ld a, d
    cp c
    jr nc, _left_ground
    ; It has moved to the left, and there is road in the old place.
    ld a, ixh
    or c
    inc a
    exx
    inc l
    inc l
    ld (hl), 0
    ld l, a
    ld (hl), 0
    dec l
    ld c, 0
    ld d, c
    emit
    res 7, h
    exx
_left_ground:
    ; D bytes of ground.  The jumps go into the long rows of instructions.
    ld a, 30
    sub d
    add a, a
    ld (_left_fill + 1), a
    rra
    rra
    and $0F
    ld c, a
    add a, a
    add a, a
    add a, c
    ld (_left_words + 1), a
    ld a, ixl
    exx
    ld d, a
    ld c, a
    ld a, ixh
    ld l, a
_left_fill:
    jr $
    rept 30
    ld (hl), c
    inc l
    endm
    ld l, a
    set 7, h
_left_words:
    jr $
    rept 15
    push hl
    push bc
    push de
    inc l
    inc l
    endm
    res 7, h
    exx
    jp _right_side
_left_border:
    cp c
    jr nz, _redraw                  ; Outside before and after that is fine.

    ; Right side
_right_side:
    ld a, (pair_bit)
    or e
    ld l, a
    ld h, P_NEW_RIGHT
    ld b, (hl)
    ld h, P_RIGHT
    ld c, (hl)
    ld d, h
    ld a, b
    ld (de), a
    and c
    inc a
    jr nz, _visible
    jp (iy)                         ; Outside before and after
_visible:
    ld a, c
    and $1F
    ld c, a                         ; Old column
    cp $1F
    jr z, _redraw
    ld a, b
    and $1F
    cp $1F
    jr z, _redraw
    ld d, a                         ; New column
    sub c
    add a, 2
    cp 5
    jr c, _near
_redraw:
    jp redraw_row
_near:
    ld a, b
    and $E0
    ld h, P_NEW_STYLE
    or (hl)
    ld l, a
_right_table:
    ld h, P_EDGES
    ld a, ixh
    or d
    exx
    ld l, a
    exx
    ld a, (hl)
    inc l
    exx
    ld d, a
    ld (hl), a
    inc l
    exx
    ld a, (hl)
    exx
    ld c, a
    ld (hl), a
    dec l
    emit
    res 7, h
    exx
    ld a, c
    cp d
    jr nc, _right_ground
    ; It has moved to the right.
    ld a, ixh
    or c
    exx
    dec l
    ld (hl), 0
    ld l, a
    ld (hl), 0
    ld c, 0
    ld d, c
    emit
    res 7, h
    exx
_right_ground:
    ld a, d
    add a, a
    ld (_right_fill + 1), a
    rra
    srl a
    ld c, a
    add a, a
    add a, a
    add a, c
    ld (_right_words + 1), a
    ld a, ixl
    exx
    ld d, a
    ld c, a
    ld a, ixh
    or $1F
    ld l, a
_right_fill:
    jr $
    rept 30
    ld (hl), c
    dec l
    endm
    dec a
    ld l, a
    set 7, h
_right_words:
    jr $
    rept 15
    push hl
    push bc
    push de
    dec l
    dec l
    endm
    exx
    jp (iy)

; Move an edge to another byte.  B = new position, C = old one, E = row, L = row that has
; its positions, IXH = 0 for the left edge, and 2 for the right.  Keeps HL, DE and BC.
slow_edge:
    ld (slow_hl), hl
    ld (slow_de), de
    ld (slow_bc), bc
    check_space
    ld a, c
    and $1F
    ld c, a                         ; Old column
    cp $1F
    jp z, slow_redraw
    ld a, b
    and $1F
    cp $1F
    jp z, slow_redraw
    ld ixl, a                       ; New column
    sub c
    add a, 2
    cp 5
    jp nc, slow_redraw
_near:
    ; What comes in the place of the old edge?
    ld a, ixl
    cp c
    sbc a, a                        ; $FF if it has moved to the left
    ld l, a
    ld a, ixh
    or a
    ld a, l
    jr z, _side
    cpl
_side:
    and $20
    ld l, a
    ld d, P_STYLE
    ld a, e
    and 1
    or l
    ld l, a
    ld a, (de)
    or l
    ld l, a
    ld h, P_WIDTH
    ld h, (hl)                      ; This byte
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    or c
    ld c, a                         ; Old address
    inc d
    exx
    ld l, a
    exx
    ld a, (de)
    exx
    ld h, a
    exx
    ld a, h
    exx
    ld (hl), a
    inc l
    ld (hl), a
    exx
    ld a, l
    or ixl
    exx
    ld l, a
    exx
    ld a, c
    ld ixl, a
    ld a, b
    and $E0
    ld c, a
    ld d, P_STYLE
    ld a, (de)
    or c
    ld c, a
    ld d, P_PARITY
    ld a, (de)
    add a, ixh
    ld b, a
    emit_table
    ld a, ixl
    ld l, a
    exx
    ld a, h
    exx
    ld d, a
    ld c, a
    emit
    exx
_done:
    ld hl, (slow_hl)
    ld de, (slow_de)
    ld bc, (slow_bc)
    jp (iy)

; Too far, or at the border: draw the whole row.
slow_redraw:
    ld hl, (slow_hl)
    ld (slow_iy), iy
    ld iy, _redrawn
    jp redraw_row
_redrawn:
    ld iy, (slow_iy)
    jp slow_done

; The same for the line in the middle.  A column of $1F means that there is none.
slow_dash:
    ld (slow_hl), hl
    ld (slow_de), de
    ld (slow_bc), bc
    check_space
    ; The old line may have been where there is an edge now.
    ld a, c
    and $1F
    cp $1F
    jr z, _free
    ld b, a
    ld d, P_LEFT
    ld a, (de)
    and $1F
    cp $1F
    jr z, _no_left
    inc a
    cp b
    jr nc, slow_redraw
_no_left:
    ld d, P_RIGHT
    ld a, (de)
    cp $FF
    jr z, _free
    and $1F
    inc b
    cp b
    jr c, slow_redraw
    jr z, slow_redraw
_free:
    ld a, (slow_bc + 1)
    ld b, a
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    inc d
    ld a, (de)
    exx
    ld h, a
    exx
    ld a, c
    and $1F
    ld c, a
    cp $1F
    jr z, _was_none
    or l
    ld ixl, a                       ; Old address
    exx
    ld l, a
    xor a
    ld (hl), a
    inc l
    ld (hl), a
    exx
_was_none:
    ld a, b
    and $1F
    cp $1F
    jr z, _none
    or l
    exx
    ld l, a
    exx
    ld a, c
    ex af, af'
    ld a, b
    and $E0
    ld d, P_WIDTH
    ld c, a
    ld a, (de)
    or c
    ld c, a
    ld b, P_DASHES
    emit_table
    exx
    ex af, af'
    ld c, a
_none:
    ld a, c
    cp $1F
    jr z, slow_done
    ld a, ixl
    exx
    ld l, a
    ld d, 0
    ld c, d
    emit
    exx
slow_done:
    ld hl, (slow_hl)
    ld de, (slow_de)
    ld bc, (slow_bc)
    jp (iy)

; The rows that are far away are always dark, and only have their edges.  They are so close
; to each other that they can be in the same byte.
draw_far:
    ld a, (far_row)
far_next_row:
    ld l, a
    ld a, (top_row)
    dec a
    cp l
    jr z, far_sky
    ld h, P_NEW_LEFT
    ld a, (hl)
    ld h, P_LEFT
    cp (hl)
    jr nz, far_changed
    ld h, P_NEW_RIGHT
    ld a, (hl)
    ld h, P_RIGHT
    cp (hl)
    jr nz, far_changed
    ld h, P_STYLE
    ld a, (hl)
    cp STYLE_FAR
    jr nz, far_changed
far_next:
    ld a, l
    dec a
    jr far_next_row
far_sky:
    ; Rows above the road that belonged to it in the last frame
    ld a, (top_row)
    ld hl, old_top
    ld c, (hl)
    ld (hl), a
    ld hl, last_row
    ld (hl), c
    dec a
far_sky_row:
    ld hl, last_row
    cp (hl)
    jr c, far_end
    ld e, a
    ld iy, far_sky_done
    jp sky_row
far_sky_done:
    ld a, (row)
    dec a
    jr far_sky_row
far_end:
    ld hl, (draw_return)
    jp (hl)

far_changed:
    ld a, l
    ld (row), a
    ld e, l
    check_space
    ld d, P_ROWLOW
    ld a, (de)
    ld l, a
    inc d
    ld a, (de)
    ld h, a
    ; First and last column of the old edges
    ld d, P_STYLE
    ld a, (de)
    cp STYLE_FAR
    ld bc, $001F
    jr nz, far_erase
    ld d, P_LEFT
    ld a, (de)
    and $1F
    cp $1F
    jr z, far_old_right
    ld b, a
far_old_right:
    ld d, P_RIGHT
    ld a, (de)
    and $1F
    cp $1F
    jr z, far_erase
    inc a
    ld c, a
far_erase:
    ld d, P_DASH
    ld a, $1F
    ld (de), a
    ld a, STYLE_FAR
    ld d, P_STYLE
    ld (de), a
    ld a, c
    cp b
    jr nc, far_ordered
    ld bc, $001F
far_ordered:
    ld a, l
    or b
    ld l, a
    ld ixl, b
    ld ixh, c
    ld a, c
    sub b
    inc a
    ld b, a
    xor a
far_erase_byte:
    ld (hl), a
    inc l
    djnz far_erase_byte
    dec l
    ; New edges
    ld d, P_NEW_LEFT
    ld a, (de)
    ld d, P_LEFT
    ld (de), a
    ld b, P_EDGES
    far_edge
    jr nc, far_no_left
    cp ixl
    jr nc, far_no_left
    ld ixl, a
far_no_left:
    ld d, P_NEW_RIGHT
    ld a, (de)
    ld d, P_RIGHT
    ld (de), a
    or a
    jr z, far_no_right
    ld b, P_EDGES + 2
    far_edge
    jr nc, far_no_right
    inc a
    cp ixh
    jr c, far_no_right
    ld ixh, a
far_no_right:
    ; The first may also be further to the right than the last column, and the other way round.
    ld a, ixh
    sub ixl
    jr nc, far_count
    ld ixl, 0
    ld a, 31
far_count:
    add a, 2
    srl a
    ld c, a                         ; Number of words
    add a, a
    add a, ixl
    sub 33
    jr c, far_fits
    ld a, c
    add a, a
    neg
    add a, 32
    ld ixl, a
far_fits:
    ld a, l
    and $E0
    or ixl
    ld l, a
    ld a, c
    ld iy, far_listed
    jp list_words
far_listed:
    ld a, (row)
    ld l, a
    jp far_next

