; --- Enemies -----------------------------------------------------------------

; The types T_* are in waves.asm.

; Per type: hit points, more of them per mission, money (BCD, units of 10), sprite,
; speed (128 = 1 pixel per frame), frames until the first shot.
enemy_info:
    db 2, 1, $05, SPR_DART, 210, 40
    db 2, 1, $08, SPR_SAUCER, 120, 90
    db 3, 1, $10, SPR_WASP, 230, 0
    db 9, 3, $25, SPR_GUNSHIP, 150, 60
    db 22, 6, $50, SPR_BOMBER, 80, 50
    db 6, 1, $10, SPR_MINE, 90, 0
    db 2, 1, $10, SPR_EXTRA1, 220, 50
    db 8, 2, $15, SPR_EXTRA2, 45, 0
    db 7, 2, $30, SPR_EXTRA1, 90, 60
    db 5, 2, $30, SPR_EXTRA2, 64, 50
    db 2, 1, $08, SPR_EXTRA1, 0, 60
    db 9, 3, $30, SPR_EXTRA2, 150, 60
    db 1, 0, $03, SPR_SWAP, 170, 0

sine:
    db 0, 19, 37, 53, 68, 80, 89, 94, 96, 94, 89, 80, 68, 53, 37, 19

; IY = free object of the B at HL, cleared.  Z is set if there is one.
find_free:
    push de
    ld de, O_SIZE
_look:
    ld a, (hl)
    or a
    jr z, _found
    add hl, de
    djnz _look
    pop de
    or 1
    ret
_found:
    push hl
    pop iy
    ; Keep the last few bytes: the old picture is still there.
    ld b, O_DIRTY
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ; Draw one half of the objects in even, and one half in odd frames.
    ld a, (last_turn)
    xor 1 << D_TURN
    ld (last_turn), a
    ld (hl), a
    pop de
    xor a
    ret

; Create the enemy A at X = C, above the screen.
spawn_flying:
    ld d, a
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call find_free
    ret nz
    ld (iy+O_TYPE), d
    ld (iy+O_X), c
    ld (iy+O_Y+1), 16 / 2
    ld (iy+O_SY), 255
    ld a, d
    dec a
    ld hl, enemy_info
    ld de, 6
    call add_multiple
    ld b, (hl)
    inc hl
    ld a, (level)
    ld e, a
    inc e
    ld a, b
_tough:
    dec e
    jr z, _hp
    add a, (hl)
    jr nc, _tough
    ld a, 255
_hp:
    ld (iy+O_HP), a
    inc hl
    inc hl
    ld a, (hl)
    ld (iy+O_SPR), a
    inc hl
    ld a, (hl)
    ld (iy+O_VY), a
    inc hl
    ld a, (hl)
    ld (iy+O_TIMER), a
    ld a, (iy+O_TYPE)
    cp T_SAUCER
    jr nz, _not_saucer
    ; Swing towards the middle first.
    ld (iy+O_STATE), 24
    bit 7, c
    ld (iy+O_A), 10
    ret z
    ld (iy+O_A), -10
    ret
_not_saucer:
    cp T_GLIDER
    jr nz, _not_glider
    ; Towards the other side.
    ld (iy+O_VX), $E0
    bit 7, c
    ret z
    ld (iy+O_VX), -$E0
    ld (iy+O_VX+1), -1
    ret
_not_glider:
    cp T_BOMBER
    ret nz
    push iy
    pop de
    ld c, 16
    ld b, 0
    ld a, SPR_BOMBER + 1

; Create a part with sprite A at C pixels to the right and B below the object DE.
spawn_part:
    push bc
    push de
    ld e, a
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call find_free
    ld a, e
    pop de
    pop bc
    ret nz
    ld (iy+O_TYPE), T_PART
    ; Draw it together with the main object.
    ld hl, O_DIRTY
    add hl, de
    ld l, (hl)
    ld (iy+O_DIRTY), l
    ld (iy+O_SPR), a
    ld (iy+O_A), e
    ld (iy+O_B), d
    ld (iy+O_STATE), c
    ld (iy+O_VX), b
    ld (iy+O_Y+1), 16 / 2
    ld (iy+O_SY), 255
    ret

; Create an enemy of type A where IX is, with sprite E, D hit points and sideways speed HL.
spawn_child:
    push af
    push hl
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call find_free
    pop hl
    pop bc
    ret nz
    ld (iy+O_TYPE), b
    ld (iy+O_SPR), e
    ld (iy+O_HP), d
    ld (iy+O_VX), l
    ld (iy+O_VX+1), h
    ld (iy+O_VY), 170
    ld (iy+O_TIMER), 50
    ld a, (ix+O_X)
    ld (iy+O_X), a
    ld a, (ix+O_Y)
    ld (iy+O_Y), a
    ld a, (ix+O_Y+1)
    ld (iy+O_Y+1), a
    ld a, (ix+O_SY)
    ld (iy+O_SY), a
    ret

; Create an object for the target C of the terrain, column B, in the top row of cells.
; Keeps BC, DE, HL and IY.  Z is set if there was room for it.
spawn_ground:
    push bc
    push de
    push hl
    push iy
    push bc
    ld hl, GROUND
    ld b, GROUND_COUNT
    call find_free
    pop bc
    jr nz, _full
    ld (iy+O_TYPE), T_GROUND
    ld (iy+O_SPR), NONE
    ld (iy+O_STATE), c
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, a
    ld (iy+O_X), a
    ld hl, (camera)
    ld a, l
    and $F0
    ld (iy+O_A), a
    ld (iy+O_B), h
    ld (iy+O_SY), 255
    call random
    and 63
    add a, 20
    ld (iy+O_TIMER), a
    ld a, (level)
    add a, 4
    ld (iy+O_HP), a
    xor a
_full:
    pop iy
    pop hl
    pop de
    pop bc
    ret

; Call HL for the B objects from IX on, with the type in A.
update_objects:
    ld (_call + 1), hl
_next:
    ld a, (ix+O_TYPE)
    or a
    jr z, _skip
    push bc
_call:
    call update_objects
    pop bc
_skip:
    ld de, O_SIZE
    add ix, de
    djnz _next
    ret

update_enemies:
    ld ix, ENEMIES
    ld b, TARGET_COUNT
    ld hl, _update
    jp update_objects
_update:
    ld hl, enemy_handlers - 2
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call _jump
    ; Is it something that can be hit?
    ld a, (ix+O_TYPE)
    or a
    ret z
    cp T_BOOM
    ret z
    ld a, (ix+O_SY)
    cp 232                          ; Not in the lowest rows, see restore_area.
    ret nc
    cp 4
    ret c                           ; Still under the status line.
    call _blink
    call hit_by_shots
    ld a, (ix+O_TYPE)
    cp T_GROUND
    ret nc
    jp hit_player
_jump:
    jp (hl)
; Let it disappear for a moment after a hit.
_blink:
    ld a, (ix+O_TYPE)
    cp T_PART
    ret z
    ld a, (ix+O_FLASH)
    or a
    ret z
    dec (ix+O_FLASH)
    ret

enemy_handlers:
    dw update_dart, update_saucer, update_wasp, update_gunship, update_bomber
    dw update_mine, update_glider, update_balloon, update_beetle, update_scarab
    dw update_drone, update_gunship, update_seeker
    dw update_part, update_boss, update_ground, update_boom

; Move IX by its velocity.  It bounces at the left and right edge.
move:
    ld l, (ix+O_XF)
    ld h, (ix+O_X)
    ld e, (ix+O_VX)
    ld d, (ix+O_VX+1)
    add hl, de
    ld a, h
    cp X_MAX + 1
    jr c, _inside
    ld h, 0
    bit 7, d
    jr nz, _left
    ld h, X_MAX
_left:
    push hl
    ld hl, 0
    or a
    sbc hl, de
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    pop hl
_inside:
    ld (ix+O_XF), l
    ld (ix+O_X), h
move_y:
    ld l, (ix+O_Y)
    ld h, (ix+O_Y+1)
    ld e, (ix+O_VY)
    ld d, (ix+O_VY+1)
    add hl, de
; Set the row of IX to HL.  The object is removed if it is below the screen.
set_y:
    ld (ix+O_Y), l
    ld (ix+O_Y+1), h
    add hl, hl
    ld a, h
    jr c, _low
    sub 32
    jr nc, _store
    ld a, 255
_store:
    ld (ix+O_SY), a
    ret
_low:
    add a, 256 - 32
    jr nc, _store
    ld (ix+O_TYPE), 0
    ret

; The ground takes HL along when it moves.
move_with_ground:
    ld a, (scrolled)
    or a
    ret z
    ld l, (ix+O_Y)
    ld h, (ix+O_Y+1)
    ld de, 128
    add hl, de
    jr set_y

update_dart:
    call move
    ld b, 90
; Shoot at the player every B frames.
shoot_timer:
    call shot_due
    ret nz
shoot_at_player:
    call angle_to_player
    jp shoot

; Z is set every B frames, or more often in later missions, in the upper part of the screen.
shot_due:
    call in_range
    ret nz
    dec (ix+O_TIMER)
    ret nz
    ld a, (mission)
    ld c, a
    add a, a
    add a, c
    add a, a
    ld c, a
    ld a, b
    sub c
    ld (ix+O_TIMER), a
    xor a
    ret

; Z is set if IX is high enough on the screen to shoot.
in_range:
    ld a, (ix+O_SY)
    sub 6
    cp 164
    jr nc, _no
    xor a
    ret
_no:
    or 1
    ret

update_saucer:
    ; Accelerate towards one side for a while, and then to the other.
    ld e, (ix+O_A)
    ld a, e
    rla
    sbc a, a
    ld d, a
    ld l, (ix+O_VX)
    ld h, (ix+O_VX+1)
    add hl, de
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    dec (ix+O_STATE)
    jr nz, _same
    ld (ix+O_STATE), 48
    ld a, e
    neg
    ld (ix+O_A), a
_same:
    call move
    ld b, 120
    jr shoot_timer

update_wasp:
    ld a, (ix+O_STATE)
    or a
    jr z, _arrive
    dec a
    jr nz, _fly
    ; Wait for the right moment.
    dec (ix+O_TIMER)
    ret nz
    ld (ix+O_STATE), 2
    call angle_to_player
    push af
    call direction
    add hl, hl
    push hl
    add hl, hl
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    pop hl
    pop af
    add a, 8
    call direction
    add hl, hl
    ; Never stay on the screen.
    ld a, h
    or a
    jr z, _down
    bit 7, h
    jr z, _down
    ld hl, 200
_down:
    ld de, 60
    add hl, de
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
_fly:
    jp move
_arrive:
    ld a, (ix+O_SY)
    cp 255
    jr z, _fly
    cp 44
    jr c, _fly
    ld (ix+O_STATE), 1
    ld (ix+O_TIMER), 28
    ret

update_gunship:
    ld a, (ix+O_STATE)
    or a
    jr z, _arrive
    cp 5
    jr nc, _leave
    ; Follow the player.
    ld hl, $00A0
    ld a, (PLAYER+O_X)
    cp (ix+O_X)
    jr nc, _right
    ld hl, -$00A0
_right:
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    call move
    dec (ix+O_TIMER)
    ret nz
    ld (ix+O_TIMER), 50
    inc (ix+O_STATE)
    ld a, (ix+O_TYPE)
    cp T_CARRIER
    jr nz, _gunship
    ld a, T_SEEKER
    ld hl, 0
    ld de, 2 * 256 + SPR_SWAP
    jp spawn_child
_gunship:
    ld a, (sector)
    or a
    jp z, shoot_at_player
    ; Two shots next to the player.
    call angle_to_player
    dec a
    push af
    call shoot
    pop af
    add a, 2
    jp shoot
_leave:
    ld (ix+O_VY), 200
    ld (ix+O_VX), 0
    ld (ix+O_VX+1), 0
    jp move
_arrive:
    call move
    ld a, (ix+O_SY)
    cp 255
    ret z
    cp 40
    ret c
    ld (ix+O_STATE), 1
    ld (ix+O_VY), 0
    ret

update_bomber:
    call move
    ld a, (ix+O_SY)
    cp 150
    ret nc
    cp 6
    ret c
    dec (ix+O_TIMER)
    ret nz
    ld (ix+O_TIMER), 70
    ; Three or more shots downwards.
    ld a, (sector)
    inc a
    ld b, a
    ld c, 0

; Shoot around the angle C, with B shots on both sides.
shoot_fan:
    ld a, c
    push bc
    call shoot
    pop bc
    ld e, 0
_pair:
    inc e
    inc e
    push bc
    push de
    ld a, c
    add a, e
    call shoot
    pop de
    pop bc
    push bc
    push de
    ld a, c
    sub e
    call shoot
    pop de
    pop bc
    djnz _pair
    ret

update_mine:
update_balloon:
    jp move

update_glider:
    ; Slower and slower, and then up again.
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    dec hl
    dec hl
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    push hl
    call move
    pop hl
    bit 7, h
    ld b, 80
    jr z, _stay
    ld a, (ix+O_SY)
    inc a
    jr nz, _stay
    ld (ix+O_TYPE), 0               ; Above the screen.
    ret
_stay:
    jp shoot_timer

update_beetle:
    call move
    ld b, 120
    jp shoot_timer

update_scarab:
    call move
    dec (ix+O_TIMER)
    ret nz
    ld a, (ix+O_SPR)
    cp SPR_SWAP
    jr z, _close
    ld (ix+O_SPR), SPR_SWAP
    ld (ix+O_TIMER), 50
    call in_range
    ret nz
    jr shoot_three
_close:
    ld (ix+O_SPR), SPR_EXTRA2
    ld (ix+O_TIMER), 45
    ret

; Three shots at the player.
shoot_three:
    call angle_to_player
    ld c, a
    ld b, 1
    jp shoot_fan

update_drone:
    inc (ix+O_STATE)
    ld a, (ix+O_STATE)
    srl a
    srl a
    push af
    call sine_of
    ld e, l
    ld d, h
    add hl, hl
    add hl, de
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
    pop af
    add a, 8
    call sine_of
    ld e, l
    ld d, h
    sra d
    rr e
    add hl, de
    ld de, 50
    add hl, de
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    call move
    ld b, 110
    jp shoot_timer

update_seeker:
    ld de, 14
    ld a, (PLAYER+O_X)
    cp (ix+O_X)
    jr nc, _right
    ld de, -14
_right:
    ld l, (ix+O_VX)
    ld h, (ix+O_VX+1)
    add hl, de
    ; At most 2 pixels per frame.
    ld a, h
    add a, 2
    cp 4
    jr nc, _fast
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
_fast:
    jp move

; The parts follow the main object, which is always updated first.
update_part:
    ld l, (ix+O_A)
    ld h, (ix+O_B)
    push hl
    pop iy
    ld a, (iy+O_TYPE)
    cp T_BOMBER
    jr z, _follow
    cp T_BOSS
    jr z, _follow
    or a
    jr z, _gone
    jp explode
_gone:
    ld (ix+O_TYPE), 0
    ret
_follow:
    ld a, (iy+O_FLASH)
    ld (ix+O_FLASH), a
    ld a, (iy+O_X)
    add a, (ix+O_STATE)
    ld (ix+O_X), a
    ld a, (ix+O_VX)                 ; Pixels below the main object.
    ld h, a
    ld l, 0
    srl h
    rr l
    ld e, (iy+O_Y)
    ld d, (iy+O_Y+1)
    add hl, de
    jp set_y

update_ground:
    ld l, (ix+O_A)
    ld h, (ix+O_B)
    ld de, (camera)
    or a
    sbc hl, de
    ld de, 32
    add hl, de
    ; HL = row + 32.  Convert it to 9.7 fixed point.
    ld a, h
    rra
    ld a, l
    rra
    ld h, a
    ld a, 0
    rra
    ld l, a
    call set_y
    ld a, (ix+O_STATE)
    ld b, 130
    cp C_HANGAR
    jp c, shoot_timer
    cp C_SILO
    ret nz
    ld a, (phase)
    cp PHASE_BOSS                   ; The boss is enough.
    ret z
    ld b, 150
    call shot_due
    ret nz
    jp shoot_three

update_boom:
    call move_with_ground
    dec (ix+O_TIMER)
    ret nz
    ld (ix+O_TIMER), 5
    inc (ix+O_SPR)
    ld a, (ix+O_SPR)
    cp SPR_BOOM1 + 3
    ret c
    ld (ix+O_TYPE), 0
    ret

; Turn IX into an explosion.
explode:
    ld (ix+O_TYPE), T_BOOM
    ld (ix+O_SPR), SPR_BOOM1
    ld (ix+O_TIMER), 4
    ret

; --- Hits --------------------------------------------------------------------

; List all shots, to be able to compare them with the enemies quickly.
list_shots:
    ld ix, SHOTS
    ld hl, SHOT_LIST
    ld bc, SHOT_COUNT * 256
_next:
    ld a, (ix+O_TYPE)
    dec a
    cp 2                            ; Only bullets and missiles.
    jr nc, _skip
    ld a, (ix+O_SY)
    ld (hl), a
    inc l
    ld a, (ix+O_X)
    ld (hl), a
    inc l
    push ix
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    inc c
_skip:
    ld de, O_SIZE
    add ix, de
    djnz _next
    ld a, c
    ld (shot_count), a
    ret

; Look for shots that hit IX.
hit_by_shots:
    ld a, (shot_count)
    or a
    ret z
    ld b, a
    ld a, 5
    sub (ix+O_SY)
    ld e, a
    ld a, 5
    sub (ix+O_X)
    ld d, a
    ld hl, SHOT_LIST
_next:
    ld a, (hl)
    inc l
    add a, e
    cp 20
    jr nc, _miss
    ld a, (hl)
    add a, d
    cp 19
    jr nc, _miss
    push hl
    inc l
    ld a, (hl)
    inc l
    ld h, (hl)
    ld l, a
    push hl
    pop iy
    pop hl
    ld a, (iy+O_TYPE)
    cp T_SPARK
    jr nc, _miss                    ; It has already hit something else.
    ; Leave a spark.
    ld (iy+O_TYPE), T_SPARK
    ld (iy+O_SPR), SPR_SPARK
    ld (iy+O_TIMER), 4
    push bc
    push de
    push hl
    ld a, (iy+O_HP)
    call damage
    pop hl
    pop de
    pop bc
    ld a, (ix+O_TYPE)
    cp T_BOOM
    ret z
_miss:
    inc l
    inc l
    inc l
    djnz _next
    ret

; Take A hit points away from the enemy IX, or the one that it is a part of.
damage:
    ld c, a
    ld a, (ix+O_TYPE)
    cp T_PART
    jr nz, _damage
    push ix
    ld l, (ix+O_A)
    ld h, (ix+O_B)
    push hl
    pop ix
    call _damage
    pop ix
    ret
_damage:
    ld a, (ix+O_TYPE)
    or a
    ret z
    cp T_BOOM
    ret z
    cp T_SCARAB
    jr nz, _no_scarab
    ld a, (ix+O_SPR)
    cp SPR_SWAP
    jr z, _normal
    ld a, c
    cp 16
    jr nc, _normal                  ; Bombs always work.
    ld a, SFX_ARMOR
    jp play_sfx
_no_scarab:
    cp T_BOSS
    jr nz, _normal
    ld a, (boss_hp)
    or a
    ret z                           ; Already falling apart.
    ; It only loses one hit point for 1, 2 or 3 units of damage.
    ld a, (sector)
    inc a
    ld e, a
    ld a, (boss_armor)
    add a, c
    ld c, -1
_armor:
    inc c
    sub e
    jr nc, _armor
    add a, e
    ld (boss_armor), a
_normal:
    ld a, (ix+O_HP)
    sub c
    jr c, _dead
    jr z, _dead
    ld (ix+O_HP), a
    ld (ix+O_FLASH), 3
    ld a, SFX_HIT
    jp play_sfx
_dead:
    ld a, (ix+O_TYPE)
    cp T_BOSS
    jp z, boss_hit
    cp T_GROUND
    jr z, _ground
    push af
    dec a
    ld hl, enemy_info + 2
    ld de, 6
    call add_multiple
    ld l, (hl)
    ld h, 0
    call earn
    ld a, SFX_KILL
    call play_sfx
    pop af
    cp T_MINE
    jr nz, _no_mine
    ; Bursts into bullets.
    ld a, 4
_burst:
    push af
    call shoot
    pop af
    add a, 8
    cp 36
    jr c, _burst
_no_mine:
    ld a, (ix+O_TYPE)
    cp T_BEETLE
    jr nz, _no_beetle
    ld hl, $0100
    call _half
    ld hl, -$0100
    call _half
_no_beetle:
    ; Sometimes something is left behind.
    ld a, (ix+O_TYPE)
    ld c, 128
    cp T_GUNSHIP
    jr z, _drop
    cp T_CARRIER
    jr z, _drop
    ld c, 255
    cp T_BOMBER
    jr z, _drop
    cp T_BALLOON
    jr z, _drop
    ld c, 14
_drop:
    call random
    cp c
    call c, spawn_pickup
    jp explode
_half:
    ld a, (level)
    srl a
    inc a
    ld d, a
    ld e, SPR_DART
    ld a, T_DART
    jp spawn_child

_ground:
    ld a, SFX_GROUND
    call play_sfx
    ld hl, $0010
    ld a, (ix+O_STATE)
    cp C_HANGAR
    jr nz, _no_hangar
    ld l, $20
    call spawn_pickup
    ld hl, $0020
_no_hangar:
    call earn
    ; Leave a crater, or nothing on the sea.
    ld e, (ix+O_A)
    ld d, (ix+O_B)
    ld a, (ix+O_X)
    rrca
    rrca
    rrca
    rrca
    or e
    ld l, a
    ld a, d
    and 1
    add a, MAP / 256
    ld h, a
    ld (hl), TILE_CRATER * 32 & 255 | TILE_CRATER / 8
    ld a, (ix+O_STATE)
    cp C_BOAT
    jr nz, _crater
    ld (hl), TILE_EMPTY
_crater:
    ld a, (ix+O_X)
    rrca
    rrca
    rrca
    ld c, a
    push bc
    push de
    ld b, 2
    ld a, 16
    call restore_area
    pop de
    pop bc
    ld b, 16
    ld (ix+O_OY), e
    ld (ix+O_OROWS), b
    ld a, (ix+O_X)
    ld (ix+O_OX), a
    ld a, 4
    call add_area
    call mark_area                  ; Draw the sprites there again.
    ld (ix+O_OROWS), 0
    jp explode

; Add HL (BCD, units of 10) to the money and the score.
earn:
    ex de, hl
    ld hl, money
    ld a, (hl)
    add a, e
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    daa
    ld (hl), a
    jr nc, _rich
    ld a, $99
    ld (hl), a
    dec hl
    ld (hl), a
_rich:
    ld hl, score
    ld a, (hl)
    add a, e
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    daa
    ld (hl), a
    ld hl, hud_change
    ld a, (hl)
    or a
    ret nz
    inc (hl)
    ret

; Does the enemy IX touch the player?
hit_player:
    ld a, (hurt_timer)
    or a
    ret nz
    ld a, (PLAYER+O_TYPE)
    or a
    ret z
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    add a, 9
    cp 19
    ret nc
    ld a, (PLAYER+O_SY)
    sub (ix+O_SY)
    add a, 11
    cp 23
    ret nc
    ld a, 5
    call damage
    ld b, 3

; Take B units of the shield away.
hurt_player:
    ld a, (phase)
    cp PHASE_LEAVE
    ret nc
    ld a, 35
    ld (hurt_timer), a
    ld a, 8
    ld (shake), a
    ld a, SFX_HURT
    call play_sfx
    ld a, 2
    ld (hud_change), a
    ld hl, shield
    ld a, (hl)
    sub b
    ld (hl), a
    ret z                           ; The last unit holds until the next hit.
    ret nc
    ld (hl), 0
    ; Shot down.
    ld a, PHASE_DEAD
    ld (phase), a
    ld a, 110
    ld (phase_timer), a
    xor a
    ld (PLAYER+O_TYPE), a
    ld hl, 0
    call play_music
    ld a, SFX_BOMB
    call play_sfx
    ld bc, (PLAYER+O_X - 1)
    ld de, (PLAYER+O_Y)
    ld hl, $0000
    call spawn_boom
    ld hl, $08F8
    call spawn_boom
    ld hl, $F808
    call spawn_boom
    ld hl, $0A0A

; Create an explosion near X = B, Y = DE.  H = pixels to the right, L = below / 2.
spawn_boom:
    push bc
    push de
    push hl
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call find_free
    pop hl
    pop de
    pop bc
    ret nz
    ld (iy+O_TYPE), T_BOOM
    ld (iy+O_SPR), SPR_BOOM1
    call random
    and 7
    add a, 2
    ld (iy+O_TIMER), a
    ld a, b
    add a, h
    cp X_MAX
    jr c, _x_ok
    ld a, b
_x_ok:
    ld (iy+O_X), a
    ld (iy+O_Y), e
    ld a, d
    add a, l
    ld (iy+O_Y+1), a
    ret

; --- Enemy bullets -----------------------------------------------------------

; A = direction from IX to the player, 0-31: 0 is down, 8 is right.
angle_to_player:
    ld c, 0                         ; Bit 0: left, bit 1: up
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    jr nc, _right
    neg
    inc c
_right:
    ld d, a
    ld a, (PLAYER+O_SY)
    sub (ix+O_SY)
    jr nc, _down
    neg
    set 1, c
_down:
    ld e, a
    ; B = 1 if it is more sideways than down.
    ld b, 0
    cp d
    jr nc, _steep
    ld a, d
    ld d, e
    ld e, a
    inc b
_steep:
    ; H = 8 * D / E, with D <= E
    srl d
    srl e
    jr nz, _divide
    inc e
_divide:
    ld h, 0
    ld a, d
    rept 3
    add a, a
    sla h
    cp e
    jr c, $ + 4
    sub e
    inc h
    endm
    ld a, h
    inc a
    srl a                           ; Nearly the angle in units of 1/32.
    dec b
    jr nz, _octant
    neg
    add a, 8
_octant:
    bit 1, c
    jr z, _not_up
    neg
    add a, 16
_not_up:
    bit 0, c
    jr z, _not_left
    neg
_not_left:
    and 31
    ret

; HL = 96 times the sine of the angle A.
sine_of:
    and 31
    ld e, a
    and 15
    ld hl, sine
    add a, l
    ld l, a
    jr nc, _page
    inc h
_page:
    ld a, (hl)
    bit 4, e
    jr z, _positive
    neg
_positive:
    ld l, a
    rla
    sbc a, a
    ld h, a
    ret

; HL = 1.5 pixels per frame in 9.7 fixed point, times the sine of the angle A.
direction:
    call sine_of
    ld e, l
    ld d, h
    add hl, hl
    ; Faster in later sectors.
    sra d
    rr e
    sra d
    rr e
    ld a, (bullet_speed)
_faster:
    or a
    ret z
    add hl, de
    dec a
    jr _faster

; Create a bullet that flies in the direction A from the enemy IX.
shoot:
    ld c, a
    ld hl, ESHOTS
    ld b, ESHOT_COUNT
    call find_free
    ret nz
    ld (iy+O_TYPE), 1
    ld (iy+O_SPR), SPR_BALL
    ld b, 5
    ld a, (ix+O_TYPE)
    cp T_BOMBER
    jr nz, _middle
    ld b, 13
_middle:
    ld a, (ix+O_X)
    add a, b
    ld (iy+O_X), a
    ld a, (ix+O_Y)
    ld (iy+O_Y), a
    ld a, (ix+O_Y+1)
    add a, 3
    ld (iy+O_Y+1), a
    ld a, c
    call direction
    add hl, hl
    ld (iy+O_VX), l
    ld (iy+O_VX+1), h
    ld a, c
    add a, 8
    call direction
    ld (iy+O_VY), l
    ld (iy+O_VY+1), h
    ld a, SFX_ESHOT
    call play_sfx
    xor a                           ; Z: there is a new bullet in IY.
    ret

update_eshots:
    ld ix, ESHOTS
    ld b, ESHOT_COUNT
    ld hl, _update
    jp update_objects
_update:
    call move_shot
    ld a, (hurt_timer)
    or a
    ret nz
    ld a, (PLAYER+O_TYPE)
    or a
    ret z
    ; The player is only vulnerable in the middle.
    ld a, (PLAYER+O_X)
    ld c, a
    ld a, (ix+O_X)
    sub c
    cp 10
    ret nc
    ld a, (PLAYER+O_SY)
    ld c, a
    ld a, (ix+O_SY)
    sub c
    cp 12
    ret nc
    ld (ix+O_TYPE), 0
    ld a, (sector)
    inc a
    ld b, a
    jp hurt_player

; Move IX, and remove it at the edges.
move_shot:
    ld l, (ix+O_XF)
    ld h, (ix+O_X)
    ld e, (ix+O_VX)
    ld d, (ix+O_VX+1)
    add hl, de
    ld a, h
    cp SMALL_X_MAX + 1
    jr nc, _gone
    ld (ix+O_XF), l
    ld (ix+O_X), h
    call move_y
    ld a, (ix+O_SY)
    inc a
    ret nz
_gone:
    ld (ix+O_TYPE), 0
    ret

; --- Boss --------------------------------------------------------------------

boss_shield:
    db 110, 170, 220

spawn_boss:
    ; Only explosions are left here.  The targets on the ground stay.
    ld hl, ENEMIES
    ld b, ENEMY_COUNT
    call free_objects
    ld ix, ENEMIES
    ld hl, ENEMIES
    call find_free                  ; To clear it.
    ld (ix+O_TYPE), T_BOSS
    ld (ix+O_DIRTY), 0              ; Not in the frames in which the ground moves.
    ld (ix+O_X), 96
    ld (ix+O_Y+1), 1                ; 30 rows above the screen
    ld (ix+O_SY), 255
    ld (ix+O_SPR), SPR_BOSS
    ld (ix+O_VY), 100
    ld (ix+O_TIMER), 100
    ld a, (sector)
    ld e, a
    ld d, 0
    ld hl, boss_shield
    add hl, de
    ld a, (hl)
    ld (ix+O_HP), a
    ld (boss_hp), a
    ld hl, boss_parts
    ld b, 5
_part:
    push bc
    ld a, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ld de, ENEMIES
    call spawn_part
    pop hl
    pop bc
    djnz _part
    ret

boss_parts:
    db SPR_BOSS + 1, 16, 0
    db SPR_BOSS + 2, 32, 0
    db SPR_BOSS + 3, 0, 16
    db SPR_BOSS + 4, 16, 16
    db SPR_BOSS + 5, 32, 16

update_boss:
    ld a, (boss_hp)
    or a
    jp z, _falling
    ld a, (ix+O_HP)
    ld hl, boss_hp
    cp (hl)
    jr z, _no_change
    ld (hl), a
    ld a, 2
    ld (hud_change), a
_no_change:
    ld a, (ix+O_STATE)
    or a
    jr nz, _fight
    ; Arrive.
    call move
    ld a, (ix+O_SY)
    cp 255
    ret z
    cp 20
    ret c
    ld (ix+O_STATE), 1
    ld (ix+O_VY), 0
    ld (ix+O_VX), $90
    ret
_fight:
    ; Turn around at the edges, which depends on all the parts.
    ld a, (ix+O_X)
    cp X_MAX - 40
    jr c, _not_right
    ld (ix+O_VX), -$90
    ld (ix+O_VX+1), -1
_not_right:
    cp 8
    jr nc, _not_left
    ld (ix+O_VX), $90
    ld (ix+O_VX+1), 0
_not_left:
    call move
    ; The attack changes every 128 frames, with a short break.
    inc (ix+O_B)
    ld a, (ix+O_B)
    and $7F
    jr nz, _same_attack
    inc (ix+O_A)
_same_attack:
    cp 24
    ret c
    ld a, (sector)
    ld e, a
    add a, a
    add a, e
    ld e, a
    ld a, (ix+O_A)
    and 3
    cp 3
    jr c, _attack
    ld a, 1
_attack:
    add a, e
    ld e, a
    ld d, 0
    ld hl, boss_attacks
    add hl, de
    ld b, (hl)
    ; Shoot from the middle, 16 pixels to the right.
    ld a, (ix+O_X)
    push af
    add a, 16
    ld (ix+O_X), a
    call _shoot
    pop af
    ld (ix+O_X), a
    ret
_shoot:
    ld a, (ix+O_B)
    djnz _not_spiral
    ; A spiral, in both directions in the last sector.
    and 7
    ret nz
    ld hl, boss_angle
    ld a, (hl)
    add a, 3
    ld (hl), a
    push af
    call shoot
    pop bc
    ld a, (sector)
    cp 2
    ret nz
    ld a, b
    neg
    jp shoot
_not_spiral:
    djnz _fan
    ; Two shots from the sides.
    and 15
    ret nz
    call angle_to_player
    push af
    ld a, (ix+O_X)
    sub 14
    ld (ix+O_X), a
    pop af
    push af
    call shoot
    ld a, (ix+O_X)
    add a, 28
    ld (ix+O_X), a
    pop af
    jp shoot
_fan:
    and 31
    ret nz
    call angle_to_player
    ld c, a
    ld b, 2
    jp shoot_fan
_falling:
    ; Explosions all over it, until it is gone.
    call move_with_ground
    dec (ix+O_TIMER)
    jr z, _gone
    ld a, (ix+O_TIMER)
    and 7
    ret nz
    ld a, SFX_GROUND
    call play_sfx
    ld b, 40
    call random_below
    sub 4
    ld h, a
    ld b, 14
    call random_below
    ld l, a
    ld b, (ix+O_X)
    ld e, (ix+O_Y)
    ld d, (ix+O_Y+1)
    jp spawn_boom
_gone:
    ld a, SFX_BOMB
    call play_sfx
    ld a, 24
    ld (shake), a
    ld hl, $0500
    call earn
    jp explode

; 1 = spiral, 2 = twin shots, 3 = fan
boss_attacks:
    db 3, 2, 3
    db 1, 3, 2
    db 1, 2, 3

; The boss has no hit points left.
boss_hit:
    ld (ix+O_TIMER), 130
    xor a
    ld (boss_hp), a
    ld a, 2
    ld (hud_change), a
    ld (ix+O_VX), 0
    ld hl, 0
    call play_music
    jp clear_eshots

clear_eshots:
    ld hl, ESHOTS
    ld b, ESHOT_COUNT

; Remove the B objects from HL on.
free_objects:
    ld de, O_SIZE
_clear:
    ld (hl), 0
    add hl, de
    djnz _clear
    ret

; --- Player ------------------------------------------------------------------

init_player:
    ld ix, PLAYER
    ld (ix+O_TYPE), 1
    ld (ix+O_X), 120
    ld hl, 128 * (200 + 32)
    ld (ix+O_Y), l
    ld (ix+O_Y+1), h
    ld (ix+O_SY), 200
    ld (ix+O_SPR), SPR_SHIP
    xor a
    ld (hurt_timer), a
    ld (cooldown), a
    ld (shake), a
    ret

PLAYER_SPEED:       equ $0240       ; 2.25 pixels per frame
PLAYER_TOP:         equ 128 * (24 + 32)
PLAYER_BOTTOM:      equ 128 * (238 + 32)

update_player:
    ld ix, PLAYER
    ld a, (ix+O_TYPE)
    or a
    ret z
    ld a, (phase)
    cp PHASE_LEAVE
    jp z, _leave
    ld a, (input_state)
    ld c, a
    ld b, SPR_SHIP
    ld l, (ix+O_XF)
    ld h, (ix+O_X)
    ld de, PLAYER_SPEED
    bit BTN_LEFT, c
    jr z, _not_left
    ld b, SPR_BANK_LEFT
    or a
    sbc hl, de
    jr nc, _x_done
    ld hl, 0
    jr _x_done
_not_left:
    bit BTN_RIGHT, c
    jr z, _x_done
    ld b, SPR_BANK_RIGHT
    add hl, de
    ld a, h
    cp X_MAX
    jr c, _x_done
    ld hl, X_MAX * 256
_x_done:
    ld (ix+O_XF), l
    ld (ix+O_X), h
    ; Blink after a hit.
    ld hl, hurt_timer
    call count_down
    ld a, (hl)
    and 2
    jr z, _visible
    ld b, NONE
_visible:
    ld (ix+O_SPR), b

    ld l, (ix+O_Y)
    ld h, (ix+O_Y+1)
    ld de, PLAYER_SPEED / 2
    bit BTN_UP, c
    jr z, _not_up
    or a
    sbc hl, de
    ld de, PLAYER_TOP
    push hl
    or a
    sbc hl, de
    pop hl
    jr nc, _y_done
    ex de, hl
    jr _y_done
_not_up:
    bit BTN_DOWN, c
    jr z, _y_done
    add hl, de
    ld de, PLAYER_BOTTOM
    push hl
    or a
    sbc hl, de
    pop hl
    jr c, _y_done
    ex de, hl
_y_done:
    push bc
    call set_y
    pop bc

    ; Fire while the button is held.
    ld hl, cooldown
    call count_down
    ld a, (hl)
    or a
    jr nz, _no_fire
    bit BTN_A, c
    call nz, fire_cannon
_no_fire:
    ld a, (input_state)
    bit BTN_A, a
    jr z, _no_missile
    ld a, (missiles)
    or a
    jr z, _no_missile
    ld hl, missile_timer
    call count_down
    call z, fire_missile
_no_missile:
    ld a, (input_pressed)
    bit BTN_B, a
    ret z
    jp drop_bomb

_leave:
    ld (ix+O_SPR), SPR_SHIP
    ; Faster and faster.
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    ld de, -12
    add hl, de
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
    call move_y
    ld a, (ix+O_Y+1)
    cp 9
    ret nc
    ld (ix+O_TYPE), 0
    ld a, PHASE_DONE
    ld (phase), a
    ret

T_BULLET:           equ 1
T_MISSILE:          equ 2
T_SPARK:            equ 3

fire_cannon:
    ld a, SFX_SHOOT
    call play_sfx
    ld a, (cannon)
    ld b, a
    ld a, 8
    ld (cooldown), a
    ld a, b
    cp 3
    jr c, _straight
    ; To the sides, but only every other time.
    ld hl, cannon_turn
    inc (hl)
    bit 0, (hl)
    jr z, _straight
    ld c, a
    dec c
    dec c
    ld hl, $00C0
    call _shot
    ld hl, -$00C0
    call _shot
_straight:
    ld c, b
    ld hl, 0
; Create a shot with sideways speed HL and damage C.
_shot:
    push bc
    push hl
    ld hl, SHOTS
    ld b, SHOT_COUNT
    call find_free
    pop hl
    pop bc
    ret nz
    ld (iy+O_TYPE), T_BULLET
    ld (iy+O_VX), l
    ld (iy+O_VX+1), h
    ld (iy+O_HP), c
    ld a, c
    cp 2
    ld a, SPR_SHOT1
    jr c, _thin
    inc a
_thin:
    ld (iy+O_SPR), a
    ld hl, -10 * 128
    ld a, 4

; Put the new shot IY A pixels to the right of the ship, with vertical speed HL.
place_shot:
    ld (iy+O_VY), l
    ld (iy+O_VY+1), h
    add a, (ix+O_X)
    ld (iy+O_X), a
    ld a, (ix+O_SY)
    ld (iy+O_SY), a
    ld l, (ix+O_Y)
    ld h, (ix+O_Y+1)
    ld (iy+O_Y), l
    ld (iy+O_Y+1), h
    ret

fire_missile:
    ld a, (missiles)
    cp 2
    ld a, 44
    jr nz, _slow
    ld a, 24
_slow:
    ld (missile_timer), a
    ld hl, SHOTS
    ld b, SHOT_COUNT
    call find_free
    ret nz
    ld (iy+O_TYPE), T_MISSILE
    ld (iy+O_SPR), SPR_MISSILE
    ld (iy+O_HP), 4
    ld a, SFX_MISSILE
    call play_sfx
    ; From the left and the right wing in turn.
    ld hl, missile_side
    ld a, (hl)
    xor 1
    ld (hl), a
    ld hl, -$40
    ld a, 0
    jr z, _side
    ld a, 8
_side:
    jr place_shot

update_shots:
    ld ix, SHOTS
    ld b, SHOT_COUNT
    ld hl, _update
    jp update_objects
_update:
    dec a
    jp z, move_shot
    dec a
    jr z, _missile
    dec (ix+O_TIMER)
    ret nz
    ld (ix+O_TYPE), 0
    ret
_missile:
    ; Accelerate, and turn towards the target.
    ld a, (ix+O_VY+1)
    cp -5
    jr z, _fast
    ld l, (ix+O_VY)
    ld h, (ix+O_VY+1)
    ld de, -24
    add hl, de
    ld (ix+O_VY), l
    ld (ix+O_VY+1), h
_fast:
    ; Look for the lowest enemy that is still ahead.
    ld iy, ENEMIES
    ld bc, TARGET_COUNT * 256
_look:
    ld a, (iy+O_TYPE)
    dec a
    cp T_BOOM - 1
    jr nc, _no
    ld a, (iy+O_SY)
    cp c
    jr c, _no
    cp (ix+O_SY)
    jr nc, _no
    ld c, a
    ld h, (iy+O_X)
_no:
    ld de, O_SIZE
    add iy, de
    djnz _look
    ld a, c
    or a
    jr z, _go
    ld a, h
    add a, 4
    sub (ix+O_X)
    ld de, $0030
    jr nc, _turn
    ld de, -$0030
    neg
_turn:
    cp 6
    jr nc, _far
    ; Straight ahead: stop turning.
    ld hl, 0
    jr _set
_far:
    ld l, (ix+O_VX)
    ld h, (ix+O_VX+1)
    add hl, de
    ; At most 2 pixels per frame.
    ld a, h
    inc a
    inc a
    cp 4
    jr nc, _go
_set:
    ld (ix+O_VX), l
    ld (ix+O_VX+1), h
_go:
    jp move_shot

; Clear all bullets, and damage everything on the screen.
drop_bomb:
    ld hl, bombs
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ld a, 2
    ld (hud_change), a
    ld a, 24
    ld (shake), a
    ld a, SFX_BOMB
    call play_sfx
    ld a, 25
    ld (hurt_timer), a
    call clear_eshots
    ld ix, ENEMIES
    ld b, TARGET_COUNT
_next:
    ld a, (ix+O_TYPE)
    dec a
    cp T_BOOM - 1
    jr nc, _skip
    cp T_PART - 1
    jr z, _skip
    ld a, (ix+O_SY)
    cp 232                          ; Not in the lowest rows, see restore_area.
    jr nc, _skip
    push bc
    ld a, 16
    call damage
    pop bc
_skip:
    ld de, O_SIZE
    add ix, de
    djnz _next
    jp clear_eshots                 ; The mines have left some.

; --- Pickups -----------------------------------------------------------------

; Leave money or a repair kit behind at IX.
spawn_pickup:
    push hl
    ld hl, PICKUPS
    ld b, PICKUP_COUNT
    call find_free
    pop hl
    ret nz
    ld (iy+O_TYPE), 1
    ld (iy+O_SPR), SPR_COIN
    call random
    cp 90
    jr nc, _coin
    ld (iy+O_SPR), SPR_CROSS
_coin:
    ld a, (ix+O_X)
    add a, 4
    ld (iy+O_X), a
    ld a, (ix+O_Y)
    ld (iy+O_Y), a
    ld a, (ix+O_Y+1)
    ld (iy+O_Y+1), a
    ld (iy+O_VY), 110
    ret

update_pickups:
    ld ix, PICKUPS
    ld b, PICKUP_COUNT
    ld hl, _update
    jp update_objects
_update:
    call move_y
    ld a, (PLAYER+O_TYPE)
    or a
    ret z
    ld a, (PLAYER+O_X)
    sub (ix+O_X)
    add a, 18
    cp 28
    ret nc
    ld a, (PLAYER+O_SY)
    sub (ix+O_SY)
    add a, 18
    cp 28
    ret nc
    ld (ix+O_TYPE), 0
    ld a, SFX_PICKUP
    call play_sfx
    ld a, (ix+O_SPR)
    cp SPR_COIN
    ld hl, $0025
    jp z, earn
    ld a, 2
    ld (hud_change), a
    ld b, 2

; Repair B units of the shield.
repair:
    ld hl, shield_max
    ld a, (shield)
    add a, b
    cp (hl)
    jr c, _store
    ld a, (hl)
_store:
    ld (shield), a
    ret
