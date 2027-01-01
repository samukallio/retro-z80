; --- Title -------------------------------------------------------------------

MENU_ROW:           equ 136
MENU_COLUMN:        equ 9
MENU_LINES:         equ 5
BEST_ROW:           equ 224
RECORD_MARK:        equ $C35A
GOALS:              equ 3
RIVALS:             equ 4           ; A human, and three computers.

; The records survive a reset, but not turning off the power.
check_records:
    ld hl, (record_mark)
    ld de, RECORD_MARK
    or a
    sbc hl, de
    jr nz, _new
    ld a, (record_sector)
    cp SECTORS
    jr nc, _new
    ld a, (record_rival)
    cp RIVALS
    ret c
_new:
    ld (record_mark), de
    ld hl, 0
    ld (record_score), hl
    xor a
    ld (record_sector), a
    ld (record_rival), a
    ret

title:
    ld sp, STACK_TOP
    xor a
    ld (hunt), a
    call make_logo
    ; At first, all of it can be seen.
    ld hl, OUTLINE + MAP_TOP * 32
    ld de, SHADOW + MAP_TOP * 32
    ld bc, $2000 - MAP_TOP * 32
    ldir
    ld hl, LIGHT + 64
    ld de, LIGHT + 65
    ld bc, $0400 - 65
    ld (hl), LIGHT_MAX
    ldir
    ld de, best_text
    ld bc, BEST_ROW * 256 + 10
    call print
    push bc
    ld hl, (record_score)
    call print_number
    pop bc
    call draw_menu
    call show_screen
    ld hl, song_title
    call play_music
    ld a, 60
    ld (air_frames), a
_loop:
    call title_rings
    call present
    call any_press
    ld e, a
    and BUTTONS_GO
    jr nz, _go
    ld a, e
    and BUTTONS_MOVE
    jr z, _loop
    ; Remove the menu and draw it again, because the rings may be on top of it.
    push de
    call draw_menu
    pop de
    ld hl, menu_line
    ld a, (hl)
    bit BTN_DOWN, e
    jr z, _not_down
    inc a
_not_down:
    bit BTN_UP, e
    jr z, _not_up
    dec a
_not_up:
    cp MENU_LINES
    jr c, _line
    cp 128
    sbc a, a
    jr c, _line0
    ld a, MENU_LINES - 1
    jr _line
_line0:
    xor a
_line:
    ld (hl), a
    ; Left and right change the option.
    ld hl, sector
    ld d, a
    ld a, (record_sector)
    inc a
    ld c, a
    ld a, d
    or a
    jr z, _option
    ld hl, goal_choice
    ld c, GOALS
    dec a
    jr z, _option
    ld hl, record_rival
    ld c, RIVALS
    dec a
    jr nz, _changed
_option:
    ld a, (hl)
    bit BTN_RIGHT, e
    jr z, _not_right
    inc a
    cp c
    jr c, _not_right
    xor a
_not_right:
    bit BTN_LEFT, e
    jr z, _not_left
    dec a
    jp p, _not_left
    ld a, c
    dec a
_not_left:
    ld (hl), a
_changed:
    call draw_menu
    ld a, SFX_TICK
    call play_sfx
    jr _loop
_go:
    call stop_music
    ld a, SFX_PING
    call play_sfx
    ld a, (menu_line)
    or a
    jp z, solo
    cp 3
    jp c, hunt_match
    jp z, listen
    jp help

; A ring every few seconds, from a random place.
title_rings:
    ld hl, air_frames
    inc (hl)
    ld a, (hl)
    cp 70
    jr c, _move
    ld (hl), 0
    call random
    and $DF
    add a, 16
    ld c, a
    call random
    and $7F
    add a, 24
    ld b, a
    ld de, $FF00 + 190
    ld a, RING_QUIET
    call start_ring
_move:
    call update_rings
    call light_hits
    ; It fades slowly.
    ld a, (blink)
    and 3
    ret nz
    jp fade_cells

draw_menu:
    ld de, solo_text
    ld bc, MENU_ROW * 256 + MENU_COLUMN
    call print
    ld a, (sector)
    inc a
    call print_two
    ld de, hunt_text
    ld bc, 256 * (MENU_ROW + 16) + MENU_COLUMN
    call print
    ld a, (goal_choice)
    ld hl, goals
    call add_hl_a
    ld a, (hl)
    add a, '0'
    call print_char
    ld de, rival_line
    ld bc, 256 * (MENU_ROW + 32) + MENU_COLUMN
    call print
    ld a, (record_rival)
    ld hl, rival_names
    call table_word
    ex de, hl
    call print
    ld de, listen_text
    ld bc, 256 * (MENU_ROW + 48) + MENU_COLUMN
    call print
    ld de, help_line
    ld bc, 256 * (MENU_ROW + 64) + MENU_COLUMN
    call print
    ld a, (menu_line)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, MENU_ROW
    ld b, a
    ld c, MENU_COLUMN - 2
    ld a, '>'
    jp print_char

; Print A with two digits at row B, byte column C.
print_two:
    push bc
    ld de, digits
    call two_digits
print_digits:
    xor a
    ld (de), a
    pop bc
    ld de, digits
    jp print

; Print HL there, with five digits.
print_number:
    push bc
    ld de, digits
    call five_digits
    jr print_digits

; The name of the game as a cave: every pixel of the letters is a point of it.
make_logo:
    ld hl, HEIGHTS
    ld b, 0
_row:
    ld c, 0
_point:
    push hl
    push bc
    ld d, HEIGHT_WATER
    ld a, b
    sub 3
    cp 8
    jr nc, _height
    ld e, a                         ; Row of the letter
    ld a, c
    cp 32
    jr nc, _height
    rrca
    rrca
    rrca
    and 3
    ld hl, logo_text
    call add_hl_a
    ld a, (hl)
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, e
    ld de, font_data
    add hl, de
    call add_hl_a
    ld e, (hl)
    ld a, c
    and 7
    ld hl, bits
    call add_hl_a
    ld a, (hl)
    ld d, HEIGHT_WATER
    and e
    jr z, _height
    ld d, 56
_height:
    call random
    and $1F
    sub $10
    add a, d
    pop bc
    pop hl
    ld (hl), a
    inc hl
    inc c
    ld a, c
    cp HEIGHT_COLUMNS
    jr nz, _point
    inc b
    ld a, b
    cp HEIGHT_ROWS
    jr nz, _row
    jp make_outline

; --- Help --------------------------------------------------------------------

help:
    call clear_screen
    ld de, help_line
    ld b, 8
    call print_centred
    ld de, help_text
    ld b, 32
_line:
    ld a, (de)
    or a
    jr z, _lines_done
    ld c, 1
    call print_line
    jr _line
_lines_done:
    ld de, help_things
    ld b, 136
    call show_things
    call show_screen
    call wait_button
    jp title

; A list of sprites with texts at DE, up to a 255, from row B on.
show_things:
    ld a, (de)
    inc de
    inc a
    ret z
    dec a
    push de
    push bc
    jr z, _no_sprite
    ld d, a
    ld a, b
    add a, 4
    ld b, a
    ld c, 20
    ld e, LEVEL_MAX
    call xor_sprite
_no_sprite:
    pop bc
    pop de
    ld c, 5
    call print_line
    jr show_things

; Print DE at row B, column C.  Then B is the next line.
print_line:
    call print
    call empty_queue                ; It would be too much at once, and show_screen shows it all.
    ld a, b
    add a, 16
    ld b, a
    ret

; Wait until someone presses A, B or Start.
wait_button:
    call present
    call any_press
    and BUTTONS_GO + $20
    jr z, wait_button
    ret

; --- The sounds --------------------------------------------------------------

LISTEN_ROW:         equ 24
LISTEN_NEAR:        equ 24          ; Distances in pixels
LISTEN_FAR:         equ 104
LISTEN_ENGINE:      equ 10          ; The first ones are echoes, see echo_data.

listen:
    call clear_screen
    ld de, listen_text
    ld b, 8
    call print_centred
    ld de, listen_things
    ld b, LISTEN_ROW
    call show_things
    ld de, listen_keys
    ld b, 232
    call print_centred
    xor a
    ld (listen_line), a
    call _cursor
    call show_screen
_loop:
    call present
    call any_press
    ld e, a
    bit BTN_START, a
    jp nz, title
    and $30                         ; A or B
    jr nz, _play
    ld a, e
    and 12                          ; Up or down
    jr z, _loop
    push de
    call _cursor
    pop de
    ld hl, listen_line
    bit BTN_DOWN, e
    jr nz, _down
    ld a, (hl)
    dec a
    jp p, _line
    ld a, LISTEN_COUNT - 1
    jr _line
_down:
    ld a, (hl)
    inc a
    cp LISTEN_COUNT
    jr c, _line
    xor a
_line:
    ld (hl), a
    call _cursor
    ld a, SFX_TICK
    call play_sfx
    jr _loop
_cursor:
    ld a, (listen_line)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, LISTEN_ROW
    ld b, a
    ld c, 0
    ld a, '>'
    jp print_char
_play:
    ; A = near, B = far.
    ld a, LISTEN_NEAR
    bit BTN_A, e
    jr nz, _distance
    ld a, LISTEN_FAR
_distance:
    ld (listen_far), a
    ld a, (listen_line)
    cp LISTEN_ENGINE
    jr z, _engine
    jr nc, _alarm
    ; The ping, and the echo when the ring would be there.
    ld a, SFX_PING
    call play_sfx
    ld a, (listen_far)
    ld e, a
    push de
    srl a
    ld b, a
    call present_many
    pop de
    ld a, (listen_line)
    or a
    jr z, _rock
    call play_echo
    jr _loop
_rock:
    ; It is never a single one.
    ld b, 9
_crackle:
    push bc
    push de
    xor a
    call play_echo
    ld b, 2
    call present_many
    pop de
    ld a, e
    add a, 4
    ld e, a
    pop bc
    djnz _crackle
    jp _loop
_engine:
    ld b, 3
_beat:
    push bc
    ld a, (listen_far)
    call play_throb
    ld a, (throb_wait)
    ld b, a
    call present_many
    pop bc
    djnz _beat
    jp _loop
_alarm:
    add a, SFX_GROWL - LISTEN_ENGINE - 1
    call play_sfx
    jp _loop

; --- Solo --------------------------------------------------------------------

HULL:               equ 3
START_TORPEDOES:    equ 3
START_AIR:          equ 99

solo:
    ld hl, 0
    ld (score), hl
    ld (pings), hl
    ld a, HULL
    ld (hull), a
    ld a, START_TORPEDOES
    ld (torpedoes_left), a
_sector:
    ; The name of the sector stays on the screen while the cave is made.
    call clear_screen
    ld de, sector_text
    ld bc, 104 * 256 + 11
    call print
    ld a, (sector)
    inc a
    call print_two
    ld a, (sector)
    ld hl, hints
    call table_word
    ex de, hl
    ld b, 128
    call print_centred
    call show_screen
    ld a, (sector)
    ld hl, sectors
    call table_word
    ld a, (hl)
    inc hl
    push hl
    call make_cave
    pop hl
    call load_objects
    xor a
    ld (crates), a
    ld (outcome), a
    ld (end_timer), a
    ld a, START_AIR
    ld (air), a
    ld a, 50
    ld (air_frames), a
    ; Later hunters are faster.
    ld a, (sector)
    add a, a
    add a, a
    add a, a
    add a, 100
    ld (hunter_speed), a
    ld hl, solo_bar
    ld de, BAR
    ld bc, 32
    ldir
    ld b, 60
    call present_many
    call show_screen
    ; The first look is free.
    ld a, SFX_PING
    call play_sfx
    ld ix, objects
    call position
    ld de, FULL_RADIUS
    ld a, RING_QUIET
    call start_ring
_frame:
    call solo_bar_values
    call game_frame
    call check_pause
    call use_air
    ld a, (outcome)
    or a
    jr z, _frame
    ld hl, end_timer
    dec (hl)
    jr nz, _frame
    dec a                           ; END_DONE
    jr nz, _lost
    ; 200 points, and 5 for every second.
    ld a, (air)
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, de
    ld de, 200
    add hl, de
    ex de, hl
    call add_score
    ld hl, hull
    ld a, (hl)
    cp HULL
    jr nc, _full
    inc (hl)
_full:
    ld hl, sector
    ld a, (hl)
    inc a
    cp SECTORS
    jr z, _won
    ld (hl), a
    ld hl, record_sector
    cp (hl)
    jp c, _sector
    ld (hl), a
    jp _sector
_won:
    ld de, won_text
    ld hl, song_finale
    jr solo_result
_lost:
    dec a                           ; END_HIT
    ld de, lost_text
    jr z, _result
    ld de, air_text
_result:
    ld hl, song_lost

; Text DE and song HL.
solo_result:
    push hl
    push de
    call clear_screen
    pop de
    ld b, 72
    push de
    call print_centred
    pop hl
    ld de, won_text
    or a
    sbc hl, de
    jr z, _no_number
    ld a, (sector)
    inc a
    call print_two
_no_number:
    ld de, score_text
    ld bc, 104 * 256 + 10
    call print
    ld hl, (score)
    call print_number
    ld de, pings_text
    ld bc, 120 * 256 + 10
    call print
    ld hl, (pings)
    call print_number
    ld de, best_text
    ld bc, 136 * 256 + 10
    call print
    inc c
    ld hl, (score)
    ld de, (record_score)
    or a
    sbc hl, de
    jr c, _no_record
    jr z, _no_record
    add hl, de
    ld (record_score), hl
    push bc
    ld de, record_text
    ld b, 168
    call print_centred
    pop bc
_no_record:
    ld hl, (record_score)
    call print_number
    pop hl

; Show the result with the song HL, until someone goes on.
show_result:
    push hl
    call show_screen
    pop hl
    call play_music
    ld b, 30
    call present_many
    call wait_button
    call stop_music
    jp title

; HL = word A in the table HL, for example the data of a cave.
table_word:
    add a, a
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Put the things from the list at HL into the cave.  The submarine is the first one.
load_objects:
    ld ix, objects
    ld c, 0                         ; Number
    xor a
    ld (crates_total), a
_object:
    ld a, (hl)
    inc hl
    or a
    ret z
    ld (ix + O_TYPE), a
    cp OBJ_CRATE
    jr nz, _no_crate
    ld a, (crates_total)
    inc a
    ld (crates_total), a
_no_crate:
    ld a, (hl)
    inc hl
    call place_object
    jr _object

; Object IX gets the number C, and comes to the tile A.  Then IX and C are the next ones.
place_object:
    ld (ix + O_NUMBER), c
    ld b, a
    and $F0
    add a, MAP_TOP + 8
    ld (ix + O_Y + 1), a
    ld (ix + O_SY), a
    ld d, a
    ld a, b
    rlca
    rlca
    rlca
    rlca
    and $F0
    add a, 8
    ld (ix + O_X + 1), a
    ld (ix + O_SX), a
    ld e, a
    ld a, (ix + O_TYPE)
    cp OBJ_SERPENT
    jr nc, _swims
    cp OBJ_HUNTER
    jr nz, _no_hunter
_swims:
    ld (ix + O_GOAL_X), e
    ld (ix + O_GOAL_Y), d
    jr _next
_no_hunter:
    cp OBJ_HATCH
    jr nz, _no_hatch
    ld (ix + O_TIMER), 1
_no_hatch:
    cp OBJ_BUOY
    jr nz, _next
    ld a, c                         ; Not all at the same time.
    add a, a
    add a, a
    add a, a
    add a, 60
    ld (ix + O_TIMER), a
_next:
    inc c
    ld de, O_SIZE
    add ix, de
    ret

solo_bar_values:
    ld hl, BAR
    ld a, (hull)
    ld c, a
    ld b, HULL
_hull:
    ld a, c
    sub 1
    ld c, a
    ld a, '#'
    jr nc, _intact
    ld c, 0
    ld a, ' '
_intact:
    ld (hl), a
    inc l
    djnz _hull
    ld a, (torpedoes_left)
    add a, '0'
    ld (BAR + 6), a
    ld a, (crates)
    add a, '0'
    ld (BAR + 10), a
    ld a, (crates_total)
    add a, '0'
    ld (BAR + 12), a
    ld de, BAR + 20
    ld a, (air)
    call two_digits
    ld hl, (score)
    ld de, BAR + 27
    jp five_digits

; One second less every 50 frames.
use_air:
    ld a, (outcome)
    or a
    ret nz
    ld hl, air_frames
    dec (hl)
    ret nz
    ld (hl), 50
    ld hl, air
    dec (hl)
    ld a, (hl)
    jr z, _empty
    cp 16
    ret nc
    ld a, SFX_TICK
    jp play_sfx
_empty:
    ld a, END_AIR
    ld iy, objects
    jp lose_sub

; Start stops the game, and B leaves it then.
check_pause:
    call any_press
    bit BTN_START, a
    ret z
    call _text
_wait:
    call present
    call any_press
    bit BTN_B, a
    jp nz, title
    and BUTTONS_GO
    jr z, _wait
_text:
    ld de, pause_text
    ld b, 128
    jp print_centred

; --- Hunt --------------------------------------------------------------------

hunt_match:
    ld a, (goal_choice)
    ld hl, goals
    call add_hl_a
    ld a, (hl)
    ld (goal), a
    ld hl, 0
    ld (wins), hl
    xor a
    ld (score), a                   ; Here, it counts the rounds.
_round:
    call clear_screen
    ld de, round_text
    ld bc, 104 * 256 + 12
    call print
    ld hl, score
    inc (hl)
    ld a, (hl)
    call print_two
    call show_screen
    ld a, 1
    ld (hunt), a
    call random
    and ARENAS - 1
    ld e, a
    add a, a
    add a, e
    ld hl, arenas
    call add_hl_a
    ld a, (hl)
    inc hl
    push hl
    call make_cave
    pop hl
    ; The submarines start in opposite corners.
    ld ix, objects
    ld (ix + O_TYPE), OBJ_SUB
    ld (ix + O_SIZE + O_TYPE), OBJ_SUB
    ld b, (hl)
    inc hl
    call random
    rra
    push af
    call c, flip_right
    pop af
    rra
    call c, flip_down
    ld c, 0
    push hl
    call _put
    call flip_right
    call flip_down
    call _put
    ; The buoy is in the middle.
    ld (ix + O_TYPE), OBJ_BUOY
    ld b, $77
    call _put
    ld iy, objects + 2 * O_SIZE
    ld (iy + O_X + 1), 128
    ld (iy + O_TIMER), 50
    ; A mine in every quarter.
    pop hl
    ld b, (hl)
    call _put_mine
    call flip_right
    call _put_mine
    call flip_down
    call _put_mine
    call flip_right
    call _put_mine
    ld a, HUNT_BUOY_SECONDS
    ld (air), a
    xor a
    ld (outcome), a
    ld (end_timer), a
    ld h, a
    ld l, a
    ld (dead), hl
    call rival_starts
    ; Both can see where they start.
    ld a, ECHO_TIME - 50
    ld (objects + O_SEEN), a
    ld (objects + O_SIZE + O_SEEN), a
    ld a, (objects + O_SX)
    rla
    sbc a, a
    and 1
    ld (objects + O_LEFT), a
    ld (objects + O_SLEFT), a
    xor 1
    ld (objects + O_SIZE + O_LEFT), a
    ld (objects + O_SIZE + O_SLEFT), a
    ld hl, hunt_bar
    ld de, BAR
    ld bc, 32
    ldir
    ld b, 40
    call present_many
    call show_screen
_frame:
    call hunt_bar_values
    call game_frame
    call check_pause
    ld a, (outcome)
    or a
    jr z, _frame
    ld hl, end_timer
    dec (hl)
    ld a, (hl)
    jr z, _over
    cp 118
    jr nz, _frame
    ; Show where the other one was.
    ld ix, objects
    call reveal
    ld ix, objects + O_SIZE
    call reveal
    jr _frame
_over:
    ; Everyone who was hit is a point for the other one, unless it was both.
    ld hl, (dead)
    ld a, h
    or a
    jr z, _not_2
    ld a, l
    or a
    jr nz, _points_done
    ld hl, wins
    inc (hl)
    jr _points_done
_not_2:
    ld hl, wins + 1
    inc (hl)
_points_done:
    ld a, (goal)
    ld b, a
    ld a, (wins)
    ld de, win1_text
    cp b
    jr z, _won
    ld a, (wins + 1)
    ld de, win2_text
    cp b
    jp nz, _round
    ld a, (record_rival)
    or a
    jr z, _won
    ld de, win3_text
_won:
    push de
    call clear_screen
    pop de
    ld b, 104
    call print_centred
    ld bc, 128 * 256 + 14
    ld a, (wins)
    add a, '0'
    call print_char
    inc c
    ld a, '-'
    call print_char
    inc c
    ld a, (wins + 1)
    add a, '0'
    call print_char
    ld hl, song_won
    ld a, (wins)
    ld b, a
    ld a, (wins + 1)
    cp b
    jp c, show_result
    ld a, (record_rival)
    or a
    jp z, show_result
    ld hl, song_lost
    jp show_result

_put_mine:
    ld (ix + O_TYPE), OBJ_MINE
_put:
    push bc
    ld a, b
    call place_object
    ld a, c
    pop bc
    ld c, a
    ret

; B = the tile on the other side of an arena.
flip_right:
    ld a, b
    xor $0F
    ld b, a
    ret
flip_down:
    ld a, b
    xor $F0
    sub $10
    ld b, a
    ret

hunt_bar_values:
    ld a, (wins)
    add a, '0'
    ld (BAR + 3), a
    ld a, (wins + 1)
    add a, '0'
    ld (BAR + 28), a
    ld a, (objects + O_LOAD)
    ld hl, BAR + 6
    call _torpedo
    ld a, (objects + O_SIZE + O_LOAD)
    ld hl, BAR + 25
    call _torpedo
    ld de, BAR + 15
    ld a, (air)
    jp two_digits
_torpedo:
    ; It is there when it can be fired.
    or a
    ld a, '&'
    jr z, _ready
    ld a, ' '
_ready:
    ld (hl), a
    ret
