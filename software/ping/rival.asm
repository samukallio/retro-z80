; --- Computer opponent -------------------------------------------------------
;
; In a hunt, the computer can steer the second submarine.  It presses the same buttons as a player,
; and only uses what everyone can see or hear: where a ring starts, an echo that is on the
; screen, bubbles, a torpedo that was just fired, and how far away the engine sounds.
; rival_skills has the differences between the strengths.
;
; It knows the arena, and finds its way like a hunter does, with the distances in FIELD.  Tiles
; with a mine count as rock there.

S_DELAY:            equ rival_skill
S_AGE:              equ rival_skill + 1
S_HEARS:            equ rival_skill + 2
S_PINGS:            equ rival_skill + 3
S_DODGES:           equ rival_skill + 4

RIVAL_FORGETS:      equ 200         ; Frames until it looks elsewhere.
RIVAL_STUCK:        equ 130         ; Frames for one tile,
RIVAL_NEAR:         equ 60          ; and until it is enough to be somewhere in it.
RIVAL_RANGE:        equ 130         ; Of its torpedoes, and how near is too near.
RIVAL_MINIMUM:      equ 24

BUTTONS_SIDE:       equ 3
BUTTONS_UPDOWN:     equ 12

; At the start of a round, when everything is in its place.
rival_starts:
    ld a, (record_rival)
    or a
    ret z
    dec a
    ld e, a
    add a, a
    add a, a
    add a, e                        ; * 5
    ld hl, rival_skills
    call add_hl_a
    ld de, rival_skill
    ld bc, 5
    ldir
    ; It sees where both start, and sometimes goes there first.
    ld ix, objects
    call position
    ld (rival_place), bc
    call random
    or 128
    ld (rival_age), a
    xor a
    ld (rival_delay), a
    ld (rival_time), a
    ld (rival_input), a
    call ping_later
    ; The mines
    ld ix, objects + 3 * O_SIZE
    ld b, 4
_mine:
    push bc
    call position
    call tile_at
    ld (hl), FIELD_ROCK
    ld de, O_SIZE
    add ix, de
    pop bc
    djnz _mine
    ld ix, objects + O_SIZE
    call position
    call tile_at
    ld a, l
    ld (rival_next), a
    jp new_goal

; In every frame, before the submarines move: set the buttons of player 2.
rival:
    ld a, (hunt)
    or a
    ret z
    ld a, (record_rival)
    or a
    ret z
    ld ix, objects + O_SIZE
    ld a, (ix + O_TYPE)
    dec a
    ret nz
    ld (rival_press), a
    call rival_notices
    call rival_steers
    ld (rival_input), a
    call rival_fires
    call rival_pings
    ; The real controller can still pause the game.
    ld hl, inputs + 1
    ld a, (hl)
    and $C0
    ld b, a
    ld a, (rival_input)
    or b
    ld (hl), a
    ld a, (rival_press)
    ld (presses + 1), a
    ret

; What can be noticed of player 1 in this frame?
rival_notices:
    ld hl, rival_age
    inc (hl)
    jr nz, _older
    dec (hl)
_older:
    ld hl, rival_delay
    ld a, (hl)
    or a
    jr z, _looks
    dec (hl)
    ret nz
    ; Now it has understood.
    ld hl, (rival_new)
    ld (rival_place), hl
    ld a, (rival_age)
    cp 60
    ld a, 0
    ld (rival_age), a
    ret c
    jr new_goal
_looks:
    ld iy, objects
    ld a, (iy + O_TYPE)
    dec a
    ret nz
    ; A new echo is where the submarine was.
    ld h, (iy + O_SY)
    ld l, (iy + O_SX)
    ld a, (iy + O_SEEN)
    cp ECHO_TIME - 10
    jr nc, _noticed
    ld h, (iy + O_Y + 1)
    ld l, (iy + O_X + 1)
    ld a, (iy + O_HOLD)             ; Bubbles
    cp LOUD_AFTER
    jr nc, _noticed
    ld a, (iy + O_LOAD)             ; A torpedo
    cp HUNT_RELOAD_TIME - 10
    jr nc, _noticed
    ld a, (iy + O_COOL)             ; A ping
    cp PING_TIME - 10
    jr nc, _noticed
    ld a, (iy + O_TIMER)            ; A bump
    cp 20
    ret c
_noticed:
    ld (rival_new), hl
    ld a, (S_DELAY)
    ld (rival_delay), a
    ret

; Go to where the other submarine was, or anywhere if that is long ago.
new_goal:
    ld a, (rival_age)
    cp RIVAL_FORGETS
    jr nc, any_goal
    ; Too near is no good place to fire.
    ld ix, objects + O_SIZE
    ld bc, (rival_place)
    call distance
    cp RIVAL_MINIMUM + 8
    jr c, any_goal
    ld bc, (rival_place)
    jp noise_at
any_goal:
    call random
    cp $E0
    jr nc, any_goal
    ld l, a
    ld h, FIELD / 256
    ld a, (hl)
    inc a
    jr z, any_goal
    ld a, l
    call tile_centre
    jp noise_at

; B, C = row and column of the middle of tile A.
tile_centre:
    ld c, a
    and $F0
    add a, MAP_TOP + 8
    ld b, a
    ld a, c
    rlca
    rlca
    rlca
    rlca
    and $F0
    add a, 8
    ld c, a
    ret

; A = buttons for the direction.  It slows down before every tile, so its engine stays silent.
rival_steers:
    ld a, (S_DODGES)
    or a
    call nz, dodge
    ret nz
    ld hl, rival_time
    inc (hl)
    ld a, (hl)
    cp RIVAL_STUCK
    call nc, _lost
    ld a, (rival_next)
    call tile_centre
    ; E = buttons, D = 1 if it is not there yet.
    ld de, 0
    ld l, (ix + O_VY)
    ld h, (ix + O_VY + 1)
    ld a, (ix + O_Y + 1)
    sub b
    call _axis
    rlc e
    rlc e
    ld l, (ix + O_VX)
    ld h, (ix + O_VX + 1)
    ld a, (ix + O_X + 1)
    sub c
    call _axis
    dec d
    jr nz, _there
    ; Rocks can be in the way of the last pixels.
    ld a, (rival_time)
    cp RIVAL_NEAR
    jr c, _moves
    call position
    call tile_at
    ld a, (rival_next)
    cp l
    jr nz, _moves
_there:
    call next_step
_moves:
    ld a, e
    ret
_axis:
    ; A = distance from the middle, HL = speed.  Sets bit 0 or 1 of E.
    push af
    add a, 3
    cp 7
    jr c, _near
    ld d, 1
_near:
    ; Where it stops without the engine: 1/32 + 1/64 of the speed.
    add hl, hl
    add hl, hl
    ld a, h                         ; / 64
    add hl, hl
    add a, h                        ; + / 32
    ld h, a
    pop af
    add a, h
    bit 7, a
    jr nz, _less
    cp 3
    ret c
    set 0, e                        ; Left or up
    ret
_less:
    cp -2
    ret nc
    set 1, e
    ret
_lost:
    ; It was pushed away.  Start again from the nearest tile.
    ld (hl), 0
    call position
    call tile_at
    ld a, (hl)
    inc a
    jp z, any_goal
    ld a, l
    ld (rival_next), a
    jp any_goal

; It is in the middle of rival_next.  Find the tile after it.  Keeps DE.
next_step:
    push de
    ld de, (field_head)
    ld a, d
    cp e
    jr nz, _done                    ; The way is not known yet.
    xor a
    ld (rival_time), a
    ld a, (rival_next)
    ld l, a
    ld h, FIELD / 256
    ld a, (hl)
    or a
    jr z, _arrived
    cp FIELD_FAR
    jr nc, _other
    dec a
    ld e, a
    ld d, 4
_nearer:
    ld a, d
    dec a
    call neighbour
    cp e
    jr z, _found
    dec d
    jr nz, _nearer
_other:
    call any_goal
    jr _done
_found:
    ld a, c
    ld (rival_next), a
_done:
    pop de
    ret
_arrived:
    ; Nobody is here.
    ld a, 255
    ld (rival_age), a
    jr _other

; If a torpedo of player 1 comes near: A = buttons to get out of its way, and NZ.
dodge:
    ld iy, torpedoes
    ld b, TORPEDO_COUNT
_torpedo:
    ld a, (iy + T_OWNER)
    dec a
    jr nz, _next
    ld a, (iy + T_AGE)
    cp 12                           ; It needs time to see it.
    jr c, _next
    ; D, E = distance down and to the right, from the torpedo.
    ld a, (ix + O_Y + 1)
    sub (iy + T_Y + 1)
    ld d, a
    call absolute
    cp 90
    jr nc, _next
    ld h, a
    ld a, (ix + O_X + 1)
    sub (iy + T_X + 1)
    ld e, a
    call absolute
    cp 90
    jr nc, _next
    ld l, a
    ; Does it come nearer?
    ld a, (iy + T_VX + 1)
    or (iy + T_VX)
    jr z, _vertical
    ld a, (iy + T_VX + 1)
    xor e
    rla
    jr c, _next
    ld a, (iy + T_VY + 1)
    or (iy + T_VY)
    jr z, _horizontal
    ld a, (iy + T_VY + 1)
    xor d
    rla
    jr c, _next
    ; Diagonally: to the side where it is already.
    ld a, h
    sub l
    ld h, a
    call absolute
    cp 18
    jr nc, _next
    bit 7, h
    jr nz, _sideways
    jr _down
_horizontal:
    ld a, h
    cp 15
    jr nc, _next
_down:
    ld a, 4                         ; Up
    bit 7, d
    jr nz, _go
    ld a, 8
_go:
    or a
    ret
_vertical:
    ld a, (iy + T_VY + 1)
    xor d
    rla
    jr c, _next
    ld a, l
    cp 15
    jr nc, _next
_sideways:
    ld a, 1                         ; Left
    bit 7, e
    jr nz, _go
    ld a, 2
    jr _go
_next:
    ld de, T_SIZE
    add iy, de
    dec b
    jp nz, _torpedo
    xor a
    ret

; A = A without its sign.
absolute:
    or a
    ret p
    neg
    ret

; Fire if the other submarine should be in one of the eight directions.
rival_fires:
    ld a, (ix + O_LOAD)
    or a
    ret nz
    ld hl, S_AGE
    ld a, (rival_age)
    cp (hl)
    ret nc
    ld bc, (rival_place)
    call distance                   ; E, D = distance, L = 1: it is to the left, 2: above.
    cp RIVAL_RANGE
    ret nc
    cp RIVAL_MINIMUM
    ret c
    ; The object is this submarine, so the other one is on the other side.
    ld h, 0
    ld a, d
    cp 6
    jr c, _sideways
    ld h, 4                         ; Up
    bit 1, l
    jr z, _up
    ld h, 8
_up:
    ld a, e
    cp 7
    jr c, _aimed
    sub d
    call absolute
    cp 8
    ret nc
_sideways:
    ld a, 1                         ; Left
    bit 0, l
    jr z, _left
    inc a
_left:
    or h
    ld h, a
_aimed:
    push hl
    call _free
    pop hl
    ret nz
    ld a, (rival_input)
    and $F0
    or h
    ld (rival_input), a
    ld hl, rival_press
    set BTN_B, (hl)
    ; Whatever happens, this is no good place any more.
    ld a, RIVAL_FORGETS
    ld (rival_age), a
    jp any_goal
_free:
    ; Z if there is no rock between them in the direction H.  Steps of 8 pixels.
    ld a, d
    cp e
    jr nc, _larger
    ld a, e
_larger:
    rrca
    rrca
    rrca
    and $1F
    ld d, a
    ld e, h
    call position
_step:
    bit 0, e
    jr z, _not_left
    ld a, c
    sub 8
    ld c, a
_not_left:
    bit 1, e
    jr z, _not_right
    ld a, c
    add a, 8
    ld c, a
_not_right:
    bit 2, e
    jr z, _not_up
    ld a, b
    sub 8
    ld b, a
_not_up:
    bit 3, e
    jr z, _not_down
    ld a, b
    add a, 8
    ld b, a
_not_down:
    call tile_at
    ld a, (hl)
    inc a
    jr nz, _water
    inc a
    ret
_water:
    dec d
    jr nz, _step
    xor a
    ret

; Ping from time to time, and when the other engine is near, but not when it knows enough.
rival_pings:
    ld a, (ix + O_COOL)
    or a
    ret nz
    ld hl, (rival_wait)
    ld a, h
    or l
    jr z, _ping
    dec hl
    ld (rival_wait), hl
    ld a, (rival_age)
    cp 120
    ret c
    ; Not all the time, or it would be easy to find.
    ld a, h
    or a
    ret nz
    ld a, (objects + O_Y + 1)
    ld b, a
    ld a, (objects + O_X + 1)
    ld c, a
    call distance
    ld hl, S_HEARS
    cp (hl)
    ret nc
_ping:
    ld hl, rival_press
    set BTN_A, (hl)
    call ping_later
    jp any_goal

; Choose when it pings again.
ping_later:
    ld a, (S_PINGS)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    call random
    and 63
    call add_hl_a
    ld (rival_wait), hl
    ret
