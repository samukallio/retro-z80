; --- Computer player ---------------------------------------------------------
;
; While a piece appears, all places where it can be dropped are rated, a few in every frame.
; The same is done for the piece that a hold would bring.  Then the buttons are pressed, one
; after the other.  There is only one computer player at a time.

CPU_PER_FRAME:      equ 4

; For every level: frames until the first button, frames between buttons, random mistakes.
cpu_skill:
    db 55, 14, 12
    db 45, 11, 11
    db 35, 9, 10
    db 27, 7, 9
    db 21, 5, 7
    db 15, 4, 4
    db 10, 3, 1
    db 5, 2, 1
    db 2, 1, 1

; A = byte B of the table for the level of player IX.
get_skill:
    ld a, (ix + P_CPU)
    dec a
    ld c, a
    add a, a
    add a, c
    add a, b
    ld hl, cpu_skill
    call add_hl_a
    ld a, (hl)
    ret

; A new piece: look at the playfield.
cpu_start:
    ld b, 0
    call get_skill
    ld (cpu_wait), a
    ld b, 2
    call get_skill
    ld (cpu_noise), a
    ld a, (ix + P_PIECE)
    ld (cpu_piece), a
    xor a
    ld (cpu_phase), a
    ld (cpu_turn), a
    ld (cpu_target + 2), a
    ld a, -2
    ld (cpu_x), a
    ld hl, $7FFF
    ld (cpu_best), hl
    ld hl, SPAWN_X * 256
    ld (cpu_target), hl
    ; Column heights, from the top.
    ld de, cpu_heights
    ld c, 0
_column:
    ld h, (ix + P_CELLS)
    ld l, c
    ld b, 0
_down:
    ld a, (hl)
    or a
    jr nz, _found
    ld a, l
    add a, 10
    ld l, a
    inc b
    ld a, b
    cp ROWS
    jr nz, _down
_found:
    ld a, b
    ld (de), a
    inc de
    inc c
    ld a, c
    cp 10
    jr nz, _column
    ; Blocks per row.
    ld de, cpu_counts
    ld h, (ix + P_CELLS)
    ld l, 0
    ld c, ROWS
_row:
    push bc
    ld bc, $0A00
_cell:
    ld a, (hl)
    or a
    jr z, _empty
    inc c
_empty:
    inc l
    djnz _cell
    ld a, c
    ld (de), a
    inc de
    pop bc
    dec c
    jr nz, _row
    ret

; Set P_INPUT and P_PRESSED of player IX.
cpu_think:
    xor a
    ld (ix + P_INPUT), a
    ld (ix + P_PRESSED), a
    ld a, (ix + P_STATE)
    cp ST_FALL
    ret nz
    ld hl, cpu_wait
    ld a, (hl)
    or a
    jr z, _awake
    dec (hl)
_awake:
    ld a, (cpu_phase)
    or a
    jr nz, _act
    ld b, CPU_PER_FRAME
_rate:
    push bc
    call cpu_rate
    pop bc
    ld a, (cpu_phase)
    or a
    ret nz
    djnz _rate
    ret

_act:
    ld a, (cpu_wait)
    or a
    ret nz
    ld b, 1
    call get_skill
    ld (cpu_wait), a
    ; Give up on places that cannot be reached.
    ld hl, cpu_phase
    inc (hl)
    ld a, (hl)
    cp 20
    ld a, 1 << BTN_UP
    jr nc, _press
    ld a, (cpu_target + 2)
    or a
    ld a, 1 << BTN_SELECT
    jr nz, _press
    ld a, (cpu_target)
    sub (ix + P_TURN)
    and 3
    jr z, _turned
    cp 3
    ld a, 1 << BTN_A
    jr nz, _press
    ld a, 1 << BTN_B
    jr _press
_turned:
    ld a, (cpu_target + 1)
    sub (ix + P_X)
    jr z, _there
    ld a, 1 << BTN_RIGHT
    jp p, _press
    ld a, 1 << BTN_LEFT
    jr _press
_there:
    ld a, 1 << BTN_UP
_press:
    ld (ix + P_INPUT), a
    ld (ix + P_PRESSED), a
    ret

; Rate one place, and go on to the next one.
cpu_rate:
    call cpu_cost
    jr c, _next
    ld de, (cpu_best)
    push hl
    or a
    sbc hl, de
    pop hl
    jr nc, _next
    ld (cpu_best), hl
    ld a, (cpu_turn)
    ld (cpu_target), a
    ld a, (cpu_x)
    ld (cpu_target + 1), a
    ld hl, cpu_piece
    ld a, (ix + P_PIECE)
    sub (hl)
    ld (cpu_target + 2), a
_next:
    ld hl, cpu_x
    inc (hl)
    ld a, (hl)
    cp 9
    ret nz
    ld (hl), -2
    ; Next rotation, if it is a different one.
    ld a, (cpu_piece)
    ld hl, turn_counts - 1
    call add_hl_a
    ld c, (hl)
    ld hl, cpu_turn
    inc (hl)
    ld a, (hl)
    cp c
    ret c
    ld (hl), 0
    ; The other piece.
    ld a, (ix + P_CPU)
    cp 4
    jr c, _done
    ld a, (ix + P_HELD)
    ld hl, cpu_piece
    or a
    jr nz, _done
    ld a, (hl)
    cp (ix + P_PIECE)
    jr nz, _done
    ld a, (ix + P_HOLD)
    or a
    jr nz, _hold
    ld a, (ix + P_QUEUE)
_hold:
    cp (hl)
    jr z, _done
    ld (hl), a
    ret
_done:
    ld a, 1
    ld (cpu_phase), a
    ret

turn_counts:
    db 2, 1, 4, 2, 2, 4, 4          ; I O T S Z J L

; HL = cost of dropping the piece here, or carry if it does not fit.
cpu_cost:
    ld a, (cpu_turn)
    ld d, a
    ld a, (cpu_piece)
    call piece_blocks
    ; Find the row: the lowest one where all of the blocks are above the others.
    push hl
    ld a, (cpu_x)
    ld e, a
    ld d, ROWS
    ld b, 4
_block:
    ld a, (hl)
    inc hl
    inc hl
    ld c, a
    and $0F
    add a, e
    cp 10
    jp nc, _outside
    push hl
    ld hl, cpu_heights
    call add_hl_a
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and $0F
    cpl                             ; Height - 1 - Y
    add a, (hl)
    pop hl
    cp d
    jr nc, _higher
    ld d, a
_higher:
    djnz _block
    ld a, d
    cp 2
    jp c, _outside
    cp ROWS
    jp nc, _outside
    push de
    ld hl, cpu_heights
    ld de, cpu_new
    ld bc, 10
    ldir
    pop de
    pop hl
    ; Put the blocks there.
    push hl
    xor a
    ld (cpu_lines), a
    ld (cpu_holes), a
    ld iyh, a                       ; Rows that the columns get higher.
    ld iyl, a                       ; A block in the last column.
    ld b, 4
_put:
    push bc
    ld a, (hl)
    inc hl
    ld b, (hl)                      ; Links.
    inc hl
    push hl
    ld c, a
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, d
    push af
    ld hl, cpu_counts
    call add_hl_a
    inc (hl)
    ld a, (hl)
    cp 10
    jr nz, _not_full
    ld hl, cpu_lines
    inc (hl)
_not_full:
    ld a, c
    and $0F
    add a, e
    cp 9
    jr nz, _not_last
    ld iyl, 1
_not_last:
    ld hl, cpu_heights
    call add_hl_a
    pop af
    ld c, a                         ; Row.
    bit LINK_DOWN, b
    jr nz, _not_lowest
    ld a, (hl)
    dec a
    sub c
    push hl
    ld hl, cpu_holes
    add a, (hl)
    ld (hl), a
    pop hl
_not_lowest:
    bit LINK_UP, b
    jr nz, _not_highest
    ld a, (hl)
    sub c
    add a, iyh
    ld iyh, a
    ld a, cpu_new - cpu_heights
    call add_hl_a
    ld (hl), c
_not_highest:
    pop hl
    pop bc
    djnz _put
    pop hl
    ; Restore the counts.
    ld b, 4
_restore:
    ld a, (hl)
    inc hl
    inc hl
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, d
    push hl
    ld hl, cpu_counts
    call add_hl_a
    dec (hl)
    pop hl
    djnz _restore

    ; Differences between neighbours.  Those of 3 or more need an I.
    ld hl, cpu_new
    ld bc, $0900
_difference:
    ld a, (hl)
    inc hl
    sub (hl)
    jr nc, _positive
    neg
_positive:
    cp 3
    jr c, _shallow
    inc a
    inc a
_shallow:
    add a, c
    ld c, a
    djnz _difference
    ; Cost = 5 * height + 12 * holes + 2 * differences + rows + mistakes
    ld h, 0
    ld l, c
    add hl, hl
    ld a, (cpu_holes)
    ld de, 12
    call add_product
    ld a, iyh
    ld de, 5
    call add_product
    ; Less than four rows are only good if the blocks are more than 9 rows high.  Otherwise,
    ; the last column is kept free for an I.
    ld a, (cpu_lines)
    cp 4
    jr z, _add
    ld c, a
    call cpu_highest
    cp 15
    jr c, _low
    ld de, 270
    add hl, de
    ld a, iyl
    or a
    jr z, _add
    ld de, 30
    add hl, de
    jr _add
_low:
    ld de, -60
    ld a, c
    call add_product
    ld de, 300
    add hl, de
_add:
    ld a, (cpu_noise)
    call random_below
    call add_hl_a
    or a
    ret
_outside:
    pop hl
    scf
    ret

; HL = HL + A * DE
add_product:
    or a
    ret z
_loop:
    add hl, de
    dec a
    jr nz, _loop
    ret

; A = first row that is used in any column.
cpu_highest:
    push hl
    push bc
    ld hl, cpu_heights
    ld bc, $0A00 + ROWS
_column:
    ld a, (hl)
    inc hl
    cp c
    jr nc, _lower
    ld c, a
_lower:
    djnz _column
    ld a, c
    pop bc
    pop hl
    ret
