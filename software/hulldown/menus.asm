; --- Main loop ---------------------------------------------------------------

; Draw one picture, and run the game up to the present.
frame:
    call run_steps
    call set_camera
    call begin_picture
    call draw_scene
    ld a, (demo)
    or a
    call z, draw_sight
    call end_picture
    ld a, (demo)
    or a
    call z, draw_hud
    jp sound_game

; Draw B pictures.
frames:
    push bc
    call frame
    pop bc
    djnz frames
    ret

; A = the buttons that were pressed since the last call, in bits 0-3: A, B, Start, Select.
; One instruction reads and clears them, so that the interrupt cannot add one in between.
new_presses:
    ld hl, presses
    xor a
    rld
    ret

; --- World -------------------------------------------------------------------

; Make new hills and mountains.
make_world:
    ld hl, hills
    ld c, 0                         ; Number of the hill
_hill:
    call random
    and 63
    add a, 142
    ld (hl), a                      ; Length,
    inc hl
    call random
    and 31
    add a, 88
    ld (hl), a                      ; width,
    inc hl
    ld a, c
    call _centre
    ld a, c
    rrca
    rrca
    call _centre
    call random
    and 1
    ld (hl), a                      ; and direction
    inc hl
    inc hl
    inc c
    ld a, c
    cp HILLS
    jr nz, _hill
    ; The mountains go up and down, and sometimes there are none.
    ld hl, skyline
    ld bc, 64 * 256
_mountain:
    call random
    and 15
    sub 7
    add a, c
    jp p, _above
    xor a
_above:
    cp 22
    jr c, _below
    ld a, 21
_below:
    ld c, a
    ld (hl), a
    inc hl
    djnz _mountain
    ret
_centre:
    ; In the middle of square A & 3, give or take 1024
    and 3
    rrca
    rrca
    add a, $20 - 4
    ld d, a
    call random
    ld e, a
    call random
    and 7
    add a, d
    ld (hl), e
    inc hl
    ld (hl), a
    inc hl
    ret

; Remove all tanks, shells and bursts, and put the player to the middle of the world.
clear_objects:
    ld hl, player
    ld de, player + 1
    ld bc, hills - player - 1
    ld (hl), 0
    ldir
    ret

; --- Title -------------------------------------------------------------------

title_text:
    db 196, "PAD CHOOSE   A START", 0
    db 207, "A FIRE   B AIM   SELECT MAP", 0
    db 218, "FIRE FROM BEHIND A RIDGE", 0
TITLE_END:          equ 218
start_text:
    db "PRESS A", 0
text_campaign:
    db "CAMPAIGN   TASK ", 0
text_waves:
    db "ENDLESS WAVES", 0

LOGO_ROW:           equ 138
LOGO_COLUMN:        equ 16 - LOGO_WIDTH / 2 - 1
MENU_ROW:           equ 168
MENU_COLUMN:        equ 6

title:
    ld sp, STACK_TOP
    call stop_engine
    call stop_music
    ld a, 1
    ld (demo), a
    call clear_objects
    call clear_screen
    call clear_pictures
    xor a
    ld (static), a
    ld (choice), a
    call no_mission
    call make_world
    ld hl, GUN_HEIGHT + 500
    ld (cam_y), hl
    ld a, 3                         ; Some tanks to look at.
    ld (to_come), a
    ld (wave), a
    dec a
    ld (most), a
    ld a, (reached)
    ld (mission), a
    ; The name
    ld hl, logo_data
    ld b, LOGO_ROW
_row:
    ld c, LOGO_COLUMN
_tile:
    push hl
    call print_tile
    pop hl
    ld de, 8
    add hl, de
    ld a, c
    cp LOGO_COLUMN + LOGO_WIDTH
    jr nz, _tile
    ld a, b
    add a, 8
    ld b, a
    cp LOGO_ROW + 24
    jr nz, _row
    ld de, title_text
_text:
    ld a, (de)
    inc de
    ld b, a
    push af
    call print_centred
    pop af
    cp TITLE_END
    jr nz, _text
    call print_choice
    ld hl, song_title
    call play_music
    call new_presses
_loop:
    call spawn_wave
    call random                     ; Every world is different.
    ld hl, (cam_heading)
    ld de, 110
    add hl, de
    ld (cam_heading), hl
    call frame
    call choose
    call new_presses
    and BUTTONS_GO
    jr z, _loop
    call stop_music
    ld a, (choice)
    or a
    jp z, start_campaign
    jp start_game

start_campaign:
    call clear_objects
    jp start_mission

; Change the choice with the pad.
choose:
    ld a, (input_state)
    ld hl, old_input
    ld c, a
    xor (hl)
    and c
    ld (hl), c
    ld c, a                         ; New ones
    and 1 << BTN_UP | 1 << BTN_DOWN
    jr z, _same
    ld hl, choice
    ld a, (hl)
    xor 1
    ld (hl), a
    jr print_choice
_same:
    ld a, c
    and 1 << BTN_LEFT | 1 << BTN_RIGHT
    ret z
    ld a, (choice)
    or a
    ret nz
    ; Another mission, up to the last one that has been reached
    ld hl, mission
    bit BTN_LEFT, c
    jr nz, _less
    ld a, (reached)
    cp (hl)
    ret z
    inc (hl)
    jr print_choice
_less:
    ld a, (hl)
    dec a
    ret z
    ld (hl), a
print_choice:
    ld bc, MENU_ROW * 256 + MENU_COLUMN
    ld a, (choice)
    or a
    call _mark
    ld de, text_campaign
    call print
    ld a, (mission)
    call print_number
    ld bc, 256 * (MENU_ROW + 12) + MENU_COLUMN
    ld a, (choice)
    dec a
    call _mark
    ld de, text_waves
    jp print
_mark:
    ld hl, icon_mark
    jr z, _print
    ld hl, font_data                ; A space
_print:
    call print_tile
    inc c
    ret

; Print A, which is less than 100, with two digits.
print_number:
    ld d, '0' - 1
_ten:
    inc d
    sub 10
    jr nc, _ten
    add a, 10 + '0'
    ld e, a
    ld a, d
    call print_char
    ld a, e
    jp print_char

; --- Game --------------------------------------------------------------------

; The enemies get worse: each is one of the 4 kinds from number WAVE - 1 on.
enemy_kinds:
    db 0, 0, 0, 0, 1, 0, 3, 1, 2, 0, 3, 2, 1, 2, 3
LAST_KINDS:         equ 11          ; From wave 12 on.
MOST_ENEMIES:       equ 6           ; In a wave.

text_wave:
    db "ENEMIES AHEAD", 0
text_clear:
    db "ARMOUR REPAIRED", 0
text_over:
    db "GAME OVER", 0
text_record:
    db "NEW RECORD", 0
text_pause:
    db "PAUSE   B ENDS", 0

start_game:
    call clear_objects
    call no_mission
    xor a
    ld (demo), a
    ld a, ARMOUR
    ld (armour), a
    ld hl, kind_tank
    ld (player + E_KIND), hl
    call make_world
    call back_to_game
_wave:
    ; The next wave.
    ld hl, wave
    inc (hl)
    ld hl, wave_bcd
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ld a, (wave)
    cp MOST_ENEMIES
    jr c, _number
    ld a, MOST_ENEMIES
_number:
    ld (to_come), a
    ; Up to 2 at the same time at first, and then 3.
    ld a, (wave)
    cp 6
    ld a, 2
    jr c, _few
    ld a, ENEMIES
_few:
    ld (most), a
    ld de, text_wave
    call show_message
    ld a, 60
    ld (spawn_time), a
    ld a, SFX_WAVE
    call play_sfx
_frame:
    call frame
    call game_buttons
    ld a, (armour)
    or a
    jp z, game_over
    call spawn
    jr c, _frame
    ; All of them are gone.
    ld b, 20
    call frames
    ld a, (armour)
    or a
    jp z, game_over
    call add_score
    ld a, (armour)
    add a, 3
    cp ARMOUR
    jr c, _armour
    ld a, ARMOUR
_armour:
    ld (armour), a
    ld de, text_clear
    call show_message
    ld a, SFX_CLEAR
    call play_sfx
    ld b, 50
    call frames
    jp _wave

; Start stops the game, and Select shows the map.
game_buttons:
    ld hl, presses                  ; step_player needs the others.
    bit BTN_START, (hl)
    jp nz, pause
    bit BTN_SELECT, (hl)
    ret z
    jp show_map

; The same as spawn for the title, which already has the number of a mission.
spawn_wave:
    ld hl, mission
    ld a, (hl)
    push af
    ld (hl), 0
    call spawn
    pop af
    ld (mission), a
    ret

; Send the next enemy when there is room.  Carry if there are any left.
spawn:
    ld ix, enemies
    ld bc, ENEMIES * 256
    ld de, E_SIZE
    ld hl, 0                        ; Address of a free one
_enemy:
    ld a, (ix + E_STATE)
    or a
    jr nz, _used
    push ix
    pop hl
    jr _next
_used:
    inc c
_next:
    add ix, de
    djnz _enemy
    ld a, (to_come)
    ld b, a
    add a, c
    ld (enemies_left), a
    ret z
    ld a, b
    or a
    scf
    ret z
    ld a, (most)
    cp c
    scf
    ret z
    ld a, (spawn_time)
    or a
    jr z, _now
    dec a
    ld (spawn_time), a
    scf
    ret
_now:
    ld a, 75                        ; Pictures until the next one
    ld (spawn_time), a
    push hl
    pop ix
    push ix
    ld b, E_SIZE
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    ld a, (endless)
    or a
    jr nz, _always
    ld hl, to_come
    dec (hl)
_always:
    ld a, (mission)
    or a
    jr z, _wave
    ; The next one on the list
    ld hl, (spawn_next)
    ld b, (hl)
    inc hl
    ld a, (endless)
    or a
    jr z, _listed
    ld a, (hl)
    inc a
    jr nz, _listed
    dec hl
    dec hl
    dec hl
_listed:
    ld (spawn_next), hl
    ld a, b
    and $78
    ld (spawn_hill), a
    ld a, b
    and 7
    jr _kind
_wave:
    ld a, (wave)
    dec a
    cp LAST_KINDS
    jr c, _kinds
    ld a, LAST_KINDS
_kinds:
    ld hl, enemy_kinds
    call add_hl_a
    call random
    and 3
    call add_hl_a
    ld a, (hl)
_kind:
    push af
    rlca                            ; They take 16 bytes each.
    rlca
    rlca
    rlca
    ld hl, kind_tank
    call add_hl_a
    ld (ix + E_KIND), l
    ld (ix + E_KIND + 1), h
    push hl
    pop iy
    ld a, (iy + KIND_HEALTH)
    ld (ix + E_HEALTH), a
    pop af
    cp IS_GUN
    jr z, _gun
    cp IS_TRUCK
    jr z, _truck
    ; Behind a hill that is far away.
    ld b, 20
_try:
    push bc
    call random_hill
    call hill_distance
    pop bc
    cp 52
    jr nc, _far
    djnz _try
_far:
    call behind_hill
    push ix
    pop de
    inc de
    inc de                          ; E_X
    ld hl, E_TX - 2
    add hl, de
    ld bc, 4
    ldir
    call move_tank                  ; This looks at the ground.
    call look
    ld a, (ix + E_BEARING + 1)
    ld (ix + E_HEADING + 1), a
    ld (ix + E_TURRET + 1), a
    call new_place
_ready:
    call look
    pop ix
    scf
    ret
_gun:
    ; On the ridge of its hill
    push ix
    pop de
    inc de
    inc de
    ld a, (spawn_hill)
    ld hl, hills + H_X
    call add_hl_a
    ld bc, 4
    ldir
    call move_tank
    ld (ix + E_SLOPE), 0            ; It stands level.
    ld (ix + E_STATE), ST_STAND
    jr _ready
_truck:
    ld hl, ROAD_START
    ld (ix + E_X), l
    ld (ix + E_X + 1), h
    ld (ix + E_Z + 1), ROAD_Z / 256
    ld hl, ROAD_END
    ld (ix + E_TX), l
    ld (ix + E_TX + 1), h
    ld (ix + E_TZ + 1), ROAD_Z / 256
    ld (ix + E_HEADING + 1), $40
    ld (ix + E_TURRET + 1), $40
    call new_place
    jr _ready

pause:
    call new_presses
    call stop_engine
    ld de, text_pause
    call show_message
_wait:
    call new_presses
    bit BTN_START - 4, a
    jr nz, _go_on
    bit BTN_B - 4, a
    jr z, _wait
    jp title
_go_on:
    xor a
    ld (message_time), a
    ld (ticks), a
    ret

game_over:
    call stop_engine
    ld a, SFX_BOOM
    call play_sfx
    ld de, text_over
    call show_message
    ld a, 60
    ld (shake), a
    ld b, 30
    call frames
    ld hl, song_over
    call play_music
    ; A new record?
    ld hl, (best)
    ld de, (score)
    or a
    sbc hl, de
    jr nc, _no_record
    ld (best), de
    ld hl, $A55B                    ; See boot.  Carry is set.
    sbc hl, de
    ld (best_check), hl
    ld de, text_record
    call show_message
_no_record:
    ld b, 40
    call frames
    call new_presses
    ld de, start_text
    call show_message
_wait:
    ld a, 90
    ld (message_time), a
    call frame
    call new_presses
    and BUTTONS_GO
    jr z, _wait
    jp title
