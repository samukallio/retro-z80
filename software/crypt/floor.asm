; --- Random floors -----------------------------------------------------------
;
; A floor is made from one of several patterns of walls, and made again if it is bad.  Only the
; part that can be reached from the start stays open.  Everything that blocks the way later
; on is only put where all other squares can still be reached without it.

FLOOR_LEAST:        equ 72          ; Open squares.
STAIRS_STEPS:       equ 11          ; The stairs are at least this far away from the start.
MONSTER_STEPS:      equ 7           ; The monsters as well.
MONSTERS_MOST:      equ 11

make_floor:
    ; Nothing but the hero.
    ld hl, FIRST
_things:
    ld (hl), 0
    inc l
    jr nz, _things
    ld ix, HERO
    ld (ix + T_TYPE), THING_HERO
    ld (ix + T_SLEEP), l
    ld (ix + T_INTENT), l
    ld (ix + T_DX), l
    ld (ix + T_DY), l
    ld hl, has_key
    ld (hl), 0
    ld hl, spike_time
    ld (hl), 0
    ; Keep the same hearts.
    ld hl, HARM
    ld de, HARM + 1
    ld bc, $04FF                    ; HARM to STEPS
    ld (hl), 0
    ldir
    ld a, (floor)
    cp FLOORS
    jp z, last_floor
_again:
    call empty_floor
    ld a, (floor)
    dec a
    jr z, _rooms                    ; The first one is easy to read.
    ld a, 4
    call random_below
    or a
    jr z, _pillars
    dec a
    jr z, _cave
_rooms:
    call make_rooms
    jr _made
_pillars:
    call make_pillars
    jr _made
_cave:
    call make_cave
_made:
    ; Start anywhere, and go as far as possible.
    call random
    ld l, a
    ld h, MAP / 256
    ld a, (hl)
    or a
    jr nz, _made
    ld a, l
    ld (start_square), a
    call flood
    ld a, c
    cp FLOOR_LEAST
    jr c, _again
    ld (floor_squares), a
    ld h, QUEUE / 256
    ld l, c
    dec l
    ld l, (hl)
    ld a, l
    ld (stairs_square), a
    ld h, STEPS / 256
    ld a, (hl)
    cp STAIRS_STEPS
    jr c, _again
    ; Close everything that cannot be reached.
    ld l, 0
_close:
    ld h, STEPS / 256
    ld a, (hl)
    inc a
    jr nz, _open
    ld h, MAP / 256
    ld a, (hl)
    or a
    jr nz, _open
    ld (hl), SQUARE_WALL
_open:
    inc l
    jr nz, _close
    ld a, (stairs_square)
    ld l, a
    ld h, MAP / 256
    ld (hl), SQUARE_STAIRS
    ld a, (start_square)
    ld (HERO + T_SQUARE), a
    ld ix, HERO
    call put_thing
    ; Pits and spikes.
    ld a, 5
    call random_below
    ld b, a
    inc b
_pit:
    call block_square
    djnz _pit
    ld a, (floor)
    dec a
    jr z, _no_spikes
    ld a, 6
    call random_below
    ld b, a
    inc b
_spike:
    ld c, 2
    call random_square
    ld h, MAP / 256
    ld (hl), SQUARE_SPIKES
    djnz _spike
_no_spikes:
    ; Barrels never block the way, because the hero can change places with them.
    call put_barrels
    ; The key is far from the start and from the stairs.
    ld de, 0                        ; D = best value, E = its square
    ld b, 12
_key:
    ld c, 3
    call random_square
    ld h, STEPS / 256
    ld c, (hl)
    push bc
    call stairs_distance
    pop bc
    cp c
    jr c, _smaller
    ld a, c
_smaller:
    cp d
    jr c, _worse
    ld d, a
    ld e, l
_worse:
    djnz _key
    ld d, ITEMS / 256
    ld a, ITEM_KEY
    ld (de), a
    call put_offers
    ; Gold, and sometimes a potion.
    ld b, 3
_coin:
    ld c, 2
    call random_square
    ld (hl), ITEM_COIN
    djnz _coin
    call random
    cp 160
    jr nc, _no_potion
    call random_square
    ld (hl), ITEM_POTION
_no_potion:
    ; Monsters: the new ones of this floor first.
    ld a, (floor)
    add a, a
    add a, a
    add a, 2
    ld (budget), a
    ld c, MONSTERS_MOST
    ld b, THING_BONES - THING_RAT
_new:
    ld a, b
    add a, THING_RAT - 1
    call thing_cost
    ld d, a
    ld a, (floor)
    cp d
    ld a, b
    call z, add_monster
    djnz _new
_monster:
    ld a, THING_BONES - THING_RAT
    call random_below
    inc a
    ld b, a
    add a, THING_RAT - 1
    call thing_cost
    ld d, a
    ld a, (floor)                   ; From its first floor on, for 5 floors.
    sub d
    cp 5
    ld a, b
    call c, add_monster
    ld a, (budget)
    or a
    ret z
    ld a, c
    or a
    jr nz, _monster
    ret

; A = first floor of monster A, and E = how much it takes of the budget.
thing_cost:
    call thing_row
    inc hl
    inc hl
    inc hl
    ld a, (hl)
    ld e, a
    and $0F
    ld d, a
    ld a, e
    ld e, d
    rrca
    rrca
    rrca
    rrca
    and $0F
    ret

; Add monster A (less THING_RAT, plus 1), which takes E of the budget.
; C = how many are still possible.
add_monster:
    add a, THING_RAT - 1
    ld d, a
    ld a, (budget)
    sub e
    jr nc, _enough
    xor a                           ; The last one may cost more.
_enough:
    ld (budget), a
    push bc
    ld a, d
    cp THING_TOTEM
    jr z, _totem
    ld c, MONSTER_STEPS
    call put_random
_sleeps:
    ld (ix + T_SLEEP), ASLEEP
_done:
    pop bc
    dec c
    ret
_totem:
    ; A totem cannot be moved out of the way, so it takes the place of a pit.
    ld hl, MAP
_search:
    ld a, (hl)
    cp SQUARE_PIT
    jr z, _found
    inc l
    jr nz, _search
    jr _done
_found:
    ld (hl), SQUARE_FLOOR
    ld c, l
    call put_there
    jr _sleeps

; Three barrels.
put_barrels:
    ld d, THING_BARREL
    ld b, 3
_barrel:
    push bc
    ld c, 2
    call put_random
    pop bc
    djnz _barrel
    ret

; Put thing D on a random square at least C steps away.  Keeps DE.
put_random:
    call random_square
    ld c, l
put_there:
    push de
    ld a, d
    call new_thing
    pop de
    ret

; Two items, of which the hero can take one.
put_offers:
    ld hl, offers
    ld b, 2
_offer:
    push hl
_choose:
    ld a, ITEM_KEY - ITEM_SPEAR
    call random_below
    add a, ITEM_SPEAR
    ld e, a
    call has_item
    jr z, _choose
    ld a, (offers)                  ; Not the same one twice.
    ld l, a
    ld h, ITEMS / 256
    ld a, b
    dec a
    jr nz, _first
    ld a, (hl)
    cp e
    jr z, _choose
_first:
    ld c, 5
    call random_square
    ld (hl), e
    ld a, l
    pop hl
    ld (hl), a
    inc hl
    djnz _offer
    ret

; Z if the hero has item E.
has_item:
    ld hl, weapon                   ; Followed by the tools.
    ld c, 4
_next:
    ld a, (hl)
    cp e
    ret z
    inc hl
    dec c
    jr nz, _next
    ld a, e
    sub ITEM_CHARMS + 1
    jr c, _no
    add a, bits
    ld l, a
    ld h, 0
    ld a, (charms)
    and (hl)
    jr z, _no
    xor a
    ret
_no:
    or 1
    ret

; L = random open square with nothing on it, at least C steps away from the start, and H = ITEMS
; / 256.  Keeps B, C, DE.
random_square:
    push bc
    ld b, 0
_next:
    djnz _try
    ld a, c                         ; There may be none.
    or a
    jr z, _try
    dec c
_try:
    call random
    ld l, a
    ld h, MAP / 256
    ld a, (hl)
    or a
    jr nz, _next
    ld h, OCC / 256
    ld a, (hl)
    or a
    jr nz, _next
    ld h, STEPS / 256
    ld a, (hl)
    cp c
    jr c, _next
    inc a
    jr z, _next
    ld h, ITEMS / 256
    ld a, (hl)
    or a
    jr nz, _next
    pop bc
    ret

; Make a pit, if everything else can still be reached without this square.  A = square, or 0.
; Keeps B.
block_square:
    push bc
    ld c, 2
    call random_square
    ld h, MAP / 256
    ld (hl), SQUARE_PIT
    push hl
    call _flood
    pop hl
    ld a, (floor_squares)
    dec a
    cp c
    ld a, c
    jr nz, _bad
    ld (floor_squares), a
    ld a, l
    pop bc
    ret
_bad:
    ld (hl), SQUARE_FLOOR
    call _flood
    pop bc
    xor a
    ret
_flood:
    ld a, (start_square)
    ld l, a
    jp flood

; A = distance of square L from the stairs.  Changes BC.
stairs_distance:
    ld a, (stairs_square)
    jp distance_from

; --- Patterns ----------------------------------------------------------------

; A floor without any walls inside.
empty_floor:
    ld hl, MAP
_square:
    ld (hl), SQUARE_EDGE
    ld a, l
    and 15
    jr z, _edge
    cp 15
    jr z, _edge
    ld a, l
    sub 16
    cp 11 * 16
    jr nc, _edge
    ld (hl), SQUARE_FLOOR
_edge:
    inc l
    jr nz, _square
    ld h, OCC / 256
    call _clear
    ld h, ITEMS / 256
_clear:
    ld (hl), 0
    inc l
    jr nz, _clear
    ret

; Four rooms with two doors in every wall, and a few more walls.
make_rooms:
    ld a, 5
    call random_below
    add a, 16 + 5
    ld l, a                         ; A column from the top to the bottom.
    push af
    ld de, 16
    ld b, 11
    call wall_line
    pop af
    and 15
    ld c, a                         ; Column
    dec a
    ld b, a                         ; The left part,
    call _row
    ld l, a
    push bc
    call _across
    pop bc
    call _row                       ; and the right one.
    add a, c
    ld l, a
    ld a, 14
    sub c
    ld b, a
    call _across
    ld b, 7
    jr scatter
_across:
    ld de, 1
    jr wall_line
; A = first square in one of the rows in the middle.
_row:
    ld a, 4
    call random_below
    add a, 4
    rlca
    rlca
    rlca
    rlca
    inc a
    ret

; Put B single walls anywhere.
scatter:
    call random
    ld l, a
    ld h, MAP / 256
    ld a, (hl)
    or a
    jr nz, scatter
    ld (hl), SQUARE_WALL
    djnz scatter
    ret

; A wall with B squares from L on, with DE to the next one, and two doors.
wall_line:
    ld h, MAP / 256
    push hl
    push bc
_wall:
    ld (hl), SQUARE_WALL
    add hl, de
    djnz _wall
    pop bc
    pop hl
    call _door
_door:
    push hl
    push bc
    ld a, b
    call random_below
    ld b, a
    inc b
    jr _enter
_next:
    add hl, de
_enter:
    djnz _next
    ld (hl), SQUARE_FLOOR
    pop bc
    pop hl
    ret

; Pillars with regular distances, and some of them are longer.
make_pillars:
    ld l, 2 * 16 + 2
_pillar:
    ld h, MAP / 256
    call random
    cp 50
    jr c, _none
    ld (hl), SQUARE_WALL
    cp 170
    jr c, _none
    and 3
    push hl
    rst next_square
    ld (hl), SQUARE_WALL
    pop hl
_none:
    ld a, l
    add a, 3
    ld l, a
    and 15
    cp 14
    jr c, _pillar
    ld a, l
    and $F0
    add a, 2 * 16 + 2
    ld l, a
    cp 11 * 16
    jr c, _pillar
    ret

; Random walls.  Then every square does what most of its neighbours do.
make_cave:
    ld b, 62
    call scatter
    ld l, 16
_square:
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_EDGE
    jr z, _skip
    ld bc, $0800                    ; C = walls
_near:
    push hl
    ld a, b
    dec a
    rst next_square
    ld a, (hl)
    or a
    jr z, _open
    inc c
_open:
    pop hl
    djnz _near
    ld a, c
    cp 5
    jr nc, _wall
    cp 3
    jr nc, _skip
    ld (hl), SQUARE_FLOOR
    jr _skip
_wall:
    ld (hl), SQUARE_WALL
_skip:
    inc l
    ld a, l
    cp 12 * 16
    jr c, _square
    ret

; The hall of the last enemy.
last_floor:
    call empty_floor
    ld hl, _pillars
    ld b, 12
_pillar:
    ld e, (hl)
    inc hl
    ld d, MAP / 256
    ld a, b
    cp 5
    ld a, SQUARE_WALL
    jr nc, _put
    dec a                           ; SQUARE_PIT
_put:
    ld (de), a
    djnz _pillar
    ld a, 11 * 16 + 7
    ld (HERO + T_SQUARE), a
    ld (start_square), a
    ld ix, HERO
    call put_thing
    rst hero_square
    call flood
    ld b, 4
    ld c, 2 * 16 + 7
    ld a, THING_KING
_part:
    push af
    push bc
    call new_thing
    pop bc
    ld a, b
    ld hl, _parts - 1
    rst add_hl_a
    ld a, (hl)
    add a, c
    ld c, a
    pop af
    inc a
    djnz _part
    ld a, KING_TURNS - 1
    ld (FIRST + T_PHASE), a
    call put_barrels                ; Something to fight it with.
    ld c, 3
    call random_square
    ld (hl), ITEM_POTION
    ret
_parts:
    db 0, 16, -15, 16                  ; From the last one to the first one.
_pillars:
    db $33, $3C, $43, $4C, $83, $8C, $93, $9C
    db $61, $6E, $62, $6D
