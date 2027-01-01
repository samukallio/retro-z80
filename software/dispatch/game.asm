; --- Levels ------------------------------------------------------------------

; Entries, chance of switches, platforms (from, to), switches (from, to), platforms that every
; entry reaches, useless switches, trains, frames between them, chance of two at a time (of 256),
; speed, frames between two trains that need a switch in different positions, kinds of trains.
level_table:
    db 1, 200, 3, 3, 2, 3, 3, 0,     8, 190, 0, 3, 90, 0
    db 1, 200, 4, 4, 3, 4, 4, 0,    10, 165, 0, 3, 80, 0
    db 2, 200, 4, 5, 4, 7, 3, 1,    12, 160, 60, 3, 75, 0
    db 2, 255, 5, 6, 5, 8, 3, 1,    14, 145, 70, 3, 70, 1
    db 2, 255, 5, 6, 5, 8, 3, 1,    16, 135, 80, 4, 60, 2
    db 3, 200, 5, 6, 6, 9, 2, 2,    18, 120, 90, 4, 55, 2
    db 3, 255, 6, 7, 6, 11, 3, 2,   20, 110, 100, 5, 50, 2
    db 3, 255, 6, 7, 6, 11, 3, 2,   22, 100, 110, 5, 45, 2
    db 4, 255, 6, 8, 7, 12, 2, 3,   24, 92, 120, 6, 40, 2
LEVELS:             equ 9
; Later ones are like the last one, but the time between two trains becomes shorter, and every
; other level the trains become faster, up to LAST_SPEED.
LEVEL_STEP:         equ 6
LEVEL_SHORTEST:     equ 40
LAST_SPEED:         equ 10

; In a duel, each half has its own railway with 4 lanes.
duel_maps:
    db 1, 200, 3, 4, 2, 4, 3, 1
    db 2, 255, 4, 4, 3, 6, 2, 2

WARNING:            equ 130         ; Frames from the announcement of a train until it comes.

; Speed, and time for one stage: 4 * 24 * 128 / speed
speeds:
    dw 40, 307
    dw 44, 279
    dw 48, 256
    dw 54, 228
    dw 60, 205
    dw 66, 186
    dw 72, 171
    dw 80, 154
    dw 88, 140
    dw 98, 125
    dw 108, 114
    dw 119, 103
    dw 130, 95
    dw 142, 87

; For every kind of train: cars, and difference to the speed of the level.
kinds:
    db 2, 0
    db 4, 256 - 2
    db 3, 3

; Start level A.
start_map:
    ld (level), a
    ld b, a
    ld a, LEVEL_SHORTEST            ; C = frames between trains, for the later levels.
    ld c, a
    ld a, b
    sub LEVELS
    jr c, _in_table
    ld b, a
    ld a, 92
    jr z, _steps_done
_step:
    cp LEVEL_SHORTEST + LEVEL_STEP
    jr c, _steps_done
    sub LEVEL_STEP
    djnz _step
_steps_done:
    ld c, a
    ld a, LEVELS
    jr _copy
_in_table:
    ld c, 0
    ld a, b
_copy:
    push bc
    ld hl, level_table - G_SIZE
    ld de, G_SIZE
_find:
    add hl, de
    dec a
    jr nz, _find
    ld de, parameters
    ld bc, G_SIZE
    ldir
    pop bc
    ld hl, parameters + G_INTERVAL
    ld a, c
    or a
    jr z, _interval
    ld (hl), a
    ld a, (level)
    sub LEVELS
    srl a
    ld hl, parameters + G_SPEED
    add a, (hl)
    cp LAST_SPEED
    jr c, _speed
    ld a, LAST_SPEED
_speed:
    ld (hl), a
    ld hl, parameters + G_INTERVAL
_interval:
    ld a, (player_count)
    dec a
    jr z, _single
    ; Two players get more trains.
    ld a, (hl)
    srl a
    srl a
    ld b, a
    ld a, (hl)
    sub b
    ld (hl), a
_single:
    ld hl, trains
    ld de, trains + 1
    ld bc, TRAIN_COUNT * T_SIZE - 1
    ld (hl), 0
    ldir
    call clear_screen
    call make_railway
    ld hl, LIT
    ld b, NODES
_dark:
    ld (hl), 0
    inc l
    djnz _dark
    call draw_map
    ; List the entries, and draw their signs.
    ld hl, EDGES
    ld de, entries
    ld c, 0
_lane:
    ld a, (hl)
    or a
    jr z, _no_entry
    ld a, l
    ld (de), a
    inc de
    push bc
    push de
    push hl
    ld c, 0
    call draw_sign
    pop hl
    pop de
    pop bc
    inc c
_no_entry:
    inc l
    ld a, l
    cp LANES
    jr nz, _lane
    ld a, c
    ld (entry_count), a
    ld hl, 0
    ld (signs), hl
    ld (signs + 2), hl
    ld (clock), hl
    ld (crash_place), hl
    ld hl, bar_shown
    ld b, 32
_bar:
    ld (hl), 0
    inc hl
    djnz _bar
    xor a
    ld (freeze), a
    ld (mistakes), a
    ld (paused), a
    ld (auto_timer), a
    dec a
    ld (flash_lane), a
    ld (auto_node), a
    ld a, 20
    ld (spawn_timer), a
    ld a, (parameters + G_TRAINS)
    ld (spawn_count), a
    ld (trains_left), a
    jp place_cursors

; Make the railway for the mode.
make_railway:
    ld a, LANES - 1
    ld (lane_last), a
    ld a, (mode)
    cp MODE_DUEL
    jp nz, make_map
    ld a, 3
    ld (lane_last), a
    ld a, (level)
    cp 4
    ld hl, duel_maps
    jr c, _first
    ld hl, duel_maps + 8
_first:
    ld de, parameters
    ld bc, 8
    ldir
    call make_map
    ; The lower half is the same.
    ld h, EDGES / 256
    call _copy_half
    ld h, DIRS / 256
    call _copy_half
    ld h, REACH / 256
    call _copy_half
    ld h, WORK / 256
    call _copy_half
    jp number_platforms
_copy_half:
    ld l, NODES - 1
    ld d, h
    ld b, NODES - 5
_node:
    ld a, l
    sub 5
    ld e, a
    and 15
    cp 4
    jr nc, _not_copied
    ld a, (de)
    ld (hl), a
_not_copied:
    dec l
    djnz _node
    ret

; --- Traffic -----------------------------------------------------------------

; Announce a new train when it is time for it.  It only comes if there is a way to get it to its
; platform together with all of the others.  If not, the next frame tries something else.
spawn_trains:
    ld a, (spawn_count)
    or a
    ret z
    ld hl, spawn_timer
    ld a, (hl)
    or a
    jr z, _now
    dec (hl)
    ret
_now:
    ld ix, trains
    ld de, T_SIZE
    ld b, TRAIN_COUNT
_slot:
    ld a, (ix + T_STATE)
    or a
    jr z, _free
    add ix, de
    djnz _slot
    ret
_free:
    ; Choose an entry where nothing is waiting.
    ld a, (entry_count)
    call random_below
    ld c, a
    ld hl, signs
    call add_hl_a
    ld a, (hl)
    or a
    ret nz
    ld a, c
    ld hl, entries
    call add_hl_a
    ld c, (hl)
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _lane_done
    ; In a duel, the halves take turns.
    ld a, c
    cp 4
    sbc a, a
    ld hl, spawn_side
    cp (hl)
    ret nz
_lane_done:
    ld (ix + T_ROUTE), c
    ld (ix + T_COLUMN), 0
    ; Choose a platform.
    ld b, 0
    ld hl, REACH
    add hl, bc
    ld c, (hl)
    call random
    and 7
    ld b, a
_platform:
    inc b
    ld a, b
    and 7
    ld b, a
    push bc
    inc b
    ld a, c
_shift:
    rrca
    djnz _shift
    pop bc
    jr nc, _platform
    ; The bits are for all platforms of the map, and in a duel the numbers start again below.
    ld hl, platforms
_find_platform:
    ld a, (hl)
    inc hl
    inc a
    jr z, _find_platform
    dec b
    jp p, _find_platform
    dec a
    ld (ix + T_DEST), a
    ; Choose the kind.
    call random
    and 3
    jr z, _kind
    dec a
    ld hl, parameters + G_KINDS
    cp (hl)
    jr z, _kind
    jr c, _kind
    xor a
_kind:
    ld (ix + T_KIND), a
    ld hl, kinds
    add a, a
    call add_hl_a
    ld a, (hl)
    ld (ix + T_CARS), a
    inc hl
    ld a, (parameters + G_SPEED)
    add a, (hl)
    add a, a
    add a, a
    ld hl, speeds
    call add_hl_a
    ld a, (hl)
    ld (ix + T_SPEED), a
    inc hl
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld (ix + T_STAGE), e
    ld (ix + T_STAGE + 1), d
    ; Length: half a stage for every car, and another one.
    ld b, (ix + T_CARS)
    ld h, d
    ld l, e
_car:
    add hl, de
    djnz _car
    srl h
    rr l
    ld (ix + T_LENGTH), l
    ld (ix + T_LENGTH + 1), h
    ; It starts 24 pixels in front of column 0.
    ld hl, WARNING * 4
    add hl, de
    ld de, (clock)
    add hl, de
    ld (ix + T_TIME), l
    ld (ix + T_TIME + 1), h
    ld (ix + T_TIMER), WARNING
    ld (ix + T_X), 0
    ld (ix + T_X + 1), 4            ; Pixel 8
    call plan_train
    ld a, 4                         ; This takes some time, so try again a bit later.
    ld (spawn_timer), a
    ret c
    ld (ix + T_STATE), TRAIN_WAITS
    call make_image
    ld hl, spawn_count
    dec (hl)
    ld hl, spawn_side
    ld a, (hl)
    cpl
    ld (hl), a
    ld a, SFX_BELL
    call play_sfx
    ; Time until the next one.
    call random
    ld hl, parameters + G_PAIRS
    cp (hl)
    jr nc, _normal
    call random
    and 31
    jr _set_timer
_normal:
    call random
    and 31
    ld hl, parameters + G_INTERVAL
    add a, (hl)
    sub 16
_set_timer:
    ld (spawn_timer), a
    ret

; Find a route for the new train IX that gets along with the plans of all other trains, and choose
; one at random.  Carry is set if there is none.
;
; Two trains must not be at the same node within the time that the first one needs to get out of
; the way.  Also, the player needs some time to change a switch between them, and no train can
; overtake another one on the same track.
plan_train:
    call copy_edges
    ld iy, trains
    ld b, TRAIN_COUNT
_train:
    push bc
    ld a, (iy + T_STATE)
    dec a
    cp TRAIN_ARRIVED
    call c, _avoid
    ld de, T_SIZE
    add iy, de
    pop bc
    djnz _train
    call find_plan
    ld a, 1
    jp follow_plan

_avoid:
    push iy
    ld e, (iy + T_LENGTH)
    ld d, (iy + T_LENGTH + 1)
    push de
    ; DE = by how much the new train gets behind in every stage, HL = how much later it is.
    ld l, (ix + T_STAGE)
    ld h, (ix + T_STAGE + 1)
    ld c, (iy + T_STAGE)
    ld b, (iy + T_STAGE + 1)
    or a
    sbc hl, bc
    ex de, hl
    ld l, (ix + T_TIME)
    ld h, (ix + T_TIME + 1)
    ld c, (iy + T_TIME)
    ld b, (iy + T_TIME + 1)
    or a
    sbc hl, bc
    pop bc                          ; BC = length of the other one.
    xor a                           ; First node of the column.
_column:
    push af
    push bc
    push de
    push hl
    or (iy + T_PLAN)
    ld e, a
    ld d, WORK / 256                ; DE = node of the other train.
    ; HL = time between them, BC = time that the first one needs.
    bit 7, h
    jr z, _later
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ld c, (ix + T_LENGTH)
    ld b, (ix + T_LENGTH + 1)
_later:
    push hl
    or a
    sbc hl, bc
    pop hl
    jr nc, _not_blocked
    xor a
    ld (de), a
_not_blocked:
    ld a, e
    cp STAGES * 16
    jr nc, _last
    ; C = direction of the other train.
    ld a, (iy + T_PLAN + 1)
    sub (iy + T_PLAN)
    call direction
    ld c, a
    ; Is the time long enough to change the switch?
    srl h
    rr l
    srl h
    rr l                            ; Frames
    ld a, h
    or a
    jr nz, _enough_time
    ld a, (parameters + G_MARGIN)
    cp l
    jr c, _enough_time
    ld a, (de)
    and c
    ld (de), a
_enough_time:
    ; Does one of them overtake the other in this stage?
    ld b, e
    pop hl
    pop de
    push de
    push hl
    ld a, h
    add hl, de
    xor h
    jp p, _last
    ld h, WORK / 256
    ld l, b
    ld a, c
    cpl
    and (hl)
    ld (hl), a
_last:
    pop hl
    pop de
    pop bc
    add hl, de
    inc iy
    pop af
    add a, 16
    cp NODES
    jr nz, _column
    pop iy
    ret

; A = GO_UP, GO_STRAIGHT or GO_DOWN for the difference A between two lanes, -1, 0 or 1.
direction:
    inc a
    add a, a
    ret nz
    inc a
    ret

; Go from node L in direction A.
go:
    srl a
    add a, 15
    add a, l
    ld l, a
    ret

; WORK = EDGES
copy_edges:
    ld hl, EDGES
copy_nodes:
    ld de, WORK
    ld bc, NODES
    ldir
    ret

; Remove all tracks from WORK that do not lead to the platform of train IX.
find_plan:
    ld hl, platforms
    ld de, WORK + STAGES * 16
    ld b, LANES
_platform:
    ld a, (hl)
    cp (ix + T_DEST)
    jr z, _right_one
    xor a
    ld (de), a
_right_one:
    inc hl
    inc e
    djnz _platform
    ld hl, WORK + STAGES * 16
_node:
    dec l
    ld a, (hl)
    or a
    jr z, _next
    ld c, a
    ld b, l                         ; Keep the node.
    ld a, l
    add a, 15
    ld l, a
    xor a
    srl c
    jr nc, _not_up
    or (hl)
    jr z, _not_up
    ld a, GO_UP
_not_up:
    ld d, a
    inc l
    srl c
    jr nc, _not_straight
    ld a, (hl)
    or a
    jr z, _not_straight
    set 1, d
_not_straight:
    inc l
    srl c
    jr nc, _not_down
    ld a, (hl)
    or a
    jr z, _not_down
    set 2, d
_not_down:
    ld l, b
    ld (hl), d
_next:
    ld a, l
    or a
    jr nz, _node
    ret

; Set the plan of train IX from T_COLUMN on, with the tracks in WORK.  At a switch, A = 1 chooses
; a side at random, and A = 0 the one that is set.  Carry is set if there is no way.
follow_plan:
    ld e, a
    push ix
    call next_node
    ld h, WORK / 256
_column:
    ld a, l
    and 15
    ld (ix + T_PLAN), a
    ld a, (hl)
    or a
    scf
    jr z, _done
    ld c, a
    ld a, l
    cp STAGES * 16
    jr nc, _done
    ld a, c
    call is_switch
    jr z, _chosen
    bit 0, e
    jr z, _as_set
    ld a, c
    neg
    and c                           ; The lowest bit
    ld b, a
    call random
    rra
    ld a, b
    jr c, _take
    xor c
_take:
    ld c, a
    jr _chosen
_as_set:
    ld h, DIRS / 256
    ld a, (hl)
    ld h, WORK / 256
    and c
    ld c, a
_chosen:
    ld a, c
    call go
    inc ix
    jr _column
_done:
    pop ix
    ret

; L = node that train IX reaches next.  Also adds T_COLUMN to IX.
next_node:
    ld b, 0
    ld c, (ix + T_COLUMN)
    add ix, bc
    ld a, c
    rlca
    rlca
    rlca
    rlca
    or (ix + T_ROUTE)
    ld l, a
    ret

; Plan again, because train IX went another way.  If it cannot reach its platform any more, the
; plan is where the switches lead.
plan_again:
    call copy_edges
    call find_plan
    xor a
    call follow_plan
    ret nc
    ld hl, DIRS
    call copy_nodes
    xor a
    jr follow_plan

; --- Trains ------------------------------------------------------------------

; Call the routine at HL for all trains IX in state C or later.  It may change everything else.
for_trains:
    ld ix, trains
    ld b, TRAIN_COUNT
_train:
    ld a, (ix + T_STATE)
    cp c
    jr c, _next
    push bc
    push hl
    call _jump
    pop hl
    pop bc
_next:
    ld de, T_SIZE
    add ix, de
    djnz _train
    ret
_jump:
    jp (hl)

; Move train IX.
move_train:
    ld a, (ix + T_STATE)
    dec a
    jr nz, _moves
    dec (ix + T_TIMER)
    ret nz
    ld (ix + T_STATE), TRAIN_RUNS
    ld (ix + T_MOVED), 1
    jp place_cars
_moves:
    ld l, (ix + T_X)
    ld h, (ix + T_X + 1)
    ld e, (ix + T_SPEED)
    ld d, 0
    ld b, h
    ld a, l
    add hl, de
    ld (ix + T_X), l
    ld (ix + T_X + 1), h
    xor l
    and $80
    ld c, a
    ld a, b
    xor h
    or c
    ret z                           ; Still at the same pixel.
    ld (ix + T_MOVED), 1
    add hl, hl                      ; H = pixel, and bit 8 in carry.
    jr c, _behind
    ld a, (ix + T_STATE)
    cp TRAIN_ARRIVED
    jr z, _behind
    ; At the next node?
    ld a, (ix + T_COLUMN)
    cp STAGES
    jr z, _last_stage
    ld c, a
    add a, a
    add a, c
    add a, a
    add a, a
    add a, a
    add a, NODE_X
    ld c, a
    ld a, h
    cp c
    jp c, place_cars
    push ix
    call next_node
    ld h, DIRS / 256
    ld a, (hl)
    call go
    ld a, l
    and 15
    ld (ix + T_ROUTE + 1), a
    sub (ix + T_PLAN + 1)
    pop ix
    inc (ix + T_COLUMN)
    or a
    call nz, plan_again
    jp place_cars
_last_stage:
    ld a, h
    cp PLATFORM_X
    call nc, arrive
    jp place_cars
_behind:
    ; Gone when the last car is hidden.
    call place_cars
    push ix
    pop hl
    ld de, T_PLACES
    add hl, de
    ld b, MAX_CARS
    xor a
_hidden:
    or (hl)
    inc hl
    inc hl
    djnz _hidden
    ret nz
    ld (ix + T_STATE), TRAIN_FREE
    ret

; Find out where the cars of train IX are.
place_cars:
    ld l, (ix + T_X)
    ld h, (ix + T_X + 1)
    add hl, hl
    ld e, h
    ld a, 0
    adc a, a
    ld d, a                         ; DE = column of the first car
    push ix
    pop hl
    ld bc, T_PLACES
    add hl, bc
    ld b, (ix + T_CARS)
_car:
    ld (hl), 0
    ld a, d
    or a
    jr nz, _hidden
    ld a, e
    cp 241
    jr nc, _hidden
    cp 8
    jr c, _hidden
    ld (hl), a
    inc hl
    push bc
    call track_row
    pop bc
    ld (hl), a
    dec hl
_hidden:
    inc hl
    inc hl
    ld a, e
    sub CAR_PITCH
    ld e, a
    jr nc, _next
    dec d
_next:
    djnz _car
    ret

; A = row of the track of train IX at pixel column A.  Changes BC.
track_row:
    push ix
    push hl
    ld bc, 0
    sub NODE_X
    jr c, _found                    ; In front of column 0.
_stage:
    sub LANE_SIZE
    jr c, _in_stage
    inc ix
    inc b
    jr _stage
_in_stage:
    add a, LANE_SIZE
    ld c, a                         ; Pixels from the last node.
    ld a, b
    cp STAGES
    jr c, _found
    ld c, 0
_found:
    ld a, (ix + T_ROUTE)
    ld b, a
    add a, lane_rows
    ld l, a
    ld h, 0
    ld l, (hl)
    ld a, c
    or a
    jr z, _row
    ld a, (ix + T_ROUTE + 1)
    sub b
    jr z, _row
    dec a
    ld a, c
    jr z, _row
    neg
_row:
    add a, l
    pop hl
    pop ix
    ret

; Train IX is at a platform.
arrive:
    ld (ix + T_STATE), TRAIN_ARRIVED
    ld hl, trains_left
    dec (hl)
    ld a, (ix + T_ROUTE + STAGES)
    ld e, a
    ld d, 0
    ld hl, platforms
    add hl, de
    ld a, (hl)
    cp (ix + T_DEST)
    jr nz, _wrong
    ; 10, 20 or 30 points for every level.
    ld hl, count_arrived
    call count_decimal
    call owner
    inc hl
    ld a, (ix + T_KIND)
    inc a
    rlca
    rlca
    rlca
    rlca
    ld c, a
    ld a, (level)
    ld b, a
_points:
    push hl
    ld a, c
    call add_decimal
    pop hl
    djnz _points
    ld a, SFX_ARRIVE
    jp play_sfx
_wrong:
    push af
    ld a, e
    ld (flash_lane), a
    ld hl, count_wrong
    call count_decimal
    call owner
    ld de, text_wrong
    call start_message
    ld a, (ix + T_DEST)
    call message_number
    call copy_text
    pop af
    call message_number
    call show_message
    ld a, SFX_WRONG
    jr mistake

; Add 1 to the decimal word at HL.
count_decimal:
    ld a, 1
; Add A to the decimal number at HL, which has up to 3 bytes.
add_decimal:
    add a, (hl)
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret

; HL = lives of the player for train IX.  In a duel, each half belongs to one of them.
owner:
    ld hl, players + P_LIVES
    ld a, (mode)
    cp MODE_DUEL
    ret nz
    ld a, (ix + T_ROUTE)
    cp 4
    ret c
    ld hl, players + P_SIZE + P_LIVES
    ret

; Something went wrong with train IX.  A = sound effect.
mistake:
    push af
    call owner
    dec (hl)
    ld hl, mistakes
    inc (hl)
    ld a, 75
    ld (freeze), a
    pop af
    jp play_sfx

; Compare the first car of train IX with all cars of the others.
check_collisions:
    ld a, (ix + T_STATE)
    cp TRAIN_RUNS
    ret nz
    ld a, (ix + T_MOVED)
    or a
    ret z
    ld b, (ix + T_PLACES)
    ld c, (ix + T_PLACES + 1)
    ld a, b
    or a
    ret z
    ld iy, trains
    ld e, TRAIN_COUNT
_train:
    ld a, (iy + T_STATE)
    sub TRAIN_RUNS
    cp 2
    jr nc, _next                    ; Not there, or already crashed.
    ; Is it far away?  This is half of the distance between the first cars.
    ld a, (iy + T_X + 1)
    sub (ix + T_X + 1)
    add a, 7
    cp 7 + (MAX_CARS * CAR_PITCH) / 2 + 2
    jr nc, _next
    push iy
    pop hl
    push ix
    ex (sp), hl
    ld a, l
    pop hl
    cp l
    jr z, _next                     ; The same one.
    push de
    ld de, T_PLACES
    add hl, de
    ld d, (iy + T_CARS)
_car:
    ld a, (hl)
    inc hl
    or a
    jr z, _far
    sub b
    add a, 11
    cp 23
    jr nc, _far
    ld a, (hl)
    sub c
    add a, 9
    cp 19
    jr c, _crash
_far:
    inc hl
    dec d
    jr nz, _car
    pop de
_next:
    push de
    ld de, T_SIZE
    add iy, de
    pop de
    dec e
    jr nz, _train
    ret
_crash:
    pop de
    ld (crash_place), bc
    ld hl, trains_left
    dec (hl)
    ld a, (iy + T_STATE)
    cp TRAIN_RUNS
    jr nz, _not_left
    dec (hl)
_not_left:
    ld (ix + T_STATE), TRAIN_CRASHED
    ld (iy + T_STATE), TRAIN_CRASHED
    ld hl, count_crash
    call count_decimal
    ld de, text_crash
    call start_message
    ld a, (ix + T_DEST)
    call message_number
    call copy_text
    ld a, (iy + T_DEST)
    call message_number
    call copy_text
    call show_message
    ld a, 20
    ld (shake), a
    ld a, SFX_CRASH
    jp mistake

; Light the tracks that the trains will use, and find out which of them will be wrong.
trace_routes:
    ld hl, LIT
    ld de, LIT + 1
    ld bc, NODES - 1
    ld (hl), b
    ldir
    ld a, (flash_lane)
    cp $FF
    jr z, _no_flash
    add a, STAGES * 16
    ld l, a
    ld a, (freeze)
    and 8
    ld (hl), a
_no_flash:
    ld hl, _train
    ld c, TRAIN_WAITS
    jp for_trains
_train:
    ld a, (ix + T_STATE)
    cp TRAIN_ARRIVED
    ret nc
    push ix
    call next_node
    ; The track where it is now.
    ld a, (ix + T_ROUTE)
    ld e, l
    ld d, a
    ld a, c
    or a
    jr z, _first
    ld a, l
    and $F0
    sub 16
    or (ix + T_ROUTE - 1)
    ld l, a
    ld h, LIT / 256
    ld a, d
    sub (ix + T_ROUTE - 1)
    call direction
    or (hl)
    ld (hl), a
_first:
    pop ix
    ld l, e
_stage:
    ld a, l
    cp STAGES * 16
    jr nc, _end
    ld h, DIRS / 256
    ld a, (hl)
    ld b, a
    ld h, LIT / 256
    or (hl)
    ld (hl), a
    ld a, b
    call go
    jr _stage
_end:
    ld h, LIT / 256
    ld (hl), GO_STRAIGHT
    and 15
    ld e, a
    ld d, 0
    ld hl, platforms
    add hl, de
    ld a, (hl)
    sub (ix + T_DEST)
    jr z, _right
    ld a, 1
_right:
    ld (ix + T_WRONG), a
    cp (ix + T_IMAGE_WRONG)
    ret z

; Draw the first car of train IX with its number.
make_image:
    ld a, (ix + T_WRONG)
    ld (ix + T_IMAGE_WRONG), a
    ld b, a
    ld a, (ix + T_KIND)
    add a, a
    add a, b
    call car_data
    ld de, gfx_cars
    add hl, de
    push ix
    pop de
    ex de, hl
    ld bc, T_IMAGE
    add hl, bc
    ex de, hl
    push de
    ld bc, CAR_ROWS * 2
    ldir
    ld a, (ix + T_DEST)
    add a, '1' - 32
    add a, a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex de, hl
    pop hl
    ld bc, 6
    add hl, bc
    ld b, 7
_row:
    ld a, (de)
    inc de
    rlca
    rlca
    rlca
    rlca
    ld c, a
    and $F0
    xor (hl)
    ld (hl), a
    inc hl
    ld a, c
    and $0F
    xor (hl)
    ld (hl), a
    inc hl
    djnz _row
    ; The picture has to show it, even if the train does not move.
    ld c, (ix + T_OLD)
    ld b, (ix + T_OLD + 1)
    ld a, c
    or a
    ret z
    call car_area
    jp mark_area

; HL = A * size of a picture of a car.
car_data:
    ld hl, 0
    ld de, CAR_ROWS * 2
    or a
_add:
    ret z
    add hl, de
    dec a
    jr _add

; --- Drawing trains ----------------------------------------------------------

; Erase the cars of train IX that have moved.
erase_train:
    ld a, (crash_place)             ; Crashed trains blink.
    or (ix + T_MOVED)
    ret z
    push ix
    ld e, MAX_CARS
_car:
    push de
    ld c, (ix + T_OLD)
    ld b, (ix + T_OLD + 1)
    ld a, c
    or a
    jr z, _next
    ld a, (crash_place)
    or a
    jr nz, _erase
    ld a, (ix + T_PLACES + 1)
    cp b
    jr nz, _erase
    ld a, (ix + T_PLACES)
    sub c
    jr z, _next
    dec a
    jr nz, _erase
    ; One pixel further on a straight track: the car covers its old place, except for the first
    ; column.  Drawing the car will mark it.
    ld a, c
    sub 7
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld a, b
    sub CAR_UP
    ld b, a
    call shadow_address
    ld de, 32
    ld b, CAR_ROWS
_column:
    set 5, h
    ld a, (hl)
    res 5, h
    ld (hl), a
    add hl, de
    djnz _column
    jr _next
_erase:
    call car_area
    call restore_area
_next:
    pop de
    inc ix
    inc ix
    dec e
    jr nz, _car
    pop ix
    ret

; Area of a car with its centre at row B, column C, for restore_area.
car_area:
    ld a, b
    sub CAR_UP
    ld b, a
    ld a, c
    sub 8
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld de, CAR_ROWS * 256 + 3
    ret

; Draw train IX.
draw_train:
    ld a, (ix + T_STATE)
    cp TRAIN_CRASHED
    jr nz, _visible
    ld a, (freeze)
    and 4
    ret nz
_visible:
    xor a
    ld (car_drawn), a
    push ix
    pop hl
    ld de, T_IMAGE
    add hl, de
    ex de, hl                       ; Picture
    push ix
    pop hl
    ld bc, T_PLACES
    add hl, bc
    ld b, (ix + T_CARS)
_car:
    push bc
    ld c, (hl)
    inc hl
    ld b, (hl)
    push hl
    ld a, c
    or a
    jr z, _hidden
    push de
    push bc
    ld de, T_OLD - T_PLACES
    add hl, de
    ld a, (hl)
    cp b
    jr nz, _moved
    dec hl
    ld a, (hl)
    cp c
    jr nz, _moved
    ; It has not moved.  But something else may have erased it, or a part of it.  Nothing that
    ; gets erased is smaller than a car, so look at the marks of its first and last row.
    call car_area
    call group_mask
    ld e, a
    ld l, b
    ld h, DIRTY / 256
    ld a, (hl)
    ld bc, CAR_ROWS - 1
    add hl, bc
    or (hl)
    and e
    jr nz, _moved
    pop bc
    pop de
    jr _hidden
_moved:
    ; Also mark it if it was only erased, because it covers the edge of the car next to it.
    pop bc
    push bc
    call car_area
    call mark_area
    pop bc
    pop de
    ld a, b
    sub CAR_UP
    ld b, a
    ld a, c
    sub 8
    ld c, a
    push ix
    call draw_car
    pop ix
    ld a, 1
    ld (car_drawn), a
_hidden:
    ld a, (ix + T_KIND)
    call car_data
    ld de, gfx_wagons
    add hl, de
    ex de, hl
    pop hl
    inc hl
    pop bc
    djnz _car
    ; The signs and the platforms are in front of it.
    ld a, (car_drawn)
    or a
    ret z
    ld a, (ix + T_X + 1)
    cp 32
    ld a, (ix + T_ROUTE)
    ld c, 0
    call c, _box
    ld a, (ix + T_X + 1)
    cp 110
    ld a, (ix + T_ROUTE + STAGES)
    ld c, 29
    ret c
_box:
    add a, lane_rows
    ld l, a
    ld h, 0
    ld a, (hl)
    sub 8
    ld b, a
    ld de, 17 * 256 + 2
    jp restore_area

; Afterwards, remember what the picture shows.
remember_train:
    ld a, (ix + T_MOVED)
    or a
    ret z
    ld (ix + T_MOVED), 0
    push ix
    pop hl
    ld de, T_OLD
    add hl, de
    ex de, hl
    push ix
    pop hl
    ld bc, T_PLACES
    add hl, bc
    ld bc, MAX_CARS * 2
    ldir
    ret

; Remove trains that have crashed.
remove_crashed:
    ld a, (ix + T_STATE)
    cp TRAIN_CRASHED
    ret nz
    ld (ix + T_STATE), TRAIN_FREE
    ld (ix + T_MOVED), 1
    push ix
    pop hl
    ld de, T_PLACES
    add hl, de
    ld b, MAX_CARS * 2
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ret

; --- Signs at the entries ----------------------------------------------------

; Show which trains are about to come.
update_signs:
    ld a, (entry_count)
    ld b, a
    ld hl, entries
    ld de, signs
_entry:
    push bc
    push de
    push hl
    ld a, (hl)
    ld b, a
    ld c, 0
    push de
    call _find
    pop de
    ld a, (de)
    cp c
    jr z, _same
    ld a, c
    ld (de), a
    ld a, b
    call draw_sign
_same:
    pop hl
    pop de
    pop bc
    inc hl
    inc de
    djnz _entry
    ret
; C = what the sign of lane B shows, see draw_sign.
_find:
    ld ix, trains
    ld e, TRAIN_COUNT
_train:
    ld a, (ix + T_ROUTE)
    cp b
    jr nz, _next
    ld a, (ix + T_COLUMN)
    or a
    jr nz, _next
    ld a, (ix + T_STATE)
    cp TRAIN_RUNS
    jr z, _leaves
    dec a
    jr nz, _next
    ; It blinks, and faster in the end.
    ld a, (ix + T_TIMER)
    cp 50
    ld d, 16
    jr nc, _slow
    ld d, 4
_slow:
    and d
    jr z, _light
    ld a, $80
_light:
    or $41
    add a, (ix + T_DEST)
    ld c, a
    ret
_leaves:
    ld c, $40
_next:
    push de
    ld de, T_SIZE
    add ix, de
    pop de
    dec e
    jr nz, _train
    ret

; --- Messages and the status line --------------------------------------------

text_wrong:
    db "TRAIN ", 0, " WENT TO PLATFORM ", 0
text_crash:
    db "TRAINS ", 0, " AND ", 0, " COLLIDED", 0

; Start a message in text_buffer with the text DE.
start_message:
    ld hl, text_buffer
; Add the text DE at HL.
copy_text:
    ld a, (de)
    ld (hl), a
    inc de
    or a
    ret z
    inc hl
    jr copy_text

; Add the number of platform A.
message_number:
    add a, '1'
    ld (hl), a
    inc hl
    ld (hl), 0
    ret

show_message:
    ld de, text_buffer
; Show the text DE below the map.
message:
    push de
    ld b, MESSAGE_ROW
    call clear_line
    pop de
    ld b, MESSAGE_ROW
    jp print_centred

no_message:
    ld b, MESSAGE_ROW
    jp clear_line

text_level:
    db "LEVEL ", 0

; Update the status line: lives and score of every player, the level, and the trains that are
; still to come.
update_bar:
    ld hl, bar
    ld b, 32
_clear:
    ld (hl), ' '
    inc hl
    djnz _clear
    ld hl, bar
    ld ix, players
    call bar_lives
    inc hl
    call bar_score
    inc hl
    ld a, (mode)
    cp MODE_DUEL
    jr z, _duel
    inc hl
    inc hl
    call bar_level
    ld de, text_trains
    ld hl, bar + 23
    call copy_text
    ld a, (trains_left)
    call two_digits
    jr _print
_duel:
    call bar_level
    ld hl, bar + 21
    ld de, P_SIZE
    add ix, de
    call bar_score
    inc hl
    call bar_lives
_print:
    ld hl, bar
    ld de, bar_shown
    ld bc, 256 * 4
_character:
    ld a, (de)
    cp (hl)
    jr z, _same
    ld a, (hl)
    ld (de), a
    push bc
    call print_char
    pop bc
_same:
    inc hl
    inc de
    inc c
    ld a, c
    cp 32
    jr nz, _character
    ret
bar_level:
    ld de, text_level
    call copy_text
    ld a, (level)
; Add A with two digits at HL, or one if that is enough.
two_digits:
    ld b, '0' - 1
_ten:
    inc b
    sub 10
    jr nc, _ten
    add a, '0' + 10
    ld c, a
    ld a, b
    cp '0'
    jr z, _one
    ld (hl), a
    inc hl
_one:
    ld (hl), c
    inc hl
    ret
text_demo:
    db "DEMO", 0
bar_lives:
    ld de, text_demo
    ld a, (demo)
    or a
    jp nz, copy_text
    ld b, MAX_LIVES
    ld c, (ix + P_LIVES)
_life:
    ld a, c
    or a
    jr z, _none
    dec c
    ld (hl), '*'
_none:
    inc hl
    djnz _life
    ret
bar_score:
    push ix
    pop de
    inc de
    inc de
    inc de
    inc de
; Add the decimal number at DE, 3 bytes, to the text at HL.
six_digits:
    inc de
    inc de
    ld b, 3
_byte:
    ld a, (de)
    call decimal_byte
    dec de
    djnz _byte
    ret

; Add the decimal number A at HL.
decimal_byte:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and 15
    add a, '0'
    ld (hl), a
    inc hl
    ret

text_trains:
    db "TRAINS ", 0
