; --- Title -------------------------------------------------------------------

MENU_ROW:           equ 144
MENU_COLUMN:        equ 9
MENU_LINES:         equ 3
BEST_ROW:           equ 224
RECORD_MARK:        equ $C35A
GOALS:              equ 3

logo_text:
    db "PING"
solo_text:
    db "SOLO  SECTOR ", 0
hunt_text:
    db "HUNT  FIRST TO ", 0
help_line:
    db "HOW TO PLAY", 0
best_text:
    db "BEST  ", 0
goals:
    db 3, 5, 7

; The records survive a reset, but not turning off the power.
check_records:
    ld hl, (record_mark)
    ld de, RECORD_MARK
    or a
    sbc hl, de
    jr nz, _new
    ld a, (record_sector)
    cp SECTORS
    ret c
_new:
    ld (record_mark), de
    ld hl, 0
    ld (record_score), hl
    xor a
    ld (record_sector), a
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
    dec a
    jr nz, _changed
    ld hl, goal_choice
    ld c, GOALS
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
    dec a
    jp z, hunt_match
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
    ld de, help_line
    ld bc, 256 * (MENU_ROW + 32) + MENU_COLUMN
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

help_text:
    db "A       PING. ALL HEAR IT", 0
    db "B       TORPEDO", 0
    db "SELECT  WHERE AM I? IN A HUNT", 0
    db "START   PAUSE", 0
    db "HOLD A DIRECTION FOR A SECOND", 0
    db "AND YOU GET FAST, BUT LOUD.", 0
    db 0
help_things:
    db SPRITE_CRATE, "CRATE: AIR AND A TORPEDO", 0
    db SPRITE_HATCH + 1, "HATCH: NEEDS ALL CRATES", 0
    db SPRITE_MINE, "MINE: KEEP AWAY", 0
    db SPRITE_HUNTER, "HUNTER: FOLLOWS NOISE", 0
    db SPRITE_BUOY, "BUOY: PINGS AND CALLS THEM", 0
    db 0

help:
    call clear_screen
    ld de, help_line
    ld b, 16
    call print_centred
    ld de, help_text
    ld b, 40
_line:
    ld a, (de)
    or a
    jr z, _lines_done
    ld c, 1
    call _print
    jr _line
_lines_done:
    ld de, help_things
    ld b, 144
_thing:
    ld a, (de)
    inc de
    or a
    jr z, _shown
    push de
    push bc
    ld d, a
    ld a, b
    add a, 4
    ld b, a
    ld c, 20
    ld e, LEVEL_MAX
    call xor_sprite
    pop bc
    pop de
    ld c, 5
    call _print
    jr _thing
_shown:
    call show_screen
    call wait_button
    jp title
_print:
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

; --- Solo --------------------------------------------------------------------

HULL:               equ 3
START_TORPEDOES:    equ 3
START_AIR:          equ 99

sector_text:
    db "SECTOR ", 0
hints:
    dw hint1, hint2, hint3, hint4, hint5, hint6, hint7
    dw hint12 - 1, hint9, hint12 - 1, hint12 - 1, hint12
hint1:
    db "FIND THE CRATE, THEN THE HATCH", 0
hint2:
    db "MINES ARE PATIENT", 0
hint3:
    db "SOMEONE HEARS YOUR PINGS", 0
hint4:
    db "SOME MINES DRIFT", 0
hint5:
    db "THE BUOY CALLS THE HUNTER", 0
hint6:
    db "A TORPEDO IS A DECOY AS WELL", 0
hint7:
    db "THERE ARE TWO OF THEM", 0
hint9:
    db "ROCK STOPS EVERY PING", 0
hint12:                             ; The 0 before it is for sectors without a hint.
    db "THE LAST ONE. BE QUIET", 0
pause_text:
    db "PAUSED", 0
lost_text:
    db "LOST IN SECTOR ", 0
air_text:
    db "OUT OF AIR IN SECTOR ", 0
won_text:
    db "YOU FOUND THE WAY OUT", 0
score_text:
    db "SCORE  ", 0
pings_text:
    db "PINGS  ", 0
record_text:
    db "NEW RECORD", 0
solo_bar:
    db "     &   *0/0   AIR 99     00000"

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
    add a, a
    ld hl, hints
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld b, 128
    call print_centred
    call show_screen
    ld a, (sector)
    ld hl, sectors
    call cave_data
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
    ld hl, song_won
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

; HL = data of cave A in the table HL.
cave_data:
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
    cp OBJ_HUNTER
    jr nz, _no_hunter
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

round_text:
    db "ROUND ", 0
win1_text:
    db "PLAYER 1 WINS", 0
win2_text:
    db "PLAYER 2 WINS", 0
hunt_bar:
    db "P1 0  &                  &  0 P2"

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
