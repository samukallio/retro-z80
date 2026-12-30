; --- Player ------------------------------------------------------------------

init_player:
    ld ix, PLAYER
    ld (ix+O_TYPE), 1
    ld (ix+O_X), 120
    ld (ix+O_Y), 24
    ld (ix+O_SPR), SPR_BOB_FALL
    ld a, (ammo_max)
    ld (ammo), a
    xor a
    ld (combo), a
    ld (grounded), a
    ld (jump_buffer), a
    ld (cooldown), a
    ld (hurt_timer), a
    ld (shake), a
    ld (freeze), a
    ld (firing), a
    ret

; Move HL towards DE by BC.
approach:
    or a
    sbc hl, de
    jr z, _done
    bit 7, h
    jr nz, _below
    or a
    sbc hl, bc
    jr nc, _done
    ld hl, 0
    jr _done
_below:
    add hl, bc
    jr nc, _done
    ld hl, 0
_done:
    add hl, de
    ret

update_player:
    ld ix, PLAYER
    ld hl, hurt_timer
    call count_down
    ld hl, cooldown
    call count_down
    ld hl, grounded
    call count_down
    ld hl, jump_buffer
    call count_down

    ; Horizontal speed.
    ld a, (input_state)
    ld de, 0
    bit BTN_LEFT, a
    jr z, _not_left
    ld de, -RUN_SPEED
    ld a, FLIP
    ld (facing), a
    jr _steer
_not_left:
    bit BTN_RIGHT, a
    jr z, _steer
    ld de, RUN_SPEED
    xor a
    ld (facing), a
_steer:
    ld l, (ix+O_VX)
    ld h, (ix+O_VX+1)
    ld bc, 72
    call approach
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h

    ; Move, and stop at walls.
    ex de, hl
    ld l, (ix+O_XF)
    ld h, (ix+O_X)
    add hl, de
    ld (ix+O_XF), l
    bit 7, d
    ld a, h
    jr nz, _wall_left
    add a, 12
    ld b, a
    call _wall_at
    jr z, _no_wall
    ld a, b
    and $F0
    sub 13
    jr _stop
_wall_left:
    add a, 3
    ld b, a
    call _wall_at
    jr z, _no_wall
    ld a, b
    and $F0
    add a, 13
_stop:
    ld h, a
    xor a
    ld (ix+O_VX), a
    ld (ix+O_VX+1), a
_no_wall:
    ld (ix+O_X), h

    ; Jump, or start to shoot.
    ld a, (input_pressed)
    bit BTN_A, a
    jr z, _no_press
    ld a, 6
    ld (jump_buffer), a
_no_press:
    ld a, (grounded)
    or a
    jr z, _in_air
    ld a, (jump_buffer)
    or a
    jr z, _no_jump
    xor a
    ld (jump_buffer), a
    ld (grounded), a
    ld (firing), a
    ld hl, JUMP_SPEED
    ld a, (perk_spring)
    or a
    jr z, _jump
    ld hl, JUMP_SPEED - $00C0
_jump:
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    ld a, SFX_JUMP
    call play_sfx
    jr _no_jump
_in_air:
    ld a, (input_pressed)
    bit BTN_A, a
    jr z, _no_jump
    ld a, 1
    ld (firing), a
_no_jump:
    ld a, (input_state)
    bit BTN_A, a
    jr nz, _held
    xor a
    ld (firing), a
    ; Letting go of the button ends the jump early.
    ld a, (ix+O_VY+1)
    cp -2
    jp p, _held
    cp $80
    jr c, _held
    ld (ix+O_VY+1), -2
_held:
    ld a, (firing)
    or a
    call nz, fire_weapon

    ; Gravity.
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    ld de, GRAVITY
    add hl, de
    bit 7, h
    jr nz, _speed_ok
    ld a, h
    cp MAX_FALL
    jr c, _speed_ok
    ld hl, MAX_FALL * 256
_speed_ok:
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    ex de, hl
    ld l, (ix+O_YF)
    ld h, (ix+O_Y)
    add hl, de
    ld (ix+O_YF), l
    bit 7, d
    jr nz, _rising

    ; Falling: land if the feet enter a new row of cells.
    ld a, (ix+O_Y)
    add a, 15
    ld c, a
    ld a, h
    add a, 15
    ld e, a
    xor c
    and $F0
    jp z, _move
    ld c, e
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    push hl
    call _floor_at
    jr nz, _land
    ld a, b
    add a, 7
    ld b, a
    call _floor_at
    jr nz, _land
    pop hl
    jp _move
_land:
    call cell_at
    pop hl
    ld l, a
    ld a, c
    and $F0
    sub 16
    ld h, a
    ld (ix+O_YF), $F0           ; Touch the floor again in the next frame.
    ld a, (hurt_timer)
    or a
    jr nz, _blunt
    ld a, l
    cp C_SPIKES
    jr nz, _blunt
    push hl
    call hurt_player
    pop hl
    jr _move
_blunt:
    ld a, (ix+O_VY+1)
    cp 3
    push hl
    call nc, _thud
    pop hl
    xor a
    ld (ix+O_VY), a
    ld (ix+O_VY+1), a
    ld (firing), a
    ld a, 5
    ld (grounded), a
    push hl
    call landed
    pop hl
    jr _move

_rising:
    ; Bump into the ceiling, and break bricks.
    ld c, h
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    push hl
    call solid_at
    jr nz, _bump
    ld a, b
    add a, 7
    ld b, a
    call solid_at
    jr nz, _bump
    pop hl
    jr _move
_bump:
    call break_cell
    pop hl
    ld a, h
    and $F0
    add a, 16
    ld h, a
    xor a
    ld (ix+O_VY), a
    ld (ix+O_VY+1), a
_move:
    ; Stay below the status line.
    ld a, (camera)
    ld c, a
    ld a, h
    sub c
    cp 240
    jr nc, _too_high
    cp 10
    jr nc, _y_ok
_too_high:
    ld a, c
    add a, 10
    ld h, a
_y_ok:
    ld (ix+O_Y), h

    ; Choose the picture.
    ld a, (hurt_timer)
    and 2
    ld a, NONE
    jr nz, _picture
    ld a, (grounded)
    or a
    jr z, _air_picture
    ld a, (input_state)
    and 3
    ld a, SPR_BOB_STAND
    jr z, _facing
    ld a, (tick)
    rrca
    rrca
    and 1
    add a, SPR_BOB_RUN1
    jr _facing
_air_picture:
    ld a, (firing)
    or a
    ld a, SPR_BOB_SHOOT
    jr nz, _facing
    ld a, SPR_BOB_FALL
_facing:
    ld hl, facing
    add a, (hl)
_picture:
    ld (ix+O_SPR), a
    ret

; Raise some dust after a long fall.
_thud:
    ld d, c
    ld e, (ix+O_X)
    call spawn_one_dust
    ld a, e
    add a, 8
    ld e, a
    call spawn_one_dust
    ld a, SFX_LAND
    jp play_sfx

; Z is clear if there is a wall at X = B next to the player.
_wall_at:
    push hl
    ld a, (ix+O_Y)
    add a, 3
    ld c, a
    call solid_at
    jr nz, _wall_done
    ld a, c
    add a, 11
    ld c, a
    call solid_at
_wall_done:
    pop hl
    ret

; Z is clear if the player can stand on the cell at X = B, Y = C.
_floor_at:
    call cell_at
    cp C_PLATFORM
    jr nz, _not_platform
    ld a, (input_state)
    cpl
    and 1 << BTN_DOWN
    ret
_not_platform:
    or a
    ret

; Decrease (HL) down to 0.  Z is set if it is 0 now.
count_down:
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret

; The player stands on something: reload, and cash in the combo.
landed:
    ld a, (combo)
    or a
    jr z, _no_combo
    cp 5
    jr c, _small
    call to_bcd
    call add_gems
    ld a, SFX_BANK
    call play_sfx
_small:
    xor a
    ld (combo), a
    ld (hud_change), a
    inc a
    ld (hud_change), a
_no_combo:
reload:
    ld a, (ammo_max)
    ld hl, ammo
    cp (hl)
    ret z
    ld (hl), a
    ld a, 1
    ld (hud_change), a
    ret

; --- Weapons -----------------------------------------------------------------

; Frames between shots, ammunition, damage, sprite.
weapon_info:
    db 9, 1, 2, SPR_SHOT_RIVET
    db 15, 2, 1, SPR_SHOT_PEA
    db 18, 2, 3, SPR_SHOT_LASER
    db 5, 1, 1, SPR_SHOT_PEA

W_RIVET:            equ 0
W_SPREAD:           equ 1
W_LASER:            equ 2
W_BURST:            equ 3

fire_weapon:
    ld a, (cooldown)
    or a
    ret nz
    ld a, (weapon)
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, weapon_info
    add hl, de
    ld a, (hl)
    inc hl
    ld b, a
    ld a, (ammo)
    or a
    jr z, _empty
    sub (hl)
    jr nc, _enough
    xor a
_enough:
    ld (ammo), a
    ld a, b
    ld (cooldown), a
    ld a, 1
    ld (hud_change), a

    ; The recoil stops the fall.
    ld (ix+O_VY), $60
    ld (ix+O_VY+1), -1
    ld a, SFX_SHOOT
    call play_sfx
    ld a, (weapon)
    cp W_SPREAD
    jr z, _spread
    cp W_BURST
    ld bc, 0
    jr nz, spawn_shot
    call random
    ld c, a
    rla
    sbc a, a
    ld b, a
    jr spawn_shot
_spread:
    ld bc, -$0200
    call spawn_shot
    ld bc, $0200
    call spawn_shot
    ld bc, 0
    jr spawn_shot
_empty:
    ld a, 12
    ld (cooldown), a
    ld a, SFX_EMPTY
    jp play_sfx

; Create a shot under the player that moves sideways at the speed BC.
spawn_shot:
    ld a, (PLAYER+O_X)
    add a, 4
    ld e, a
    ld a, (PLAYER+O_Y)
    add a, 14
    ld d, a
    push bc
    ld hl, SHOTS
    ld b, SHOT_COUNT
    call find_free
    pop bc
    ret nz
    push hl
    pop iy
    ld (iy+O_TYPE), 1
    ld (iy+O_X), e
    ld (iy+O_Y), d
    call clear_motion
    ld (iy+O_VX), c
    ld (iy+O_VX+1), b
    ld (iy+O_VY+1), 7
    ld a, (weapon)
    ld c, a
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, weapon_info + 2
    add hl, de
    ld a, (hl)
    ld (iy+O_HP), a
    inc hl
    ld a, (hl)
    ld (iy+O_SPR), a
    ld (iy+O_TIMER), 30
    ld a, c
    cp W_BURST
    ret nz
    ld (iy+O_TIMER), 14
    ret

; Shoot to both sides from a broken brick at E, D.
spawn_shrapnel:
    ld bc, $0400
    call _one
    ld bc, -$0400
_one:
    push bc
    ld hl, SHOTS
    ld b, SHOT_COUNT
    call find_free
    pop bc
    ret nz
    push hl
    pop iy
    ld (iy+O_TYPE), 2           ; Does not break bricks.
    ld (iy+O_X), e
    ld (iy+O_Y), d
    call clear_motion
    ld (iy+O_VX), c
    ld (iy+O_VX+1), b
    ld (iy+O_HP), 2
    ld (iy+O_SPR), SPR_SHOT_PEA
    ld (iy+O_TIMER), 14
    ret

update_shots:
    ld ix, SHOTS
    ld b, SHOT_COUNT
_shot:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    dec (ix+O_TIMER)
    jr z, _remove
    call move_object
    call on_screen
    jr nc, _remove
    ; Break bricks, and stop at anything solid.
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    ld a, (ix+O_Y)
    add a, 6
    ld c, a
    call solid_at
    jr z, _next
    ld a, (ix+O_TYPE)
    dec a
    jr nz, _puff
    call break_cell
    jr c, _remove
_puff:
    ld e, (ix+O_X)
    ld d, (ix+O_Y)
    call spawn_one_dust
_remove:
    ld (ix+O_TYPE), 0
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _shot
    ret

; --- Common to all objects ---------------------------------------------------

; Add the velocity of IX to its position.
move_object:
    ld l, (ix+O_XF)
    ld h, (ix+O_X)
    ld e, (ix+O_VX)
    ld d, (ix+O_VX+1)
    add hl, de
    ld (ix+O_XF), l
    ld (ix+O_X), h
    ld l, (ix+O_YF)
    ld h, (ix+O_Y)
    ld e, (ix+O_VY)
    ld d, (ix+O_VY+1)
    add hl, de
    ld (ix+O_YF), l
    ld (ix+O_Y), h
    ret

; Carry is set if IX is on the screen.
on_screen:
    ld a, (camera)
    ld e, a
    ld a, (ix+O_Y)
    sub e
    cp 240
    ret

; --- Enemies -----------------------------------------------------------------

update_enemies:
    ld ix, ENEMIES
    ld b, ENEMY_COUNT
_enemy:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    call on_screen
    jr c, _alive
    ld (ix+O_TYPE), 0
    jr _next
_alive:
    call touch_player
    ; Every enemy thinks and moves in every other frame, but the parts of the
    ; boss stay together.
    pop bc
    push bc
    ld a, (ix+O_TYPE)
    cp T_BOSS
    jr nz, _parity
    ld b, 0
_parity:
    ld a, (tick)
    xor b
    rra
    jr c, _next
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    inc (ix+O_TIMER)
    ld hl, _return
    push hl
    ld hl, enemy_code - 2
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    jp (hl)
_return:
    call hit_by_shots
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _enemy
    ret

enemy_code:
    dw walk, fly, spin, walk, hover, aim, haunt, crate, explode, boss
    dw hang, saw

; Hang from the ceiling, and fall when the player is below.
hang:
    ld a, (ix+O_VY+1)
    or a
    jr nz, _falling
    ld a, (PLAYER+O_Y)
    sub (ix+O_Y)
    ret m
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    add a, 20
    cp 41
    ret nc
    ld (ix+O_VY+1), 2
    ld a, SFX_LAND
    jp play_sfx
_falling:
    cp 9
    jr nc, _fast
    inc (ix+O_VY+1)
_fast:
    call move_object
    ld a, (ix+O_X)
    add a, 8
    ld b, a
    ld a, (ix+O_Y)
    add a, 12
    ld c, a
    call solid_at
    ret z
    ld (ix+O_TYPE), 0
    ld e, (ix+O_X)
    ld d, (ix+O_Y)
    ld a, SFX_BREAK
    call play_sfx
    jp spawn_dust

; Run from wall to wall.  The mirrored picture makes it spin.
saw:
    ld a, (ix+O_VX+1)
    or a
    jr nz, _running
    ld (ix+O_VX+1), 2
_running:
    call bounce_off_walls
    ld a, (ix+O_TIMER)
    and 2
    rrca
    rrca
    rrca
    rrca
    add a, SPR_SAW
    ld (ix+O_SPR), a
    ret

; Set the picture to one of two, starting from A, and facing the way it moves.
animate:
    bit 3, (ix+O_TIMER)
    jr z, _first
    inc a
_first:
    bit 7, (ix+O_VX+1)
    jr z, _right
    add a, FLIP
_right:
    ld (ix+O_SPR), a
    ret

spin:
    ld a, SPR_URCHIN1
    jr animate

; Walk back and forth, and turn around at walls and edges.
walk:
    ld a, (ix+O_VX+1)
    or a
    jr nz, _walking
    ; Choose a direction, and a speed that depends on the kind.
    call random
    rra
    ld a, 1
    jr c, _set
    ld a, -1
_set:
    ld (ix+O_VX+1), a
_walking:
    ; Fall if the floor has gone.
    ld a, (ix+O_X)
    add a, 8
    ld b, a
    ld a, (ix+O_Y)
    add a, 16
    ld c, a
    call cell_at
    jr z, _maybe_fall
_solid:
    ld a, (ix+O_Y)
    add a, 8
    ld c, a
    ld a, (ix+O_X)
    bit 7, (ix+O_VX+1)
    jr nz, _left
    add a, 16
_left:
    ld b, a
    call solid_at
    jr nz, _turn
    ld a, c
    add a, 8
    ld c, a
    call cell_at
    or a
    jr z, _turn
    ; Slugs only move every other time.
    ld a, (ix+O_TYPE)
    cp T_SLUG
    jr nz, _go
    bit 0, (ix+O_TIMER)
    jr z, _picture
_go:
    ld a, (ix+O_X)
    add a, (ix+O_VX+1)
    ld (ix+O_X), a
    jr _picture
_turn:
    ld a, (ix+O_VX+1)
    neg
    ld (ix+O_VX+1), a
_picture:
    ld a, (ix+O_TYPE)
    cp T_SLUG
    ld a, SPR_SLUG1
    jp z, animate
    ld a, SPR_BEETLE1
    jp animate
_maybe_fall:
    or a
    jr nz, _solid
    ld a, (ix+O_Y)
    add a, 4
    ld (ix+O_Y), a
    jr _picture

; Chase the player through the air.
fly:
    ; Bats get faster from stage to stage, up to the boss.
    ld a, (stage)
    cp STAGE_COUNT
    jr c, _speed
    ld a, STAGE_COUNT - 1
_speed:
    add a, a
    add a, a
    add a, a
    add a, a
    add a, $40
    ld l, a
    ld h, 1
    ld bc, $0016
    call chase
    call bounce_off_walls
    ld a, SPR_BAT1
    bit 2, (ix+O_TIMER)
    jr z, _first
    inc a
_first:
    ld (ix+O_SPR), a
    ret

; Accelerate towards the player by BC, up to the speed HL.
chase:
    push hl
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    call _wanted
    ld l, (ix+O_VX)
    ld h, (ix+O_VX+1)
    call approach
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    pop hl
    ld a, (PLAYER+O_Y)
    sub (ix+O_Y)
    rlca                        ; The sign decides, rows are modulo 256.
    call _wanted
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    call approach
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    ret
; DE = HL, or -HL if carry is set.
_wanted:
    ex de, hl
    ret nc
    ld hl, 0
    or a
    sbc hl, de
    ex de, hl
    ret

; Move, and turn around instead of entering solid cells.
bounce_off_walls:
    ld h, (ix+O_X)
    ld l, (ix+O_Y)
    push hl
    call move_object
    ld a, (ix+O_X)
    add a, 8
    ld b, a
    ld a, (ix+O_Y)
    add a, 8
    ld c, a
    call solid_at
    pop hl
    ret z
    ld (ix+O_X), h
    ld (ix+O_Y), l
    ld b, 2
    push ix
    pop hl
    ld de, O_VX
    add hl, de
_negate:
    xor a
    sub (hl)
    ld (hl), a
    inc hl
    sbc a, a
    sub (hl)
    ld (hl), a
    inc hl
    djnz _negate
    ret

; Bob up and down, and drift towards the player.
hover:
    ld (ix+O_VY), $80
    ld (ix+O_VY+1), 0
    bit 5, (ix+O_TIMER)
    jr z, _down
    ld (ix+O_VY+1), -1
_down:
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    ld (ix+O_VX), $60
    ld (ix+O_VX+1), 0
    jr nc, _right
    ld (ix+O_VX), $A0
    ld (ix+O_VX+1), -1
_right:
    call bounce_off_walls
    ld a, SPR_JELLY1
    bit 4, (ix+O_TIMER)
    jr z, _first
    inc a
_first:
    ld (ix+O_SPR), a
    ret

; --- The boss ----------------------------------------------------------------
;
; Four enemies side by side.  The first one does the thinking, and the others
; follow it.  O_HP is the number of the part.

BOSS_HP:            equ 120
BOSS_SPRITES:       equ 60          ; In the unused part of MIRROR.
BOSS_PARTS:         equ ENEMIES + (ENEMY_COUNT - 4) * O_SIZE

init_boss:
    ld a, BOSS_HP
    ld (boss_hp), a
    ld a, 104
    ld (boss_x), a
    ld a, 222
    ld (boss_sy), a
    xor a
    ld (boss_timer), a
    ld (boss_dive), a
    ld (boss_flash), a
    ld (boss_hidden), a
    ld ix, BOSS_PARTS
    ld b, 4
_part:
    ld (ix+O_TYPE), T_BOSS
    ld a, 4
    sub b
    ld (ix+O_HP), a
    add a, BOSS_SPRITES
    ld (ix+O_SPR), a
    ld (ix+O_Y), 200
    ld de, O_SIZE
    add ix, de
    djnz _part
    ; Enlarge the face of the ghost to twice its size.
    ld hl, spr16_data + SPR_GHOST1 * 32
    ld de, MIRROR + (BOSS_SPRITES - FLIP) * 32
    call _half
_half:
    ld b, 8
_row:
    push bc
    ld c, (hl)
    inc hl
    call _wide
    ld c, (hl)
    inc hl
    push de
    push hl
    ld hl, 28
    add hl, de
    ex de, hl
    pop hl
    inc de
    inc de
    call _wide
    pop de
    inc de
    inc de
    pop bc
    djnz _row
    ld a, e
    add a, 32
    ld e, a
    ret nc
    inc d
    ret
; Write byte C with every pixel doubled, and the same again in the next row.
_wide:
    call _nibble
    ld (de), a
    inc de
    inc de
    ld (de), a
    dec de
    call _nibble
    ld (de), a
    inc de
    inc de
    ld (de), a
    dec de
    ret
_nibble:
    ld b, 4
_bit:
    rr c
    rra
    sra a
    djnz _bit
    ret

boss:
    ld a, (ix+O_HP)
    or a
    call z, _think
    ; Take the place that belongs to this part.
    ld c, (ix+O_HP)
    ld a, c
    and 1
    rrca
    rrca
    rrca
    rrca
    ld hl, boss_x
    add a, (hl)
    ld (ix+O_X), a
    ld a, c
    and 2
    add a, a
    add a, a
    add a, a
    ld hl, boss_sy
    add a, (hl)
    ld hl, camera
    add a, (hl)
    ld (ix+O_Y), a
    ; Flash when it has been hit.
    ld a, c
    add a, BOSS_SPRITES
    ld c, a
    ld a, (boss_hidden)
    or a
    jr z, _visible
    ld c, NONE
_visible:
    ld (ix+O_SPR), c
    ret
_think:
    ld hl, boss_flash
    call count_down
    ld a, (hl)
    and 1
    ld (boss_hidden), a
    ld hl, boss_timer
    inc (hl)
    ld b, (hl)
    ; Follow the player sideways.
    ld a, (PLAYER+O_X)
    sub 8
    ld hl, boss_x
    cp (hl)
    jr z, _x_done
    jr c, _go_left
    ld a, (hl)
    cp 190
    jr nc, _x_done
    inc (hl)
    jr _x_done
_go_left:
    ld a, (hl)
    cp 33
    jr c, _x_done
    dec (hl)
_x_done:
    ; Wait at the bottom, and rise twice per cycle.  Stomping makes it dive.
    ld hl, boss_dive
    ld a, (hl)
    or a
    ld c, 206
    jr z, _no_dive
    dec (hl)
    jr _height
_no_dive:
    ld c, 184
    ld a, b
    and 127
    cp 80
    jr c, _height
    ld c, 118
_height:
    ld hl, boss_sy
    ld a, (hl)
    cp c
    jr z, _y_done
    jr c, _sink
    sub 2
    jr _set_y
_sink:
    inc a
_set_y:
    ld (hl), a
_y_done:
    ; It eats its way through the bricks.
    ld a, (hl)
    ld hl, camera
    add a, (hl)
    add a, 8
    ld c, a
    call _bite
    ld a, c
    add a, 16
    ld c, a
    call _bite
    ld a, (boss_timer)
    ld b, a
    ; Shoot upwards, more often when it is weak.
    ld a, (boss_hp)
    cp BOSS_HP / 2
    ld a, 31
    jr nc, _strong
    ld a, 15
_strong:
    and b
    ret nz
    ld a, (boss_x)
    add a, 12
    ld e, a
    ld a, (boss_sy)
    ld hl, camera
    add a, (hl)
    ld d, a
    ld a, b
    and 63
    jr z, _bat
    ld bc, 0
    ld a, (PLAYER+O_X)
    sub e
    jr nc, _aim_right
    dec b
_aim_right:
    ld c, a                     ; Up to one pixel per frame towards the player.
    sla c
    rl b
    call spawn_eshot
    ret nz
    ld (iy+O_VY+1), -2
    ret
_bat:
    ld a, T_BAT
    jp spawn_enemy
_bite:
    ld a, (boss_x)
    add a, 8
    call _bite_one
    ld a, (boss_x)
    add a, 24
_bite_one:
    ld b, a
    call cell_at
    jp break_cell

stomp_boss:
    ld a, 36
    ld (boss_dive), a
    ld a, SFX_STOMP
    call play_sfx
    ld a, 6
; Take A hit points from the boss.
hurt_boss:
    push hl
    ld h, a
    ld a, (boss_hp)
    sub h
    jr nc, _alive
    xor a
_alive:
    ld (boss_hp), a
    pop hl
    ld a, 5
    ld (boss_flash), a
    ld a, 1
    ld (hud_change), a
    ld a, SFX_HIT
    jp play_sfx

; Shoot sideways at regular intervals.
aim:
    ld a, (ix+O_X)
    rlca
    sbc a, a
    and FLIP
    add a, SPR_TURRET
    ld (ix+O_SPR), a
    ld a, (ix+O_TIMER)
    and 63
    ret nz
    ld e, (ix+O_X)
    ld d, (ix+O_Y)
    ld bc, $0200
    bit 7, e
    jr z, _shoot
    ld bc, -$0200
_shoot:
    ld a, d
    add a, 4
    ld d, a
    ld a, e
    add a, 4
    ld e, a
    jp spawn_eshot

; Follow the player through everything.  Appears if the player stays too long.
haunt:
    ld hl, $0180
    ld bc, $0018
    call chase
    call move_object
    ld a, SPR_GHOST1
    jp animate

crate:
    ld a, (ix+O_X)
    add a, 8
    ld b, a
    ld a, (ix+O_Y)
    add a, 16
    ld c, a
    call cell_at
    or a
    ret nz
    ld a, (ix+O_Y)
    add a, 4
    ld (ix+O_Y), a
    ret

explode:
    ld a, (ix+O_TIMER)
    cp 3
    ret c
    ld (ix+O_SPR), SPR_BOOM2
    cp 6
    ret c
    ld (ix+O_TYPE), 0
    ret

; HL = information about the enemy IX.
get_enemy_info:
    ld a, (ix+O_TYPE)
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, enemy_info - 4
    add hl, de
    ret

; Check the enemy IX against all shots.
hit_by_shots:
    ld a, (ix+O_TYPE)
    or a
    ret z
    cp T_BOSS
    jr z, _yes
    cp T_SAW
    jr z, _yes
    cp T_GHOST
    ret nc
_yes:
    ld iy, SHOTS
    ld b, SHOT_COUNT
_shot:
    ld a, (iy+O_TYPE)
    or a
    jr z, _next
    ld a, (iy+O_X)
    sub (ix+O_X)
    add a, 7
    cp 22
    jr nc, _next
    ld a, (iy+O_Y)
    sub (ix+O_Y)
    add a, 8
    cp 25
    jr nc, _next
    push bc
    call get_enemy_info
    inc hl
    inc hl
    inc hl
    bit 1, (hl)
    jr z, _deflect
    ld c, (iy+O_HP)
    ; The beam goes through, everything else stops.
    ld a, (iy+O_SPR)
    cp SPR_SHOT_LASER
    jr z, _damage
    ld (iy+O_TYPE), 0
_damage:
    ld a, (ix+O_TYPE)
    cp T_BOSS
    jr z, _boss
    ld a, (ix+O_HP)
    sub c
    ld (ix+O_HP), a
    pop bc
    jr z, _kill
    jr c, _kill
    ld a, SFX_HIT
    call play_sfx
    jr _next
_boss:
    ; Even the beam stops here.  It would hit all of the parts many times over.
    ld (iy+O_TYPE), 0
    ld a, c
    call hurt_boss
    pop bc
    jr _next
_deflect:
    ld (iy+O_TYPE), 0
    ld a, SFX_EMPTY
    call play_sfx
    pop bc
_next:
    ld de, O_SIZE
    add iy, de
    djnz _shot
    ret
_kill:
    ; Fall through.

; Kill the enemy IX: count the combo, drop gems and explode.
kill_enemy:
    ld hl, combo
    ld a, (hl)
    cp 99
    jr nc, _limit
    inc (hl)
_limit:
    ld a, (combo_best)
    cp (hl)
    jr nc, _not_best
    ld a, (hl)
    ld (combo_best), a
_not_best:
    ld a, 1
    ld (hud_change), a
    ld a, 2
    ld (freeze), a
    ld a, 4
    ld (shake), a
    call get_enemy_info
    inc hl
    ld a, (hl)
    ld hl, perk_rich
    add a, (hl)
    ld b, a
    ld a, (ix+O_X)
    add a, 4
    ld e, a
    ld a, (ix+O_Y)
    add a, 4
    ld d, a
    call spawn_gems
    ld (ix+O_TYPE), T_BOOM
    ld (ix+O_SPR), SPR_BOOM1
    ld (ix+O_TIMER), 0
    ld a, SFX_KILL
    jp play_sfx

; Check the enemy IX against the player.
touch_player:
    ld a, (ix+O_TYPE)
    cp T_BOOM
    ret z
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    add a, 11
    cp 23
    ret nc
    ld a, (PLAYER+O_Y)
    sub (ix+O_Y)
    ld c, a
    add a, 15
    cp 28
    ret nc
    ld a, (ix+O_TYPE)
    cp T_CRATE
    jr z, open_crate
    ; Land on it if the player comes from above.
    ld a, c
    add a, 15
    cp 11
    jr nc, _hurt
    ld a, (PLAYER+O_VY+1)
    or a
    ret m
    call get_enemy_info
    inc hl
    inc hl
    inc hl
    bit 0, (hl)
    jr z, _hurt
    ; Stomp.
    ld hl, BOUNCE_SPEED
    ld (PLAYER+O_VY), hl
    xor a
    ld (firing), a
    ld (grounded), a
    call reload
    ld a, (ix+O_TYPE)
    cp T_BOSS
    jp z, stomp_boss
    call kill_enemy
    ld a, (perk_heavy)
    or a
    call nz, shockwave
    ld a, SFX_STOMP
    jp play_sfx
_hurt:
    ; It takes a closer contact to get hurt than to stomp.
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    add a, 8
    cp 17
    ret nc
    ld a, c
    add a, 11
    cp 22
    ret nc
    ; Fall through.

hurt_player:
    ld a, (hurt_timer)
    or a
    ret nz
    ld a, 90
    ld (hurt_timer), a
    ld hl, hp
    ld a, (hl)
    or a
    ret z
    dec (hl)
    xor a
    ld (combo), a
    inc a
    ld (hud_change), a
    ld a, 16
    ld (shake), a
    ld a, 8
    ld (freeze), a
    ld hl, -$0280
    ld (PLAYER+O_VY), hl
    ld a, SFX_HURT
    jp play_sfx

; Take a new weapon.
open_crate:
    ld (ix+O_TYPE), T_BOOM
    ld (ix+O_SPR), SPR_BOOM1
    ld (ix+O_TIMER), 0
    ; Any weapon except the current one.
    ld b, 3
    call random_below
    inc a
    ld hl, weapon
    add a, (hl)
    and 3
    ld (hl), a
    ld hl, hp
    ld a, (hp_max)
    cp (hl)
    jr z, _full
    ; One in four also contains a repair.
    call random
    and 3
    jr nz, _full
    inc (hl)
_full:
    call reload
    ld a, 1
    ld (hud_change), a
    ld a, SFX_BANK
    jp play_sfx

; Heavy boots: a stomp also hurts whatever is close to it.  The enemy IX that was
; stomped is an explosion by now, so it is left alone.
shockwave:
    ld e, (ix+O_X)
    ld d, (ix+O_Y)
    ld c, 48
    push ix
    ld ix, ENEMIES
    ld b, ENEMY_COUNT
_enemy:
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    cp T_GHOST
    jr nc, _next
    ld a, (ix+O_X)
    sub e
    add a, c
    cp 97
    jr nc, _next
    ld a, (ix+O_Y)
    sub d
    add a, c
    cp 97
    jr nc, _next
    push bc
    push de
    call kill_enemy
    pop de
    pop bc
_next:
    push de
    ld de, O_SIZE
    add ix, de
    pop de
    djnz _enemy
    pop ix
    ret

; The B button spends the combo on a blast that clears the screen.
check_nova:
    ld a, (input_pressed)
    bit BTN_B, a
    ret z
    ld hl, nova_combo
    ld a, (combo)
    cp (hl)
    ret c
    ld a, (boss_hp)
    or a
    ld a, 8
    call nz, hurt_boss
    ld ix, ENEMIES
    ld b, ENEMY_COUNT
_enemy:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    cp T_CRATE
    call c, kill_enemy
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _enemy
    ld hl, ESHOTS
    ld b, ESHOT_COUNT
_eshot:
    ld (hl), 0
    add hl, de
    djnz _eshot
    xor a
    ld (combo), a
    ld a, 24
    ld (shake), a
    ld a, 10
    ld (freeze), a
    ld hl, BOUNCE_SPEED
    ld (PLAYER+O_VY), hl
    ld a, 40
    ld (hurt_timer), a
    call reload
    ld a, SFX_NOVA
    jp play_sfx

; --- Gems --------------------------------------------------------------------

; Drop B gems at E, D.
spawn_gems:
    ld a, b
    or a
    ret z
_gem:
    push bc
    ld hl, GEMS
    ld b, GEM_COUNT
    call find_free
    jr nz, _none
    push hl
    pop iy
    ld (iy+O_TYPE), 1
    ld (iy+O_X), e
    ld (iy+O_Y), d
    call clear_motion
    ld (iy+O_SPR), SPR_GEM1
    call random
    ld (iy+O_VX), a
    rla
    sbc a, a
    ld (iy+O_VX+1), a
    call random
    ld (iy+O_VY), a
    ld (iy+O_VY+1), -3
_none:
    pop bc
    djnz _gem
    ret

; Gems move in every other frame, like the enemies.
update_gems:
    ld ix, GEMS
    ld b, GEM_COUNT
_gem:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jp z, _next
    call on_screen
    jp nc, _remove
    ; Collect it?
    ld a, (PLAYER+O_X)
    add a, 4
    sub (ix+O_X)
    add a, 13
    cp 27
    jr nc, _far
    ld a, (PLAYER+O_Y)
    add a, 4
    sub (ix+O_Y)
    add a, 13
    cp 27
    jr nc, _far
    ld a, 1
    call add_gems
    ld a, SFX_GEM
    call play_sfx
    ld a, (perk_recycle)
    or a
    jp z, _remove
    ld hl, ammo
    ld a, (ammo_max)
    cp (hl)
    jp z, _remove
    inc (hl)
    jp _remove
_far:
    pop bc
    push bc
    ld a, (tick)
    xor b
    rra
    jp c, _next
    inc (ix+O_TIMER)
    ld a, (ix+O_TIMER)
    cp 160
    jp nc, _remove
    ; Blink before going away.
    cp 128
    jr c, _solid
    bit 1, a
    jr z, _solid
    ld (ix+O_SPR), NONE
    jr _blink
_solid:
    rrca
    rrca
    rrca
    and 1
    add a, SPR_GEM1
    ld (ix+O_SPR), a
_blink:
    ld a, (perk_magnet)
    or a
    jr z, _fall
    ld a, (ix+O_TIMER)
    cp 12
    jr c, _fall
    ld hl, $0600
    ld bc, $0080
    call chase
    call move_object
    ; Do not overshoot through the walls of the shaft.
    ld a, (ix+O_X)
    sub 32
    cp 185
    jp c, _next
    ld b, 32
    bit 7, (ix+O_X)
    jr z, _stop
    ld b, 216
_stop:
    ld (ix+O_X), b
    xor a
    ld (ix+O_VX), a
    ld (ix+O_VX+1), a
    jr _next
_fall:
    ; Gravity, twice as fast because of the skipped frames.
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    ld de, $0060
    add hl, de
    ld a, h
    cp 6
    jp p, _fast
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
_fast:
    ld h, (ix+O_X)
    ld l, (ix+O_Y)
    push hl
    call move_object
    pop hl
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    ld a, l
    add a, 4
    ld c, a
    push hl
    call solid_at
    pop hl
    jr z, _x_ok
    ld (ix+O_X), h
    xor a
    ld (ix+O_VX), a
    ld (ix+O_VX+1), a
_x_ok:
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    ld a, (ix+O_Y)
    add a, 7
    ld c, a
    push hl
    call cell_at
    pop hl
    or a
    jr z, _next
    ; Bounce once or twice, and come to rest.
    ld (ix+O_Y), l
    ld (ix+O_YF), 0
    ld a, (ix+O_VY+1)
    or a
    ld bc, 0
    jp m, _bounced
    cp 2
    jr c, _rest
    ld bc, -$0180
    jr _bounced
_rest:
    ld (ix+O_VX), c
    ld (ix+O_VX+1), c
_bounced:
    ld (ix+O_VY), c
    ld (ix+O_VY+1), b
    jr _next
_remove:
    ld (ix+O_TYPE), 0
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    dec b
    jp nz, _gem
    ret

; Add A gems (BCD).
add_gems:
    ld c, a
    ld hl, gems
    add a, (hl)
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    daa
    ld (hl), a
    jr nc, _fits
    ld (hl), $99                ; Stop at 9999.
    dec hl
    ld (hl), $99
_fits:
    ld a, 1
    ld (hud_change), a
    ; Every 100 gems repair one point.
    ld hl, gems_heal
    ld a, c
    add a, (hl)
    daa
    ld (hl), a
    ret nc
    ld hl, hp
    ld a, (hp_max)
    cp (hl)
    ret z
    inc (hl)
    ld a, SFX_BANK
    jp play_sfx

; --- Enemy shots -------------------------------------------------------------

; Create an enemy shot at E, D that moves sideways at the speed BC.
spawn_eshot:
    push bc
    ld hl, ESHOTS
    ld b, ESHOT_COUNT
    call find_free
    pop bc
    ret nz
    push hl
    pop iy
    ld (iy+O_TYPE), 1
    ld (iy+O_X), e
    ld (iy+O_Y), d
    call clear_motion
    ld (iy+O_VX), c
    ld (iy+O_VX+1), b
    ld (iy+O_SPR), SPR_ESHOT
    ld a, SFX_ESHOT
    call play_sfx
    xor a                       ; Z means that there was room.
    ret

update_eshots:
    ld ix, ESHOTS
    ld b, ESHOT_COUNT
_shot:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    call move_object
    call on_screen
    jr nc, _remove
    ld a, (ix+O_X)
    add a, 4
    ld b, a
    ld a, (ix+O_Y)
    add a, 4
    ld c, a
    call solid_at
    jr nz, _remove
    ld a, (PLAYER+O_X)
    add a, 4
    sub (ix+O_X)
    add a, 8
    cp 17
    jr nc, _next
    ld a, (PLAYER+O_Y)
    add a, 4
    sub (ix+O_Y)
    add a, 9
    cp 19
    jr nc, _next
    call hurt_player
_remove:
    ld (ix+O_TYPE), 0
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _shot
    ret

; --- Dust --------------------------------------------------------------------

; Create a cloud of dust at E, D.
spawn_dust:
    call spawn_one_dust
    call spawn_one_dust
    call spawn_one_dust
spawn_one_dust:
    ld hl, DUSTS
    ld b, DUST_COUNT
    call find_free
    ret nz
    push hl
    pop iy
    ld (iy+O_TYPE), 1
    ld (iy+O_X), e
    ld (iy+O_Y), d
    call clear_motion
    call random
    ld c, a
    and 3
    sub 2
    ld (iy+O_VX+1), a
    ld (iy+O_VX), c
    call random
    ld c, a
    and 3
    sub 2
    ld (iy+O_VY+1), a
    ld (iy+O_VY), c
    ld a, c
    and 7
    add a, 8
    ld (iy+O_TIMER), a
    ld (iy+O_SPR), SPR_DUST1
    ret

update_dust:
    ld ix, DUSTS
    ld b, DUST_COUNT
_dust:
    push bc
    ld a, (ix+O_TYPE)
    or a
    jr z, _next
    dec (ix+O_TIMER)
    jr z, _remove
    ld a, (ix+O_TIMER)
    cp 6
    jr nz, _move
    ld (ix+O_SPR), SPR_DUST2
_move:
    call move_object
    ld a, (ix+O_X)
    cp 240                      ; Beyond the edge it would come back on the other side.
    jr nc, _remove
    call on_screen
    jr c, _next
_remove:
    ld (ix+O_TYPE), 0
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _dust
    ret

; --- Camera ------------------------------------------------------------------

; Follow the player, but only downwards.
update_camera:
    ld a, (camera)
    ld b, a
    ld a, (PLAYER+O_Y)
    sub b
    sub CAMERA_LINE
    jr c, _still
    jr z, _still
    cp CAMERA_MAX
    jr c, _move
    ld a, CAMERA_MAX
_move:
    ld (camera_step), a
    add a, b
    ld (camera), a
    ld hl, 0
    ld (idle_timer), hl
    ret
_still:
    ; Somebody comes to look if nothing happens for 12 seconds.
    ld hl, (idle_timer)
    inc hl
    ld (idle_timer), hl
    ld de, -600
    add hl, de
    ld a, h
    or l
    ret nz
    ld a, b
    add a, 10
    ld d, a
    ld e, 120
    ld a, T_GHOST
    call spawn_enemy
    ld a, SFX_NOVA
    jp play_sfx
