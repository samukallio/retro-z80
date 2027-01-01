; --- Computer player ---------------------------------------------------------
;
; The computer plays worm 2 by pressing buttons, so that it follows the same rules as a player.
; It has a goal: the other worm, or a random place for a while when it got stuck.  When it can
; see the other worm, it aims and shoots.  Otherwise it goes to the goal, and uses the rope to
; get up and digs through dirt.

BOT_REACTION:       equ 5           ; How often the line to the player must be free, each time
                                    ; takes 4 frames.
BOT_ERROR:          equ 15          ; Mask: it aims up to half of this beside the player.
BOT_HIT:            equ 7           ; Shoots if it would miss by less than this.
BOT_ROCKET_SPACE:   equ 40          ; Minimum distances.
BOT_WALK_SPACE:     equ 72
BOT_SWEEP:          equ 20          ; Frames until it digs in other directions.
BOT_ROPE_TIME:      equ 130          ; Frames until it lets go or throws the rope again.
BOT_NEAR:           equ 9           ; Distance at which a cell of the way is reached.
BOT_AHEAD:          equ 4           ; Cells of the way that it looks at.
BOT_DIG_COST:       equ 1           ; Additional time for a cell with dirt,
BOT_DIG_UP_COST:    equ 1           ; and if the way leads up.  Up to 7.
BOT_JUMP_COST:      equ 1           ; 2 cells above the ground,
BOT_FALL_COST:      equ 3           ; higher, sideways,
BOT_AIR_COST:       equ 6           ; and higher, up.
PROBE_POINTS:       equ 32
PROBE_STEP:         equ 8           ; Points per frame.

; Replace the buttons of player 2, if there is only one player.
bot:
    ld a, (two_players)
    or a
    ret nz
    ld (bot_buttons), a
    ld ix, worm2
    ld a, (ix + W_DEAD)
    or a
    jr nz, _dead
    call bot_plan
    call bot_probe
    call bot_search
    call bot_act
    jr _press
_dead:
    xor a
    ld (bot_sees), a
    ld (bot_detour), a
    ld (probe_left), a
    ld (bot_path_left), a
    ld (search_state), a
_press:
    ld hl, bot_held
    ld a, (hl)
    cpl
    ld c, a
    ld a, (bot_buttons)
    ld (hl), a
    ld (inputs + 1), a
    and c
    ld (presses + 1), a
    ret

; Press the buttons in A.
bot_press:
    ld hl, bot_buttons
    or (hl)
    ld (hl), a
    ret

; Choose the goal, and find out if it is stuck.
bot_plan:
    ld hl, bot_wait
    ld a, (hl)
    or a
    jr z, _ready
    dec (hl)
_ready:
    ld hl, bot_time
    inc (hl)
    ld a, (hl)
    and 31
    jr nz, _no_error
    call random
    and BOT_ERROR
    sub BOT_ERROR / 2
    ld (bot_error), a
_no_error:
    ld a, (hl)
    and 63
    jr nz, _distance
    ; Compare the position with the last one.
    ld hl, bot_x
    ld a, (ix + W_X + 1)
    ld d, (hl)
    ld (hl), a
    sub d
    call absolute
    ld e, a
    inc hl
    ld a, (ix + W_Y + 1)
    ld d, (hl)
    ld (hl), a
    sub d
    call absolute
    add a, e
    jr c, _distance
    cp 12
    jr nc, _distance
    ld a, (bot_sees)
    or a
    jr nz, _distance
    ; Stuck: go to another place first.
    ld a, 224
    call random_below
    add a, 16
    ld (bot_goal), a
    ld a, 208
    call random_below
    add a, 24
    ld (bot_goal + 1), a
    call random
    and 63
    add a, 20
    ld (bot_detour), a
_distance:
    ld a, (worm1 + W_X + 1)
    ld c, a
    ld a, (worm1 + W_Y + 1)
    ld b, a
    ld hl, bot_detour
    ld a, (hl)
    or a
    jr z, _goal
    dec (hl)
    ld bc, (bot_goal)
_goal:
    ld (bot_target), bc
; Measure the distance to row B, column C.
bot_measure:
    ld a, c
    sub (ix + W_X + 1)
    ld l, a
    sbc a, a
    ld h, a
    ld (bot_dx), hl
    ld a, b
    sub (ix + W_Y + 1)
    ld l, a
    sbc a, a
    ld h, a
    ld (bot_dy), hl
    ; The larger one
    call absolute_word
    ld e, l
    ld hl, (bot_dx)
    call absolute_word
    ld a, l
    cp e
    jr nc, _larger
    ld a, e
_larger:
    ld (bot_distance), a
    ret

absolute:
    or a
    ret p
    neg
    ret

absolute_word:
    bit 7, h
    ret z
    jp negate

; Follow the line to the other worm, a part of it in every frame.  bot_sees counts how often
; there was no ground in the way.
bot_probe:
    ld a, (bot_detour)
    or a
    jr nz, _blocked
    ld a, (worm1 + W_DEAD)
    or a
    jr nz, _blocked
    ld a, (probe_left)
    or a
    jr nz, _go_on
    ; A new line, with 1/32 of the distance as the step.
    ld h, (ix + W_X + 1)
    ld l, $80
    ld (probe_x), hl
    ld h, (ix + W_Y + 1)
    ld (probe_y), hl
    ld hl, (bot_dx)
    add hl, hl
    add hl, hl
    add hl, hl
    ld (probe_dx), hl
    ld hl, (bot_dy)
    add hl, hl
    add hl, hl
    add hl, hl
    ld (probe_dy), hl
    ld a, PROBE_POINTS
    ld (probe_left), a
_go_on:
    ld b, PROBE_STEP
_point:
    push bc
    ld hl, (probe_x)
    ld de, (probe_dx)
    add hl, de
    ld (probe_x), hl
    ld c, h
    ld hl, (probe_y)
    ld de, (probe_dy)
    add hl, de
    ld (probe_y), hl
    ld b, h
    call solid
    pop bc
    jr nz, _blocked
    djnz _point
    ld hl, probe_left
    ld a, (hl)
    sub PROBE_STEP
    ld (hl), a
    ret nz
    ld hl, bot_sees
    ld a, (hl)
    cp BOT_REACTION
    ret nc
    inc (hl)
    ret
_blocked:
    xor a
    ld (probe_left), a
    ld (bot_sees), a
    ret

bot_act:
    ld a, (bot_sees)
    cp BOT_REACTION
    jp c, bot_travel

; The other worm is visible.
    ld hl, (bot_dy)                 ; Not exactly there.
    ld a, (bot_error)
    ld e, a
    add a, a
    sbc a, a
    ld d, a
    add hl, de
    ld a, (ix + W_WEAPON)
    cp 2
    jr nz, _straight
    ; A bomb falls: aim higher.
    ld a, (bot_distance)
    rrca
    rrca
    and $3F
    ld e, a
    ld d, 0
    or a
    sbc hl, de
_straight:
    ld (bot_dy), hl
    call bot_turn
    ret nz
    call bot_aim
    ; Move: come closer, and jump now and then.
    ld a, (bot_distance)
    cp BOT_WALK_SPACE
    call nc, bot_walk
    call random
    and 63
    ld a, 1 << BTN_B
    call z, bot_press
    call bot_weapon
    ret nz
    ld a, (bot_miss)
    cp BOT_HIT
    ret nc
    ld a, (ix + W_CHORD)            ; After digging, A has to be released.
    or a
    ret nz
    ld a, 1 << BTN_A
    jp bot_press

; Look to the side where the goal is.  NZ if it has to turn first.
bot_turn:
    ld a, (bot_dx + 1)
    and 1
    xor (ix + W_LEFT)
    ret z
    call bot_walk
    or 1
    ret

; Walk to the side where the goal is.
bot_walk:
    ld a, (bot_dx + 1)
    rlca
    ld a, 1 << BTN_RIGHT
    jr nc, _right
    ld a, 1 << BTN_LEFT
_right:
    jp bot_press

; Aim at the goal.  bot_miss = distance in pixels by which a straight line would miss it, 255 if
; it is far away.
bot_aim:
    call aim_vector
    push de
    ld a, d
    ld de, (bot_dy)
    call multiply
    pop de
    push hl
    ld a, e
    ld de, (bot_dx)
    call multiply
    ex de, hl
    pop hl
    or a
    sbc hl, de                      ; 64 * distance from the line
    ld a, (ix + W_LEFT)
    or a
    call nz, negate
    ld c, 1 << BTN_DOWN
    bit 7, h
    jr z, _down
    ld c, 1 << BTN_UP
    call negate
_down:
    push hl
    add hl, hl
    add hl, hl
    ld a, h
    pop de
    bit 6, d
    jr z, _near
    ld a, 255
_near:
    ld (bot_miss), a
    ; Within half of a step?
    ld a, (bot_distance)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    or a
    sbc hl, de
    ret nc
    ld a, c
    jp bot_press

; Change the weapon if another one is better.  NZ while it does that.
bot_weapon:
    ld c, 0                         ; The gun
    ld a, (bot_distance)
    cp BOT_ROCKET_SPACE
    jr c, _wanted
    inc c                           ; The rocket
    ld hl, (bot_dy)
    bit 7, h
    jr nz, _wanted
    ld a, l
    cp BOT_ROCKET_SPACE
    jr c, _wanted
    inc c                           ; The bomb, if the other one is below.
_wanted:
    ; Another one if that is empty.
    ld b, WEAPONS
_ammo:
    ld a, W_AMMO
    add a, c
    call ix_plus_a
    ld a, (hl)
    or a
    jr nz, _found
    dec c
    jp p, _next
    ld c, WEAPONS - 1
_next:
    djnz _ammo
_found:
    ld a, (ix + W_WEAPON)
    cp c
    ret z
    ; Press Start, and release it in the next frame.
    ld a, (bot_held)
    and 1 << BTN_START
    ld a, 1 << BTN_START
    call z, bot_press
    or 1
    ret

; --- Finding the way ---
;
; A search through the cells of 8 x 8 pixels, from the goal to the worm.  A part of it runs in
; every frame, and when it is done, the next one starts.  BOT_MAP has one byte for every cell that
; was found: the direction to the goal + 1.  BOT_QUEUE is a ring of 2-byte entries: the address
; in BOT_MAP, with the time until the cell is reached in bits 5 to 7 of the high byte.
;
; Straight up it only goes where the cells are free.  Through dirt it goes up diagonally, where a
; worm can walk.

SEARCH_TIME:        equ 90          ; Per frame: an entry that has to wait takes 1,
SEARCH_CELL:        equ 9           ; and one that is reached takes this.
PATH_LENGTH:        equ 24          ; Cells
PATH_END:           equ 5           ; Copies of the last cell.
DIR_UP:             equ 0
DIR_DOWN:           equ 1
DIR_LEFT:           equ 2
DIR_RIGHT:          equ 3
DIR_UP_LEFT:        equ 4
DIR_UP_RIGHT:       equ 5
path_steps:
    dw -32, 32, -1, 1, -33, -31

; HL = address in BOT_MAP of the cell at row B, column C.
map_address:
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call cell_address
    res 2, h                        ; CELLS is 1K after BOT_MAP.
    ret

bot_search:
    ld a, (search_state)
    cp 4
    jr z, _search
    ; The first 4 frames clear the map.
    ld l, 0
    ld e, 1
    add a, BOT_MAP / 256
    ld h, a
    ld d, a
    ld (hl), l
    ld bc, 255
    ldir
    ld hl, search_state
    inc (hl)
    ld a, (hl)
    cp 4
    ret nz
    ; Begin at the goal.
    ld hl, BOT_QUEUE
    ld (queue_head), hl
    ld (queue_tail), hl
    ld bc, (bot_target)
    call map_address
    ld (search_start), hl
    ld (hl), DIR_UP + 1             ; Any value
    ld a, h
    and 3
    ld d, a
    ld e, l
    jp queue_add
_search:
    ld b, (ix + W_Y + 1)
    ld c, (ix + W_X + 1)
    call map_address
    ld (search_end), hl
    ld a, SEARCH_TIME
    ld (search_time), a
_step:
    call search_step
    ret c
    ld hl, search_time
    ld a, (hl)
    sub b
    ld (hl), a
    jr nc, _step
    ret

; Add DE to the queue.  Changes AF and HL.
queue_add:
    ld hl, (queue_tail)
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld a, h
    and 3
    or BOT_QUEUE / 256
    ld h, a
    ld (queue_tail), hl
    ret

; Handle one entry.  Carry if the search is over, otherwise B = time that it took.
search_step:
    ld hl, (queue_head)
    ld de, (queue_tail)
    or a
    sbc hl, de
    jr z, _over                     ; There is no way.
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld a, h
    and 3
    or BOT_QUEUE / 256
    ld h, a
    ld (queue_head), hl
    ld a, d
    and $E0
    jr z, _reached
    ld a, d
    sub $20
    ld d, a
    call queue_add
    ld b, 1
    or a
    ret
_over:
    xor a
    ld (search_state), a
    scf
    ret
_reached:
    ld a, d
    and 3
    or BOT_MAP / 256
    ld h, a
    ld l, e
    ld de, (search_end)
    sbc hl, de
    add hl, de
    jr z, _found
    ; All neighbours, from which the way leads here.
    push hl
    ld de, 32
    add hl, de
    bit 2, h                        ; Beyond the last row.
    jr nz, _last_row
    ld c, DIR_UP
    push hl
    call search_cell
    pop hl
    ; Diagonally, if there is no rock on either side.
    call is_rock
    jr z, _last_row
    ld a, l
    and 31
    jr z, _first_column
    push hl
    dec hl
    ld c, DIR_UP_RIGHT
    call search_diagonal
    pop hl
_first_column:
    inc hl
    ld a, l
    and 31
    ld c, DIR_UP_LEFT
    call nz, search_diagonal
_last_row:
    pop hl
    push hl
    ld de, -32
    add hl, de
    ld c, DIR_DOWN
    ld a, h
    cp BOT_MAP / 256
    jr nz, _no_border
    ld a, l
    cp 32
_no_border:
    call nc, search_cell
    pop hl
    push hl
    inc hl
    ld c, DIR_LEFT
    ld a, l
    and 31
    call nz, search_cell
    pop hl
    ld a, l
    and 31
    jr z, _done
    dec hl
    ld c, DIR_RIGHT
    call search_cell
_done:
    ld b, SEARCH_CELL
    or a
    ret
_found:
    ; Write down the way from here.
    ld de, bot_path
    ld b, PATH_LENGTH + PATH_END
_cell:
    ld a, l
    and 31
    add a, a
    add a, a
    add a, a
    add a, 4
    ld (de), a                      ; Column and row of its centre.
    inc de
    push hl
    ld a, h
    and 3
    rrca
    rrca
    ld c, a
    ld a, l
    and $E0
    rrca
    rrca
    or c
    add a, 4
    ld (de), a
    inc de
    push de
    ld de, (search_start)
    or a
    sbc hl, de
    pop de
    pop hl
    jr z, _next                     ; The goal: repeat it.
    ld a, (hl)
    or a
    jr z, _next                     ; Only if the queue was too short.
    push de
    dec a
    add a, a
    push hl
    ld hl, path_steps
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    pop hl
    add hl, de
    pop de
_next:
    dec b
    jp nz, _cell
    ld hl, bot_path
    ld (bot_way), hl
    ld a, PATH_LENGTH
    ld (bot_path_left), a
    jp _over

; Z if the cell at HL in BOT_MAP is a rock.
is_rock:
    set 2, h
    ld a, (hl)
    res 2, h
    cp KIND_ROCK
    ret

; Z if the cell at HL in BOT_MAP is free, that is, two rows in the middle.  Keeps BC and HL.
is_free:
    ld a, h
    and 3
    add a, a
    add a, a
    add a, a
    ld d, a
    ld a, l
    rlca
    rlca
    rlca
    and 7
    or d
    or GROUND / 256
    ld d, a
    ld a, l
    and $1F
    or 3 * 32
    ld e, a
    ld a, (de)
    or a
    ret nz
    ld a, e
    xor 7 * 32                      ; Row 4
    ld e, a
    ld a, (de)
    or a
    ret

; As search_cell, if the cell above is not a rock.
search_diagonal:
    push hl
    ld de, -32
    add hl, de
    call is_rock
    pop hl
    ret z

; Add the cell at HL in BOT_MAP to the queue, if it is new and not a rock.  C = direction from
; there.
search_cell:
    ld a, (hl)
    or a
    ret nz
    call is_rock
    ret z
    call is_free
    jr z, _free
    ; Dirt
    ld a, c
    or a
    ret z
    ld b, BOT_DIG_COST * 32
    cp DIR_UP_LEFT
    jr c, _add
    ld b, BOT_DIG_UP_COST * 32
    jr _add
_free:
    ; It takes longer if there is nothing to stand on.  A worm can jump 3 cells high.
    push hl
    ld de, 32
    add hl, de
    call is_free
    jr nz, _floor
    ld de, 32
    add hl, de
    call is_free
    pop hl
    ld b, BOT_JUMP_COST * 32
    jr nz, _add
    ld b, BOT_FALL_COST * 32
    bit 1, c                        ; Left and right
    jr nz, _add
    ld b, BOT_AIR_COST * 32
    jr _add
_floor:
    pop hl
    ld b, 0
_add:
    inc c
    ld (hl), c
    ld a, h
    and 3
    or b
    ld d, a
    ld e, l
    jp queue_add

; Go to the goal.
bot_travel:
    ld a, (bot_path_left)
    or a
    jr z, _direct
    ; Go on if one of the next cells is near.
    ld hl, (bot_way)
    ld b, BOT_AHEAD
_cell:
    push bc
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    call bot_measure
    pop hl
    pop bc
    ld a, (bot_distance)
    cp BOT_NEAR
    jr nc, _not_there
    ld (bot_way), hl
    ld hl, bot_path_left
    dec (hl)
    jr _next
_not_there:
    djnz _cell
_next:
    ; Walk to a cell further on, but not past the corner of a rock.
    ld hl, bot_careful
    ld a, (hl)
    or a
    ld de, 2 * BOT_AHEAD - 2
    jr z, _ahead
    dec (hl)
    ld e, d
_ahead:
    ld hl, (bot_way)
    push hl
    add hl, de
    ld c, (hl)
    inc hl
    ld b, (hl)
    pop hl
    ld de, 2 * BOT_AHEAD - 1
    add hl, de
    ld a, (hl)
    ld (bot_ahead), a
    ; Straight up?
    dec hl
    ld a, (hl)
    sub (ix + W_X + 1)
    add a, 9
    cp 19
    sbc a, a
    ld (bot_steep), a
    jr _way
_direct:
    ld bc, (bot_target)
    ld a, b
    ld (bot_ahead), a
    ld a, 255
    ld (bot_steep), a
_way:
    call bot_measure
    ; Walk
    xor a
    ld (bot_blocked), a
    ld hl, (bot_dx)
    call absolute_word
    ld a, l
    cp 3
    jr c, _turned
    call bot_walk
    ld a, (bot_dx + 1)
    add a, a                        ; -1 or 1
    inc a
    add a, (ix + W_X + 1)
    ld c, a
    ld b, (ix + W_Y + 1)
    call body_fits
    jr z, _turned
    ld b, (ix + W_Y + 1)
    dec b
    dec b
    dec b
    call body_fits
    jr z, _turned
    ld a, 1
    ld (bot_blocked), a
_turned:
    ; Above
    ld a, (bot_dy)
    add a, 4
    jp p, _not_above
    ld b, (ix + W_Y + 1)
    dec b
    ld c, (ix + W_X + 1)
    call body_fits
    jr z, _not_above
    ld a, 1
    ld (bot_blocked), a
_not_above:
    ; Dirt can be left where it does not aim.  If it does not get on, sweep up and down.
    ld hl, bot_stuck
    ld a, (bot_blocked)
    or a
    jr nz, _blocked
    ld (hl), a
_blocked:
    ld a, (hl)
    cp BOT_SWEEP
    jr z, _sweep
    inc (hl)
    ld a, 7 * 4
    call aim_point
    call solid
    push af
    jr z, _nothing
    ; A rock?
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call cell_address
    ld a, (hl)
    cp KIND_ROCK
    jr nz, _aim
    ld a, 40
    ld (bot_careful), a
    jr _aim
_nothing:
    ; Something is in the way, but not there: look ahead.
    ld a, (bot_blocked)
    or a
    jr z, _aim
    ld a, (bot_dy)
    add a, 4
    jp m, _aim
    ld hl, 0
    ld (bot_dy), hl
_aim:
    call bot_aim
    pop af
    ld a, (bot_blocked)
    jr z, _not_solid
    or a
    jr nz, _dig
    ld a, (bot_miss)
    cp 10
    ret nc
    jr _dig
_not_solid:
    or a
    jr z, _free
    ld a, (bot_miss)
    cp 10
    ret nc
_dig:
    ld a, BUTTONS_DIG
    jp bot_press
_sweep:
    ld a, 40
    ld (bot_careful), a
    ld a, (bot_time)
    and 32
    ld a, BUTTONS_DIG + (1 << BTN_UP)
    jp z, bot_press
    ld a, BUTTONS_DIG + (1 << BTN_DOWN)
    jp bot_press
_free:
    ld a, (bot_wait)
    or a
    jr z, _ready
    ld a, (bot_steep)               ; Let go earlier if it stands and does not go straight up.
    or a
    ret nz
    ld a, (ix + W_GROUNDED)
    or a
    ret z
_ready:
    ld a, (ix + W_Y + 1)
    ld c, a
    ld a, (bot_ahead)
    sub c
    jr nc, _level                   ; B = pixels that it has to go up.
    neg
    jr _up
_level:
    xor a
_up:
    ld b, a
    ld a, (ix + W_ROPE)
    or a
    jr z, _no_rope
    dec a
    ret z                           ; Still flies.
    ld a, 12
    ld (bot_wait), a
    ld a, 1 << BTN_B                ; Let go.
    jp bot_press
_no_rope:
    ld a, b
    cp 6
    ret c
    cp 20
    jr c, _jump
    ld a, (bot_steep)
    or a
    jr z, _jump
    ld a, (bot_miss)
    cp 10
    ret nc
    ; The rope does not pull close to the ground at its end: that has to be far enough away.
    ld a, 12 * 4
_near:
    push af
    call aim_point
    call solid
    pop bc
    jr nz, _jump
    ld a, b
    add a, 6 * 4
    cp 40 * 4
    jr c, _near
    ld a, BOT_ROPE_TIME
    ld (bot_wait), a
    ld a, BUTTONS_ROPE
    jp bot_press
_jump:
    ld a, (ix + W_GROUNDED)
    or a
    ret z
    ld a, 1 << BTN_B
    jp bot_press
