; --- Physics -----------------------------------------------------------------
;
; The walls are elements: segments that have one side, and circles.  setup.asm makes them from the
; shapes in tools/table.py, and also a list for every 32 rows of the table of those that a ball there
; can touch.  Every element has a box around it, so that most of them can be left out quickly.

E_LEFT:             equ 0           ; Box for the centre of the ball: columns,
E_WIDTH:            equ 1
E_TOP:              equ 2           ; and rows, in units of 2 pixels.
E_HEIGHT:           equ 3
E_KIND:             equ 4           ; See KIND_* and MATERIAL_*, and bit 7 is the highest bit of y.
E_X:                equ 5           ; Start of the segment, or centre of the circle.
E_Y:                equ 6
E_NORMAL:           equ 7           ; x and y, 127 = 1.  Circles: the distance at which the ball
E_LENGTH:           equ 9           ; touches them, in 1/4 pixels.
E_EVENT:            equ 10
ELEMENT_SIZE:       equ 11

GRAVITY:            equ 20          ; Per step, in the units of B_VY.
BALL_RADIUS:        equ 40          ; In 1/8 pixels.
SPEED_LIMIT:        equ 5 * 2048
CALM:               equ 260         ; Slower impacts do not bounce.

KIND_CIRCLE:        equ 0           ; Bits
KIND_SENSOR:        equ 1           ; Only notices the ball.
KIND_ONE_WAY:       equ 5           ; Only stops balls that move against it.
KIND_OFF:           equ 6           ; Switched off.

MATERIAL_RUBBER:    equ 1 * 4
MATERIAL_SLING:     equ 2 * 4
MATERIAL_BUMPER:    equ 3 * 4
MATERIAL_TARGET:    equ 4 * 4
MATERIAL_FLIPPER:   equ 5 * 4
MATERIAL_OUTER:     equ 6 * 4       ; The wall around the table

SLING_KICK:         equ 3000 - 128  ; And up to 255 more.
BUMPER_KICK:        equ 3700 - 128

FLIP_X:             equ 78 * 8      ; Pivot of the left flipper, in 1/8 pixels.
FLIP_Y:             equ 452 * 8
FLIP_LENGTH:        equ 34 * 8
FLIP_BASE:          equ 2700        ; Speed of the flipper at the pivot, in units of B_VY.

; HL = DE * A / 127, both signed.  Changes AF and DE.
mul:
    bit 7, d
    jr z, _positive
    ld hl, 0
    or a
    sbc hl, de
    ex de, hl
    neg                             ; -128 does not occur.
_positive:
    or a
    jp p, _core
    neg
    call _core
    ld de, 0
    ex de, hl
    or a
    sbc hl, de
    ret
_core:
    ld hl, 0
    rept 7
    rrca
    jr nc, $ + 3
    add hl, de
    srl h
    rr l
    endm
    ; This was / 128.
    ld a, l
    add a, a
    ld a, h
    adc a, a
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; HL = A * A.  Changes DE and B.
square:
    ld hl, 0
    ld e, a
    ld d, h
    ld b, 8
_bit:
    add hl, hl
    rlca
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ret

; A = square root of HL.  Changes everything except for C and IX.
square_root:
    ld de, $0040
    ld a, l
    ld l, h
    ld h, d
    or a
    ld b, 8
_bit:
    sbc hl, de
    jr nc, _one
    add hl, de
_one:
    ccf
    rl d
    rla
    adc hl, hl
    rla
    adc hl, hl
    djnz _bit
    ld a, d
    ret

; --- Balls -------------------------------------------------------------------

; Move everything by one of the four steps of a frame.
physics_step:
    ld hl, flip_held
    ld c, (hl)
    ld hl, flip_pos
    call move_flipper
    inc hl
    call move_flipper
    ld b, BALL_COUNT
    ld ix, ball1
_ball:
    push bc
    ld a, (ix + B_STATE)
    dec a
    call z, move_ball
    ld bc, B_SIZE
    add ix, bc
    pop bc
    djnz _ball
    ld a, (balls)
    cp 2
    ret c
    jp collide_balls

; Bit 0 of C: the button is held.  Shifts it out.
move_flipper:
    ld b, 0
    srl c
    ld a, (hl)
    jr nc, _down
    cp FLIP_TOP
    jr z, _store
    inc a
    inc b
    jr _store
_down:
    or a
    jr z, _store
    dec a
_store:
    ld (hl), a
    inc hl                          ; flip_moves
    inc hl
    ld (hl), b
    dec hl
    dec hl
    ret

move_ball:
    ld l, (ix + B_VY)
    ld h, (ix + B_VY + 1)
    ld de, GRAVITY
    add hl, de
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
    ld a, h
    rla
    sbc a, a
    ld b, a
    ld a, (ix + B_Y)
    add a, l
    ld (ix + B_Y), a
    ld a, (ix + B_Y + 1)
    adc a, h
    ld (ix + B_Y + 1), a
    ld e, a
    ld a, (ix + B_Y + 2)
    adc a, b
    ld (ix + B_Y + 2), a
    ld d, a
    ld a, e                         ; Nothing is below row 496 = $0F80 / 8.
    add a, a
    ld a, d
    adc a, 0
    cp $10
    ret nc
    ld l, (ix + B_VX)
    ld h, (ix + B_VX + 1)
    ld a, h
    rla
    sbc a, a
    ld b, a
    ld a, (ix + B_X)
    add a, l
    ld (ix + B_X), a
    ld a, (ix + B_X + 1)
    adc a, h
    ld (ix + B_X + 1), a
    ld l, a
    ld a, (ix + B_X + 2)
    adc a, b
    ld (ix + B_X + 2), a
    ; B = column, C = row / 2
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, h
    ex de, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld c, h
    ld a, (well)
    or a
    call nz, pull_ball
    xor a
    ld (sensor), a
    ld a, c                         ; List for this band and half
    rrca
    rrca
    and $3C
    bit 7, b
    jr z, _left
    add a, 2
_left:
    add a, BANDS & 255
    ld l, a
    ld h, BANDS / 256
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
_element:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld a, d
    or a
    jr z, _done
    ; Is the centre of the ball in the box?
    ex de, hl
    ld a, b
    sub (hl)
    inc hl
    cp (hl)
    jr nc, _outside
    inc hl
    ld a, c
    sub (hl)
    inc hl
    cp (hl)
    jr nc, _outside
    inc hl
    push de
    push bc
    call collide
    pop bc
    pop hl
    jp _element
_outside:
    ex de, hl
    jp _element
_done:
    ld a, (sensor)
    ld (ix + B_SENSOR), a
    ld a, (well)
    or a
    call nz, collide_satellite
    ; The flippers.
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    ld de, -(FLIP_Y - 34 * 8)
    add hl, de
    ret nc
    ld de, -68 * 8
    add hl, de
    ret c
    xor a
    call collide_flipper
    ld a, 1
    jp collide_flipper

; Ball IX against the element with its kind at HL.
collide:
    ld a, (hl)
    bit KIND_OFF, a
    ret nz
    bit KIND_SENSOR, a
    jp nz, _sensor
    ld (kind), a
    inc hl
    ld e, (hl)
    inc hl
    ld c, (hl)
    inc hl
    push hl
    ; Position of the ball from there.
    ld d, 0
    ex de, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    or a
    sbc hl, de
    ld (delta_x), hl
    ld l, c
    ld h, 0
    rlca
    rl h
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    or a
    sbc hl, de
    ld (delta_y), hl
    ex de, hl
    pop hl
    ld a, (kind)
    rrca
    jp c, _circle
    ; Segment.  Distance from the line:
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ld (normal_x), bc
    ld a, b
    call mul
    push hl
    ld de, (delta_x)
    ld a, c
    call mul
    pop de
    add hl, de
    ex de, hl
    pop hl
    ld c, (hl)                      ; Length
    inc hl
    ld a, (hl)
    ld (hit_event), a
    ex de, hl
    ld de, -BALL_RADIUS
    add hl, de
    bit 7, h
    ret z
    ld de, 88
    add hl, de
    ret nc                          ; Too far behind it.
    ld a, 88
    sub l
    ld (depth), a
    ; Is it beside the segment?
    push bc
    ld de, (delta_x)
    ld a, (normal_y)
    call mul
    push hl
    ld de, (delta_y)
    ld a, (normal_x)
    call mul
    pop de
    or a
    sbc hl, de
    pop bc
    ld a, (kind)
    and $1C
    cp MATERIAL_OUTER
    jr nz, _exact
    ld de, 8                        ; One pixel more at both ends.  The numbers are not exact, and
    add hl, de                      ; a ball must not get through between two segments.
    inc c
    inc c
_exact:
    bit 7, h
    ret nz
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    cp c
    ret nc
    ld hl, 0
    ld (surface), hl
    jr resolve
_sensor:
    ld de, E_EVENT - E_KIND
    add hl, de
    ld a, (hl)
    ld (sensor), a
    cp (ix + B_SENSOR)
    ret z
    ld (ix + B_SENSOR), a
    jp event
_circle:
    ld c, (hl)
    inc hl
    inc hl
    inc hl
    ld a, (hl)
    ld (hit_event), a
    ld hl, 0
    ld (surface), hl

; Circle with the radius C, in 1/4 pixels, including the ball.  DE = delta_y.
collide_circle:
    call circle_normal
    ret nc

; The ball touches something with the given normal, depth, surface speed and kind.
resolve:
    ; Speed along the normal
    ld e, (ix + B_VX)
    ld d, (ix + B_VX + 1)
    ld a, (normal_x)
    call mul
    push hl
    ld e, (ix + B_VY)
    ld d, (ix + B_VY + 1)
    ld a, (normal_y)
    call mul
    pop de
    add hl, de
    ld de, (surface)
    or a
    sbc hl, de
    ld a, (kind)
    bit KIND_ONE_WAY, a
    jr z, _push
    bit 7, h
    ret z
_push:
    push hl
    ; Out of it.
    ld a, (depth)
    ld e, a
    ld d, 0
    ld a, (normal_x)
    call mul
    ld e, (ix + B_X + 1)
    ld d, (ix + B_X + 2)
    add hl, de
    ld (ix + B_X + 1), l
    ld (ix + B_X + 2), h
    ld a, (depth)
    ld e, a
    ld d, 0
    ld a, (normal_y)
    call mul
    ld e, (ix + B_Y + 1)
    ld d, (ix + B_Y + 2)
    add hl, de
    ld (ix + B_Y + 1), l
    ld (ix + B_Y + 2), h
    pop de
    bit 7, d
    ret z
    ld hl, 0
    or a
    sbc hl, de                      ; Speed of the impact, positive
    ld d, h
    ld e, l
    ld bc, CALM
    or a
    sbc hl, bc
    ld h, d
    ld l, e
    jp c, resolve_bounce                   ; Stays there.
    ; HL = DE * (1 + elasticity)
    srl d
    rr e
    ld a, (kind)
    and $1C
    cp MATERIAL_RUBBER
    jr z, _three_quarters
    cp MATERIAL_SLING
    jr z, _sling
    cp MATERIAL_BUMPER
    jr z, _bumper
    cp MATERIAL_TARGET
    jr z, _target
    ; Walls and flippers: 3/8
    srl d
    rr e
    add hl, de
    srl d
    rr e
    add hl, de
    jp resolve_bounce
_three_quarters:
    add hl, de
    srl d
    rr e
    srl d
    rr e
    add hl, de
    jp resolve_bounce
_bumper:
    ld de, BUMPER_KICK
    jr _kick
_sling:
    add hl, de
    ld de, SLING_KICK
_kick:
    add hl, de
    call random                     ; A little different every time.  Otherwise, a ball can go on
    ld e, a                         ; between the slingshots forever.
    ld d, 0
    add hl, de
    call resolve_bounce
    jr _event
_target:
    add hl, de
    call resolve_bounce
_event:
    ld a, (hit_event)
    or a
    ret z
    jp event

; Add HL to the speed of ball IX along the normal.
resolve_bounce:
    push hl
    ex de, hl
    ld a, (normal_x)
    call mul
    ld e, (ix + B_VX)
    ld d, (ix + B_VX + 1)
    add hl, de
    call limit_speed
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    pop de
    ld a, (normal_y)
    call mul
    ld e, (ix + B_VY)
    ld d, (ix + B_VY + 1)
    add hl, de
    call limit_speed
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
    ret

limit_speed:
    ld a, h
    add a, SPEED_LIMIT / 256
    cp SPEED_LIMIT / 128
    ret c
    bit 7, h
    ld hl, SPEED_LIMIT - 1
    ret z
    ld hl, -SPEED_LIMIT
    ret

; Is (delta_x, delta_y) in a circle with the radius C, in 1/4 pixels?  DE = delta_y.  Returns
; carry if it is, and sets the normal and the depth.  Keeps C.
circle_normal:
    call half_magnitude
    ret nc
    ld (normal_y), a
    ld de, (delta_x)
    call half_magnitude
    ret nc
    ld (normal_x), a
    call square
    push hl
    ld a, (normal_y)
    call square
    pop de
    add hl, de
    push hl
    ld a, c
    call square
    ex de, hl
    pop hl
    or a
    sbc hl, de
    ret nc
    add hl, de
    call square_root
    call divide_by_distance
    ld b, a
    ld a, c
    sub b
    add a, a
    ld (depth), a
    scf
    ret

; Make a normal from normal_x and normal_y, absolute values, with the signs of delta_x and delta_y.
; Returns the length in A, and keeps C.
set_normal:
    ld a, (normal_x)
    call square
    push hl
    ld a, (normal_y)
    call square
    pop de
    add hl, de
    call square_root
divide_by_distance:
    or a
    jr nz, _divisor
    inc a
_divisor:
    ld b, a
    ld a, (normal_x)
    ld hl, delta_x + 1
    call normal_part
    ld (normal_x), a
    ld a, (normal_y)
    ld hl, delta_y + 1
    call normal_part
    ld (normal_y), a
    ld a, b
    ret
; A = abs(DE) / 2, carry if it is less than C.
half_magnitude:
    bit 7, d
    jr z, _positive
    ld hl, 0
    or a
    sbc hl, de
    ex de, hl
_positive:
    srl d
    rr e
    ld a, d
    or a
    ret nz                          ; Without carry
    ld a, e
    cp c
    ret
; A = 127 * A / B, with the sign of the number at HL.
normal_part:
    push hl
    ld e, a
    ld d, 0
    ld h, a
    ld l, d
    srl h
    rr l
    or a
    sbc hl, de                      ; A * 127
    ld e, 8
_bit:
    add hl, hl
    ld a, h
    jr c, _one
    cp b
    jr c, _zero
_one:
    sub b
    ld h, a
    inc l
_zero:
    dec e
    jr nz, _bit
    ld a, l
    or a
    jp p, _fits
    ld a, 127
_fits:
    pop hl
    bit 7, (hl)
    ret z
    neg
    ret

; --- Flippers ----------------------------------------------------------------

; Ball IX against flipper A, 0 = left, 1 = right.  Its position is seen in the mirror for the
; right one, and only the normal has to be mirrored back.
collide_flipper:
    ld (flip_side), a
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    or a
    jr z, _left
    ex de, hl
    ld hl, 240 * 8
    or a
    sbc hl, de
_left:
    ld de, -FLIP_X
    add hl, de
    ld (delta_x), hl
    ld de, 11 * 8
    add hl, de
    bit 7, h
    ret nz
    ld de, -(11 + 45) * 8
    add hl, de
    ret c
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    ld de, -FLIP_Y
    add hl, de
    ld (delta_y), hl
    ld a, MATERIAL_FLIPPER
    ld (kind), a
    ld a, (flip_side)
    ld hl, flip_pos
    call add_hl_a
    ld a, (hl)
    inc hl
    inc hl
    ld b, (hl)                      ; flip_moves
    push bc
    add a, a
    ld hl, flip_angles
    call add_hl_a
    ld c, (hl)                      ; Cosine
    inc hl
    ld b, (hl)                      ; Sine
    ; Distance across: < 0 is above.
    ld de, (delta_y)
    ld a, c
    call mul
    push hl
    ld de, (delta_x)
    ld a, b
    call mul
    pop de
    ex de, hl
    or a
    sbc hl, de
    push hl
    ; Position along the flipper.
    ld de, (delta_x)
    ld a, c
    call mul
    push hl
    ld de, (delta_y)
    ld a, b
    call mul
    pop de
    add hl, de
    pop de                          ; Across
    bit 7, h
    jr nz, _pivot
    push hl
    push de
    ld de, FLIP_LENGTH + 24
    or a
    sbc hl, de
    pop de
    pop hl
    jr nc, _tip
    ; The normal is (sine, -cosine) above, and the opposite below.
    ld a, c
    neg
    ld (normal_y), a
    ld a, b
    ld (normal_x), a
    pop bc                          ; B = moves up
    bit 7, d
    jr nz, _above
    ld b, 0
    ld a, (normal_x)
    neg
    ld (normal_x), a
    ld a, (normal_y)
    neg
    ld (normal_y), a
    jr _side
_above:
    push hl
    ld hl, 0
    or a
    sbc hl, de
    ex de, hl
    pop hl
_side:
    ; It gets thinner towards the tip: 80 - position / 32
    push hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, 80
    sub h
    pop hl
    ld c, a
    ld a, d
    or a
    ret nz
    ld a, c
    sub e
    ret c
    ret z
    ld (depth), a
    ; Speed of the surface: the outer parts are faster.
    ld a, b
    or a
    jr z, _still
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de
    add hl, hl                      ; * 10
    ld de, FLIP_BASE
    add hl, de
    jr _speed
_still:
    ld h, a
    ld l, a
_speed:
    ld (surface), hl
    call mirror_normal
    jp resolve
_pivot:
    pop bc
    ld c, 40
    jr _round
_tip:
    ; From the tip instead of the pivot.
    ld de, FLIP_LENGTH
    ld a, c
    call mul
    ex de, hl
    ld hl, (delta_x)
    or a
    sbc hl, de
    ld (delta_x), hl
    ld de, FLIP_LENGTH
    ld a, b
    call mul
    ex de, hl
    ld hl, (delta_y)
    or a
    sbc hl, de
    ld (delta_y), hl
    pop bc
    ld c, 36
_round:
    ld hl, 0
    ld (surface), hl
    ld de, (delta_y)
    call circle_normal
    ret nc
    call mirror_normal
    jp resolve

mirror_normal:
    ld a, (flip_side)
    or a
    ret z
    ld a, (normal_x)
    neg
    ld (normal_x), a
    ret

; --- Balls against each other ------------------------------------------------

collide_balls:
    ld ix, ball1
    ld iy, ball1 + B_SIZE
    call _pair
    ld iy, ball1 + 2 * B_SIZE
    call _pair
    ld ix, ball1 + B_SIZE
_pair:
    ld a, (ix + B_STATE)
    dec a
    ret nz
    ld a, (iy + B_STATE)
    dec a
    ret nz
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    ld e, (iy + B_X + 1)
    ld d, (iy + B_X + 2)
    or a
    sbc hl, de
    ld (delta_x), hl
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    ld e, (iy + B_Y + 1)
    ld d, (iy + B_Y + 2)
    or a
    sbc hl, de
    ld (delta_y), hl
    ex de, hl
    ld c, 40
    call circle_normal
    ret nc
    ; As if the other one was a wall that moves, and with the same mass: the first ball gets
    ; half of the difference, which is all that is needed to exchange the speeds.
    ld l, (ix + B_VX)
    ld h, (ix + B_VX + 1)
    ld e, (iy + B_VX)
    ld d, (iy + B_VX + 1)
    or a
    sbc hl, de
    ex de, hl
    ld a, (normal_x)
    call mul
    push hl
    ld l, (ix + B_VY)
    ld h, (ix + B_VY + 1)
    ld e, (iy + B_VY)
    ld d, (iy + B_VY + 1)
    or a
    sbc hl, de
    ex de, hl
    ld a, (normal_y)
    call mul
    pop de
    add hl, de
    bit 7, h
    ret z                           ; They already separate.
    ex de, hl
    ld hl, 0
    or a
    sbc hl, de
    push hl
    call resolve_bounce
    ; The other one goes the opposite way.
    ld hl, normal_x
    ld a, (hl)
    neg
    ld (hl), a
    inc hl
    ld a, (hl)
    neg
    ld (hl), a
    pop hl
    push ix
    push iy
    pop ix
    call resolve_bounce
    pop ix
    ret
