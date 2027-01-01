; --- Climbers ----------------------------------------------------------------

GRAVITY:            equ $30         ; All speeds are in 1/256 pixel per frame.
MAX_FALL:           equ 5           ; Pixels per frame.
LEAP:               equ $0320       ; 26 pixels high.
LEAP_UP:            equ 65536 - LEAP
LEAP_SIDE:          equ $0120
WALK:               equ $0100
WALK_STEP:          equ $28
ICE_STEP:           equ 5
AIR_SPEED:          equ $0120
AIR_STEP:           equ $10
SWING:              equ $12
RISE:               equ $28         ; In rising air,
MAX_RISE:           equ 2           ; pixels per frame.
THROW:              equ $0480       ; By a branch: 54 pixels high.
CLIMB_SPEED:        equ $90
SLIDE:              equ $28         ; On ice.

GRIP_MAX:           equ 255
GRIP_MIN:           equ 16          ; Less than that is not enough to hold on again.
TIRE_TIME:          equ 24          ; One unit of strength
TIRE_RATE:          equ 4           ; ... takes TIRE_TIME / TIRE_RATE frames,
TIRE_PARTNER:       equ 7           ; and less while the other one hangs on the rope,
TIRE_ICE:           equ 4           ; or on ice.

ROPE_MAX:           equ 144         ; 72 pixels.
ROPE_MIN:           equ 24
ROPE_REACH:         equ 40          ; From here, he can jump from the shoulders of the other one.
ROPE_SLACK:         equ 48          ; The rope does not do anything while it is this much longer.
PULL_TIME:          equ 14          ; Frames until someone who does not hold on is pulled down.

; One step of the game, without the picture.  The buttons are in inputs and presses.
game_step:
    ld hl, tick
    inc (hl)
    call choose_buttons
    ld ix, climber1
    ld iy, climber2
    call update_climber
    ld ix, climber2
    ld iy, climber1
    call update_climber
    call solve_rope
    ld ix, climber1
    ld iy, climber2
    call move_climber
    ld ix, climber2
    ld iy, climber1
    call move_climber
    call update_wind
    call update_rocks
    call update_looses
    call update_camera
    jp update_height

; Every climber has his own buttons.  With one player, both of them share the first
; controller: the one that is not active holds on by himself.
choose_buttons:
    ld a, (players)
    dec a
    jr z, _alone
    ld a, (inputs)
    ld hl, climber1 + C_INPUT
    ld de, (presses)
    call _player
    ld a, (inputs + 1)
    ld hl, climber2 + C_INPUT
    ld e, d
_player:
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    rlca
    rlca
    rlca
    and 1                           ; B
    ld (hl), a
    ret
_alone:
    ; B holds on in the air.  Once he is safe, it is the turn of the other one.
    call _active_climber
    ld a, (ix + C_STATE)
    or a
    jr z, _no_change
    ld a, (presses)
    bit BTN_B, a
    jr z, _no_change
    ld hl, active
    ld a, (hl)
    xor 1
    ld (hl), a
    ld hl, presses
    res BTN_B, (hl)
    ld a, SFX_CHANGE
    call play_sfx
    call _active_climber
_no_change:
    ld a, (inputs)
    ld (ix + C_INPUT), a
    ld a, (presses)
    ld (ix + C_PRESSED), a
    xor a
    ld (iy + C_INPUT), a
    ld (iy + C_PRESSED), a
    inc a
    ld (iy + C_HOLDS), a
    ld a, (ix + C_STATE)
    or a
    ld a, 1
    jr nz, _holds
    ld a, (inputs)
    rlca
    rlca
    rlca
    and 1
_holds:
    ld (ix + C_HOLDS), a
    ret
_active_climber:
    ld ix, climber1
    ld iy, climber2
    ld a, (active)
    or a
    ret z
    ld ix, climber2
    ld iy, climber1
    ret

; Decide what climber IX does, and change his speed.  IY = the other one.
update_climber:
    push ix
    pop hl
    ld de, C_LOCK
    add hl, de
    ld b, 4                         ; C_LOCK, C_THROUGH, C_LATE_JUMP, C_STUN
_timer:
    call count_down
    inc hl
    djnz _timer
    ld a, (ix + C_STUN)
    or a
    jr z, _awake
    xor a
    ld (ix + C_INPUT), a
    ld (ix + C_PRESSED), a
_awake:
    ; Look to where he goes.
    ld a, (ix + C_INPUT)
    and 3
    jr z, _same_side
    dec a
    jr z, _look_left
    dec a
    jr nz, _same_side
    ld (ix + C_LEFT), a
    jr _same_side
_look_left:
    ld (ix + C_LEFT), 1
_same_side:
    ld a, (ix + C_STATE)
    dec a
    jp z, update_stand
    dec a
    jp z, update_hang

; In the air, or hanging on the rope.
update_air:
    ld b, (ix + C_Y + 1)
    ld c, (ix + C_X + 1)
    call cell_at
    and F_LIFT
    jr z, _still_air
    ld l, (ix + C_VY)
    ld h, (ix + C_VY + 1)
    ld de, -RISE
    add hl, de
    ld a, h
    add a, MAX_RISE
    jp p, _not_too_fast
    ld hl, -MAX_RISE * 256
    jr _not_too_fast
_still_air:
    ld de, GRAVITY
    ; A short press makes a low jump.
    ld a, (ix + C_VY + 1)
    bit 7, a
    jr nz, _rises
    ld (ix + C_THROWN), 0
    jr _not_short
_rises:
    cp -2
    jr nc, _not_short
    bit 0, (ix + C_THROWN)
    jr nz, _not_short
    bit BTN_A, (ix + C_INPUT)
    jr nz, _not_short
    ld de, GRAVITY * 3
_not_short:
    ld l, (ix + C_VY)
    ld h, (ix + C_VY + 1)
    add hl, de
    bit 7, h
    jr nz, _not_too_fast
    ld a, h
    cp MAX_FALL
    jr c, _not_too_fast
    ld hl, MAX_FALL * 256
_not_too_fast:
    ld (ix + C_VY), l
    ld (ix + C_VY + 1), h

    ld a, (rope_taut)
    or a
    jr z, _free

    ; Swing.
    ld a, (ix + C_INPUT)
    rra
    ld de, -SWING
    jr c, _push
    rra
    ld de, SWING
    jr c, _push
    ld bc, 0                        ; Come to a rest.
    ld de, 2
    call steer
    jr _pushed
_push:
    call add_speed
_pushed:
    call hang_on_rope
    jr _wind

_free:
    ; Left and right change the speed, but do not slow him down if he is faster already.
    ld a, (ix + C_INPUT)
    ld bc, -AIR_SPEED
    rra
    jr c, _left
    ld bc, AIR_SPEED
    rra
    jr c, _right
    ld bc, 0
    ld de, 3
    call steer
    jr _wind
_left:
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    or a
    sbc hl, bc
    bit 7, h
    jr nz, _wind
    jr _steer
_right:
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    or a
    sbc hl, bc
    bit 7, h
    jr z, _wind
_steer:
    ld de, AIR_STEP
    call steer
_wind:
    ld a, (wind)
    ld e, a
    rla
    sbc a, a
    ld d, a
    call add_speed

    ; Just after leaving a ledge, it is not too late to jump.
    ld a, (ix + C_LATE_JUMP)
    or a
    jr z, _too_late
    bit BTN_A, (ix + C_PRESSED)
    jp nz, leap
_too_late:
    ; After a jump from a hold, he cannot reach for the same one before he comes down.
    ld a, (ix + C_JUMPED)
    or a
    jr z, _reach
    bit 7, (ix + C_VY + 1)
    jr z, _left_it
    call touches
    and F_CLIMB
    ret nz
_left_it:
    ld (ix + C_JUMPED), 0
_reach:
    ld a, (ix + C_HOLDS)
    or a
    ret z
    ld a, (ix + C_LOCK)
    or (ix + C_STUN)
    ret nz
    ld a, (ix + C_GRIP)
    cp GRIP_MIN
    ret c
    call touches
    and F_CLIMB
    ret z
    ld (ix + C_STATE), STATE_HANG
    ld a, SFX_GRAB
    jp play_sfx

; What a climber in the air can do while the other one holds the rope.
hang_on_rope:
    ld a, (iy + C_STATE)
    or a
    ret z
    ; His arms recover.
    ld a, (tick)
    and 3
    call z, rest
    ; Climb the rope.
    ld hl, rope_length
    bit BTN_UP, (ix + C_INPUT)
    jr z, _not_up
    ld a, (tick)
    and 1
    inc a
    ld b, a
    ld a, (hl)
    sub b
    cp ROPE_MIN
    jr c, _not_up
    ld (hl), a
    call _climbs
_not_up:
    bit BTN_DOWN, (ix + C_INPUT)
    jr z, _not_down
    ld a, (hl)
    cp ROPE_MAX
    jr nc, _not_down
    inc (hl)
    inc (hl)
    call _climbs
_not_down:
    ; Jump from the shoulders of the other one.
    ld a, (rope_distance)
    cp ROPE_REACH
    ret nc
    bit BTN_A, (ix + C_PRESSED)
    ret z
    pop hl                          ; Leave update_air as well.
    jp leap
_climbs:
    inc (ix + C_STEP)
    ld a, (ix + C_STEP)
    and 15
    ret nz
    push hl
    ld a, SFX_STEP
    call play_sfx
    pop hl
    ret

; Jump.
leap:
    xor a
    ld (ix + C_STATE), a
    ld (ix + C_LATE_JUMP), a
    ld (ix + C_PULL), a
    ld (ix + C_THROWN), a
    ld (ix + C_VY), LEAP_UP & 255
    ld (ix + C_VY + 1), LEAP_UP / 256
    ld a, ROPE_MAX
    ld (rope_length), a
    ld a, (ix + C_INPUT)
    ld de, -LEAP_SIDE
    rra
    jr c, _side
    ld de, LEAP_SIDE
    rra
    jr c, _side
    ld de, 0
_side:
    ld (ix + C_VX), e
    ld (ix + C_VX + 1), d
    ld a, SFX_JUMP
    jp play_sfx

; On a ledge.
update_stand:
    call support
    ld (ix + C_FLAGS), a
    or a
    jr nz, _firm
    ld (ix + C_STATE), STATE_AIR
    ld (ix + C_LATE_JUMP), 6
    jp update_air
_firm:
    call rest
    call rest
    ld (ix + C_VY), 0
    ld (ix + C_VY + 1), 0
    ld bc, 0
    ld de, WALK_STEP
    bit 3, (ix + C_FLAGS)           ; F_ICE
    jr z, _not_icy
    ld e, ICE_STEP
_not_icy:
    bit BTN_A, (ix + C_PRESSED)
    jr nz, _jump
    ; Who holds on does not walk, except for the active climber of a single player.
    ld a, (players)
    dec a
    jr z, _can_walk
    ld a, (ix + C_HOLDS)
    or a
    jr nz, _stay
_can_walk:
    ld a, (ix + C_INPUT)
    rra
    jr nc, _not_left
    ld bc, -WALK
_not_left:
    rra
    jr nc, _not_right
    ld bc, WALK
_not_right:
    ld a, b
    or c
    jr z, _stay
    inc (ix + C_STEP)
    ld a, (ix + C_STEP)
    and 15
    ld a, SFX_STEP
    call z, play_sfx
_stay:
    call steer
    ; Start to climb.
    bit BTN_UP, (ix + C_INPUT)
    ret z
    ld a, (ix + C_HOLDS)
    or a
    ret z
    ld a, (ix + C_GRIP)
    cp GRIP_MIN
    ret c
    call touches
    and F_CLIMB
    ret z
    ld (ix + C_STATE), STATE_HANG
    ret
_jump:
    bit BTN_DOWN, (ix + C_INPUT)
    jp z, leap
    ; Down through the ledge.
    bit 2, (ix + C_FLAGS)           ; F_SOLID
    jp nz, leap
    ld (ix + C_STATE), STATE_AIR
    ld (ix + C_THROUGH), 8
    ld (ix + C_LOCK), 16
    ret

; On the wall.
update_hang:
    ld a, (ix + C_HOLDS)
    or a
    jp z, _let_go
    ld a, 1
    ld (grasping), a
    call touches
    ld (ix + C_FLAGS), a
    ld hl, grasping
    ld (hl), 0
    and F_CLIMB
    jr z, _let_go
    call tire
    jr z, _tired
    bit BTN_A, (ix + C_PRESSED)
    jr nz, _jump
    ; Climb.  The speed is used by move_climber, and is not kept.
    ld bc, 0
    ld de, 0
    ld a, (ix + C_INPUT)
    rra
    jr nc, _not_left
    ld bc, -CLIMB_SPEED
_not_left:
    rra
    jr nc, _not_right
    ld bc, CLIMB_SPEED
_not_right:
    rra
    jr nc, _not_up
    ld de, -CLIMB_SPEED
_not_up:
    rra
    jr nc, _not_down
    ld de, CLIMB_SPEED
_not_down:
    ld a, b
    or c
    or d
    or e
    jr z, _still
    inc (ix + C_STEP)
    ld a, (ix + C_STEP)
    and 15
    ld a, SFX_STEP
    call z, play_sfx
_still:
    bit 3, (ix + C_FLAGS)           ; F_ICE
    jr z, _not_icy
    ld hl, SLIDE
    add hl, de
    ex de, hl
_not_icy:
    ld (ix + C_VX), c
    ld (ix + C_VX + 1), b
    ld (ix + C_VY), e
    ld (ix + C_VY + 1), d
    ret
_jump:
    bit BTN_DOWN, (ix + C_INPUT)
    jr nz, _drop
    ld (ix + C_JUMPED), 1
    jp leap
_drop:
    ld (ix + C_LOCK), 14
    jr _let_go
_tired:
    ld (ix + C_LOCK), 50
    ld a, SFX_SLIP
    call play_sfx
_let_go:
    xor a
    ld (ix + C_STATE), a
    ld (ix + C_VX), a
    ld (ix + C_VX + 1), a
    ld (ix + C_VY), a
    ld (ix + C_VY + 1), a
    ret

; Get one unit of strength back.
rest:
    inc (ix + C_GRIP)
    ret nz
    dec (ix + C_GRIP)
    ret

; Holding on takes strength.  Z if nothing is left.
tire:
    ld b, TIRE_RATE
    ld a, (rope_taut)
    or a
    jr z, _light
    ld a, (iy + C_STATE)
    or a
    jr nz, _light
    ld b, TIRE_RATE + TIRE_PARTNER
_light:
    bit 3, (ix + C_FLAGS)           ; F_ICE
    jr z, _not_icy
    ld a, b
    add a, TIRE_ICE
    ld b, a
_not_icy:
    ld a, (ix + C_TIRE)
    sub b
    jr nc, _enough
    add a, TIRE_TIME
    ld (ix + C_TIRE), a
    dec (ix + C_GRIP)
    ret
_enough:
    ld (ix + C_TIRE), a
    or 1
    ret

; Move the horizontal speed of IX towards BC, by up to DE.
steer:
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    or a
    sbc hl, bc
    bit 7, h
    jr nz, _below
    or a
    sbc hl, de
    jr nc, _set
    ld hl, 0
    jr _set
_below:
    add hl, de
    jr nc, _set
    ld hl, 0
_set:
    add hl, bc
    jr set_speed

; Add DE to the horizontal speed of IX.
add_speed:
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    add hl, de
set_speed:
    ; Not more than MAX_FALL.
    ld a, h
    add a, MAX_FALL
    cp 2 * MAX_FALL
    jr c, _fine
    bit 7, h
    ld hl, MAX_FALL * 256 - 1
    jr z, _fine
    ld hl, -MAX_FALL * 256
_fine:
    ld (ix + C_VX), l
    ld (ix + C_VX + 1), h
    ret

; --- What is around a climber ------------------------------------------------

; HL = cell of MAP at row B, column C, in pixels.  Keeps BC and DE.
map_address:
    ld a, b
    rlca
    rlca
    ld h, a
    and $E0
    ld l, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    ld a, h
    and 3
    or MAP / 256
    ld h, a
    ret

; A = flags of the cell at row B, column C.  Keeps BC and DE.
cell_at:
    call map_address
    ld a, (hl)
    cp CELL_LETTERS
    jr nc, _letter
    add a, cell_flags
    ld l, a
    ld h, 0
    ld a, (hl)
    ret
_letter:
    xor a
    ret

; A = everything that climber IX can reach with his hands.
touches:
    ld d, 4
    jr body_flags
; A = everything that is at the place of his body.
inside:
    ld d, 3
body_flags:
    ld b, (ix + C_Y + 1)
    ld e, 0
    ld a, (ix + C_X + 1)
    sub d
    ld c, a
    call _column
    ld a, c
    add a, d
    add a, d
    ld c, a
_column:
    push bc
    ld a, b
    sub 6
    ld b, a
    call _point
    ld a, b
    add a, 6
    ld b, a
    call _point
    ld a, b
    add a, 5
    ld b, a
    call _point
    pop bc
    ld a, e
    ret
_point:
    call map_address
    ld a, (hl)
    or a
    ret z
    cp CELL_LETTERS
    ret nc
    add a, cell_flags
    ld l, a
    ld h, 0
    ld a, (hl)
    bit 4, a                        ; F_LOOSE
    jr z, _not_loose
    push af
    ld a, (grasping)
    or a
    call nz, loosen
    pop af
_not_loose:
    or e
    ld e, a
    ret

; A = flags of the ledges right below the feet of IX, or 0.
support:
    ld a, (ix + C_Y + 1)
    add a, 6
    ld b, a
    and 7
    jr z, _edge
    xor a
    ret
_edge:
    ld e, a
    ld a, (ix + C_X + 1)
    sub 3
    ld c, a
    call _foot
    ld a, c
    add a, 6
    ld c, a
_foot:
    call cell_at
    bit 0, a                        ; F_SUPPORT
    jr z, _done
    bit 4, a                        ; F_LOOSE
    jr z, _not_loose
    push af
    ld a, (ix + C_STATE)
    or a
    call nz, loosen
    pop af
_not_loose:
    or e
    ld e, a
_done:
    ld a, e
    ret

; --- Movement ----------------------------------------------------------------

; Move IX by his speed.
move_climber:
    ld a, (ix + C_STATE)
    or a
    jp nz, move_safe

    ; Horizontally, one pixel at a time.
    ld l, (ix + C_X)
    ld h, (ix + C_X + 1)
    ld e, (ix + C_VX)
    ld d, (ix + C_VX + 1)
    add hl, de
    ld (ix + C_X), l
    ld a, h
    sub (ix + C_X + 1)
    ld e, 1
    jp p, _right
    ld e, -1
    neg
_right:
    or a
    jr z, _vertical
    ld b, a
_step_x:
    push bc
    push de
    ld a, (ix + C_X + 1)
    add a, e
    ld (ix + C_X + 1), a
    call inside
    pop de
    pop bc
    and F_SOLID
    jr nz, _hit_x
    djnz _step_x
    jr _vertical
_hit_x:
    ld a, (ix + C_X + 1)
    sub e
    ld (ix + C_X + 1), a
    ; Bounce a little.
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    call negate
    sra h
    rr l
    sra h
    rr l
    ld (ix + C_VX), l
    ld (ix + C_VX + 1), h

_vertical:
    ld l, (ix + C_Y)
    ld h, (ix + C_Y + 1)
    ld e, (ix + C_VY)
    ld d, (ix + C_VY + 1)
    add hl, de
    ld (ix + C_Y), l
    ld a, h
    sub (ix + C_Y + 1)
    ret z
    jp m, _up
    ld b, a
_step_down:
    push bc
    call support
    or a
    jr z, _no_ledge
    and F_SOLID
    jr nz, _land
    ld a, (ix + C_THROUGH)
    or a
    jr z, _land
_no_ledge:
    inc (ix + C_Y + 1)
    pop bc
    djnz _step_down
    ret
_land:
    pop bc
    ; A branch throws him up, unless he wants to hold on.
    call support
    rlca                            ; F_SPRING
    jr nc, land
    ld a, (ix + C_HOLDS)
    or a
    jr nz, land
    ld (ix + C_VY), (-THROW) & 255
    ld (ix + C_VY + 1), (-THROW) / 256
    ld (ix + C_THROWN), 1
    ld a, ROPE_MAX
    ld (rope_length), a
    ld a, SFX_JUMP
    jp play_sfx
_up:
    neg
    ld b, a
_step_up:
    push bc
    dec (ix + C_Y + 1)
    call inside
    pop bc
    and F_SOLID
    jr nz, _hit_y
    djnz _step_up
    ret
_hit_y:
    inc (ix + C_Y + 1)
    xor a
    ld (ix + C_VY), a
    ld (ix + C_VY + 1), a
    ret

; IX stands on a ledge now.
land:
    xor a
    ld (ix + C_Y), a
    ld (ix + C_VY), a
    ld (ix + C_VY + 1), a
    ld (ix + C_JUMPED), a
    ld (ix + C_PULL), a
    ld (ix + C_STATE), STATE_STAND
    ld a, SFX_LAND
    jp play_sfx

; Move IX on a ledge or on the wall.  He stops where the rope or his hold ends.
move_safe:
    ld l, (ix + C_X)
    ld h, (ix + C_X + 1)
    push hl
    ld e, (ix + C_VX)
    ld d, (ix + C_VX + 1)
    ld a, d
    or e
    add hl, de
    ld (ix + C_X), l
    ld (ix + C_X + 1), h
    call nz, place_allowed
    pop hl
    jr z, _x_done
    ld (ix + C_X), l
    ld (ix + C_X + 1), h
    ld (ix + C_VX), 0
    ld (ix + C_VX + 1), 0
_x_done:
    ld a, (ix + C_STATE)
    cp STATE_HANG
    ret nz
    ld l, (ix + C_Y)
    ld h, (ix + C_Y + 1)
    push hl
    ld e, (ix + C_VY)
    ld d, (ix + C_VY + 1)
    ld a, d
    or e
    add hl, de
    ld (ix + C_Y), l
    ld (ix + C_Y + 1), h
    pop hl
    ret z
    ; Did he reach a ledge?
    ld a, h
    cp (ix + C_Y + 1)
    jr z, _same_row
    push hl
    push de
    call support
    pop de
    pop hl
    or a
    jr z, _same_row
    ; Not while he looks for a hold below it.
    push hl
    call inside
    pop hl
    and F_SOLID
    jp z, land
_same_row:
    push hl
    call place_allowed
    pop hl
    ret z
    ld (ix + C_Y), l
    ld (ix + C_Y + 1), h
    ret

; Z if climber IX can be where he is now.
place_allowed:
    call inside
    and F_SOLID
    ret nz
    ld a, (ix + C_STATE)
    cp STATE_HANG
    jr nz, _rope
    call touches
    cpl
    and F_CLIMB
    ret nz
_rope:
    ; The rope may be too short, but he can always go back.
    ld a, (rope_distance)
    push af
    call rope_vector
    ld a, (rope_limit)
    add a, 4
    ld b, a
    pop af
    ld c, a
    ld a, (rope_distance)
    cp b
    jr c, _fine
    cp c
    jr z, _fine
    jr c, _fine
    ld a, c
    ld (rope_distance), a
    or 1
    ret
_fine:
    xor a
    ret

; --- Rope --------------------------------------------------------------------

; Distance from climber 1 to climber 2.  Keeps IX and IY.
rope_vector:
    ld hl, (climber2 + C_X)
    ld de, (climber1 + C_X)
    call _axis
    ld (rope_dx), a
    ld a, b
    ld (rope_left), a
    ld hl, (climber2 + C_Y)
    ld de, (climber1 + C_Y)
    call _axis
    ld (rope_dy), a
    ld a, b
    ld (rope_up), a
    ld a, (rope_dx)
    call square
    push hl
    ld a, (rope_dy)
    call square
    pop de
    add hl, de
    jr nc, _in_range
    ld hl, $FFFF
_in_range:
    call square_root
    ld (rope_distance), a
    ret
_axis:
    ; A = difference in units of 1/2 pixel, B = its sign.
    ld b, 0
    or a
    sbc hl, de
    jp p, _positive
    inc b
    call negate
_positive:
    add hl, hl
    ld a, h
    ret

; A = distance A / rope_distance * 128.
rope_part:
    ld hl, rope_distance
    cp (hl)
    ld b, 128
    jr nc, _done
    ld c, (hl)
    ld b, 7
    ld l, 0
_bit:
    add a, a
    jr c, _one
    cp c
    jr c, _zero
_one:
    sub c
    scf
    jr _next
_zero:
    or a
_next:
    rl l
    djnz _bit
    ld b, l
_done:
    ld a, b
    ret

; Change the speeds of those who are in the air, so that they stay within the length of the
; rope.  They may only move away from each other by 1/4 of the length that is left per frame:
; this catches a fall within a few frames, and lets the distance come to rest without shaking.
solve_rope:
    call rope_vector
    ld hl, rope_taut
    ld b, (hl)                      ; Before
    ld (hl), 0
    ld a, (climber1 + C_STATE)
    ld c, a
    ld a, (climber2 + C_STATE)
    or a
    jr z, _in_air
    inc c
    dec c
    jr z, _in_air
    ; Both of them are safe.
    ld a, ROPE_MAX
    ld (rope_length), a
    ld (rope_limit), a
    ret
_in_air:
    push bc
    ; Near the bottom of the picture, whoever holds on takes in some of the rope.
    ld a, (rope_length)
    ld (rope_limit), a
    ld ix, climber1
    ld iy, climber2
    ld a, c
    or a
    jr nz, _holder
    ld ix, climber2
    ld iy, climber1
    ld a, (climber2 + C_STATE)
    or a
    jr z, _no_holder
_holder:
    ld a, (camera)
    sub (ix + C_Y + 1)
    add a, 236
    jr c, _above
    xor a
_above:
    cp ROPE_MAX / 2
    jr nc, _no_holder
    add a, a
    cp ROPE_MIN
    jr nc, _not_min
    ld a, ROPE_MIN
_not_min:
    ld hl, rope_limit
    cp (hl)
    jr nc, _no_holder
    ld (hl), a
_no_holder:
    pop bc
    ld a, (rope_distance)
    or a
    ret z
    ld e, a
    ld a, (rope_limit)
    sub e
    ld h, -1
    jr c, _short
    cp ROPE_SLACK
    ret nc
    ld h, 0
_short:
    ld l, a                         ; HL = allowed speed / 32
    ; It counts as taut when less than 3 pixels are left.
    bit 7, h
    jr nz, _taut
    cp 6
    jr nc, _not_taut
_taut:
    ld a, 1
    ld (rope_taut), a
_not_taut:
    ld a, b
    push af                         ; Was it taut before?
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    push hl
    ld a, (rope_dx)
    call rope_part
    ld (rope_nx), a
    ld a, (rope_dy)
    call rope_part
    ld (rope_ny), a
    ; Speed at which the distance grows, more than allowed.
    ld iy, climber2
    call _speed
    push hl
    ld iy, climber1
    call _speed
    pop de
    ex de, hl
    or a
    sbc hl, de
    pop de
    or a
    sbc hl, de
    bit 7, h
    jr z, _force
    pop af
    ld a, (rope_taut)
    or a
    ret nz
    ld (climber1 + C_PULL), a
    ld (climber2 + C_PULL), a
    ret
_force:
    pop af
    or a
    jr nz, _old
    ; A sound when the rope catches somebody.
    ld a, h
    cp 1
    ld a, SFX_TAUT
    call nc, play_sfx
_old:
    ld a, (climber1 + C_STATE)
    or a
    jr nz, _only2
    ld a, (climber2 + C_STATE)
    or a
    jr nz, _only1
    srl h                           ; Each of them takes one half.
    rr l
    ld (rope_force), hl
    ld iy, climber2
    call _pull_back
    ld iy, climber1
    jr _pull_to
_only1:
    ld (rope_force), hl
    ld iy, climber1
    call _pull_to
    ld a, (rope_up)
    ld ix, climber2
    jp check_pull
_only2:
    ld (rope_force), hl
    ld iy, climber2
    call _pull_back
    ld a, (rope_up)
    xor 1
    ld ix, climber1
    jr check_pull

    ; HL = speed of IY along the direction of the rope, 0 if he is safe.
_speed:
    ld hl, 0
    ld a, (iy + C_STATE)
    or a
    ret nz
    ld e, (iy + C_VX)
    ld d, (iy + C_VX + 1)
    ld a, (rope_nx)
    call multiply
    ld a, (rope_left)
    or a
    call nz, negate
    push hl
    ld e, (iy + C_VY)
    ld d, (iy + C_VY + 1)
    ld a, (rope_ny)
    call multiply
    ld a, (rope_up)
    or a
    call nz, negate
    pop de
    add hl, de
    ret

    ; Change the speed of IY by rope_force, towards climber 2 or climber 1.
_pull_to:
    ld c, 1
    jr _pull
_pull_back:
    ld c, 0
_pull:
    push bc
    ld de, (rope_force)
    ld a, (rope_nx)
    call multiply
    pop bc
    ld a, (rope_left)
    xor c
    push bc
    call z, negate
    ld e, (iy + C_VX)
    ld d, (iy + C_VX + 1)
    add hl, de
    ld (iy + C_VX), l
    ld (iy + C_VX + 1), h
    ld de, (rope_force)
    ld a, (rope_ny)
    call multiply
    pop bc
    ld a, (rope_up)
    xor c
    call z, negate
    ld e, (iy + C_VY)
    ld d, (iy + C_VY + 1)
    add hl, de
    ld (iy + C_VY), l
    ld (iy + C_VY + 1), h
    ret

; A climber on a ledge who does not hold on is pulled down when the other one hangs on the
; rope.  A = 1 if the other one is below him.
check_pull:
    or a
    ret z
    ld a, (ix + C_STATE)
    cp STATE_STAND
    ret nz
    ld a, (ix + C_HOLDS)
    or a
    ret nz
    ld a, (rope_taut)
    or a
    ret z
    inc (ix + C_PULL)
    ld a, (ix + C_PULL)
    cp PULL_TIME
    ret c
    ld (ix + C_PULL), 0
    ld (ix + C_STATE), STATE_AIR
    ld (ix + C_THROUGH), 14
    ld a, SFX_SLIP
    jp play_sfx
