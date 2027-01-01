; --- Cooks --------------------------------------------------------------------

WALK_SPEED:         equ $0180
WALK_DIAGONAL:      equ $0110
TILT_SPEED:         equ $0060       ; Faster downhill, and slower uphill.
AIM_FRAMES:         equ 10          ; A shorter press puts it down.
THROW_CELLS:        equ 4
SHOUT_FRAMES:       equ 30

; From a cell to the next one, for every direction.
cell_steps:
    db -1, 1, -16, 16

; One step of the game.  Carry is set when the time is over.
game_step:
    ld hl, tick
    inc (hl)
    call update_waves
    call update_orders
    ld a, (tick)
    and 3
    call z, update_stations
    call cook_inputs
    xor a
    ld (table_hands), a
    ld ix, cook1
    ld iy, cook2
    call update_cook
    ld ix, cook2
    ld iy, cook1
    call update_cook
    ld a, (table_hands)
    cp 2
    call z, work_table
    call update_movers
    ld a, (tilt)
    or a
    call nz, start_slides
    jp update_clock

; Who gets which buttons?
cook_inputs:
    ld de, (inputs)
    ld bc, (presses)
    ld a, (players)
    dec a
    jr z, _alone
    ld a, e
    ld (cook1 + C_INPUT), a
    ld a, c
    ld (cook1 + C_PRESSED), a
    ld a, d
    ld (cook2 + C_INPUT), a
    ld a, b
    ld (cook2 + C_PRESSED), a
    ; B only shouts.
    ld hl, cook1 + C_SHOUT
    bit BTN_B, c
    call nz, _shout
    ld hl, cook2 + C_SHOUT
    bit BTN_B, b
    ret z
_shout:
    ld (hl), SHOUT_FRAMES
    ld a, SFX_SHOUT
    jp play_sfx
_alone:
    ; B or select changes the cook.
    ld a, c
    and 1 << BTN_B | 1 << BTN_SELECT
    jr z, _same
    xor a
    ld (cook1 + C_AIM), a
    ld (cook2 + C_AIM), a
    ld hl, active
    ld a, (hl)
    xor 1
    ld (hl), a
    ld a, SFX_CHANGE
    call play_sfx
_same:
    ld ix, cook1
    ld iy, cook2
    ld a, (active)
    or a
    jr z, _first
    ld ix, cook2
    ld iy, cook1
_first:
    ld (ix + C_INPUT), e
    ld (ix + C_PRESSED), c
    ld (iy + C_INPUT), 0
    ld (iy + C_PRESSED), 0
    ret

; The cook IX.  IY is the other one.
update_cook:
    ld a, (ix + C_SHOUT)
    or a
    jr z, _quiet
    dec (ix + C_SHOUT)
_quiet:
    xor a
    ld (ix + C_MOVES), a
    ld (ix + C_WORKS), a
    call turn_cook
    ld a, (ix + C_AIM)
    or a
    call z, walk_cook
    call find_front
    ld a, (ix + C_AIM)
    or a
    jp nz, aim_cook
    bit BTN_A, (ix + C_PRESSED)
    call nz, use_hands
    ; Whoever stands at some work with free hands does it.
    ld a, (ix + C_MOVES)
    or (ix + C_HELD)
    ret nz

work_cook:
    ld l, (ix + C_FRONT)
    ld h, KIND / 256
    ld a, (hl)
    cp K_BOARD
    jr z, _board
    cp K_TABLE
    jr z, _table
    cp K_BELLOWS
    jr z, _bellows
    cp K_SINK
    ret nz
    ; Wash the plates.
    ld h, AUX / 256
    ld a, (hl)
    or a
    ret z
    ld (ix + C_WORKS), 1
    ld b, SINK_TIME
    call advance_work
    ret c
    ld h, AUX / 256
    dec (hl)
    ld a, (rack)
    ld l, a
    inc (hl)
    call queue_cell
    ld a, SFX_PLATE
    jp play_sfx
_bellows:
    ; The sound comes once per stroke.
    ld (ix + C_WORKS), 1
    ld a, 1
    ld (bellows_work), a
    ld a, (tick)
    and 31
    ret nz
    call queue_cell
    ld a, SFX_BELLOWS
    jp play_sfx
_table:
    ld h, ITEM / 256
    ld a, (hl)
    cp I_TUNA
    ret nz
    ld (ix + C_WORKS), 1
    ld a, l
    ld (table_cell), a
    ld hl, table_hands
    inc (hl)
    ret
_board:
    ld h, ITEM / 256
    ld a, (hl)
    ld de, cut_table
    add a, e
    ld e, a
    adc a, d
    sub e
    ld d, a
    ld a, (de)
    or a
    ret z
    ld c, a                         ; What it becomes.
    ld (ix + C_WORKS), 1
    ld b, BOARD_TIME
    ld h, PROG / 256
    ld a, (hl)
    and 15
    ld a, SFX_CHOP
    call z, play_sfx
    call advance_work
    ret c
    ld h, ITEM / 256
    ld (hl), c
    ret

; Both of them are at the tuna.
work_table:
    ld a, (table_cell)
    ld l, a
    ld a, (tick)
    and 15
    ld a, SFX_SAW
    call z, play_sfx
    ld b, TABLE_TIME
    call advance_work
    ret c
    ld h, ITEM / 256
    ld (hl), I_STEAK
    ld h, AUX / 256
    ld (hl), 1                      ; One more.
    ret

; One more frame of B for the cell L.  Carry is clear when the work is done.
advance_work:
    ld h, PROG / 256
    inc (hl)
    ld a, (hl)
    cp b
    jr nc, _done
    and 7
    call z, queue_cell
    scf
    ret
_done:
    ld (hl), 0
    call queue_cell
    ld a, SFX_DONE
    call play_sfx
    or a
    ret

; --- Hands --------------------------------------------------------------------

; A: take, put down, or hand over what is in front.
use_hands:
    ld l, (ix + C_FRONT)
    ld a, (ix + C_HELD)
    or a
    jr nz, _full
    call near_other
    jr nc, _take
    ld a, (iy + C_HELD)
    or a
    jr z, _take
    ; Take it from the other one.
    ld (ix + C_HELD), a
    ld (iy + C_HELD), 0
    ld (iy + C_AIM), 0
    jr _hand
_take:
    call take
    or a
    jr nz, got_item
    ; Something on the floor below him?
    call own_cell
    ld h, KIND / 256
    ld a, (hl)
    or a
    ret nz
    call take
    or a
    ret z
    jr got_item
_full:
    call near_other
    jr nc, put_down
    ld a, (iy + C_HELD)
    or a
    jr nz, put_down
    ld a, (ix + C_HELD)
    ld (iy + C_HELD), a
    ld (ix + C_HELD), 0
_hand:
    ld a, SFX_HAND
    jp play_sfx

; Now he has the item A.
got_item:
    ld (ix + C_HELD), a
    ld a, SFX_TAKE
    jp play_sfx

put_down:
    ; On the floor, it depends on how long the button is pressed.
    ld l, (ix + C_FRONT)
    ld h, KIND / 256
    ld a, (hl)
    or a
    jr z, _floor
    cp K_GAP
    jr z, _aim
_station:
    xor a
    ld (dry), a
    ld a, (ix + C_HELD)
    call put
    jr nc, _refused
_empty:
    ld (ix + C_HELD), 0
    ld a, SFX_PUT
    jp play_sfx
_refused:
    ; A plate can take what is there.
    ld a, (ix + C_HELD)
    cp I_PLATE
    jr c, refuse
    ld b, a
    call take_with_plate
    or a
    jr nz, got_item
    ; What is on a plate can be thrown away.
    ld h, KIND / 256
    ld a, (hl)
    cp K_BIN
    jr nz, refuse
    ld a, I_PLATE
    cp (ix + C_HELD)
    jr z, refuse
    ld (ix + C_HELD), a
    ld a, SFX_SPLASH
    jp play_sfx
_floor:
    ; Put things on a plate that stands there.
    ld h, ITEM / 256
    ld a, (hl)
    or a
    jr nz, _station
    ld a, (ix + C_AIM)
    or a
    jr nz, _let_go
_aim:
    ld (ix + C_AIM), 1
    ret
_let_go:
    ld (ix + C_AIM), 0
    jr _station

refuse:
    ld a, SFX_NO
    jp play_sfx

; While A is pressed, he only turns, and sees where it would land.
aim_cook:
    ld a, (ix + C_AIM)
    cp 100
    jr nc, _counted
    inc (ix + C_AIM)
_counted:
    ld a, (ix + C_HELD)
    or a
    jr z, _stop
    call own_cell
    ld e, (ix + C_DIR)
    ld a, (ix + C_HELD)
    call find_target
    ld (ix + C_TARGET), NONE
    jr nc, _nowhere
    ld (ix + C_TARGET), l
_nowhere:
    bit BTN_A, (ix + C_INPUT)
    ret nz
    ; Released
    ld a, (ix + C_AIM)
    cp AIM_FRAMES
    jr nc, _throw
    ld l, (ix + C_FRONT)
    ld h, KIND / 256
    ld a, (hl)
    cp K_GAP
    jr z, _throw
    call put_down
    ld (ix + C_AIM), 0
    ret
_throw:
    ld (ix + C_AIM), 0
    ld a, (ix + C_TARGET)
    cp NONE
    jp z, refuse
    call own_cell
    ld e, (ix + C_DIR)
    ld c, (ix + C_TARGET)
    ld a, (ix + C_HELD)
    ld b, (ix + C_NUMBER)
    call throw
    ret nc
    ld (ix + C_HELD), 0
    ld a, SFX_THROW
    jp play_sfx
_stop:
    ld (ix + C_AIM), 0
    ret

; L = the cell where the cook IX stands.
own_cell:
    ld c, (ix + C_X + 1)
    ld b, (ix + C_Y + 1)

; L = the cell of the pixel at row B, column C.
cell_at:
    ld a, c
    sub KITCHEN_X
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld l, a
    ld a, b
    sub KITCHEN_Y
    and $F0
    or l
    ld l, a
    ret

; BC = row and column of the point 12 pixels in front of the cook IX.
front_point:
    ld b, (ix + C_Y + 1)
    ld c, (ix + C_X + 1)
    ld a, (ix + C_DIR)
    or a
    jr z, _left
    dec a
    jr z, _right
    dec a
    ld a, b
    jr z, _up
    add a, 12
    ld b, a
    ret
_up:
    sub 12
    ld b, a
    ret
_left:
    ld a, c
    sub 12
    ld c, a
    ret
_right:
    ld a, c
    add a, 12
    ld c, a
    ret

find_front:
    call front_point
    call cell_at
    ld (ix + C_FRONT), l
    ret

; Carry is set if the other cook IY is in front of him.  Keeps L.
near_other:
    call front_point
    ld a, (iy + C_X + 1)
    sub c
    add a, 9
    cp 19
    ret nc
    ld a, (iy + C_Y + 1)
    sub b
    add a, 9
    cp 19
    ret

; --- Walking ------------------------------------------------------------------

turn_cook:
    ld a, (ix + C_PRESSED)
    and $0F
    jr nz, _first
    ld a, (ix + C_INPUT)
    and $0F
    ret z
    ; Stay in this direction as long as it is pressed.
    ld b, a
    ld a, (ix + C_DIR)
    add a, bits
    ld l, a
    ld h, 0
    ld a, (hl)
    and b
    ret nz
    ld a, b
_first:
    ld b, -1
_bit:
    inc b
    rra
    jr nc, _bit
    ld (ix + C_DIR), b
    ret

walk_cook:
    ld a, (ix + C_INPUT)
    ld e, a
    ; Opposite buttons cancel each other.
    and 1 << BTN_LEFT | 1 << BTN_RIGHT
    jp pe, _no_x                    ; None or both
    ld d, a
    jr _y
_no_x:
    ld d, 0
_y:
    ld a, e
    and 1 << BTN_UP | 1 << BTN_DOWN
    jp po, _both
    xor a
_both:
    ld e, a
    or d
    ret z
    ld (ix + C_MOVES), 1
    inc (ix + C_STEP)
    ld hl, WALK_SPEED
    ld a, d
    or a
    jr z, _straight
    ld a, e
    or a
    jr z, _straight
    ld hl, WALK_DIAGONAL
_straight:
    push de
    push hl
    ld a, d
    or a
    jr z, _x_done
    ld a, e
    ld (slip), a                    ; 0 = may go around corners.
    bit BTN_LEFT, d
    ld a, DIR_LEFT
    jr nz, _x
    inc a
_x:
    call tilted_speed
    call move_x
_x_done:
    pop hl
    pop de
    ld a, e
    or a
    ret z
    ld a, d
    ld (slip), a
    bit BTN_UP, e
    ld a, DIR_UP
    jr nz, _up
    inc a
_up:
    call tilted_speed
    jp move_y

; DE = speed HL in the direction A, with the tilt of the ship.
tilted_speed:
    ld b, a
    inc a
    ld c, a
    ld a, (tilt)
    or a
    jr z, _level
    ld de, TILT_SPEED
    cp c
    jr z, _downhill
    ; The opposite directions are 0 and 1, and 2 and 3.
    dec a
    xor 1
    cp b
    jr nz, _level
    or a
    sbc hl, de
    jr _level
_downhill:
    add hl, de
_level:
    ex de, hl
    bit 0, b
    ret nz
    ; To the left or up
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
    ret

; Z is set if there is floor at row B, column C.
is_floor:
    call cell_at
    ld h, KIND / 256
    ld a, (hl)
    or a
    ret

; Move the cook IX by DE.
move_x:
    ld l, (ix + C_X)
    ld h, (ix + C_X + 1)
    add hl, de
    push hl
    ld a, h
    add a, 5
    bit 7, d
    jr z, _right
    sub 11
_right:
    ld c, a
    ld a, (ix + C_Y + 1)
    sub 7
    ld b, a
    call is_floor
    ld e, a
    ld a, b
    add a, 12
    ld b, a
    call is_floor
    pop hl
    jr nz, _bottom
    ld a, e
    or a
    jr nz, _top
    ld (ix + C_X), l
    ld (ix + C_X + 1), h
    ret
_bottom:
    ; Only the lower corner is in the way: go around it.
    ld a, (slip)
    or e
    ret nz
    dec (ix + C_Y + 1)
    ret
_top:
    ld a, (slip)
    or a
    ret nz
    inc (ix + C_Y + 1)
    ret

move_y:
    ld l, (ix + C_Y)
    ld h, (ix + C_Y + 1)
    add hl, de
    push hl
    ld a, h
    add a, 5
    bit 7, d
    jr z, _down
    sub 12
_down:
    ld b, a
    ld a, (ix + C_X + 1)
    sub 6
    ld c, a
    call is_floor
    ld e, a
    ld a, c
    add a, 11
    ld c, a
    call is_floor
    pop hl
    jr nz, _right
    ld a, e
    or a
    jr nz, _left
    ld (ix + C_Y), l
    ld (ix + C_Y + 1), h
    ret
_right:
    ld a, (slip)
    or e
    ret nz
    dec (ix + C_X + 1)
    ret
_left:
    ld a, (slip)
    or a
    ret nz
    inc (ix + C_X + 1)
    ret
