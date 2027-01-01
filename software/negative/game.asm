; --- Arena -------------------------------------------------------------------

ISLANDS:            equ 4

; Make a new arena, and draw it.  The upper half is white with black hills and islands, and the
; lower half is the same, turned by 180 degrees and inverted.  So it is fair, and exactly half
; of it is white.
new_arena:
    ld hl, rects
    ld (rects_next), hl
    call clear_objects
    ld a, $FF
    ld (space), a
    ld hl, GROUND + ARENA_TOP * 32
    ld de, GROUND + ARENA_TOP * 32 + 1
    ld bc, 32 * ARENA_ROWS / 2 - 1
    ld (hl), a
    ldir
    ; The height of the ground wanders.  Where it is negative, the hill is at the opposite
    ; column, because there the lower half has a valley.
    ld c, 0                         ; Column
    ld de, 0                        ; Height, and its change per column, 64 = 1.
    ld b, d                         ; Fraction of the height.
_column:
    ld a, c
    and 7
    jr nz, _same_slope
    ; A new slope, and not too far up or down.
    call random
    and $7F
    sub $40
    ld e, a
    ld a, d
    add a, 44
    jp m, _up
    ld a, d
    sub 44
    jp m, _same_slope
    ld a, e
    or a
    jp m, _same_slope
    jr _turn
_up:
    ld a, e
    or a
    jp p, _same_slope
_turn:
    neg
    ld e, a
_same_slope:
    ; DB = DB + 4 * E
    ld a, e
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    ld a, b
    add a, l
    ld b, a
    ld a, d
    adc a, h
    ld d, a
    push bc
    push de
    bit 7, a
    jr z, _hill
    neg
    ld d, a
    ld a, c
    cpl
    ld c, a
_hill:
    ; Low in the middle of the screen, where both halves meet.
    ld a, c
    bit 7, a
    jr z, _left
    cpl
_left:
    cpl
    and $7F                         ; Distance from there.
    cp d
    jr nc, _not_lower
    ld d, a
_not_lower:
    ld a, d
    or a
    jr z, _flat
    ld b, MIDDLE - 1
_pixel:
    call black_pixel
    dec b
    dec d
    jr nz, _pixel
_flat:
    pop de
    pop bc
    inc c
    bit 7, c
    jr z, _column
    ; Islands
    xor a
    ld (space), a
    ld b, ISLANDS
_island:
    push bc
    ld a, 200
    call random_below
    add a, 20
    ld c, a
    ld a, 64
    call random_below
    add a, ARENA_TOP + 26
    ld b, a
    ld e, 4
_disc:
    push de
    call random
    and 1
    inc a                           ; Radius 5 or 7
    ld l, 0
    call disc
    call random
    and 7
    add a, 4
    add a, c
    ld c, a
    call random
    and 3
    dec a
    add a, b
    ld b, a
    pop de
    dec e
    jr nz, _disc
    pop bc
    djnz _island
    ; The lower half.
    ld hl, GROUND + ARENA_TOP * 32
    ld de, GROUND + $1FFF
    ld bc, 32 * ARENA_ROWS / 2
_byte:
    push bc
    ld a, (hl)
    cpl
    ld b, 8
_mirror:
    rra
    rl c
    djnz _mirror
    ld a, c
    ld (de), a
    pop bc
    inc hl
    dec de
    dec bc
    ld a, b
    or c
    jr nz, _byte
    ld hl, 128 * ARENA_ROWS
    ld (white), hl
    ; The line below the status line can be seen next to both colours.
    ld hl, GROUND + 8 * 32
    ld b, 32
_line:
    ld (hl), 0
    set 5, l
    ld (hl), $FF
    res 5, l
    inc l
    djnz _line
show_arena:
    ld bc, 8 * 256
    ld de, 248 * 256 + 32
    call restore_area
    jp mark_area

; Remove the pixel at row B, column C.  Keeps BC and DE.
black_pixel:
    push bc
    push de
    ld a, c
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld e, (hl)
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    set 5, h
    ld a, e
    cpl
    and (hl)
    ld (hl), a
    pop de
    pop bc
    ret

; No shots and no flashes.
clear_objects:
    ld hl, SHOTS
    ld de, SHOTS + 1
    ld bc, $00FF
    ld (hl), 0
    ldir
    ld hl, flashes
    ld b, F_STRUCT * FLASH_COUNT
_flash:
    ld (hl), 0
    inc hl
    djnz _flash
    ret

; --- Players -----------------------------------------------------------------

GRAVITY:            equ 14
WALK_ACCEL:         equ 52
AIR_ACCEL:          equ 24
WALK_SPEED:         equ 300
JUMP_SPEED:         equ 520
MAX_SPEED:          equ 4           ; Pixels per frame.
HEALTH:             equ 3
DEAD_TIME:          equ 110
SAFE_TIME:          equ 60
HURT_SPEED:         equ 320

; Shots get larger when the player waits: frames since the last shot.
REST_1:             equ 11
REST_2:             equ 30
REST_3:             equ 60

; Sizes of circles, see tools/gfx.py.
C_SPAWN:            equ 3
C_SHOT_1:           equ 2
C_DEATH:            equ 5
C_BULB:             equ 6

; Directions for the buttons right, left, down and up.
NO_AIM:             equ 8
button_aims:
    db NO_AIM, 6, 2, NO_AIM, 0, 7, 1, 0, 4, 5, 3, 4, NO_AIM, 6, 2, NO_AIM
; The other way around.
aim_buttons:
    db $04, $06, $02, $0A, $08, $09, $01, $05
; Distance of the mark from the player, for every direction: right, down.
aim_steps:
    db 0, -12, 9, -9, 12, 0, 9, 9, 0, 12, -9, 9, -12, 0, -9, -9
SHOT_SPEED:         equ 640
SHOT_SPEED_2:       equ 452         ; The same, divided by the square root of 2.
aim_speeds:
    dw 0, -SHOT_SPEED
    dw SHOT_SPEED_2, -SHOT_SPEED_2
    dw SHOT_SPEED, 0
    dw SHOT_SPEED_2, SHOT_SPEED_2
    dw 0, SHOT_SPEED
    dw -SHOT_SPEED_2, SHOT_SPEED_2
    dw -SHOT_SPEED, 0
    dw -SHOT_SPEED_2, -SHOT_SPEED_2

; Forget everything about the players.
reset_players:
    ld hl, player1
    ld de, player1 + 1
    ld bc, 2 * P_SIZE - 1
    ld (hl), 0
    ldir
    ld ix, player1
    ld (ix + P_SPACE), $FF
    ld (ix + P_DOWN), 1
    ld ix, player2
    ld (ix + P_NUMBER), 1
    ld (ix + P_DOWN), -1
    ld (ix + P_PROBE), 4            ; The opposite direction.
    ret

; Both players are new, on opposite sides.
start_players:
    call reset_players
    ld ix, player1
    ld a, (ix + P_SPACE)
    ld bc, 28 * 256 + 40
    call _start
    ld ix, player2
    xor a
    ld bc, 256 * (265 - 28) + 255 - 40
_start:
    ld (space), a
    jr open_space

; Put player IX in a random place, away from the other one.
spawn:
    ld e, 20
_again:
    ld a, 236
    call random_below
    add a, 10
    ld c, a
    ld a, 228
    call random_below
    add a, 18
    ld b, a
    push de
    call enemy_distance
    pop de
    cp 70
    jr c, _again
    call body_fits
    jr z, place_player
    dec e
    jr nz, _again
    ; There is not much space left, so make some.
open_space:
    ld a, C_SPAWN
    push af
    call paint
    pop af
    call show_circle
place_player:
    ld (ix + P_X), 0
    ld (ix + P_X + 1), c
    ld (ix + P_Y), 0
    ld (ix + P_Y + 1), b
    xor a
    ld (ix + P_VX), a
    ld (ix + P_VX + 1), a
    ld (ix + P_VY), a
    ld (ix + P_VY + 1), a
    ld (ix + P_DEAD), a
    ld (ix + P_BULB), a
    ld (ix + P_REST), a
    ld (ix + P_STEP), a
    ld (ix + P_HEALTH), HEALTH
    ld (ix + P_SAFE), SAFE_TIME
    ; Look to the middle.
    ld a, c
    rlca
    and 1
    ld (ix + P_LEFT), a
    ret

; IY = the other player.  Keeps everything except for AF.
other_player:
    ld iy, player2
    ld a, (ix + P_NUMBER)
    or a
    ret z
    ld iy, player1
    ret

; A = distance from row B, column C to the other player, up to 255.  Changes AF, D and IY.
enemy_distance:
    call other_player
    ld a, (iy + P_X + 1)
    sub c
    jr nc, _x
    neg
_x:
    ld d, a
    ld a, (iy + P_Y + 1)
    sub b
    jr nc, _y
    neg
_y:
    add a, d
    ret nc
    ld a, 255
    ret

update_players:
    xor a
    ld (blasted), a
    ; They take turns in being the first one.
    ld a, (blink)
    rra
    jr c, _night_first
    ld ix, player1
    call update_player
    ld ix, player2
    jr update_player
_night_first:
    ld ix, player2
    call update_player
    ld ix, player1
update_player:
    ld a, (ix + P_SPACE)
    ld (space), a
    ld a, (ix + P_DEAD)
    or a
    jr z, _alive
    dec (ix + P_DEAD)
    jr z, _back
    ; The body turns into a large circle of the other colour, one frame after the hit.
    ld a, (ix + P_DEAD)
    cp DEAD_TIME - 1
    ret nz
    ld a, (space)
    cpl
    ld (space), a
    call position
    ld e, 10
    call throw_dust
    ld e, C_DEATH
    jp explode
_back:
    call spawn
    ld a, SFX_SPAWN
    jp play_sfx
_alive:
    ld a, (ix + P_CPU)
    or a
    jr nz, _computer
    ld hl, inputs
    ld a, (ix + P_NUMBER)
    call add_hl_a
    ld a, (hl)
    inc hl
    inc hl
    ld b, (hl)
    jr _input
_computer:
    call think
_input:
    ld (ix + P_INPUT), a
    ld (ix + P_PRESSED), b
    ld a, (ix + P_SAFE)
    or a
    jr z, _not_safe
    dec (ix + P_SAFE)
_not_safe:
    inc (ix + P_REST)
    jr nz, _rest
    dec (ix + P_REST)
_rest:
    call position
    ld a, b
    add a, (ix + P_DOWN)
    ld b, a
    call body_fits
    ld (ix + P_GROUNDED), a         ; Not 0 if there is something below.
    call walk
    bit BTN_B, (ix + P_PRESSED)
    call nz, jump
    bit BTN_A, (ix + P_INPUT)
    call nz, fire
    call fall
    call limit_speed
    call move_sideways
    jp move_down

; B, C = row and column of player IX.
position:
    ld b, (ix + P_Y + 1)
    ld c, (ix + P_X + 1)
    ret

; Aim and walk.
walk:
    ld l, (ix + P_VX)
    ld h, (ix + P_VX + 1)
    ld bc, AIR_ACCEL
    ld a, (ix + P_GROUNDED)
    or a
    jr z, _in_air
    ld bc, WALK_ACCEL
_in_air:
    bit BTN_LEFT, (ix + P_INPUT)
    jr nz, _left
    bit BTN_RIGHT, (ix + P_INPUT)
    jr nz, _right
    ld (ix + P_STEP), 0
    ; Friction, less in the air.
    ld d, h
    ld e, l
    or a
    ld a, 2
    jr nz, _shift
    ld a, 4
_shift:
    sra d
    rr e
    dec a
    jr nz, _shift
    or a
    sbc hl, de
    jr _set
_left:
    ld (ix + P_LEFT), 1
    inc (ix + P_STEP)
    ld de, WALK_SPEED
    add hl, de
    bit 7, h
    jr nz, _aim                     ; Already faster.
    or a
    sbc hl, de
    or a
    sbc hl, bc
    jr _set
_right:
    ld (ix + P_LEFT), 0
    inc (ix + P_STEP)
    ld de, -WALK_SPEED
    add hl, de
    bit 7, h
    jr z, _aim
    or a
    sbc hl, de
    add hl, bc
_set:
    ld (ix + P_VX), l
    ld (ix + P_VX + 1), h
_aim:
    ld a, (ix + P_INPUT)
    and $0F
    ld hl, button_aims
    call add_hl_a
    ld a, (hl)
    cp NO_AIM
    jr nz, _aimed
    ; Straight ahead
    ld a, (ix + P_LEFT)
    add a, a
    add a, a
    add a, 2
_aimed:
    ld (ix + P_AIM), a
    ret

; Jump from the ground, or from a wall.  So nobody has to stay in a hole.
jump:
    ld a, (ix + P_GROUNDED)
    or a
    jr nz, _jump
    call position
    dec c
    call body_fits
    jr nz, _jump
    inc c
    inc c
    call body_fits
    ret z
_jump:
    ld hl, -JUMP_SPEED
    ld (ix + P_VY), l
    ld (ix + P_VY + 1), h
    ld (ix + P_GROUNDED), 0
    ld a, SFX_JUMP
    jp play_sfx

; A = the kind of shot that player IX has now, 0 = none.
loaded_shot:
    ld a, (ix + P_REST)
    cp REST_1
    jr c, _none
    ld l, a
    ld a, (ix + P_BULB)
    or a
    ld a, T_BULB
    ret nz
    ld a, l
    cp REST_2
    ld a, T_SHOT_1
    ret c
    ld a, l
    cp REST_3
    ld a, T_SHOT_2
    ret c
    ld a, T_SHOT_3
    ret
_none:
    xor a
    ret

; Shoot.  The shot starts in the body, so it also opens a wall right in front.
fire:
    call loaded_shot
    or a
    ret z
    ld e, a
    push de
    call find_shot
    pop de
    ret nz
    ld (ix + P_REST), 0
    ld (iy + S_TYPE), e
    ld a, e
    cp T_BULB
    jr nz, _no_bulb
    ld (ix + P_BULB), 0
_no_bulb:
    add a, SFX_SHOT_1 - T_SHOT_1
    call play_sfx
    call position
    call place_shot
    ld a, (ix + P_AIM)
    add a, a
    add a, a
    ld hl, aim_speeds
    call add_hl_a
    push iy
    pop de
    ld a, S_VX
    add a, e
    ld e, a
    ld bc, 4
    ldir
    ret

; Gravity
fall:
    ld a, (ix + P_GROUNDED)
    or a
    jr z, _falls
    bit 7, (ix + P_VY + 1)
    ret nz
    xor a
    ld (ix + P_VY), a
    ld (ix + P_VY + 1), a
    ret
_falls:
    ld a, P_VY
    call ix_plus_a
    ld de, GRAVITY
    jp add_word

limit_speed:
    ld a, P_VX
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

; Move player IX by one pixel after the other.  It climbs up to 3 pixels.
move_sideways:
    ld a, (ix + P_X)
    add a, (ix + P_VX)
    ld (ix + P_X), a
    ld a, (ix + P_X + 1)
    adc a, (ix + P_VX + 1)
    sub (ix + P_X + 1)
    ret z
    ld e, 1
    jp p, _steps
    neg
    ld e, -1
_steps:
    ld d, a
_step:
    call position
    ld a, c
    add a, e
    ld c, a
    call body_fits
    jr z, _move
    call _climb
    jr z, _move
    call _climb
    jr z, _move
    call _climb
    jr z, _move
    xor a
    ld (ix + P_VX), a
    ld (ix + P_VX + 1), a
    ret
_climb:
    ld a, b
    sub (ix + P_DOWN)
    ld b, a
    jp body_fits
_move:
    ld (ix + P_X + 1), c
    ld (ix + P_Y + 1), b
    dec d
    jr nz, _step
    ret

; Z if a player with this (space) has room at column C and row B, or up to 3 pixels away from the
; feet.  Keeps BC and DE.
body_climbs:
    push bc
    push de
    ld a, (space)
    and 2
    dec a
    ld d, a                         ; 1 or -1
    ld e, 4
_try:
    call body_fits
    jr z, _done
    ld a, b
    sub d
    ld b, a
    dec e
    jr nz, _try
    inc e                           ; NZ
_done:
    pop de
    pop bc
    ret

; P_Y has the fraction of the movement towards the feet.
move_down:
    ld a, (ix + P_Y)
    add a, (ix + P_VY)
    ld (ix + P_Y), a
    ld a, (ix + P_VY + 1)
    adc a, 0
    ret z
    ld e, (ix + P_DOWN)
    ld d, a
    or a
    jp p, _step
    neg
    ld d, a
    xor a
    sub e
    ld e, a
_step:
    call position
    ld a, b
    add a, e
    ld b, a
    call body_fits
    jr z, _move
    xor a
    ld (ix + P_Y), a
    ld (ix + P_VY), a
    ld (ix + P_VY + 1), a
    ret
_move:
    ld (ix + P_Y + 1), b
    dec d
    jr nz, _step
    ret

; --- Shots -------------------------------------------------------------------

T_SHOT_1:           equ 1           ; Three sizes.
T_SHOT_2:           equ 2
T_SHOT_3:           equ 3
T_BULB:             equ 4
T_DUST:             equ 5           ; Only for the eyes.

DUST_TIME:          equ 16

; IY = free shot, Z if there is one.  A piece of dust has to make room.  Changes AF, B, DE.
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
_dust:
    ld a, (iy + S_TYPE)
    cp T_DUST
    ret z
    add iy, de
    djnz _dust
    ret                             ; NZ

; Put shot IY at row B, column C.
place_shot:
    ld (iy + S_X), $80
    ld (iy + S_X + 1), c
    ld (iy + S_Y), $80
    ld (iy + S_Y + 1), b
    ld (iy + S_TIMER), DUST_TIME
    ld a, (space)
    ld (iy + S_SPACE), a
    ret

; E pieces of dust fly away from row B, column C.  Keeps BC and IY.
throw_dust:
    push iy
_piece:
    push de
    push bc
    call find_shot
    pop bc
    jr nz, _none
    ld (iy + S_TYPE), T_DUST
    call place_shot
    call _speed
    ld (iy + S_VX), l
    ld (iy + S_VX + 1), h
    call _speed
    ld (iy + S_VY), l
    ld (iy + S_VY + 1), h
    pop de
    dec e
    jr nz, _piece
    pop iy
    ret
_none:
    pop de
    pop iy
    ret
_speed:
    call random
    ld l, a
    add a, a
    sbc a, a
    ld h, a                         ; -128 to 127
    add hl, hl
    add hl, hl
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
    cp T_DUST
    jr nz, _flies
    dec (iy + S_TIMER)
    jr z, _remove
    call step_shot
    ret nc
_remove:
    ld (iy + S_TYPE), 0
    ret
_flies:
    ; Only one shot can explode in every frame, because it takes long.  The others wait.
    ld a, (blasted)
    or a
    ret nz
    ld a, (iy + S_SPACE)
    ld (space), a
    call _step
    ld a, (iy + S_TYPE)
    or a
    ret z
_step:
    call step_shot
    jr c, _explode
    call solid
    jr nz, _ground
    ; Right in front of the player, it also digs where only the body does not fit.  Otherwise
    ; it would fly through a tunnel that is too low.
    ld a, (iy + S_VY)
    or (iy + S_VY + 1)
    ret nz
    dec (iy + S_TIMER)
    ld a, (iy + S_TIMER)
    cp DUST_TIME - 4
    ret c
    call body_climbs
    ret z
_ground:
    ; One more step into the ground.
    call step_shot
_explode:
    ld a, (iy + S_TYPE)
    ld (iy + S_TYPE), 0
    cp T_BULB
    ld e, C_BULB
    jr z, explode
    add a, C_SHOT_1 - T_SHOT_1
    ld e, a

; Everything within circle E around row B, column C becomes (space).  The other player may be
; there: then the body does not fit any more.
explode:
    ld a, 1
    ld (blasted), a
    push iy
    push ix
    push de
    ld a, e
    call paint
    pop de
    ld a, e
    add a, SFX_BOOM_1 - C_SHOT_1
    call play_sfx
    call add_flash
    ; The flash covers all of the circle, and when it is erased, the new ground is there.
    ld a, e
    call nz, show_circle
    ld e, 3
    call throw_dust
    ld ix, player1
    ld a, (space)
    inc a
    jr nz, _victim
    ld ix, player2
_victim:
    ld a, (ix + P_DEAD)
    or a
    jr nz, _done
    ld a, (space)
    push af
    cpl
    ld (space), a
    push bc
    call position
    call body_fits
    pop de
    jr z, _missed
    push de
    call paint_body
    pop de
    call hurt
_missed:
    pop af
    ld (space), a
_done:
    pop ix
    pop iy
    ret

; Player IX at row B, column C was hit from row D, column E.
hurt:
    ld a, (ix + P_SAFE)
    or a
    ret nz
    dec (ix + P_HEALTH)
    jr z, _dies
    ld (ix + P_SAFE), SAFE_TIME
    ld hl, HURT_SPEED
    ld a, c
    cp e
    jr nc, _right
    ld hl, -HURT_SPEED
_right:
    ld (ix + P_VX), l
    ld (ix + P_VX + 1), h
    ld hl, -HURT_SPEED
    ld (ix + P_VY), l
    ld (ix + P_VY + 1), h
    ld a, SFX_HURT
    jp play_sfx
_dies:
    ld (ix + P_DEAD), DEAD_TIME
    ret

; Move shot IY by one step.  B, C = new row and column, or the old ones with carry if that is
; outside of the arena.
step_shot:
    ld a, (iy + S_X)
    add a, (iy + S_VX)
    ld l, a
    ld a, (iy + S_X + 1)
    adc a, (iy + S_VX + 1)
    ld c, a
    ; The carry is the same as the sign, except when it crosses the edge.
    sbc a, a
    xor (iy + S_VX + 1)
    jp m, _outside
    ld a, (iy + S_Y)
    add a, (iy + S_VY)
    ld h, a
    ld a, (iy + S_Y + 1)
    adc a, (iy + S_VY + 1)
    ld b, a
    cp ARENA_TOP
    jr c, _outside
    ld (iy + S_X), l
    ld (iy + S_X + 1), c
    ld (iy + S_Y), h
    ld (iy + S_Y + 1), b
    or a
    ret
_outside:
    ld b, (iy + S_Y + 1)
    ld c, (iy + S_X + 1)
    scf
    ret

; Grey disc of size E at row B, column C.  Keeps BC and E.  NZ if there are too many.
add_flash:
    ld hl, flashes
    ld d, FLASH_COUNT
_flash:
    ld a, (hl)
    or a
    jr z, _free
    inc hl
    inc hl
    inc hl
    dec d
    jr nz, _flash
    inc d
    ret
_free:
    ld a, e
    inc a
    ld (hl), a
    inc hl
    ld (hl), b
    inc hl
    ld (hl), c
    xor a
    ret

; --- Flashbulb ---------------------------------------------------------------

BULB_FIRST:         equ 400         ; Frames until there is one,
BULB_TIME:          equ 700         ; and until the next one.

update_bulb:
    ld a, (bulb)
    or a
    jr nz, _there
    ld hl, (bulb_time)
    dec hl
    ld (bulb_time), hl
    ld a, h
    or l
    ret nz
    inc a
    ld (bulb), a
    ld a, 160
    call random_below
    add a, 48
    ld (bulb_x), a
    ld a, 160
    call random_below
    add a, 53
    ld (bulb_y), a
    ld a, SFX_BULB
    jp play_sfx
_there:
    ld ix, player1
    call _player
    ld ix, player2
_player:
    ld a, (ix + P_DEAD)
    or a
    ret nz
    ld a, (bulb_x)
    sub (ix + P_X + 1)
    add a, 8
    cp 17
    ret nc
    ld a, (bulb_y)
    sub (ix + P_Y + 1)
    add a, 10
    cp 21
    ret nc
    ld a, (bulb)
    or a
    ret z                           ; Both at the same time.
    xor a
    ld (bulb), a
    ld (ix + P_BULB), 1
    ld hl, BULB_TIME
    ld (bulb_time), hl
    ld a, SFX_TAKE
    jp play_sfx

; --- Drawing -----------------------------------------------------------------

draw_objects:
    call draw_flashes
    ld a, (bulb)
    or a
    jr z, _no_bulb
    ld a, (blink)
    and $18
    jr z, _no_bulb
    ld hl, gfx_bulb
    ld bc, (bulb_y)                 ; C = row, B = column.
    ld a, c
    ld c, b
    ld b, a
    call draw_mark
_no_bulb:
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
draw_players:
    ld ix, player1
    call draw_player
    ld ix, player2

draw_player:
    ld a, (ix + P_DEAD)
    or a
    ret nz
    ; It flickers after a hit.
    bit 2, (ix + P_SAFE)
    ret nz
    ; 2 directions, and 4 phases: stands, walks, in the air.
    ld a, 3
    ld b, (ix + P_GROUNDED)
    inc b
    dec b
    jr z, _phase
    xor a
    ld b, (ix + P_STEP)
    inc b
    dec b
    jr z, _phase
    bit 2, b
    ld a, 1
    jr z, _phase
    inc a
_phase:
    bit 0, (ix + P_LEFT)
    jr z, _right
    add a, 4
_right:
    push af
    call position
    ld a, b
    sub 6
    ld b, a
    ld a, c
    sub 4
    ld c, a
    ld a, (ix + P_SPACE)
    ld (space), a
    pop af
    call draw_figure
    ; The mark shows the direction, and the size of the next shot.
    call loaded_shot
    or a
    ret z
    add a, a
    ld hl, aim_marks - 2
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    ld a, (ix + P_AIM)
    add a, a
    ld hl, aim_steps
    call add_hl_a
    call position
    ld a, c
    add a, (hl)
    ld c, a
    inc hl
    ld a, b
    add a, (hl)
    ld b, a
    pop hl
    ; Not beyond the edge.
    ld a, b
    cp ARENA_TOP
    ret c
    ld a, c
    sub (ix + P_X + 1)
    add a, 12
    cp 25
    ret nc
    ld a, b
    sub (ix + P_Y + 1)
    add a, 12
    cp 25
    ret nc

; Draw the shape at HL with its centre at row B, column C.  It moves away from the edges.  Half of
; the width comes first, and then the shape for draw_small.
draw_mark:
    ld a, c
    sub (hl)
    jr nc, _not_left
    xor a
_not_left:
    cp 248
    jr c, _not_right
    ld a, 247
_not_right:
    ld c, a
    inc hl
    ld a, (hl)
    srl a
    ld d, a
    ld a, b
    sub d
    jr c, _top
    cp ARENA_TOP
    jr nc, _not_top
_top:
    ld a, ARENA_TOP
_not_top:
    ld b, a
    xor a
    sub (hl)
    cp b
    jr nc, _not_bottom
    ld b, a
_not_bottom:
    jp draw_small

aim_marks:
    dw gfx_aim1, gfx_aim2, gfx_aim3, gfx_aim4
shot_shapes:
    dw gfx_shot1, gfx_shot2, gfx_shot3, gfx_bulb, gfx_dust

draw_shot:
    dec a
    add a, a
    ld hl, shot_shapes
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld b, (iy + S_Y + 1)
    ld c, (iy + S_X + 1)
    jr draw_mark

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
    call grey_disc
    dec (ix + F_SIZE)               ; Smaller in the next frame.
_next:
    pop bc
    ld de, F_STRUCT
    add ix, de
    djnz _flash
    ret

; --- Status line -------------------------------------------------------------
;
; The white part is as wide as the part of the arena that is white.  For each player, there are
; the share in percent, a figure for every hit that is left, and the flashbulb.

draw_bar:
    ; A / ARENA_ROWS = column where the white part ends.
    ld hl, (white)
    ld de, ARENA_ROWS
    ld bc, $10FF                    ; 256 columns do not fit in a byte.
    ld a, h
    cp ARENA_ROWS
    jr nc, _edge
    xor a
_divide:
    add hl, hl
    rla
    jr c, _subtract
    cp e
    jr c, _zero
_subtract:
    sub e
    inc l
_zero:
    djnz _divide
    ld c, l
_edge:
    ld a, c
    ld (bar_edge), a
    call percent
    ld de, bar + 4
    call two_digits
    ld a, 100
    sub b
    ld de, bar + 23
    call two_digits
    ; Figures
    ld ix, player1
    ld hl, bar + 8
    call _player
    ld ix, player2
    ld hl, bar + 18
    call _player
    ; Time
    ld a, (time_left)
    ld e, -1
_minute:
    inc e
    sub 60
    jr nc, _minute
    add a, 60
    push af
    ld a, e
    add a, '0'
    ld (bar + 13), a
    pop af
    ld de, bar + 15
    ld c, '0'
    call last_two_digits
    ; Background
    ld a, (bar_edge)
    ld hl, bar + 32
    ld b, 32
_background:
    cp 8
    jr c, _partial
    ld (hl), $FF
    sub 8
    jr _next
_partial:
    push hl
    add a, bits
    ld l, a
    ld h, 0
    ld a, (hl)
    dec a                           ; 0 if nothing is left.
    pop hl
    ld (hl), a
    xor a
_next:
    inc hl
    djnz _background
    ; Print what is different.
    ld de, bar
    ld hl, bar_shown
    ld b, 64
_compare:
    ld a, (de)
    cp (hl)
    call nz, _print
    inc de
    inc hl
    djnz _compare
    ret
_print:
    ld (hl), a
    push bc
    push de
    push hl
    ld a, 64
    sub b
    and 31
    ld c, a                         ; Column
    ld b, 0
    ld hl, bar + 32
    add hl, bc
    ld a, (hl)
    ld (text_xor), a
    ld hl, bar
    add hl, bc
    ld a, (hl)
    call print_char
    xor a
    ld (text_xor), a
    pop hl
    pop de
    pop bc
    ret
_player:
    ld b, 3
    ld c, (ix + P_HEALTH)
_figure:
    ld (hl), ' '
    dec c
    jp m, _gone
    ld (hl), '*'
_gone:
    inc hl
    djnz _figure
    ld (hl), ' '
    ld a, (ix + P_BULB)
    or a
    ret z
    ld (hl), '&'
    ret

; A and B = white part of the arena in percent.  One percent is 630 pixels.
percent:
    ld hl, (white)
    ld de, 315
    add hl, de
    ld de, 630
    ld b, -1
    or a
_count:
    inc b
    sbc hl, de
    jr nc, _count
    ld a, b
    ret

; Write A to DE - 1, right-aligned with 3 characters, up to 100.  Keeps B.
two_digits:
    ld c, ' '
    ld h, a
    dec de
    ld a, c
    ld (de), a
    ld a, h
    sub 100
    jr nz, _below
    ld h, a
    ld a, '1'
    ld (de), a
    ld c, '0'
_below:
    inc de
    ld a, h
last_two_digits:
    ld l, -1
_count:
    inc l
    sub 10
    jr nc, _count
    add a, 10 + '0'
    ld h, a
    ld a, l
    or a
    jr z, _zero
    ld c, '0'
_zero:
    add a, c
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ret

; Show all of it again.
reset_bar:
    ld hl, bar_shown
    ld b, 64
_char:
    ld (hl), 0
    inc hl
    djnz _char
    ld hl, bar_text
    ld de, bar
    ld bc, 32
    ldir
    ret
bar_text:
    ;   01234567890123456789012345678901
    db "DAY   %       :          % NIGHT"
