; --- The computer as a player ------------------------------------------------
;
; In every frame, it looks in one of the 8 directions, and gives points for what a shot would hit
; there.  After 8 frames it knows the best direction, and shoots there.  In between it walks to
; the other player, or to the flashbulb, and jumps when it cannot go on.

LOOK_STEPS:         equ 28

probe_steps:
    db 0, -4, 3, -3, 4, 0, 3, 3, 0, 4, -3, 3, -4, 0, -3, -3
; Frames that it waits before a shot, for every level.
cpu_rests:
    db 70, 31, REST_1

; Buttons for player IX: A = held, B = just pressed.
think:
    call want
    call probe
    ; Where to walk
    dec (ix + P_WALK_TIME)
    jp p, _same_way
    call random
    and $3F
    add a, 25
    ld (ix + P_WALK_TIME), a
    call random
    ld b, a
    and $C0
    jr z, _anywhere                 ; Sometimes it does something else.
    ld a, (ix + P_WANT)
    and 3
    ld b, a
    jr nz, _sideways
_anywhere:
    ld a, b
    and 1
    inc a
_sideways:
    ld (ix + P_WALK), a
_same_way:
    ld b, 0
    ld a, (ix + P_X + 1)
    cp (ix + P_LAST_X)
    ld (ix + P_LAST_X), a
    jr z, _stuck
    ld (ix + P_STUCK), b
    ; Up to the other player?
    ld a, (ix + P_WANT)
    ld c, $04
    bit 7, (ix + P_DOWN)
    jr z, _day
    ld c, $08
_day:
    and c
    jr z, _shoot
    call random
    and $1F
    jr nz, _shoot
    ld b, 1 << BTN_B
    jr _shoot
_stuck:
    inc (ix + P_STUCK)
    ld a, (ix + P_STUCK)
    cp 8
    jr c, _shoot
    cp 100
    jr c, _dig
    ld (ix + P_STUCK), b
    ld a, (ix + P_WALK)
    xor 3
    ld (ix + P_WALK), a
_dig:
    and $0F
    cp 8
    jr nz, _no_jump
    ld b, 1 << BTN_B
_no_jump:
    ; Open the way.
    ld a, (ix + P_WALK)
    ld hl, button_aims
    call add_hl_a
    ld a, (hl)
    ld (ix + P_TARGET), a
_shoot:
    ld a, (ix + P_CPU)
    ld hl, cpu_rests - 1
    call add_hl_a
    ld a, (ix + P_REST)
    cp (hl)
    ld a, (ix + P_WALK)
    ret c
    ; The easy one often misses.
    ld a, (ix + P_CPU)
    dec a
    jr nz, _aim
    call random
    rra
    jr c, _aim
    and 7
    jr _shot
_aim:
    ld a, (ix + P_TARGET)
_shot:
    ld hl, aim_buttons
    call add_hl_a
    ld a, (hl)
    or 1 << BTN_A
    ret

; P_WANT = buttons for the direction of the flashbulb, or else the other player.
want:
    call other_player
    ld d, (iy + P_X + 1)
    ld e, (iy + P_Y + 1)
    ld a, (bulb)
    or a
    jr z, _player
    ld de, (bulb_y)
_player:
    call position
    ld h, 0
    ld a, d
    sub c
    jr c, _left
    cp 12
    jr c, _vertical
    ld h, 1 << BTN_RIGHT
    jr _vertical
_left:
    cp -12
    jr nc, _vertical
    ld h, 1 << BTN_LEFT
_vertical:
    ld a, e
    sub b
    jr c, _up
    cp 12
    jr c, _done
    set BTN_DOWN, h
    jr _done
_up:
    cp -12
    jr nc, _done
    set BTN_UP, h
_done:
    ld (ix + P_WANT), h
    ret

; Look in the next direction.
probe:
    ld a, LOOK_STEPS
    ld (cpu_count), a
    ld a, (ix + P_PROBE)
    add a, a
    ld hl, probe_steps
    call add_hl_a
    ld d, (hl)
    inc hl
    ld e, (hl)
    call position
_look:
    call _step
    jr c, _nothing
    call solid
    jr nz, _found
    ld hl, cpu_count
    dec (hl)
    jr nz, _look
_nothing:
    xor a
    jr _compare
_found:
    ; Near is better,
    ld a, (cpu_count)
    rrca
    rrca
    and 7
    ld l, a
    call random
    and 3
    add a, l
    ld (cpu_points), a
    ; and so is the other player,
    push de
    call enemy_distance
    pop de
    cp 17
    jr nc, _far
    ld a, (iy + P_DEAD)
    or a
    ld a, 14
    call z, _add
_far:
    ; and when it wants to go there,
    ld a, (ix + P_WANT)
    ld hl, button_aims
    call add_hl_a
    ld a, (hl)
    cp (ix + P_PROBE)
    ld a, 5
    call z, _add
    ; and much of the wrong colour.
    call _deeper
    call _deeper
    call _deeper
    ld a, (cpu_points)
_compare:
    cp (ix + P_SCORE)
    jr c, _worse
    ld (ix + P_SCORE), a
    ld a, (ix + P_PROBE)
    ld (ix + P_BEST), a
_worse:
    ld a, (ix + P_PROBE)
    inc a
    and 7
    ld (ix + P_PROBE), a
    ; Day starts with up, and night with down, so that both prefer the same.
    bit 0, (ix + P_NUMBER)
    jr z, _day
    sub 4
_day:
    or a
    ret nz
    ld (ix + P_SCORE), a
    ld a, (ix + P_BEST)
    ld (ix + P_TARGET), a
    ret
_deeper:
    call _step
    ret c
    call _step
    ret c
    call solid
    ret z
    ld a, 3
_add:
    ld hl, cpu_points
    add a, (hl)
    ld (hl), a
    ret
_step:
    ; Carry if this is outside of the arena.
    ld a, c
    add a, d
    ld c, a
    sbc a, a
    xor d
    jp m, _outside
    ld a, b
    add a, e
    ld b, a
    cp ARENA_TOP
    ret
_outside:
    scf
    ret

