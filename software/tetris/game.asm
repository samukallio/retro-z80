; --- Rules -------------------------------------------------------------------

; States of a player.
ST_NEXT:            equ 0           ; The next piece appears when the timer ends.
ST_FALL:            equ 1
ST_CLEAR:           equ 2           ; Full rows disappear, the timer counts up.
ST_DEAD:            equ 3           ; The playfield fills up, the timer counts up.

LOCK_TIME:          equ 25
LOCK_MOVES:         equ 15
REPEAT_DELAY:       equ 9
REPEAT_RATE:        equ 2
NEXT_TIME:          equ 4
FLASH_TIME:         equ 4
MESSAGE_TIME:       equ 90
CLEAR_TIME:         equ 17
SPAWN_X:            equ 3
SPAWN_Y:            equ 2

; HL = the blocks of piece A in rotation D: position, tile, ...
piece_blocks:
    dec a
    add a, a
    add a, a
    add a, d
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, PIECES
    add hl, bc
    ret

; HL = address of byte A of player IX.
player_field:
    push ix
    pop hl
    jp add_hl_a

; HL = the blocks of the current piece, E = X, D = Y.
current_piece:
    ld d, (ix + P_TURN)
    ld a, (ix + P_PIECE)
    call piece_blocks
    ld e, (ix + P_X)
    ld d, (ix + P_Y)
    ret

; Carry: the blocks at HL do not fit at X = E, Y = D.  Keeps HL and DE.
collide:
    push hl
    exx
    ld h, (ix + P_CELLS)
    exx
    ld b, 4
_block:
    ld a, (hl)
    inc hl
    inc hl
    ld c, a
    and $0F
    add a, e
    cp 10
    jr nc, _hit
    ld iyl, a
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, d
    cp ROWS
    jr nc, _hit
    ld c, a                         ; 10 * Y + X
    add a, a
    add a, a
    add a, c
    add a, a
    add a, iyl
    exx
    ld l, a
    ld a, (hl)
    exx
    or a
    jr nz, _hit
    djnz _block
    pop hl
    ret
_hit:
    pop hl
    scf
    ret

; D = row where the piece at HL, X = E, Y = D would land.
find_floor:
    inc d
    call collide
    jr nc, find_floor
    dec d
    ret

; Move the current piece by C columns.  Carry if it does not fit.
shift_piece:
    push bc
    call current_piece
    pop bc
    ld a, e
    add a, c
    ld e, a
    push de
    call collide
    pop de
    ret c
    ld (ix + P_X), e
    ld (ix + P_KICK), 0
; The piece was moved, so it does not lock yet.
moved:
    ld a, (ix + P_LOCK)
    cp LOCK_TIME
    jr z, _ok
    ld a, (ix + P_MOVES)
    or a
    ret z
    dec (ix + P_MOVES)
    ld (ix + P_LOCK), LOCK_TIME
_ok:
    or a
    ret

; Rotate the current piece: C = 1 clockwise, 3 counterclockwise.
rotate_piece:
    ld a, (ix + P_PIECE)
    cp PIECE_O
    ret z
    ld hl, kicks
    cp PIECE_I
    ld a, 32
    call z, add_hl_a
    ld a, (ix + P_TURN)
    ld b, a
    add a, c
    and 3
    ld (temp), a                    ; New rotation.
    dec c
    jr z, _clockwise
    ; Counterclockwise: the opposite of the way back.
    ld b, a
    ld de, KICKS_BACK - kicks
    add hl, de
_clockwise:
    ld a, b
    add a, a
    add a, a
    add a, a
    call add_hl_a                   ; HL = offsets to try.
    ld a, (temp)
    push hl
    ld d, a
    ld a, (ix + P_PIECE)
    call piece_blocks
    ex (sp), hl
    push hl
    pop iy                          ; Offsets.  IYL is used by collide, so keep a copy.
    pop hl                          ; Blocks.
    ld e, (ix + P_X)
    ld d, (ix + P_Y)
    ld a, 1
_test:
    ld (temp + 1), a
    push iy
    call collide
    pop iy
    jr nc, _fits
    ld a, (temp + 1)
    inc a
    cp 6
    ret z
    ld b, a
    ld a, (ix + P_X)
    add a, (iy)
    ld e, a
    ld a, (ix + P_Y)
    add a, (iy + 1)
    ld d, a
    inc iy
    inc iy
    ld a, b
    jr _test
_fits:
    ld (ix + P_X), e
    ld (ix + P_Y), d
    ld a, (temp)
    ld (ix + P_TURN), a
    ld a, (temp + 1)
    ld (ix + P_KICK), a
    ld a, SFX_TURN
    call play_sfx
    jp moved

; One frame of player IX, with its input in P_INPUT and P_PRESSED.
update_player:
    ld a, (ix + P_STATE)
    or a
    jr z, update_next
    dec a
    jp z, update_fall
    dec a
    jp z, update_clear
    ; Dead.
    inc (ix + P_TIMER)
    ret nz
    dec (ix + P_TIMER)
    ret

update_next:
    dec (ix + P_TIMER)
    ret nz
    call take_next
    ld (ix + P_HELD), 0
; Let piece A appear at the top.
spawn_piece:
    ld (ix + P_PIECE), a
    ld (ix + P_TURN), 0
    ld (ix + P_X), SPAWN_X
    ld (ix + P_Y), SPAWN_Y
    ld (ix + P_LOWEST), SPAWN_Y
    ld (ix + P_FALL), 0
    ld (ix + P_LOCK), LOCK_TIME
    ld (ix + P_MOVES), LOCK_MOVES
    ld (ix + P_KICK), 0
    ld (ix + P_STATE), ST_FALL
    ld a, (ix + P_CPU)
    or a
    call nz, cpu_start
    call current_piece
    call collide
    jp c, player_dies
    ; The first row comes at once.
    inc d
    call collide
    ret c
    ld (ix + P_Y), d
    ld (ix + P_LOWEST), d
    ret

; A = the next piece.
take_next:
    ld a, P_QUEUE
    call player_field
    ld a, (hl)
    ld d, h
    ld e, l
    inc hl
    ld bc, 13
    ldir
    dec (ix + P_QUEUED)
    set HUD_NEXT, (ix + P_HUD)
; Add another set of seven pieces, in random order, if there are less than seven.
fill_queue:
    push af
    ld a, (ix + P_QUEUED)
    cp 7
    jr nc, _enough
    add a, P_QUEUE
    call player_field
    ld (ix + P_QUEUED), a
    push hl
    ld b, 7
_set:
    ld (hl), b
    inc hl
    djnz _set
    pop hl
    ld b, 7
_shuffle:
    ld a, b
    call random_below
    push hl
    ld c, (hl)
    call add_hl_a
    ld a, (hl)
    ld (hl), c
    pop hl
    ld (hl), a
    inc hl
    djnz _shuffle
    push ix
    pop de
    or a
    sbc hl, de
    ld a, l
    sub P_QUEUE
    ld (ix + P_QUEUED), a
_enough:
    pop af
    ret

update_fall:
    ; Swap with the piece on hold.
    bit BTN_SELECT, (ix + P_PRESSED)
    jr z, _no_hold
    ld a, (ix + P_HELD)
    or a
    jr nz, _no_hold
    ld (ix + P_HELD), 1
    set HUD_HOLD, (ix + P_HUD)
    ld a, SFX_HOLD
    call play_sfx
    ld a, (ix + P_HOLD)
    ld c, (ix + P_PIECE)
    ld (ix + P_HOLD), c
    or a
    call z, take_next
    jp spawn_piece
_no_hold:
    bit BTN_A, (ix + P_PRESSED)
    ld c, 1
    call nz, rotate_piece
    bit BTN_B, (ix + P_PRESSED)
    ld c, 3
    call nz, rotate_piece

    ; To the side: once, and after a delay again and again.
    ld a, (ix + P_INPUT)
    and 3
    jr z, _still
    cp 3
    jr z, _still
    ld c, 1
    rra
    jr nc, _direction
    ld c, -1
_direction:
    ld a, (ix + P_PRESSED)
    and 3
    ld a, REPEAT_DELAY
    jr nz, _step
    dec (ix + P_REPEAT)
    jr nz, _still
    ld a, REPEAT_RATE
_step:
    ld (ix + P_REPEAT), a
    call shift_piece
    jr c, _wall
    ld a, SFX_MOVE
    call play_sfx
    jr _still
_wall:
    ld (ix + P_REPEAT), 1           ; Moves on as soon as there is a gap.
_still:
    bit BTN_UP, (ix + P_PRESSED)
    jp nz, drop_piece

    ; HL = speed.
    ld a, (ix + P_LEVEL)
    add a, a
    ld hl, gravity_table
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    bit BTN_DOWN, (ix + P_INPUT)
    jr z, _speed
    ld de, 160                      ; The down button is not slower than the level.
    or a
    sbc hl, de
    add hl, de
    jr nc, _speed
    ex de, hl
_speed:
    ld e, (ix + P_FALL)
    ld d, 0
    add hl, de
    ld (ix + P_FALL), l
    ld b, h
    inc b
    jr _rows
_fall:
    push bc
    call current_piece
    inc d
    call collide
    pop bc
    jr c, _floor
    ld (ix + P_Y), d
    ld (ix + P_KICK), 0
    ; It may be moved as often as before when it reaches a new row.
    ld a, d
    cp (ix + P_LOWEST)
    jr c, _known
    jr z, _known
    ld (ix + P_LOWEST), d
    ld (ix + P_MOVES), LOCK_MOVES
_known:
    ld (ix + P_LOCK), LOCK_TIME
    bit BTN_DOWN, (ix + P_INPUT)
    jr z, _rows
    push bc
    ld hl, 1
    call add_score
    pop bc
_rows:
    djnz _fall
    call current_piece
    inc d
    call collide
    ret nc
_floor:
    ld (ix + P_FALL), 0
    dec (ix + P_LOCK)
    ret nz
    ld a, SFX_LOCK
    call play_sfx
    call remember_piece
    ld a, (ix + P_Y)
    ld (ix + P_LAST + 4), a         ; No trail.
    jr lock_piece

; Drop the piece to the floor.
drop_piece:
    call remember_piece
    call current_piece
    push de
    call find_floor
    pop bc
    ld a, d
    cp b
    jr z, _score                    ; Still counts as a rotation if it does not move.
    ld (ix + P_KICK), 0
_score:
    ld (ix + P_Y), d
    ld (ix + P_LAST + 3), d
    sub b
    add a, a                        ; Two points per row.
    call to_bcd
    ld l, a
    ld h, 0
    call add_score
    ld a, SFX_DROP
    call play_sfx
    ld a, 3
    ld (thump), a
    jr lock_piece

; Copy the piece, for the flash and the trail.
remember_piece:
    push ix
    pop hl
    ld bc, P_PIECE
    add hl, bc
    ld d, h
    ld e, l
    ld bc, P_LAST - P_PIECE
    ex de, hl
    add hl, bc
    ex de, hl
    ld bc, 4
    ldir
    ld a, (ix + P_Y)
    ld (de), a
    ld (ix + P_FLASH), FLASH_TIME
    ret

; Put the piece into the playfield, and see what happens.
lock_piece:
    call find_spin
    ld (ix + P_M_SPIN), a
    call current_piece
    ld b, 4
    ld c, 0                         ; Set if a part of it is visible.
_block:
    push bc
    ld a, (hl)
    ld c, a
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, d
    ld b, a
    ld a, c
    and $0F
    add a, e
    ld c, a
    ld a, b
    push de
    call cell_index
    pop de
    inc hl
    push hl
    ld b, (hl)
    ld h, (ix + P_CELLS)
    ld l, a
    ld (hl), b
    pop hl
    inc hl
    pop bc
    cp HIDDEN * 10
    jr c, _hidden
    ld c, 1
_hidden:
    djnz _block
    ld (ix + P_PIECE), 0
    ld a, c
    or a
    jp z, player_dies
    call find_rows
    jr nz, _clear
    ; No full row.
    ld (ix + P_COMBO), $FF
    ld a, (ix + P_M_SPIN)
    or a
    call nz, reward
    call add_garbage
_next:
    ld (ix + P_STATE), ST_NEXT
    ld (ix + P_TIMER), NEXT_TIME
    ret
_clear:
    call reward
    ld (ix + P_STATE), ST_CLEAR
    ld (ix + P_TIMER), 0
    ret

; A = 10 * A + C.  Changes E.
cell_index:
    ld e, a
    add a, a
    add a, a
    add a, e
    add a, a
    add a, c
    ret

; A = 1 for a small T-spin, 2 for a full one: the last move was a rotation, and three of
; the corners around the centre of the T are used, both of those at its tip for a full one.
find_spin:
    ld a, (ix + P_PIECE)
    sub PIECE_T
    jr nz, _none
    or (ix + P_KICK)
    ret z
    ld hl, _corners
    ld bc, $0400                    ; C = used corners as bits, starting at the upper left.
    ld iyh, 0
_corner:
    push bc
    ld a, (ix + P_X)
    add a, (hl)
    inc hl
    ld c, a
    ld a, (ix + P_Y)
    add a, (hl)
    inc hl
    cp ROWS
    jr nc, _wall
    ld b, a
    ld a, c
    cp 10
    jr nc, _wall
    ld a, b
    call cell_index
    push hl
    ld l, a
    ld h, (ix + P_CELLS)
    ld a, (hl)
    pop hl
    or a
    scf
    jr nz, _used
    or a
    jr _used
_wall:
    scf
_used:
    pop bc
    jr nc, _free
    inc iyh                         ; Keeps carry.
_free:
    rr c
    djnz _corner
    ld a, iyh
    cp 3
    jr c, _none
    ld a, (ix + P_KICK)
    cp 5                            ; The last test always makes it a full one.
    ld a, 2
    ret z
    ; Turn the corners so that those at the tip are bits 0 and 1.
    ld a, c
    rrca
    rrca
    rrca
    rrca
    or c
    ld b, (ix + P_TURN)
    inc b
    jr _turned
_turn:
    rrca
_turned:
    djnz _turn
    and 3
    cp 3
    ld a, 2
    ret z
    dec a
    ret
_none:
    xor a
    ret
_corners:
    db 0, 0, 2, 0, 2, 2, 0, 2

; Put the full rows into P_ROWS.  A = P_CLEAR = their number, Z if there are none.
find_rows:
    push ix
    pop de
    ld hl, P_ROWS
    add hl, de
    ex de, hl
    ld (ix + P_CLEAR), 0
    ld h, (ix + P_CELLS)
    ld l, 0
    ld c, 0
_row:
    push hl
    ld b, 10
_cell:
    ld a, (hl)
    or a
    jr z, _gap
    inc l
    djnz _cell
    ld a, c
    ld (de), a
    inc de
    inc (ix + P_CLEAR)
_gap:
    pop hl
    ld a, l
    add a, 10
    ld l, a
    inc c
    ld a, c
    cp ROWS
    jr nz, _row
    ld a, (ix + P_CLEAR)
    or a
    ret

; Add the BCD number HL to the score.
add_score:
    push ix
    pop de
    ld a, P_SCORE
    add a, e
    ld e, a
    jr nc, _add
    inc d
_add:
    set HUD_SCORE, (ix + P_HUD)
    jp add_bcd

; Points for 0 to 4 rows, times the level: normal, small T-spin, full T-spin.  Then the
; same for a difficult clear right after another one.
point_table:
    dw 0, $0100, $0300, $0500, $0800
    dw $0100, $0200, $0400, 0, 0
    dw $0400, $0800, $1200, $1600, 0
    dw 0, 0, 0, 0, $1200
    dw $0100, $0300, $0600, 0, 0
    dw $0400, $1200, $1800, $2400, 0
; Rows of garbage.
attack_table:
    db 0, 0, 1, 2, 4
    db 0, 0, 1, 0, 0
    db 0, 2, 4, 6, 0
combo_table:
    db 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 5

; Points, garbage and a message for P_CLEAR rows with P_M_SPIN.
reward:
    ld a, (ix + P_CLEAR)
    ld (ix + P_M_CLEAR), a
    ld (ix + P_M_B2B), 0
    ld (ix + P_M_COMBO), 0
    ; HL = index into the tables.
    ld a, (ix + P_M_SPIN)
    ld l, a
    add a, a
    add a, a
    add a, l
    add a, (ix + P_CLEAR)
    ld l, a
    ld h, 0
    ld de, attack_table
    push hl
    add hl, de
    ld a, (hl)
    ld (temp), a
    pop hl
    ld a, (ix + P_CLEAR)
    or a
    jr z, _points
    ; Is it a difficult one?
    sub 4
    jr z, _difficult
    ld a, (ix + P_M_SPIN)
    or a
    jr nz, _difficult
    ld (ix + P_B2B), 0
    jr _points
_difficult:
    ld a, (ix + P_B2B)
    ld (ix + P_B2B), 1
    or a
    jr z, _points
    ld (ix + P_M_B2B), 1
    ld de, 15
    add hl, de
    ld a, (temp)
    inc a
    ld (temp), a
_points:
    add hl, hl
    ld de, point_table
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    call score_times_level
    ; Combo.
    ld a, (ix + P_CLEAR)
    or a
    jr z, _message
    inc (ix + P_COMBO)
    ld a, (ix + P_COMBO)
    ld (ix + P_M_COMBO), a
    or a
    jr z, _perfect
    ld b, a
_combo_points:
    push bc
    ld hl, $0050
    call score_times_level
    pop bc
    djnz _combo_points
    ld a, (ix + P_COMBO)
    cp 11
    jr c, _combo_attack
    ld a, 11
_combo_attack:
    ld hl, combo_table
    call add_hl_a
    ld a, (temp)
    add a, (hl)
    ld (temp), a
_perfect:
    ; Is the playfield empty after this?  Then it has as many blocks as the full rows.
    ld h, (ix + P_CELLS)
    ld l, 0
    ld bc, ROWS * 10 * 256
_count:
    ld a, (hl)
    or a
    jr z, _empty
    inc c
_empty:
    inc l
    djnz _count
    ld a, (ix + P_CLEAR)
    push bc
    ld c, 0
    call cell_index
    pop bc
    cp c
    jr nz, _lines
    ld (ix + P_M_CLEAR), 5
    ld hl, $2000
    call score_times_level
    ld a, (temp)
    add a, 6
    ld (temp), a
_lines:
    call count_lines
    call send_garbage
_message:
    ; Single rows do not need one, except for combos.
    ld a, (ix + P_M_CLEAR)
    dec a
    or (ix + P_M_SPIN)
    or (ix + P_M_COMBO)
    jr z, _sound
    ld (ix + P_MESSAGE), MESSAGE_TIME
    set HUD_MESSAGE, (ix + P_HUD)
_sound:
    ld a, (ix + P_M_SPIN)
    or a
    ld a, SFX_SPIN
    jr nz, _play
    ld a, (ix + P_CLEAR)
    add a, SFX_CLEAR - 1
_play:
    jp play_sfx

; Add HL * level to the score.
score_times_level:
    ld b, (ix + P_LEVEL)
    inc b
_level:
    push bc
    push hl
    call add_score
    pop hl
    pop bc
    djnz _level
    ret

; Count P_CLEAR lines, and go to the next level after every 10.
count_lines:
    ld a, P_LINES
    call player_field
    ld a, (ix + P_CLEAR)
    call add_short
    set HUD_LINES, (ix + P_HUD)
    ld a, (mode)
    or a
    ret nz                          ; Only in the marathon.
    ld a, (ix + P_TO_NEXT)
    sub (ix + P_CLEAR)
    ld (ix + P_TO_NEXT), a
    jr z, _up
    ret nc
_up:
    add a, 10
    ld (ix + P_TO_NEXT), a
; Also used in versus games.
level_up:
    ld a, (ix + P_LEVEL)
    cp 19
    ret z
    inc (ix + P_LEVEL)
    set HUD_LEVEL, (ix + P_HUD)
    ld a, SFX_LEVEL
    jp play_sfx

; HL = the other player.
other_player:
    ld hl, player1
    ld a, ixl
    cp player1 & 255
    ret nz
    ld hl, player2
    ret

; Send (temp) rows of garbage.  They cancel those that are coming.
send_garbage:
    ld a, (versus)
    or a
    ret z
    ld a, (temp)
    or a
    ret z
    push ix
    pop hl
    push af
    call to_bcd
    ld c, a
    ld a, P_SENT
    call add_hl_a
    ld a, c
    call add_short
    set HUD_LINES, (ix + P_HUD)
    pop af
    ld b, a
    set HUD_INCOMING, (ix + P_HUD)
_cancel:
    ld a, (ix + P_INCOMING)
    or a
    jr z, _send
    dec (ix + P_INCOMING)
    djnz _cancel
    ret
_send:
    push ix
    push bc
    call other_player
    push hl
    pop ix
    pop bc
    ld a, (ix + P_INCOMING)
    add a, b
    cp 20
    jr c, _add
    ld a, 20
_add:
    ld (ix + P_INCOMING), a
    set HUD_INCOMING, (ix + P_HUD)
    pop ix
    ld a, SFX_SEND
    jp play_sfx

; Insert up to 8 of the rows that were sent, with one gap in the same column.
add_garbage:
    ld a, (ix + P_INCOMING)
    or a
    ret z
    cp 9
    jr c, _rows
    ld a, 8
_rows:
    ld b, a
    ld a, (ix + P_INCOMING)
    sub b
    ld (ix + P_INCOMING), a
    set HUD_INCOMING, (ix + P_HUD)
    ld a, 10
    call random_below
    ld c, a
    push bc
    ld a, b
    ld c, 0
    call cell_index
    ld h, (ix + P_CELLS)            ; Move the others up.
    ld d, h
    ld e, 0
    ld l, a
    neg
    add a, ROWS * 10
    ld c, a
    ld b, 0
    ldir
    ex de, hl
    pop bc
_row:
    ld e, 10
    ld d, c
_cell:
    ld (hl), TILE_GARBAGE
    ld a, d
    or a
    jr nz, _full
    ld (hl), a
_full:
    dec d
    inc l
    dec e
    jr nz, _cell
    djnz _row
    ld (ix + P_FLASH), 0            ; It is in another place now.
    ld a, SFX_GARBAGE
    jp play_sfx

update_clear:
    inc (ix + P_TIMER)
    ld a, (ix + P_TIMER)
    cp CLEAR_TIME
    ret c
    ; Remove the rows, from the top to the bottom.
    ld a, P_ROWS
    call player_field
    ld b, (ix + P_CLEAR)
_row:
    push bc
    push hl
    ld a, (hl)
    ld c, 0
    call cell_index
    ld d, (ix + P_CELLS)
    ld e, a
    ; The blocks above and below are cut off.
    ld h, d
    ld b, 10
    push af
_cut:
    dec a
    ld l, a
    res LINK_DOWN, (hl)
    push af
    add a, 20
    ld l, a
    cp ROWS * 10
    jr nc, _bottom
    res LINK_UP, (hl)
_bottom:
    pop af
    djnz _cut
    pop af
    ; Move everything above it down.
    add a, 9
    ld e, a
    sub 10
    ld l, a
    inc a
    ld c, a
    ld b, 0
    jr z, _top
    lddr
_top:
    ld h, d
    ld l, 0
    ld b, 10
_empty:
    ld (hl), 0
    inc l
    djnz _empty
    pop hl
    inc hl
    pop bc
    djnz _row
    ld (ix + P_STATE), ST_NEXT
    ld (ix + P_TIMER), 1
    ld a, SFX_LOCK
    jp play_sfx

player_dies:
    ld (ix + P_PIECE), 0
    ld (ix + P_STATE), ST_DEAD
    ld (ix + P_TIMER), 0
    ld a, 1
    ld (over), a
    ld a, SFX_DEAD
    jp play_sfx

; --- Drawing the playfields --------------------------------------------------

; Draw everything that has changed in the playfield of player IX.
render_player:
    ld de, WANT
    ld a, (paused)
    or a
    jr nz, _hide
    ld h, (ix + P_CELLS)
    ld l, HIDDEN * 10
    ld bc, 200
    ldir
    call want_effects
    jr draw_changes
_hide:
    ld h, d
    ld l, e
    ld (hl), TILE_EMPTY
    inc e
    ld bc, 199
    ldir

; Compare WANT with DRAWN.
draw_changes:
    ld h, WANT / 256
    ld d, (ix + P_DRAWN)
    ld l, 0
    ld e, l
    ld c, WELL_TOP_LARGE
    ld a, (tile_size)
    cp 8
    jr nz, _row
    ld c, WELL_TOP_SMALL
_row:
    ld b, 10
_cell:
    ld a, (de)
    cp (hl)
    jr nz, _changed
_next:
    inc e
    inc l
    djnz _cell
    ld a, (tile_size)
    add a, c
    ld c, a
    ld a, l
    cp 200
    jr nz, _row
    ret
_changed:
    push hl
    push de
    push bc
    ld a, (hl)
    ld (de), a
    ld d, a
    ; Column: 3 or 2 units of 4 pixels per cell.
    ld a, 10
    sub b
    ld b, a
    ld a, (tile_size)
    sub 8
    jr z, _small
    ld a, b
_small:
    add a, b
    add a, b
    add a, (ix + P_WELL)
    ld b, c
    ld c, a
    ld a, d
    call draw_tile
    pop bc
    pop de
    pop hl
    jr _next

; Add everything that is not in CELLS to WANT.
want_effects:
    ; Trail and flash of the last piece.
    ld a, (ix + P_FLASH)
    or a
    jr z, _piece
    dec (ix + P_FLASH)
    call want_trail
    call last_piece
    ld iy, TILE_FLASH * 256
    call put_blocks
_piece:
    ld a, (ix + P_PIECE)
    or a
    jr z, _clear
    call current_piece
    call find_floor
    ld iy, TILE_GHOST * 256 + $0F
    call put_blocks
    call current_piece
    ld iy, $00FF
    call put_blocks
_clear:
    ld a, (ix + P_STATE)
    cp ST_DEAD
    jr z, want_dead
    cp ST_CLEAR
    ret nz
    ; Full rows disappear from the centre outwards.
    ld a, P_ROWS
    call player_field
    ld b, (ix + P_CLEAR)
_row:
    push bc
    ld a, (hl)
    inc hl
    push hl
    sub HIDDEN
    jr c, _hidden
    ld c, 0
    call cell_index
    ld l, a
    ld h, WANT / 256
    ld c, -9                        ; Twice the distance from the centre.
_cell:
    ld a, c
    or a
    jp p, _right
    neg
_right:
    ld b, a
    ld a, (ix + P_TIMER)
    sub 2
    sub b
    jr c, _white
    jr z, _white
    inc a
    srl a
    cp 4
    jr nc, _gone
    inc a
    jr _put
_white:
    ld a, TILE_FLASH
    jr _put
_gone:
    xor a
_put:
    ld (hl), a
    inc l
    inc c
    inc c
    ld a, c
    cp 11
    jr nz, _cell
_hidden:
    pop hl
    pop bc
    djnz _row
    ret

; Fill the playfield from the bottom to the top after the end.
want_dead:
    ld a, (ix + P_TIMER)
    srl a
    ret z
    cp 20
    jr c, _rows
    ld a, 20
_rows:
    ld c, 0
    call cell_index
    ld b, a
    ld hl, WANT + 200
_cell:
    dec hl
    ld (hl), TILE_GARBAGE
    djnz _cell
    ret

; Like current_piece, but the last one that was placed.
last_piece:
    ld d, (ix + P_LAST + 1)
    ld a, (ix + P_LAST)
    call piece_blocks
    ld e, (ix + P_LAST + 2)
    ld d, (ix + P_LAST + 3)
    ret

; Put four blocks into WANT.  IYL = bits of the tile to keep, IYH = bits to add.
put_blocks:
    ld b, 4
_block:
    push bc
    ld a, (hl)
    ld c, a
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, d
    ld b, a
    ld a, c
    and $0F
    add a, e
    ld c, a
    inc hl
    ld a, (hl)
    inc hl
    and iyl
    or iyh
    call put_tile
    pop bc
    djnz _block
    ret

; Put tile A into WANT at row B, column C, if it is visible.  Keeps HL and DE.
put_tile:
    push hl
    push de
    ld d, a
    ld a, b
    sub HIDDEN
    jr c, _hidden
    call cell_index
    ld l, a
    ld h, WANT / 256
    ld (hl), d
_hidden:
    pop de
    pop hl
    ret

; Lines behind a piece that was dropped.  Everything that it fell through is empty.
want_trail:
    ld a, (ix + P_LAST + 3)
    sub (ix + P_LAST + 4)
    ret z
    ld b, a
    ld iy, TILE_TRAIL * 256
    ld a, (ix + P_FLASH)
    cp 2
    jr nc, _row
    inc iyh
_row:
    push bc
    call last_piece
    pop bc
    ld a, d
    sub b
    ld d, a
    push bc
    call put_blocks
    pop bc
    djnz _row
    ret
