; --- Computer opponents ------------------------------------------------------
;
; They press buttons like a player, and see the other fencer a few ticks late.  What they do is a
; plan: a short list of buttons.  Their habits are chances, in units of 1/256.

O_LAG:              equ 0           ; Ticks until he sees something.
O_DISTANCE:         equ 1           ; He likes this distance,
O_SWAY:             equ 2           ; and up to this much more.
O_ATTACK:           equ 3           ; Chance of an attack per tick, when he is near enough.
O_PARRY:            equ 4           ; What he does when he sees an attack: parry,
O_RETREAT:          equ 5           ; step back,
O_STOP:             equ 6           ; or attack too.  The rest is nothing.
O_FEINT:            equ 7           ; How he attacks: with a feint,
O_CHANGE:           equ 8           ; or a change of the line.
O_LOW:              equ 9           ; Chance of the low line.
O_PUNISH:           equ 10          ; Chance per tick of an attack after a mistake of the other one.
O_RIPOSTE:          equ 11          ; Chance per tick after a good parry.
O_LEARN:            equ 12          ; Chance of choosing the line that the other one parries less.
O_SIZE:             equ 13

MANY_THRUSTS:       equ 2           ; From here on, he does something about it
MOST_THRUSTS:       equ 5
THRUST_FAR:         equ 128         ; if the distance is between these.
THRUST_NEAR:        equ 102
THRUST_CHANCE:      equ 24          ; At least

; Parts of a plan: ticks, buttons.  0 = end.  AI_FLIP changes the line.
plan_attack:
    db 21, 1 << K_A, 2, 0, 0
plan_advance:
    db 9, (1 << K_A) | (1 << K_FORWARD), 13, 1 << K_A, 2, 0, 0
plan_far:
    db 9, 1 << K_FORWARD, 9, (1 << K_A) | (1 << K_FORWARD), 13, 1 << K_A, 2, 0, 0
plan_feint:
    db 5, 1 << K_A, 10, 0, 21, (1 << K_A) | (1 << K_LOW), 2, 0, 0
plan_feint_same:
    db 5, 1 << K_A, 16, 0, 21, 1 << K_A, 2, 0, 0
plan_change:
    db 11, 1 << K_A, 11, (1 << K_A) | (1 << K_LOW), 2, 0, 0
plan_bait:
    ; An attack that only waits for the answer
    db 5, 1 << K_A, 8, 1 << K_BACK, 3, 1 << K_B, 4, 0, 0
plan_parry:
    db 3, 1 << K_B, 9, 0, 0
plan_late_parry:
    db 4, 0, 3, 1 << K_B, 8, 0, 0
plan_back_parry:
    db 5, 1 << K_BACK, 3, (1 << K_B) | (1 << K_BACK), 8, 1 << K_BACK, 0
plan_retreat:
    db 20, 1 << K_BACK, 0
plan_stop:
    db 6, 1 << K_A, 6, 0, 0
plan_hop:
    db 9, 1 << K_FORWARD, 10, 1 << K_BACK, 0

; Forget everything, but not what he has learned.
ai_start:
    xor a
    ld (ai1 + AI_LEFT), a
    ld (ai2 + AI_LEFT), a
    ld (ai1 + AI_WAIT), a
    ld (ai2 + AI_WAIT), a
    ld (ai1 + AI_SEEN), a
    ld (ai2 + AI_SEEN), a
    ld (ai1 + AI_ARM_OUT), a
    ld (ai2 + AI_ARM_OUT), a
    ret

; Choose the buttons of the fencer 1 or 2, in F_KEYS.
ai_first:
    ld ix, ai1
    ld iy, fencer1
    ld bc, H_SIZE
    jr ai_tick
ai_second:
    ld ix, ai2
    ld iy, fencer2
    ld bc, 0
; IX = his AI_*, IY = his F_*, BC = offset of the other one in an entry of HISTORY.
ai_tick:
    ; What does he see?
    ld l, (ix + AI_DATA)
    ld h, (ix + AI_DATA + 1)
    ld a, (duel_time)
    sub (hl)
    call find_history
    add hl, bc
    ld bc, H_STATE
    add hl, bc
    ld a, (hl)
    ld (view_state), a
    inc hl
    ld a, (hl)
    ld (view_time), a

    call watch_parries
    call watch_thrusts
    ; After a good parry, there is something better to do.
    ld a, (iy + F_ARM)
    cp RIPOSTE
    jr nz, _not_yet
    ld a, (ix + AI_SOFT)
    cp 2
    jr nz, _not_yet
    ld (ix + AI_SOFT), 0
    ld (ix + AI_LEFT), 0
_not_yet:
    ; Is there a new attack?
    ld a, (view_state)
    and 7
    cp ATTACK
    jr nz, _no_attack
    ld a, (ix + AI_SEEN)
    or a
    jr nz, _seen
    ld a, (ix + AI_LEFT)
    or a
    jr z, _free
    ld a, (ix + AI_SOFT)
    dec a
    jr z, _free
    dec a
    jr z, _seen
    ld a, (iy + F_ARM)
    or a
    jr nz, _seen                    ; His own attack has begun.
_free:
    ; It is only interesting if it can hit soon.
    ld a, 140
    call nearer
    jr nc, _seen
    ld (ix + AI_SEEN), 1
    call react
    jr _seen
_no_attack:
    ld (ix + AI_SEEN), 0
_seen:
    ld a, (ix + AI_LEFT)
    or a
    call z, choose_plan
; Go on with the plan, or walk if there is none.
    ld a, (ix + AI_LEFT)
    or a
    jr z, ai_walk
    dec (ix + AI_LEFT)
    jr nz, _keys
    ; The next part
    ld l, (ix + AI_NEXT)
    ld h, (ix + AI_NEXT + 1)
    ld c, (ix + AI_KEYS)
    ld a, (hl)
    ld (ix + AI_LEFT), a
    or a
    jr z, _last
    inc hl
    ld a, (hl)
    ld (ix + AI_KEYS), a
    inc hl
    ld (ix + AI_NEXT), l
    ld (ix + AI_NEXT + 1), h
_last:
    ld a, c
    jr _press
_keys:
    ld a, (ix + AI_KEYS)
_press:
    xor (ix + AI_FLIP)
    ld (iy + F_KEYS), a
    ret

; Start the plan at HL.  A = 1 if he can give it up, 2 for a parry, and AI_FLIP must be right.
start_plan:
    ld (ix + AI_SOFT), a
    ld a, (hl)
    inc hl
    ld (ix + AI_LEFT), a
    ld a, (hl)
    inc hl
    ld (ix + AI_KEYS), a
    ld (ix + AI_NEXT), l
    ld (ix + AI_NEXT + 1), h
    ret

; Carry if the distance is less than A.  Players judge that well, so he sees it without a delay.
nearer:
    ld e, a
    ld d, 0
    ld hl, (duel_distance)
    or a
    sbc hl, de
    ret

; A = habit number A.  Keeps BC.
habit:
    ld l, (ix + AI_DATA)
    ld h, (ix + AI_DATA + 1)
    call add_hl_a
    ld a, (hl)
    ret

; Carry with the chance number A.  Keeps BC.
chance:
    call habit
; Carry with the chance A.
maybe:
    push bc
    ld c, a
    push bc
    call random
    pop bc
    cp c
    pop bc
    ret

; Keep the distance that he likes, with a small change now and then.
ai_walk:
    ld a, (iy + F_ARM)
    cp RIPOSTE
    ld c, 0
    jr z, _walk
    dec (ix + AI_WAIT)
    jp p, _same
    call random
    and 31
    add a, 12
    ld (ix + AI_WAIT), a
    ld l, (ix + AI_DATA)
    ld h, (ix + AI_DATA + 1)
    inc hl
    ld b, (hl)
    inc hl
    ld c, (hl)
    push bc
    call random
    pop bc
    ld e, a
    ; A * C / 256
    xor a
    ld d, 8
_multiply:
    srl e
    jr nc, _zero
    add a, c
_zero:
    rra
    dec d
    jr nz, _multiply
    add a, b
    ; Nearer and nearer if nothing happens
    ld hl, duel_age
    sub (hl)
    ld (ix + AI_WANT), a
_same:
    ld c, 0
    ld a, (ix + AI_WANT)
    add a, 6
    call nearer
    jr nc, _forward
    ld a, (ix + AI_WANT)
    sub 5
    call nearer
    jr nc, _walk
    ld c, 1 << K_BACK
    jr _walk
_forward:
    ld c, 1 << K_FORWARD
_walk:
    ; Which line does he cover?  The one of the last plan.
    ld a, (ix + AI_FLIP)
    or c
    ld (iy + F_KEYS), a
    ret

; What does he do about an attack?
react:
    ; The line that he sees
    ld a, (view_state)
    and 8
    rrca
    ld (ix + AI_FLIP), a            ; 1 << K_LOW
    call random
    ld b, a
    ld l, (ix + AI_DATA)
    ld h, (ix + AI_DATA + 1)
    ld de, O_PARRY
    add hl, de
    ld a, b
    sub (hl)
    jr c, _parry
    inc hl
    sub (hl)
    jr c, _retreat
    inc hl
    sub (hl)
    ret nc
    ld hl, plan_stop
    xor a
    jp start_plan
_retreat:
    ; Nobody runs away from short thrusts for ever.
    ld a, (ix + AI_THRUSTS)
    cp MANY_THRUSTS
    ret nc
    ld hl, plan_retreat
    ld a, 1
    jp start_plan
_parry:
    ; From far away, there is more time.
    ld hl, plan_late_parry
    ld a, b
    rra
    jr c, _plan
    ld a, 125
    push hl
    call nearer
    pop hl
    ld hl, plan_parry
    jr c, _plan
    ld hl, plan_back_parry
_plan:
    ld a, 2                         ; Until it works
    jp start_plan

; A new plan, if there is a reason for one.
choose_plan:
    ld a, (iy + F_ARM)
    cp RIPOSTE
    jr nz, _no_riposte
    ld a, O_RIPOSTE
    call chance
    ret nc
    call choose_line
    jp _attack
_no_riposte:
    or a
    ret nz
    ; Has the other one made a mistake?
    ld a, 154
    call nearer
    ret nc
    ld a, (view_state)
    ld b, a
    and $30
    cp 16 * BACK
    jp z, _mistake
    cp 16 * RISE
    jp z, _mistake
    cp 16 * LUNGE
    jr nz, _no_lunge
    ld a, (view_time)
    cp COMMIT + 9
    jp nc, _mistake                 ; It was too short.
_no_lunge:
    ld a, b
    and 7
    cp PARRY
    jr nz, _no_mistake
    ld a, (view_time)
    cp 4
    jp nc, _mistake
_no_mistake:
    ; The other one thrusts again and again.  A lunge reaches further, so he does not wait until the
    ; other one is near, and steps back if he is.
    ld a, (ix + AI_THRUSTS)
    cp MANY_THRUSTS
    jr c, _no_thrusts
    ld a, THRUST_FAR
    call nearer
    jr nc, _no_thrusts
    ld a, O_LEARN
    call habit
    srl a
    srl a
    add a, THRUST_CHANCE
    push bc
    call maybe
    pop bc
    jr nc, _no_thrusts
    ld a, THRUST_NEAR
    call nearer
    jp c, back_away
    call choose_line
    jp _attack
_no_thrusts:
    ; Not into an attack
    ld a, b
    and 7
    cp ATTACK
    ret z
    ld a, O_ATTACK
    call chance
    ret nc
    call choose_line
    ld a, O_FEINT
    call chance
    jr nc, _no_feint
    ld hl, plan_feint
    call random
    rra
    jr c, _hard
    ld hl, plan_feint_same
    rra
    jr c, _hard
    ld hl, plan_hop
    rra
    jr c, _hard
    ld hl, plan_bait
_hard:
    ; He can give up a feint.
    ld a, 1
    jp start_plan
_no_feint:
    ld a, O_CHANGE
    call chance
    ld hl, plan_change
    jr c, _go
_attack:
    ld a, 122
    call nearer
    ld hl, plan_attack
    jr c, _go
    ld a, 134
    call nearer
    ld hl, plan_advance
    jr c, _go
    ld hl, plan_far
_go:
    xor a
    jp start_plan
_mistake:
    ld a, O_PUNISH
    call chance
    ret nc
    call choose_line
    jr _attack

back_away:
    ld hl, plan_retreat
    ld a, 1
    jp start_plan

; Choose the line of an attack.
choose_line:
    ld a, O_LEARN
    call chance
    jr nc, _random
    ld a, (ix + AI_BIAS)
    or a
    jr z, _random
    ; The other one parries low more often: attack high.
    rlca
    jr c, _low
    jr _high
_random:
    ld a, O_LOW
    call chance
    jr c, _low
_high:
    ld (ix + AI_FLIP), 0
    ret
_low:
    ld (ix + AI_FLIP), 1 << K_LOW
    ret

; Count in which line the other one parries.
watch_parries:
    ld a, (view_state)
    ld b, a
    and 7
    cp PARRY
    jr z, _parry
    ld (ix + AI_PARRIED), 0
    ret
_parry:
    ld a, (ix + AI_PARRIED)
    or a
    ret nz
    ld (ix + AI_PARRIED), 1
    bit 3, b
    ld a, (ix + AI_BIAS)
    jr z, _was_high
    cp 4
    ret z
    inc (ix + AI_BIAS)
    ret
_was_high:
    cp -4
    ret z
    dec (ix + AI_BIAS)
    ret

; Count short attacks: the arm goes out and back without a lunge.  A lunge takes one off again.
watch_thrusts:
    ld a, (view_state)
    ld b, a
    and 7
    cp ATTACK
    ld a, (ix + AI_ARM_OUT)
    jr z, _out
    ld (ix + AI_ARM_OUT), 0
    dec a
    ret nz
    ld a, (ix + AI_THRUSTS)
    cp MOST_THRUSTS
    ret z
    inc (ix + AI_THRUSTS)
    ret
_out:
    cp 2
    ret z
    ld (ix + AI_ARM_OUT), 1
    ld a, b
    and $30
    cp 16 * LUNGE
    ret nz
    ld (ix + AI_ARM_OUT), 2
    ld a, (ix + AI_THRUSTS)
    or a
    ret z
    dec (ix + AI_THRUSTS)
    ret
