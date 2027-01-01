; --- Rules -------------------------------------------------------------------

MODE_TOUR:          equ 0
MODE_CPU:           equ 1
MODE_HUMAN:         equ 2
MODE_SOLO:          equ 3

STATE_SERVE:        equ 0           ; The ball waits in the middle.
STATE_PLAY:         equ 1
STATE_POINT:        equ 2           ; A point was made.
STATE_OVER:         equ 3

COURT_OPEN:         equ 0
COURT_BRICKS:       equ 1
COURT_PILLARS:      equ 2
COURT_VORTEX:       equ 3
COURT_GATES:        equ 4
COURT_PORTALS:      equ 5
COURT_BUMPERS:      equ 6
COURTS:             equ 7

TOP:                equ 28          ; First and last row between the walls, last one + 1.
BOTTOM:             equ 228
MIDDLE:             equ 128
WALL:               equ 4           ; Thickness.
BALL:               equ 8           ; Size of the ball.
HUD_ROW:            equ 12
TEXT_ROW:           equ 236
DIGITS_ROW:         equ 44

PADDLE_WIDTH:       equ 6
PADDLE_HEIGHT:      equ 32
PADDLE_LEFT:        equ 16
PADDLE_RIGHT:       equ 256 - 16 - PADDLE_WIDTH
PADDLE_SPEED:       equ $0440       ; Of a human.
PADDLE_START:       equ $00B0       ; Gained in every frame.
EFFECT_TIME:        equ 50 * 12

LUNGE_TIME:         equ 40          ; Until the next one is possible.
SMASH_TIME:         equ 10          ; Hits are smashes for this long.

SPEED_START:        equ $0110       ; Horizontal speed of the ball, per step.
SPEED_MORE:         equ 9           ; Gained with every hit.
SPEED_MAX:          equ $0270
VERTICAL_MAX:       equ 3           ; In whole pixels.
PULL:               equ 5           ; Of the vortex.
PULL_MORE:          equ 10          ; Against ORBIT.

; What is special about an opponent in the tournament.
TRICK_NONE:         equ 0
TRICK_LOB:          equ 1           ; Hits the ball up or down.
TRICK_SLICE:        equ 2           ; Every hit spins.
TRICK_TURBO:        equ 3           ; Every third hit is a smash.
TRICK_ORBIT:        equ 4           ; The vortex is stronger.
TRICK_SHIELD:       equ 5           ; Has a new shield for every point.
LOB_SPEED:          equ $01D0       ; Vertical speed.
SLICE_SPIN:         equ 7

; Types of obstacles.
BRICK:              equ 1
PILLAR:             equ 2
GATE:               equ 3
PORTAL:             equ 4
BUMPER:             equ 5
LIT_TIME:           equ 10

LIVES:              equ 3
WALL_START:         equ 240         ; In a solo game.
WALL_END:           equ 192

ITEM_NONE:          equ 0
ITEM_GROW:          equ 1
ITEM_SHRINK:        equ 2           ; The other player.
ITEM_BALLS:         equ 3
ITEM_SHIELD:        equ 4
ITEM_POWER:         equ 5
ITEMS:              equ 5

; --- Ball --------------------------------------------------------------------
;
; IX = ball in all of these.  The first two are also used by the computer to look ahead.

; Spin and the vortex change the vertical speed, once per frame.
bend_ball:
    ld a, (court)
    cp COURT_VORTEX
    jr nz, _spin
    ld a, (ix + B_X + 1)
    sub 68
    cp 112
    jr nc, _spin
    ld a, (ix + B_Y + 1)
    sub MIDDLE - BALL / 2
    jr z, _spin
    ld a, (pull)
    ld e, a
    ld d, 0
    jr c, _pull
    cpl                             ; The other way.
    ld e, a
    dec d
    inc de
_pull:
    call push_ball
_spin:
    ld a, (ix + B_SPIN)
    or a
    ret z
    ld e, a
    rla
    sbc a, a
    ld d, a

; Add DE to the vertical speed, up to the limit.
push_ball:
    ld l, (ix + B_VY)
    ld h, (ix + B_VY + 1)
    add hl, de
    ld a, h
    add a, VERTICAL_MAX
    cp VERTICAL_MAX * 2
    jr c, _store
    bit 7, h
    ld hl, VERTICAL_MAX * 256 - 1
    jr z, _store
    ld hl, -VERTICAL_MAX * 256
_store:
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
    ret

; One step, and the walls at the top and the bottom.  Carry is clear if it hit one.
move_ball:
    ld l, (ix + B_X)
    ld h, (ix + B_X + 1)
    ld e, (ix + B_VX)
    ld d, (ix + B_VX + 1)
    add hl, de
    ld (ix + B_X), l
    ld (ix + B_X + 1), h
    ld l, (ix + B_Y)
    ld h, (ix + B_Y + 1)
    ld e, (ix + B_VY)
    ld d, (ix + B_VY + 1)
    add hl, de
    ld (ix + B_Y), l
    ld (ix + B_Y + 1), h
    ld a, h
    cp TOP
    ld h, TOP
    jr c, _wall
    cp BOTTOM - BALL + 1
    ret c
    ld h, BOTTOM - BALL
_wall:
    ld (ix + B_Y + 1), h
    ; The spin turns around, and becomes weaker.
    ld a, (ix + B_SPIN)
    neg
    sra a
    ld (ix + B_SPIN), a
    ld a, h
    cp TOP
    jr z, bounce_down

; Let the ball move up or down from now on.  Carry is clear afterwards.
bounce_up:
    bit 7, (ix + B_VY + 1)
    call z, turn_vertical
    or a
    ret
bounce_down:
    bit 7, (ix + B_VY + 1)
    call nz, turn_vertical
    or a
    ret
turn_vertical:
    ld l, (ix + B_VY)
    ld h, (ix + B_VY + 1)
    call negate
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
    ret

bounce_left:
    bit 7, (ix + B_VX + 1)
    ret nz
    jr turn_ball
bounce_right:
    bit 7, (ix + B_VX + 1)
    ret z
turn_ball:
    ld l, (ix + B_VX)
    ld h, (ix + B_VX + 1)
    call negate
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    ret

; Everything that happens to a ball in one step.
step_ball:
    ld a, (ix + B_ON)
    or a
    ret z
    ld a, (ix + B_X + 1)
    ld (ix + B_BEFORE), a
    call move_ball
    jr c, _no_wall
    ld a, SFX_WALL
    call play_sfx
    ld b, 3
    call sparks
_no_wall:
    ld a, (ix + B_X + 1)
    cp 72
    jr c, _paddle
    cp 184
    jp c, touch_obstacles
_paddle:
    ld iy, player1
    bit 7, (ix + B_VX + 1)
    jr nz, _check
    ld iy, player2
    ld a, (mode)
    cp MODE_SOLO
    jp z, solo_wall
_check:
    ; Do they overlap?
    ld a, (iy + P_X)
    add a, PADDLE_WIDTH - 1
    cp (ix + B_X + 1)
    jr c, _goal
    ld a, (ix + B_X + 1)
    add a, BALL - 1
    cp (iy + P_X)
    jr c, _goal
    ld a, (ix + B_Y + 1)
    add a, BALL - 1
    cp (iy + P_Y + 1)
    jr c, _goal
    ld a, (iy + P_Y + 1)
    add a, (iy + P_HEIGHT)
    dec a
    cp (ix + B_Y + 1)
    jp nc, hit_ball
_goal:
    ld a, (ix + B_X + 1)
    bit 0, (iy + P_SIDE)
    jr nz, _right
    cp 9
    ret nc
    bit 0, (iy + P_SHIELD)
    jr nz, _shield
    cp 4
    ret nc
    jp ball_lost
_right:
    cp 256 - 8 - BALL
    ret c
    bit 0, (iy + P_SHIELD)
    jr nz, _shield
    cp 256 - 4 - BALL
    ret c
    jp ball_lost
_shield:
    ld (iy + P_SHIELD), 0
    call draw_shield
    ld a, SFX_SHIELD
    call play_sfx
    ld b, 10
    call sparks
    ld a, (iy + P_SIDE)
    ld (ix + B_LAST), a
    ld (ix + B_FIRE), 0
    ld l, (ix + B_VX)
    ld h, (ix + B_VX + 1)
    jp turn_ball

; The paddle IY hits the ball.
hit_ball:
    ; A little faster every time.
    ld hl, (speed)
    ld de, SPEED_MORE
    add hl, de
    ld de, SPEED_MAX
    or a
    sbc hl, de
    add hl, de
    jr nc, _fastest
    ld (speed), hl
_fastest:
    ld (ix + B_FIRE), 0
    ld a, (iy + P_LUNGE)
    cp LUNGE_TIME - SMASH_TIME
    ld hl, (speed)
    jr nc, _smash
    bit 0, (iy + P_POWER)
    jr z, _normal
_smash:
    ld d, h
    ld e, l
    srl d
    rr e
    add hl, de                      ; One and a half times as fast.
    ld (ix + B_FIRE), 1
    ld (iy + P_POWER), 0
_normal:
    push hl
    ; The angle depends on the distance from the centre of the paddle: vertical speed =
    ; distance * speed / 32.
    ld b, 4
_divide:
    srl h
    rr l
    djnz _divide
    ex de, hl
    ld a, (iy + P_HEIGHT)
    srl a
    add a, (iy + P_Y + 1)
    neg
    add a, (ix + B_Y + 1)
    add a, BALL / 2
    call multiply
    sra h
    rr l
    ; A moving paddle takes the ball with it, and makes it spin.
    ld e, (iy + P_SPEED)
    ld d, (iy + P_SPEED + 1)
    ld b, d
    srl d
    rr e
    srl d
    rr e
    bit 0, (iy + P_DOWN)
    jr nz, _down
    ld a, b
    neg
    ld b, a
    or a
    sbc hl, de
    jr _spin
_down:
    add hl, de
_spin:
    ld (ix + B_SPIN), b
    ld (ix + B_VY), 0
    ld (ix + B_VY + 1), 0
    ex de, hl
    call push_ball
    ld a, (trick)
    or a
    call nz, play_trick
    pop hl
    ; Away from the paddle.
    ld a, (iy + P_X)
    bit 0, (iy + P_SIDE)
    jr nz, _right
    add a, PADDLE_WIDTH + BALL
    jr _place
_right:
    call negate
    ld a, (iy + P_X)
_place:
    sub BALL
    ld (ix + B_X + 1), a
    ld (ix + B_X), 0
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    ld a, (iy + P_SIDE)
    ld (ix + B_LAST), a
    ld (iy + P_FLASH), 6
    ; Count the rally.
    ld hl, rally
    inc (hl)
    jr nz, _count
    dec (hl)
_count:
    ld hl, rally_text
    call increase
    ld hl, rally_text
    ld de, longest
    call keep_larger
    ld a, (mode)
    cp MODE_SOLO
    jr nz, _versus
    ld hl, hits
    call increase
    ld a, (rally)
    and 7
    call z, move_wall
_versus:
    call update_music
    call draw_rally
    ld a, (ix + B_FIRE)
    or a
    jr nz, _hard
    call tune_hit
    ld a, SFX_HIT
    ld b, 5
    jr _effects
_hard:
    ld a, 6
    ld (shake), a
    ld a, SFX_SMASH
    ld b, 14
_effects:
    call play_sfx
    call sparks
    ; The other player has to react to this.
    push iy
    ld a, (iy + P_SIDE)
    ld iy, player2
    or a
    jr z, _other
    ld iy, player1
_other:
    call plan_reply
    pop iy
    ret

; The opponent in the tournament has hit the ball IX: change its flight.  A = trick
play_trick:
    bit 0, (iy + P_SIDE)
    ret z
    dec a
    jr z, _lob
    dec a
    jr z, _slice
    dec a
    ret nz
    ; The paddle blinks before the smash, as with the item.
    ld hl, trick_count
    inc (hl)
    ld a, (hl)
    cp 2
    jr z, _power
    ret c
    ld (hl), 0
    ret
_power:
    ld (iy + P_POWER), 1
    ret
_lob:
    call random
    rrca
    ld hl, LOB_SPEED
    call c, negate
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
    ret
_slice:
    call random
    rrca
    ld a, SLICE_SPIN
    jr c, _spin
    neg
_spin:
    ld (ix + B_SPIN), a
    ret

; In a solo game, there is a wall on the right.
solo_wall:
    ld a, (wall_x)
    sub BALL
    cp (ix + B_X + 1)
    ret nc
    ld (ix + B_X + 1), a
    ld (ix + B_FIRE), 0
    ld a, SFX_WALL
    call play_sfx
    ld b, 5
    call sparks
    call random_push
    ; At the normal speed again.
    ld hl, (speed)
    call negate
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    ret

; Change the vertical speed a little.
random_push:
    call random
    and $7F
    sub $40
    ld e, a
    rla
    sbc a, a
    ld d, a
    jp push_ball

; Check the obstacles, and bounce.
touch_obstacles:
    ld a, (obstacle_count)
    or a
    ret z
    ld b, a
    ld c, (ix + B_X + 1)
    ld d, (ix + B_Y + 1)
    ld hl, OBSTACLES
_loop:
    push hl
    ld a, (hl)
    or a
    jr z, _next
    inc hl
    ld a, (hl)                      ; Left
    cp c
    jr nc, _next
    inc hl
    ld a, c
    cp (hl)                         ; Right
    jr nc, _next
    inc hl
    ld a, (hl)                      ; Top
    cp d
    jr nc, _next
    inc hl
    ld a, d
    cp (hl)                         ; Bottom
    jr c, _touch
_next:
    pop hl
    ld a, O_SIZE
    call add_hl_a
    djnz _loop
    ret
_touch:
    pop iy
    ld a, (iy + O_TYPE)
    cp PORTAL
    jp z, enter_portal
    ; It came from the side if it was next to it before.
    ld a, (ix + B_BEFORE)
    ld e, (iy + O_LEFT)
    cp e
    jr z, _left
    jr c, _left
    ld e, (iy + O_RIGHT)
    cp e
    jr c, _vertical
    call bounce_right
    jr _side
_left:
    call bounce_left
_side:
    ld (ix + B_X + 1), e
    call random_push                ; Never the same way forever.
    jr _bounced
_vertical:
    ld a, (iy + O_TOP)
    ld e, (iy + O_BOTTOM)
    add a, e
    rra
    cp d
    jr nc, _up
    call bounce_down
    jr _bounced
_up:
    ld e, (iy + O_TOP)
    call bounce_up
_bounced:
    ld (ix + B_FIRE), 0
    ld a, (iy + O_TYPE)
    cp BUMPER
    jp z, kick_ball
    dec a
    jr nz, _solid
    ; Bricks break.
    ld (iy + O_TYPE), 0
    ld a, (iy + O_TOP)
    add a, BALL
    ld b, a
    ld a, (iy + O_RIGHT)
    rrca
    rrca
    rrca
    and $1F
    dec a
    ld c, a
    ld de, $0E01
    xor a
    call fill_area
    ld a, SFX_BRICK
    call play_sfx
    ld b, 10
    jp sparks
_solid:
    ld a, SFX_WALL
    call play_sfx
    ld b, 4

; B sparks fly away from the ball.  Keeps everything except for AF, BC, DE and HL.
sparks:
    ld a, (ix + B_X + 1)
    add a, BALL / 2
    ld d, a
    ld a, (ix + B_Y + 1)
    add a, BALL / 2
    ld e, a

; B sparks at column D, row E.  Keeps everything except for AF, B and HL.
sparks_at:
    push iy
    push de
_spark:
    push bc
    ld a, (particle_next)
    inc a
    and PARTICLE_COUNT - 1
    ld (particle_next), a
    ld c, a
    add a, a
    add a, c
    add a, a
    add a, c                        ; D_SIZE
    ld c, a
    ld b, 0
    ld iy, PARTICLES
    add iy, bc
    ld (iy + D_X + 1), d
    ld (iy + D_Y + 1), e
    call random
    and 15
    add a, 10
    ld (iy + D_LIFE), a
    call random
    sra a
    ld (iy + D_VX), a
    call random
    sra a
    ld (iy + D_VY), a
    pop bc
    djnz _spark
    pop de
    pop iy
    ret

; The ball IX flies into the portal IY, and goes on from the other one with the same speed.
enter_portal:
    ld b, 6
    call sparks
    ld a, (ix + B_Y + 1)
    sub (iy + O_TOP)
    ld c, a
    ld de, O_SIZE
    ld a, iyl
    or a
    jr z, _other
    ld de, -O_SIZE
_other:
    add iy, de
    ld a, (iy + O_TOP)
    add a, c
    ld (ix + B_Y + 1), a
    ld a, (iy + O_RIGHT)
    bit 7, (ix + B_VX + 1)
    jr z, _side
    ld a, (iy + O_LEFT)
_side:
    ld (ix + B_X + 1), a
    ld (ix + B_X), 0
    ld b, 6
    call sparks
    ; The computer has to think again.
    xor a
    ld (player1 + P_BALL + B_ON), a
    ld (player2 + P_BALL + B_ON), a
    ld a, SFX_PORTAL
    jp play_sfx

; The ball IX has bounced from the bumper IY, which makes it faster, and sends it up or down
; depending on where it was hit.
kick_ball:
    ld a, (iy + O_TOP)
    add a, (BALL + 24) / 2          ; Row of a ball in the middle.
    ld e, a
    ld a, (ix + B_Y + 1)
    sub e
    ld l, a
    rla
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    call push_ball
    ld hl, (speed)
    ld d, h
    ld e, l
    srl d
    rr e
    srl d
    rr e
    add hl, de
    bit 7, (ix + B_VX + 1)
    call nz, negate
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    ld b, 8
    call sparks
    ld a, SFX_BUMPER
    call play_sfx
    ; Light it.
    ld a, iyl
    ld c, -1
_find:
    inc c
    sub O_SIZE
    jr nc, _find
    ld b, 0
    ld hl, bumper_timers
    add hl, bc
    ld (hl), LIT_TIME
    ld a, c
    ld hl, gfx_bumper + 128

; Draw the picture at HL for bumper A.  Keeps IX and IY.
draw_bumper:
    push hl
    add a, a
    ld hl, bumper_data
    call add_hl_a
    ld c, (hl)
    inc hl
    ld b, (hl)
    pop hl
    ld de, $2004
    jp draw_picture

; Lit bumpers get dark again.
update_bumpers:
    ld hl, bumper_timers
    ld c, 0
_bumper:
    ld a, (hl)
    or a
    jr z, _next
    dec (hl)
    jr nz, _next
    push hl
    push bc
    ld a, c
    ld hl, gfx_bumper
    call draw_bumper
    pop bc
    pop hl
_next:
    inc hl
    inc c
    ld a, c
    cp BUMPERS
    jr nz, _bumper
    ret

; One new picture of a portal in every second frame.
draw_portals:
    ld a, (blink)
    rra
    ret c
    rra
    ld bc, PORTAL_1
    jr nc, _first
    ld bc, PORTAL_2
_first:
    and 3
    ld hl, gfx_portal
    jr z, _found
    ld de, 80
_phase:
    add hl, de
    dec a
    jr nz, _phase
_found:
    ld de, $2802
    jp draw_picture

; The ball got past the paddle IY.
ball_lost:
    ld (ix + B_ON), 0
    ld b, 24
    call sparks
    ld a, 14
    ld (shake), a
    ld a, SFX_LOST
    call play_sfx
    ld a, (state)
    cp STATE_OVER
    ret z                           ; More than one at the same time.
    ld a, (mode)
    cp MODE_SOLO
    jr z, _solo
    ld a, (iy + P_SIDE)
    ld (server), a
    ld iy, player2
    or a
    jr z, _score
    ld iy, player1
_score:
    inc (iy + P_SCORE)
    ld a, 60
    ld (digits_timer), a
    ld d, $FF
    call draw_score
    ld a, (goal_points)
    cp (iy + P_SCORE)
    jr nz, _more
    ld a, (iy + P_SIDE)
    ld (winner), a
_over:
    ld a, STATE_OVER
    jr _state
_solo:
    ; A life is lost with the last ball.
    call count_balls
    ret nz
    dec (iy + P_SCORE)
    ld d, $FF
    call draw_score
    ld a, (iy + P_SCORE)
    or a
    jr z, _over
_more:
    call count_balls
    ret nz                          ; Go on with the others.
    ld a, STATE_POINT
_state:
    ld (state), a
    ld a, 70
    ld (state_timer), a
    ret

; NZ if there are any balls left.
count_balls:
    ld a, (balls + B_ON)
    ld hl, balls + B_SIZE + B_ON
    or (hl)
    ld hl, balls + 2 * B_SIZE + B_ON
    or (hl)
    ret

; --- Players -----------------------------------------------------------------

; Move the paddle IX.
update_player:
    ld a, (ix + P_CPU)
    or a
    call nz, think
    ld a, (ix + P_FLASH)
    or a
    jr z, _lunge
    dec (ix + P_FLASH)
_lunge:
    ld a, (ix + P_LUNGE)
    or a
    jr nz, _lunging
    ld a, (ix + P_PRESSED)
    and BUTTONS_AB
    jr z, _place
    ld a, SFX_SWING
    call play_sfx
    ld a, LUNGE_TIME + 1
_lunging:
    dec a
    ld (ix + P_LUNGE), a
_place:
    ; Forward for a moment, or back a little after a hit.
    ld hl, lunge_offsets
    sub LUNGE_TIME - LUNGE_OFFSETS
    jr nc, _table
    ld a, (ix + P_FLASH)
    srl a
    neg
    jr _offset
_table:
    call add_hl_a
    ld a, (hl)
_offset:
    ld b, a
    ld a, PADDLE_LEFT
    bit 0, (ix + P_SIDE)
    jr z, _side
    ld a, PADDLE_RIGHT
    sub b
    sub b
_side:
    add a, b
    ld (ix + P_X), a

    ; Up and down, faster and faster.
    ld l, (ix + P_SPEED)
    ld h, (ix + P_SPEED + 1)
    ld a, (ix + P_INPUT)
    ld c, 0
    bit BTN_UP, a
    jr nz, _held
    inc c
    bit BTN_DOWN, a
    jr nz, _held
    srl h
    rr l
    jr _move
_held:
    ld a, (ix + P_DOWN)
    cp c
    jr z, _same
    ld hl, 0
    ld (ix + P_DOWN), c
_same:
    ld de, PADDLE_START
    add hl, de
    ld e, (ix + P_TOP_SPEED)
    ld d, (ix + P_TOP_SPEED + 1)
    or a
    sbc hl, de
    add hl, de
    jr c, _move
    ex de, hl
_move:
    ld (ix + P_SPEED), l
    ld (ix + P_SPEED + 1), h
    bit 0, (ix + P_DOWN)
    call z, negate
    ld e, (ix + P_Y)
    ld d, (ix + P_Y + 1)
    add hl, de

    ; Become longer or shorter, from the centre.
    ld a, (ix + P_EFFECT)
    or (ix + P_EFFECT + 1)
    jr z, _size
    ld e, (ix + P_EFFECT)
    ld d, (ix + P_EFFECT + 1)
    dec de
    ld (ix + P_EFFECT), e
    ld (ix + P_EFFECT + 1), d
    ld a, d
    or e
    jr nz, _size
    ld a, (ix + P_BASE_HEIGHT)
    ld (ix + P_GOAL_HEIGHT), a
_size:
    ld a, (ix + P_HEIGHT)
    cp (ix + P_GOAL_HEIGHT)
    jr z, _limits
    jr c, _grow
    sub 2
    ld b, 1
    jr _resize
_grow:
    add a, 2
    ld b, -1
_resize:
    ld (ix + P_HEIGHT), a
    ld a, h
    add a, b
    ld h, a
_limits:
    ld a, h
    cp TOP + 2
    jr nc, _bottom
    ld hl, 256 * (TOP + 2)
    jr _stop
_bottom:
    ld a, BOTTOM - 2
    sub (ix + P_HEIGHT)
    cp h
    jr nc, _store
    ld h, a
    ld l, 0
_stop:
    ld (ix + P_SPEED), 0
    ld (ix + P_SPEED + 1), 0
_store:
    ld (ix + P_Y), l
    ld (ix + P_Y + 1), h
    ret

lunge_offsets:                      ; From the last frame to the first one.
    db 0, 1, 1, 2, 3, 4, 6, 8, 10, 11, 11, 10, 7, 3
LUNGE_OFFSETS:      equ $ - lunge_offsets - 1

; --- Items -------------------------------------------------------------------

update_item:
    ld a, (menu_values + MENU_ITEMS)
    or a
    ret nz
    ld hl, (item_timer)
    ld a, h
    or l
    jr z, _change
    dec hl
    ld (item_timer), hl
    ld a, (item)
    or a
    ret z
    ; Up and down.
    ld a, (blink)
    and 3
    jr nz, _touch
    ld hl, item_y
    ld a, (blink)
    and $40
    jr z, _down
    dec (hl)
    jr _touch
_down:
    inc (hl)
_touch:
    ld ix, balls
    ld b, BALLS
_ball:
    ld a, (ix + B_ON)
    or a
    jr z, _next
    ld a, (ix + B_LAST)
    cp 2
    jr z, _next
    ld a, (item_x)
    sub (ix + B_X + 1)
    add a, 16 + 1                   ; -8 < distance < 16
    cp 24 + 2
    jr nc, _next
    ld a, (item_y)
    sub (ix + B_Y + 1)
    add a, 16 + 1
    cp 24 + 2
    jr c, take_item
_next:
    ld de, B_SIZE
    add ix, de
    djnz _ball
    ret
_change:
    ; Appear or disappear.
    ld a, (item)
    or a
    jr nz, remove_item
    ld a, 97
    call random_below
    add a, 72
    ld (item_x), a
    ld a, 130
    call random_below
    add a, TOP + 18
    ld (item_y), a
    ld a, ITEMS
    call random_below
    inc a
    ld (item), a
    ld hl, 50 * 9
    ld (item_timer), hl
    ret
remove_item:
    xor a
    ld (item), a
next_item:
    call random
    ld l, a
    ld h, 0
    ld de, 50 * 3
    add hl, de
    ld (item_timer), hl
    ret

; The ball IX hit the item.
take_item:
    ld a, (item_x)
    add a, 8
    ld d, a
    ld a, (item_y)
    add a, 8
    ld e, a
    ld b, 16
    call sparks_at
    ld a, SFX_ITEM
    call play_sfx
    ld a, (item)
    ld c, a
    call remove_item
    ld iy, player1
    ld hl, player2
    ld a, (ix + B_LAST)
    or a
    jr z, _owner
    ld iy, player2
    ld hl, player1
_owner:
    ; HL = the other one
    dec c
    jr z, _grow
    dec c
    jr z, _shrink
    dec c
    jr z, split_ball
    dec c
    jr z, _shield
    ld (iy + P_POWER), 1
    ret
_shield:
    ld (iy + P_SHIELD), 1
    jp draw_shield
_shrink:
    ld a, (mode)
    cp MODE_SOLO
    jr z, _grow                     ; There is nobody else.
    push hl
    pop iy
    ld a, (iy + P_BASE_HEIGHT)
    srl a
    add a, 2
    jr _size
_grow:
    ld a, (iy + P_BASE_HEIGHT)
    ld b, a
    srl a
    add a, b
_size:
    and $FE
    ld (iy + P_GOAL_HEIGHT), a
    ld (iy + P_EFFECT), EFFECT_TIME & 255
    ld (iy + P_EFFECT + 1), EFFECT_TIME / 256
    ret

; Make up to 3 balls out of the ball IX.
split_ball:
    ld iy, balls
    ld b, BALLS
    ld hl, $00A0
_ball:
    ld a, (iy + B_ON)
    or a
    jr nz, _next
    push bc
    push hl
    push ix
    pop hl
    push iy
    pop de
    ld bc, B_SIZE
    ldir
    pop de
    push de
    push ix
    push iy
    pop ix
    call push_ball
    pop ix
    pop hl
    call negate
    pop bc
_next:
    ld de, B_SIZE
    add iy, de
    djnz _ball
    ret

; --- Match -------------------------------------------------------------------

; One frame of the game, except for the input and the display.
update_match:
    ld ix, player1
    call update_player
    ld a, (mode)
    cp MODE_SOLO
    ld ix, player2
    call nz, update_player
    call update_gates
    ld a, (court)
    cp COURT_VORTEX
    push af
    call z, draw_vortex
    pop af
    cp COURT_PORTALS
    push af
    call z, draw_portals
    pop af
    cp COURT_BUMPERS
    call z, update_bumpers
    call update_particles
    ld hl, digits_timer
    ld a, (hl)
    or a
    jr z, _state
    dec (hl)
    call z, draw_scores
_state:
    ld a, (state)
    or a
    jr z, serve
    dec a
    jr z, play
    ; Wait after a point.
    ld hl, state_timer
    dec (hl)
    ret nz
    dec a
    jr z, new_ball
    ld (hl), 1                      ; Over: the main loop does the rest.
    ret

play:
    ld ix, balls
    ld b, BALLS
_ball:
    push bc
    ld a, (ix + B_ON)
    or a
    jr z, _next
    ; Trail
    push ix
    pop hl
    ld de, B_TRAIL + 7
    add hl, de
    ld d, h
    ld e, l
    dec hl
    dec hl
    ld bc, 6
    lddr
    ld a, (ix + B_Y + 1)
    ld (ix + B_TRAIL), a
    ld a, (ix + B_X + 1)
    ld (ix + B_TRAIL + 1), a
    ld a, (ix + B_FIRE)
    or a
    ld b, 1
    call nz, sparks
    call bend_ball
    call step_ball
    call step_ball
_next:
    pop bc
    ld de, B_SIZE
    add ix, de
    djnz _ball
    jp update_item

serve:
    ld hl, state_timer
    dec (hl)
    ret nz
    ld a, STATE_PLAY
    ld (state), a
    ld a, SFX_SERVE
    call play_sfx
    ld iy, player1
    ld a, (server)
    or a
    jr z, _reply
    ld iy, player2
_reply:
    jp plan_reply

; Put a ball in the middle, for the player who lost the last point.
new_ball:
    ld a, (court)
    cp COURT_BRICKS
    call z, place_bricks
    ld a, (trick)
    cp TRICK_SHIELD
    jr nz, _no_shield
    ld iy, player2
    ld (iy + P_SHIELD), 1
    call draw_shield
_no_shield:
    ld a, STATE_SERVE
    ld (state), a
    ld a, 50
    ld (state_timer), a
    ld hl, 0
    ld (rally_text), hl
    xor a
    ld (rally), a
    call update_music
    call draw_rally
    ld hl, (speed_start)
    ld (speed), hl
    ld hl, balls
    ld de, balls + 1
    ld bc, B_SIZE * BALLS - 1
    ld (hl), 0
    ldir
    ld ix, balls
    inc (ix + B_ON)
    ld (ix + B_X + 1), MIDDLE - BALL / 2
    ld (ix + B_Y + 1), MIDDLE - BALL / 2
    ld a, (court)
    cp COURT_BRICKS
    jr nz, _centre
    ; Not between the bricks.
    ld a, (server)
    or a
    ld a, MIDDLE - BALL / 2 - 40
    jr z, _side
    add a, 80
_side:
    ld (ix + B_X + 1), a
_centre:
    ld (ix + B_LAST), 2
    ld b, 4
    push ix
    pop hl
    ld de, B_TRAIL
    add hl, de
_trail:
    ld (hl), MIDDLE - BALL / 2
    inc hl
    ld a, (ix + B_X + 1)
    ld (hl), a
    inc hl
    djnz _trail
    ; Not straight ahead, which would be boring.
    call random
    and $7F
    add a, $30
    ld l, a
    ld h, 0
    rrca
    call c, negate
    ex de, hl
    call push_ball
    ld hl, (speed)
    ld a, (server)
    or a
    call z, negate
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    ret

update_gates:
    ld a, (court)
    cp COURT_GATES
    ret nz
    ld hl, OBSTACLES + O_TOP
    ld de, gate_down
    call _gate
    ld hl, OBSTACLES + O_SIZE + O_TOP
    inc de
_gate:
    ld a, (de)
    or a
    jr nz, _down
    dec (hl)
    ld a, (hl)
    inc hl
    dec (hl)
    cp TOP - BALL + 4
    ret nz
    inc a
    ld (de), a
    ret
_down:
    inc (hl)
    inc hl
    inc (hl)
    ld a, (hl)
    cp BOTTOM - 4
    ret nz
    xor a
    ld (de), a
    ret

update_particles:
    ld ix, PARTICLES
    ld b, PARTICLE_COUNT
_particle:
    ld a, (ix + D_LIFE)
    or a
    jr z, _next
    dec (ix + D_LIFE)
    ld a, (ix + D_VX)
    ld e, (ix + D_X)
    ld d, (ix + D_X + 1)
    call _move
    ld (ix + D_X), l
    ld (ix + D_X + 1), h
    ld a, h
    add a, 3                        ; It must not wrap around.
    cp 6
    jr c, _remove
    ld a, (ix + D_VY)
    ld e, (ix + D_Y)
    ld d, (ix + D_Y + 1)
    call _move
    ld (ix + D_Y), l
    ld (ix + D_Y + 1), h
    ld a, h
    cp TOP
    jr c, _remove
    cp BOTTOM - 1
    jr c, _next
_remove:
    ld (ix + D_LIFE), 0
_next:
    ld de, D_SIZE
    add ix, de
    djnz _particle
    ret
_move:
    ; HL = DE + A * 8
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de
    ret

; --- Drawing -----------------------------------------------------------------

; Draw everything that moves.
draw_sprites:
    call draw_particles
    ld a, (court)
    cp COURT_GATES
    jr nz, _balls
    ld iy, columns + 8
    ld hl, OBSTACLES
    call _gate
    ld iy, columns + 12
    ld hl, OBSTACLES + O_SIZE
    call _gate
_balls:
    ld a, (item)
    or a
    call nz, draw_item
    ; Trails below the balls.
    ld ix, balls
    ld b, BALLS
_trail:
    push bc
    ld a, (ix + B_ON)
    or a
    jr z, _no_trail
    ld a, (state)
    or a
    jr z, _no_trail
    ld b, (ix + B_TRAIL + 6)
    ld c, (ix + B_TRAIL + 7)
    ld hl, gfx_trail2
    call draw_sprite
    ld b, (ix + B_TRAIL + 2)
    ld c, (ix + B_TRAIL + 3)
    ld hl, gfx_trail1
    call draw_sprite
_no_trail:
    pop bc
    ld de, B_SIZE
    add ix, de
    djnz _trail
    ld ix, balls
    ld b, BALLS
_ball:
    push bc
    ld a, (ix + B_ON)
    or a
    jr z, _no_ball
    ld a, (state)
    or a
    jr nz, _visible
    ld a, (blink)                   ; Before it is served.
    and 8
    jr z, _no_ball
_visible:
    ld b, (ix + B_Y + 1)
    dec b
    ld c, (ix + B_X + 1)
    dec c
    ld hl, gfx_ball
    call draw_masked
_no_ball:
    pop bc
    ld de, B_SIZE
    add ix, de
    djnz _ball
    ld ix, player1
    ld iy, columns
    call _paddle
    ld a, (mode)
    cp MODE_SOLO
    ret z
    ld ix, player2
    ld iy, columns + 4
_paddle:
    ld b, (ix + P_Y + 1)
    ld c, (ix + P_X)
    ld e, (ix + P_HEIGHT)
    ld d, $3F
    ld a, (ix + P_FLASH)
    or a
    jr z, _power
    ld d, $21                       ; Hollow.
_power:
    ld a, (ix + P_POWER)
    or a
    jr z, _draw
    ld a, (blink)
    and 4
    jr z, _draw
    ld d, $2D
_draw:
    jp draw_column
_gate:
    inc hl
    inc hl
    ld a, (hl)                      ; O_RIGHT
    sub PADDLE_WIDTH
    ld c, a
    inc hl
    ld a, (hl)
    add a, BALL
    ld b, a
    inc hl
    ld a, (hl)
    sub b
    ld e, a
    ld d, $2D
    jp draw_column

draw_item:
    ; It blinks before it disappears.
    ld hl, (item_timer)
    ld a, h
    or a
    jr nz, _visible
    ld a, l
    cp 100
    jr nc, _visible
    and 4
    ret z
_visible:
    ld a, (item)
    ld hl, gfx_items - 33
    ld de, 33
_find:
    add hl, de
    dec a
    jr nz, _find
    ld a, (item_y)
    ld b, a
    ld a, (item_x)
    ld c, a
    push bc
    push hl
    ; Black behind it.
    ld hl, gfx_item_mask
    call clear_sprite
    pop hl
    pop bc
    jp draw_sprite

draw_particles:
    ld iy, PARTICLES
    ld b, PARTICLE_COUNT
_particle:
    push bc
    ld a, (iy + D_LIFE)
    or a
    jr z, _next
    call particle_address
    ; 2 x 2 pixels, and later only 1.
    ld a, (iy + D_X + 1)
    ld e, a
    ld d, 1
    ld a, (iy + D_LIFE)
    cp 9
    jr c, _small
    res 0, e
    ld d, 3
_small:
    ld a, e
    and 7
    ld b, a
    ld a, d
    jr z, _shifted
_shift:
    add a, a
    djnz _shift
_shifted:
    ld e, a
    or (hl)
    ld (hl), a
    dec d
    jr z, _next
    ld bc, 32
    add hl, bc
    ld a, e
    or (hl)
    ld (hl), a
_next:
    ld de, D_SIZE
    add iy, de
    pop bc
    djnz _particle
    ret

; The shield behind the paddle of player IY.
draw_shield:
    push bc
    push de
    push hl
    ld a, (iy + P_SIDE)
    or a
    ld bc, TOP * 256
    ld a, $60
    jr z, _side
    ld c, 31
    ld a, $06
_side:
    bit 0, (iy + P_SHIELD)
    jr nz, _on
    xor a
_on:
    ld h, a
    ld l, 25
_piece:
    push hl
    ld a, h
    ld de, $0101
    call _dash
    pop hl
    dec l
    jr nz, _piece
    pop hl
    pop de
    pop bc
    ret
_dash:
    ; 5 of 8 rows, without moving the pattern.
    ld l, 5
_row:
    push hl
    push af
    call fill_area
    pop af
    pop hl
    inc b
    dec l
    jr nz, _row
    inc b
    inc b
    inc b
    ret

; The score of both players, dimmed.
draw_scores:
    ld iy, player1
    ld d, $55
    call draw_score
    ld a, (mode)
    cp MODE_SOLO
    ret z
    ld iy, player2
    ld d, $55

; The score of player IY in the pattern D.
draw_score:
    ld a, (mode)
    cp MODE_SOLO
    jr z, _lives
    ld bc, DIGITS_ROW * 256 + 6
    bit 0, (iy + P_SIDE)
    jr z, _side
    ld c, 22
_side:
    ld a, (iy + P_SCORE)
    cp 10
    jr c, _one
    push de
    push bc
    dec c
    dec c
    ld a, 1
    call big_digit
    pop bc
    pop de
    inc c
    inc c
    ld a, (iy + P_SCORE)
    sub 10
_one:
    jp big_digit
_lives:
    ld bc, DIGITS_ROW * 256 + 6
    ld a, (iy + P_SCORE)
    jp big_digit

; How long the rally is.
draw_rally:
    push bc
    push de
    push hl
    ld bc, TEXT_ROW * 256 + 11
    ld de, text_rally
    ld hl, rally_text
    ld a, (mode)
    cp MODE_SOLO
    jr nz, _print
    ld de, text_hits
    ld hl, hits
_print:
    push hl
    call print
    pop hl
    call print_number
    pop hl
    pop de
    pop bc
    ret

text_rally:
    db "RALLY ", 0
text_hits:
    db " HITS ", 0

; In a solo game, the wall comes closer.
move_wall:
    ld a, (wall_x)
    cp WALL_END
    ret z
    sub 8
    ld (wall_x), a
draw_wall:
    ld a, (wall_x)
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld b, TOP
    push bc
    ld de, 256 * (BOTTOM - TOP) + 1
    ld a, $FF
    call fill_area
    pop bc
    inc c
    ld a, 32
    sub c
    ret z
    ld e, a
    ld a, $11
    jp fill_area

; One picture of the vortex every 4 frames: a quarter, and its mirror images.  The outer rows
; come first, and those in the middle 2 frames later.
draw_vortex:
    ld a, (blink)
    rra
    ret c
    rra
    jr c, _picture
    ld hl, vortex_phase
    inc (hl)
_picture:
    push af
    ld a, (vortex_phase)
    and 3
    ld hl, gfx_vortex
    ld de, VORTEX_SIZE
_phase:
    or a
    jr z, _found
    add hl, de
    dec a
    jr _phase
_found:
    pop af
    ex de, hl                       ; DE = picture
    ld bc, 256 * (MIDDLE - 24) + 13
    ld hl, 47 * 32
    jr nc, _start
    ld hl, VORTEX_SIZE / 2
    add hl, de
    ex de, hl
    ld b, MIDDLE - 12
    ld hl, 23 * 32
_start:
    push hl
    push de
    ld de, $0C06
    call mark_area
    push bc
    ld a, b                         ; The lower part: 2 * MIDDLE - 12 - row.
    add a, 12
    neg
    ld b, a
    call mark_area
    pop bc
    call shadow_address
    push hl
    pop ix                          ; From the top,
    pop de
    pop bc
    add hl, bc                      ; and from the bottom.
    ld b, 12
_row:
    push bc
    push hl
    ld b, 3
_byte:
    ld a, (de)
    inc de
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc hl
    ld (ix), a
    inc ix
    djnz _byte
    ; The right half is the reverse.
    push de
    ld b, 3
_mirror:
    dec de
    ld a, (de)
    ld c, 1
_bit:
    rrca
    rl c
    jr nc, _bit
    ld (hl), c
    set 5, h
    ld (hl), c
    res 5, h
    inc hl
    ld (ix), c
    inc ix
    djnz _mirror
    pop de
    ; Copy the upper row to GROUND.
    push de
    push ix
    pop hl
    dec hl
    ld d, h
    ld e, l
    set 5, d
    ld bc, 6
    lddr
    ld de, 32 + 1
    add hl, de
    push hl
    pop ix
    pop de
    pop hl
    ld bc, -32
    add hl, bc
    pop bc
    djnz _row
    ret

; --- Courts ------------------------------------------------------------------

; Draw the court, and prepare the obstacles.
draw_court:
    call clear_screen
    ld bc, 256 * (TOP - WALL)
    ld de, WALL * 256 + 32
    ld a, $FF
    call fill_area
    ld b, BOTTOM
    ld a, $FF
    call fill_area
    ; Net
    ld a, (court)
    cp COURT_BRICKS
    jr z, _no_net
    ld b, TOP + 4
_net:
    ld l, 8
_net_row:
    push hl
    ld c, 15
    ld de, $0101
    ld a, $80
    call fill_area
    inc c
    ld a, $01
    call fill_area
    pop hl
    inc b
    dec l
    jr nz, _net_row
    ld a, b
    add a, 8
    ld b, a
    cp BOTTOM - 4
    jr c, _net
_no_net:
    call draw_scores
    ; Obstacles: type, then left, right, top and bottom.
    xor a
    ld (obstacle_count), a
    ld a, (court)
    dec a
    jp z, place_bricks
    dec a
    jp z, place_pillars
    dec a
    ret z
    dec a
    jr z, place_gates
    dec a
    jp z, place_portals
    dec a
    jp z, place_bumpers
    ret

place_gates:
    ; Gates, which are drawn as sprites.
    ld hl, gate_data
    ld de, OBSTACLES
    ld bc, 2 * O_SIZE
    ldir
    ld a, 2
    ld (obstacle_count), a
    ld hl, 1
    ld (gate_down), hl
    ret

; They are drawn later, see draw_portals.
place_portals:
    ld ix, OBSTACLES
    ld bc, PORTAL_1
    call _portal
    ld bc, PORTAL_2
_portal:
    ld a, PORTAL
    ld de, $1028
    jp add_obstacle

place_bumpers:
    ld ix, OBSTACLES
    ld hl, bumper_data
    xor a
_bumper:
    push af
    push hl
    ld e, a
    ld hl, bumper_timers
    call add_hl_a
    ld (hl), 0
    ld a, e
    ld hl, gfx_bumper
    call draw_bumper
    pop hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ; 4 pixels around it do not count.
    ld a, b
    add a, 4
    ld b, a
    ld a, BUMPER
    ld de, $1818
    call add_obstacle
    ld a, (ix - O_SIZE + O_LEFT)
    add a, 4
    ld (ix - O_SIZE + O_LEFT), a
    ld a, (ix - O_SIZE + O_RIGHT)
    add a, 4
    ld (ix - O_SIZE + O_RIGHT), a
    pop hl
    pop af
    inc a
    cp BUMPERS
    jr nz, _bumper
    ret

place_bricks:
    xor a
    ld (obstacle_count), a
    ld ix, OBSTACLES
    ld b, TOP + 5
_brick_row:
    ld c, 13
    call _brick
    ld c, 18
    call _brick
    ld a, b
    add a, 16
    ld b, a
    cp BOTTOM - 14
    jr c, _brick_row
    ret
_brick:
    ld de, $0E01
    push bc
    ld a, $FF
    call fill_area
    ; A dark line inside.
    ld a, b
    add a, 3
    ld b, a
    ld de, $0801
    ld a, $AA
    call fill_area
    pop bc
    ld a, 1
    ld de, $080E
    jr add_obstacle
place_pillars:
    ld ix, OBSTACLES
    ld hl, pillar_data
    ld b, 4
_pillar:
    push bc
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ld de, $1802
    ld a, $FF
    call fill_area
    push bc
    ld a, b
    add a, 4
    ld b, a
    ld de, $1002
    ld a, $77
    call fill_area
    pop bc
    ld a, 2
    ld de, $1018
    call add_obstacle
    pop hl
    pop bc
    djnz _pillar
    ret

; Add an obstacle of type A at row B, byte column C, with a width of D and E rows.
add_obstacle:
    ld (ix + O_TYPE), a
    ld a, c
    add a, a
    add a, a
    add a, a
    ld l, a
    sub BALL
    ld (ix + O_LEFT), a
    ld a, l
    add a, d
    ld (ix + O_RIGHT), a
    ld a, b
    sub BALL
    ld (ix + O_TOP), a
    ld a, b
    add a, e
    ld (ix + O_BOTTOM), a
    ld de, O_SIZE
    add ix, de
    ld hl, obstacle_count
    inc (hl)
    ret

gate_data:
    db 3, 104 - BALL, 104 + PADDLE_WIDTH, 60 - BALL, 60 + 36
    db 3, 146 - BALL, 146 + PADDLE_WIDTH, 160 - BALL, 160 + 36

; Row and byte column.  Both players have the same view of them.
PORTAL_1:           equ 256 * 52 + 12
PORTAL_2:           equ 256 * 164 + 18

bumper_data:                        ; Byte column, row.
    db 14, 48, 14, 176, 10, 84, 18, 140

pillar_data:                        ; Byte column, row.
    db 12, 100, 18, 66, 12, 176, 18, 142
