; --- Water -------------------------------------------------------------------
;
; In every step, each unit of water moves by one cell at most:
;
;   1. If the cell below is free, it falls.
;   2. Otherwise it moves sideways in its direction, if the cell there is free or becomes free in the
;      same step.  So a whole row of water moves together.  Water that moves to the right does
;      this in even steps, and water that moves to the left in odd steps.
;   3. If something is in the way, the whole row of water turns around.
;
; This goes through the rows from the bottom to the top, so that nothing moves twice, and handles all
; 8 cells of a byte at once.  Nothing is ever copied or lost: a bit is only set where another
; one is cleared.  tools/model.cpp does exactly the same, and the tests compare them.
;
; Only pairs of bytes with their bit in AWAKE are looked at.  Water that moves sets the bits around it.
; Every 16 steps, finish_step clears those where nothing has moved for 4 steps, so water that has
; settled takes no time.  MOVED gets the same bits, and tells build_list where to look.

; One step: new water, movement, and what buckets and lava take.
water_step:
    call add_water
    ld a, (ticks)
    rra
    push af
    call nc, move_right
    pop af
    call c, move_left
    jp empty_sinks

; After build_list: count the step, and let settled water sleep.
finish_step:
    ld hl, (ticks)
    inc hl
    ld (ticks), hl
    ld a, l
    and 15
    cp 4
    ret nz
    ld hl, RECENT
    ld de, AWAKE
    ld b, ROWS
_row:
    ld a, (hl)
    ld (de), a
    ld (hl), 0
    inc l
    inc e
    djnz _row
    ret

; Every source lets out one unit per step, in one of 4 columns.
add_water:
    ld a, (water_on)
    or a
    ret z
    ld a, (source_count)
    ld b, a
    ld hl, sources
_source:
    push bc
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld c, (hl)
    inc hl
    push hl
    ld hl, (water_left)
    ld a, h
    or l
    jr z, _next
    ld a, (ticks)
    rrca
    rrca
    and 7
    ld hl, source_columns
    call add_hl_a
    ld a, (hl)
    bit 0, c
    jr z, _left
    rlca
    rlca
    rlca
    rlca
_left:
    ld c, a
    set 4, d
    ld a, (de)
    res 4, d
    ex de, hl
    or (hl)
    and c
    jr nz, _next                    ; There is still water.
    ld a, (hl)
    or c
    ld (hl), a
    ; The direction changes with every second unit, so that both sides get the same.
    ld a, (ticks)
    inc a
    bit 1, a
    jr z, _go_left
    set 3, h
    ld a, (hl)
    or c
    ld (hl), a
    res 3, h
_go_left:
    ld a, l
    call wake_bit
    ld c, a
    call row_of_address
    ld h, AWAKE / 256
    ld l, a
    call wake
    inc h
    ld a, c
    or (hl)
    ld (hl), a                      ; MOVED
    ld hl, (water_left)
    dec hl
    ld (water_left), hl
_next:
    pop hl
    pop bc
    djnz _source
    ret

; The columns in the left half of a byte, for 4 steps each.  Long runs look more like water, and less
; changes on the screen.
source_columns:
    db 2, 1, 2, 4, 4, 8, 4, 2

; Wake the pairs of bytes C in the row at HL in AWAKE.
wake:
    ld a, c
    or (hl)
    ld (hl), a
    set 7, l                        ; RECENT
    ld a, c
    or (hl)
    ld (hl), a
    res 7, l
    ret

; A = bit in AWAKE for the address with the low byte A.  Changes DE.
wake_bit:
    rra
    and 7
    or pair_bits & 255
    ld e, a
    ld d, pair_bits / 256
    ld a, (de)
    ret

; A = row of the cells at HL in one of the planes.
row_of_address:
    ld a, h
    and 7
    ld d, a
    ld a, l
    and $F0
    or d
    rlca
    rlca
    rlca
    rlca
    ret

add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; Go through the rows that are awake, from the bottom to the top, with their bits in C' and the address in
; WATER in HL: of the last byte in move_right, and of the first in move_left.
; Every byte then uses C = its water, and B = what moves sideways now.  The bit of its pair is in D', and
; all pairs where something has moved are collected in E'.
move_right:
    ld hl, AWAKE + ROWS - 2
    ld b, ROWS - 1
_row:
    ld a, (hl)
    or a
    jr nz, _busy
_next_row:
    dec l
    djnz _row
    ret
_busy:
    ld c, a
    ld de, $80 * 256
    ld a, l
    exx
    rlca
    rlca
    rlca
    rlca
    ld l, a
    and 7
    or WATER / 256
    ld h, a
    ld a, l
    or 15
    ld l, a
    add a, 16
    ld a, h
    adc a, 0
    ld (_below + 1), a
_pair:
    exx
    rlc d
    srl c
    exx
    jr c, _byte
    jr z, _row_done
    dec l
    dec l
    jp _pair
_row_done:
    exx
    ld a, e
    or a
    call nz, mark_rows
    jr _next_row

_byte:
    ld a, (hl)
    or a
    jp z, _skip
    ld c, a
    ld a, l
    add a, 16
    ld e, a
_below:
    ld d, 0                         ; Changed by the code above.
    ; What can fall?
    set 4, d
    ld a, (de)
    res 4, d
    ex de, hl
    or (hl)
    cpl
    and c
    jr z, _rests
    ld b, a
    and $81
    call nz, mark_edge
    exx
    ld a, e
    or d
    ld e, a
    exx
    ld a, b
    or (hl)
    ld (hl), a
    set 3, d
    set 3, h
    ld a, (de)
    and b
    or (hl)
    ld (hl), a                      ; It keeps its direction.
    ld a, b
    xor c
    ld c, a
    ld a, (de)
    and c
    ld (de), a
    ld b, a
    ex de, hl
    res 3, h
    ld (hl), c
    jp _sideways
_rests:
    ex de, hl
    set 3, h
    ld b, (hl)
    res 3, h
_sideways:
    ld a, b
    or a
    jp nz, _moves
_skip:
    ; The left byte of the pair comes after the right one.
    dec l
    bit 0, l
    jr z, _byte
    jp _pair

_moves:
    ld ixl, 0                       ; 1 = the cell to the right of this byte is free.
    jp p, _inside
    inc l
    set 4, h
    ld a, (hl)
    res 4, h
    or (hl)
    rrca
    jr c, _taken
    inc (hl)                        ; Sets bit 0.
    set 3, h
    inc (hl)
    res 3, h
    inc ixl
    bit 0, l
    call z, mark_right
_taken:
    dec l
_inside:
    set 4, h
    ld a, (hl)
    res 4, h
    or c
    ; A carry runs through each row of water with a free cell in front of it.  Carries only go
    ; to the left, so this happens in reverse.
    cpl
    ld e, a                         ; The free cells.
    ld d, REVERSED / 256
    ld a, (de)
    add a, a
    or ixl
    ld ixh, a
    ld e, b
    ld a, (de)
    ld e, a
    and ixh
    add a, e
    cpl
    and e
    ld e, a
    ld a, (de)
    ld d, a                         ; D = those that move.
    or a
    jr z, _still
    exx
    ld a, e
    or d
    ld e, a
    exx
    ld a, d
    rrca
    jr nc, _still
    bit 0, l
    call z, mark_left
_still:
    ; Only those that have moved keep their direction.
    ld a, d
    xor c
    sla d
    or d
    ld (hl), a
    set 3, h
    ld (hl), d
    res 3, h
    jp _skip

; Mark the pair to the left or to the right.  Changes AF.
mark_left:
    exx
    ld a, d
    add a, a
    jr mark_bits
mark_right:
    exx
    ld a, d
    srl a
mark_bits:
    or e
    ld e, a
    exx
    ret

; Water leaves cells A at the edges of the byte with the low address E.  If this is also the edge of
; the pair, the next one wakes up.
mark_edge:
    bit 0, e
    jr nz, _odd
    rrca
    jr c, mark_left
    ret
_odd:
    rlca
    jr c, mark_right
    ret

; Something has moved in the pairs E of the row at HL in AWAKE: wake them, and the rows above and below.
mark_rows:
    dec l
    ld a, e
    or (hl)
    ld (hl), a
    inc l
    ld a, e
    or (hl)
    ld (hl), a
    inc h                           ; MOVED
    ld a, e
    or (hl)
    ld (hl), a
    inc l
    ld a, e
    or (hl)
    ld (hl), a
    dec h
    ld a, e
    or (hl)
    ld (hl), a
    dec l
    ld a, (ticks)
    and 12
    ret nz
    ld c, e
    dec l
    call wake
    inc l
    call wake
    inc l
    call wake
    dec l
    ret

; The same as move_right, but mirrored.
move_left:
    ld hl, AWAKE + ROWS - 2
    ld b, ROWS - 1
_row:
    ld a, (hl)
    or a
    jr nz, _busy
_next_row:
    dec l
    djnz _row
    ret
_busy:
    ld c, a
    ld de, $01 * 256
    ld a, l
    exx
    rlca
    rlca
    rlca
    rlca
    ld l, a
    and 7
    or WATER / 256
    ld h, a
    ld a, l
    and $F0
    ld l, a
    add a, 16
    ld a, h
    adc a, 0
    ld (_below + 1), a
_pair:
    exx
    rrc d
    sla c
    exx
    jr c, _byte
    jr z, _row_done
    inc l
    inc l
    jp _pair
_row_done:
    exx
    ld a, e
    or a
    call nz, mark_rows
    jr _next_row

_byte:
    ld a, (hl)
    or a
    jp z, _skip
    ld c, a
    ld a, l
    add a, 16
    ld e, a
_below:
    ld d, 0                         ; Changed by the code above.
    set 4, d
    ld a, (de)
    res 4, d
    ex de, hl
    or (hl)
    cpl
    and c
    jr z, _rests
    ld b, a
    and $81
    call nz, mark_edge
    exx
    ld a, e
    or d
    ld e, a
    exx
    ld a, b
    or (hl)
    ld (hl), a
    set 3, d
    set 3, h
    ld a, (de)
    and b
    or (hl)
    ld (hl), a
    ld a, b
    xor c
    ld c, a
    ld a, (de)
    and c
    ld (de), a
    ex de, hl
    res 3, h
    ld (hl), c
    jp _sideways
_rests:
    ex de, hl
    set 3, h
    ld a, (hl)
    res 3, h
_sideways:
    cpl
    and c
    jp nz, _moves
_skip:
    inc l
    bit 0, l
    jr nz, _byte
    jp _pair

_moves:
    ld b, a
    ld ixl, 0
    rrca
    jr nc, _inside
    dec l
    set 4, h
    ld a, (hl)
    res 4, h
    or (hl)
    rlca
    jr c, _taken
    set 7, (hl)                     ; Its bit in RIGHT is 0, because there was no water.
    inc ixl
    bit 0, l
    call nz, mark_left
_taken:
    inc l
_inside:
    set 4, h
    ld a, (hl)
    res 4, h
    or c
    cpl
    add a, a
    or ixl
    and b
    add a, b
    cpl
    and b
    ld e, a                         ; Those that move.
    or a
    jr z, _still
    exx
    ld a, e
    or d
    ld e, a
    exx
    ld a, e
    rlca
    jr nc, _still
    bit 0, l
    call nz, mark_right
_still:
    ld a, e
    xor c
    srl e
    or e
    ld (hl), a
    xor e                           ; All of the others move to the right now.
    set 3, h
    ld (hl), a
    res 3, h
    jp _skip

; Remove the water that has reached a bucket, lava or a drain.
empty_sinks:
    ld hl, SINKS
_sink:
    ld a, (sinks_end)
    cp l
    ret z
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    ld a, (de)
    and (hl)
    jr nz, _catch
    inc l
    inc l
    jr _sink
_catch:
    ld c, a
    inc l
    ld a, (hl)
    inc l
    push hl
    or a
    jp m, _lost
    ; One unit after the other, until the bucket is full.
    push de
    call find_bucket                ; IX
    pop de
_unit:
    ld a, (ix + B_FILL)
    cp (ix + B_GOAL)
    jr z, _done
    ld a, c
    neg
    and c                           ; The lowest bit.
    ld b, a
    xor c
    ld c, a
    call _remove
    push bc
    push de
    call fill_bucket
    pop de
    pop bc
    ld a, c
    or a
    jr nz, _unit
_done:
    pop hl
    jr _sink
_lost:
    ld b, c
    call _remove
    ld hl, (spare)
_count:
    srl b
    jr nc, _more
    dec hl
_more:
    inc b
    dec b
    jr nz, _count
    ld (spare), hl
    ld a, SFX_LOST
    call play_sfx
    jr _done
; Take the units B out of the field at DE.
_remove:
    ld a, (de)
    xor b
    ld (de), a
    set 3, d
    ld a, b
    cpl
    ld h, a
    ld a, (de)
    and h
    ld (de), a
    res 3, d
    ret
