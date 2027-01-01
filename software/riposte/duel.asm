; --- Duel --------------------------------------------------------------------
;
; The rules, without anything that is drawn.  Duel_tick runs 50 times per second.  The legs and the
; arm of a fencer are two machines of their own, so he can parry while he steps back, for example.
;
; Every fencer measures his place from his own end of the piste, so that both look the same.

WIDTH:              equ 470         ; Of the piste
START:              equ 150         ; Places of the hips at the start
EDGE:               equ 18          ; The rear foot leaves the piste.
NEAREST:            equ 88          ; They cannot walk closer than this,
TOUCHING:           equ 62          ; or lunge closer than this.
FARTHEST:           equ 174         ; So that both are in the picture

; Legs.  F_STEP goes from 0 to STEP_TICKS during a step forward, and the other way for a step back.
WALK:               equ 0
LUNGE:              equ 1
BACK:               equ 2           ; Back on guard after a lunge,
RISE:               equ 3           ; or forward.
STEP_TICKS:         equ 12
STEP_LENGTH:        equ 16
LUNGE_HOLD:         equ 17          ; The lunge ends.
LUNGE_LENGTH:       equ 26
BACK_TICKS:         equ 24
BACK_READY:         equ 18          ; From here on, he can lunge again.
RECOVERED:          equ 14          ; Until here, the arm stays out.
RISE_RECOVERED:     equ RISE_TICKS - 4     ; The same on the way forward
RISE_TICKS:         equ 28
LUNGE_TICKS:        equ 11
RISE_LENGTH:        equ 40

; Arm
REST:               equ 0
ATTACK:             equ 1           ; Attack
RETURN:             equ 2
PARRY:              equ 3
BEATEN:             equ 4           ; His attack was parried.
RIPOSTE:            equ 5           ; He has parried, and his next attack is faster.
DANGER:             equ 5           ; From here on, the blade can hit.
COMMIT:             equ 9           ; Lunge, or end of a feint.
CHANGE_LAST:        equ 4           ; Last tick of a lunge for a change of the line.
RETURN_TICKS:       equ 6
RETURN_READY:       equ 3
PARRY_LAST:         equ 12          ; It works until here.
PARRY_TICKS:        equ 26
PARRY_REACH:        equ 24          ; His blade is this far in front of his hip.
BEATEN_TICKS:       equ 30
BEATEN_READY:       equ 8
RIPOSTE_TICKS:      equ 30
RIPOSTE_START:      equ 4
BUFFER:             equ 6           ; Ticks for which a button waits.
DOUBLE_TICKS:       equ 3           ; A second hit still counts.
PRIORITY_TICKS:     equ 5           ; If both hit, this much earlier gets the point.

; F_KIND
KIND_LUNGE:         equ 0
KIND_THRUST:        equ 1
KIND_RIPOSTE:       equ 2
KIND_STOP:          equ 3

; What has happened: duel_event
EVENT_STEP:         equ 1
EVENT_OUT:          equ 2
EVENT_LUNGE:        equ 3
EVENT_PARRY:        equ 4
EVENT_BEAT:         equ 5           ; A parry that works

; Start a new point.
duel_start:
    ld hl, fencer1
    ld b, 2 * F_SIZE
    xor a
_clear:
    ld (hl), a
    inc hl
    djnz _clear
    ld (duel_result), a
    ld (duel_late), a
    ld (duel_age), a
    ld hl, START
    ld (fencer1 + F_P), hl
    ld (fencer2 + F_P), hl
    ld ix, fencer1
    call find_pose
    ld ix, fencer2
    call find_pose
    call find_distance
    ; Nothing else has happened before.
    ld b, HISTORY_TICKS
_fill:
    push bc
    call remember
    pop bc
    djnz _fill
    ret

; The one who has hit stays as he is, so that his blade still ends where it has hit.  The other one
; stays too, except while his own attack can still hit.  Not zero if IX stays.
stays:
    ld a, (ix + F_HIT)
    or a
    ret nz
    ld a, (iy + F_HIT)
    or a
    ret z
    ld a, (ix + F_ARM)
    sub ATTACK
    ret nz
    ; He attacks.  While he steps back, this is over, too: he would pull away from the blade.
    ld a, (ix + F_LEGS)
    or a                            ; WALK
    jr nz, _goes_on
    ld a, (ix + F_STEP)
    or a
    ret z
    bit 7, (ix + F_DIR)
    ret
_goes_on:
    xor a
    ret
move_unless_hit:
    call stays
    jp z, move_fencer
    inc (ix + F_TIME)
    ret
pose_unless_hit:
    call stays
    jp z, find_pose
    ret

; One tick.  Duel_result is set when the point is over: 1 or 2 = who gets it, 3 = double hit, and
; bit 7 = the other one has left the piste, bit 6 = both have hit, but he has attacked first.
duel_tick:
    xor a
    ld (duel_event), a
    ld ix, fencer1
    ld iy, fencer2
    call move_unless_hit
    ld ix, fencer2
    ld iy, fencer1
    call move_unless_hit
    call find_distance
    ; Are they too close together?
    or a
    ld de, NEAREST
    sbc hl, de
    jr nc, _apart
    ld ix, fencer1
    call _push
    ld ix, fencer2
    call _push
    call find_distance
_apart:
    ; Too far apart after a lunge: he comes back on guard a little further to the front.
    ld hl, (duel_distance)
    ld de, FARTHEST + 2
    or a
    sbc hl, de
    jr c, _near
    jr z, _near
    ld ix, fencer1
    ld a, (ix + F_LEGS)
    cp BACK
    jr z, _pull
    ld ix, fencer2
_pull:
    ld e, (ix + F_P)
    ld d, (ix + F_P + 1)
    add hl, de
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    call find_distance
_near:
    ld ix, fencer1
    ld iy, fencer2
    call pose_unless_hit
    ld ix, fencer2
    ld iy, fencer1
    call pose_unless_hit
    ; Parries, before hits
    ld ix, fencer1
    ld iy, fencer2
    call check_parry
    ld ix, fencer2
    ld iy, fencer1
    call check_parry
    ld ix, fencer1
    ld iy, fencer2
    call check_hit
    ld ix, fencer2
    ld iy, fencer1
    call check_hit
    call remember
    ; After the first hit, wait for the other one.
    ld a, (fencer1 + F_HIT)
    ld b, a
    ld a, (fencer2 + F_HIT)
    add a, a
    or b
    jr z, _nobody
    cp 3
    jr z, _both
    ld hl, duel_late
    ld b, a
    ld a, (hl)
    inc (hl)
    cp DOUBLE_TICKS
    ret c
    ld a, b
_over:
    ld (duel_result), a
    ret
_both:
    ; Who has attacked first?
    ld a, (fencer1 + F_BEGAN)
    ld b, a
    ld a, (fencer2 + F_BEGAN)
    sub b                           ; Positive = the first one
    ld b, $41
    jp p, _difference
    neg
    inc b
_difference:
    cp PRIORITY_TICKS
    ld a, b
    jr nc, _over
    ld a, 3
    jr _over
_nobody:
    ; Has somebody left the piste?
    ld hl, (fencer1 + F_PLACE)
    call _inside
    ld a, $82
    jr c, _over
    ld hl, (fencer2 + F_PLACE)
    call _inside
    ld a, $81
    jr c, _over
    ret
_inside:
    bit 7, h
    scf
    ret nz
    ld de, EDGE
    or a
    sbc hl, de
    ret
; Move him back, but not off the piste.
_push:
    ld a, (ix + F_LEGS)
    cp LUNGE
    ret z
    cp BACK
    ret z
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    ld de, EDGE + 2
    or a
    sbc hl, de
    ret c
    add hl, de
    dec hl
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    ret

; HL and duel_distance = pixels between their hips.
find_distance:
    ld ix, fencer1
    call find_place
    ld ix, fencer2
    call find_place
    ld de, (fencer1 + F_PLACE)
    add hl, de
    ex de, hl
    ld hl, WIDTH
    or a
    sbc hl, de
    ld (duel_distance), hl
    ret
find_place:
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    ld e, (ix + F_OFF)
    ld d, 0
    add hl, de
    ld (ix + F_PLACE), l
    ld (ix + F_PLACE + 1), h
    ret

; Legs and arm of the fencer IX against IY.
move_fencer:
    ; Remember buttons for a moment.
    bit K_A, (ix + F_NEW)
    jr z, _a
    ld (ix + F_WANT_A), BUFFER
_a:
    bit K_B, (ix + F_NEW)
    jr z, _b
    ld (ix + F_WANT_B), BUFFER
_b:
    ld a, (ix + F_WANT_A)
    or a
    jr z, _a2
    dec (ix + F_WANT_A)
_a2:
    ld a, (ix + F_WANT_B)
    or a
    jr z, _b2
    dec (ix + F_WANT_B)
_b2:
    call move_arm
    ; Fall through.

move_legs:
    ld a, (ix + F_LEGS)
    or a
    jp z, walk
    inc (ix + F_STEP)
    ld c, (ix + F_STEP)
    dec a
    jr z, _lunge
    dec a
    jr z, _back
    ; Forward from the lunge: the front foot stays where it is.
    ld a, c
    cp RISE_TICKS
    jr z, _risen
    ld hl, rise_offsets
    jr _set
_risen:
    ld de, RISE_LENGTH
_stand:
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    add hl, de
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    xor a
    ld (ix + F_LEGS), a
    ld (ix + F_STEP), a
    ld (ix + F_OFF), a
    ret
_back:
    ld a, c
    cp BACK_TICKS
    ld de, 0
    jr z, _stand
    ld hl, back_offsets
    jr _set
_lunge:
    ld a, (ix + F_ARM)
    cp BEATEN
    jr z, _leave
    ld a, c
    cp LUNGE_HOLD
    jr z, _leave
    ld a, c
    cp LUNGE_TICKS
    ret nc
    ; Do not run into the other one.
    ld hl, (duel_distance)
    ld de, TOUCHING
    or a
    sbc hl, de
    ret c
    ld hl, lunge_offsets
_set:
    call add_hl_a
    ld a, (hl)
    ld (ix + F_OFF), a
    ret
_leave:
    ld (ix + F_STEP), 0
    ld (ix + F_LEGS), BACK
    ld a, (ix + F_OFF)
    cp LUNGE_LENGTH
    ret nz
    bit K_FORWARD, (ix + F_KEYS)
    ret z
    ld a, (ix + F_ARM)
    cp BEATEN
    ret z
    ld (ix + F_LEGS), RISE
    ret

lunge_offsets:
    db 2, 4, 6, 9, 11, 14, 17, 20, 22, 24, LUNGE_LENGTH
back_offsets:
    db 26, 26, 25, 24, 23, 22, 21, 20, 19, 17, 15, 14, 13, 12, 11, 10, 9, 7, 6, 5, 4, 3, 2, 1

rise_offsets:
    db 26, 26, 27, 27, 28, 28, 29, 29, 30, 30, 31, 31, 32, 32, 33, 33, 34, 34, 35, 35, 36, 36, 37, 37, 38, 38, 39, 39

; Steps
WALK_KEYS:          equ (1 << K_FORWARD) | (1 << K_BACK)
walk:
    ; B = wanted direction
    ld b, 0
    ld a, (ix + F_KEYS)
    and WALK_KEYS
    jr z, _wanted
    cp 3
    jr z, _wanted
    ld b, 1
    rra
    jr c, _wanted
    ld b, -1
_wanted:
    ld a, (ix + F_STEP)
    or a
    jr nz, _moving
    ; A new step
    ld a, b
    or a
    ret z
    ld (ix + F_DIR), a
    dec a
    jr z, _first
    ; Back: he starts at the end of a step forward from the place behind him.
    ld hl, (duel_distance)
    ld de, FARTHEST
    or a
    sbc hl, de
    ret nc
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    ld de, -STEP_LENGTH
    add hl, de
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    ld (ix + F_STEP), STEP_TICKS
_first:
    ld a, EVENT_STEP
    call duel_sound
_moving:
    ld a, b
    or a
    jr z, _same
    ld (ix + F_DIR), a
_same:
    ld a, (ix + F_DIR)
    dec a
    jr nz, _go
    ; Forward: is there space?
    ld hl, (duel_distance)
    ld de, NEAREST + 2
    or a
    sbc hl, de
    jr nc, _go
    ld a, b
    or a
    ret nz                          ; He waits in the middle of the step,
    ld a, (ix + F_STEP)
    or a
    ret z
    ld (ix + F_DIR), -1             ; or goes back.
    jr _step
_go:
    bit 7, (ix + F_DIR)
    jr z, _step
    ; Back: not out of the picture
    ld hl, (duel_distance)
    ld de, FARTHEST
    or a
    sbc hl, de
    ret nc
_step:
    ld a, (ix + F_STEP)
    add a, (ix + F_DIR)
    ld (ix + F_STEP), a
    cp STEP_TICKS
    jr nz, _offset
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    ld de, STEP_LENGTH
    add hl, de
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    xor a
    ld (ix + F_STEP), a
_offset:
    ld hl, step_offsets
    jr _set_offset
_set_offset:
    call add_hl_a
    ld a, (hl)
    ld (ix + F_OFF), a
    ret

step_offsets:
    db 0, 1, 3, 4, 5, 7, 8, 9, 11, 12, 13, 15

; The arm
move_arm:
    inc (ix + F_TIME)
    jr nz, _time
    dec (ix + F_TIME)
_time:
    ld a, (ix + F_CHANGE)
    or a
    jr z, _steady
    dec (ix + F_CHANGE)
_steady:
    ; C = line that he wants, D = time
    ld c, 0
    bit K_LOW, (ix + F_KEYS)
    jr z, _line
    inc c
_line:
    ld d, (ix + F_TIME)
    ld a, (ix + F_ARM)
    or a
    jp z, _rest
    dec a
    jr z, _out
    dec a
    jr z, _return
    dec a
    jr z, _parry
    dec a
    jr z, _beaten
    ; After a good parry
    ld a, d
    cp RIPOSTE_TICKS
    jr nc, _to_rest
    jp _ready
_parry:
    ld a, d
    cp PARRY_TICKS
    ret c
_to_rest:
    xor a
_state:
    ld (ix + F_ARM), a
    ld (ix + F_TIME), 0
    ret
_beaten:
    ld a, d
    cp BEATEN_TICKS
    jr nc, _to_rest
    cp BEATEN_READY
    ret c
    jr _maybe_parry
_return:
    ; After a lunge, he cannot do anything until he is nearly back on guard.
    ld a, (ix + F_LEGS)
    or a
    jr z, _returning
    cp RISE
    ld a, (ix + F_STEP)
    jr nz, _backward
    cp RISE_RECOVERED
    jr nc, _returning
_backward:
    cp RECOVERED
    jr nc, _recovered
    ld (ix + F_TIME), 0
    ret
_recovered:
    ; Forward takes longer.
    ld a, (ix + F_LEGS)
    cp RISE
    jr nz, _returning
    ld (ix + F_TIME), 0
    ret
_returning:
    call _follow
    ld a, d
    cp RETURN_TICKS
    jr nc, _to_rest
    cp RETURN_READY
    jp nc, _ready
_maybe_parry:
    ld a, (ix + F_WANT_B)
    or a
    ret z
    jp _to_parry

_out:
    ; The line can change until the lunge has begun.
    ld a, (ix + F_LEGS)
    cp LUNGE
    jr nz, _early
    ld a, (ix + F_STEP)
    cp CHANGE_LAST + 1
    ret nc
    jr _may_change
_early:
    ; The lunge is over.
    or a
    jr z, _may_change
    ld a, d
    cp COMMIT + 1
    jr nc, _in
_may_change:
    ld a, c
    cp (ix + F_LINE)
    jr z, _same_line
    ld (ix + F_LINE), c
    ld (ix + F_CHANGE), 4
_same_line:
    ld a, (ix + F_LEGS)
    cp LUNGE
    ret z
    ; He can still change his mind, and parry.
    ld a, (ix + F_WANT_B)
    or a
    jr nz, _to_parry
    ld a, d
    cp COMMIT
    ret c
    ; Lunge now?
    bit K_A, (ix + F_KEYS)
    jr z, _in
    ld a, (ix + F_LEGS)
    or a
    jr z, _commit
    cp BACK
    jr nz, _in
    ld a, (ix + F_STEP)
    cp BACK_READY
    jr nc, _commit
_in:
    ld a, RETURN
    jp _state
_commit:
    ; The lunge starts from where he is.
    ld e, (ix + F_OFF)
    ld d, 0
    ld l, (ix + F_P)
    ld h, (ix + F_P + 1)
    add hl, de
    ld (ix + F_P), l
    ld (ix + F_P + 1), h
    ld (ix + F_OFF), d
    ld (ix + F_LEGS), LUNGE
    ld (ix + F_STEP), -1
    ld a, (ix + F_KIND)
    cp KIND_THRUST
    jr nz, _kind
    ld (ix + F_KIND), KIND_LUNGE
_kind:
    ld a, EVENT_LUNGE
    jp duel_sound

_rest:
    ld (ix + F_LINE), c
    call _follow
_ready:
    ; B before A
    ld a, (ix + F_WANT_B)
    or a
    jr z, _attack
_to_parry:
    ld (ix + F_WANT_B), 0
    ld (ix + F_LINE), c
    ld (ix + F_URGENT), 1
    ld a, EVENT_PARRY
    call duel_sound
    ld a, PARRY
    jp _state
_attack:
    ld a, (ix + F_WANT_A)
    or a
    ret z
    ld (ix + F_WANT_A), 0
    ld (ix + F_LINE), c
    ld (ix + F_URGENT), 1
    ld (ix + F_CHANGE), 0
    ; What kind of attack is it?
    ld b, KIND_RIPOSTE
    ld a, (ix + F_ARM)
    cp RIPOSTE
    ld a, RIPOSTE_START
    jr z, _begin
    ld b, KIND_THRUST
    ld a, (iy + F_ARM)
    cp ATTACK
    ld a, 0
    jr nz, _begin
    ld b, KIND_STOP
_begin:
    ld (ix + F_KIND), b
    ld (ix + F_TIME), a
    ld (ix + F_ARM), ATTACK
    ld b, a
    ld a, (duel_time)
    sub b
    ld (ix + F_BEGAN), a
    ld a, EVENT_OUT
    jp duel_sound

; On guard, the blade moves to the line.
_follow:
    ld a, c
    add a, a
    add a, a
    cp (ix + F_GUARD)
    ret z
    jr c, _up
    inc (ix + F_GUARD)
    ret
_up:
    dec (ix + F_GUARD)
    ret

; Remember event A if it is more important than the last one.
duel_sound:
    push hl
    ld hl, duel_event
    cp (hl)
    jr c, _done
    ld (hl), a
_done:
    pop hl
    ret

; The pictures of the fencer IX, and where his blade and his body are in them.
find_pose:
    ; Legs
    ld a, (ix + F_LEGS)
    ld c, (ix + F_STEP)
    ld b, 0
    or a
    ld hl, walk_pictures
    jr z, _feet
    dec a
    ld hl, lunge_pictures
    jr z, _feet
    ld hl, back_pictures
_feet:
    add hl, bc
    ld a, (hl)
    ld (ix + F_FEET), a
    ; Arm
    ld a, (ix + F_ARM)
    ld c, (ix + F_TIME)
    or a
    jr nz, _1
    ld a, (ix + F_GUARD)            ; BODY_HIGH to BODY_LOW
    jr _body
_1:
    dec a
    jr nz, _2
    ld a, (ix + F_CHANGE)
    or a
    ld a, BODY_OUT_CHANGE
    jr nz, _body
    ld a, (ix + F_LEGS)
    cp LUNGE
    ld hl, out_pictures
    jr nz, _with_line
    ld c, (ix + F_STEP)
    ld hl, lunge_bodies
    jr _with_line
_2:
    dec a
    ld hl, return_pictures
    jr z, _with_line
    dec a
    ld hl, parry_pictures
    jr z, _with_line
    dec a
    ld hl, beaten_pictures
    jr z, _with_line
    ld hl, riposte_pictures
_with_line:
    add hl, bc
    bit 0, (ix + F_LINE)
    jr z, _high
    ld c, PICTURES
    add hl, bc
_high:
    ld a, (hl)
_body:
    ld (ix + F_BODY), a
; Read the measures in the headers of these pictures.
measure_pose:
    ld a, (ix + F_FEET)
    ld hl, legs
    call find_picture
    ld b, (hl)
    ld (ix + F_HIP), b
    inc hl
    inc hl
    inc hl
    ld a, (hl)
    ld (ix + F_THIGH), a
    ld a, (ix + F_BODY)
    ld hl, bodies
    call find_picture
    inc hl
    inc hl
    ld a, (hl)
    ld (ix + F_HEAD), a
    inc hl
    ld a, (hl)
    ld (ix + F_CHEST), a
    inc hl
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld a, d
    add a, (hl)
    ld (ix + F_TIP), a
    inc hl
    ld a, e
    add a, (hl)
    add a, b
    ld (ix + F_TIP_Y), a
    ret

PICTURES:           equ 32          ; From a table for the high line to the one for the low line.

; HISTORY remembers the last HISTORY_TICKS ticks, for both fencers:
H_PLACE:            equ 0
H_FEET:             equ 2
H_BODY:             equ 3
H_STATE:            equ 4           ; F_ARM, and 8 * F_LINE, and 16 * F_LEGS.
H_TIME:             equ 5           ; F_TIME
H_SIZE:             equ 6
HISTORY_TICKS:      equ 64
AGE_LAST:           equ 28

; HL = entry for tick A.  Keeps BC.
find_history:
    and HISTORY_TICKS - 1
    ld l, a
    ld h, 0
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    add hl, hl                      ; * 12
    ld de, HISTORY
    add hl, de
    ret

remember:
    ld hl, duel_time
    inc (hl)
    ld a, (hl)
    and 31
    jr nz, _same
    ld a, (duel_age)
    cp AGE_LAST
    jr z, _same
    inc a
    ld (duel_age), a
_same:
    ld a, (hl)
    call find_history
    ld ix, fencer1
    call _one
    ld ix, fencer2
_one:
    ld a, (ix + F_PLACE)
    ld (hl), a
    inc hl
    ld a, (ix + F_PLACE + 1)
    ld (hl), a
    inc hl
    ld a, (ix + F_FEET)
    ld (hl), a
    inc hl
    ld a, (ix + F_BODY)
    ld (hl), a
    inc hl
    ld a, (ix + F_LEGS)
    add a, a
    add a, (ix + F_LINE)
    add a, a
    add a, a
    add a, a
    or (ix + F_ARM)
    ld (hl), a
    inc hl
    ld a, (ix + F_TIME)
    ld (hl), a
    inc hl
    ret

; Zero if the blade of IX cannot hit now.
is_dangerous:
    ld a, (ix + F_ARM)
    cp ATTACK
    jr nz, _no
    ld a, (ix + F_TIME)
    cp DANGER
    jr c, _no
    or a
    ret
_no:
    xor a
    ret

; Does IY parry the attack of IX?
check_parry:
    call is_dangerous
    ret z
    ld a, (ix + F_HIT)
    or a
    ret nz
    ld a, (iy + F_ARM)
    cp PARRY
    ret nz
    ld a, (iy + F_TIME)
    cp PARRY_LAST + 1
    ret nc
    ld a, (ix + F_LINE)
    cp (iy + F_LINE)
    ret nz
    ld b, PARRY_REACH
    call reaches
    ret c
    ld (ix + F_ARM), BEATEN
    ld (ix + F_TIME), 0
    ld (ix + F_CHANGE), 0
    ld (ix + F_URGENT), 1
    ld (ix + F_WANT_A), 0
    ld (ix + F_WANT_B), 0
    ld (iy + F_ARM), RIPOSTE
    ld (iy + F_TIME), 0
    ld a, EVENT_BEAT
    jp duel_sound

; Carry if the tip of IX does not reach B pixels in front of the hip of IY.
reaches:
    ld a, (ix + F_TIP)
    add a, b
    ld e, a
    ld d, 0
    jr nc, _add
    inc d
_add:
    ld hl, (duel_distance)
    or a
    ex de, hl
    sbc hl, de
    ret

; Does IX hit IY?
check_hit:
    call is_dangerous
    ret z
    ld a, (ix + F_HIT)
    or a
    ret nz
    ; What is at the height of the tip?
    ld a, (ix + F_TIP_Y)
    sub (iy + F_HIP)
    ld b, (iy + F_THIGH)
    jp m, _target
    jr z, _target
    ld b, (iy + F_CHEST)
    cp 30
    jr c, _target
    ld b, (iy + F_HEAD)
_target:
    ld (ix + F_TARGET), b
    dec b
    dec b
    dec b
    call reaches
    ret c
    ld (ix + F_HIT), 1
    ld (ix + F_URGENT), 1
    ret
