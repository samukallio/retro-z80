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

; Remove all tanks, shells and bursts.
clear_objects:
    ld hl, enemies
    ld de, enemies + 1
    ld bc, hills - enemies - 1
    ld (hl), 0
    ldir
    ret

; --- Title -------------------------------------------------------------------

title_text:
    db 148, "H U L L   D O W N", 0
    db 188, "PAD DRIVE   A FIRE   B AIM", 0
    db 176, "FIRE FROM BEHIND A RIDGE", 0
    db 204
start_text:
    db "PRESS A", 0

title:
    ld sp, STACK_TOP
    ld a, 1
    ld (demo), a
    call clear_objects
    call clear_screen
    call make_world
    ld hl, GUN_HEIGHT + 500
    ld (cam_y), hl
    ld a, 3                         ; Some tanks to look at.
    ld (to_come), a
    ld (wave), a
    ; The first picture still erases the radar of the last game, where the text will be.
    ld b, 2
    call frames
    ld de, title_text
_text:
    ld a, (de)
    inc de
    ld b, a
    push af
    call print_centred
    pop af
    cp 204
    jr nz, _text
    ld hl, song_title
    call play_music
    call new_presses
_loop:
    call spawn
    call random                     ; Every world is different.
    ld hl, (cam_heading)
    ld de, 110
    add hl, de
    ld (cam_heading), hl
    call frame
    call new_presses
    and BUTTONS_GO
    jr z, _loop
    jp start_game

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
    call stop_music
    call clear_objects
    call clear_screen
    xor a
    ld (demo), a
    ld a, ARMOUR
    ld (armour), a
    ld hl, kind_tank
    ld (player + E_KIND), hl
    call make_world
    call draw_panel
    call new_presses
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
    ld de, text_wave
    call show_message
    ld a, 60
    ld (spawn_time), a
    ld a, SFX_WAVE
    call play_sfx
_frame:
    call frame
    ld hl, presses                  ; step_player needs the others.
    bit BTN_START, (hl)
    call nz, pause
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
    ; Up to 2 at the same time at first, and then 3.
    ld a, (wave)
    cp 6
    ld a, 2
    jr c, _few
    ld a, ENEMIES
_few:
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
    ld hl, to_come
    dec (hl)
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
    call look
    pop ix
    scf
    ret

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
