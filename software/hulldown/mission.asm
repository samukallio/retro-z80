; --- Campaign ----------------------------------------------------------------
;
; A campaign is a row of missions, each with its own hills, enemies and goal.  The endless waves are mission 0.

GOAL_DESTROY:       equ 0           ; Nobody is left.  This is also the goal of a wave.
GOAL_DEFEND:        equ 1           ; The same, and the building still stands.
GOAL_CONVOY:        equ 2           ; The same, and fewer than M_MAX trucks have escaped.
GOAL_SCOUT:         equ 3           ; Stand next to M_MAX masts, one after the other.
GOAL_RAID:          equ 4           ; The building is destroyed.

M_GOAL:             equ 0
M_LEVEL:            equ 1           ; The same as the number of a wave: how well the enemies shoot.
M_MOST:             equ 2           ; Enemies at the same time
M_FIRST:            equ 3           ; Those that are there at the start
M_FLAGS:            equ 4           ; 1 = fog, 2 = there are always more enemies.
M_MAX:              equ 5
M_SEED:             equ 6           ; For the hills
M_PLACES:           equ 7           ; Places of the building, or of the masts: high bytes of X and Z.
M_SITE:             equ 9           ; Kind of the building, or 0.
M_LIST:             equ 11          ; Enemies: a kind, and for a gun its hill * 8.  If there are always more,
M_TEXT:             equ 13          ; the last three come again and again.
M_SIZE:             equ 16
MISSIONS:           equ 10

MISSION macro goal, level, most, first, flags, max, seed, places, kind, list, text
    db goal, level, most, first, flags, max, seed
    dw places, kind, list, text
    db 0
    endm

missions:
    MISSION GOAL_DESTROY, 1, 1, 0, 0, 0, 23, 0, 0, list_1, text_1
    MISSION GOAL_CONVOY, 2, 3, 1, 0, 2, 41, 0, 0, list_2, text_2
    MISSION GOAL_DEFEND, 2, 2, 0, 0, 0, 77, place_near, kind_station, list_3, text_3
    MISSION GOAL_SCOUT, 3, 2, 0, 2, 3, 91, places_4, kind_post, list_4, text_4
    MISSION GOAL_DESTROY, 3, 3, 3, 0, 0, 12, 0, 0, list_5, text_5
    MISSION GOAL_DESTROY, 3, 2, 0, 1, 0, 58, 0, 0, list_6, text_6
    MISSION GOAL_RAID, 4, 3, 2, 2, 0, 105, place_far, kind_depot, list_7, text_7
    MISSION GOAL_CONVOY, 5, 3, 1, 0, 2, 33, 0, 0, list_8, text_8
    MISSION GOAL_DEFEND, 5, 3, 0, 0, 0, 64, place_near, kind_station, list_9, text_9
    MISSION GOAL_RAID, 6, 3, 2, 3, 0, 119, place_far, kind_headquarters, list_10, text_10

; Hills do not reach the corners of their squares, which are multiples of $40 here.
place_near:
    db $00, $10
place_far:
    db $40, $40
places_4:
    db $40, $40, $C0, $80, $80, $C0

IS_TANK:            equ 0
IS_SCOUT:           equ 1
IS_HEAVY:           equ 2
IS_HUNTER:          equ 3
IS_GUN:             equ 4
IS_TRUCK:           equ 5

list_1:
    db IS_TANK, IS_TANK, 255
list_2:
    db IS_TRUCK, IS_TRUCK, IS_TANK, IS_TRUCK, IS_TRUCK, 255
list_3:
    db IS_TANK, IS_SCOUT, IS_TANK, IS_TANK, 255
list_4:
    db IS_TANK, IS_SCOUT, IS_TANK, IS_HUNTER, 255
list_5:
    db IS_GUN + 5 * 8, IS_GUN + 6 * 8, IS_GUN + 9 * 8, IS_TANK, IS_SCOUT, 255
list_6:
    db IS_TANK, IS_SCOUT, IS_TANK, IS_HUNTER, 255
list_7:
    db IS_GUN + 0 * 8, IS_GUN + 5 * 8, IS_TANK, IS_HEAVY, IS_SCOUT, IS_TANK, 255
list_8:
    db IS_TRUCK, IS_TANK, IS_TRUCK, IS_TRUCK, IS_HEAVY, IS_TRUCK, IS_TRUCK, IS_TRUCK, 255
list_9:
    db IS_SCOUT, IS_TANK, IS_TANK, IS_HEAVY, IS_SCOUT, IS_HUNTER, IS_TANK, 255
list_10:
    db IS_TANK, IS_HEAVY, IS_HUNTER, IS_TANK, IS_SCOUT, 255

; Name, and three lines for the briefing.
text_1:
    db "FIRST LIGHT", 0
    db "TWO TANKS HAVE CROSSED THE", 0
    db "BORDER. STAY BEHIND RIDGES", 0
    db "AND DESTROY BOTH.", 0
text_2:
    db "THE ROAD", 0
    db "FOUR TRUCKS WILL TAKE THE ROAD", 0
    db "NORTH OF YOU, FROM THE LEFT.", 0
    db "ONLY ONE MAY GET AWAY.", 0
text_3:
    db "RELAY STATION", 0
    db "THEY WANT OUR RADIO STATION.", 0
    db "MEET THEM OUTSIDE, BEFORE THEY", 0
    db "CAN SEE ITS MAST.", 0
text_4:
    db "OPEN EYES", 0
    db "READ THE THREE ENEMY MASTS.", 0
    db "STOP NEXT TO EACH ONE FOR A", 0
    db "MOMENT. MORE TANKS WILL COME.", 0
text_5:
    db "THE GUN LINE", 0
    db "THREE GUNS HOLD THE RIDGES.", 0
    db "THEY CANNOT MOVE, BUT THEY SEE", 0
    db "FAR. USE EVERY HILL.", 0
text_6:
    db "WHITE MORNING", 0
    db "FOG. NOBODY SEES FARTHER THAN", 0
    db "FIFTY METRES, AND FOUR TANKS", 0
    db "ARE OUT THERE.", 0
text_7:
    db "THE DEPOT", 0
    db "ALL THEIR FUEL IS IN ONE PLACE,", 0
    db "BEHIND TWO GUNS. BURN IT. YOU", 0
    db "NEED NOT FIGHT THE REST.", 0
text_8:
    db "LAST CONVOY", 0
    db "SIX TRUCKS ON THE OLD ROAD,", 0
    db "AND THIS TIME THEY ARE NOT", 0
    db "ALONE. ONE MAY GET AWAY.", 0
text_9:
    db "NO STEP BACK", 0
    db "SEVEN TANKS ARE COMING FOR THE", 0
    db "STATION. THERE IS NOBODY LEFT", 0
    db "TO HELP YOU.", 0
text_10:
    db "HEADQUARTERS", 0
    db "IN THE FOG, WE CAN GET CLOSE.", 0
    db "FIND THEIR HEADQUARTERS AND", 0
    db "FINISH THIS.", 0

text_task:
    db "TASK ", 0
text_choice:
    db "A START   B BACK", 0
text_you:
    db "YOU", 0
text_road:
    db "ROAD", 0
text_guns:
    db "GUNS", 0
; What the goal is called, in the order of GOAL_*.
text_goals:
    db 0
    db "STATION", 0
    db "ESCAPED", 0
    db "MAST", 0
    db "TARGET", 0
text_of:
    db " OF ", 0
text_fog:
    db "FOG", 0
text_map:
    db "SELECT GOES BACK", 0
text_won:
    db "TASK COMPLETE", 0
text_tank_lost:
    db "YOUR TANK IS LOST", 0
text_station_lost:
    db "THE STATION IS LOST", 0
text_trucks_lost:
    db "THE CONVOY GOT THROUGH", 0
text_again:
    db "A TRY AGAIN   B END", 0
text_escaped:
    db "A TRUCK GOT AWAY", 0
text_reading:
    db "READING", 0
text_read:
    db "DONE", 0
text_end:
    db "THE VALLEY IS QUIET", 0
    db "THEIR HEADQUARTERS IS GONE, AND", 0
    db "THE LAST OF THEIR TANKS ARE ON", 0
    db "THE WAY HOME. SO ARE YOU.", 0
text_score:
    db "SCORE ", 0

RAID_START:         equ $C4         ; High byte of X and Z: far away from place_far.

; --- Setup -------------------------------------------------------------------

; A = 1 for fog, or 0.
set_weather:
    ld (fog), a
    or a
    ld hl, 256 * (HILL_FAR / 256) + RANGE / 256     ; hill_far and sight
    ld a, HILL_FAR / 128 - 2
    jr z, _clear
    ld hl, 256 * (FOG_FAR / 256) + FOG_SIGHT
    ld a, FOG_FAR / 128 - 2
_clear:
    ld (sight), hl
    ld (far_tanks), a
    ret

; No mission.
no_mission:
    xor a
    ld (mission), a
    ld (goal), a
    ld (siege), a
    ld (guard), a
    ld (endless), a
    jr set_weather

; IX = the mission.
get_mission:
    ld ix, (mission_ptr)
    ret

; Prepare everything for the mission with the number in mission.
setup_mission:
    ld a, (mission)
    ld b, a                         ; As BCD, where the number of the wave would be.
    xor a
_count:
    add a, 1
    daa
    djnz _count
    ld (wave_bcd), a
    ld a, (mission)
    dec a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, missions
    add hl, de
    ld (mission_ptr), hl
    call get_mission
    ld a, (ix + M_GOAL)
    ld (goal), a
    sub GOAL_DEFEND
    sub 1
    sbc a, a
    ld (siege), a
    ld a, (ix + M_SITE + 1)         ; Not for masts
    ld (guard), a
    ld a, (goal)
    cp GOAL_SCOUT
    jr nz, _guarded
    xor a
    ld (guard), a
_guarded:
    ld a, (ix + M_LEVEL)
    ld (wave), a
    ld a, (ix + M_MOST)
    ld (most), a
    ld a, (ix + M_MAX)
    ld (goal_max), a
    xor a
    ld (goal_done), a
    ld (scan_time), a
    ld a, (ix + M_FLAGS)
    and 2
    ld (endless), a
    ld a, (ix + M_FLAGS)
    and 1
    call set_weather
    ; The hills are always the same.
    ld hl, (seed)
    push hl
    ld h, (ix + M_SEED)
    ld l, 1
    ld (seed), hl
    call make_world
    pop hl
    ld (seed), hl
    ld hl, GUN_HEIGHT
    ld (cam_y), hl
    ld a, (goal)
    cp GOAL_RAID
    jr nz, _middle
    ld a, RAID_START                ; In both directions
    ld (cam_x + 1), a
    ld (cam_z + 1), a
    ld a, $20
    ld (cam_heading + 1), a
_middle:
    ; The building
    call get_mission
    ld e, (ix + M_SITE)
    ld d, (ix + M_SITE + 1)
    ld a, d
    or e
    jr z, _no_site
    ld (site + E_KIND), de
    push ix
    ld ix, site
    call get_kind
    ld a, (iy + KIND_HEALTH)
    ld (site + E_HEALTH), a
    pop ix
    call place_site
_no_site:
    ; How many enemies are on the list?
    call get_mission
    ld l, (ix + M_LIST)
    ld h, (ix + M_LIST + 1)
    ld (spawn_next), hl
    ld b, 255
_enemy:
    inc b
    ld a, (hl)
    inc hl
    inc a
    jr nz, _enemy
    ld a, (endless)
    or a
    jr z, _limited
    ld b, 1
_limited:
    ld a, b
    ld (to_come), a
    ld a, (ix + M_FIRST)
_first:
    or a
    jr z, _later
    push af
    xor a
    ld (spawn_time), a
    call spawn
    pop af
    dec a
    jr _first
_later:
    ld a, 40
    ld (spawn_time), a
    ret

; Put the building or the next mast to its place.
place_site:
    ld ix, (mission_ptr)
    ld l, (ix + M_PLACES)
    ld h, (ix + M_PLACES + 1)
    ld a, (goal_done)
    add a, a
    call add_hl_a
    ld a, (hl)
    ld (site + E_X + 1), a
    inc hl
    ld a, (hl)
    ld (site + E_Z + 1), a
    ld a, ST_SITE
    ld (site + E_STATE), a
    ld ix, site
    call get_kind
    jp look

; --- Goals -------------------------------------------------------------------

; In every step: is the player next to the mast?
SCAN_STEPS:         equ 110

step_scan:
    ld ix, site
    ld a, (ix + E_STATE)
    cp ST_SITE
    ret nz
    call player_offset
    call _beside
    ex de, hl
    call c, _beside
    ld hl, scan_time
    jr nc, _away
    ld a, (armour)
    or a
    ret z
    inc (hl)
    ld a, (hl)
    cp SCAN_STEPS
    jr nc, _done
    dec a
    push af
    ld de, text_reading
    call z, show_message
    pop af
    and 15
    ret nz
    ld a, SFX_SCAN
    jp play_sfx
_away:
    ld (hl), 0
    ret
_done:
    ld (hl), 0
    ld a, SFX_CLEAR
    call play_sfx
    ld de, text_read
    call show_message
    xor a
    ld (site + E_STATE), a
    ld hl, goal_done
    inc (hl)
    ld a, (goal_max)
    cp (hl)
    jp nz, place_site
    ret
_beside:
    ; Carry if |HL| < 1536
    ld a, h
    add a, 6
    cp 12
    ret

; The truck at IX has arrived.
truck_escapes:
    ld (ix + E_STATE), 0
    ld hl, goal_done
    inc (hl)
    ld de, text_escaped
    jp show_message

; Can the tank at IX see the building, if it cannot see the player?  Then it aims there.
SIEGE_RANGE:        equ 44          ; 70 m

look_at_site:
    ld a, (site + E_STATE)
    cp ST_SITE
    ret nz
    push iy
    ld iy, site
    call object_offset
    pop iy
    push hl
    push de
    call distance
    pop de
    pop hl
    cp SIEGE_RANGE
    ret nc
    push hl
    push de
    call cover_of
    pop de
    ld bc, -500                     ; Height of what it has to see.
    add hl, bc
    ld a, h
    pop hl
    rla
    ret nc
    ld (ix + E_AT_SITE), 1
    call negate
    ex de, hl
    call negate
    ex de, hl
    call direction
    ld (ix + E_BEARING), l
    ld (ix + E_BEARING + 1), h
    ret

; The shell IX of an enemy has hit the building at IY.
site_hit:
    ld a, (iy + E_HEALTH)
    sub (ix + S_OWNER)
    jr c, _destroyed
    jr z, _destroyed
    ld (iy + E_HEALTH), a
    ld a, BURST_HIT
    call shell_ends
    ld a, SFX_CLANG
    jp play_sfx
_destroyed:
    ld (iy + E_HEALTH), 0
    ld (iy + E_STATE), ST_DYING
    ld (iy + E_LIFT), 0
    ld a, BURST_BOOM
    call shell_ends
    ld a, SFX_BOOM
    jp play_sfx

; --- Course of a mission -----------------------------------------------------

start_mission:
    ld hl, (score)
    ld (mission_score), hl
try_mission:
    call stop_engine
    ld a, 1
    ld (demo), a
    call clear_objects
    ld hl, (mission_score)
    ld (score), hl
    ld a, ARMOUR
    ld (armour), a
    ld hl, kind_tank
    ld (player + E_KIND), hl
    call setup_mission
    call briefing
    call stop_music
    xor a
    ld (demo), a
    call back_to_game
    ld a, SFX_WAVE
    call play_sfx
_frame:
    call frame
    call game_buttons
    ld a, (armour)
    or a
    ld de, text_tank_lost
    jp z, mission_lost
    call spawn
    sbc a, a
    ld c, a                         ; 0 = no enemies are left.
    ld a, (goal)
    or a
    jr z, _all_gone
    dec a
    jr z, _defend
    dec a
    jr z, _convoy
    dec a
    jr z, _scout
    call _stands
    jr z, _frame
    jr mission_won
_scout:
    call _count
    jr c, _frame
    jr mission_won
_defend:
    call _stands
    ld de, text_station_lost
    jr nz, mission_lost
    jr _all_gone
_convoy:
    call _count
    ld de, text_trucks_lost
    jr nc, mission_lost
_all_gone:
    inc c
    jr z, _frame
    jr mission_won
_stands:
    ld a, (site + E_STATE)
    cp ST_SITE
    ret
_count:
    ld hl, goal_max
    ld a, (goal_done)
    cp (hl)
    ret

mission_won:
    ld a, 1                         ; Nobody sees anything any more.
    ld (sight), a
    call stop_engine
    ld de, text_won
    call show_message
    ld a, (armour)
    call add_score
    ld a, 5
    call add_score
    ld hl, song_won
    call play_music
    ld b, 50
    call frames
    call stop_music
    ld a, (mission)
    cp MISSIONS
    jp z, campaign_won
    inc a
    ld (mission), a
    ld hl, reached
    cp (hl)
    jp c, start_mission
    ld (hl), a
    cpl
    ld (reached_check), a
    jp start_mission

; DE = text
mission_lost:
    ld a, 1
    ld (sight), a
    push de
    call stop_engine
    ld a, SFX_BOOM
    call play_sfx
    pop de
    call show_message
    ld a, (armour)
    or a
    jr nz, _alive
    ld a, 60
    ld (shake), a
_alive:
    ld b, 30
    call frames
    ld hl, song_over
    call play_music
    ld b, 40
    call frames
    call new_presses
    ld de, text_again
    call show_message
_wait:
    ld a, 90
    ld (message_time), a
    call frame
    call new_presses
    ld c, a
    and BUTTONS_GO
    jp nz, try_mission
    bit BTN_B - 4, c
    jr z, _wait
    jp title

campaign_won:
    call static_screen
    ld hl, song_end
    call play_music
    ld b, 60
    ld de, text_end
    call print_centred
    ld b, 88
_line:
    push bc
    call print_centred
    pop bc
    ld a, b
    add a, 14
    ld b, a
    cp 88 + 3 * 14
    jr nz, _line
    ld bc, 150 * 256 + 10
    ld de, text_score
    call print
    ld hl, score
    call print_score
    ld b, 200
    ld de, start_text
    call print_centred
    call new_presses
_wait:
    call new_presses
    and BUTTONS_GO
    jr z, _wait
    jp title

; --- Screens without a picture -----------------------------------------------

; Clear the screen, and forget the pictures.
static_screen:
    ld a, 1
    ld (static), a
    call clear_screen
    jp clear_pictures

; Back to the pictures, with the instruments.
back_to_game:
    call static_screen
    call draw_panel
    call new_presses
    xor a
    ld (ticks), a
    ld (static), a
    ret

; Show what has to be done, until a button is pressed.
briefing:
    call static_screen
    ld hl, song_brief
    call play_music
    call draw_map
    ld bc, 1
    ld de, text_task
    call print
    ld a, (wave_bcd)
    call print_bcd
    ld c, 9
    ld ix, (mission_ptr)
    ld e, (ix + M_TEXT)
    ld d, (ix + M_TEXT + 1)
    call print
    ld a, (fog)
    or a
    jr z, _clear
    push de
    ld de, text_fog
    ld c, 28
    call print
    pop de
_clear:
    ld b, 164
_line:
    ld c, 1
    call print
    ld a, b
    add a, 12
    ld b, a
    cp 164 + 3 * 12
    jr nz, _line
    ld b, 212
    ld de, text_choice
    call print_centred
    call new_presses
_wait:
    call new_presses
    bit BTN_B - 4, a
    jp nz, title
    and BUTTONS_GO
    jr z, _wait
    ret

; The map, during the game.
show_map:
    call stop_engine
    call static_screen
    call draw_map
    ld b, 212
    ld de, text_map
    call print_centred
    call new_presses
_wait:
    call new_presses
    or a
    jr z, _wait
    jp back_to_game

; --- Map ---------------------------------------------------------------------
;
; The whole world, with its origin in the middle.  It is drawn in the first picture buffer, and copied to
; the screen.  A pixel is 512 units.

MAP_ROW:            equ 24
MAP_COLUMN:         equ 1
MAP_PICTURE:        equ PICTURE0 + $0100
LEGEND_COLUMN:      equ 19
ROAD_Z:             equ $4000
ROAD_START:         equ -20000
ROAD_LENGTH:        equ 32000       ; Less than half of the way around the world.
ROAD_END:           equ ROAD_START + ROAD_LENGTH

draw_map:
    ld hl, _hill
    call for_hills
    ld b, MAP_ROW + 4               ; Of the next line of the legend
    ld a, (goal)
    cp GOAL_CONVOY
    jr nz, _no_road
    push bc
    ld hl, ROAD_START
    ld b, ROAD_LENGTH / 1024
_road:
    push hl
    ld de, ROAD_Z
    call map_place
    call map_plot
    pop hl
    ld de, 1024
    add hl, de
    djnz _road
    pop bc
    ld hl, icon_road
    ld de, text_road
    call legend
_no_road:
    ; The buildings
    ld a, (site + E_STATE)
    cp ST_SITE
    jr nz, _no_site
    ld hl, (site + E_X)
    ld de, (site + E_Z)
    call _target
    ld a, (goal)
    cp GOAL_SCOUT
    jr nz, _named
    ; The masts that come later
    ld ix, (mission_ptr)
    ld l, (ix + M_PLACES)
    ld h, (ix + M_PLACES + 1)
    ld a, (goal_done)
_mast:
    inc a
    ld c, a
    ld a, (goal_max)
    cp c
    jr z, _named
    push hl
    ld a, c
    add a, a
    call add_hl_a
    ld d, (hl)
    inc hl
    ld a, (hl)
    ld h, d
    ld l, 0
    ld d, a
    ld e, l
    call _target
    pop hl
    ld a, c
    jr _mast
_named:
    push bc
    ld a, (goal)
    ld de, text_goals
    call find_text
    pop bc
    ld hl, icon_target
    call legend
_no_site:
    ; Guns
    xor a
    ld (mission_guns), a
    ld hl, _gun
    push bc
    call for_enemies
    pop bc
    ld a, (mission_guns)
    or a
    jr z, _no_guns
    ld hl, icon_gun
    ld de, text_guns
    call legend
_no_guns:
    ; The player, and where it looks
    ld hl, icon_you
    ld de, text_you
    call legend
    ld ix, player
    call get_place
    push de
    ld hl, icon_you
    call map_icon
    ld a, (cam_heading + 1)
    call quick_direction
    ld a, b
    neg
    call _slope
    pop hl                          ; H = column, L = row
    push de
    ld b, l
    ld a, c
    call _slope
    ; HL, DE = column and its step, and the same for the row in the other registers
    ld c, 128
    ld l, c
    push bc
    exx
    pop hl
    pop de
    exx
    ld b, 11
_ahead:
    add hl, de
    ld c, h
    exx
    add hl, de
    ld a, h
    exx
    push de
    ld e, a
    ld d, c
    call map_plot
    pop de
    djnz _ahead
    ; The edge
    ld b, 128
_edge:
    ld e, b
    ld d, 0
    call map_plot
    ld d, 127
    call map_plot
    ld d, b
    ld e, 0
    call map_plot
    ld e, 127
    call map_plot
    djnz _edge
    ; Copy it, in 4 vertical blanks.
    ld hl, MAP_PICTURE + MAP_COLUMN
    ld de, VRAM + MAP_ROW * 32 + MAP_COLUMN
    ld b, 4
_part:
    push bc
    halt
    ld b, 32
_row:
    push bc
    ld bc, 16
    ldir
    ld c, 16
    add hl, bc
    ex de, hl
    add hl, bc
    ex de, hl
    pop bc
    djnz _row
    ld a, (VRAM + VIEW_ROW * 32)    ; The screen starts here.
    pop bc
    djnz _part
    ret

_slope:
    ; DE = A * 2, with its sign
    ld e, a
    rla
    sbc a, a
    ld d, a
    sla e
    rl d
    ret

_target:
    ld a, b
    push af
    call map_place
    ld hl, icon_target
    push bc
    call map_icon
    pop bc
    pop af
    ld b, a
    ret

_gun:
    ld a, (ix + E_STATE)
    cp ST_STAND
    ret nz
    ld de, kind_gun
    ld l, (ix + E_KIND)
    ld h, (ix + E_KIND + 1)
    or a
    sbc hl, de
    ret nz
    ld a, 1
    ld (mission_guns), a
    call get_place
    ld hl, icon_gun
    jp map_icon

_hill:
    call get_place
    ; B, C = half of its length and width
    ld a, (ix + H_LENGTH)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld b, a
    ld a, (ix + H_WIDTH)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld c, a
    ; The edges to the ridge
    push bc
_corner:
    call _four
    dec b
    dec c
    jp p, _corner
    inc b
    ld c, 0
_ridge:
    call _four
    dec b
    jp p, _ridge
    ; The foot, dotted
    pop bc
    push bc
_long:
    call _four
    dec b
    dec b
    jp p, _long
    pop bc
_short:
    call _four
    dec c
    dec c
    jp p, _short
    ret
_four:
    ; The points at D +- B, E +- C, or the other way round.
    push bc
    bit 0, (ix + H_ALONG_Z)
    jr z, _along_x
    ld a, b
    ld b, c
    ld c, a
_along_x:
    push de
    ld a, d
    add a, b
    ld h, a
    ld a, d
    sub b
    ld d, a
    ld a, e
    add a, c
    ld l, a
    ld a, e
    sub c
    ld e, a
    call map_plot
    ld a, e
    ld e, l
    call map_plot
    ld d, h
    call map_plot
    ld e, a
    call map_plot
    pop de
    pop bc
    ret

; D, E = column and row on the map of the object at IX.
get_place:
    ld l, (ix + O_X)
    ld h, (ix + O_X + 1)
    ld e, (ix + O_Z)
    ld d, (ix + O_Z + 1)
; The same for X = HL, Z = DE.  Keeps BC.
map_place:
    ld e, d
    ld d, h
    srl d
    ld a, d
    add a, 64
    ld d, a
    srl e
    ld a, 64
    sub e
    ld e, a
    ret

; A pixel at column D, row E of the map, which is as round as the world.  Keeps everything.
map_plot:
    push af
    push bc
    push hl
    ld a, e
    and $7F
    rrca
    rrca
    rrca
    ld l, a
    and $0F
    add a, MAP_PICTURE / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, d
    and $7F
    rrca
    rrca
    rrca
    and $0F
    add a, MAP_COLUMN
    or l
    ld l, a
    ld a, d
    and 7
    add a, bits & 255
    ld c, a
    ld b, bits / 256
    ld a, (bc)
    or (hl)
    ld (hl), a
    pop hl
    pop bc
    pop af
    ret

; The tile at HL, with its centre at column D, row E of the map.
map_icon:
    ld a, e
    sub 4
    ld e, a
    ld a, d
    sub 4
    ld d, a
    ld b, 8
_row:
    push de
    ld c, (hl)
    inc hl
_pixel:
    srl c
    call c, map_plot
    inc d
    inc c
    dec c
    jr nz, _pixel
    pop de
    inc e
    djnz _row
    ret

; A line of the legend at row B: the tile at HL, and the text at DE.  B is then the row of the next one.
legend:
    ld c, LEGEND_COLUMN
    call print_tile
    inc c
    call print
    ld a, b
    add a, 14
    ld b, a
    ret
