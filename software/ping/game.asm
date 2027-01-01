; --- One frame of the game ---------------------------------------------------

PING_RADIUS:        equ 112
PING_TIME:          equ 90          ; Frames until the next ping.
BUMP_RADIUS:        equ 20
BOOM_RADIUS:        equ 56
HUNTER_RADIUS:      equ 84
BUOY_RADIUS:        equ 72
HUNT_BUOY_RADIUS:   equ 120
HATCH_RADIUS:       equ 120
BUOY_TIME:          equ 220
HUNT_BUOY_SECONDS:  equ 12
HATCH_TIME:         equ 230
ECHO_TIME:          equ 160         ; Frames that an echo can be seen.
FIX_TIME:           equ 30
FIX_WAIT:           equ 75

END_DONE:           equ 1
END_HIT:            equ 2
END_AIR:            equ 3

game_frame:
    call draw_bar
    call rival
    call update_objects
    call update_torpedoes
    call update_bubbles
    call flood
    call hydrophone
    call show_objects
    call show_flashes
    call update_rings
    call touch_objects
    call light_hits
    call fade_cells
    jp present

; The address of object A, in IX or IY.  Changes DE and AF.
object_ix:
    call object_offset
    ld ix, objects
    add ix, de
    ret
object_iy:
    call object_offset
    ld iy, objects
    add iy, de
    ret
object_offset:
    push hl
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    add hl, hl
    add hl, de
    add hl, hl
    add hl, hl                      ; * O_SIZE
    ex de, hl
    pop hl
    ret

update_objects:
    ld ix, objects
    ld b, OBJECT_COUNT
_object:
    push bc
    ld a, (ix + O_TYPE)
    or a
    jr z, _next
    ld hl, _next
    push hl
    dec a
    jp z, update_sub
    dec a
    jp z, update_mine
    dec a
    jp z, update_drifter
    dec a
    jp z, update_crate
    dec a
    jp z, update_hatch
    dec a
    jp z, update_hunter
    dec a
    jp z, update_buoy
    dec a
    jp z, update_serpent
    jp update_body
_next:
    pop bc
    ld de, O_SIZE
    add ix, de
    djnz _object
    ret

; Everyone can see object IX, where it is now.
reveal:
    call position
    ld (ix + O_SX), c
    ld (ix + O_SY), b
    ld a, (ix + O_LEFT)
    ld (ix + O_SLEFT), a
    ld (ix + O_SEEN), ECHO_TIME
    ret

; The same as near, but only if object IY is a submarine.
near_sub:
    ld a, (iy + O_TYPE)
    dec a                           ; OBJ_SUB
    jr z, near
    or a
    ret

; Carry if object IY is less than E pixels to the side and D pixels above or below row B, column
; C.
near:
    ld a, (iy + O_X + 1)
    sub c
    jr nc, _right
    neg
_right:
    cp e
    ret nc
    ld a, (iy + O_Y + 1)
    sub b
    jr nc, _below
    neg
_below:
    cp d
    ret

; HL = IX + DE
ix_plus_de:
    push ix
    pop hl
    add hl, de
    ret

; B, C = row and column of object IX.
position:
    ld b, (ix + O_Y + 1)
    ld c, (ix + O_X + 1)
    ret

; A = distance between row B, column C and object IX, up to 255.  The error is at most 3%.
; Also sets D = distance down and E = distance to the right, both without the sign, and L = 1 if
; it is to the left, plus 2 if it is above.
distance:
    ld l, 0
    ld a, (ix + O_X + 1)
    sub c
    jr nc, _right
    neg
    inc l
_right:
    ld e, a
    ld a, (ix + O_Y + 1)
    sub b
    jr nc, _below
    neg
    set 1, l
_below:
    ld d, a
    push de
    cp e
    jr nc, _sorted
    ld d, e
    ld e, a
_sorted:
    ; The larger one, or 7/8 of it and half of the other.
    ld a, d
    srl a
    srl a
    srl a
    neg
    add a, d
    srl e
    add a, e
    jr nc, _in_range
    ld a, 255
_in_range:
    cp d
    jr nc, _done
    ld a, d
_done:
    pop de
    ret

; --- Submarines --------------------------------------------------------------

QUIET_SPEED:        equ 135
LOUD_SPEED:         equ 290
SUB_ACCEL:          equ 11
LOUD_AFTER:         equ 55          ; Frames that a direction is held.
LOUD_RANGE:         equ 80          ; Hunters hear the engine.
SAFE_TIME:          equ 120
RELOAD_TIME:        equ 70
HUNT_RELOAD_TIME:   equ 110
TORPEDO_SPEED:      equ 440

update_sub:
    ld hl, inputs
    ld a, (ix + O_NUMBER)
    call add_hl_a
    ld a, (hl)
    ld (ix + O_INPUT), a
    inc hl
    inc hl
    ld a, (hl)
    ld (ix + O_PRESSED), a
    ld a, (outcome)
    or a
    jr z, _goes_on
    ; After the end of a sector, it only drifts.
    ld (ix + O_INPUT), 0
    ld (ix + O_PRESSED), 0
_goes_on:
    ld de, O_STATE
    call ix_plus_de
    call count_down
    inc hl
    call count_down                 ; O_TIMER: until the next bump.
    inc hl
    inc hl
    call count_down
    inc hl
    call count_down
    ; The engine becomes loud when it runs for too long.
    ld a, (ix + O_INPUT)
    and BUTTONS_MOVE
    jr z, _idle
    ld a, (ix + O_HOLD)
    inc a
    jr z, _engine
    ld (ix + O_HOLD), a
    jr _engine
_idle:
    ld (ix + O_HOLD), 0
_engine:
    ld a, (ix + O_HOLD)
    cp LOUD_AFTER
    call nc, loud_engine
    bit BTN_LEFT, (ix + O_INPUT)
    jr z, _not_left
    ld (ix + O_LEFT), 1
_not_left:
    bit BTN_RIGHT, (ix + O_INPUT)
    jr z, _not_right
    ld (ix + O_LEFT), 0
_not_right:
    bit BTN_A, (ix + O_PRESSED)
    call nz, ping
    bit BTN_B, (ix + O_PRESSED)
    call nz, fire
    ld a, (hunt)
    or a
    jr z, _no_fix
    bit BTN_SELECT, (ix + O_PRESSED)
    call nz, fix_position
_no_fix:
    ; Sideways
    ld a, (ix + O_INPUT)
    ld de, O_VX
    call move_sub
    ld a, (ix + O_INPUT)
    rra
    rra
    ld de, O_VY

; Move submarine IX in one direction: DE = O_VX or O_VY, and bits 0 and 1 of A are the buttons.
move_sub:
    call direction
    call ix_plus_de
    call steer
    push hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld bc, O_X - O_VX - 1
    add hl, bc
    ld c, (hl)                      ; Old position
    inc hl
    ld b, (hl)
    push bc
    push hl
    ex de, hl
    add hl, bc
    ex de, hl
    ld (hl), d
    dec hl
    ld (hl), e
    call position
    call body_fits
    pop hl
    pop bc
    pop de
    ret z
    ld (hl), b
    dec hl
    ld (hl), c
    ex de, hl

; Turn the speed at HL around, and lose half of it.  A fast bump makes noise.
bounce:
    ld e, (hl)
    inc hl
    ld d, (hl)
    push hl
    sra d
    rr e
    call negate_de
    pop hl
    ld (hl), d
    dec hl
    ld (hl), e
    bit 7, d
    call nz, negate_de
    ld a, e
    cp 24
    ret c
    ld a, (ix + O_TIMER)
    or a
    ret nz
    ld (ix + O_TIMER), 30
    ld a, SFX_BUMP
    call play_sfx
    ld e, BUMP_RADIUS
    ld a, RING_BUMP

; Start a ring of kind A with the radius E from object IX.
ring_here:
    push af
    call position
    pop af
    ld d, (ix + O_NUMBER)
    jp start_ring

; DE = -DE
negate_de:
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
    ret

; A = -1, 0 or 1, for bits 0 and 1 of A: less or more.
direction:
    and 3
    ret z
    cp 3
    jr z, _both
    rra
    ccf
    sbc a, a                        ; Less: 0, more: -1
    add a, a
    cpl                             ; Less: -1, more: 1
    ret
_both:
    xor a
    ret

; Change the speed at HL in the direction A.
steer:
    ld e, (hl)
    inc hl
    ld d, (hl)
    push hl
    ld c, a
    or a
    jr z, _coast
    jp p, _forward
    call negate_de
_forward:
    bit 7, d
    jr nz, _faster
    ld hl, QUIET_SPEED
    ld a, (ix + O_HOLD)
    cp LOUD_AFTER
    jr c, _quiet
    ld hl, LOUD_SPEED
_quiet:
    sbc hl, de
    jr c, _slower
_faster:
    ld hl, SUB_ACCEL
    add hl, de
    ex de, hl
    jr _sign
_coast:
    ld c, d                         ; Its sign
    bit 7, d
    call nz, negate_de
_slower:
    ; Drag
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, hl                      ; H = speed / 32
    ld l, h
    ld h, 0
    inc l
    ex de, hl
    or a
    sbc hl, de
    ex de, hl
    jr nc, _sign
    ld de, 0
_sign:
    bit 7, c
    call nz, negate_de
    pop hl
    ld (hl), d
    dec hl
    ld (hl), e
    ret

; Z if a submarine has room at row B, column C: 9 x 6 pixels.
body_fits:
    ld a, b
    sub 3
    ld b, a
    ld a, c
    sub 4
    ld c, a
    and 7
    add a, a
    add a, body_masks
    ld l, a
    ld h, 0
    ld e, (hl)
    inc l
    ld d, (hl)
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    set 5, h                        ; In OUTLINE
    ld b, 6
_row:
    ld a, (hl)
    and e
    ret nz
    inc hl
    ld a, (hl)
    and d
    ret nz
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    xor a
    ret

; Bubbles, which everyone can see and hear.
loud_engine:
    ld a, (blink)
    ld b, a
    and 7
    ret nz
    push bc
    call position
    ld a, (ix + O_LEFT)
    or a
    ld a, 6
    jr nz, _behind
    ld a, -6
_behind:
    add a, c
    ld c, a
    call add_bubble
    pop af
    and 31
    ret nz
    ld a, (hunt)
    or a
    ret nz
    call position
    ld e, LOUD_RANGE

; All hunters that are less than E pixels away from row B, column C go there.
alert:
    push ix
    ld ix, objects
    ld d, OBJECT_COUNT
_object:
    push de
    call has_ears
    jr nz, _next
    push de
    call distance
    pop de
    cp e
    jr nc, _next
    call hunter_hears
_next:
    ld de, O_SIZE
    add ix, de
    pop de
    dec d
    jr nz, _object
    pop ix
    ret

ping:
    ld a, (ix + O_COOL)
    or a
    ret nz
    ld (ix + O_COOL), PING_TIME
    ld hl, (pings)
    inc hl
    ld (pings), hl
    ld a, (ix + O_NUMBER)
    add a, SFX_PING
    call play_sfx
    ld a, (ix + O_NUMBER)
    add a, RING_PING
    ld e, PING_RADIUS
    jp ring_here

; Show the four places that look the same, one of which is right.
fix_position:
    ld hl, mark_wait
    ld a, (ix + O_NUMBER)
    call add_hl_a
    ld a, (hl)
    or a
    ret nz
    ld (hl), FIX_WAIT
    ld a, SFX_FIX
    call play_sfx
    ld a, (ix + O_NUMBER)
    ld hl, flashes + 4 * F_SIZE
    ld e, SPRITE_MARK
    or a
    jr z, _player1
    ld hl, flashes + 8 * F_SIZE
    inc e
_player1:
    call position
    call _pair
    ld a, MAP_TOP - 1               ; + 256
    sub b
    ld b, a
_pair:
    call _mark
    ld a, c
    cpl
    ld c, a
_mark:
    ld (hl), FIX_TIME
    inc hl
    ld (hl), e
    inc hl
    ld (hl), c
    inc hl
    ld (hl), b
    ld a, F_SIZE - 3
    jp add_hl_a

; Torpedo in the direction of the buttons, or straight ahead.
fire:
    ld a, (ix + O_LOAD)
    or a
    ret nz
    ld (ix + O_LOAD), HUNT_RELOAD_TIME
    ld a, (hunt)
    or a
    jr nz, _ready
    ld (ix + O_LOAD), RELOAD_TIME
    ld hl, torpedoes_left
    ld a, (hl)
    or a
    ret z
    dec (hl)
_ready:
    ld a, (ix + O_INPUT)
    call direction
    ld b, a                         ; Sideways
    ld a, (ix + O_INPUT)
    rra
    rra
    call direction
    ld c, a                         ; Down
    or b
    jr nz, _aimed
    ld b, 1
    ld a, (ix + O_LEFT)
    or a
    jr z, _aimed
    ld b, -1
_aimed:
    ld de, TORPEDO_SPEED
    ld a, b
    or a
    jr z, _straight
    ld a, c
    or a
    jr z, _straight
    ld de, TORPEDO_SPEED * 7 / 10
_straight:
    ld a, b
    call _times
    push hl
    ld a, c
    call _times
    ex de, hl
    pop hl
    jr launch
_times:
    ; HL = A * DE
    ld hl, 0
    or a
    ret z
    jp p, _plus
    sbc hl, de
    ret
_plus:
    add hl, de
    ret

; Object IX fires a torpedo with the speed HL to the right, and DE down.
launch:
    push hl
    push de
    ld iy, torpedoes
    ld b, TORPEDO_COUNT
    ld de, T_SIZE
_find:
    ld a, (iy + T_OWNER)
    or a
    jr z, _free
    add iy, de
    djnz _find
    pop de
    pop hl
    ret
_free:
    pop de
    pop hl
    ld (iy + T_VX), l
    ld (iy + T_VX + 1), h
    ld (iy + T_VY), e
    ld (iy + T_VY + 1), d
    call position
    ld (iy + T_X), 0
    ld (iy + T_Y), 0
    ld (iy + T_X + 1), c
    ld (iy + T_Y + 1), b
    ld (iy + T_AGE), 0
    ld a, (ix + O_NUMBER)
    inc a
    ld (iy + T_OWNER), a
    ld a, SFX_TORPEDO
    jp play_sfx

; Submarine IY was hit.
hurt_sub:
    ld a, (hunt)
    or a
    jr nz, hurt_in_hunt
    ld a, (outcome)
    or (iy + O_STATE)
    ret nz
    ld (iy + O_STATE), SAFE_TIME
    ld a, SFX_HURT
    call play_sfx
    ld hl, hull
    dec (hl)
    ret nz
    ld a, END_HIT
lose_sub:
    ld (outcome), a
    ld a, 120
    ld (end_timer), a
    ld (iy + O_TYPE), 0
    ld b, (iy + O_Y + 1)
    ld c, (iy + O_X + 1)
    ld a, SFX_LOST
    call play_sfx
    jp add_flash
hurt_in_hunt:
    ; The other one may still be hit by a torpedo that is on its way.
    ld hl, dead
    ld a, (iy + O_NUMBER)
    call add_hl_a
    ld a, (end_timer)
    or a
    jr z, _first
    cp 60
    ret c                           ; Too late.
_first:
    inc (hl)
    ld a, END_HIT
    jr lose_sub

; --- Things in the caves -----------------------------------------------------

; Mines wait until a submarine is near.  O_TIMER is a fuse that an explosion has lit.
update_mine:
    ld a, (ix + O_TIMER)
    or a
    jr z, _waits
    dec (ix + O_TIMER)
    ret nz
    jr _explodes
_waits:
    call position
    ld de, $090A
    ld iy, objects
    call near_sub
    jr c, _explodes
    ld iy, objects + O_SIZE
    call near_sub
    ret nc
_explodes:
    ld (ix + O_TYPE), 0
    call position
    jp explode

; Up and down by 16 pixels.  O_STATE counts the frames.
update_drifter:
    inc (ix + O_STATE)
    ld a, (ix + O_STATE)
    and 7
    jr nz, update_mine
    bit 7, (ix + O_STATE)
    jr z, _down
    dec (ix + O_Y + 1)
    jr update_mine
_down:
    inc (ix + O_Y + 1)
    jr update_mine

; Z if all crates are there.
all_crates:
    ld a, (crates)
    ld hl, crates_total
    cp (hl)
    ret

; Carry if the player is less than 10 pixels away from object IX.
reached:
    call position
    ld de, $090B
    ld iy, objects
    jp near_sub

update_crate:
    call reached
    ret nc
    ld (ix + O_TYPE), 0
    ld hl, crates
    inc (hl)
    ld hl, torpedoes_left
    ld a, (hl)
    cp 9
    jr z, _full
    inc (hl)
_full:
    ld hl, air
    ld a, (hl)
    add a, 15
    cp 99
    jr c, _air
    ld a, 99
_air:
    ld (hl), a
    ld de, 100
    call add_score
    ld a, SFX_CRATE
    jp play_sfx

; The hatch opens when all of the crates are there, and then tells where it is.
update_hatch:
    call all_crates
    ret nz
    ld a, (outcome)
    or a
    ret nz
    call reached
    jr nc, _calls
    ld a, END_DONE
    ld (outcome), a
    ld a, 60
    ld (end_timer), a
    ld a, SFX_DONE
    jp play_sfx
_calls:
    dec (ix + O_TIMER)
    ret nz
    ld (ix + O_TIMER), HATCH_TIME
    call reveal
    ld a, SFX_HATCH
    call play_sfx
    ld e, HATCH_RADIUS
    ld a, RING_HATCH
    jp ring_here

; A buoy pings on its own.  In a hunt, the status line shows the seconds.
update_buoy:
    ld a, (outcome)
    or a
    ret nz
    ld a, (hunt)
    or a
    jr nz, _hunt
    dec (ix + O_TIMER)
    ret nz
    ld (ix + O_TIMER), BUOY_TIME
    ld e, BUOY_RADIUS
    jr _ping
_hunt:
    dec (ix + O_TIMER)
    ret nz
    ld (ix + O_TIMER), 50
    ld hl, air
    dec (hl)
    jr z, _now
    ld a, (hl)
    cp 4
    ret nc
    ld a, SFX_TICK
    jp play_sfx
_now:
    ld (hl), HUNT_BUOY_SECONDS
    ld e, HUNT_BUOY_RADIUS
_ping:
    push de
    ld a, SFX_BUOY
    call play_sfx
    call reveal
    pop de
    ld a, RING_BUOY
    jp ring_here

; --- Hunters -----------------------------------------------------------------

HUNTER_WANDERS:     equ 0           ; From tile to tile, slowly.
HUNTER_CHASES:      equ 1           ; To the last noise.
HUNTER_LISTENS:     equ 2           ; It is there, and pings when O_TIMER is 40.

WANDER_SPEED:       equ 70

; Z if object IX goes to noises.
has_ears:
    ld a, (ix + O_TYPE)
    cp OBJ_HUNTER
    ret z
    cp OBJ_SERPENT
    ret

; Hunter or serpent IX hears a noise at row B, column C.  Keeps BC.
hunter_hears:
    ld a, (ix + O_TYPE)
    cp OBJ_SERPENT
    jr nz, _quiet
    ld a, (ix + O_STATE)
    or a
    ld a, SFX_GROWL
    call z, play_sfx
_quiet:
    ld (ix + O_STATE), HUNTER_CHASES
    push bc
    call noise_at
    pop bc
    ret

update_hunter:
    ; It is as dangerous as a mine, and it does not survive that either.
    call position
    ld de, $070A
    ld iy, objects
    call near_sub
    jr nc, _far
    call kill_hunter
    jp explode
_far:
    ld de, O_LOAD
    call ix_plus_de
    call count_down
    ld a, (ix + O_STATE)
    cp HUNTER_LISTENS
    jr z, _listens
    ld c, WANDER_SPEED
    or a
    jr z, _moves
    ld a, (hunter_speed)
    ld c, a
    call trail
_moves:
    call swim
    ret nz
    jr next_tile
_listens:
    dec (ix + O_TIMER)
    jr z, _gives_up
    ld a, (ix + O_TIMER)
    cp 40
    ret nz
    ld a, SFX_HUNTER
    call play_sfx
    ld e, HUNTER_RADIUS
    ld a, RING_HUNTER
    jp ring_here
_gives_up:
    ld (ix + O_STATE), HUNTER_WANDERS
    ret

; The bubbles of object IX can be seen.  Keeps BC.
trail:
    ld a, (blink)
    add a, (ix + O_NUMBER)
    and 15
    ret nz
    push bc
    call position
    call add_bubble
    pop bc
    ret

; Move object IX to its goal with the speed C.  Z if it is there.
swim:
    push ix
    pop hl
    inc hl                          ; O_X
    ld a, (ix + O_GOAL_X)
    call approach
    ld b, a
    inc hl
    ld a, (ix + O_GOAL_Y)
    call approach
    or b
    ret

; Move the coordinate at HL to pixel A with the speed C.  A = 0 if it is there.  Keeps BC, and
; HL goes to its high byte.
approach:
    inc hl
    cp (hl)
    jr z, _there
    dec hl
    ld d, a
    jr c, _back
    ld a, (hl)
    add a, c
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    ld (hl), a
    cp d
    jr c, _going
_arrived:
    ld a, d
_there:
    ld (hl), a
    dec hl
    ld (hl), 0
    inc hl
    xor a
    ret
_back:
    ld a, (hl)
    sub c
    ld (hl), a
    inc hl
    ld a, (hl)
    sbc a, 0
    ld (hl), a
    cp d
    jr c, _arrived
_going:
    ld a, 1
    or a
    ret

; Hunter IX is in the middle of a tile.  Choose the next one.
next_tile:
    call position
    call tile_at
    ld a, (ix + O_STATE)
    or a
    jr z, _wander
    ld de, (field_head)
    ld a, d
    cp e
    ret nz                          ; The way is not known yet.
    ld a, (hl)
    or a
    jr z, _arrived
    cp FIELD_FAR
    jr nc, _lost
    dec a
    ld e, a
    ; The neighbour that is one step nearer.
    ld d, 4
_nearer:
    ld a, d
    dec a
    call neighbour
    cp e
    jr z, _go
    dec d
    jr nz, _nearer
_lost:
    ld (ix + O_STATE), HUNTER_WANDERS
    ret
_arrived:
    ld (ix + O_STATE), HUNTER_LISTENS
    ld (ix + O_TIMER), 60
    ret
_wander:
    call random
    and 3
    ld e, a                         ; The first direction to try.
    ld d, 5
_try:
    dec d
    jr z, _turn
    ld a, e
    inc a
    and 3
    ld e, a
    xor (ix + O_HEADING)
    cp 2
    jr z, _try                      ; Not back
    ld a, e
    call neighbour
    cp FIELD_ROCK
    jr z, _try
    ld d, e
    inc d
    jr _go
_turn:
    ld a, (ix + O_HEADING)
    xor 2
    ld d, a
    inc d
    call neighbour
    cp FIELD_ROCK
    ret z                           ; It has no way out.
_go:
    ; Go to the tile C, in the direction D - 1.
    dec d
    ld (ix + O_HEADING), d
    ld a, d
    srl a
    jr nc, _goal
    xor 1                           ; 1 = left: 0, 3 = right: 1
    ld (ix + O_LEFT), a
_goal:
    ld a, c
    and $F0
    add a, MAP_TOP + 8
    ld (ix + O_GOAL_Y), a
    ld a, c
    rlca
    rlca
    rlca
    rlca
    and $F0
    add a, 8
    ld (ix + O_GOAL_X), a
    ret

; C = neighbour of the tile HL in the direction A, and A = its value in FIELD.
neighbour:
    push hl
    push de
    ld de, _offsets
    call add_de_a
    ld a, (de)
    add a, l
    ld c, a
    ; It must be in the same row or column: the map ends at the sides.
    xor l
    ld e, a
    and $0F
    jr z, _inside
    ld a, e
    and $F0
    jr nz, _outside
_inside:
    ld l, c
    ld a, (hl)
    pop de
    pop hl
    ret
_outside:
    ld a, FIELD_ROCK
    pop de
    pop hl
    ret
_offsets:
    db -16, -1, 16, 1

; --- Serpents ----------------------------------------------------------------

; The head swims like a hunter, and bites.  Whenever it goes on to another tile, every other part goes
; to the tile of the one before it.  All of them are equally fast, so they stay in a row.  An
; explosion costs a serpent its last part.

SERPENT_WANDERS:    equ 110         ; Speed
SERPENT_CHASES:     equ 200
SERPENT_SAFE:       equ 40          ; Frames until it can be hit again.

update_serpent:
    ld de, O_COOL
    call ix_plus_de
    call count_down
    ld c, SERPENT_WANDERS
    ld a, (ix + O_STATE)
    or a
    jr z, _slow
    ld c, SERPENT_CHASES
    call trail
_slow:
    ld a, c
    ld (serpent_speed), a
    call update_body
    ret nz
    ld d, (ix + O_GOAL_Y)
    ld e, (ix + O_GOAL_X)
    push de
    call next_tile
    pop de
    ; It does not wait where the noise was.
    ld a, (ix + O_STATE)
    cp HUNTER_LISTENS
    jr nz, _swims
    ld (ix + O_STATE), HUNTER_WANDERS
_swims:
    ld a, (ix + O_GOAL_X)
    cp e
    jr nz, _follow
    ld a, (ix + O_GOAL_Y)
    cp d
    ret z
_follow:
    push ix
    pop iy
_part:
    ld bc, O_SIZE
    add iy, bc
    ld a, (iy + O_TYPE)
    cp OBJ_BODY
    ret nz
    ld b, (iy + O_GOAL_Y)
    ld c, (iy + O_GOAL_X)
    ld (iy + O_GOAL_Y), d
    ld (iy + O_GOAL_X), e
    ld d, b
    ld e, c
    jr _part

; Every part bites.  Z if it is where it wants to be.
update_body:
    call position
    ld de, $0709
    ld iy, objects
    call near_sub
    call c, hurt_sub
    ld a, (serpent_speed)
    ld c, a
    jp swim

; An explosion has reached part IY of a serpent.  Changes everything but BC.
hurt_serpent:
    ld de, -O_SIZE
    jr _is_head
_to_head:
    add iy, de
_is_head:
    ld a, (iy + O_TYPE)
    cp OBJ_SERPENT
    jr nz, _to_head
    ld a, (iy + O_COOL)
    or a
    ret nz
    ld (iy + O_COOL), SERPENT_SAFE
    ld de, O_SIZE
_to_end:
    add iy, de
    ld a, (iy + O_TYPE)
    cp OBJ_BODY
    jr z, _to_end
    ld de, -O_SIZE
    add iy, de
    push bc
    ld b, (iy + O_Y + 1)
    ld c, (iy + O_X + 1)
    call add_flash
    pop bc
    ld a, (iy + O_TYPE)
    ld (iy + O_TYPE), 0
    ld de, 100
    cp OBJ_SERPENT
    jr nz, add_score
    ld de, 500
    jr add_score

kill_hunter:
    ld (ix + O_TYPE), 0
    ld de, 250

; Add DE to the score.  Keeps BC.
add_score:
    ld hl, (score)
    add hl, de
    ld (score), hl
    ret

; --- Torpedoes and explosions ------------------------------------------------

update_torpedoes:
    ld ix, torpedoes
    ld b, TORPEDO_COUNT
_torpedo:
    push bc
    ld a, (ix + T_OWNER)
    or a
    call nz, update_torpedo
    ld a, (ix + T_OWNER)
    or a
    ld de, 0
    jr z, _image
    ld de, SPRITE_TORPEDO * 256 + LEVEL_MAX
_image:
    ld b, (ix + T_Y + 1)
    ld c, (ix + T_X + 1)
    push ix
    pop hl
    ld a, T_IMAGE
    call add_hl_a
    call show_image
    pop bc
    ld de, T_SIZE
    add ix, de
    djnz _torpedo
    ret

update_torpedo:
    inc (ix + T_AGE)
    ld l, (ix + T_X)
    ld h, (ix + T_X + 1)
    ld e, (ix + T_VX)
    ld d, (ix + T_VX + 1)
    add hl, de
    ld (ix + T_X), l
    ld (ix + T_X + 1), h
    ld c, h
    ld l, (ix + T_Y)
    ld h, (ix + T_Y + 1)
    ld e, (ix + T_VY)
    ld d, (ix + T_VY + 1)
    add hl, de
    ld (ix + T_Y), l
    ld (ix + T_Y + 1), h
    ld b, h
    ld a, (ix + T_AGE)
    and 3
    call z, add_bubble
    ; Rock?
    push bc
    ld a, c
    and 7
    add a, bits
    ld e, a
    ld d, 0
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    set 5, h
    pop bc
    ld a, (de)
    and (hl)
    jr nz, _hits
    ; Something else?
    ld iy, objects
    ld l, OBJECT_COUNT
_object:
    ld a, (iy + O_TYPE)
    cp OBJ_SUB
    jr z, _solid
    cp OBJ_MINE
    jr z, _solid
    cp OBJ_DRIFTER
    jr z, _solid
    cp OBJ_HUNTER
    jr z, _solid
    cp OBJ_SERPENT
    jr c, _next
_solid:
    ; It starts inside of its owner.
    ld a, (iy + O_NUMBER)
    inc a
    cp (ix + T_OWNER)
    jr nz, _other
    ld a, (ix + T_AGE)
    cp 24
    jr c, _next
_other:
    ld de, $0608
    call near
    jr c, _hits
_next:
    ld de, O_SIZE
    add iy, de
    dec l
    jr nz, _object
    ret
_hits:
    ld (ix + T_OWNER), 0

; Explosion at row B, column C.  It reaches everything that is near.
explode:
    call add_flash
    ld a, SFX_BOOM
    call play_sfx
    ld de, $FF00 + BOOM_RADIUS
    ld a, RING_BOOM
    call start_ring
    push ix
    ld iy, objects
    ld l, OBJECT_COUNT
_object:
    ld a, (iy + O_TYPE)
    or a
    jr z, _next
    ld de, $0C0E
    call near
    jr nc, _next
    ld a, (iy + O_TYPE)
    cp OBJ_SUB
    jr nz, _no_sub
    push bc
    push hl
    call hurt_sub
    pop hl
    pop bc
    jr _next
_no_sub:
    cp OBJ_HUNTER
    jr nz, _no_hunter
    push hl
    push iy
    pop ix
    call kill_hunter
    pop hl
    jr _next
_no_hunter:
    cp OBJ_SERPENT
    jr c, _no_serpent
    push hl
    push iy
    call hurt_serpent
    pop iy
    pop hl
    jr _next
_no_serpent:
    cp OBJ_CRATE
    jr nc, _next
    ld (iy + O_TIMER), 8            ; Mines
_next:
    ld de, O_SIZE
    add iy, de
    dec l
    jr nz, _object
    pop ix
    ret

; Show an explosion at row B, column C.  Keeps BC.
add_flash:
    ld hl, flashes
    ld de, F_SIZE
    ld a, (hl)
    or a
    jr z, _free
    add hl, de
    ld a, (hl)
    or a
    jr z, _free
    add hl, de
    ld a, (hl)
    or a
    jr z, _free
    add hl, de
_free:
    ld (hl), 18
    inc hl
    ld (hl), SPRITE_BOOM
    inc hl
    ld (hl), c
    inc hl
    ld (hl), b
    ret

show_flashes:
    ld hl, mark_wait
    call count_down
    inc hl
    call count_down
    ld hl, flashes
    ld b, FLASH_COUNT
_flash:
    push bc
    push hl
    call count_down
    ld a, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld e, LEVEL_MAX
    or a
    jr nz, _on
    ld d, 0
_on:
    ; The second phase of an explosion.
    cp 10
    jr nc, _phase
    ld a, d
    cp SPRITE_BOOM
    jr nz, _phase
    inc d
_phase:
    call show_image
    pop hl
    ld de, F_SIZE
    add hl, de
    pop bc
    djnz _flash
    ret

; --- Bubbles -----------------------------------------------------------------

BUBBLE_TIME:        equ 70

; New bubble at row B, column C, in place of the oldest one.  Keeps BC.
add_bubble:
    push bc
    ld hl, bubble_next
    ld a, (hl)
    inc a
    cp BUBBLE_COUNT
    jr c, _number
    xor a
_number:
    ld (hl), a
    ld e, a
    add a, a
    add a, e
    ld hl, bubbles
    call add_hl_a
    ld a, (hl)
    or a
    push hl
    push bc
    call nz, remove_bubble
    pop bc
    pop hl
    ; Not exactly there.
    call random
    and 3
    dec a
    add a, b
    ld b, a
    ld (hl), BUBBLE_TIME
    inc hl
    ld (hl), b
    inc hl
    ld (hl), c
    call xor_bubble
    pop bc
    ret

; Remove the one at HL.
remove_bubble:
    inc hl
    ld b, (hl)
    inc hl
    ld c, (hl)
    jp xor_bubble

update_bubbles:
    ld hl, bubbles
    ld b, BUBBLE_COUNT
_bubble:
    ld a, (hl)
    or a
    jr z, _next
    dec (hl)
    jr nz, _next
    push hl
    push bc
    call remove_bubble
    pop bc
    pop hl
_next:
    inc hl
    inc hl
    inc hl
    djnz _bubble
    ret

; --- What can be seen and heard ----------------------------------------------

; The sprites of the objects.  Only the player is always there, if nobody else is watching.
show_objects:
    ld ix, objects
    ld b, OBJECT_COUNT
_object:
    push bc
    ld d, 0
    ld a, (ix + O_TYPE)
    or a
    jr z, _image
    ld e, a
    dec a
    jr nz, _echo
    ld a, (hunt)
    or a
    jr nz, _echo
    call position
    ld a, (ix + O_STATE)
    and 4
    jr nz, _image                   ; It flashes.
    ld e, LEVEL_MAX
    ld a, (ix + O_LEFT)
    add a, SPRITE_SUB
    ld d, a
    jr _image
_echo:
    ld a, (ix + O_SEEN)
    or a
    jr z, _image
    dec (ix + O_SEEN)
    ld b, (ix + O_SY)
    ld c, (ix + O_SX)
    push af
    ld d, 0
    ld hl, object_sprites - 1
    add hl, de
    ld d, (hl)
    ld a, e
    cp OBJ_HATCH
    jr nz, _closed
    call all_crates
    jr nz, _closed
    inc d
_closed:
    pop af
    ; Brightness
    rrca
    rrca
    rrca
    rrca
    and 15
    inc a
    cp LEVEL_MAX
    jr c, _level
    ld a, LEVEL_MAX
_level:
    ld e, a
    ld a, (ix + O_TYPE)
    cp OBJ_HUNTER
    jr z, _direction
    cp OBJ_SERPENT
    jr z, _direction
    cp OBJ_SUB
    jr nz, _image
    ; Player 2 looks different.
    ld a, (ix + O_NUMBER)
    add a, a
    add a, d
    ld d, a
_direction:
    ld a, (ix + O_SLEFT)
    add a, d
    ld d, a
_image:
    push ix
    pop hl
    ld a, O_IMAGE
    call add_hl_a
    call show_image
    pop bc
    ld de, O_SIZE
    add ix, de
    dec b
    jp nz, _object
    ret

object_sprites:
    db SPRITE_SUB, SPRITE_MINE, SPRITE_MINE, SPRITE_CRATE, SPRITE_HATCH, SPRITE_HUNTER
    db SPRITE_BUOY, SPRITE_SERPENT, SPRITE_BODY

; Find out what the rings have reached.
touch_objects:
    ld iy, rings
    ld b, RING_COUNT
_ring:
    push bc
    ld a, (iy + R_MOVED)
    or a
    jr z, _next_ring
    ld ix, objects
    ld b, OBJECT_COUNT
_object:
    push bc
    ld a, (ix + O_TYPE)
    or a
    jr z, _next
    ld a, (ix + O_NUMBER)
    cp (iy + R_OWNER)
    call nz, touch_object
_next:
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _object
_next_ring:
    ld de, R_SIZE
    add iy, de
    pop bc
    djnz _ring
    ret

; Ring IY and object IX.  This takes long, so it is only done in every fourth frame.
touch_object:
    ld a, (ix + O_TOUCHED)
    and (ix + O_HEARD)
    and (iy + R_BIT)
    ret nz
    ld a, (iy + R_RADIUS)
    rrca
    xor (ix + O_NUMBER)
    and 3
    ret nz
    ld a, COST_TOUCH
    call spend
    ld b, (iy + R_Y)
    ld c, (iy + R_X)
    call distance
    ld h, a
    ; Everyone can hear as far as it goes, but not see through rocks.
    ld a, (iy + R_RADIUS)
    cp h
    jr c, _not_heard
    ld a, (ix + O_HEARD)
    and (iy + R_BIT)
    jr nz, _not_heard
    ld a, (ix + O_HEARD)
    or (iy + R_BIT)
    ld (ix + O_HEARD), a
    call has_ears
    jr nz, _not_heard
    ld a, (iy + R_KIND)
    cp RING_BOOM + 1
    jr nc, _not_heard
    push hl
    push de
    call hunter_hears
    pop de
    pop hl
_not_heard:
    ld a, (ix + O_TOUCHED)
    and (iy + R_BIT)
    ret nz
    ld a, (iy + R_RADIUS)
    sub h
    jr c, _before
    cp 6
    jr c, _near
    ; It has passed.
    ld a, (ix + O_TOUCHED)
    or (iy + R_BIT)
    ld (ix + O_TOUCHED), a
    ret
_before:
    cp -5
    ret c
_near:
    ; Look for a ray near it, in this quadrant.  L = quadrant, D and E = distance.
    ld a, l
    rrca
    rrca
    rrca                            ; * 32
    ld c, a
    ld h, (iy + R_PAGE)
    ld a, (iy + R_PARITY)
    rrca
    rrca
    add a, $80
    ld l, a                         ; Distances
    ld b, 32
_ray:
    ld a, (hl)
    inc l
    sub d
    add a, 5
    cp 11
    jr nc, _no
    ld a, (hl)
    sub e
    add a, 5
    cp 11
    jr nc, _no
    ld a, l
    ld l, c
    bit 0, (hl)                     ; It still moves.
    ld l, a
    jr nz, _found
_no:
    inc l
    inc c
    djnz _ray
    ret
_found:
    ld a, (ix + O_TOUCHED)
    or (iy + R_BIT)
    ld (ix + O_TOUCHED), a
    push bc
    call reveal
    pop bc
    ; The echo of a ping tells what it was, and how far.
    ld a, (iy + R_KIND)
    dec a
    cp RING_PING2
    jr nc, _no_ping
    ld e, (iy + R_RADIUS)
    ld a, (ix + O_TYPE)
    jp play_echo
_no_ping:
    ld a, (ix + O_TYPE)
    cp OBJ_SUB
    ret nz
    ld a, (hunt)
    or a
    ret nz
    ; The player was found.
    ld a, (iy + R_KIND)
    cp RING_BUOY
    jr z, _buoy
    cp RING_HUNTER
    ret nz
    ; Ray C leads from the hunter to the player.
    ld a, SFX_ALARM
    call play_sfx
    push ix
    push iy
    ld a, (iy + R_OWNER)
    call object_ix
    ld a, (ix + O_TYPE)
    cp OBJ_HUNTER
    jr nz, _sunk
    push bc
    ld a, (objects + O_X + 1)
    ld c, a
    ld a, (objects + O_Y + 1)
    ld b, a
    call hunter_hears
    pop bc
    ld a, (ix + O_LOAD)
    or a
    jr nz, _sunk
    ld (ix + O_LOAD), 200
    ; The speed is 3/4 of that of the ray.
    ld a, c
    and $1F
    push af
    call _speed
    bit 6, c
    call nz, negate_de
    pop af
    push de
    xor $1F
    call _speed
    bit 5, c
    call nz, negate_de
    ex de, hl
    pop de
    call launch
_sunk:
    pop iy
    pop ix
    ret
_speed:
    ld hl, ray_steps
    add a, a
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld h, d
    ld l, e
    srl h
    rr l
    srl h
    rr l
    ex de, hl
    or a
    sbc hl, de
    ex de, hl
    ret
_buoy:
    ; It tells all hunters.
    ld a, SFX_ALARM
    call play_sfx
    call position
    ld e, 255
    jp alert

; The sound of the nearest hunter, or of the other player: faster when it is near.
hydrophone:
    ld a, (outcome)
    or a
    ret nz
    ld hl, throb_wait
    call count_down
    ret nz
    ld (hl), 10
    ld a, (objects + O_Y + 1)
    ld b, a
    ld a, (objects + O_X + 1)
    ld c, a
    ld h, 255
    ld ix, objects + O_SIZE
    ld a, OBJECT_COUNT - 1
_object:
    push af
    ld a, (ix + O_TYPE)
    cp OBJ_HUNTER
    jr z, _loud
    cp OBJ_SUB
    jr nz, _next
_loud:
    call distance
    cp h
    jr nc, _next
    ld h, a
_next:
    ld de, O_SIZE
    add ix, de
    pop af
    dec a
    jr nz, _object
    ld a, h
    cp 200
    ret nc

; The beat of an engine at the distance A.
play_throb:
    ld l, a
    srl a
    add a, 14
    ld (throb_wait), a
    ; The pitch falls with the distance as well.
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, 18000
    add hl, de
    ld (throb_period), hl
    ld a, 4
    ld (throb_left), a
    ret

; --- Status line -------------------------------------------------------------

; Change up to 4 characters that are not right yet.
draw_bar:
    ld hl, BAR
    ld b, 4
_char:
    ld a, (hl)
    set 5, l
    cp (hl)
    jr z, _next
    push bc
    ld c, a
    ld a, (hl)
    ld (hl), c
    ld e, c
    push hl
    ld b, 0
    push af
    ld a, l
    and $1F
    ld c, a
    pop af
    push bc
    call print_char
    pop bc
    ld a, e
    call print_char
    pop hl
    pop bc
    dec b
    ret z
_next:
    res 5, l
    inc l
    ld a, l
    cp 32
    jr c, _char
    ret

; Write A with two digits to DE.
two_digits:
    ld b, '0' - 1
_tens:
    inc b
    sub 10
    jr nc, _tens
    add a, '0' + 10
    ld c, a
    ld a, b
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    ret

; Write HL with five digits to DE.
five_digits:
    ld bc, -10000
    call _digit
    ld bc, -1000
    call _digit
    ld bc, -100
    call _digit
    ld bc, -10
    call _digit
    ld bc, -1
_digit:
    ld a, '0' - 1
_count:
    inc a
    add hl, bc
    jr c, _count
    sbc hl, bc
    ld (de), a
    inc de
    ret
