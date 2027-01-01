; --- Guards ------------------------------------------------------------------
;
; A guard is as wide as 2 x 2 cells, and walks from node to node.  A node is a corner between four cells,
; and has the number of the cell at its lower right.  Every guard moves in every other step of
; the game, half of them in turn, so only half of the lanterns have to be drawn in a step.
;
; Directions have 16 steps, counterclockwise: 0 = right, 4 = up, 8 = left, 12 = down.  Guards only walk in four
; of them, 0 to 3, which are multiplied by 4.

G_TYPE:             equ 0           ; 0 = none, or GUARD_*.
G_X:                equ 1
G_Y:                equ 2
G_DIR:              equ 3           ; Where it looks,
G_AIM:              equ 4           ; and where it wants to look.
G_STATE:            equ 5           ; See STATE_*.
G_TIME:             equ 6
G_ALARM:            equ 7           ; Grows while it sees the thief, up to ALARM_MAX.
G_ROUTE:            equ 8           ; Next entry of its route (word).
G_START:            equ 10          ; The first one (word).
G_HOME:             equ 12          ; Last node on its route: address in MAP (word).
G_GOAL:             equ 14          ; Where it wants to go (word).
G_WAIT:             equ 16          ; 1 = it waits for find_path.
G_LEG:              equ 17          ; Next entry in G_PATH.
G_LEFT:             equ 18          ; Nodes until then.
G_HEAD:             equ 19          ; Direction of its steps, 0 to 3.
G_STEP:             equ 20          ; Pixels to the next node.
G_PURPOSE:          equ 21          ; See PURPOSE_*.
G_LAMP:             equ 22          ; The lamp that it wants to light (word).
G_KEY:              equ 24          ; 1 = there is a key on its belt.
G_LOOK:             equ 25          ; Looks around that are left.
G_WALK:             equ 26          ; Counts steps, for its feet.
G_BARK:             equ 27          ; Time until the dog barks again.
G_PATH:             equ 28          ; Direction * 64 + number of nodes, 0 = end.
PATH_LEGS:          equ 11

GUARD_BEAM:         equ 1
GUARD_ROUND:        equ 2           ; Its lantern shines in all directions.
GUARD_DOG:          equ 3           ; No light, but it smells the thief.

STATE_ROUTE:        equ 0
STATE_NOTICE:       equ 1           ; It has noticed something, and turns there.
STATE_WALK:         equ 2           ; On the way to G_GOAL.
STATE_LOOK:         equ 3           ; Looks around.
STATE_LIGHT:        equ 4           ; Lights a lamp.
STATE_CHASE:        equ 5

PURPOSE_CHECK:      equ 0           ; Something to find out
PURPOSE_LAMP:       equ 1
PURPOSE_HOME:       equ 2

ALARM_MAX:          equ 9           ; It begins to run.
ALARM_GLIMPSE:      equ 2           ; It wants to know what this was.
ALARM_NEAR:         equ 40          ; The alarm grows faster within these distances, in pixels.
ALARM_MIDDLE:       equ 72
SIGHT:              equ 120         ; It does not see anything farther away.
SMELL:              equ 44
TOUCH:              equ 8           ; This close, it has caught the thief.
SHOUT:              equ 90          ; Who begins to run calls others from this far away.
BARK:               equ 140
LOSE_TIME:          equ 5           ; It knows for this long where the thief went.

; Is this the turn of guard IX?  Its number is B, from GUARDS down to 1.
move_guards:
    xor a
    ld (watched), a
    ; They look for the next lamp when all of them have had a turn.
    ld hl, lamp_next
    ld a, (step_count)
    rra
    ld a, (hl)
    jr c, _lamp
    inc a
    cp LAMPS_MAX
    jr c, _lamp
    xor a
_lamp:
    ld (hl), a
    ld ix, guards
    ld b, GUARDS
_guard:
    push bc
    ld a, (ix + G_TYPE)
    or a
    jr z, _next
    ld a, (step_count)
    xor b
    rra
    jr nc, _still
    call move_guard
    call guard_light
_still:
    ld a, (no_thief)
    or a
    jr nz, _next
    call catch_thief
    ld hl, watched
    ld a, (ix + G_ALARM)
    cp (hl)
    jr c, _next
    ld (hl), a
_next:
    pop bc
    ld de, G_SIZE
    add ix, de
    djnz _guard
    ret

; The lantern of guard IX, which is number GUARDS - B.  B is on the stack.
guard_light:
    ld hl, 2
    add hl, sp
    inc hl
    ld a, GUARDS
    sub (hl)                        ; Number
    ld b, a
    ld a, (ix + G_TYPE)
    cp GUARD_DOG
    ret z
    ld hl, round_shape
    cp GUARD_ROUND
    jr z, _shape
    ; 13 bytes for every direction.
    ld a, (ix + G_DIR)
    ld l, a
    add a, a
    add a, l
    add a, a
    add a, a
    add a, l
    ld hl, beam_shapes
    rst add_hl_a
_shape:
    ex de, hl
    ld l, (ix + G_X)
    ld h, (ix + G_Y)
    push ix
    ld ix, lights
    ld a, b
    add a, a
    add a, b
    add a, a                        ; * L_SIZE
    ld c, a
    ld b, 0
    add ix, bc
    call set_light
    pop ix
    ret

catch_thief:
    ld a, (ix + G_X)
    ld hl, thief_x
    sub (hl)
    add a, TOUCH
    cp 2 * TOUCH + 1
    ret nc
    inc hl
    ld a, (ix + G_Y)
    sub (hl)
    add a, TOUCH
    cp 2 * TOUCH + 1
    ret nc
    ld a, (ix + G_TYPE)
    cp GUARD_DOG
    ret z
    ld a, OUTCOME_CAUGHT
    ld (outcome), a
    ret

; --- What a guard does -------------------------------------------------------

move_guard:
    ld a, (no_thief)
    or a
    jr nz, _no_thief
    ld a, (ix + G_TYPE)
    cp GUARD_DOG
    jp z, move_dog
    call watch_thief
    call watch_lamps
_no_thief:
    call turn_guard
guard_state:
    ld a, (ix + G_STATE)
    or a
    jp z, follow_route
    dec a
    jr z, _notice
    dec a
    jr z, _walk
    dec a
    jr z, _look
    dec a
    jp z, light_lamp
    ; STATE_CHASE
    jp chase_thief

_notice:
    dec (ix + G_TIME)
    ret nz
    ld (ix + G_STATE), STATE_WALK
    jp want_path

_walk:
    ld a, (ix + G_STEP)
    or a
    jp nz, go_on
    ld a, (ix + G_WAIT)
    or a
    ret nz
    call next_on_path
    ret nz
    ; It is there.
    ld a, (ix + G_PURPOSE)
    cp PURPOSE_HOME
    jr z, _home
    cp PURPOSE_LAMP
    jr nz, look_around
    ld l, (ix + G_LAMP)
    ld h, (ix + G_LAMP + 1)
    call lamp_middle
    call angle_to
    ld (ix + G_AIM), a
    ld (ix + G_STATE), STATE_LIGHT
    ld (ix + G_TIME), 12
    ret
_home:
    ld (ix + G_STATE), STATE_ROUTE
    ld (ix + G_TIME), 0
    ret

_look:
    dec (ix + G_TIME)
    ret nz
    dec (ix + G_LOOK)
    jr z, go_home
    ld a, (ix + G_LOOK)
    rra
    ld a, (ix + G_DIR)
    jr c, _left
    add a, 3 + 6
_left:
    sub 3
    and 15
    ld (ix + G_AIM), a
    ld (ix + G_TIME), 9
    ret

look_around:
    ld (ix + G_STATE), STATE_LOOK
    ld (ix + G_LOOK), 4
    ld (ix + G_TIME), 5
    ret

go_home:
    ld l, (ix + G_HOME)
    ld h, (ix + G_HOME + 1)
    ld (ix + G_GOAL), l
    ld (ix + G_GOAL + 1), h
    ld (ix + G_PURPOSE), PURPOSE_HOME
    ld (ix + G_STATE), STATE_WALK
want_path:
    ld (ix + G_WAIT), 1
    ld (ix + G_LEG), 0
    ld (ix + G_LEFT), 0
    ld (ix + G_PATH), 0
    ; It still stands at a node if it has only turned for its next step.
    ld a, (ix + G_STEP)
    cp 8
    ret nz
    ld (ix + G_STEP), 0
    ret

; Lighting a lamp takes a moment.
light_lamp:
    dec (ix + G_TIME)
    ret nz
    ld l, (ix + G_LAMP)
    ld h, (ix + G_LAMP + 1)
    push hl
    pop iy
    ld (iy + LAMP_GUARD), 0
    ld a, (iy + LAMP_STATE)
    cp LAMP_OUT
    jr nz, look_around              ; Wet
    ld (iy + LAMP_STATE), LAMP_LIT
    push ix
    push iy
    pop ix
    call change_lamp
    pop ix
    rst sound
    db SFX_LIGHT
    jr look_around

; One step of the turn to G_AIM.
turn_guard:
    ld a, (ix + G_AIM)
    sub (ix + G_DIR)
    and 15
    ret z
    ld b, 1
    cp 9
    jr c, _left
    ld b, -1
    neg
    and 15
_left:
    ; Faster if it runs.
    cp 2
    ld a, b
    jr c, _slow
    ld c, a
    ld a, (ix + G_STATE)
    cp STATE_CHASE
    ld a, c
    jr nz, _slow
    add a, a
_slow:
    add a, (ix + G_DIR)
    and 15
    ld (ix + G_DIR), a
    ret

; --- Walking -----------------------------------------------------------------

; HL = node of guard IX, or the next one while it is between two.
guard_node:
    ld b, (ix + G_X)
    ld c, (ix + G_Y)
    call map_address
    ld a, (ix + G_STEP)
    or a
    ret z
    ; The address is rounded up and to the left.
    ld a, (ix + G_HEAD)
    or a
    jr z, _right
    cp 3
    ret nz
    ld de, 32
    add hl, de
    ret
_right:
    inc hl
    ret

; Begin to walk in direction A, 0 to 3.
start_step:
    ld (ix + G_HEAD), a
    add a, a
    add a, a
    ld (ix + G_AIM), a
    ld (ix + G_STEP), 8
    ld a, (ix + G_DIR)
    cp (ix + G_AIM)
    ret nz
; The next pixels, if it looks there.
go_on:
    ld a, (ix + G_HEAD)
    add a, a
    add a, a
    ld (ix + G_AIM), a
    sub (ix + G_DIR)
    inc a
    and 15
    cp 3
    ret nc
    ld c, 2
    ld a, (ix + G_STATE)
    cp STATE_CHASE
    jr nz, _slow
    ld c, 4
_slow:
    ld a, (ix + G_STEP)
    cp c
    jr nc, _not_over
    ld c, a                         ; It began to run between two nodes.
_not_over:
    sub c
    ld (ix + G_STEP), a
    inc (ix + G_WALK)
    ld a, (ix + G_HEAD)
    rra
    jr c, _vertical
    rra
    ld a, c
    jr nc, _right
    neg
_right:
    add a, (ix + G_X)
    ld (ix + G_X), a
    ret
_vertical:
    rra
    ld a, c
    jr c, _down
    neg
_down:
    add a, (ix + G_Y)
    ld (ix + G_Y), a
    ret

follow_route:
    ld a, (ix + G_STEP)
    or a
    jr nz, go_on
    ld a, (ix + G_TIME)
    or a
    jr z, _next
    dec (ix + G_TIME)
    ret
_next:
    ld l, (ix + G_ROUTE)
    ld h, (ix + G_ROUTE + 1)
_entry:
    ld a, (hl)
    cp $FF
    jr nz, _no_end
    ld l, (ix + G_START)
    ld h, (ix + G_START + 1)
    jr _entry
_no_end:
    add a, a
    jr nc, _node
    ; Look there.
    ld a, (hl)
    and 15
    ld (ix + G_AIM), a
    inc hl
    ld a, (hl)
    ld (ix + G_TIME), a
    inc hl
_keep:
    ld (ix + G_ROUTE), l
    ld (ix + G_ROUTE + 1), h
    ret
_node:
    ld c, (hl)
    inc hl
    ld a, (ix + G_X)
    rrca
    rrca
    rrca
    and $1F
    sub c
    jr nz, _horizontal
    ld a, (ix + G_Y)
    rrca
    rrca
    rrca
    and $1F
    sub (hl)
    jr nz, _vertical
    ; It is there.
    inc hl
    call _keep
    push hl
    call guard_node
    ld (ix + G_HOME), l
    ld (ix + G_HOME + 1), h
    pop hl
    jr _entry
_horizontal:
    ld a, 0
    jp c, start_step
    ld a, 2
    jp start_step
_vertical:
    ld a, 3
    jp c, start_step
    ld a, 1
    jp start_step

; Go to the next node of G_PATH.  Z = it has reached the end.
next_on_path:
    ld a, (ix + G_LEFT)
    or a
    jr nz, _same_leg
    push ix
    pop hl
    ld a, (ix + G_LEG)
    add a, G_PATH
    rst add_hl_a
    ld a, (hl)
    or a
    ret z
    inc (ix + G_LEG)
    ld b, a
    and $3F
    ld (ix + G_LEFT), a
    ld a, b
    rlca
    rlca
    and 3
    ld (ix + G_HEAD), a
_same_leg:
    dec (ix + G_LEFT)
    ld a, (ix + G_HEAD)
    call start_step
    or 1
    ret

chase_thief:
    ld a, (ix + G_STEP)
    or a
    jp nz, go_on
    ld a, (ix + G_TIME)
    cp LOSE_TIME
    jr nz, _follow
    ; It sees the thief, and runs in that direction, if nothing is in the way.
    call guard_node
    push hl
    ld hl, (thief_x)
    ld b, l
    ld c, h
    call angle_to
    pop hl
    add a, 2
    ld b, a
    rra
    rra
    and 3
    ld c, a                         ; The longer way
    call _free
    jr z, _run
    ld a, d
    cp 8
    jr c, _follow
    ld a, e
    cp 8
    jr c, _follow
    ld a, b                         ; The shorter one
    and 2
    dec a
    add a, c
    and 3
    ld c, a
    call _free
    jr nz, _follow
_run:
    ; The last path is not right any more.
    xor a
    ld (ix + G_WAIT), a
    ld (ix + G_LEFT), a
    ld (ix + G_LEG), a
    ld (ix + G_PATH), a
    ld (ix + G_GOAL + 1), a
    ld a, c
    jp start_step
; Z = there is space one node from HL in direction C.
_free:
    push hl
    push de
    ld hl, node_steps
    ld a, c
    add a, a
    rst add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    pop hl
    ex (sp), hl
    push hl
    add hl, de
    bit CELL_NARROW, (hl)
    pop hl
    pop de
    ret
_follow:
    ld a, (ix + G_WAIT)
    or a
    ret nz
    ; A new path, if the thief is somewhere else now.
    ld a, (ix + G_TIME)
    or a
    jr z, _lost
    call goal_thief
    jr z, _same
    jp want_path
_same:
_lost:
    call next_on_path
    ret nz
    ld a, (ix + G_TIME)
    or a
    ret nz
    jp look_around

; The goal is the place of the thief.  Z = it was already.
goal_thief:
    ld hl, (thief_x)
    ld b, l
    ld c, h
; ... or pixel B, C.
goal_pixel:
    call nearest_node
    ld a, l
    sub (ix + G_GOAL)
    ld b, a
    ld a, h
    sub (ix + G_GOAL + 1)
    or b
    ret z
    ld (ix + G_GOAL), l
    ld (ix + G_GOAL + 1), h
    ret

; HL = the free node that is nearest to pixel B, C.
nearest_node:
    ld a, b
    add a, 4
    ld b, a
    ld a, c
    add a, 4
    cp 8 * (CELL_ROWS - 1)
    jr c, _in_map
    ld a, 8 * (CELL_ROWS - 1) - 1   ; A vial can break in the outer wall.
_in_map:
    ld c, a
    call map_address
    ld de, _offsets
_try:
    ld a, (de)
    or a
    jr z, _take
    inc de
    push de
    ld e, a
    add a, a
    sbc a, a
    ld d, a                         ; Sign
    add hl, de
    pop de
_take:
    bit CELL_NARROW, (hl)
    ret z
    ld a, (de)
    or a
    jr nz, _try
    inc de
    ld a, (de)
    or a
    jr nz, _try
    ret
; Steps from each to the next one, after a 0 for the first one.
_offsets:
    db 0, 1, -2, 1 + 32, -64, 1, -2, 64, 2, 0, 0

; --- What a guard notices ----------------------------------------------------

; Does guard IX see the thief?
watch_thief:
    ld a, (thief_lit)
    or a
    jr z, _hidden
    ld hl, (thief_x)
    ld b, l
    ld c, h
    call can_see
    jr nc, _hidden
    ld (ix + G_TIME), LOSE_TIME
    ld a, (ix + G_STATE)
    cp STATE_CHASE
    ret z
    ld (ix + G_TIME), 8
    ; A = how fast the alarm grows.
    ld a, e                         ; Distance
    cp ALARM_NEAR
    ld b, 4
    jr c, _grow
    cp ALARM_MIDDLE
    ld b, 2
    jr c, _grow
    dec b
_grow:
    ld a, (ix + G_ALARM)
    add a, b
    ld (ix + G_ALARM), a
    cp ALARM_MAX
    jr nc, _run
    cp ALARM_GLIMPSE
    ret c
    ld hl, (thief_x)
    ld b, l
    ld c, h
    jp alert
_run:
    ld (ix + G_ALARM), ALARM_MAX
    call leave_lamp
    ld (ix + G_STATE), STATE_CHASE
    ld (ix + G_TIME), LOSE_TIME
    call goal_thief
    call want_path
    ld hl, times_seen
    inc (hl)
    jr nz, _count
    dec (hl)
_count:
    rst sound
    db SFX_SEEN
    ; It calls the others.
    ld b, (ix + G_X)
    ld c, (ix + G_Y)
    ld d, SHOUT
    jp call_guards
_hidden:
    ld a, (ix + G_STATE)
    cp STATE_CHASE
    jr z, _lose
    ld a, (ix + G_ALARM)
    or a
    ret z
    dec (ix + G_ALARM)
    ret
_lose:
    ld a, (ix + G_TIME)
    or a
    ret z
    dec (ix + G_TIME)
    ret nz
    ld (ix + G_ALARM), ALARM_MAX - 2
    ret

; Carry = guard IX can see pixel B, C: it looks in that direction, and nothing is in the way.
; A light is not necessary.  Returns E = distance.
can_see:
    call angle_to                   ; D, E = distances
    sub (ix + G_DIR)
    add a, 2
    and 15
    cp 5
    ret nc
; Carry = nothing is between the guard and a place at the distances D, E.
free_sight:
    ld a, d
    cp e
    jr nc, _wide
    ld a, e
_wide:
    cp SIGHT
    ret nc
    push af                         ; The larger one
    ld (sight_offset + 1), a
    ; Follow the line in steps of 4 pixels along the longer side.
    ld a, d
    cp e
    jr c, _steep
    ld h, d
    ld l, e                         ; H = longer side, L = shorter side
    ld a, 1
    jr _begin
_steep:
    ld h, e
    ld l, d
    xor a
_begin:
    ld (sight_axis + 1), a
    ; Steps in both directions.
    ld a, b
    cp (ix + G_X)
    ld d, 4
    jr nc, _right
    ld d, -4
_right:
    ld a, c
    cp (ix + G_Y)
    ld e, 4
    jr nc, _down
    ld e, -4
_down:
    ld b, (ix + G_X)
    ld c, (ix + G_Y)
    ld a, h
    srl a
    ld iyh, a                       ; Error
    ld a, h
    rrca
    rrca
    and $3F
    jr z, sight_free
    ld iyl, a                       ; Steps
sight_step:
    ld a, iyh
    sub l
    ld iyh, a
    push hl
    jr nc, sight_axis
    add a, h
    ld iyh, a
    ; Both directions
    ld a, b
    add a, d
    ld b, a
    ld a, c
    add a, e
    ld c, a
    jr sight_test
sight_axis:
    ld a, 0
    or a
    jr z, _vertical
    ld a, b
    add a, d
    ld b, a
    jr sight_test
_vertical:
    ld a, c
    add a, e
    ld c, a
sight_test:
    call map_address
    bit CELL_OPAQUE, (hl)
    pop hl
    jr nz, sight_blocked
    dec iyl
    jr nz, sight_step
sight_free:
    pop af
sight_offset:
    ld e, 0
    scf
    ret
sight_blocked:
    pop af
    or a
    ret

; A = direction from guard IX to pixel B, C.  D, E = distances.
angle_to:
    ld l, 0
    ld a, b
    sub (ix + G_X)
    jr nc, _right
    neg
    inc l
_right:
    ld d, a
    ld a, c
    sub (ix + G_Y)
    jr nc, _below
    neg
    set 1, l
_below:
    ld e, a
    push hl
    ; Sixteenths from the horizontal: 5 * small < large, or 3 * small < 2 * large.
    ld a, d
    cp e
    jr c, _steep
    ld h, d
    ld l, e
    call _sector
    jr _quadrant
_steep:
    ld h, e
    ld l, d
    call _sector
    neg
    add a, 4
_quadrant:
    pop hl
    ; Right and below: 16 - A, left and below: 8 + A, right and above: A, left and above: 8 - A.
    bit 1, l
    jr nz, _above
    bit 0, l
    jr z, _negative
    add a, 8
    ret
_above:
    bit 0, l
    ret z
    sub 8
_negative:
    neg
    and 15
    ret
_sector:
    push bc
    push de
    ld d, 0
    ld e, h                         ; DE = large
    ld h, d
    ld b, h
    ld c, l
    add hl, hl
    push hl
    add hl, hl
    add hl, bc                      ; 5 * small
    or a
    sbc hl, de
    pop hl
    ld a, 0
    jr c, _found
    add hl, bc                      ; 3 * small
    sbc hl, de
    sbc hl, de
    inc a
    jr c, _found
    inc a
_found:
    pop de
    pop bc
    ret

; Something at pixel B, C makes guard IX curious.
alert:
    ld a, (ix + G_STATE)
    cp STATE_CHASE
    ret z
    push bc
    call leave_lamp
    pop bc
    push bc
    call angle_to
    ld (ix + G_AIM), a
    pop bc
    call goal_pixel
    ld a, (ix + G_PURPOSE)
    ld (ix + G_PURPOSE), PURPOSE_CHECK
    ld c, a
    ld a, (ix + G_STATE)
    cp STATE_NOTICE
    ret z
    ; It is already looking for something: it just goes there instead.
    cp STATE_LOOK
    jr z, _again
    cp STATE_WALK
    jr nz, _notice
    ld a, c
    or a                            ; PURPOSE_CHECK
    jr nz, _notice
_again:
    ld (ix + G_STATE), STATE_WALK
    jp want_path
_notice:
    ld (ix + G_WAIT), 0
    ld (ix + G_STATE), STATE_NOTICE
    ld (ix + G_TIME), 8
    rst sound
    db SFX_NOTICE
    ret

; It does not want to light its lamp any more.
leave_lamp:
    ld l, (ix + G_LAMP)
    ld h, (ix + G_LAMP + 1)
    ld a, h
    or a
    ret z
    ld (ix + G_LAMP + 1), 0
    ld a, LAMP_GUARD
    rst add_hl_a
    ld (hl), 0
    ret

; Guards within D pixels of B, C hear something there.  Keeps IX.
guards_hear:
    push ix
    ld ix, guards
    ld e, GUARDS
_guard:
    push de
    push bc
    ld a, (ix + G_TYPE)
    or a
    jr z, _next
    cp GUARD_DOG
    jr z, _next
    call in_range
    jr nc, _next
    call alert
_next:
    pop bc
    ld de, G_SIZE
    add ix, de
    pop de
    dec e
    jr nz, _guard
    pop ix
    ret

; Carry = B, C is not more than D pixels away from guard IX: the larger distance and half of the other.
in_range:
    push bc
    push de
    ld h, d
    push hl
    call angle_to
    pop hl
    ld a, d
    cp e
    jr nc, _wide
    ld d, e
    ld e, a
_wide:
    srl e
    ld a, d
    add a, e
    jr nc, _compare
    ld a, 255
_compare:
    cp h
    pop de
    pop bc
    ret

; Guards within D pixels of B, C go to the thief.
call_guards:
    push ix
    ld ix, guards
    ld e, GUARDS
_guard:
    push de
    push bc
    ld a, (ix + G_TYPE)
    or a
    jr z, _next
    cp GUARD_DOG
    jr z, _next
    call in_range
    jr nc, _next
    ld hl, (thief_x)
    ld b, l
    ld c, h
    call alert
_next:
    pop bc
    ld de, G_SIZE
    add ix, de
    pop de
    dec e
    jr nz, _guard
    pop ix
    ret

; A dog follows its route, and barks when it smells the thief.
move_dog:
    ld hl, (thief_x)
    ld b, l
    ld c, h
    ld d, SMELL
    call in_range
    jr nc, _calm
    call angle_to
    ld (ix + G_AIM), a
    call free_sight
    jr nc, _calm
    ld (ix + G_ALARM), ALARM_MAX
    call turn_guard
    dec (ix + G_BARK)
    ret p
    ld (ix + G_BARK), 10
    rst sound
    db SFX_BARK
    ld b, (ix + G_X)
    ld c, (ix + G_Y)
    ld d, BARK
    jr call_guards
_calm:
    ld (ix + G_ALARM), 0
    ld (ix + G_BARK), 2
    call turn_guard
    jp follow_route

; Guard IX looks at one of the lamps.  Is it out?
watch_lamps:
    ld a, (ix + G_STATE)
    or a
    ret nz
    ld a, (lamp_next)
    ld b, a
    add a, a
    add a, b
    add a, a                        ; * LAMP_SIZE
    ld iy, LAMPS
    ld e, a
    ld d, 0
    add iy, de
    ld a, (iy + LAMP_STATE)
    cp LAMP_OUT
    ret nz
    ld a, (iy + LAMP_GUARD)
    or a
    ret nz
    push iy
    pop hl
    push hl
    call lamp_middle
    call can_see
    pop hl
    ret nc
    ; Go there and light it.
    push hl
    pop iy
    ld (iy + LAMP_GUARD), 1
    ld (ix + G_LAMP), l
    ld (ix + G_LAMP + 1), h
    push hl
    call lamp_middle
    call angle_to
    ld (ix + G_AIM), a
    pop hl
    inc hl
    inc hl
    inc hl
    ld b, (hl)                      ; LAMP_NODE_X
    inc hl
    ld c, (hl)
    ld a, b
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, c
    add a, a
    add a, a
    add a, a
    ld c, a
    call map_address
    ld (ix + G_GOAL), l
    ld (ix + G_GOAL + 1), h
    ld (ix + G_PURPOSE), PURPOSE_LAMP
    ld (ix + G_STATE), STATE_NOTICE
    ld (ix + G_TIME), 10
    rst sound
    db SFX_NOTICE
    ret

; B, C = middle of the lamp at HL, in pixels.
lamp_middle:
    inc hl
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    add a, 4
    ld b, a
    inc hl
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    add a, 4
    ld c, a
    ret

; --- Finding a way -----------------------------------------------------------
;
; find_path searches from the goal to the guard, in all directions at the same time, a few
; nodes in every step of the game.  Each node in MAP then knows the direction to the goal.

PATH_NODES:         equ 56          ; In one step

path_work:
    ld a, (path_guard + 1)
    or a
    jr nz, _go_on
    ; Who is next?
    ld ix, guards
    ld b, GUARDS
_guard:
    ld a, (ix + G_WAIT)
    or a
    jr nz, _begin
    ld de, G_SIZE
    add ix, de
    djnz _guard
    ret
_begin:
    ld (path_guard), ix
    ; Forget the last search.
    ld hl, MAP
    ld bc, CELL_ROWS * 2            ; 16 cells at once
_clear:
    push bc
    rept 16
    res CELL_VISITED, (hl)
    inc l
    endm
    pop bc
    ld a, l
    or a
    jr nz, _same_page
    inc h
_same_page:
    dec c
    jr nz, _clear
    ld l, (ix + G_GOAL)
    ld h, (ix + G_GOAL + 1)
    ld (path_goal), hl
    bit CELL_NARROW, (hl)           ; There is no free node near it.
    jr nz, _no_way
    set CELL_VISITED, (hl)
    ld (QUEUE), hl
    xor a
    ld (path_out), a
    ld a, 2
    ld (path_in), a
    ret
_go_on:
    ld ix, (path_guard)
    ld a, (ix + G_WAIT)
    or a
    jr z, _cancel
    ; The guard may have another goal by now.
    ld de, (path_goal)
    ld a, e
    cp (ix + G_GOAL)
    jr nz, _cancel
    ld a, d
    cp (ix + G_GOAL + 1)
    jr nz, _cancel
    call guard_node
    ld (path_from), hl
    bit CELL_VISITED, (hl)
    jr nz, path_found
    ld b, PATH_NODES
_node:
    ld a, (path_out)
    ld l, a
    ld a, (path_in)
    cp l
    jr z, _no_way
    ld h, QUEUE / 256
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    ld a, l
    ld (path_out), a
    ex de, hl
    ; The direction in a node leads back to this one.
    inc hl
    ld c, 2 * 32
    call path_visit
    dec hl
    dec hl
    ld c, 0
    call path_visit
    ld de, 1 - 32
    add hl, de
    ld c, 3 * 32
    call path_visit
    ld de, 64
    add hl, de
    ld c, 1 * 32
    call path_visit
    djnz _node
    ret
_no_way:
    ; It looks around where it is.
    ld (ix + G_PATH), 0
    ld (ix + G_WAIT), 0
_cancel:
    ld hl, 0
    ld (path_guard), hl
    ret

; Node HL can be reached with direction C.
path_visit:
    ld a, (hl)
    and 1 << CELL_NARROW + 1 << CELL_VISITED
    ret nz
    ld a, (hl)
    and $8F
    or c
    or 1 << CELL_VISITED
    ld (hl), a
    push hl
    ex de, hl
    ld a, (path_in)
    ld l, a
    ld h, QUEUE / 256
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld a, l
    ld (path_in), a
    pop hl
    ret

; Write down the way from the guard at IX to the goal.
path_found:
    push ix
    pop iy
    ld hl, (path_from)
    ld b, PATH_LEGS
_leg:
    ; Is this the goal?
    ld de, (path_goal)
    or a
    sbc hl, de
    add hl, de
    jr z, _end
    ld a, (hl)
    and $60
    ld c, a                         ; Direction * 32
    ld a, c
    rlca
    rlca
    rlca
    push hl
    ld hl, node_steps
    add a, a
    rst add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    pop hl
    push bc
    ld b, 0                         ; Nodes
_same:
    add hl, de
    inc b
    ld a, (hl)
    and $60
    cp c
    jr nz, _corner
    ld a, (path_goal)
    cp l
    jr nz, _same
    ld a, (path_goal + 1)
    cp h
    jr nz, _same
_corner:
    ld a, c
    add a, a
    or b
    ld (iy + G_PATH), a
    inc iy
    pop bc
    djnz _leg
_end:
    ld (iy + G_PATH), 0
    ld (ix + G_WAIT), 0
    ld (ix + G_LEG), 0
    ld (ix + G_LEFT), 0
    ld hl, 0
    ld (path_guard), hl
    ret
node_steps:
    dw 1, -32, -1, 32
