; --- Arena -------------------------------------------------------------------

ROCK_GROUPS:        equ 13
ROCK_STEPS:         equ 7
TUNNELS:            equ 10
TUNNEL_STEPS:       equ 22

; Make a new arena with random rocks and tunnels, and draw it.
new_arena:
    ld hl, rects
    ld (rects_next), hl
    ld hl, SHOTS
    ld de, SHOTS + 1
    ld bc, $00FF
    ld (hl), 0
    ldir
    ld hl, GROUND + ARENA_TOP * 32
    ld de, GROUND + ARENA_TOP * 32 + 1
    ld bc, 32 * (256 - ARENA_TOP) - 1
    ld (hl), $FF
    ldir
    ld hl, CELLS
    ld de, CELLS + 1
    ld bc, $03FF
    ld (hl), KIND_DIRT
    ldir
    ld hl, CELLS + 32
    ld b, 31
_side:
    ld (hl), KIND_LEFT
    ld a, l
    or 31
    ld l, a
    ld (hl), KIND_RIGHT
    inc hl
    djnz _side
    ld hl, CELLS + 32
    ld de, CELLS + 31 * 32
    ld b, 32
_border:
    ld (hl), KIND_TOP
    ld a, KIND_BOTTOM
    ld (de), a
    inc hl
    inc de
    djnz _border
    ld hl, flashes
    ld b, 4 * FLASH_COUNT
_flash:
    ld (hl), 0
    inc hl
    djnz _flash
    ld a, KIND_ROCK                 ; The corners
    ld (CELLS + 32), a
    ld (CELLS + 63), a
    ld (CELLS + 31 * 32), a
    ld (CELLS + 31 * 32 + 31), a
    ld b, ROCK_GROUPS
_group:
    push bc
    ld a, 26
    call random_below
    add a, 4
    ld b, a                         ; Row and column of a cell.
    ld a, 28
    call random_below
    add a, 2
    ld c, a
    ld d, ROCK_STEPS
_rock:
    call set_rock
    ; Mostly sideways.
    call random
    and 7
    jr z, _up
    dec a
    jr z, _down
    rra
    jr c, _left
    ld a, c
    cp 30
    adc a, 0
    ld c, a
    jr _next_rock
_left:
    ld a, c
    cp 2
    jr c, _next_rock
    dec c
    jr _next_rock
_up:
    ld a, b
    cp 4
    jr c, _next_rock
    dec b
    jr _next_rock
_down:
    ld a, b
    cp 30
    adc a, 0
    ld b, a
_next_rock:
    dec d
    jr nz, _rock
    pop bc
    djnz _group
    ld b, TUNNELS
_tunnel:
    push bc
    ld a, 208
    call random_below
    add a, 24
    ld c, a
    ld a, 200
    call random_below
    add a, 32
    ld b, a
    call random
    and $0F
    sub 8
    ld d, a                         ; Movement in every step, sideways,
    ld e, 0                         ; and down.
    ld a, TUNNEL_STEPS
_dig:
    push af
    push de
    ld a, 3
    call random_below
    add a, 2
    call dig
    pop de
    ; Change the direction a little.
    ld a, 5
    call random_below
    sub 2
    add a, d
    cp 8
    jr z, _same_x
    cp -8
    jr z, _same_x
    ld d, a
_same_x:
    ld a, 5
    call random_below
    sub 2
    add a, e
    cp 6
    jr z, _same_y
    cp -6
    jr z, _same_y
    ld e, a
_same_y:
    ; Turn around at the edges.
    ld a, c
    add a, d
    cp 16
    jr c, _turn_x
    cp 240
    jr nc, _turn_x
    ld c, a
    jr _x_done
_turn_x:
    xor a
    sub d
    ld d, a
_x_done:
    ld a, b
    add a, e
    cp 24
    jr c, _turn_y
    cp 244
    jr nc, _turn_y
    ld b, a
    jr _y_done
_turn_y:
    xor a
    sub e
    ld e, a
_y_done:
    pop af
    dec a
    jr nz, _dig
    pop bc
    djnz _tunnel
    ld bc, ARENA_TOP * 256
    ld de, 256 * (256 - ARENA_TOP) + 32
    call restore_area
    jp mark_area

; Turn the cell with row B and column C (in cells) into rock.  Keeps BC and DE.
set_rock:
    push bc
    ld a, b
    add a, a
    add a, a
    add a, a
    ld b, a
    call cell_address
    ld (hl), KIND_ROCK
    pop bc
    ret

; --- Worms -------------------------------------------------------------------

GRAVITY:            equ 14
WALK_ACCEL:         equ 48
AIR_ACCEL:          equ 14
WALK_SPEED:         equ 230
JUMP_SPEED:         equ 450
MAX_SPEED:          equ 4           ; Pixels per frame.
AIM_MIN:            equ 0
AIM_MAX:            equ 30
HEALTH:             equ 100
DEAD_TIME:          equ 90
ROPE_LENGTH:        equ 100
ROPE_SLACK:         equ 12          ; It does not pull when it is shorter.
ROPE_DOTS:          equ 12
DIG_TIME:           equ 7

WEAPONS:            equ 3
; Weapons: type of the shot, frames between two shots, shots until it has to reload, frames
; for that, speed in 1/4 pixels per step, spread, sound.
weapon_data:
    db T_BULLET, 5, 30, 110, 10, 1, SFX_GUN
    db T_ROCKET, 30, 4, 150, 6, 0, SFX_ROCKET
    db T_GRENADE, 30, 3, 160, 5, 0, SFX_THROW
WD_SIZE:            equ 7
weapon_names:
    db "GUN   "
    db "ROCKET"
    db "BOMB  "
NAME_SIZE:          equ 6

; HL = data of the weapon of worm IX.
weapon_address:
    ld a, (ix + W_WEAPON)
find_weapon:
    ld l, a
    add a, a
    add a, a
    add a, a
    sub l                           ; * WD_SIZE
    ld hl, weapon_data
    jp add_hl_a

; Both worms are new.
start_worms:
    ld hl, worm1
    ld de, worm1 + 1
    ld bc, 2 * W_SIZE - 1
    ld (hl), 0
    ldir
    ld a, 1
    ld (worm2 + W_NUMBER), a
    ld ix, worm1
    ld (ix + W_X + 1), 128          ; Only for the distance.
    ld (ix + W_Y + 1), 128
    ld (ix + W_DEAD), 1
    ld ix, worm2
    call spawn
    ld ix, worm1

; Put worm IX in a random place, away from the other one.
spawn:
    ld a, 216
    call random_below
    add a, 20
    ld c, a
    ld a, 212
    call random_below
    add a, 24
    ld b, a
    ; Not on a rock.
    push bc
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call cell_address
    pop bc
    ld a, (hl)
    cp KIND_ROCK
    jr z, spawn
    call other_worm
    ld de, W_X + 1
    add hl, de
    ld a, (hl)
    sub c
    jr nc, _positive_x
    neg
_positive_x:
    ld d, a
    inc hl
    inc hl
    ld a, (hl)
    sub b
    jr nc, _positive_y
    neg
_positive_y:
    add a, d
    jr c, _far
    cp 70
    jr c, spawn
_far:
    ld a, 3
    call crater
    call body_fits
    jr nz, spawn
    ld (ix + W_X), 0
    ld (ix + W_X + 1), c
    ld (ix + W_Y), 0
    ld (ix + W_Y + 1), b
    ld a, W_VX
    call ix_plus_a
    ld b, 4
_still:
    ld (hl), 0
    inc hl
    djnz _still
    ld (ix + W_HEALTH), HEALTH
    ld (ix + W_AIM), 14
    ld a, c
    rlca
    and 1
    ld (ix + W_LEFT), a
    ld (ix + W_DEAD), b
    ld (ix + W_ROPE), b
    ld (ix + W_COOL), b
    ld b, WEAPONS
_weapon:
    ld a, b
    dec a
    push bc
    push af
    call find_weapon
    inc hl
    inc hl
    ld c, (hl)
    pop af
    add a, W_AMMO
    call ix_plus_a
    ld (hl), c
    inc hl
    inc hl
    inc hl
    ld (hl), 0
    pop bc
    djnz _weapon
    ret

; HL = the other worm.
other_worm:
    ld hl, worm2
    ld a, (ix + W_NUMBER)
    or a
    ret z
    ld hl, worm1
    ret

update_worms:
    ld ix, worm1
    call update_worm
    ld ix, worm2
update_worm:
    ld a, (ix + W_DEAD)
    or a
    jr z, _alive
    dec (ix + W_DEAD)
    ret nz
    ld a, SFX_SPAWN
    call play_sfx
    jp spawn
_alive:
    ld hl, inputs
    ld a, (ix + W_NUMBER)
    call add_hl_a
    ld a, (hl)
    ld (ix + W_INPUT), a
    inc hl
    inc hl
    ld a, (hl)
    ld (ix + W_PRESSED), a
    ld b, (ix + W_Y + 1)
    inc b
    ld c, (ix + W_X + 1)
    call body_fits
    ld (ix + W_GROUNDED), a         ; Not 0 if there is something below.
    call reload_weapons
    call read_buttons
    call aim_and_walk
    call update_rope
    call fall
    call limit_speed
    call move_sideways
    jp move_down

reload_weapons:
    ld a, (ix + W_COOL)
    or a
    jr z, _cool
    dec (ix + W_COOL)
_cool:
    ld b, WEAPONS
_weapon:
    ld a, b
    add a, W_RELOAD - 1
    call ix_plus_a
    ld a, (hl)
    or a
    jr z, _next
    dec (hl)
    jr nz, _next
    dec hl
    dec hl
    dec hl
    push hl
    ld a, b
    dec a
    call find_weapon
    inc hl
    inc hl
    ld a, (hl)
    pop hl
    ld (hl), a
_next:
    djnz _weapon
    ret

; Buttons A, B and Start.
read_buttons:
    ld a, (ix + W_INPUT)
    and BUTTONS_SHIFT
    jr z, _no_shift
    ld (ix + W_SHIFT), 1
    ld a, (ix + W_INPUT)
    and BUTTONS_AB
    jr z, _no_chord
    ld (ix + W_CHORD), 1
_no_chord:
    bit BTN_B, (ix + W_PRESSED)
    call nz, throw_rope
    bit BTN_A, (ix + W_INPUT)
    ret z
    ld a, (ix + W_COOL)
    or a
    ret nz
    ; Dig
    ld (ix + W_COOL), DIG_TIME
    ld a, 5 * 4
    call aim_point
    ld a, SFX_DIG
    call play_sfx
    push bc
    ld a, T_DEBRIS
    ld e, 1
    call throw_pieces
    pop bc
    ld a, 2
    jp crater
_no_shift:
    ld a, (ix + W_SHIFT)
    or a
    jr z, _no_change
    ld (ix + W_SHIFT), 0
    ld a, (ix + W_CHORD)
    or a
    jr nz, _no_change
    ; Start alone: next weapon.
    ld a, (ix + W_WEAPON)
    inc a
    cp WEAPONS
    jr c, _weapon
    xor a
_weapon:
    ld (ix + W_WEAPON), a
    ld a, SFX_CHANGE
    call play_sfx
_no_change:
    bit BTN_B, (ix + W_PRESSED)
    call nz, jump
    ; A must be released after digging before it shoots.
    bit BTN_A, (ix + W_INPUT)
    jr nz, _fire
    ld (ix + W_CHORD), 0
    ret
_fire:
    ld a, (ix + W_CHORD)
    or a
    ret nz
    jp fire

; Let the rope go, or jump.
jump:
    ld a, (ix + W_ROPE)
    or a
    ld (ix + W_ROPE), ROPE_NONE
    ret nz
    ld a, (ix + W_GROUNDED)
    or a
    ret z
    ld hl, -JUMP_SPEED
    ld (ix + W_VY), l
    ld (ix + W_VY + 1), h
    ld (ix + W_GROUNDED), 0
    ld a, SFX_JUMP
    jp play_sfx

; Shoot with the current weapon.
fire:
    ld a, (ix + W_COOL)
    or a
    ret nz
    ld a, (ix + W_WEAPON)
    add a, W_AMMO
    call ix_plus_a
    ld a, (hl)
    or a
    ret z
    push hl
    call find_shot
    pop hl
    ret nz
    dec (hl)
    push hl
    call weapon_address
    pop de                          ; Ammunition
    ld a, (hl)
    ld (iy + S_TYPE), a
    inc hl
    ld a, (hl)
    ld (ix + W_COOL), a
    inc hl
    inc hl
    ld a, (de)
    or a
    jr nz, _some_left
    inc de
    inc de
    inc de
    ld a, (hl)
    ld (de), a
_some_left:
    inc hl
    ld a, (hl)
    ex af, af'
    inc hl
    ld a, (hl)
    push af
    inc hl
    ld a, (hl)
    call play_sfx
    ld a, 6 * 4
    call aim_point
    call place_shot
    ld a, (ix + W_NUMBER)
    ld (iy + S_OWNER), a
    ex af, af'
    push iy
    pop hl
    ld de, S_VX
    add hl, de
    call aim_speed
    pop af
    or a
    jr z, _straight
    ; Spread
    call random
    and $3F
    sub $20
    ld e, a
    add a, a
    sbc a, a
    ld d, a
    push iy
    pop hl
    ld bc, S_VX
    add hl, bc
    call add_word
    call random
    and $3F
    sub $20
    ld e, a
    add a, a
    sbc a, a
    ld d, a
    inc hl
    jp add_word
_straight:
    ld a, (iy + S_TYPE)
    cp T_GRENADE
    ret nz
    ; It also gets the speed of the worm.  A step is half of a frame.
    ld a, W_VX
    call ix_plus_a
    push iy
    pop bc
    ld a, S_VX
    add a, c
    ld c, a
    call _add_half
_add_half:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    sra d
    rr e
    ld a, (bc)
    add a, e
    ld (bc), a
    inc bc
    ld a, (bc)
    adc a, d
    ld (bc), a
    inc bc
    ret

; D, E = direction in which worm IX aims: right and down, 64 = 1.
aim_vector:
    ld a, (ix + W_AIM)
    cp 17
    jr c, _upper
    neg
    add a, 32
_upper:
    ld hl, sines
    call add_hl_a
    ld d, (hl)
    ld a, (ix + W_LEFT)
    or a
    jr z, _right
    xor a
    sub d
    ld d, a
_right:
    ld a, (ix + W_AIM)
    sub 16
    ld e, a                         ; Negative = up
    jr nc, _down
    neg
_down:
    ld hl, sines
    call add_hl_a
    ld a, (hl)
    bit 7, e
    ld e, a
    ret z
    neg
    ld e, a
    ret
sines:
    db 0, 6, 12, 19, 24, 30, 36, 41, 45, 49, 53, 56, 59, 61, 63, 64, 64

; Store the direction in which IX aims, times A, at HL: 2 words.
aim_speed:
    push hl
    ld c, a
    call aim_vector
    pop hl
    ld a, d
    call _word
    ld a, e
_word:
    push de
    push bc
    push hl
    ld e, c
    ld d, 0
    call multiply
    ex de, hl
    pop hl
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    pop bc
    pop de
    ret

; B, C = row and column at a distance of A / 4 from worm IX, where it aims.
aim_point:
    ld c, a
    call aim_vector
    ld a, d
    call _coordinate
    add a, (ix + W_X + 1)
    push af
    ld a, e
    call _coordinate
    add a, (ix + W_Y + 1)
    pop bc
    ld c, b
    ld b, a
    ret
_coordinate:
    push de
    push bc
    ld e, c
    ld d, 0
    call multiply
    ld a, h
    pop bc
    pop de
    ret

aim_and_walk:
    ; A step every other frame, and right away when the button is pressed.
    ld a, (ix + W_PRESSED)
    and $0C
    jr nz, _turn
    ld a, (blink)
    rra
    jr c, _walk
_turn:
    ld a, (ix + W_AIM)
    bit BTN_UP, (ix + W_INPUT)
    jr z, _not_up
    cp AIM_MIN
    jr z, _not_up
    dec a
_not_up:
    bit BTN_DOWN, (ix + W_INPUT)
    jr z, _not_down
    cp AIM_MAX
    jr nc, _not_down
    inc a
_not_down:
    ld (ix + W_AIM), a
_walk:
    ld l, (ix + W_VX)
    ld h, (ix + W_VX + 1)
    ld bc, AIR_ACCEL
    ld a, (ix + W_GROUNDED)
    or a
    jr z, _in_air
    ld bc, WALK_ACCEL
_in_air:
    bit BTN_LEFT, (ix + W_INPUT)
    jr nz, _left
    bit BTN_RIGHT, (ix + W_INPUT)
    jr nz, _right
    ld (ix + W_STEP), 0
    or a
    ret z
    ; Friction
    ld d, h
    ld e, l
    ld a, 2
    call shift_right
    or a
    sbc hl, de
    jr _set
_left:
    ld (ix + W_LEFT), 1
    inc (ix + W_STEP)
    ld de, WALK_SPEED
    add hl, de
    bit 7, h
    ret nz                          ; Already faster.
    or a
    sbc hl, de
    or a
    sbc hl, bc
    jr _set
_right:
    ld (ix + W_LEFT), 0
    inc (ix + W_STEP)
    ld de, -WALK_SPEED
    add hl, de
    bit 7, h
    ret z
    or a
    sbc hl, de
    add hl, bc
_set:
    ld (ix + W_VX), l
    ld (ix + W_VX + 1), h
    ret

; Gravity
fall:
    ld a, (ix + W_GROUNDED)
    or a
    jr z, _falls
    bit 7, (ix + W_VY + 1)
    ret nz
    xor a
    ld (ix + W_VY), a
    ld (ix + W_VY + 1), a
    ret
_falls:
    ld a, W_VY
    call ix_plus_a
    ld de, GRAVITY
    jp add_word

limit_speed:
    ld a, W_VX
    call ix_plus_a
    call _limit
_limit:
    inc hl
    ld a, (hl)
    cp MAX_SPEED
    jr c, _next
    cp -MAX_SPEED
    jr nc, _next
    rla
    ld a, -MAX_SPEED
    jr c, _set
    ld a, MAX_SPEED - 1
_set:
    ld (hl), a
_next:
    inc hl
    ret

; Move worm IX by one pixel after the other.  It climbs up to 3 pixels.
move_sideways:
    ld a, (ix + W_X)
    add a, (ix + W_VX)
    ld (ix + W_X), a
    ld a, (ix + W_X + 1)
    adc a, (ix + W_VX + 1)
    sub (ix + W_X + 1)
    ret z
    ld e, 1
    jp p, _steps
    neg
    ld e, -1
_steps:
    ld d, a
_step:
    ld a, (ix + W_X + 1)
    add a, e
    ld c, a
    ld b, (ix + W_Y + 1)
    call body_fits
    jr z, _move
    dec b
    call body_fits
    jr z, _move
    dec b
    call body_fits
    jr z, _move
    dec b
    call body_fits
    jr z, _move
    xor a
    ld (ix + W_VX), a
    ld (ix + W_VX + 1), a
    ret
_move:
    ld (ix + W_X + 1), c
    ld (ix + W_Y + 1), b
    dec d
    jr nz, _step
    ret

move_down:
    ld a, (ix + W_Y)
    add a, (ix + W_VY)
    ld (ix + W_Y), a
    ld a, (ix + W_Y + 1)
    adc a, (ix + W_VY + 1)
    sub (ix + W_Y + 1)
    ret z
    ld e, 1
    jp p, _steps
    neg
    ld e, -1
_steps:
    ld d, a
_step:
    ld a, (ix + W_Y + 1)
    add a, e
    ld b, a
    ld c, (ix + W_X + 1)
    call body_fits
    jr z, _move
    xor a
    ld (ix + W_Y), a
    ld (ix + W_VY), a
    ld (ix + W_VY + 1), a
    ret
_move:
    ld (ix + W_Y + 1), b
    dec d
    jr nz, _step
    ret

; --- Rope --------------------------------------------------------------------

throw_rope:
    ld (ix + W_ROPE), ROPE_FLIES
    ld a, W_RX
    call ix_plus_a
    ld (hl), 0
    inc hl
    ld a, (ix + W_X + 1)
    ld (hl), a
    inc hl
    ld (hl), 0
    inc hl
    ld a, (ix + W_Y + 1)
    ld (hl), a
    inc hl
    ld a, 10                        ; 2.5 pixels per step.
    call aim_speed
    ld a, SFX_ROPE
    jp play_sfx

update_rope:
    ld a, (ix + W_ROPE)
    or a
    ret z
    dec a
    jr nz, _holds
    ld b, 2
_step:
    push bc
    ld a, W_RX
    call ix_plus_a
    ld e, (ix + W_RVX)
    ld d, (ix + W_RVX + 1)
    call add_word
    inc hl
    ld e, (ix + W_RVY)
    ld d, (ix + W_RVY + 1)
    call add_word
    ld c, (ix + W_RX + 1)
    ld b, (ix + W_RY + 1)
    call solid
    pop bc
    jr nz, _hit
    djnz _step
    call rope_vector
    ld a, d
    call _too_long
    ld a, e
_too_long:
    bit 7, a
    jr z, _positive
    neg
_positive:
    cp ROPE_LENGTH
    ret c
    ld (ix + W_ROPE), ROPE_NONE
    ret
_hit:
    ld (ix + W_ROPE), ROPE_HOLDS
    ld a, SFX_HOOK
    jp play_sfx
_holds:
    ; The ground there may be gone.
    ld c, (ix + W_RX + 1)
    ld b, (ix + W_RY + 1)
    call solid
    jr z, _let_go
    call rope_vector
    jr nc, _pull
_let_go:
    ld (ix + W_ROPE), ROPE_NONE
    ret
_pull:
    ld a, W_VX
    call ix_plus_a
    ld a, d
    call _component
    ld a, e
_component:
    ; Pull like a spring, and slow down a little: speed += distance - speed / 32
    push de
    ld b, 0
    bit 7, a
    jr z, _right
    dec b
    add a, ROPE_SLACK
    jr nc, _far                     ; Still negative.
    xor a
    ld b, a
    jr _far
_right:
    sub ROPE_SLACK
    jr nc, _far
    xor a
_far:
    ld c, a
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    ld a, 5
    call shift_right
    ld a, c
    sub e
    ld c, a
    ld a, b
    sbc a, d
    ld b, a
    pop de
    ld a, c
    add a, e
    dec hl
    ld (hl), a
    inc hl
    ld a, b
    adc a, d
    ld (hl), a
    inc hl
    pop de
    ret

; D, E = distance from worm IX to the end of the rope, right and down.  Carry if it is too far
; for a byte.
rope_vector:
    ld a, (ix + W_RX + 1)
    sub (ix + W_X + 1)
    call _check
    ret c
    ld d, a
    ld a, (ix + W_RY + 1)
    sub (ix + W_Y + 1)
    call _check
    ld e, a
    ret
_check:
    ; Carry and bit 7 must be the same.
    ld l, a
    rra
    xor l
    rla
    ld a, l
    ret

; --- Shots -------------------------------------------------------------------

T_BULLET:           equ 1
T_ROCKET:           equ 2
T_GRENADE:          equ 3
T_SPLINTER:         equ 4
T_DEBRIS:           equ 5           ; Only for the eyes.

FUSE:               equ 110         ; Frames
DEBRIS_TIME:        equ 40
SPLINTERS:          equ 6
PLAYER_SAFE:        equ 6           ; Frames in which a shot cannot hit its owner.

; Gravity per step, for every type.
shot_gravity:
    db 0, 1, 0, 4, 4, 5

; IY = free shot, Z if there is one.  A piece of debris has to make room.  Changes AF, B, DE.
find_shot:
    ld iy, SHOTS
    ld de, S_SIZE
    ld b, SHOT_COUNT
_shot:
    ld a, (iy + S_TYPE)
    or a
    ret z
    add iy, de
    djnz _shot
    ld iy, SHOTS
    ld b, SHOT_COUNT
_debris:
    ld a, (iy + S_TYPE)
    cp T_DEBRIS
    ret z
    add iy, de
    djnz _debris
    ret                             ; NZ

; Put shot IY at row B, column C.
place_shot:
    ld (iy + S_X), $80
    ld (iy + S_X + 1), c
    ld (iy + S_Y), $80
    ld (iy + S_Y + 1), b
    ld (iy + S_TIMER), FUSE
    ld (iy + S_AGE), 0
    ld (iy + S_OWNER), 2            ; Nobody
    ret

; E pieces of type A fly away from row B, column C.  Keeps BC and IY.
throw_pieces:
    push iy
_piece:
    push af
    push de
    push bc
    ld l, a
    push hl
    call find_shot
    pop hl
    pop bc
    jr nz, _none
    ld (iy + S_TYPE), l
    call place_shot
    ld (iy + S_TIMER), DEBRIS_TIME
    call random
    ld l, a
    add a, a
    sbc a, a
    ld h, a                         ; -128 to 127
    add hl, hl
    ld (iy + S_VX), l
    ld (iy + S_VX + 1), h
    call random
    ld l, a
    ld h, -1                        ; -256 to -1, and half a pixel less often down.
    add hl, hl
    ld de, 160
    add hl, de
    ld (iy + S_VY), l
    ld (iy + S_VY + 1), h
    pop de
    pop af
    dec e
    jr nz, _piece
    pop iy
    ret
_none:
    pop de
    pop af
    pop iy
    ret

update_shots:
    ld iy, SHOTS
    ld b, SHOT_COUNT
_shot:
    push bc
    ld a, (iy + S_TYPE)
    or a
    call nz, update_shot
    pop bc
    ld de, S_SIZE
    add iy, de
    djnz _shot
    ret

update_shot:
    inc (iy + S_AGE)
    dec (iy + S_TIMER)
    jr nz, _flies
    cp T_GRENADE
    jp nz, remove_shot
    call shot_position
    jp burst
_flies:
    call step_shot
    ld a, (iy + S_TYPE)
    or a
    ret z

step_shot:
    ld hl, shot_gravity
    call add_hl_a
    ld e, (hl)
    ld d, 0
    push iy
    pop hl
    ld bc, S_VY
    add hl, bc
    call add_word
    ; New position
    ld a, (iy + S_X)
    add a, (iy + S_VX)
    ld l, a
    ld a, (iy + S_X + 1)
    adc a, (iy + S_VX + 1)
    ld c, a
    ld a, (iy + S_Y)
    add a, (iy + S_VY)
    ld h, a
    ld a, (iy + S_Y + 1)
    adc a, (iy + S_VY + 1)
    ld b, a
    push hl
    call solid
    pop hl
    jr nz, _hit
    ld (iy + S_X), l
    ld (iy + S_X + 1), c
    ld (iy + S_Y), h
    ld (iy + S_Y + 1), b
    ld a, (iy + S_TYPE)
    cp T_GRENADE
    ret z
    cp T_DEBRIS
    ret z
    jp hit_worms
_hit:
    ld a, (iy + S_TYPE)
    cp T_GRENADE
    jr z, bounce
    cp T_ROCKET
    jr z, burst
    cp T_DEBRIS
    jr z, remove_shot
    ; A bullet or a splinter makes a small hole.
    ld (iy + S_TYPE), 0
    ld a, SFX_HIT
    call play_sfx
    xor a
    jp crater

remove_shot:
    ld (iy + S_TYPE), 0
    ret

shot_position:
    ld b, (iy + S_Y + 1)
    ld c, (iy + S_X + 1)
    ret

; The grenade cannot move to row B, column C.  Find out which direction is blocked.
bounce:
    ld d, 0
    push bc
    ld b, (iy + S_Y + 1)
    call solid                      ; Only sideways
    pop bc
    jr z, _not_x
    inc d
    push iy
    pop hl
    ld a, S_VX
    call add_hl_a
    call _reverse
_not_x:
    ld c, (iy + S_X + 1)
    call solid                      ; Only down or up
    jr nz, _y
    ld a, d
    or a
    jr nz, _sound
    ; Only both together: a corner.
    push iy
    pop hl
    ld a, S_VX
    call add_hl_a
    call _reverse
_y:
    push iy
    pop hl
    ld a, S_VY
    call add_hl_a
    call _reverse
_sound:
    ; Quiet when it is slow.
    ld a, (iy + S_VY)
    add a, 60
    ld a, (iy + S_VY + 1)
    adc a, 0
    ret z
    ld a, SFX_BOUNCE
    jp play_sfx
_reverse:
    ; Word at HL = -HL / 2.  Keeps BC and DE.
    push de
    ld e, (hl)
    inc hl
    ld d, (hl)
    sra d
    rr e
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld (hl), a
    dec hl
    ld (hl), e
    pop de
    ret

; Shot IY explodes at row B, column C.
burst:
    ld a, (iy + S_TYPE)
    ld (iy + S_TYPE), 0
    cp T_GRENADE
    ld a, 4
    jp nz, explode
    ld a, T_SPLINTER
    ld e, SPLINTERS
    call throw_pieces
    ld a, 5
    jp explode

; Does shot IY hit a worm at row B, column C?
hit_worms:
    ld ix, worm1
    call _worm
    ld a, (iy + S_TYPE)
    or a
    ret z
    cp T_DEBRIS                     ; It has hit, and a piece of debris is there now.
    ret z
    ld ix, worm2
_worm:
    ld a, (ix + W_DEAD)
    or a
    ret nz
    ld a, (ix + W_NUMBER)
    cp (iy + S_OWNER)
    jr nz, _not_own
    ld a, (iy + S_AGE)
    cp PLAYER_SAFE
    ret c
_not_own:
    ld a, (ix + W_X + 1)
    sub c
    add a, 3
    cp 7
    ret nc
    ld a, (ix + W_Y + 1)
    sub b
    add a, 5
    cp 10
    ret nc
    ld a, (iy + S_TYPE)
    cp T_ROCKET
    jr z, burst
    ; Bullets and splinters also push.
    ld (iy + S_TYPE), 0
    push bc
    ld a, W_VX
    call ix_plus_a
    ld e, (iy + S_VX)
    ld d, (iy + S_VX + 1)
    ld a, 2
    call shift_right
    call add_word
    pop bc
    ld a, T_DEBRIS
    ld e, 2
    call throw_pieces
    ld a, SFX_HURT
    call play_sfx
    ld e, 7
    ; fall through

; Take E from the health of worm IX.  Keeps BC and IY.
hurt:
    ld a, (ix + W_HEALTH)
    sub e
    jr z, _dies
    jr c, _dies
    ld (ix + W_HEALTH), a
    ret
_dies:
    xor a
    ld (ix + W_HEALTH), a
    ld (ix + W_ROPE), a
    ld (ix + W_DEAD), DEAD_TIME
    push bc
    call other_worm
    ld de, W_KILLS
    add hl, de
    inc (hl)
    ld b, (ix + W_Y + 1)
    ld c, (ix + W_X + 1)
    ld a, T_DEBRIS
    ld e, 10
    call throw_pieces
    ld a, 4
    call add_flash
    ld a, SFX_DEATH
    call play_sfx
    pop bc
    ret

; --- Explosions --------------------------------------------------------------

; Explosion of size A (see circles) at row B, column C.  Changes IX, but not IY.
explode:
    push af
    call dig
    pop af
    push af
    call add_flash
    jr z, _flash
    ; Without a flash, which would remove the ground from the picture when it is erased.
    pop af
    push af
    call show_crater
_flash:
    pop af
    push af
    add a, a
    add a, a
    sub 9                           ; 7 frames for a rocket, 11 for a bomb.
    ld (shake), a
    ld a, SFX_BOOM
    call play_sfx
    ld a, T_DEBRIS
    ld e, 4
    call throw_pieces
    pop af
    call circle_data
    ld a, (hl)
    add a, 9
    ld d, a                         ; Everything within this distance is hurt.
    ld ix, worm1
    call _worm
    ld ix, worm2
_worm:
    ld a, (ix + W_DEAD)
    or a
    ret nz
    push de
    ; Distance: the larger one, and half of the smaller one.
    ld a, (ix + W_X + 1)
    sub c
    jr nc, _x
    neg
_x:
    ld h, a
    ld a, (ix + W_Y + 1)
    sub b
    jr nc, _y
    neg
_y:
    cp h
    jr c, _wide
    ld l, a
    ld a, h
    ld h, l
_wide:
    srl a
    add a, h
    jr c, _outside
    ld e, a
    ld a, d
    sub e
    jr c, _outside
    ld e, a
    add a, a
    add a, e
    ld e, a                         ; 3 for every pixel.
    push de
    ld a, W_VX
    call ix_plus_a
    ld a, (ix + W_X + 1)
    sub c
    call _push
    ld a, (ix + W_Y + 1)
    sub b
    sub 4                           ; Mostly up.
    call _push
    pop de
    call hurt
_outside:
    pop de
    ret
_push:
    ; Speed += 32 * A
    ld e, a
    add a, a
    sbc a, a
    ld d, a
    ex de, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    call add_word
    inc hl
    ret

; White flash of size A at row B, column C.  Keeps BC.  NZ if there are too many.
add_flash:
    ld e, a
    ld hl, flashes
    ld d, FLASH_COUNT
_flash:
    ld a, (hl)
    or a
    jr z, _free
    inc hl
    inc hl
    inc hl
    inc hl
    dec d
    jr nz, _flash
    inc d                           ; NZ
    ret
_free:
    inc e
    ld (hl), e
    inc hl
    ld (hl), 0
    inc hl
    ld (hl), b
    inc hl
    ld (hl), c
    xor a
    ret

; --- Drawing -----------------------------------------------------------------

draw_objects:
    call draw_flashes
    ld iy, SHOTS
    ld b, SHOT_COUNT
_shot:
    push bc
    ld a, (iy + S_TYPE)
    or a
    call nz, draw_shot
    pop bc
    ld de, S_SIZE
    add iy, de
    djnz _shot
    ld ix, worm1
    call draw_worm
    ld ix, worm2

draw_worm:
    ld a, (ix + W_DEAD)
    or a
    ret nz
    ld a, (ix + W_ROPE)
    or a
    call nz, draw_rope
    ; Crosshair
    ld a, 15 * 4
    call aim_point
    ld a, c
    cp 4
    jr c, _no_cross
    cp 252
    jr nc, _no_cross
    sub (ix + W_X + 1)
    add a, 16
    cp 33
    jr nc, _no_cross                ; Beyond the edge.
    ld a, b
    cp ARENA_TOP + 2
    jr c, _no_cross
    cp 253
    jr nc, _no_cross
    dec b
    dec c
    ld hl, gfx_cross1
    ld a, (ix + W_NUMBER)
    or a
    jr z, _cross
    ld hl, gfx_cross2
_cross:
    call draw_small
_no_cross:
    ; 2 players, 2 directions, 2 phases, with 40 bytes each.
    ld a, (ix + W_NUMBER)
    add a, a
    add a, (ix + W_LEFT)
    add a, a
    bit 2, (ix + W_STEP)
    jr z, _stands
    inc a
_stands:
    add a, a
    add a, a
    add a, a
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de                      ; * 40
    ld de, gfx_worms
    add hl, de
    ex de, hl
    ld a, (ix + W_Y + 1)
    sub 4
    ld b, a
    ld a, (ix + W_X + 1)
    sub 4
    ld c, a
    jp draw_big

; Dots in equal distances up to the end of the rope.
draw_rope:
    call rope_vector
    ret c
    ld b, (ix + W_X + 1)
    ld c, $80
    ld (rope_x), bc
    ld b, (ix + W_Y + 1)
    ld (rope_y), bc
    push de
    ld a, d
    ld de, 256 / ROPE_DOTS
    call multiply
    ld (rope_dx), hl
    pop de
    ld a, e
    ld de, 256 / ROPE_DOTS
    call multiply
    ld (rope_dy), hl
    ld b, ROPE_DOTS
_dot:
    push bc
    ld hl, (rope_x)
    ld de, (rope_dx)
    add hl, de
    ld (rope_x), hl
    ld c, h
    ld hl, (rope_y)
    ld de, (rope_dy)
    add hl, de
    ld (rope_y), hl
    ; The end may be in the border.
    ld a, h
    cp 254
    jr c, _not_below
    ld a, 254
_not_below:
    cp ARENA_TOP
    jr nc, _not_above
    ld a, ARENA_TOP
_not_above:
    ld b, a
    ld a, c
    cp 252
    jr c, _inside
    ld c, 252
_inside:
    ld hl, gfx_dot
    call draw_small
    pop bc
    djnz _dot
    ret

draw_shot:
    dec a
    add a, a
    ld hl, shot_shapes
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    call shot_position
    dec b
    ld a, c
    dec a
    cp 252
    jr c, _inside
    ld a, 252
_inside:
    ld c, a
    jp draw_small
shot_shapes:
    dw gfx_bullet, gfx_rocket, gfx_grenade, gfx_bullet, gfx_debris

draw_flashes:
    ld ix, flashes
    ld b, FLASH_COUNT
_flash:
    push bc
    ld a, (ix + F_SIZE)
    or a
    jr z, _next
    ld b, (ix + F_Y)
    ld c, (ix + F_X)
    dec a
    push af
    push bc
    call circle_area
    call cover
    pop bc
    pop af
    call white_circle
    ; Smaller after every other frame.
    inc (ix + F_PHASE)
    bit 0, (ix + F_PHASE)
    jr nz, _next
    dec (ix + F_SIZE)
_next:
    pop bc
    ld de, 4
    add ix, de
    djnz _flash
    ret

; --- Status line -------------------------------------------------------------
;
; For each player: kills, health, weapon, ammunition.  Bit 7 of a character means inverted.

draw_bar:
    ld ix, worm1
    ld de, bar
    call _player
    ld ix, worm2
    call _player
    ; Print what is different.
    ld de, bar
    ld hl, bar_shown
    ld bc, 0
_char:
    ld a, (de)
    cp (hl)
    jr z, _same
    ld (hl), a
    push af
    rlca
    sbc a, a
    ld (text_xor), a
    pop af
    and $7F
    call print_char
    dec c
_same:
    inc de
    inc hl
    inc c
    ld a, c
    cp 32
    jr nz, _char
    xor a
    ld (text_xor), a
    ret
_player:
    ld a, (ix + W_KILLS)
    push de
    call two_digits
    pop hl
    set 7, (hl)
    inc hl
    set 7, (hl)
    inc de
    ld a, (ix + W_HEALTH)
    call three_digits
    inc de
    ld a, (ix + W_WEAPON)
    add a, a
    ld c, a
    add a, a
    add a, c
    ld hl, weapon_names
    call add_hl_a
    ld bc, NAME_SIZE
    ldir
    inc de
    ld a, (ix + W_WEAPON)
    add a, W_AMMO
    call ix_plus_a
    ld a, (hl)
    or a
    jr nz, two_digits
    ld a, '-'                       ; Reloads
    ld (de), a
    inc de
    ld (de), a
    inc de
    ret
two_digits:
    ; Right-aligned
    ld c, ' '
    jr last_two_digits
three_digits:
    ld c, ' '
    ld b, 100
    call one_digit
last_two_digits:
    ld b, 10
    call one_digit
    add a, '0'
    ld (de), a
    inc de
    ret
one_digit:
    ld l, -1
_count:
    inc l
    sub b
    jr nc, _count
    add a, b
    ld h, a
    ld a, l
    or a
    jr z, _zero
    ld c, '0'                       ; Zeros are visible from now on.
_zero:
    add a, c
    ld (de), a
    inc de
    ld a, h
    ret

; Show all of it again.
reset_bar:
    ld hl, bar_shown
    ld b, 32
_char:
    ld (hl), 0
    inc hl
    djnz _char
    ld hl, bar
    ld b, 32
_space:
    ld (hl), ' '
    inc hl
    djnz _space
    ret
