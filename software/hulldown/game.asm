; --- Rules -------------------------------------------------------------------
;
; The game runs in steps of 1/50 second, independently of the pictures.  After every picture,
; run_steps catches up with the interrupt handler, which counts the frames.

GUN_HEIGHT:         equ 864         ; The eye and the gun of the player, in units of Y.
HULL_HEIGHT:        equ 440         ; The same as for the enemies: KIND_HULL
TANK_HEIGHT:        equ 960         ; and KIND_TOP.
PLAYER_LENGTH:      equ 120
PLAYER_WIDTH:       equ 68

MAX_SPEED:          equ 42          ; Units per step
MAX_REVERSE:        equ -32
TURN_START:         equ 20          ; Angle per step, when the button goes down,
TURN_MORE:          equ 9           ; what is added in every step,
TURN_MAX:           equ 290         ; up to this.
TURN_MAX_ZOOM:      equ 110
RELOAD_STEPS:       equ 120
ARMOUR:             equ 8
MAX_STEPS:          equ 6           ; Per picture.

; What an enemy does.
ST_MOVE:            equ 1           ; Drives to E_TX, E_TZ.
ST_WAIT:            equ 2           ; Stays behind a ridge for E_TIMER.
ST_PEEK:            equ 3           ; Creeps forward until it sees the player.
ST_BACK:            equ 4           ; Backs down again.
ST_STAND:           equ 5           ; Stands in the open.
ST_SITE:            equ 6           ; A building.
ST_DYING:           equ 7

E_SPEED:            equ 16          ; Units per step, with a sign.
E_HEALTH:           equ 17
E_TIMER:            equ 18          ; In units of 2 steps, like E_RELOAD and E_AIM.
E_RELOAD:           equ 19
E_AIM:              equ 20          ; How long it has been aiming at the player.
E_TX:               equ 21          ; Where it goes.
E_TZ:               equ 23
E_BEARING:          equ 25          ; Direction to the player.
E_COVER:            equ 27          ; Height up to which the player is hidden from it.
E_CLASS:            equ 29          ; The same as one of COVER_*.
E_FAR:              equ 30          ; Distance to the player / 256, or 127.
E_SHOTS:            equ 31          ; Shots until it looks for another place.
E_COURSE:           equ 32          ; Direction in which it wants to go.

COVER_NONE:         equ 0
COVER_HULL:         equ 1
COVER_ALL:          equ 2

; More properties of the kinds, after those in tank.asm.
KIND_SPEED:         equ 7
KIND_TURN:          equ 8           ; Angle per step, / 8
KIND_HEALTH:        equ 9
KIND_AIM:           equ 10          ; Time for aiming
KIND_RELOAD:        equ 11
KIND_SPREAD:        equ 12          ; Largest error of a shot, in units of 1/1024 turn.
KIND_FLAGS:         equ 13
KIND_DAMAGE:        equ 14
KIND_SCORE:         equ 15          ; In hundreds.

FLAG_COVER:         equ 0           ; Shoots from behind a ridge.
FLAG_MOVING:        equ 1           ; Shoots while it drives.
FLAG_SILENT:        equ 2           ; Not on the radar while it stands still.
FLAG_UNARMED:       equ 3
FLAG_FRIEND:        equ 4           ; The player cannot destroy it.
FLAG_MAST:          equ 5
KIND_MAST:          equ KIND_TURN   ; For buildings: height of the mast, in units of 16.

; --- Directions --------------------------------------------------------------

; HL = direction of the vector X = HL, Z = DE.  Keeps IX and IY.
direction:
    ld a, h
    and $80
    ld b, a                         ; Bit 7: X is negative,
    bit 7, d
    jr z, _ahead
    set 6, b                        ; 6: Z is negative,
_ahead:
    push bc
    call absolute
    ex de, hl
    call absolute
    pop bc
    or a
    sbc hl, de                      ; HL = |Z|, DE = |X|
    add hl, de
    jr nc, _steep
    set 5, b                        ; 5: |X| is larger.
    ex de, hl
_steep:
    ex de, hl                       ; HL is the smaller one.
    push bc
    ld a, d
    or e
    jr z, _nothing
    srl d                           ; RATIO needs 15 bits.
    rr e
    srl h
    rr l
    or a
    sbc hl, de
    add hl, de
    ld a, 255
    jr nc, _ratio
    or a
    RATIO
    cpl
_ratio:
    ; The angle is 32 * A, and up to 4 degrees more in the middle.
    ld c, a
    neg
    ld b, a
    push bc
    call mul8
    pop bc
    ld e, d
    ld d, 0
    ld h, d
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, 11
_more:
    add hl, de
    djnz _more
_nothing:
    pop bc
    bit 5, b
    jr z, _first
    ex de, hl
    ld hl, $4000
    or a
    sbc hl, de
_first:
    bit 6, b
    jr z, _second
    ex de, hl
    ld hl, $8000
    or a
    sbc hl, de
_second:
    bit 7, b
    ret z
    jp negate

; HL = the angle HL, turned towards DE by at most BC.  Z if it is there.
turn_towards:
    push de
    push hl
    ex de, hl
    or a
    sbc hl, de                      ; What is missing
    bit 7, h
    jr nz, _back
    sbc hl, bc
    jr c, _there
    jr z, _there
    pop hl
    add hl, bc
    jr _turned
_back:
    add hl, bc
    jr c, _there
    pop hl
    or a
    sbc hl, bc
_turned:
    pop de
    or 1
    ret
_there:
    pop hl
    pop hl
    xor a
    ret

; C = sine, and B = cosine of the angle with the high byte A, as -127 to 127.  Keeps IX and IY.
quick_direction:
    ld h, a
    ld l, 0
    ld de, move_cos
    call cos_sin
    ld hl, move_cos + 1
    call _half
    ld b, a
    ld hl, move_sin + 1
    call _half
    ld c, a
    ret
_half:
    ld a, (hl)
    srl a
    inc hl
    bit 7, (hl)
    ret z
    neg
    ret

; Move the tank at IX by its speed, and find out on what ground it stands.
move_tank:
    ld a, (ix + E_HEADING + 1)
    call quick_direction
    push ix
    pop hl
    inc hl
    inc hl                          ; E_X
    ld a, (ix + E_SPEED)
    call move_vector
    call ground_below
    ld (ix + E_GROUND), l
    ld (ix + E_GROUND + 1), h
    ld (ix + E_SLOPE), a
    ld (ix + E_HILL), c
    ret

; See terrain, for the position of the object at IX.
ground_below:
    ld l, (ix + O_X)
    ld h, (ix + O_X + 1)
    ld e, (ix + O_Z)
    ld d, (ix + O_Z + 1)
    jp terrain

; Move the position at HL (X and Z) D times by 100 in the direction B, C.
go_far:
    ld a, 100
_go:
    call move_vector
    dec d
    jr nz, _go
    ret

; Move the position at HL (X and Z) by the speed A, where C and B are the sine and the cosine of
; the direction, -127 to 127.  Keeps everything.
move_vector:
    push bc
    push hl
    push af
    call move_word
    pop af
    push af
    ld c, b
    inc hl
    inc hl
    call move_word
    pop af
    pop hl
    pop bc
    ret

; Move the word at HL by the speed A in the direction C, -127 to 127.
; Keeps BC, DE and IX.
move_word:
    push bc
    push de
    push hl
    ld b, a
    xor c
    push af
    ld a, b
    or a
    jp p, _speed
    neg
_speed:
    ld b, a
    ld a, c
    or a
    jp p, _factor
    neg
_factor:
    ld c, a
    call mul8
    ex de, hl
    add hl, hl
    ld a, l
    rla
    ld a, h
    adc a, 0
    ld e, a
    ld d, 0
    pop af
    rla
    jr nc, _add
    ld a, e
    or a
    jr z, _add
    neg
    ld e, a
    dec d
_add:
    pop hl
    ld a, (hl)
    add a, e
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    ld (hl), a
    dec hl
    pop de
    pop bc
    ret

; --- Cover -------------------------------------------------------------------
;
; A straight line from a gun to a tank is blocked by a hill if it crosses the line along the
; ridge below the height of the hill there.  Following the line from the gun to the top of
; the ridge leads to the height up to which the hill hides the tank.

; HL = height up to which hills hide the player from the tank at IX.  It is -4096 if there is no
; hill in between.  Keeps IX and IY.
cover:
    call player_offset
; The same for another target, where HL, DE is the way from there to the tank.
cover_of:
    ld (see_dx), hl
    ld (see_dz), de
    push iy
    push ix
    call get_kind
    call gun_height
    ld (eye_y), hl
    ld hl, -4096
    ld (see_cover), hl
    push ix
    pop iy
    ld hl, _check
    call for_hills
    pop ix
    pop iy
    ld hl, (see_cover)
    ret
_check:
    ; V is the direction across the ridge, and U along it.  Here both are the wrong way round.
    call object_offset              ; From the eye to the hill
    ld bc, (see_dz)
    push bc
    ld bc, (see_dx)
    bit 0, (ix + H_ALONG_Z)
    jr nz, _along_z
    ld (see_du), bc
    ld (see_u), hl
    ex de, hl
    pop bc
    jr _across
_along_z:
    ld (see_u), de
    pop de
    ld (see_du), de
_across:
    ; HL = V of the eye, and BC = distance along V.  Is the tank on the other side?
    ld (see_v), hl
    ld a, h
    add a, RANGE / 256
    cp RANGE / 256 * 2
    ret nc
    ld a, h
    or a
    adc hl, bc
    ret pe
    ret z
    xor h
    ret p
    ; HL = V of the tank.  How much of the way is it to the ridge?
    push hl
    ld h, b
    ld l, c
    call absolute
    ex de, hl
    ld hl, (see_v)
    call absolute
    or a
    sbc hl, de
    jp nc, _give_up
    add hl, de
    call fraction
    ld hl, (see_du)
    call scale
    ld de, (see_u)
    add hl, de
    call absolute                   ; Distance from the centre, along the ridge
    ex de, hl
    ld a, (ix + H_LENGTH)
    call times_32
    or a
    sbc hl, de
    jp c, _give_up
    ex de, hl
    ld a, (ix + H_WIDTH)
    call times_32
    or a
    sbc hl, de
    add hl, de
    jr c, _ridge
    ex de, hl                       ; On the slope at the end
_ridge:
    srl h
    rr l
    ; The height of the line there is HL.  It goes on for as long as the tank is behind the ridge:
    ; it rises by the same again for V of the tank / V of the eye.
    ld de, (eye_y)
    or a
    sbc hl, de
    pop bc                          ; V of the tank
    push hl                         ; What it rises up to the ridge
    push hl
    ld h, b
    ld l, c
    call absolute
    push hl
    ld hl, (see_v)
    call absolute
    ld a, h
    or a
    jr nz, _not_close
    inc h                           ; On the ridge: a little in front of it.
_not_close:
    ex de, hl
    pop hl
    pop bc
    push hl
    ld hl, (eye_y)
    add hl, bc
    ex (sp), hl
_whole:
    or a
    sbc hl, de
    jr c, _part
    ex (sp), hl
    add hl, bc
    ld a, h
    add a, $40
    jp m, _far                      ; Far above or below everything.
    ex (sp), hl
    jr _whole
_far:
    pop de
    pop de
    jr _keep
_part:
    add hl, de
    call fraction
    pop de
    pop hl
    push de
    call scale
    pop de
    add hl, de
_keep:
    ; Keep the largest one.
    ex de, hl
    ld hl, (see_cover)
    or a
    sbc hl, de
    ret p
    ld (see_cover), de
    ret
_give_up:
    pop hl
    ret

; HL = A * 32
times_32:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ret

; HL = HL / C, rounded down.
divide:
    xor a
    ld b, 16
_bit:
    add hl, hl
    rla
    cp c
    jr c, _less
    sub c
    inc l
_less:
    djnz _bit
    ret

; --- Steps -------------------------------------------------------------------

; Run the game up to the present.
run_steps:
    ld b, MAX_STEPS
_step:
    ld hl, ticks
    ld a, (hl)
    or a
    ret z
    dec (hl)
    push bc
    call step
    pop bc
    djnz _step
    xor a
    ld (ticks), a
    ret

step:
    ld hl, step_count
    inc (hl)
    ld a, (demo)
    or a
    call z, step_player
    ld hl, step_enemy
    call for_enemies
    ld hl, step_shell
    call for_shells
    ld hl, _burst
    call for_bursts
    ld hl, shake
    call count_down
    ld hl, message_time
    call count_down
    ld a, (goal)
    cp GOAL_SCOUT
    jp z, step_scan
    ret
_burst:
    inc (ix + B_AGE)
    ld a, (ix + B_AGE)
    sub 24
    ret nz
    ld (ix + B_AGE), a
    ret

; --- Player ------------------------------------------------------------------

step_player:
    ld a, (armour)
    or a
    ret z
    ld hl, reload
    call count_down
    ld a, (input_state)
    ld c, a
    and 1 << BTN_B
    ld (zoom), a                    ; Not 0 = on
    ld a, c
    ; Turn, first slowly, and then faster.
    ld hl, 0
    and 3
    jr z, _turned
    cp 3
    jr z, _turned
    ld hl, (turn_rate)
    ld de, TURN_MORE
    add hl, de
    ld de, TURN_MAX
    bit BTN_B, c
    jr z, _fast
    ld de, TURN_MAX_ZOOM
_fast:
    or a
    sbc hl, de
    jr nc, _limit
    add hl, de
    ex de, hl
_limit:
    ex de, hl
_turned:
    ld (turn_rate), hl
    bit BTN_LEFT, c
    call nz, negate
    ld de, (cam_heading)
    add hl, de
    ld (cam_heading), hl
    ; Drive.
    ld a, c
    ld c, MAX_SPEED
    bit BTN_UP, a
    jr nz, _drive
    ld c, MAX_REVERSE
    bit BTN_DOWN, a
    jr nz, _drive
    ld c, 0
_drive:
    ld hl, speed
    call approach
    ; Is there a tank in the way?
    ld hl, _push_back
    call for_enemies
    ld ix, player
    call move_tank
    ld hl, (player + E_GROUND)
    ld de, GUN_HEIGHT
    add hl, de
    ld (cam_y), hl
    ; Shoot, also if A was only pressed between two pictures.
    ld a, (input_state)
    ld hl, presses
    or (hl)
    res BTN_A, (hl)
    bit BTN_A, a
    ret z
    ld a, (reload)
    or a
    ret nz
    ld a, RELOAD_STEPS
    ld (reload), a
    ; The gun points at the row aim_row: see find_target.
    ld hl, aim_row
    ld a, 64
    sub (hl)
    ld l, a
    sbc a, a
    ld h, a
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de
    add hl, hl
    add hl, hl
    ld a, (zoom)
    or a
    jr z, _not_zoomed
    sra h
    rr l
_not_zoomed:
    ld de, 16                       ; The gun is below the eye, which it makes up for.
    add hl, de
    push hl
    ld ix, player
    call get_kind
    ld hl, (cam_heading)
    ld a, SFX_SHOT
    ld c, $80
    jp shoot
_push_back:
    call player_offset
    call are_close
    ret nc
    push de
    ld de, cam_z
    call _away
    pop hl
    ld de, cam_x
_away:
    ; Subtract HL / 16 from the word at DE: this is more than the player can drive in a step.
    ld b, 4
_shift:
    sra h
    rr l
    djnz _shift
    ex de, hl
    ld a, (hl)
    sub e
    ld (hl), a
    inc hl
    ld a, (hl)
    sbc a, d
    ld (hl), a
    ret

; Change the signed byte at HL by 1 towards C.  Z if it is there.
approach:
    ld a, (hl)
    sub c
    ret z
    jp m, _up
    dec (hl)
    jr _done
_up:
    inc (hl)
_done:
    or 1
    ret

; --- Enemies -----------------------------------------------------------------

; Everything about the tank at IX for one step.
step_enemy:
    call get_kind
    ld a, (ix + E_STATE)
    cp ST_DYING
    jp z, enemy_dies
    cp ST_SITE
    jr nz, _tank
    ld a, (step_count)              ; The player has to know what can be seen of it.
    and 3
    inc a
    cp b
    ret nz
    jp look
_tank:
    ; Timers, in every other step.
    ld a, (step_count)
    rra
    jr nc, _no_timers
    push ix
    pop hl
    ld de, E_TIMER
    add hl, de
    call count_down
    inc hl
    call count_down
_no_timers:
    ; The tanks take turns with looking around.
    ld a, (step_count)
    and 3
    inc a
    cp b
    call z, look
    ; Turn the turret to the player.
    ld l, (iy + KIND_TURN)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, h
    ld c, l
    push bc
    ld l, (ix + E_TURRET)
    ld h, (ix + E_TURRET + 1)
    ld e, (ix + E_BEARING)
    ld d, (ix + E_BEARING + 1)
    call turn_towards
    ld (ix + E_TURRET), l
    ld (ix + E_TURRET + 1), h
    call gunnery
    ; Turn to the course.
    pop bc
    ld l, (ix + E_HEADING)
    ld h, (ix + E_HEADING + 1)
    ld e, (ix + E_COURSE)
    ld d, (ix + E_COURSE + 1)
    ld a, (ix + E_STATE)
    cp ST_BACK
    jr z, _straight
    cp ST_STAND
    jr z, _straight
    call turn_towards
    ld (ix + E_HEADING), l
    ld (ix + E_HEADING + 1), h
_straight:
    or a
    sbc hl, de
    call absolute
    ld a, h
    cp $18                          ; Drive only if the direction is nearly right.
    ld c, 0
    ld a, (ix + E_STATE)
    jr nc, _speed
    cp ST_MOVE
    jr nz, _not_moving
    ld c, (iy + KIND_SPEED)
_not_moving:
    cp ST_PEEK
    jr nz, _speed
    ld c, (iy + KIND_SPEED)
    srl c
_speed:
    cp ST_BACK
    jr nz, _forward
    ld a, (iy + KIND_SPEED)
    neg
    ld c, a
_forward:
    push ix
    pop hl
    ld de, E_SPEED
    add hl, de
    call approach
    ld a, (hl)
    or a
    call nz, move_tank
_stands:
    ld a, (ix + E_STATE)
    dec a
    jr z, _moves
    dec a
    jr z, _waits
    dec a
    jr z, _peeks
    dec a
    jr z, enemy_backs
    ; ST_STAND: until it has not seen the player for a while.
    ld a, (ix + E_TIMER)
    or a
    ret nz
    jp new_place
_moves:
    ld a, (ix + E_TIMER)            ; It takes too long.
    or a
    jp z, new_place
    call target_offset
    call are_close
    ret nc
    bit FLAG_UNARMED, (iy + KIND_FLAGS)
    jp nz, truck_escapes
    bit FLAG_COVER, (iy + KIND_FLAGS)
    jp z, new_place
    ld a, (ix + E_SLOPE)
    or a
    jp z, new_place
    ; Face the ridge.
    ld hl, slope_angles - 1
    call add_hl_a
    ld a, (hl)
    ld (ix + E_COURSE), 0
    ld (ix + E_COURSE + 1), a
    call random
    and 31
    add a, 15
    ld (ix + E_TIMER), a
    ld (ix + E_STATE), ST_WAIT
    ret
_waits:
    ld a, (ix + E_CLASS)            ; The player has come around the hill.
    cp COVER_ALL
    jr nz, stand
    ld a, (ix + E_TIMER)
    or (ix + E_RELOAD)
    ret nz
    ld (ix + E_TIMER), 60
    ld (ix + E_STATE), ST_PEEK
    ret
_peeks:
    ld a, (ix + E_TIMER)
    or a
    jp z, new_place                 ; Nobody there.
    ld a, (ix + E_CLASS)
    cp COVER_ALL
    ret z
stand:
    ld (ix + E_STATE), ST_STAND
    ld (ix + E_TIMER), 100
    ret
enemy_backs:
    ld a, (ix + E_TIMER)
    or a
    ret nz
    dec (ix + E_SHOTS)
    jp m, new_place
    call random
    and 31
    add a, 20
    ld (ix + E_TIMER), a
    ld (ix + E_STATE), ST_WAIT
    ret
enemy_dies:
    ld a, (ix + E_TURRET + 1)
    add a, 5
    ld (ix + E_TURRET + 1), a
    inc (ix + E_LIFT)
    ld a, (ix + E_LIFT)
    cp DYING_STEPS
    ret c
    ld (ix + E_STATE), 0
    ret

DYING_STEPS:        equ 60

slope_angles:
    db $40, $C0, $00, $80

; HL, DE = the way from the tank at IX to its target.
target_offset:
    ld l, (ix + E_TZ)
    ld h, (ix + E_TZ + 1)
    ld e, (ix + E_Z)
    ld d, (ix + E_Z + 1)
    or a
    sbc hl, de
    push hl
    ld l, (ix + E_TX)
    ld h, (ix + E_TX + 1)
    ld e, (ix + E_X)
    ld d, (ix + E_X + 1)
    or a
    sbc hl, de
    pop de
    ret

; Where is the player, how much of the player can be seen, and where is the target?
look:
    ld (ix + E_AT_SITE), 0
    call player_offset
    call negate
    ex de, hl
    call negate
    ex de, hl
    push hl
    push de
    call direction
    ld (ix + E_BEARING), l
    ld (ix + E_BEARING + 1), h
    pop de
    pop hl
    call distance
    ld (ix + E_FAR), a
    ld a, (ix + E_STATE)
    cp ST_MOVE
    jr nz, _no_target
    call target_offset
    call direction
    ld (ix + E_COURSE), l
    ld (ix + E_COURSE + 1), h
_no_target:
    call cover
    ld (ix + E_COVER), l            ; For draw_tank, at any distance.
    ld (ix + E_COVER + 1), h
    ld a, (sight)
    dec a
    cp (ix + E_FAR)
    ccf
    ld c, COVER_ALL
    jr nc, _class
    ; Compare it with the heights of the player.
    ld de, (cam_y)
    or a
    sbc hl, de
    ld de, GUN_HEIGHT - HULL_HEIGHT + 60
    add hl, de
    ld c, COVER_NONE
    bit 7, h
    jr nz, _class
    inc c
    ld de, HULL_HEIGHT - TANK_HEIGHT + 40
    add hl, de
    bit 7, h
    jr nz, _class
    inc c
_class:
    ld (ix + E_CLASS), c
    bit FLAG_UNARMED, (iy + KIND_FLAGS)
    jr nz, _unarmed
    ld a, (siege)
    or a
    ret z
    ld a, c
    cp COVER_ALL
    ret nz
    jp look_at_site
_unarmed:
    ld a, (ix + E_HEADING)          ; What is on the truck does not turn.
    ld (ix + E_BEARING), a
    ld a, (ix + E_HEADING + 1)
    ld (ix + E_BEARING + 1), a
    ret

; A = length of the vector HL, DE / 256, or 127: the longer side, and 3/8 of the other one.
distance:
    call absolute
    ex de, hl
    call absolute
    or a
    sbc hl, de
    add hl, de
    jr nc, _ordered
    ex de, hl
_ordered:
    srl d
    rr e
    srl d
    rr e
    add hl, de
    srl d
    rr e
    add hl, de
    ld a, h
    bit 7, h
    ret z
    ld a, 127
    ret

; HL = height of the gun of the tank at IX.
gun_height:
    ld l, (iy + KIND_GUN)
    ld h, 0
    add hl, hl
    add hl, hl
    ld e, (ix + E_GROUND)
    ld d, (ix + E_GROUND + 1)
    add hl, de
    ret

; Aim at the player and shoot.  Z if the turret points at the player.
gunnery:
    jr nz, _lost
    ld a, (armour)
    or a
    jr z, _lost
    bit FLAG_UNARMED, (iy + KIND_FLAGS)
    jr nz, _lost
    ld a, (ix + E_CLASS)
    cp COVER_ALL
    jr nz, _sees
    ld a, (ix + E_AT_SITE)
    or a
    jr z, _lost
_sees:
    ld a, (ix + E_RELOAD)
    or a
    jr nz, _lost
    ld a, (ix + E_STATE)
    cp ST_WAIT
    jr z, _lost
    cp ST_BACK
    jr z, _lost
    cp ST_MOVE
    jr nz, _stands
    bit FLAG_MOVING, (iy + KIND_FLAGS)
    call z, stand
_stands:
    ld a, (step_count)
    rra
    ret c
    inc (ix + E_AIM)
    ld a, (wave)                    ; They get faster.
    add a, (ix + E_AIM)
    cp (iy + KIND_AIM)
    ret c
    ld (ix + E_AIM), 0
    ld a, (iy + KIND_RELOAD)
    ld (ix + E_RELOAD), a
    push ix
    call enemy_shot
    pop ix
    ; Then hide, or go on.
    ld a, (ix + E_STATE)
    cp ST_STAND
    ret nz
    bit FLAG_COVER, (iy + KIND_FLAGS)
    jr z, _advance
    ld a, (ix + E_SLOPE)
    or a
    jr z, _advance
    ld (ix + E_TIMER), 36
    ld (ix + E_STATE), ST_BACK
    ret
_lost:
    ld (ix + E_AIM), 0
    ret
_advance:
; Look for a new place for the tank at IX.
new_place:
    ld a, (iy + KIND_SPEED)         ; Guns stay where they are.
    or a
    ret z
    ld (ix + E_STATE), ST_MOVE
    ld (ix + E_TIMER), 255
    bit FLAG_UNARMED, (iy + KIND_FLAGS)
    ret nz                          ; Trucks stay on their way.
    call random
    and 1
    inc a
    ld (ix + E_SHOTS), a
    ld a, (guard)
    or a
    jr nz, _circle
    bit FLAG_COVER, (iy + KIND_FLAGS)
    jr z, _circle
    ; The far side of a hill that is not too close to the player, and not too far away.
    ld b, 12
_try:
    push bc
    call random_hill
    call hill_distance
    pop bc
    sub 28
    cp 66 - 28
    jr c, _hill
    djnz _try
_hill:
    jp behind_hill
_circle:
    ; A place near the player or the building, up to 90 degrees further around.
    push ix
    pop hl
    ld de, E_TX
    add hl, de
    push hl
    ex de, hl
    call target_place
    call random
    and 127
    add a, 64
    add a, (ix + E_BEARING + 1)
    call quick_direction
    pop hl
    ld d, 56
    jp go_far

; Copy the position around which the enemies drive to DE: the building, or the player.
target_place:
    ld a, (guard)
    or a
; The same: Z = the player.
copy_place:
    ld hl, cam_x                    ; and cam_z
    jr z, _player
    ld hl, site + E_X
_player:
    ld bc, 4
    ldir
    ret

; DE = address of a random hill.
random_hill:
    call random
    and $78
    ld e, a
    ld d, 0
    ld hl, hills
    add hl, de
    ex de, hl
    ret

; A = distance of the hill at DE from the player / 256: the longer side.  Keeps DE and IX.
hill_distance:
    push de
    pop hl
    inc hl
    inc hl
    inc hl                          ; H_X + 1
    ld a, (cam_x + 1)
    sub (hl)
    jp p, _right
    neg
_right:
    ld c, a
    inc hl
    inc hl
    ld a, (cam_z + 1)
    sub (hl)
    jp p, _above
    neg
_above:
    cp c
    ret nc
    ld a, c
    ret

HIDE:               equ 2450        ; Distance from the ridge.

; Send the tank at IX behind the hill at DE, seen from the player.
behind_hill:
    push ix
    pop hl
    ld bc, E_TX
    add hl, bc
    push hl
    ex de, hl
    inc hl
    inc hl                          ; H_X
    ld c, 4
    ldir
    bit 0, (hl)                     ; H_ALONG_Z
    pop hl
    ld bc, (cam_x)
    jr nz, _across_x
    inc hl
    inc hl
    ld bc, (cam_z)
_across_x:
    ld e, (hl)
    inc hl
    ld d, (hl)
    push hl
    ex de, hl
    push hl
    or a
    sbc hl, bc                      ; From the player to the ridge
    pop bc
    ld a, h
    rla
    ld hl, HIDE
    call c, negate
    add hl, bc
    ex de, hl
    pop hl
    ld (hl), d
    dec hl
    ld (hl), e
    ret

; --- Shells ------------------------------------------------------------------

S_LIFE:             equ 0           ; Steps that are left, 0 = free.
S_OWNER:            equ 1           ; 0 = the player, or the damage that it does.
S_X:                equ 2
S_Z:                equ 4
S_Y:                equ 6           ; In units of Y / 8.
S_VX:               equ 8           ; Per step
S_VZ:               equ 10
S_VY:               equ 12
S_BONUS:            equ 14          ; How much cover the player had: COVER_*.

SHELL_SPEED:        equ 320
SHELL_LIFE:         equ 62

; HL = HL * 8
times_8:
    add hl, hl
    add hl, hl
    add hl, hl
    ret

; The tank at IX shoots at the player.
enemy_shot:
    ; Steps that the shell takes: the distance / 320.
    ld b, (ix + E_FAR)
    ld a, (ix + E_AT_SITE)
    or a
    jr z, _distance
    push iy
    ld iy, site
    call object_offset
    pop iy
    call distance
    ld b, a
_distance:
    ld c, 205
    call mul8
    ld a, d
    or a
    jr nz, _steps
    inc a
_steps:
    ld (shot_steps), a
    ; Later in the game, they aim at the place where the player will be.
    ld de, see_x
    ld a, (ix + E_AT_SITE)
    or a
    call copy_place
    jr nz, _no_lead
    ld a, (shot_steps)
    ld e, a
    ld a, (wave)
    cp LEAD_WAVE
    jr c, _no_lead
    srl e
    inc e
    push de
    ld a, (cam_heading + 1)
    call quick_direction
    pop de
    ld a, (speed)
    add a, a
    ld hl, see_x
_lead:
    call move_vector
    dec e
    jr nz, _lead
_no_lead:
    ld hl, (see_z)
    ld e, (ix + E_Z)
    ld d, (ix + E_Z + 1)
    or a
    sbc hl, de
    push hl
    ld hl, (see_x)
    ld e, (ix + E_X)
    ld d, (ix + E_X + 1)
    or a
    sbc hl, de
    pop de
    call direction
    push hl
    ; A random error
    ld c, (iy + KIND_SPREAD)
    call random
    ld b, a
    srl b
    call mul8
    ex de, hl
    call random
    rra
    call c, negate
    pop de
    add hl, de
    push hl
    ld a, (ix + E_AT_SITE)
    or a
    ld hl, 300                      ; The building is always on flat ground.
    jr nz, _height
    ; Height: a little below the middle of what can be seen of the player.
    ld hl, (player + E_GROUND)
    ld e, (ix + E_COVER)
    ld d, (ix + E_COVER + 1)
    push hl
    or a
    sbc hl, de
    pop hl
    push hl
    jp p, _open
    ex de, hl
_open:
    pop de
    add hl, de
    ld de, TANK_HEIGHT - 260        ; The hull, if all of it is visible.
    add hl, de
    srl h
    rr l
_height:
    push hl
    call gun_height
    ex de, hl
    pop hl
    or a
    sbc hl, de
    call times_8
    ld a, h
    push af
    call absolute
    ld a, (shot_steps)
    ld c, a
    call divide
    pop af
    rla
    call c, negate
    ex (sp), hl
    ld a, SFX_ENEMY_SHOT
    ld c, 0
; The tank at IX, with the kind IY, shoots in the direction HL.  Its shell rises by the number on
; the stack per step, and C is a part of S_OWNER.  A = sound effect.
shoot:
    call play_sfx
    ld a, c
    add a, (iy + KIND_DAMAGE)
    push af
    ld de, obj_cos
    call cos_sin
    call gun_height
    call times_8
    push hl
    push ix
    pop hl
    inc hl
    inc hl                          ; E_X
    ; A shell that is not used, or the last one
    ld ix, shells
    ld b, SHELLS - 1
    ld de, S_SIZE
_next:
    ld a, (ix + S_LIFE)
    or a
    jr z, _free
    add ix, de
    djnz _next
_free:
    push ix
    pop de
    inc de
    inc de
    ld bc, 4
    ldir
    ld (ix + S_LIFE), SHELL_LIFE
    ld a, SHELL_SPEED / 4
    ld de, obj_sin
    call small_multiply
    ld (ix + S_VX), l
    ld (ix + S_VX + 1), h
    ld a, SHELL_SPEED / 4
    ld de, obj_cos
    call small_multiply
    ld (ix + S_VZ), l
    ld (ix + S_VZ + 1), h
    pop hl
    ld (ix + S_Y), l
    ld (ix + S_Y + 1), h
    pop af
    ld (ix + S_OWNER), a
    pop hl
    ld (ix + S_VY), l
    ld (ix + S_VY + 1), h
    ld a, (cover_class)
    ld (ix + S_BONUS), a
    ret

LEAD_WAVE:          equ 4

step_shell:
    dec (ix + S_LIFE)
    push ix
    pop hl
    inc hl
    inc hl                          ; Position,
    ld d, h
    ld a, l
    add a, S_VX - S_X
    ld e, a                         ; and speed.  The shells are all in the same page.
    ld b, 3
_axis:
    ld a, (de)
    add a, (hl)
    ld (hl), a
    inc hl
    inc de
    ld a, (de)
    adc a, (hl)
    ld (hl), a
    inc hl
    inc de
    djnz _axis
    ; Has it hit the ground?
    call ground_below
    call times_8
    ex de, hl
    ld l, (ix + S_Y)
    ld h, (ix + S_Y + 1)
    bit 7, h
    jr nz, _ground
    or a
    sbc hl, de
    jr nc, _in_the_air
_ground:
    ld a, BURST_DUST
    call shell_ends
    ld a, SFX_DUST
    jp play_sfx
_in_the_air:
    bit 7, (ix + S_OWNER)
    jr z, _enemy_shell
    ld iy, enemies
    ld b, OBJECTS
_enemy:
    push bc
    ld a, (iy + E_STATE)
    dec a
    cp ST_DYING - 1
    call c, _hit
    pop bc
    ret c
    ld de, E_SIZE
    add iy, de
    djnz _enemy
    ret
_enemy_shell:
    ld iy, player
    call _hit
    ld a, (ix + S_LIFE)
    or a
    ret z
    ld a, (siege)
    or a
    ret z
    ld iy, site
    ld a, (iy + E_STATE)
    cp ST_SITE
    ret nz
    call shell_hits
    ret nc
    jp site_hit
_hit:
    ; Has it hit the tank at IY?  Carry if it has.
    ld a, (iy + E_HEALTH)
    or a
    ret z
    call shell_hits
    ret nc
    push af
    ld l, (iy + E_KIND)
    ld h, (iy + E_KIND + 1)
    ld de, KIND_FLAGS
    add hl, de
    bit FLAG_FRIEND, (hl)
    jr z, _damage
    pop af
    ld a, BURST_HIT
    call shell_ends
    scf
    ret
_damage:
    pop af
    rra
    ld a, (ix + S_OWNER)
    res 7, a
    jr c, _turret
    add a, a                        ; Twice the damage to the hull.
_turret:
    ld b, a
    ld a, (iy + E_HEALTH)
    sub b
    jr nc, _health
    xor a
_health:
    ld (iy + E_HEALTH), a
    bit 7, (ix + S_OWNER)
    jr nz, _enemy_hit
    ld (ix + S_LIFE), 0
    ld a, 30
    ld (shake), a
    ld a, SFX_HIT
    jp play_sfx
_enemy_hit:
    or a
    jr z, _destroyed
    ld a, BURST_HIT
    call shell_ends
    ld a, SFX_CLANG
    call play_sfx
    ; It does not stay where it is.
    push ix
    push iy
    push iy
    pop ix
    call get_kind
    ld (ix + E_AIM), 0
    call new_place
    pop iy
    pop ix
    scf
    ret
_destroyed:
    ld (iy + E_STATE), ST_DYING
    ld (iy + E_LIFT), 0
    ld (iy + E_AIM), 0
    ld a, BURST_BOOM
    call shell_ends
    ; Twice the score if the hull of the player was hidden.
    push iy
    ld l, (iy + E_KIND)
    ld h, (iy + E_KIND + 1)
    ld de, KIND_SCORE
    add hl, de
    ld b, (hl)
    ld de, text_destroyed
    ld a, (ix + S_BONUS)
    cp COVER_HULL
    jr nz, _score
    sla b
    ld de, text_from_cover
_score:
    push bc
    call show_message
    pop bc
    ld a, b
    call add_score
    pop iy
    ld a, SFX_BOOM
    call play_sfx
    scf
    ret

; Is the shell IX inside the tank at IY?  Carry if it is, and then A = 0 for the hull, and 1 for the
; turret.  Keeps IX and IY.
shell_hits:
    call object_offset
    ld (see_x), hl
    ld (see_z), de
    call are_close
    ret nc
    ld l, (iy + E_HEADING)
    ld h, (iy + E_HEADING + 1)
    ld de, obj_cos
    call cos_sin
    push ix
    ; Along the tank, and across.
    ld hl, (see_x)
    ld de, obj_sin
    call multiply
    push hl
    ld hl, (see_z)
    ld de, obj_cos
    call multiply
    pop de
    add hl, de
    call absolute
    push hl
    ld hl, (see_x)
    ld de, obj_cos
    call multiply
    push hl
    ld hl, (see_z)
    ld de, obj_sin
    call multiply
    ex de, hl
    pop hl
    or a
    sbc hl, de
    call absolute
    pop de
    pop ix
    ld b, h
    ld c, l                         ; DE = along, BC = across
    ; The height above the ground.
    ld l, (ix + S_Y)
    ld h, (ix + S_Y + 1)
    call eighth
    push de
    ld e, (iy + E_GROUND)
    ld d, (iy + E_GROUND + 1)
    or a
    sbc hl, de
    pop de
    ld a, h                         ; In units of 4
    srl a
    rr l
    srl a
    rr l
    or a
    ret nz
    push iy
    push hl
    push ix
    push iy
    pop ix
    call get_kind
    pop ix
    pop hl
    call _inside
    pop iy
    ret
_inside:
    ld a, l
    cp (iy + KIND_HULL)
    jr nc, _turret
    ld l, (iy + KIND_LENGTH)
    call _shorter
    ret nc
    ld d, b
    ld e, c
    ld l, (iy + KIND_WIDTH)
    call _shorter
    ld a, 0
    ret
_turret:
    cp (iy + KIND_TOP)
    ret nc
    ld l, (iy + KIND_TLENGTH)
    call _shorter
    ret nc
    ld d, b
    ld e, c
    ld l, (iy + KIND_TWIDTH)
    call _shorter
    ld a, 1
    ret
_shorter:
    ; Carry if DE < L * 4 + 32
    ld h, 0
    add hl, hl
    add hl, hl
    ld a, l
    add a, 32
    ld l, a
    jr nc, _compare
    inc h
_compare:
    ex de, hl
    or a
    sbc hl, de
    ret
; --- Bursts ------------------------------------------------------------------

B_AGE:              equ 0           ; Steps, 0 = free.
B_KIND:             equ 1           ; How large it gets, in units of Y / 16.
B_X:                equ 2
B_Z:                equ 4
B_Y:                equ 6

BURST_DUST:         equ 20
BURST_HIT:          equ 40
BURST_BOOM:         equ 110

; The shell IX ends here, with a burst of the size A.  Keeps IX and IY.
shell_ends:
    ld (ix + S_LIFE), 0
    ld c, a
    ld hl, next_burst
    ld a, (hl)
    add a, B_SIZE
    and B_SIZE * BURSTS - 1
    ld (hl), a
    ld hl, bursts
    call add_hl_a
    ld (hl), 1
    inc hl
    ld (hl), c
    inc hl
    push ix
    pop de
    inc de
    inc de
    ex de, hl
    ld bc, 4
    ldir
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call eighth
    ex de, hl
    ld (hl), e
    inc hl
    ld (hl), d
    ret
