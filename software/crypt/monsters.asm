; --- Monsters ----------------------------------------------------------------
;
; After every turn, plan_all decides what each monster does next, and writes it to T_INTENT, T_DIR
; and T_ARG.  show_plan shows it.  After the hero has moved, monsters_turn does exactly that, so
; nothing is decided there: first all of the damage at the same time, and then the moves.

; The order is the one of the sprites.
THING_HERO:         equ 1
THING_RAT:          equ 2
THING_BAT:          equ 3
THING_ARCHER:       equ 4
THING_SLIME:        equ 5
THING_BLOB:         equ 6
THING_TOAD:         equ 7
THING_BOAR:         equ 8
THING_GUARD:        equ 9           ; 10 is its picture without the shield.
THING_FUSE:         equ 11
THING_WITCH:        equ 12
THING_OGRE:         equ 13
THING_GHOST:        equ 14
THING_TOTEM:        equ 15
THING_NECRO:        equ 16
THING_BONES:        equ 17
THING_BARREL:       equ 18          ; From here on, they are not monsters,
THING_BOMB:         equ 19
THING_KING:         equ 20          ; except for this one, and its 3 other parts.

; What they do next.
INTENT_NONE:        equ 0
INTENT_MOVE:        equ 1           ; In direction T_DIR.
INTENT_KING_MOVE:   equ 2
INTENT_SUMMON:      equ 3           ; On square T_ARG.
INTENT_ATTACKS:     equ 4           ; From here on, something is hurt.
INTENT_HIT:         equ 4           ; The next square in direction T_DIR.
INTENT_SWEEP:       equ 5           ; That, and the two beside it.
INTENT_SIDES:       equ 6           ; All 4 sides.
INTENT_LEAP:        equ 7           ; Two squares away, and it lands there.
INTENT_SHOT:        equ 8           ; The first thing within T_ARG squares.
INTENT_CHARGE:      equ 9           ; The same, and it runs there.
INTENT_CAST:        equ 10          ; Square T_ARG, and its 4 corners.
INTENT_BLAST:       equ 11          ; Explodes.
INTENT_RAYS:        equ 12          ; Everything in the 4 directions from T_DIR on.
INTENT_RING:        equ 13          ; The last enemy: everything next to it,
INTENT_RAIN:        equ 14          ; a pattern on the whole floor, made from T_ARG.

WAKE_STEPS:         equ 11           ; Monsters wake up at this distance, or closer.
KING_HEALTH:        equ 9

; For every kind of thing: health, kinds of squares that it cannot enter, gold (BCD),
; and from which floor on it appears * 16 + how much of the budget of a floor it takes.
thing_data:
    db 1, SQUARE_PIT, $00, $F0                  ; Hero
    db 1, SQUARE_PIT, $02, $11
    db 1, SQUARE_WALL, $03, $11
    db 1, SQUARE_PIT, $05, $22
    db 1, SQUARE_PIT, $04, $22
    db 1, SQUARE_PIT, $01, $F0
    db 2, SQUARE_PIT, $06, $32
    db 2, SQUARE_PIT, $07, $32
    db 2, SQUARE_PIT, $08, $43
    db 1, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $05, $42
    db 1, SQUARE_PIT, $10, $53
    db 3, SQUARE_PIT, $12, $54
    db 1, SQUARE_EDGE, $08, $62
    db 2, SQUARE_PIT, $10, $63
    db 2, SQUARE_PIT, $15, $74
    db 1, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $00, $F0
    db KING_HEALTH, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $00, $F0
    db 1, SQUARE_PIT, $00, $F0

; A = health at the start, or first kind of square that the thing at IX cannot enter.  Changes
; HL.
thing_health:
    ld a, (ix + T_TYPE)
    call thing_row
    ld a, (hl)
    ret
thing_limit:
    ld a, (ix + T_TYPE)
    call thing_row
    inc hl
    ld a, (hl)
    ret
; A = gold for type A.
thing_gold:
    call thing_row
    inc hl
    inc hl
    ld a, (hl)
    ret
; HL = row of type A.
thing_row:
    add a, a
    add a, a
    ld hl, thing_data - 4
    jp add_hl_a

; --- What the monsters do ----------------------------------------------------

; Everything that was planned happens now.
monsters_turn:
    call hide_moves
    ld a, 1
    ld (resolving), a
    call build_harm
    call harm_waits
    jr z, _quiet
    call animate                    ; The hero, first.
    call do_harm
    ld a, (run_over)
    or a
    ret nz
_quiet:
    ld hl, spike_time
    ld a, (hl)
    inc a
    and SPIKE_TURNS - 1
    ld (hl), a
    call hide_plan
    ld hl, _move
    rst each_thing
    call animate
    ld hl, _drop
    rst each_thing
    jp remove_dead
_drop:
    ld a, (ix + T_TYPE)
    cp THING_BOAR                   ; The only one that runs into pits.
    ret nz
    jp fall
_move:
    ld a, (ix + T_INTENT)
    ld (ix + T_INTENT), INTENT_NONE
    ld b, 1
    cp INTENT_MOVE
    jr z, _step
    cp INTENT_KING_MOVE
    jp z, move_king
    cp INTENT_SUMMON
    jr z, _summon
    inc b
    cp INTENT_LEAP
    jr z, _step
    cp INTENT_CHARGE
    ret nz
    ; Run until something is in the way.
    ld b, (ix + T_ARG)
_run:
    push bc
    ld b, 1
    call _step
    pop bc
    djnz _run
    ret
; Go B squares at once, if the last one is free.
_step:
    ld l, (ix + T_SQUARE)
_next:
    ld a, (ix + T_DIR)
    rst next_square
    djnz _next
    ld e, l
    call thing_limit
    ld l, e
    ld b, a
    ld a, (ix + T_TYPE)
    cp THING_BOAR
    ld a, b
    jr nz, _limit
    ld a, SQUARE_WALL
_limit:
    rst is_free
    jp z, move_thing
    ret
_summon:
    ld c, (ix + T_ARG)
    ld l, c
    ld a, SQUARE_PIT
    rst is_free
    ret nz
    rst sound
    db SFX_WAKE
    push ix
    ld a, THING_BONES
    call new_thing
    pop ix
    ret

; NZ if there is any damage in HARM.
harm_waits:
    ld hl, HARM
    ld b, MAP_SQUARES
    xor a
_square:
    or (hl)
    inc l
    djnz _square
    or a
    ret

; --- Damage that is planned --------------------------------------------------

; Write all of the damage that the monsters and the spikes do in this turn to HARM.
build_harm:
    call clear_harm
    ld a, (spike_time)
    cp SPIKE_TURNS - 1
    call z, _spikes
    ld hl, _thing
    rst each_thing
    jp add_explosions
_spikes:
    ld hl, MAP
    ld c, 1
_square:
    ld a, (hl)
    dec a                           ; SQUARE_SPIKES
    jr nz, _no_spikes
    ; The feather protects the hero.
    ld a, (charms)
    and 1 << CHARM_FEATHER
    jr z, _hurts
    ld h, OCC / 256
    ld a, (hl)
    cp HERO & 255
    jr z, _no_spikes
_hurts:
    rst add_harm
_no_spikes:
    ld h, MAP / 256
    inc l
    jr nz, _square
    ret
_thing:
    ld a, (ix + T_INTENT)
    sub INTENT_ATTACKS
    ret c
    ld hl, _shapes
    add a, a
    rst add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    ld l, (ix + T_SQUARE)
    ld a, (ix + T_DIR)
    ld c, 1
    ret                             ; L = square, A = direction, C = 1
_shapes:
    dw _hit, _sweep, _sides, _leap, _shot, _shot, _cast, _blast, _rays, _ring, _rain

_leap:
    rst next_square
    ld a, (ix + T_DIR)
_hit:
    rst next_square
    jp add_harm
_sweep:
    ld c, 2
    rst next_square
    rst add_harm
    ; Beside it: up and down for left and right, and the other way round.
    ld a, (ix + T_DIR)
    xor 2
    push hl
    push af
    rst next_square
    rst add_harm
    pop af
    pop hl
    xor 1
    jr _hit
_sides:
    ld b, 4
    push hl
    call add_sides
    pop hl
    ld h, HARM / 256
    dec (hl)                        ; Not itself.
    ret
_cast:
    ld l, (ix + T_ARG)
    rst add_harm
    ld e, l
    ld b, 4
_corner:
    ld l, e
    ld a, b
    add a, 3                        ; The diagonals
    rst next_square
    rst add_harm
    djnz _corner
    ret
_blast:
    ld (ix + T_BOOM), 1
    ld a, SFX_BOOM
    call harm_sound
    jp add_blast
_shot:
    ld a, SFX_SHOT
    call harm_sound
    ld b, (ix + T_ARG)
    ld l, (ix + T_SQUARE)
_way:
    ld a, (ix + T_DIR)
    rst next_square
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    ret nc
    rst add_harm
    ld h, OCC / 256
    ld a, (hl)
    or a
    jr z, _goes_on
    ; Something is in the way.  But the hero can still go away while this is only shown.
    cp HERO & 255
    ret nz
    ld a, (resolving)
    or a
    ret nz
_goes_on:
    djnz _way
    ret
_rays:
    ld b, 4
    ld e, a
_ray:
    ld l, (ix + T_SQUARE)
_next:
    ld a, e
    rst next_square
    rst add_harm                    ; This does nothing on a wall, but returns no carry.
    jr c, _next
    inc e
    djnz _ray
    ret
_ring:
    ld de, king_ring
    ld b, 12
_part:
    ld a, (de)
    inc de
    add a, (ix + T_SQUARE)
    ld l, a
    rst add_harm
    djnz _part
    ret
_rain:
    ld l, 0
_drop:
    ; Not on the last enemy itself: its parts are the first things.
    ld h, OCC / 256
    ld a, (hl)
    sub FIRST & 255
    cp 4 * THING_SIZE
    jr c, _dry
    ; The squares where T_ARG and the number of the square have an even number of bits in common.
    ld a, l
    and (ix + T_ARG)
    call pe, go_add_harm
_dry:
    inc l
    jr nz, _drop
    ret

; The squares next to the last enemy.
king_ring:
    db -17, -16, -15, -14, -1, 2, 15, 18, 31, 32, 33, 34

; --- The plan on the screen --------------------------------------------------

; Show what every monster does next.
show_plan:
    call hide_plan
    xor a
    ld (resolving), a
    call build_harm
    ld hl, _thing
    rst each_thing
    ; Show the damage.
    ld hl, HARM
    ld b, MAP_SQUARES
_square:
    ld a, (hl)
    or a
    jr z, _next
    ld d, HARM_SHOWN / 256
    ld e, l
    ld (de), a
    ld d, REDRAW / 256
    ld (de), a
_next:
    inc l
    djnz _square
    ret
_thing:
    call flag_squares               ; For the sign.
    ld l, (ix + T_SQUARE)
    ld a, (ix + T_INTENT)
    cp INTENT_MOVE
    jr z, _move
    cp INTENT_LEAP
    jr z, _leap
    cp INTENT_KING_MOVE
    jr z, _king
    cp INTENT_SUMMON
    ret nz
    ld l, (ix + T_ARG)
    ld h, TAKEN / 256
    ld (hl), TAKEN_GRAVE
    jr _flag
_leap:
    ld a, (ix + T_DIR)
    rst next_square
_move:
    ld a, (ix + T_DIR)
    rst next_square
_mark:
    ld a, (ix + T_DIR)
    ld d, 0
    add a, bits
    ld e, a
    ld a, (de)
    ld h, MARKS / 256
    or (hl)
    ld (hl), a
_flag:
    ld h, REDRAW / 256
    ld (hl), 1
    ret
_king:
    call king_ahead
    push de
    call _mark
    pop de
    ld l, e
    jr _mark

; Remove the plan from the screen.
hide_plan:
    ld hl, HARM_SHOWN
    call clear_shown
; ... or only the arrows.
hide_moves:
    ld hl, MARKS
    call clear_shown
    ld hl, TAKEN
clear_shown:
    ld b, 0
_square:
    ld a, (hl)
    or a
    jr z, _next
    ld (hl), 0
    ld d, REDRAW / 256
    ld e, l
    ld (de), a
_next:
    inc l
    djnz _square
    ret

; --- Planning ----------------------------------------------------------------

plan_all:
    rst hero_square
    call flood
    ld hl, _plan
    jp each_thing
_plan:
    ld (ix + T_INTENT), INTENT_NONE
    ld (ix + T_SHIELD), 0
    ld a, (ix + T_SLEEP)
    or a
    jr z, _awake
    inc a
    jr z, _asleep
    dec (ix + T_SLEEP)
    ret
_asleep:
    ld l, (ix + T_SQUARE)
    ld h, STEPS / 256
    ld a, (hl)
    cp WAKE_STEPS + 1
    ret nc
    ld (ix + T_SLEEP), 0
    rst sound
    db SFX_WAKE
    ret
_awake:
    ld a, (ix + T_TYPE)
    add a, a
    ld hl, minds - 2
    rst add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    ret

minds:
    dw mind_none, mind_rat, mind_bat, mind_archer, mind_slime, mind_slime, mind_toad, mind_boar
    dw mind_guard, mind_none, mind_fuse, mind_witch, mind_ogre, mind_ghost, mind_totem, mind_necro
    dw mind_rat, mind_none, mind_bomb, mind_king, mind_none, mind_none, mind_none

; The rat and the bones walk to the hero, and hit it.
mind_rat:
    call beside_hero
    jr c, plan_hit
; Walk to the hero.
plan_walk:
    ld bc, $0400                    ; Directions 0 to 3
    ld e, STEP_WALK
; Go in the best direction from C to B - 1, see choose_step.
plan_step:
    call choose_step
    ret nc
    ld a, INTENT_MOVE
    jr plan
plan_hit:
    ld (ix + T_DIR), a
    ld a, INTENT_HIT
plan:
    ld (ix + T_INTENT), a
mind_none:
    ret

; The bat does the same, but only diagonally.
mind_bat:
    ld bc, $0804
    call hero_near
    jr c, plan_hit
    ld bc, $0804
    ld e, STEP_FLY
    jr plan_step

; The ghost does not care about walls.
mind_ghost:
    call beside_hero
    jr c, plan_hit
    ld bc, $0400
    ld e, STEP_FLY
    jr plan_step

; The archer shoots if it sees the hero, and then needs a turn.
mind_archer:
    call is_tired
    jp nz, flee
    call sees_hero
    jr nc, plan_walk
    ld (ix + T_PHASE), 1
    ld a, INTENT_SHOT
    jr plan

; The boar runs until something is in the way, and needs a turn as well.
mind_boar:
    call is_tired
    ret nz
    call sees_hero
    jr nc, plan_walk
    ld (ix + T_PHASE), 1
    ld a, INTENT_CHARGE
    jr plan

; Slimes do something in every second turn.
mind_slime:
    call is_second
    ret nz
    call beside_hero
    jr nc, plan_walk
    ld a, INTENT_SIDES
    jr plan

; The ogre as well.
mind_ogre:
    call is_second
    ret nz
    call beside_hero
    jr nc, plan_walk
    ld (ix + T_DIR), a
    ld a, INTENT_SWEEP
    jr plan

; The guard only lowers its shield to hit, and needs a turn to raise it again.
mind_guard:
    call is_tired
    ret nz
    call beside_hero
    jr c, _hit
    ld (ix + T_SHIELD), 1
    jp plan_walk
_hit:
    ld (ix + T_PHASE), 1
    jr plan_hit

; The bomb on legs comes close, and explodes.
mind_fuse:
    ld bc, $0800
    call hero_near
    jp nc, plan_walk
mind_bomb:
    ld a, INTENT_BLAST
    jp plan

; The toad leaps in every second turn, over everything.
mind_toad:
    call is_second
    ret nz
    ld bc, $0800
    ld e, STEP_LEAP
    call choose_step
    ret nc
    ld a, INTENT_LEAP
    jp plan

; The witch hits where the hero stands, from everywhere, and keeps away.
mind_witch:
    call is_tired
    jr nz, flee
    ld (ix + T_PHASE), 1
    rst hero_square
    ld (ix + T_ARG), l
    ld a, INTENT_CAST
    jp plan

; Go away from the hero, if it is close.
flee:
    ld l, (ix + T_SQUARE)
    ld h, STEPS / 256
    ld a, (hl)
    cp 4
    ret nc
    ld bc, $0400
    ld e, STEP_FLEE
    jp plan_step

; The necromancer raises something next to it in every 7th turn.
mind_necro:
    ld a, (ix + T_PHASE)
    or a
    jr z, _raise
    dec (ix + T_PHASE)
    jr flee
_raise:
    ld bc, $0400
    ld e, STEP_ANY
    call choose_step
    ret nc
    ld (ix + T_PHASE), 6
    ld (ix + T_ARG), l
    ld a, INTENT_SUMMON
    jp plan

; The totem: straight rays, nothing, diagonal rays, nothing.
mind_totem:
    call is_second
    ret nz
    ld a, (ix + T_DIR)
    xor 4
    ld (ix + T_DIR), a
    ld a, INTENT_RAYS
    jp plan

; NZ in the turn after an attack.
is_tired:
    ld a, (ix + T_PHASE)
    ld (ix + T_PHASE), 0
    or a
    ret

; NZ in every second turn.
is_second:
    ld a, (ix + T_PHASE)
    xor 1
    ld (ix + T_PHASE), a
    ret

; Carry, and direction A, if the hero is on the next square in direction C to B - 1.
beside_hero:
    ld bc, $0400
hero_near:
    rst hero_square
    ld e, l
_direction:
    ld l, (ix + T_SQUARE)
    ld a, c
    rst next_square
    ld a, l
    cp e
    jr z, _found
    inc c
    ld a, c
    cp b
    jr nz, _direction
    or a
    ret
_found:
    ld a, c
    scf
    ret

; Carry if the hero is in one of the 4 straight directions, with nothing in between.  T_DIR = the
; direction, and T_ARG = squares up to the next wall, or to something else behind the hero.
; Boars also stop in a pit.
sees_hero:
    ld c, 0
_direction:
    ld (ix + T_DIR), c
    ld l, (ix + T_SQUARE)
    ld b, 0                         ; Squares
    ld d, b                         ; 1 = the hero is on the way.
_next:
    ld a, c
    rst next_square
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    jr nc, _end
    inc b
    cp SQUARE_PIT
    jr nz, _no_pit
    ld a, (ix + T_TYPE)
    cp THING_BOAR
    jr z, _end
_no_pit:
    ld h, OCC / 256
    ld a, (hl)
    or a
    jr z, _next
    cp HERO & 255
    jr nz, _end
    ld d, 1
    jr _next
_end:
    ld (ix + T_ARG), b
    ld a, d
    or a
    scf
    ret nz
    inc c
    ld a, c
    cp 4
    jr c, _direction
    or a
    ret

; Choose the best of the directions C to B - 1 for the thing at IX.  Only free squares are
; possible, which nobody else wants to go to.  Returns carry, T_DIR and the square L if there
; is one, which is then taken.  E is one of these:
STEP_WALK:          equ 0           ; Closer to the hero, around walls.
STEP_FLY:           equ 1           ; Closer in a straight line.  The steps may also be worse.
STEP_LEAP:          equ 2           ; The same, 2 squares away.  The hero is also possible.
STEP_FLEE:          equ 3           ; Away from the hero.
STEP_ANY:           equ 4           ; Like STEP_FLY, for something that will not fly there.
choose_step:
    ld d, 255                       ; Best value
    ld a, e
    cp STEP_WALK
    call z, _own
    cp STEP_FLEE
    call z, _own
    ld (ix + T_DIR), 255            ; Nothing was found yet.
_direction:
    ld l, (ix + T_SQUARE)
    ld a, c
    rst next_square
    ld a, e
    cp STEP_LEAP
    jr nz, _near
    ld a, c
    rst next_square
    call hero_on
    ld a, 0
    jr z, _value
_near:
    push hl
    call thing_limit
    pop hl
    rst is_free
    jr nz, _worse
    ld h, TAKEN / 256
    ld a, (hl)
    or a
    jr nz, _worse
    call _rate
_value:
    cp d
    jr nc, _worse
    ld d, a
    ld (ix + T_DIR), c
    ld a, l
    ld (step_best), a
_worse:
    inc c
    ld a, c
    cp b
    jr nz, _direction
    ld a, (ix + T_DIR)
    inc a
    ret z                           ; No carry
    ld a, (step_best)
    ld l, a
    ld h, TAKEN / 256
    ld (hl), TAKEN_MOVE
    scf
    ret
; D = value of the square where it is now.
_own:
    ld l, (ix + T_SQUARE)
    call _rate
    ld d, a
    ld a, e
    ret
; A = value of square L, lower is better.  Equal squares are chosen by chance.
_rate:
    push bc
    ld a, e
    cp STEP_WALK
    jr z, _walk
    cp STEP_FLEE
    jr z, _flee
    call distance
    jr _double
_flee:
    ld h, STEPS / 256
    ld a, 100
    sub (hl)
    jr _double
_walk:
    ld h, STEPS / 256
    ld a, (hl)
_double:
    add a, a
    ld b, a
    ld h, a
    call random
    and 1
    or b
    pop bc
    ret

; Z if the hero is on square L.
hero_on:
    ld a, (HERO + T_SQUARE)
    cp l
    ret

; A = squares between square L and the hero, without diagonals.  Changes BC.
distance:
    ld a, (HERO + T_SQUARE)
distance_from:                      ; ... or between square L and A.
    ld b, a
    and $0F
    ld c, a
    ld a, l
    and $0F
    sub c
    jr nc, _right
    neg
_right:
    ld c, a
    ld a, b
    and $F0
    ld b, a
    ld a, l
    and $F0
    sub b
    jr nc, _below
    neg
_below:
    rrca
    rrca
    rrca
    rrca
    add a, c
    ret

; STEPS = steps from square L to every square that can be reached by walking.  A = number of these
; squares, and QUEUE contains them, with the one that is the farthest away at the end.
flood:
    push hl
    ld hl, STEPS
    ld a, 255
_clear:
    ld (hl), a
    inc l
    jr nz, _clear
    pop hl
    ld h, STEPS / 256
    ld (hl), 0
    ld de, QUEUE
    ld a, l
    ld (de), a
    ld c, 1                         ; End of the queue
_next:
    ld a, (de)
    inc e
    ld l, a
    ld h, STEPS / 256
    ld b, (hl)
    inc b
    dec l
    call _visit
    inc l
    inc l
    call _visit
    ld a, l
    add a, 15
    ld l, a
    call _visit
    ld a, l
    sub 32
    ld l, a
    call _visit
    ld a, e
    cp c
    jr nz, _next
    ret
_visit:
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_PIT
    ret nc
    ld h, STEPS / 256
    ld a, (hl)
    inc a
    ret nz                          ; Already known.
    ld (hl), b
    push de
    ld e, c
    ld a, l
    ld (de), a
    pop de
    inc c
    ret

; --- The last enemy ----------------------------------------------------------

; What it does, one after the other.  While it has less than half of its health, it does not
; rest.
KING_TURNS:         equ 8
king_plans:
    db INTENT_KING_MOVE, INTENT_RING, INTENT_NONE, INTENT_RAIN
    db INTENT_KING_MOVE, INTENT_RING, INTENT_SUMMON, INTENT_RAIN

mind_king:
    ld a, (ix + T_PHASE)
    inc a
    and KING_TURNS - 1
    ld (ix + T_PHASE), a
    ld hl, king_plans
    rst add_hl_a
    ld a, (hl)
    or a
    jr nz, _plan
    ld a, (ix + T_HEALTH)
    cp KING_HEALTH / 2 + 1
    ret nc
    ld a, INTENT_RING
_plan:
    ld (ix + T_INTENT), a
    cp INTENT_RAIN
    jr z, _rain
    cp INTENT_SUMMON
    jr z, _summon
    cp INTENT_KING_MOVE
    ret nz
    ; Go to the hero, first to the same rows, and then to the same columns.
    rst hero_square
    ld b, l
    ld a, (ix + T_SQUARE)
    ld c, a
    ld a, b
    and $F0
    ld d, a
    ld a, c
    and $F0
    ld e, 2                         ; Up
    cp d
    jr z, _columns
    jr nc, _go
    add a, 16
    inc e
    cp d
    jr nz, _go
_columns:
    ld a, b
    and $0F
    ld d, a
    ld a, c
    and $0F
    ld e, 0
    cp d
    jr z, _stay
    jr nc, _go
    inc a
    inc e
    cp d
    jr z, _stay
_go:
    ld (ix + T_DIR), e
    call king_ahead
    call _enter
    jr nz, _stay
    ld l, e
    call _enter
    ret z
_stay:
    ld (ix + T_INTENT), INTENT_NONE
    ret
_enter:
    ld a, SQUARE_PIT
    jp is_free
_rain:
    call random
    or 1                            ; So that there is always a free square beside the others.
    ld (ix + T_ARG), a
    ret
_summon:
    ld c, 2
    call random_square
    ld (ix + T_ARG), l
    ret

; L and E = the two squares in front of the last enemy, in direction T_DIR.
king_ahead:
    ld a, (ix + T_DIR)
    add a, a
    ld hl, _squares
    rst add_hl_a
    ld a, (hl)
    inc hl
    ld e, (hl)
    ld d, (ix + T_SQUARE)
    add a, d
    ld l, a
    ld a, e
    add a, d
    ld e, a
    ret
_squares:
    db -1, 15, 2, 18, -16, -15, 32, 33

; Move all 4 parts, if there still is room.  They follow each other in THINGS.
move_king:
    call king_ahead
    ld a, SQUARE_PIT
    rst is_free
    ret nz
    ld l, e
    ld a, SQUARE_PIT
    rst is_free
    ret nz
    ld a, (ix + T_DIR)
    ld c, a
    rst sound
    db SFX_PUSH
    push ix
    call _parts                     ; The parts clear the squares of each other,
    pop ix
    push ix
    ld b, 4
    ld de, THING_SIZE
_again:                             ; so write them again.
    ld l, (ix + T_SQUARE)
    ld h, OCC / 256
    ld a, ixl
    ld (hl), a
    add ix, de
    djnz _again
    pop ix
    ret
_parts:
    ld b, 4
_part:
    ld l, (ix + T_SQUARE)
    ld a, c
    rst next_square
    call move_thing
    ld de, THING_SIZE
    add ix, de
    djnz _part
    ret
