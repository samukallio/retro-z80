; --- Title -------------------------------------------------------------------

text_start:         db "PRESS A", 0
text_how_shoot:     db "A: JUMP. IN THE AIR,", 0, "SHOOT AND FALL SLOWER", 0
text_how_stomp:     db "STOMP OR SHOOT THEM", 0, "LANDING RELOADS", 0
text_how_urchin:    db "SPIKES: ONLY SHOOT", 0, 0
text_how_beetle:    db "SHELLS: ONLY STOMP", 0, 0
text_how_blast:     db "B: BLAST, AFTER FOUR", 0, "KILLS WITHOUT LANDING", 0
text_how_crate:     db "CRATES: NEW WEAPONS", 0, "GEMS: HEAL AND BUY", 0
text_best:          db "BEST", 0

; The title picture takes turns with an explanation until a button is pressed.
title:
    ld hl, song_title
    call play_music
_picture:
    call init_world_empty
    call init_menu_hud
    ld hl, picture_title
    ld de, SHADOW
    call unpack
    ld hl, text_start
    ld bc, 2 * 256 + 20
    call draw_text
    ld a, (best_stage)
    or a
    jr z, _no_best
    ld hl, text_best
    ld bc, 2 * 256 + 24
    call draw_text
    ld a, (best_stage)
    dec a
    ld bc, 2 * 256 + 26
    call draw_stage_a
    ld hl, best
    ld bc, 2 * 256 + 28
    call draw_gems
_no_best:
    call show_all
    ; A bat crosses the shaft in front of the skull.
    ld hl, ENEMIES
    ld (hl), 1
    ld a, 1
    ld (facing), a
    ld a, 170
    ld (ENEMIES + O_X), a
    ld bc, 500
_bat:
    push bc
    ld hl, facing
    ld a, (ENEMIES + O_X)
    add a, (hl)
    ld (ENEMIES + O_X), a
    cp 162
    jr z, _turn
    cp 178
    jr nz, _on
_turn:
    xor a
    sub (hl)
    ld (hl), a
_on:
    ld a, (tick)
    rrca
    rrca
    and 15
    cp 8
    jr c, _up
    cpl
    and 7
_up:
    add a, 68
    ld (ENEMIES + O_Y), a
    ld a, (tick)
    rrca
    rrca
    rrca
    and 1
    add a, SPR_BAT1
    ld (ENEMIES + O_SPR), a
    call menu_frame
    pop bc
    jp nz, new_game
    dec bc
    ld a, b
    or c
    jr nz, _bat

    ; How to play.
    call init_world_empty
    ld ix, _how
    ld b, 6
_line:
    push bc
    ld a, (ix+0)
    ld b, 36
    ld c, (ix+1)
    push ix
    call xor_sprite
    pop ix
    ld l, (ix+2)
    ld h, (ix+3)
    ld a, (ix+1)
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld b, 7
    push ix
    call draw_text
    inc c
    ld b, 7
    call draw_text
    pop ix
    ld bc, 4
    add ix, bc
    pop bc
    djnz _line
    ld hl, text_start
    ld bc, 12 * 256 + 28
    call draw_text
    call show_all
    ld bc, 500
_wait:
    push bc
    call menu_frame
    pop bc
    jr nz, new_game
    dec bc
    ld a, b
    or c
    jr nz, _wait
    jp _picture
_how:
    db SPR_BOB_SHOOT, 24
    dw text_how_shoot
    db SPR_SLUG1, 56
    dw text_how_stomp
    db SPR_URCHIN1, 88
    dw text_how_urchin
    db SPR_BEETLE1, 120
    dw text_how_beetle
    db SPR_BOOM1, 152
    dw text_how_blast
    db SPR_CRATE, 184
    dw text_how_crate

; One frame of a menu.  Z is clear if A or B has been pressed.
menu_frame:
    call read_input
    call random
    ld hl, tick
    inc (hl)
    call render
    call wait_frame
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_B
    ret

new_game:
    ld hl, stage
    ld de, stage + 1
    ld bc, perks_end - stage - 1
    ld (hl), 0
    ldir
    ld a, 4
    ld (hp), a
    ld (hp_max), a
    ld (nova_combo), a
    ld a, 8
    ld (ammo_max), a

; --- Playing a stage ---------------------------------------------------------

play_stage:
    xor a
    ld (boss_hp), a
    ld (boss_phase), a
    ld (boss_arena), a
    ld (boss_armor), a
    ld a, (perk_hat)
    ld (hat_on), a
    ; The last stage of every area has a boss.
    ld a, (stage)
_third:
    sub 3
    jr nc, _third
    inc a                       ; Was -1 for the last one.
    ld a, 1
    jr z, _boss_stage
    dec a
_boss_stage:
    ld (boss_stage), a
    ld a, (stage)
    call area_of_stage
    call area_song
    ld de, (music_song)
    or a
    sbc hl, de
    add hl, de
    call nz, play_music

    xor a
    ld (message_timer), a
    call init_world
    call init_player
    ; The name of the area is written into the shaft.
    ld a, (stage)
    call area_of_stage
    ld hl, area_names
    call skip_texts
    ld bc, 10 * 256 + 9
    call draw_text
    ld a, (stage)
    ld bc, 14 * 256 + 11
    call draw_stage_a
    call update_hud
    call show_all

game_loop:
    call read_input
    ld a, (input_pressed)
    bit BTN_START, a
    call nz, pause
    ld hl, tick
    inc (hl)
    ld hl, message_timer
    ld a, (hl)
    or a
    jr z, _no_message
    dec (hl)
    jr nz, _no_message
    ld a, 1
    ld (hud_change), a
_no_message:
    ld hl, freeze
    ld a, (hl)
    or a
    jr z, _running
    dec (hl)
    jr _show
_running:
    ld a, (hp)
    or a
    jr z, _dead
    call update_player
    call check_nova
_dead:
    call update_shots
    call update_enemies
    call update_gems
    call update_eshots
    call update_dust
    call update_camera
_show:
    call show_game
    ld a, (hp)
    or a
    jp z, game_over
    call check_boss
    ld a, (tail_rows)
    cp 20
    jp c, game_loop
    xor a
    ld (message_timer), a
    ld a, (boss_phase)
    cp BOSS_DEAD
    jr nz, _no_boss
    ld a, (area)
    cp 3
    call z, victory
    call shop
_no_boss:
    call choose_perk
    ld hl, stage
    ld a, (hl)
    cp STAGE_LAST               ; Stay there instead of starting over at 1-1.
    adc a, 0
    ld (hl), a
    jp play_stage

; HL = music of area A.
area_song:
    add a, a
    ld e, a
    ld d, 0
    ld hl, _songs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ret
_songs:
    dw song_mine, song_cave, song_works, song_deep

; Wait for START to be pressed again.
pause:
    call wait_frame
    call read_input
    ld a, (input_pressed)
    bit BTN_START, a
    jr z, pause
    ret

show_game:
    ld a, (hud_change)
    or a
    jr z, _no_hud
    xor a
    ld (hud_change), a
    call update_hud
    ld a, 1
    ld (hud_dirty), a
_no_hud:
    call render
    jp wait_frame

; HL = text number A in a list of texts.
skip_texts:
    ld b, a
    inc b
    jr _check
_skip:
    ld a, (hl)
    inc hl
    or a
    jr nz, _skip
_check:
    djnz _skip
    ret

area_names:
    db "THE DIGGINGS", 0
    db "BAT CAVERNS", 0
    db "THE OLD WORKS", 0
    db "THE UNDERSIDE", 0

; Draw the number of stage A as "1-1" at B, C.
draw_stage_a:
    push bc
    ld b, 0
_area:
    inc b
    sub 3
    jr nc, _area
    add a, 3 + '1'
    ld e, a
    ld a, b
    ld d, '0' - 1
_tens:
    inc d
    sub 10
    jr nc, _tens
    add a, 10 + '0'
    pop bc
    push af
    ld a, d
    cp '0'
    call nz, draw_char
    pop af
    call draw_char
    ld a, '-'
    call draw_char
    ld a, e

; Draw character A at B, C.
draw_char:
    push de
    ld hl, temp_text
    ld (hl), a
    inc hl
    ld (hl), 0
    dec hl
    call draw_text
    pop de
    ret

; Draw the 4 digit number at HL.
draw_gems:
    inc hl
    ld a, (hl)
    dec hl
    push hl
    call draw_bcd
    pop hl
    ld a, (hl)
draw_bcd:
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
    jr draw_char

; The status line stays empty in menus.
init_menu_hud:
    ld hl, HUD
    ld de, HUD + 1
    ld bc, 255
    ld (hl), 0
    ldir
    ret

; --- Upgrades ----------------------------------------------------------------

; Variable, amount, highest value at which it is offered, followed by the text.
perk_info:
    dw ammo_max
    db 2, 16
    dw hp_max
    db 1, 8
    dw perk_magnet
    db 1, 1
    dw perk_spring
    db 1, 1
    dw perk_heavy
    db 1, 1
    dw perk_recycle
    db 1, 1
    dw perk_shrapnel
    db 1, 1
    dw perk_rich
    db 2, 2
    dw nova_combo
    db -2, 255
    dw perk_repair
    db 0, 255                   ; Never runs out.
    dw perk_hat
    db 1, 1
    dw perk_rivets
    db 1, 2
    dw perk_oil
    db 1, 2
    dw perk_spare
    db 1, 1
    dw perk_coffee
    db 1, 1
    dw perk_cutter
    db 1, 1
PERK_COUNT:         equ 16
PERK_NOVA:          equ 8
PERK_REPAIR:        equ 9

perk_texts:
    db "BIG MAGAZINE", 0, "2 MORE SHOTS", 0
    db "LUNCH BOX", 0, "1 MORE HEART", 0
    db "MAGNET", 0, "GEMS COME TO YOU", 0
    db "SPRING HEELS", 0, "JUMP HIGHER", 0
    db "LEAD BOOTS", 0, "STOMPS HIT WIDER", 0
    db "RECYCLER", 0, "GEMS ARE AMMO", 0
    db "SHRAPNEL", 0, "BRICKS EXPLODE", 0
    db "RICH VEIN", 0, "MORE GEMS", 0
    db "SHORT FUSE", 0, "BLAST AT COMBO 2", 0
    db "FIRST AID", 0, "REPAIR 3 HEARTS", 0
    db "HARD HAT", 0, "FIRST HIT IS FREE", 0
    db "HOT RIVETS", 0, "SHOTS HURT MORE", 0
    db "OILED TRIGGER", 0, "SHOOT FASTER", 0
    db "SPARE BOB", 0, "ONE MORE CHANCE", 0
    db "COFFEE", 0, "RUN FASTER", 0
    db "GEM CUTTER", 0, "GEMS HEAL TWICE", 0

text_clear:         db "STAGE CLEAR", 0
text_choose:        db "TAKE ONE WITH YOU", 0

; HL = information about upgrade A.
get_perk:
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, perk_info
    add hl, de
    ret

; Z is set if upgrade A can be offered.
perk_allowed:
    cp PERK_NOVA
    jr z, _nova
    call get_perk
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    inc hl
    ld a, (de)
    cp (hl)
    jr c, _yes
    or 1
    ret
_nova:
    ld a, (nova_combo)
    cp 4
    ret
_yes:
    cp a
    ret

choose_perk:
    call init_world_empty
    ; Three different ones, or as many as there are left.
    ld bc, PERK_COUNT * 256
_count:
    ld a, b
    dec a
    call perk_allowed
    jr nz, _not_left
    inc c
_not_left:
    djnz _count
    ld a, c
    cp 3
    jr c, _few
    ld a, 3
_few:
    ld (perk_count), a
    ld b, a
    ld hl, perk_choice
    ld a, NONE                  ; Marks the end if there are fewer.
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
_pick:
    push bc
_again:
    ld b, PERK_COUNT
    call random_below
    ld c, a
    ld hl, perk_choice
    cp (hl)
    jr z, _again
    inc hl
    cp (hl)
    jr z, _again
    inc hl
    cp (hl)
    jr z, _again
    call perk_allowed
    jr nz, _again
    ld a, c
    pop bc
    ld hl, perk_choice - 1
    ld e, b
    ld d, 0
    add hl, de
    ld (hl), a
    djnz _pick

    ld hl, text_clear
    ld bc, 10 * 256 + 4
    call draw_text
    ld hl, text_choose
    ld bc, 7 * 256 + 7
    call draw_text
    ld hl, perk_choice
    ld bc, 8 * 256 + 12
_text:
    ld a, (hl)
    cp NONE
    jr z, _shown
    push hl
    add a, a
    ld hl, perk_texts
    push bc
    call skip_texts
    pop bc
    push bc
    call draw_text
    pop bc
    inc c
    inc c
    inc b                       ; Indent the description.
    push bc
    call draw_text
    pop bc
    dec b
    inc c
    inc c
    inc c
    pop hl
    inc hl
    ld a, c
    cp 27
    jr c, _text
_shown:

    call update_hud
    call show_all
    call settle
    ld ix, PLAYER
    ld (ix+O_TYPE), 1
    ld (ix+O_X), 38
    xor a
    ld (cursor), a
_loop:
    call read_input
    ld hl, tick
    inc (hl)
    ld hl, cursor
    ld a, (input_pressed)
    bit BTN_UP, a
    jr z, _not_up
    ld a, (hl)
    or a
    jr z, _moved
    dec (hl)
    jr _click
_not_up:
    bit BTN_DOWN, a
    jr z, _moved
    ld a, (perk_count)
    dec a
    cp (hl)
    jr z, _moved
    inc (hl)
_click:
    ld a, SFX_EMPTY
    call play_sfx
_moved:
    ; 40 rows per entry.
    ld a, (cursor)
    add a, a
    add a, a
    add a, a
    ld b, a
    add a, a
    add a, a
    add a, b
    add a, 98
    ld ix, PLAYER
    ld (ix+O_Y), a
    ld a, (tick)
    rrca
    rrca
    rrca
    and 1
    add a, SPR_BOB_RUN1
    ld (ix+O_SPR), a
    call render
    call wait_frame
    ld a, (input_pressed)
    bit BTN_A, a
    jr z, _loop

    ; Take it.
    ld a, SFX_BANK
    call play_sfx
    ld a, (cursor)
    ld e, a
    ld d, 0
    ld hl, perk_choice
    add hl, de
    ld a, (hl)
; Take upgrade A.
take_perk:
    push af
    call get_perk
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld a, (de)
    add a, (hl)
    ld (de), a
    pop af
    ; The lunch box also contains food.
    ld b, 1
    cp 1
    jr z, _repair
    ld b, 3
    cp PERK_REPAIR
    ret nz
_repair:
    ld hl, hp
    ld a, (hp_max)
    cp (hl)
    ret z
    inc (hl)
    djnz _repair
    ret

; --- The shop ----------------------------------------------------------------

; After every boss, the gems are good for something.
SHOP_HEART:         equ 0
SHOP_WEAPON:        equ 1
SHOP_LUNCH:         equ 2
SHOP_PERK:          equ 3
SHOP_LEAVE:         equ 4
SOLD:               equ $FF

; Prices in BCD.
shop_prices:        db $20, $35, $70, $60, $00
text_shop:          db "COMPANY STORE", 0
text_shop_heart:    db "REPAIR A HEART", 0
text_shop_lunch:    db "LUNCH BOX", 0
text_shop_leave:    db "KEEP FALLING", 0
text_sold:          db "--", 0
text_poor:          db "NOT ENOUGH GEMS", 0
text_healthy:       db "NOTHING TO REPAIR", 0

shop:
    ld a, 1
    ld (in_shop), a
    ld hl, song_shop
    call play_music
    ; The goods: a weapon and an upgrade.
    call other_weapon
    ld (shop_weapon), a
_again:
    ld b, PERK_COUNT
    call random_below
    cp 1
    jr z, _again                ; The lunch box is there anyway.
    cp PERK_REPAIR
    jr z, _again
    ld c, a
    call perk_allowed
    jr z, _found
    ; Take the first aid if there does not seem to be anything left.
    ld hl, temp_text
    call random
    cp 8
    jr nc, _again
    ld c, PERK_REPAIR
_found:
    ld a, c
    ld (shop_perk), a
    xor a
    ld (cursor), a
    ld hl, shop_sold
    ld b, 4
_clear:
    ld (hl), a
    inc hl
    djnz _clear
_draw:
    call init_world_empty
    ld hl, text_shop
    ld bc, 9 * 256 + 4
    call draw_text
    ld hl, text_shop_heart
    ld bc, 8 * 256 + 9
    call draw_text
    ld a, (shop_weapon)
    ld hl, weapon_names
    call skip_texts
    ld bc, 8 * 256 + 13
    call draw_text
    ld hl, text_shop_lunch
    ld bc, 8 * 256 + 17
    call draw_text
    ld a, (shop_perk)
    add a, a
    ld hl, perk_texts
    call skip_texts
    ld bc, 8 * 256 + 21
    call draw_text
    ld hl, text_shop_leave
    ld bc, 8 * 256 + 25
    call draw_text
    ; Prices.
    ld e, 0
_price:
    push de
    ld a, e
    add a, a
    add a, a
    add a, 9
    ld c, a
    ld b, 24
    ld d, 0
    ld hl, shop_sold
    add hl, de
    ld a, (hl)
    or a
    jr nz, _sold
    ld hl, shop_prices
    add hl, de
    ld a, (hl)
    call draw_bcd
    jr _priced
_sold:
    ld hl, text_sold
    call draw_text
_priced:
    pop de
    inc e
    ld a, e
    cp SHOP_LEAVE
    jr nz, _price
    call update_hud
    call show_all
    call settle
    ld ix, PLAYER
    ld (ix+O_TYPE), 1
    ld (ix+O_X), 38

_loop:
    call read_input
    ld hl, tick
    inc (hl)
    ; The messages in the status line.
    ld hl, message_timer
    ld a, (hl)
    or a
    jr z, _no_message
    dec (hl)
    jr nz, _no_message
    ld a, 1
    ld (hud_change), a
_no_message:
    ld hl, cursor
    ld a, (input_pressed)
    bit BTN_UP, a
    jr z, _not_up
    ld a, (hl)
    or a
    jr z, _moved
    dec (hl)
    jr _click
_not_up:
    bit BTN_DOWN, a
    jr z, _moved
    ld a, (hl)
    cp SHOP_LEAVE
    jr z, _moved
    inc (hl)
_click:
    ld a, SFX_EMPTY
    call play_sfx
_moved:
    ; 32 rows per entry.
    ld a, (cursor)
    rrca
    rrca
    rrca
    add a, 68
    ld (PLAYER + O_Y), a
    ld a, (tick)
    rrca
    rrca
    rrca
    and 1
    add a, SPR_BOB_RUN1
    ld (PLAYER + O_SPR), a
    call show_game
    ld a, (input_pressed)
    bit BTN_A, a
    jr z, _loop

    ld a, (cursor)
    cp SHOP_LEAVE
    jr nz, _buy
    xor a
    ld (message_timer), a
    ld (in_shop), a
    ret
_buy:
    ld e, a
    ld d, 0
    ld hl, shop_sold
    add hl, de
    ld a, (hl)
    or a
    jr nz, _loop
    push hl
    ld a, e
    or a
    jr nz, _useful
    ld hl, hp
    ld a, (hp_max)
    cp (hl)
    jr nz, _useful
    ld hl, text_healthy
    jr _refuse
_useful:
    ld a, e
    cp SHOP_LUNCH
    jr nz, _room
    ld a, (hp_max)
    cp 8
    ld hl, text_healthy
    jr nc, _refuse
_room:
    ; Pay.
    ld hl, shop_prices
    add hl, de
    ld c, (hl)
    ld hl, (gems)
    ld a, l
    sub c
    daa
    ld l, a
    ld a, h
    sbc a, 0
    daa
    ld h, a
    jr nc, _pay
    ld hl, text_poor
_refuse:
    call show_message
    ld a, SFX_HURT
    call play_sfx
    pop hl
    jp _loop
_pay:
    ld (gems), hl
    pop hl
    ld (hl), 1
    ld a, SFX_BANK
    call play_sfx
    ld a, e
    or a
    jr nz, _not_heart
    ld (shop_sold), a           ; As many as you like.
    ld hl, hp
    inc (hl)
    jp _draw
_not_heart:
    dec a
    jr nz, _not_weapon
    ld a, (shop_weapon)
    ld (weapon), a
    jp _draw
_not_weapon:
    dec a
    ld a, 1
    jr z, _take
    ld a, (shop_perk)
_take:
    call take_perk
    jp _draw

; A shaft with nothing in it.
init_world_empty:
    ld hl, no_rows
    ld (hl), 1
    push hl
    call init_world
    pop hl
    ld (hl), 0
    ret

; --- The end -----------------------------------------------------------------

text_over:          db "STUCK", 0
text_reached:       db "BOB GOT TO", 0
text_gems:          db "GEMS", 0
text_combo:         db "BEST COMBO", 0
text_done1:         db "ROCK", 0
text_done2:         db "BOTTOM", 0
text_deeper:        db "PRESS A TO DIG DEEPER", 0

game_over:
    ld hl, 0
    call play_music
    ; Bob goes to pieces.
    ld a, NONE
    ld (PLAYER+O_SPR), a
    call player_burst
    ld b, 90
    call let_it_play
    ; Is it a record?
    ld a, (stage)
    inc a
    ld hl, best_stage
    cp (hl)
    jr c, _no_record
    jr nz, _record
    ld de, (best)
    ld hl, (gems_total)
    or a
    sbc hl, de
    jr c, _no_record
_record:
    ld (best_stage), a
    ld hl, (gems_total)
    ld (best), hl
_no_record:
    call init_world_empty
    ld hl, text_over
    ld bc, 6 * 256 + 6
    call draw_big_text
    call draw_results
    call wait_for_a
    jp title

; Bob has beaten the last boss.
victory:
    ld hl, song_end
    call play_music
    call init_world_empty
    call clear_shadow
    ld hl, picture_end
    ld de, SHADOW + 128 * 32
    call unpack
    ld hl, text_done1
    ld bc, 8 * 256 + 1
    call draw_big_text
    ld hl, text_done2
    ld bc, 4 * 256 + 5
    call draw_big_text
    ld bc, 8 * 256 + 10
    call draw_results_at
    ld hl, text_deeper
    ld bc, 5 * 256 + 31
    call draw_text

wait_for_a:
    call init_menu_hud
    call show_all
    call settle
_loop:
    call wait_frame
    call read_input
    ld a, (input_pressed)
    bit BTN_A, a
    jr z, _loop
    ret

; Ignore the buttons for half a second, because the player may still be shooting.
settle:
    ld b, 25
_loop:
    halt
    djnz _loop
    jp read_input

; A lot of dust around the player.
player_burst:
    ld b, 3
_loop:
    push bc
    ld a, (PLAYER+O_X)
    add a, 4
    ld e, a
    ld a, (PLAYER+O_Y)
    add a, 4
    ld d, a
    call spawn_dust
    pop bc
    djnz _loop
    ret

; Run everything except the player for B frames.
let_it_play:
    push bc
    ld hl, tick
    inc (hl)
    call update_dust
    call update_gems
    call show_game
    pop bc
    djnz let_it_play
    ret

draw_results:
    ld bc, 8 * 256 + 16
draw_results_at:
    push bc
    ld hl, text_reached
    call draw_text
    inc b
    ld a, (stage)
    call draw_stage_a
    pop bc
    inc c
    inc c
    push bc
    ld hl, text_gems
    call draw_text
    inc b
    ld hl, gems_total
    call draw_gems
    pop bc
    inc c
    inc c
    ld hl, text_combo
    call draw_text
    inc b
    ld a, (combo_best)
    call to_bcd
    jp draw_bcd
