; --- The run -----------------------------------------------------------------

FLOORS:             equ 12          ; The king is on the last one, and another boss on every 4th one.
HEARTS_LIMIT:       equ 11          ; There is no room for more.

OVER_DEAD:          equ 1
OVER_WON:           equ 2
OVER_LEFT:          equ 3

; The numbers of the items, in the order of their pictures.  0 = none.
ITEM_SWORD:         equ 1
ITEM_SPEAR:         equ 2
ITEM_AXE:           equ 3
ITEM_HAMMER:        equ 4
ITEM_RAPIER:        equ 5
ITEM_TOOLS:         equ 6           ; From here on,
ITEM_CHARMS:        equ 15          ; and up to here.
ITEM_KEY:           equ 24
ITEM_POTION:        equ 25
ITEM_COIN:          equ 26
ITEM_MERCHANT:      equ 27          ; Only on walls, like the signs with his prices that follow.

; Bits in charms.  The first charm is only used once.
CHARM_SHIELD:       equ 0
CHARM_BOOTS:        equ 1
CHARM_THORNS:       equ 2
CHARM_FEATHER:      equ 3
CHARM_FANG:         equ 4
CHARM_POUCH:        equ 5
CHARM_PURSE:        equ 6
CHARM_CLOAK:        equ 7

FANG_KILLS:         equ 4
FROST_TURNS:        equ 3
BLAST_HARM:         equ 2
SPIKE_TURNS:        equ 4
GUST_SQUARES:       equ 3
FLAME_SQUARES:      equ 3
BOSS_GOLD:          equ $50         ; BCD

MOVE_STEPS:         equ 2           ; Of 2 frames.
FLASH_FRAMES:       equ 3
HOLD_FRAMES:        equ 10          ; Until a held button moves on.

; Play from the first floor to the end.  The result is in run_over.
play_run:
    ld hl, RUN_VARS
    ld b, RUN_VARS_END - RUN_VARS
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    call hero_row
    ld de, hearts_most
    ld bc, 5
    ldir
    ld a, (hl)
    ld (charms), a
    ld a, (hearts_most)
    ld (HERO + T_HEALTH), a
_floor:
    ; The merchant comes after a boss, and then the next floor.
    ld hl, shop
    ld a, (floor)
    or a
    jr z, _deeper
    and 3
    jr nz, _deeper
    ld a, (hl)
    xor 1
    ld (hl), a
    jr nz, _enter
_deeper:
    ld hl, floor
    inc (hl)
_enter:
    ld a, (floor)
    dec a
    rrca
    rrca
    and 3
    ld (region), a
    inc a                           ; Queen, dragon, king.
    cp 3
    jr c, _boss
    xor a
_boss:
    ld (boss), a
    call refill_tools
    call make_floor
    call draw_panel
    call start_message
    call redraw_all
    call start_music
    xor a
    ld (queued), a
_turn:
    call hero_turn
    ld a, (run_over)
    or a
    jr nz, _over
    ; The stairs, if they are open.
    ld a, (has_key)
    or a
    jr z, _stay
    ld hl, stairs_square
    ld a, (HERO + T_SQUARE)
    cp (hl)
    jr nz, _stay
    call animate
    rst sound
    db SFX_STAIRS
    jr _floor
_stay:
    ld a, (kills)
    or a
    jr z, _monsters
    ld a, (charms)
    bit CHARM_BOOTS, a
    jr z, _monsters
    call show_plan                  ; Nobody else moves.
    jr _next
_monsters:
    call monsters_turn
    ld a, (run_over)
    or a
    jr nz, _over
    call plan_all
    call show_plan
_next:
    call draw_panel
    jr _turn
_over:
    call draw_panel
    ld b, 30
    jp wait_frames

; What the heroes start with: hearts, weapon, 3 tools, charms.
hero_data:
    db 5, ITEM_SWORD, ITEM_TOOLS, 0, 0, 1 << CHARM_SHIELD
    db 4, ITEM_SPEAR, ITEM_TOOLS, ITEM_TOOLS + 2, 0, 0
    db 4, ITEM_RAPIER, ITEM_TOOLS + 1, ITEM_TOOLS + 5, 0, 1 << CHARM_PURSE
    db 3, ITEM_SWORD, ITEM_TOOLS + 4, ITEM_TOOLS + 3, ITEM_TOOLS + 6, 1 << CHARM_POUCH
HEROES:             equ 4

; HL = row of the chosen hero.
hero_row:
    ld a, (hero_kind)
    ld l, a
    add a, a
    add a, l
    add a, a
    ld hl, hero_data
    jp add_hl_a

; --- Waiting for the player --------------------------------------------------

; The player's turn.  Returns after something that takes a turn.
hero_turn:
    xor a
    ld (waited), a
    ld (kills), a
    ld (hold_time), a
_frame:
    ld a, 1
    ld (ready), a
    call show_frame
    call idle
    xor a
    ld (ready), a
    ld a, (queued)
    ld c, a
    and BUTTONS_MOVE
    ld b, a                         ; New directions
    bit BTN_START, c
    jp nz, _pause
    bit BTN_SELECT, c
    jp nz, _select
    ld a, (input_state)
    bit BTN_A, a
    jr nz, _aim
    ld hl, aim
    ld a, (hl)
    ld (hl), 0
    or a
    jr nz, _released
    bit BTN_A, c                    ; Pressed for a short time.
    jr nz, _tap
    ld a, b
    or a
    jr nz, _move
    bit BTN_B, c
    jr nz, _wait
    ; A held direction goes on walking, as long as nothing is awake.
    ld a, (input_state)
    and BUTTONS_MOVE
    ld b, a
    jr z, _frame
    ld hl, hold_time
    inc (hl)
    ld a, (hl)
    cp HOLD_FRAMES - MOVE_STEPS * 2
    jr c, _frame
    call any_awake
    jr nz, _frame
_move:
    call _direction
    call hero_move
    jr _acted
_aim:
    ; A is held: a direction uses the tool.
    ld a, (aim)
    or a
    jr nz, _aimed
    inc a
    ld (aim), a
    xor a
    ld (tool_used), a
    ld (queued), a
    push bc
    call tool_message
    pop bc
_aimed:
    ld a, b
    or a
    jr z, _frame
    ld a, 1
    ld (tool_used), a
    call _direction
    call use_tool
    jr _acted
_released:
    call clear_message
    ld a, (tool_used)
    or a
    jr nz, _again
_tap:
    call take_item
_again:
    or a                            ; No carry
    jr _acted
_wait:
    ld a, 1
    ld (waited), a
    rst sound
    db SFX_STEP
    call clear_message
    scf
; Carry is set if the turn is over.
_acted:
    ld a, 0
    ld (queued), a
    jp nc, _frame
    ret
_select:
    call next_tool
    jr _again
_pause:
    call pause
    ld a, (run_over)
    or a
    ret nz
    jr _again
; A = first direction in B.
_direction:
    ld a, -1
_bit:
    inc a
    srl b
    jr nc, _bit
    ld (action_dir), a
    ret

; Things that go on while nobody moves.
idle:
    ld a, (blink)
    and 15
    ret nz
    call draw_hearts
    ld a, (blink)
    and 16
    ret nz
    ld hl, bob
    ld a, (hl)
    xor 1
    ld (hl), a
    ld hl, _redraw
    jp each_thing
_redraw:
    ld a, (ix + T_SLEEP)
    or a
    ret nz
    jp flag_squares

; NZ if a monster is awake.  Keeps B.
any_awake:
    ld hl, _awake
    jp each_thing_or
_awake:
    ld a, ixl
    cp FIRST & 255                  ; Not the hero.
    ret c
    ld a, (ix + T_SLEEP)
    inc a                           ; ASLEEP becomes 0.
    ret z
    ld a, (ix + T_TYPE)
    call is_monster
    ret nc
    inc c
    ret

; --- Squares and things ------------------------------------------------------

; The rest of next_square.
go_next_square:
    add a, e
    ld e, a
    ld d, 0
    ld a, (de)
    add a, l
    ld l, a
    pop de
    ret

; IX = thing on square L, and NZ if there is one.  Keeps L.
thing_at:
    ld h, OCC / 256
    ld a, (hl)
    or a
    ret z
    ld ixh, THINGS / 256
    ld ixl, a
    ret

; Z if nothing stands on square L, and someone who stops at A can enter it.
go_is_free:
    ld h, MAP / 256
    dec a
    cp (hl)
    jr c, _no
    ld h, OCC / 256
    ld a, (hl)
    or a
    ret
_no:
    or 1
    ret

; A = first kind of square that the hero cannot enter.
hero_limit:
    ld a, (charms)
    and 1 << CHARM_FEATHER
    ld a, SQUARE_PIT
    ret z
    inc a
    ret

; Make thing A on square C.  Carry is set if there is no room for it.  Changes everything but BC.
new_thing:
    ld h, a
    ld ix, HERO
    ld de, THING_SIZE
_search:
    add ix, de
    ld a, ixh
    cp THINGS / 256
    scf
    ret nz
    ld a, (ix + T_TYPE)
    or a
    jr nz, _search
    ld (ix + T_TYPE), h
    push ix
    pop hl
    ld a, THING_SIZE - 1
_clear:
    inc l
    ld (hl), 0
    dec a
    jr nz, _clear
    ld (ix + T_SQUARE), c
    call thing_health
    ld (ix + T_HEALTH), a
; Put the thing at IX on its square.  Carry is not set.
put_thing:
    ld a, (ix + T_SQUARE)
    ld l, a
    and $F0
    ld (ix + T_Y), a
    ld a, l
    add a, a
    add a, a
    add a, a
    add a, a
    ld (ix + T_X), a
    ld h, OCC / 256
    ld a, ixl
    ld (hl), a
    ld h, REDRAW / 256
    ld (hl), 1
    or a
    ret

; The thing at IX goes to square L, which animate shows.  Keeps BC.
move_thing:
    ld h, OCC / 256
    ld e, (ix + T_SQUARE)
    ld d, h
    xor a
    ld (de), a
    ld a, ixl
    ld (hl), a
    ld (ix + T_SQUARE), l
; The distance from the position on the screen to square L, for animate.
aim_thing:
    ld a, (ix + T_X)
    rrca
    ld e, a
    ld a, l
    and $0F
    add a, a
    add a, a
    add a, a
    sub e
    ld (ix + T_DX), a
    ld a, (ix + T_Y)
    rrca
    ld e, a
    ld a, l
    and $F0
    rrca
    sub e
    ld (ix + T_DY), a
    ret

; Show everything that has moved.  Keeps IX.
animate:
    push ix
    call _animate
    pop ix
    ret
_animate:
    ld hl, _moves
    call each_thing_or
    ret z
    ld b, MOVE_STEPS
_frame:
    push bc
    ld hl, step_thing
    rst each_thing
    call show_frame
    call present
    pop bc
    djnz _frame
    ld hl, stop_thing
    jp each_thing
_moves:
    ld a, (ix + T_DX)
    or (ix + T_DY)
    or c
    ld c, a
    ret

step_thing:
    ld a, (ix + T_DX)
    or (ix + T_DY)
    ret z
    call flag_squares
    ld a, (ix + T_X)
    add a, (ix + T_DX)
    ld (ix + T_X), a
    ld a, (ix + T_Y)
    add a, (ix + T_DY)
    ld (ix + T_Y), a
    jp flag_squares
stop_thing:
    ld a, (ix + T_DX)
    or (ix + T_DY)
    ret z
    ld (ix + T_DX), 0
    ld (ix + T_DY), 0
    jp flag_squares

; C = results of the routine at HL for all things, which adds them.  Z if it is 0.
each_thing_or:
    ld c, 0
    rst each_thing
    ld a, c
    or a
    ret

; Remove the thing at IX.
remove_thing:
    call flag_squares
    ld l, (ix + T_SQUARE)
    ld h, OCC / 256
    xor a
    ld (hl), a
    ld (ix + T_TYPE), a
    ret

; --- Harm --------------------------------------------------------------------
;
; Everything that hurts first adds its damage to HARM, for every square that it hits.  The same
; code does this to show what will happen, and when it happens.

clear_harm:
    ld hl, HARM
    xor a
_clear:
    ld (hl), a
    inc l
    jr nz, _clear
    ld h, HOT / 256
_cold:
    ld (hl), a
    inc l
    jr nz, _cold
    ld hl, _unused
    jp each_thing
_unused:
    ld (ix + T_BOOM), 0
    ret

; Add C to the damage on square L, unless it is a wall.  Keeps everything except for AF and H.
; Carry is set if it is no wall.
go_add_harm:
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    ret nc
    ld h, HARM / 256
    ld a, (hl)
    add a, c
    ld (hl), a
    scf
    ret

; The same for flames, which also set fire to grass.  The cloak protects the hero.
add_flame:
    ld h, HOT / 256
    ld (hl), 1
    ld a, (charms)
    and 1 << CHARM_CLOAK
    jr z, go_add_harm
    ld h, OCC / 256
    ld a, (hl)
    cp HERO & 255
    jr nz, go_add_harm
    scf
    ret

; Damage on square L and all 8 around it, and grass burns.
add_blast:
    ld b, 8
    ld h, HOT / 256
    ld (hl), 1
_hot:
    push hl
    ld a, b
    dec a
    rst next_square
    ld (hl), 1
    pop hl
    djnz _hot
    ld c, BLAST_HARM
add_around:
    ld b, 8
add_sides:                          ; ... or only in the first B directions.
    rst add_harm
_direction:
    ld e, l
    ld a, b
    dec a
    rst next_square
    rst add_harm
    ld l, e
    djnz _direction
    ret

; Damage of 1 on all 8 squares around the hero.
add_around_hero:
    rst hero_square
    push hl
    ld c, 1
    call add_around
    pop hl
    ld h, HARM / 256
    ld (hl), 0
    ret

; Everything explosive that is hurt explodes as well.
add_explosions:
    ld hl, _explode
    call each_thing_or
    jr nz, add_explosions
    ret
_explode:
    ld a, (ix + T_TYPE)
    cp THING_FUSE
    jr z, _can
    cp THING_BARREL
    jr z, _can
    cp THING_BOMB
    ret nz
_can:
    ld a, (ix + T_BOOM)
    or a
    ret nz
    ld l, (ix + T_SQUARE)
    ld h, HARM / 256
    ld a, (hl)
    or a
    ret z
    ld (ix + T_BOOM), 1
    call add_blast
    ld a, SFX_BOOM
    call harm_sound
    ld c, 1
    ret

; Sounds only when it happens, not when it is shown.
harm_sound:
    ld h, a
    ld a, (resolving)
    or a
    ret z
    ld a, h
    jp play_sfx

; Show the damage in HARM, and do it.  Keeps nothing.
do_harm:
    ld a, 1
    ld (resolving), a
    call add_explosions
    call flash_harm
    ret z
    call light_grass
    xor a
    ld (hurt_total), a
    ld (king_harm), a
    ld hl, hurt_thing
    rst each_thing
    ; The thorns hurt everything next to the hero, if it was hurt.
    ld a, (hurt_total)
    or a
    jr z, _dead
    ld a, (charms)
    bit CHARM_THORNS, a
    jr z, _dead
    xor a
    ld (king_harm), a
    call clear_harm
    call add_around_hero
    ld hl, hurt_thing
    rst each_thing
_dead:
    ld a, (HERO + T_HEALTH)
    or a
    jr nz, _alive
    ld a, OVER_DEAD
    ld (run_over), a
_alive:
    ; fall through to remove_dead
; Remove everything without health.
remove_dead:
    ld hl, _check
    jp each_thing
_check:
    ld a, (ix + T_HEALTH)
    or a
    ret nz
    ld a, (ix + T_TYPE)
    cp THING_HERO
    ret z
    cp THING_KING
    jp z, boss_dies
    push af
    call remove_thing
    pop af
    push af
    cp THING_PRIEST                 ; Nobody is protected by it any more.
    call z, show_protected
    pop af
    cp THING_BARREL
    ret nc                          ; Not a monster.
    push af
    ld hl, kills
    inc (hl)
    call thing_gold
    call add_gold
    rst sound
    db SFX_KILL
    call fang
    pop af
    cp THING_SLIME
    ret nz
    ; A slime becomes two small ones.  The first one may take the place of the slime in THINGS.
    ld a, (ix + T_SQUARE)
    ld iyl, a
    ld c, 2
    ld b, 4
_split:
    ld a, iyl
    ld l, a
    ld a, b
    dec a
    rst next_square
    ld a, SQUARE_PIT
    rst is_free
    jr nz, _next
    push ix
    push bc
    ld c, l
    ld a, THING_BLOB
    call new_thing
    pop bc
    pop ix
    dec c
    ret z
_next:
    djnz _split
    ret

; The boss at IX has no health.  The last one ends the run, and the others leave gold, one heart, and
; open stairs.
boss_dies:
    rst sound
    db SFX_ROAR
    ld a, (floor)
    cp FLOORS
    ld a, OVER_WON
    jr nz, _opens
    ld (run_over), a
    ret
_opens:
    push ix
    ld b, 4
_part:
    push bc
    call remove_thing
    pop bc
    ld de, THING_SIZE
    add ix, de
    djnz _part
    pop ix
    ld a, BOSS_GOLD
    call add_gold
    call heal
    jp open_stairs

; The hot squares of the damage that just happened set fire to the grass there.  It hurts from the
; next turn on.
light_grass:
    ld l, 0
_square:
    ld h, HOT / 256
    ld a, (hl)
    or a
    call nz, light_square
    inc l
    jr nz, _square
    ret
; Set fire to square L, if it is grass.  Keeps L and BC.
light_square:
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_GRASS
    ret nz
    ld h, FIRE / 256
    ld a, (hl)
    or a
    ret nz
    ld (hl), 2
    ld h, REDRAW / 256
    ld (hl), 1
    ld a, 1
    ld (burning), a
    ret

; The grass that burns is gone at the end of a turn, and the fire goes on to the grass beside it.
burn_grass:
    ld hl, burning
    ld a, (hl)
    or a
    ret z
    ld (hl), 0
    ld hl, FIRE
_square:
    ld a, (hl)
    dec a
    call z, _burns
    inc l
    jr nz, _square
_fresh:
    ld a, (hl)
    or a
    jr z, _next
    ld (hl), 1
    ld a, 1
    ld (burning), a
_next:
    inc l
    jr nz, _fresh
    ret
_burns:
    ld (hl), a
    ld h, MAP / 256
    ld (hl), SQUARE_FLOOR
    ld h, REDRAW / 256
    ld (hl), 1
    ld b, 4
_beside:
    push hl
    ld a, b
    dec a
    rst next_square
    call light_square
    pop hl
    djnz _beside
    ld h, FIRE / 256
    ret

; Take the damage from the health of the thing at IX.
hurt_thing:
    ld l, (ix + T_SQUARE)
    ld h, HARM / 256
    ld c, (hl)
    ld a, (ix + T_TYPE)
    ; A boss is on 4 squares, and the highest damage counts.  The first one comes last.
    cp THING_KING
    jr c, _one
    ld hl, king_harm
    ld b, a
    ld a, c
    cp (hl)
    jr c, _less
    ld (hl), a
_less:
    ld c, (hl)
    ld a, b
    cp THING_KING
    ret nz
_one:
    ld a, c
    or a
    ret z
    ld a, (ix + T_SHIELD)
    or a
    ld a, SFX_BLOCK
    jp nz, play_sfx
    ld a, (ix + T_TYPE)
    cp THING_HERO
    jr nz, _monster
    ; Waiting behind a shield stops 1.
    ld a, (waited)
    ld hl, charms
    and (hl)                        ; CHARM_SHIELD is bit 0.
    jr z, _hero
    dec c
    ld a, SFX_BLOCK
    jp z, play_sfx
_hero:
    ld a, c
    ld (hurt_total), a
    rst sound
    db SFX_HURT
_monster:
    ld a, (ix + T_SLEEP)            ; It wakes up.
    cp ASLEEP
    jr nz, _awake
    ld (ix + T_SLEEP), 0
_awake:
    push bc
    call flag_squares
    pop bc
    ld a, (ix + T_HEALTH)
    sub c
    jr nc, _store
    xor a
_store:
    ld (ix + T_HEALTH), a
    ret

; Invert all squares in HARM for a moment.  Z if there are none.
flash_harm:
    ld a, 255
    call _all
    ret z
    ld b, FLASH_FRAMES
    call wait_frames
    xor a
    call _all
    or 1
    ret
; Draw all squares with damage again.  C = all of it together.
_all:
    ld (flashing), a
    ld hl, HARM
    ld de, REDRAW
    ld bc, MAP_SQUARES * 256
_square:
    ld a, (hl)
    or a
    jr z, _next
    ld (de), a
    ld c, a
_next:
    inc l
    inc e
    djnz _square
    ld a, c
    or a
    ret

; Every few kills, the fang gives back a heart.
fang:
    ld a, (charms)
    bit CHARM_FANG, a
    ret z
    ld hl, fang_kills
    inc (hl)
    ld a, (hl)
    cp FANG_KILLS
    ret c
    ld (hl), 0
; One heart more, unless all are full.
heal:
    ld hl, HERO + T_HEALTH
    ld a, (hl)
    or a                            ; It is too late.
    ret z
    ld a, (hearts_most)
    cp (hl)
    ret z
    inc (hl)
    ret

; Add A (BCD) to the gold.
add_gold:
    ld hl, earned
    push af
    call _add
    pop af
    ld hl, gold
_add:
    add a, (hl)
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret

; --- The hero ----------------------------------------------------------------

; Go in direction A, or attack what is there.  Carry is set if this took a turn.
hero_move:
    call clear_message
    rst hero_square
    ld a, (action_dir)
    rst next_square
    call thing_at
    jr nz, _bump
    ld a, (weapon)
    cp ITEM_SPEAR
    jr z, _long
    cp ITEM_RAPIER
    jr nz, _walk
_long:
    ; These weapons also reach a monster with one free square in between.
    push hl
    ld a, SQUARE_WALL
    rst is_free
    pop hl
    jr nz, _walk
    push hl
    ld a, (action_dir)
    rst next_square
    call thing_at
    jr z, _nobody
    ld a, (ix + T_TYPE)
    call is_monster
    jr nc, _nobody
    ld a, (weapon)
    cp ITEM_SPEAR
    jr nz, _lunge
    pop hl
    jp attack
_lunge:
    ; Jump next to it, and hit it for 2.
    pop hl
    call hero_limit
    rst is_free
    jr nz, _walk
    push hl
    call hero_to
    call animate
    pop hl
    ld a, (action_dir)
    rst next_square
    call clear_harm_keep
    ld c, 2
    rst add_harm
    call strike
    call step_on
    scf
    ret
_nobody:
    pop hl
_walk:
    call hero_limit
    rst is_free
    jr nz, _wall
    call hero_to
    call step_on
    scf
    ret
_wall:
    or a                            ; No carry
    ret
_bump:
    ld a, (ix + T_TYPE)
    call is_monster
    jr c, attack
    ; Push a barrel, or change places with it.
    push hl
    ld a, (action_dir)
    rst next_square
    ld a, SQUARE_WALL
    rst is_free
    jr z, _push
    rst hero_square
_push:
    ld c, l
    pop hl
    push bc
    ld h, OCC / 256
    ld (hl), 0
    push ix
    call hero_to
    pop ix
    pop bc
    ld l, c
    ; The square that it leaves already belongs to the hero.
    ld h, OCC / 256
    ld a, ixl
    ld (hl), a
    ld (ix + T_SQUARE), l
    call aim_thing
    rst sound
    db SFX_PUSH
    call animate
    call fall
    call remove_dead
    call step_on
    scf
    ret

; Carry is set if type A is a monster, and not a barrel or something like it.
is_monster:
    cp THING_KING
    ccf
    ret c
    cp THING_BARREL
    ret

; The hero goes to square L.
hero_to:
    ld ix, HERO
    jp move_thing

; Hit square L with the weapon.
attack:
    call clear_harm_keep
    ld c, 1
    ld a, (weapon)
    cp ITEM_AXE
    jr nz, _one
    ; All around the hero, but not the hero.
    push hl
    call add_around_hero
    pop hl
    call add_harm_ghost
    jr strike
_one:
    call add_harm_ghost
    cp ITEM_SPEAR
    jr nz, strike
    ld a, (action_dir)
    rst next_square
    rst add_harm
strike:
    rst sound
    db SFX_HIT
    ; A short move forward.
    rst hero_square
    ld a, (action_dir)
    rst next_square
    push hl
    ld ix, HERO
    call aim_thing
    call step_thing
    call stop_thing
    call do_harm
    ld ix, HERO
    call flag_squares
    call put_thing
    pop hl
    ld a, (weapon)
    cp ITEM_HAMMER
    jr nz, _done
    call thing_at
    call nz, push_thing
_done:
    scf
    ret

; The ghost can also be hit inside of a wall.  Returns the weapon in A.
add_harm_ghost:
    ld h, HARM / 256
    ld (hl), c
    ld a, (weapon)
    ret

clear_harm_keep:
    push ix
    push hl
    call clear_harm
    pop hl
    pop ix
    ret

; Push the thing at IX one square in action_dir.  It is hurt if something is in the way.  Carry
; is set if it has moved.
push_thing:
    call is_fixed
    ret z
    ld l, (ix + T_SQUARE)
    ld a, (action_dir)
    rst next_square
    ld a, SQUARE_WALL
    rst is_free
    jr nz, _crash
    call move_thing
    call animate
    call fall
    jr c, _gone
    scf
    ret
_gone:
    call remove_dead
    or a
    ret
_crash:
    call clear_harm_keep
    ld c, 1
    rst add_harm
    ld l, (ix + T_SQUARE)
    rst add_harm
    call do_harm
    or a
    ret

; Z if the thing at IX cannot be moved.  No carry.
is_fixed:
    ld a, (ix + T_TYPE)
    cp THING_TOTEM
    ret z
    cp THING_KING
    jr nc, _fixed
    or a
    ret
_fixed:
    xor a
    ret

; Anything that cannot fly falls into a pit.  Carry is set if the thing at IX does.
fall:
    ld l, (ix + T_SQUARE)
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_PIT
    jr nz, _no
    call thing_limit
    cp SQUARE_WALL
    jr nc, _no
    ld (ix + T_HEALTH), 0
    rst sound
    db SFX_FALL
    scf
    ret
_no:
    or a
    ret

; The hero has come to a new square: take what can be taken without a question.
step_on:
    rst sound
    db SFX_STEP
    rst hero_square
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_PORTAL
    jr z, _portal
    ld h, ITEMS / 256
    ld a, (hl)
    or a
    ret z
    ld b, a
    ld a, (shop)
    or a
    ld a, b
    jp nz, item_message
    cp ITEM_KEY
    jr z, _key
    jp c, item_message
    cp ITEM_COIN
    jr z, _coin
    ld a, (hearts_most)
    ld b, a
    ld a, (HERO + T_HEALTH)
    cp b
    ret z                           ; The potion stays here for later.
    ld (hl), 0
    call heal
    jr key_sound
_coin:
    ld (hl), 0
    ld a, (charms)
    bit CHARM_PURSE, a
    ld a, $10
    jr z, _once
    add a, a
_once:
    call add_gold
    rst sound
    db SFX_COIN
    ret
_portal:
    ; Appear on the other one, unless something stands there.
    ld a, (portals)
    cp l
    jr nz, _other
    ld a, (portals + 1)
_other:
    ld l, a
    ld h, OCC / 256
    ld a, (hl)
    or a
    ret nz
    push hl
    call animate
    pop hl
    ld ix, HERO
    push hl
    call flag_squares
    pop hl
    call move_thing
    call stop_thing
    rst sound
    db SFX_PORTAL
    jp put_thing
_key:
    ld (hl), 0
open_stairs:
    ld a, 1
    ld (has_key), a
    ld a, (stairs_square)
    ld l, a
    ld h, REDRAW / 256
    ld (hl), 1
    ld hl, text_key
    call message
key_sound:
    rst sound
    db SFX_KEY
    ret

; --- Items -------------------------------------------------------------------

; Take the item under the hero.  This is free.
take_item:
    rst hero_square
    ld h, ITEMS / 256
    ld a, (hl)
    or a
    ret z
    ld b, a
    ld a, (shop)
    or a
    ld a, b
    jr z, _free
    call buy_item
    cp ITEM_POTION
    jr z, _potion
_free:
    cp ITEM_KEY
    ret nc
    cp ITEM_TOOLS
    jr nc, _no_weapon
    ld (weapon), a
    jr _taken
_no_weapon:
    cp ITEM_CHARMS
    jr nc, _charm
    ; Use a free place, or replace the tool that is chosen.
    ld hl, tools
    ld b, a
    ld c, 0
_place:
    ld a, (hl)
    or a
    jr z, _store
    inc hl
    inc c
    ld a, c
    cp 3
    jr c, _place
    ld a, (tool_chosen)
    ld c, a
    ld hl, tools
    rst add_hl_a
_store:
    ld (hl), b
    ld a, c
    ld (tool_chosen), a
    call refill_tool
    jr _taken
_charm:
    sub ITEM_CHARMS + 1
    jr c, _heart
    ld hl, bits
    add a, l
    ld l, a
    ld a, (charms)
    or (hl)
    ld (charms), a
    jr _taken
_heart:
    ld hl, hearts_most
    ld a, (hl)
    cp HEARTS_LIMIT
    jr z, _potion
    inc (hl)
_potion:
    call heal
_taken:
    ; The other one is gone.
    ld hl, offers
    ld a, (hl)
    inc hl
    ld l, (hl)
    call _clear
    ld l, a
    call _clear
    call clear_message
    rst sound
    db SFX_KEY
    jp draw_panel
_clear:
    ld h, ITEMS / 256
    ld (hl), 0
    ld h, REDRAW / 256
    ld (hl), 1
    ret

; Pay for item A on square L.  The sign with its price is above it.  Returns to the caller of take_item if
; there is not enough gold, or if the potion would be wasted.
buy_item:
    push af
    cp ITEM_POTION
    jr nz, _useful
    ld a, (HERO + T_HEALTH)
    ld b, a
    ld a, (hearts_most)
    cp b
    jr z, _refuse
_useful:
    ld a, l
    sub 16
    ld (offers + 1), a              ; Both will be removed.
    ld e, a
    ld a, l
    ld (offers), a
    ld d, ITEMS / 256
    ld a, (de)
    ld hl, _prices - ITEM_MERCHANT - 1
    rst add_hl_a
    ld b, (hl)
    ld hl, gold
    ld a, (hl)
    sub b
    daa
    ld c, a
    inc hl
    ld a, (hl)
    jr nc, _pay
    or a
    jr z, _poor
    dec a
    daa
_pay:
    ld (hl), a
    dec hl
    ld (hl), c
    rst sound
    db SFX_COIN
    pop af
    ret
_poor:
    ld hl, text_poor
    call message
_refuse:
    pop af
    pop hl                          ; The return address
    rst sound
    db SFX_BLOCK
    ret
; BCD, as in tools/gfx.py.
_prices:
    db $15, $25, $40, $60

; How often the tools can be used on every floor.
tool_charges:
    db 3, 3, 2, 2, 2, 3, 3, 3, 2

refill_tools:
    ld c, 2
_next:
    call refill_tool
    dec c
    jp p, _next
    ret
; Fill up tool C.  Keeps C.
refill_tool:
    ld hl, tools
    ld a, c
    rst add_hl_a
    ld a, (hl)
    or a
    ret z
    push hl
    ld hl, tool_charges - ITEM_TOOLS
    rst add_hl_a
    ld b, (hl)
    pop hl
    inc hl
    inc hl
    inc hl
    ld (hl), b
    ld a, (charms)
    bit CHARM_POUCH, a
    ret z
    inc (hl)
    ret

; Choose the next tool.
next_tool:
    ld hl, tool_chosen
    ld b, 3
_next:
    ld a, (hl)
    inc a
    cp 3
    jr c, _ok
    xor a
_ok:
    ld (hl), a
    push hl
    ld hl, tools
    rst add_hl_a
    ld a, (hl)
    pop hl
    or a
    jr nz, _found
    djnz _next
_found:
    rst sound
    db SFX_MENU
    call tool_message
    jp draw_panel

; Use the chosen tool in action_dir.  Carry is set if this took a turn.
use_tool:
    ld a, (tool_chosen)
    ld hl, charges
    rst add_hl_a
    ld a, (hl)
    or a
    jr z, _refuse
    push hl
    dec hl
    dec hl
    dec hl
    ld a, (hl)
    ld hl, _routines - ITEM_TOOLS * 2
    add a, a
    rst add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call _jump
    pop hl
    jr nc, _refuse
    dec (hl)
    call clear_message
    scf
    ret
_refuse:
    rst sound
    db SFX_BLOCK
    or a
    ret
_jump:
    push hl
    ; Most of them need the next square as well.
    rst hero_square
    ld a, (action_dir)
    jp next_square

_routines:
    dw use_knife, use_hook, use_bomb, use_swap, use_frost, use_leap, use_gust, use_crate, use_flame

; Look for the first thing from the hero in action_dir.  L = its square, or the one of the
; wall.  C = last square before it on which the hero can stand.  NZ and IX if it is a thing.
first_in_line:
    rst hero_square
    ld c, a
_next:
    ld a, (action_dir)
    rst next_square
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    jr nc, _nothing
    call thing_at
    ret nz
    push hl
    call hero_limit
    rst is_free
    pop hl
    jr nz, _next
    ld c, l
    jr _next
_nothing:
    xor a
    ret

; A knife hurts the first thing.
use_knife:
    call first_in_line
    ret z
    call clear_harm_keep
    ld c, 1
    rst add_harm
    rst sound
    db SFX_SHOT
    call do_harm
    scf
    ret

; The hook pulls the first thing next to the hero, or the hero to a wall.
use_hook:
    push hl
    call first_in_line
    pop de
    jr z, _wall
    call is_fixed
    jr z, _wall
    ld a, l
    cp e
    ret z                           ; It is there already.  No carry.
    ex de, hl
    call move_thing
    rst sound
    db SFX_GUST
    call animate
    call fall
    call remove_dead
    scf
    ret
_wall:
    ld a, (HERO + T_SQUARE)
    cp c
    ret z
    ld l, c
    call hero_to
    rst sound
    db SFX_GUST
    jr hero_lands

; The gust pushes the first thing away.
use_gust:
    call first_in_line
    ret z
    call is_fixed
    ret z
    rst sound
    db SFX_GUST
    ld b, GUST_SQUARES
_push:
    push bc
    call push_thing
    pop bc
    jr nc, _done
    djnz _push
_done:
    scf
    ret

; Everything on the next 3 squares burns.
use_flame:
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    jr nc, no_use
    call clear_harm_keep
    ld bc, FLAME_SQUARES * 256 + 1
_next:
    call add_flame
    jr nc, _burn
    ld a, (action_dir)
    rst next_square
    djnz _next
_burn:
    rst sound
    db SFX_FIRE
    call do_harm
    scf
    ret

; A crate is only in the way.
use_crate:
    ld b, THING_CRATE
    jr put_ahead
; A bomb explodes in the next turn.
use_bomb:
    ld b, THING_BOMB
put_ahead:
    ld a, SQUARE_PIT
    rst is_free
    jr nz, no_use
    ld c, l
    ld a, b
    call new_thing
    ccf
    ret nc
    rst sound
    db SFX_PUSH
    scf
    ret
no_use:
    or a
    ret

; Jump over one square.
use_leap:
    ld a, (action_dir)
    rst next_square
    call hero_limit
    rst is_free
    jr nz, no_use
    call hero_to
    rst sound
    db SFX_LEAP
hero_lands:
    call animate
    call step_on
    scf
    ret

; Change places with the first thing.
use_swap:
    call first_in_line
    ret z
    call is_fixed
    ret z
    ld h, MAP / 256
    call hero_limit
    dec a
    cp (hl)
    jr c, no_use
    ld a, (HERO + T_SQUARE)
    ld c, a
    push bc
    push ix
    push hl
    ld h, OCC / 256
    ld (hl), 0
    call hero_to
    pop hl
    pop ix
    pop bc
    push hl
    ld l, c
    call move_thing
    pop hl
    ld h, OCC / 256                 ; The thing has cleared it.
    ld (hl), HERO & 255
    rst sound
    db SFX_LEAP
    call animate
    call fall
    call remove_dead
    call step_on
    scf
    ret

; Everything up to the next wall freezes.
use_frost:
    call first_in_line
    ret z
    call clear_harm_keep
    ld c, 1
_next:
    call thing_at
    jr z, _skip
    ld (ix + T_SLEEP), FROST_TURNS
    ld (ix + T_INTENT), INTENT_NONE
    ld (ix + T_SHIELD), 0
_skip:
    rst add_harm                    ; Only to show it.
    ld a, (action_dir)
    rst next_square
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    jr c, _next
    rst sound
    db SFX_FROST
    call flash_harm
    scf
    ret
