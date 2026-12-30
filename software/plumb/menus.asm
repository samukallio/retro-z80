; --- Title -------------------------------------------------------------------

text_plumb:         db "PLUMB", 0
text_bob:           db "BOB", 0
text_start:         db "PRESS A", 0
text_how1:          db "A: JUMP, SHOOT IN AIR", 0
text_how2:          db "LAND OR STOMP: RELOAD", 0
text_how3:          db "B: BLAST AT COMBO 4", 0
text_best:          db "BEST", 0

title:
    ld hl, song_title
    call play_music
    xor a
    ld (stage), a
    call init_world_empty
    ld hl, text_plumb
    ld bc, 6 * 256 + 4
    call draw_big_text
    ld hl, text_bob
    ld bc, 10 * 256 + 8
    call draw_big_text
    ld hl, text_start
    ld bc, 12 * 256 + 19
    call draw_text
    ld hl, text_how1
    ld bc, 5 * 256 + 23
    call draw_text
    ld hl, text_how2
    ld bc, 5 * 256 + 25
    call draw_text
    ld hl, text_how3
    ld bc, 5 * 256 + 27
    call draw_text
    ld a, (best_stage)
    or a
    jr z, _no_best
    ld hl, text_best
    ld bc, 9 * 256 + 30
    call draw_text
    inc b
    ld a, (best_stage)
    dec a
    call draw_stage_a
    inc b
    ld hl, best
    call draw_gems
_no_best:
    call init_menu_hud
    call show_all
    ; Bob falls past the letters while waiting.
    ld ix, PLAYER
    ld (ix+O_TYPE), 1
    ld (ix+O_X), 33
    ld (ix+O_SPR), SPR_BOB_FALL
_loop:
    call read_input
    call random
    ld ix, PLAYER
    inc (ix+O_Y)
    ld a, (ix+O_Y)
    cp 232
    jr c, _visible
    ld (ix+O_Y), 8
    ld a, (ix+O_X)
    xor $EE                     ; 33 or 207
    ld (ix+O_X), a
_visible:
    call render
    call wait_frame
    ld a, (input_pressed)
    and 1 << BTN_A | 1 << BTN_B
    jr z, _loop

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
    ; Every fourth stage starts a new area with different music.
    xor a
    ld (boss_hp), a
    ld a, (stage)
    call area_of_stage
    ld hl, song_mine
    rrca
    jr nc, _song
    ld hl, song_deep
_song:
    ld a, (stage)
    cp STAGE_COUNT - 1
    jr nz, _no_boss_song
    ld (boss_hp), a             ; Tells the level generator to leave out rock.
    ld hl, song_boss
_no_boss_song:
    ld de, (music_song)
    or a
    sbc hl, de
    add hl, de
    call nz, play_music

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
    ld a, (stage)
    cp STAGE_COUNT - 1
    call z, init_boss
    call update_hud
    call show_all

game_loop:
    call read_input
    ld a, (input_pressed)
    bit BTN_START, a
    call nz, pause
    ld hl, tick
    inc (hl)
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
    ld a, (stage)
    cp STAGE_COUNT - 1
    jr z, _boss
    ld a, (tail_rows)
    cp 20
    jr c, game_loop
    call choose_perk
_next_stage:
    ld hl, stage
    ld a, (hl)
    cp STAGE_LAST               ; Stay there instead of starting over at 1-1.
    adc a, 0
    ld (hl), a
    jp play_stage
_boss:
    ; The shaft goes on for as long as the boss lives.
    ld a, 50
    ld (rows_left), a
    ld a, (boss_hp)
    or a
    jr nz, game_loop
    call victory
    jr _next_stage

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
PERK_COUNT:         equ 10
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
    ld hl, (gems)
    or a
    sbc hl, de
    jr c, _no_record
_record:
    ld (best_stage), a
    ld hl, (gems)
    ld (best), hl
_no_record:
    call init_world_empty
    ld hl, text_over
    ld bc, 6 * 256 + 6
    call draw_big_text
    call draw_results
    call wait_for_a
    jp title

victory:
    ld b, 4
_burst:
    push bc
    ld a, SFX_NOVA
    call play_sfx
    ld a, 20
    ld (shake), a
    ld a, (boss_x)
    add a, 12
    ld e, a
    ld a, (boss_sy)
    add a, 12
    ld hl, camera
    add a, (hl)
    ld d, a
    call spawn_dust
    call spawn_dust
    call spawn_dust
    ; The boss blinks, and is gone at the end.
    ld a, BOSS_SPRITES
    call show_boss
    ld a, NONE
    call show_boss
    pop bc
    djnz _burst
    ld hl, song_title
    call play_music
    call init_world_empty
    ld hl, text_done1
    ld bc, 8 * 256 + 3
    call draw_big_text
    ld hl, text_done2
    ld bc, 4 * 256 + 8
    call draw_big_text
    ld hl, text_deeper
    ld bc, 5 * 256 + 26
    call draw_text
    call draw_results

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

; Show the boss with the sprites from A on, or not at all, for 12 frames.
show_boss:
    ld hl, BOSS_PARTS + O_SPR
    ld de, O_SIZE
    ld b, 4
_part:
    ld (hl), a
    add hl, de
    cp NONE
    jr z, _hidden
    inc a
_hidden:
    djnz _part
    ld b, 12
    jr let_it_play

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
    ld hl, text_reached
    ld bc, 8 * 256 + 16
    call draw_text
    inc b
    ld a, (stage)
    call draw_stage_a
    ld hl, text_gems
    ld bc, 8 * 256 + 19
    call draw_text
    inc b
    ld hl, gems
    call draw_gems
    ld hl, text_combo
    ld bc, 8 * 256 + 22
    call draw_text
    inc b
    ld a, (combo_best)
    call to_bcd
    jp draw_bcd
