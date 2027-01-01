; --- The game ----------------------------------------------------------------

RIVALS:             equ 7
C_POS:              equ 0           ; 1/256, 1 and 256 blocks
C_SPEED:            equ 3           ; 1/256 block per frame
C_X:                equ 4           ; Distance from the middle of the road, unit: 2 pixels in front
C_LANE:             equ 5           ; The same, where it wants to go
C_KIND:             equ 6           ; $FF = none
C_TIME:             equ 7           ; Until the next change

PLAYER_AT:          equ 536         ; Distance from the start of the picture to the player, 1/256 block
TOP_SPEED:          equ 72          ; 1/256 block per frame
EDGE:               equ 48          ; From here on, a car is not on the road any more.

MODE_TITLE:         equ 0
MODE_START:         equ 1
MODE_RACE:          equ 2
MODE_END:           equ 3           ; After the finish, or when the time is up

; --- Main loop ---------------------------------------------------------------

main:
    ; The record survives a reset.  After power-up, there is something else in its place.
    ld hl, (BEST)
    ld de, (BEST + 2)
    add hl, de                      ; The second word is $A5 less the record.
    ld de, $A5
    or a
    sbc hl, de
    jr z, _kept
    ld hl, 0
    call set_best
_kept:
    ld hl, $5A17
    ld (seed), hl
    ld a, $FF                       ; Not one of the pictures
    ld (player_shown), a
    ld a, 3
    ld (sky_x), a
    ld hl, VRAM
    ld de, VRAM + 1
    ld bc, $1FFF
    ld (hl), 0
    ldir
    ld a, 255
    ld (top_row), a
    ld (old_top), a
    call clear_sprites
    call title
    jp start_game

BEST:               equ RECORDS

set_best:
    ld (BEST), hl
    ex de, hl
    ld hl, $A5
    or a
    sbc hl, de
    ld (BEST + 2), hl
    ret

; One step of the game and of the picture.
step:
    ; Everything moves as far as it should in the time since the last step.
    ld a, (frame_count)
    ld hl, last_frame
    ld b, (hl)
    ld (hl), a
    sub b
    cp 5
    jr c, _normal
    ld a, 4
_normal:
    ld (elapsed), a
    call read_input
    call move_player
    call update_hud
    ld hl, turn
    ld a, (hl)
    xor 1
    ld (hl), a
    jr z, _second
    ; The stripes do not move now if this needed too much time before.
    ld hl, heavy
    ld a, (hl)
    or a
    call z, calc_stripes
    jr z, _wait
    dec (hl)
_wait:
    ld a, (frame_ready)
    or a
    jr nz, _wait
    call show_player
    call draw_sprites
    call begin_list
    call draw_road
    call erase_sprites
    call hud
    call end_list
    ret
_second:
    ld a, (elapsed)
    dec a
    jr z, _fast
    ld a, 12
    ld (heavy), a
_fast:
    call calc_stripes
    call begin_list
    call draw_road
    call move_sky
    call hud
    call end_list
    ; Prepare the next frame.
    call move_cars
next_frame:
    call calc_road
    jp find_objects

calc_stripes:
    call calc_styles
    ld h, P_NEW_STYLE
    call fill_rows
    call calc_dashes
    ld h, P_NEW_DASH
    call fill_rows
    xor a
    ret

; Start the stage "stage", and show its name.
start_stage:
    ld a, (stage)
    ld l, a
    add a, "1"
    ld (stage_digit), a
    ld h, 0
    add hl, hl
    ld de, stage_table
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld de, stage_letters
    ld bc, 10
    ldir
    ld de, seconds
    ld c, stage_copy_end - seconds
    ldir
    ld (track_next), hl
    ld hl, (stage_ground)
    call load_ground
    ld a, SKY_ROWS                  ; Show the new hills.
    ld (sky_line), a
    ld hl, (finish)
    srl h
    rr l
    ld (checkpoint), hl
    ld a, (seconds)
    srl a
    ld (extra_time), a
    ld hl, stage_variables
    ld de, stage_variables + 1
    ld bc, stage_variables_end - stage_variables - 1
    ld (hl), b
    ldir
    ld hl, 50 * 256 + 1
    ld (segment_left), hl           ; And second_frames
    ld b, AHEAD
_fill:
    push bc
    call next_block
    pop bc
    djnz _fill
    ; Cars: the rivals start one after the other, and the trucks are far away from each other.
    ld hl, cars
    ld de, cars + 1
    ld bc, CARS * C_SIZE - 1
    ld (hl), $FF
    ldir
    ld ix, cars
    ld a, (trucks)
    add a, RIVALS
    ld b, a
    ld c, 6                         ; Block
_car:
    ld a, (truck_kind)
    ld d, a
    ld e, 32
    ld h, 40
    ld a, b
    ld l, a
    ld a, (trucks)
    cp l
    jr nc, _kind
    ld d, KIND_CAR
    ld h, 5
    ld a, (rival_speed)
    ld e, a
_kind:
    ld (ix + C_KIND), d
    ld (ix + C_SPEED), e
    ld (ix + C_POS + 1), c
    ld (ix + C_POS + 2), 0
    ld a, c
    add a, h
    ld c, a
    bit 0, b
    ld a, 24
    jr z, _right
    neg
_right:
    ld (ix + C_X), a
    ld (ix + C_LANE), a
    ld (ix + C_TIME), c
    ld de, C_SIZE
    add ix, de
    djnz _car
    call next_frame
    call show_moon
    ld de, text_stage
    jp show_text

show_moon:
    ld hl, (stage_moon)
    ld de, place_moon
    jp show_text_at

; Block E is the line at the start, the checkpoint, or the finish: zero flag.
is_marker:
    ld de, (block_ahead)
    ld hl, 5
    call _compare
    ld hl, (checkpoint)
    call nz, _compare
    ld hl, (finish)
    ret z
_compare:
    or a
    sbc hl, de
    ret

; A = kind of the object next to block E, with bit 7 set on the left side.  0 = none.
choose_object:
    ld a, e
    and 3
    ld a, 0
    ret nz
    ld a, (curve_target)
    add a, 3
    cp 7
    jr c, _normal
    add a, a
    ld a, KIND_LEFT                 ; Outside of a sharp curve
    ret c
    ld a, KIND_RIGHT + 128
    ret
_normal:
    ld a, e
    and $18
    ld a, (scenery)
    jr nz, _side
    ld a, (scenery + 1)
_side:
    bit 2, e
    ret z
    or 128
    ret

; --- The player --------------------------------------------------------------

; HL = A * E.  Changes AF, B, DE.
multiply:
    ld d, 0
    ld l, d
    ld h, d
    ld b, 8
_bit:
    add hl, hl
    add a, a
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ret

; HL moves towards DE by BC.
move_towards:
    push hl
    or a
    sbc hl, de
    pop hl
    ret z
    jp p, _down
    add hl, bc
    push hl
    or a
    sbc hl, de
    pop hl
    ret m
    ex de, hl
    ret
_down:
    or a
    sbc hl, bc
    push hl
    or a
    sbc hl, de
    pop hl
    ret p
    ex de, hl
    ret

; Move the player for the frames that have passed.
move_player:
    ld a, (elapsed)
    or a
    ret z
    ld b, a
_frame:
    push bc
    call move_player_once
    pop bc
    djnz _frame
    ret

move_player_once:
    ld a, (mode)
    cp MODE_START
    ret z
    ; What does the player want?  Without one, the car drives itself.
    ld a, (input_state)
    ld c, a
    ld a, (mode)
    cp MODE_RACE
    call nz, autopilot
    ld a, c
    ld (buttons), a
    ld a, (crash_time)
    or a
    jp nz, _crashed

    ; Speed
    ld hl, (speed)
    bit BTN_B, c
    jr nz, _brake
    bit BTN_A, c
    ld de, -28
    jr z, _change
    ld a, 90                        ; The faster it is, the less it accelerates.
    sub h
    ld e, a
    inc d
    jr _change
_brake:
    ld de, -210
_change:
    add hl, de
    bit 7, h
    jr z, _positive
    ld hl, 0
_positive:
    ; The fastest speed: higher behind another car, and low next to the road.
    ld a, (draft)
    add a, TOP_SPEED - 1
    cp h
    jr nc, _not_too_fast
    ld de, -60
    add hl, de
_not_too_fast:
    call off_road
    jr c, _on_road
    ld a, h
    cp 26
    jr c, _on_road
    ld de, -260
    add hl, de
_on_road:
    ld (speed), hl

    ; Steering: it becomes stronger while the button is held.
    ld a, h
    cp 31
    jr c, _slow
    ld a, 31
_slow:
    add a, a
    add a, a
    add a, a
    ld l, a
    ld h, 0                         ; Largest change of the position, up to 248
    bit BTN_RIGHT, c
    jr nz, _target
    bit BTN_LEFT, c
    jr z, _straight
    ex de, hl
    ld hl, 0
    or a
    sbc hl, de
    jr _target
_straight:
    ld hl, 0
_target:
    ex de, hl
    ld hl, (steering)
    ld bc, (grip)
    call move_towards
    ld (steering), hl
    ld de, (player_x)
    add hl, de
    push hl
    ; In a curve, the car is pushed to the outside by 0.625 * curve * speed.
    ld a, (pos + 2)
    add a, 2
    and RING
    ld l, a
    ld h, TRACK_CURVE / 256
    ld a, (hl)
    or a
    push af
    jp p, _absolute
    neg
_absolute:
    ld e, a
    add a, a
    add a, a
    add a, e
    ld e, a
    ld a, (speed + 1)
    call multiply
    ld b, 3
_eighth:
    srl h
    rr l
    djnz _eighth
    ex de, hl
    pop af
    pop hl
    jp p, _push_left
    add hl, de
    add hl, de
_push_left:
    or a
    sbc hl, de
    ; The road is not calculated further away than this.
    ld a, h
    add a, 66
    cp 132
    jr nc, _forward
    ld (player_x), hl

_forward:
    ld hl, (speed)
    ld de, (pos)
    add hl, de
    ld (pos), hl
    ret nc
    ld a, (pos + 2)
    and RING
    ld l, a
    ld h, TRACK_CURVE / 256
    ld e, (hl)
    set 6, l                        ; TRACK_HILL
    ld a, (hl)
    or a
    jr z, _flat
    ld hl, hills_ahead
    dec (hl)
_flat:
    ld hl, (pos + 2)
    inc hl
    ld (pos + 2), hl
    ; The sky turns with the curve.
    ld a, e
    ld (sky_curve), a
    jp next_block

_crashed:
    dec a
    ld (crash_time), a
    ; Slower, and back to the road.
    ld hl, (speed)
    ld d, h
    ld e, l
    ld b, 5
_part:
    srl d
    rr e
    djnz _part
    or a
    sbc hl, de
    ld (speed), hl
    ld hl, (player_x)
    ld de, 0
    ld bc, 128
    call move_towards
    ld (player_x), hl
    jr _forward

; Carry if the player is on the road.  Keeps HL and C.
off_road:
    ld a, (player_x + 1)
    add a, EDGE
    cp 2 * EDGE
    ret

; Buttons in C for a car that drives itself: to the middle of the road.
autopilot:
    ld c, 0                         ; It is rolling after the race.
    cp MODE_TITLE
    jr nz, _steer
    ld a, (speed + 1)
    cp 52
    jr nc, _steer
    ld c, 1 * 16                    ; A
_steer:
    ld a, (player_x + 1)
    add a, 6
    cp 12
    ret c
    bit 7, a
    jr z, _left
    set BTN_RIGHT, c
    ret
_left:
    set BTN_LEFT, c
    ret

; Choose the picture of the car.
show_player:
    ld a, (crash_time)
    or a
    jr z, _normal
    ; It turns around.
    rrca
    rrca
    and 3
    jr z, _shape
    add a, 2                        ; From the side, or from the front
    jr _shape
_normal:
    ld a, (steering + 1)
    ld b, 0
    or a
    jr z, _roof
    inc a
    jr z, _roof
    ld b, 2                         ; To the right
    jp p, _roof
    dec b
_roof:
    ; The brake lights
    ld a, (buttons)
    and 1 * 32                      ; B
    jr z, _no_brake
    ld a, (speed + 1)
    or a
    jr z, _no_brake
    ld a, b
    add a, 6
    ld b, a
_no_brake:
    call off_road
    ld a, b
    jr c, _shape
    ; It shakes next to the road.
    ld hl, pos
    bit 7, (hl)
    jr z, _shape
    ld a, (speed + 1)
    or a
    ld a, b
    jr z, _shape
    set 7, a
    push af
    ld a, SFX_SKID
    call play_sfx
    pop af
_shape:
    ld hl, player_shown
    cp (hl)
    ret z
    jp draw_player

; --- The other cars ----------------------------------------------------------

; Distance from the start of the picture to the car IX, in 1/256 blocks: A, HL.
car_distance:
    ld hl, (pos + 1)
    ex de, hl
    ld l, (ix + C_POS)
    ld h, (ix + C_POS + 1)
    or a
    sbc hl, de
    ld a, (pos + 3)
    ld e, a
    ld a, (ix + C_POS + 2)
    sbc a, e
    ret

move_cars:
    ; Frames since the last time
    ld a, (frame_count)
    ld hl, cars_frame
    ld b, (hl)
    ld (hl), a
    sub b
    cp 9
    jr c, _normal
    ld a, 8
_normal:
    ld (cars_elapsed), a
    ld a, (mode)
    cp MODE_START
    ret z
    xor a
    ld (draft), a
    ld (ahead), a
    ld ix, cars
    ld b, CARS
_car:
    push bc
    ld a, (ix + C_KIND)
    inc a
    call nz, move_car
    ld bc, C_SIZE
    add ix, bc
    pop bc
    djnz _car
    ld a, (mode)
    cp MODE_RACE
    jp z, hit_scenery
    ret

move_car:
    ld a, (cars_elapsed)
    ld e, (ix + C_SPEED)
    call multiply
    ld e, (ix + C_POS)
    ld d, (ix + C_POS + 1)
    add hl, de
    ld (ix + C_POS), l
    ld (ix + C_POS + 1), h
    jr nc, _no_carry
    inc (ix + C_POS + 2)
_no_carry:
    ; To the lane
    ld a, (ix + C_LANE)
    sub (ix + C_X)
    jr z, _in_lane
    ld a, 1
    jp p, _to_right
    ld a, -1
_to_right:
    add a, (ix + C_X)
    ld (ix + C_X), a
_in_lane:
    call car_distance
    ld c, a
    ld a, (ix + C_KIND)
    or a                            ; KIND_CAR
    jr nz, _truck

    ; A rival: count those in front.
    push hl
    ld de, PLAYER_AT
    or a
    sbc hl, de
    ld a, c
    sbc a, 0
    pop hl
    jp m, _behind
    push hl
    ld hl, ahead
    inc (hl)
    pop hl
_behind:
    dec (ix + C_TIME)
    jr nz, _near
    ; A new lane and a new speed.  Those that are far ahead wait a little, others hurry.
    call random
    and 31
    add a, 40
    ld (ix + C_TIME), a
    call random
    and 3
    ld b, a
    ld a, (rival_speed)
    add a, b
    bit 7, c
    jr z, _not_behind
    add a, 6
    jr _speed
_not_behind:
    ld b, a
    ld a, c
    or a
    jr nz, _far
    ld a, h
    cp 30
_far:
    ld a, b
    jr c, _speed
    sub 7
_speed:
    ld (ix + C_SPEED), a
_lane:
    call random
    and 3
    jr z, _lane
    sub 2
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a
    add a, a                        ; -24, 0 or 24
    ld (ix + C_LANE), a
    jr _near

_truck:
    ; Trucks that are left behind come again further ahead.
    bit 7, c
    jr z, _near
    ld hl, (pos + 2)
    call random
    and 15
    add a, 72
    call add_hl_a
    ld (ix + C_POS + 1), l
    ld (ix + C_POS + 2), h
    ld a, (finish + 1)              ; But not after the finish.
    cp h
    jr nz, _turn
    ld a, (finish)
    cp l
_turn:
    jr nc, _come
    ld (ix + C_KIND), $FF
    ret
_come:
    call random
    rra
    ld a, 24
    jr c, _truck_lane
    ld a, -24
_truck_lane:
    ld (ix + C_X), a
    ld (ix + C_LANE), a
    ret

    ; Is it close to the player?
_near:
    ld a, c
    or a
    ret nz
    ld a, (mode)
    cp MODE_RACE
    ret nz
    ld a, h
    cp 7
    ret nc
    ; Side by side?
    ld a, (player_x + 1)
    sub (ix + C_X)
    ld d, a                         ; > 0: the player is on the right.
    jp p, _absolute
    neg
_absolute:
    cp 21
    ret nc
    ld e, a
    ; The car is in the player's lane.  Right behind it, there is less wind.
    push de
    ld de, PLAYER_AT - 110
    or a
    sbc hl, de
    pop de
    ret c
    ld a, h
    or a
    jr nz, _wind
    ld a, l
    cp 220
    jr nc, _wind
    ; They touch.
    ld a, e
    cp 15
    jr nc, _side
    ld a, l
    cp 110
    jr c, _hit_behind
    ; The player drives into it, and has 3/4 of its speed afterwards.
    ld a, (speed + 1)
    cp (ix + C_SPEED)
    ret c
    ld a, (ix + C_SPEED)
    ld b, a
    srl b
    srl b
    sub b
    ld (speed + 1), a
    jr _bump
_hit_behind:
    ; It drives into the player.
    ld a, (speed + 1)
    sub 6
    jr nc, _slower
    xor a
_slower:
    ld (ix + C_SPEED), a
    jr _bump
_side:
    ; The player is pushed to the side.
    ld hl, (player_x)
    ld bc, 768
    bit 7, d
    jr z, _right
    ld bc, -768
_right:
    add hl, bc
    ld (player_x), hl
_bump:
    ld a, SFX_BUMP
    jp play_sfx
_wind:
    ld a, 5
    ld (draft), a
    ret

; Is there something next to the road, and does the player drive into it?
hit_scenery:
    ld hl, hit_block
    ld a, (pos + 2)
    add a, 2
    cp (hl)
    ret z
    ld e, a
    ld a, (pos + 1)
    cp 40
    ret c                           ; Not yet
    ld (hl), e
    ld a, e
    and RING
    add a, TRACK_OBJECT & 255
    ld l, a
    ld h, TRACK_OBJECT / 256
    ld a, (hl)
    or a
    ret z
    ld c, a
    call object_x
    ld hl, player_x + 1
    sub (hl)
    jp p, _absolute
    neg
_absolute:
    cp 17
    ret nc
    ld a, c
    and 127
    cp KIND_LEFT
    jr nc, _large
    ; A post only costs some time.
    ld hl, (speed)
    srl h
    rr l
    ld (speed), hl
    ld a, SFX_BUMP
    jp play_sfx
_large:
    ld a, (speed + 1)
    cp 12
    ret c
    ld a, 50
    ld (crash_time), a
    ld hl, 0
    ld (steering), hl
    ld hl, text_crash
    call show_message
    ld a, SFX_CRASH
    jp play_sfx

; A = position of an object of the kind C.  Bit 7 = left side.
object_x:
    ld a, 68
    bit 7, c
    ret z
    neg
    ret

; --- What can be seen? -------------------------------------------------------

find_objects:
    xor a
    ld (object_count), a
    ld ix, cars
_car:
    ld a, (ix + C_KIND)
    ld c, a
    inc a
    jr z, _next
    call car_distance
    or a
    jr nz, _next
    ld a, ixl
    sub cars & 255
    rrca
    rrca
    rrca
    ld b, a                         ; Number
    ld a, (ix + C_X)
    call place_object
_next:
    ld bc, C_SIZE
    add ix, bc
    ld a, ixl
    cp 255 & (cars + CARS * C_SIZE)
    jr nz, _car
    ; Every fourth block can have something.
    ld a, (pos + 2)
    add a, 4
    and $FC
    ld b, 5
_block:
    push bc
    push af
    and RING
    add a, TRACK_OBJECT & 255
    ld l, a
    ld h, TRACK_OBJECT / 256
    ld a, (hl)
    or a
    jr z, _nothing
    ld c, a
    call object_x
    ld b, a
    pop af
    push af
    ld hl, pos + 2
    sub (hl)
    ld h, a
    ld l, 0
    ld a, (pos + 1)
    ld e, a
    ld d, 0
    or a
    sbc hl, de
    ld a, b
    ex af, af'
    pop af
    push af
    rrca
    rrca
    and 7
    add a, CARS
    ld b, a
    ld a, c
    and 127
    ld c, a
    ex af, af'
    call place_object
_nothing:
    pop af
    pop bc
    add a, 4
    djnz _block
    ret

; An object at the distance HL / 256 blocks.  A = position, C = kind, B = number.  Keeps IX.
place_object:
    ld (object_side), a
    ld (new_object + 1), bc
    ; Half of the width of the road there: HORIZON * 64 * 8 / distance
    ld a, h
    cp 80
    ret nc
    dec a
    jp m, _too_close
    jr nz, _far
    ld a, l
    cp 47 * 8 - 256
_too_close:
    ret c
_far:
    ld de, HORIZON * 64 * 8
    ex de, hl
_scale:
    ld a, d
    or a
    jr z, _divide
    srl h
    rr l
    srl d
    rr e
    jr _scale
_divide:
    ld c, e
    call divide
    ld c, l
    ld a, HORIZON
    sub c
    jr nc, _line
    ; Closer than the first line, but a part of it may still be on the screen.
    neg
    dec a
    ld b, a                         ; Its last row is below the screen.
    ld l, 255
    jr _row
_line:
    cp LINES
    ret nc
    ld l, a
    ld h, P_ROW
    ld l, (hl)
    ld b, l
_row:
    ld a, b
    ld (new_object + 4), a
    ld a, c
    ld (new_object), a
    ld a, (pairs)
    or a
    jr z, _single
    ld a, l
    cp NEAR_ROW
    jr c, _single
    set 0, l
_single:
    ; The middle of the road
    ld e, c
    ld d, 0
    ld h, P_NEW_LEFT
    ld a, (hl)
    ld b, a
    and $1F
    cp $1F
    jr z, _from_right
    ld a, b
    rlca
    rlca
    rlca
    ld l, a
    ld h, 0
    add hl, de
    ld de, 8
    add hl, de
    jr _middle_known
_from_right:
    ld h, P_NEW_RIGHT
    ld a, (hl)
    cp $FF
    ret z
    rlca
    rlca
    rlca
    ld l, a
    ld h, 0
    or a
    sbc hl, de
_middle_known:
    push hl
    ; Distance from there: position * 4.5 * width / 256
    ld a, (object_side)
    or a
    jp p, _absolute
    neg
_absolute:
    ld e, c
    call multiply
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    srl d
    rr e
    add hl, de
    ld e, h
    ld d, 0
    pop hl
    ld a, (object_side)
    or a
    jp m, _left
    add hl, de
    jr _done
_left:
    sbc hl, de
_done:
    ex de, hl
    ld a, (new_object + 2)
    ld h, a
    ld a, (new_object + 1)
    ld c, a
    ld a, (new_object + 4)
    ld l, a
    ld a, (new_object)
    jp add_object

; HL = HL / C, A = the rest.
divide:
    xor a
    ld b, 16
_bit:
    add hl, hl
    rla
    jr c, _more
    cp c
    jr c, _next
_more:
    sub c
    inc l
_next:
    djnz _bit
    ret
