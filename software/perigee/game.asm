; --- Rules -------------------------------------------------------------------

; Points are BCD in units of 10.  Some are for add_thousands, in units of 1000.
SAVER_FRAMES:       equ 500         ; After a launch
MULTI_SAVER:        equ 700
ORBIT_FRAMES:       equ 170
BOOST_FRAMES:       equ 250
MESSAGE_FRAMES:     equ 90
MULTI_BALLS:        equ 3
TILT_NUDGE:         equ 60
TILT_LIMIT:         equ 150
EXTRA_PLANET:       equ 6           ; Saturn has an extra ball.

LANE_X:             equ 243         ; Ball on the plunger.
LANE_Y:             equ 478
DRAIN_Y:            equ 496
HOLE_X:             equ 120
HOLE_Y:             equ 229

; Lights, in the order of tools/table.py: 3 lanes, 8 planets, 4 factors, hole, 2 orbits,
; saver, 6 targets, 3 bumpers, 2 slingshots.  On the other table, the first 3 count hits of the
; satellite, and the planets are turns around the hole.

; Something was touched.  A = number of the event, IX = ball.  Keeps IX.
event:
    ld c, a
    ld a, (tilted)
    or a
    ret nz
    ld a, c
    cp EV_TARGET
    jr nc, _target
    ; Bumpers and slingshots.
    ld hl, bumper_time - EV_BUMPER
    call add_hl_a
    ld (hl), 6
    ld a, c
    cp EV_SLING
    ld de, $0001
    ld a, SFX_SLING
    jr nc, _points
    ld a, (bumper_value)
    ld e, a
    ld a, SFX_BUMPER
_points:
    call play_sfx
    jp add_score
_target:
    cp EV_LANE
    jr nc, _lane
    ; Targets.
    sub EV_TARGET
    call bit_mask
    ld hl, targets
    or (hl)
    ld (hl), a
    call sync_targets
    ld de, $0050
    call add_score
    call add_bonus
    ld a, SFX_TARGET
    call play_sfx
    ; Is one of the banks complete?
    ld a, (targets)
    ld b, a
    cp 63
    jr z, _both
    ld a, (table_number)
    or a
    jp nz, show_letters
    ld a, c                         ; Every other one is on the same side.
    rra
    ld a, 21
    jr nc, _bank
    ld a, 42
_bank:
    ld c, a
    and b
    cp c
    ret nz
    ld de, $0010
    call add_thousands
    ld de, text_bank
    ld a, SFX_BANK
    jp announce
_both:
    ld a, 50
    ld (bank_time), a
    ld de, $0025
    call add_thousands
    ld a, (multiball)
    or a
    ld de, text_bank
    jr nz, _bank_only
    inc a
    ld (hole_open), a
    ld de, (info_open)
_bank_only:
    ld a, SFX_BANK
    jp announce

_lane:
    cp EV_ORBIT
    jr nc, orbit_event
    ld de, $0100
    call add_score
    ld a, (skill)
    cp c
    jr nz, _no_skill
    ld de, $0025
    call add_thousands
    ld de, text_skill
    ld a, SFX_BANK
    call announce
_no_skill:
    xor a
    ld (skill), a
    ld a, c
    sub EV_LANE
    call bit_mask
    ld hl, lanes
    ld b, a
    and (hl)
    ld a, SFX_LANE
    jp nz, play_sfx
    call play_sfx
    call add_bonus
    ld a, b
    or (hl)
    ld (hl), a
    cp 7
    ret nz
    ld (hl), 0
    ld a, (bumper_value)
    add a, $10
    daa
    cp $60
    jr nc, more_factor
    ld (bumper_value), a

; Increase the bonus multiplier.
more_factor:
    ld hl, factor
    ld a, (hl)
    cp 5
    jr nc, _most
    inc (hl)
    ld a, 1
    ld (info_dirty), a
    ld de, text_factor
    ld a, SFX_BANK
    jp announce
_most:
    ld de, $0050
    call add_thousands
    ld de, text_50000
    ld a, SFX_BANK
    jp announce

orbit_event:
    cp EV_INLANE
    jp nc, inlane_event
    ld de, $0100
    call add_score
    ld a, SFX_LANE
    call play_sfx
    ; Up on one side, and down on the other.
    bit 7, (ix + B_VY + 1)
    jr z, _down
    ld a, c
    ld (orbit_from), a
    ld a, ORBIT_FRAMES
    ld (orbit_time), a
    ret
_down:
    ld hl, orbit_time
    ld a, (hl)
    or a
    ret z
    ld a, (orbit_from)
    cp c
    ret z
    ld (hl), 0
    call add_bonus
    ld a, (multiball)
    or a
    jr z, _travel
    ld hl, jackpots
    inc (hl)
    ld de, $0050
    call add_thousands
    ld de, text_jackpot
    ld a, SFX_JACKPOT
    jp announce
_travel:
    ld a, (table_number)
    or a
    jp nz, light_letter

; The journey goes on, twice after an inlane.
travel:
    ld hl, boost
    ld a, (hl)
    ld (hl), 0
    or a
    call nz, next_planet

; ... to the next planet.
next_planet:
    ld hl, planet
    inc (hl)
    ld a, (hl)
    ld b, a
    rlca                            ; 10000 for every one so far.
    rlca
    rlca
    rlca
    ld e, a
    ld d, 0
    call add_thousands
    ld a, b
    cp 8
    jr z, _solar_system
    cp EXTRA_PLANET
    jr nz, _name
    ld hl, extra_balls
    inc (hl)
_name:
    ; Find the name.
    ld de, (info_names)
_skip:
    dec b
    jr z, _planet
_letter:
    ld a, (de)
    inc de
    or a
    jr nz, _letter
    jr _skip
_planet:
    ld a, SFX_PLANET
    jp announce
_solar_system:
    ld (hl), 0
    ld de, $0500
    ld hl, text_solar
    ld a, (table_number)
    or a
    jr z, _goal
    ld de, $0250                    ; This one is easier.
    ld hl, text_light
_goal:
    call add_thousands
    ex de, hl
    ld a, SFX_JACKPOT
    jp announce

inlane_event:
    cp EV_OUTLANE
    jr nc, _outlane
    ld a, BOOST_FRAMES
    ld (boost), a
    ld de, $0050
    call add_score
    ld a, SFX_LANE
    jp play_sfx
_outlane:
    cp EV_HOLE
    jr z, hole_event
    jp nc, satellite_event
    ld de, $0200
    call add_score
    ld a, SFX_OUTLANE
    jp play_sfx

; The hole catches every ball.
hole_event:
    ld (ix + B_STATE), BALL_HELD
    ld (ix + B_TIMER), 60
    ld bc, HOLE_X * 256 + (HOLE_Y & 255)
    call place_ball                 ; This is the other end of the black hole.
    ld a, (multiball)
    or a
    jr z, _single
    ; All jackpots so far count once more.
    ld a, (jackpots)
    or a
    ld de, $0010
    ld hl, text_10000
    jr z, _hole_points
    ld de, $0100
    ld hl, text_super
    xor a
    ld (jackpots), a
_hole_points:
    call add_thousands
    ex de, hl
    ld a, SFX_HOLE
    jp announce
_single:
    ld hl, hole_open
    ld a, (hl)
    or a
    jr z, _gift
    ld (hl), 0
    ld a, 1
    ld (multiball), a
    xor a
    ld (jackpots), a
    ld a, MULTI_BALLS - 1
    ld (launches), a
    ld (ix + B_TIMER), 150
    ld hl, MULTI_SAVER
    ld (saver), hl
    call reverse_well
    ld hl, song_multi
    call play_music
    ld de, text_multi
    ld a, (table_number)
    or a
    jr z, _started
    ld de, text_white
_started:
    ld a, SFX_JACKPOT
    jp announce
_gift:
    ; Something at random.
    call random
    and 7
    jp z, more_factor
    dec a
    jp z, next_planet
    dec a
    jr z, _saver
    dec a
    jr z, _open
    dec a
    ld de, $0050
    ld hl, text_50000
    jr z, _hole_points
    ld de, $0010
    ld hl, text_10000
    jr _hole_points
_saver:
    ld hl, SAVER_FRAMES + 60
    ld (saver), hl
    ld de, text_saver
    ld a, SFX_HOLE
    jp announce
_open:
    ld a, 1
    ld (hole_open), a
    ld de, (info_open)
    ld a, SFX_HOLE

; Show the message DE, and play sound effect A.
announce:
    call play_sfx

; Show the text at DE in the right part of the status line for a while.
show_message:
    ld a, MESSAGE_FRAMES
    ld (message_time), a

; ... or until something else is shown.
show_text:
    push de
    call clear_info
    ld h, d
    ld l, e
    ld c, 33 + 10                   ; In the middle of columns 11 to 31.
_count:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _count
    pop de
    srl c
    jp print

clear_info:
    xor a
    ld (info_dirty), a
    ld bc, 21 * 256 + 11
_column:
    ld a, " "
    call print_char
    djnz _column
    ret

; A = 1 shifted by A.
bit_mask:
    ld b, a
    inc b
    ld a, $80
_shift:
    rlca
    djnz _shift
    ret

; Add DE to the score, BCD in units of 10.  Keeps BC and HL.
add_score:
    push hl
    ld hl, score
    ld a, (hl)
    add a, e
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    daa
    ld (hl), a
    inc hl
    jr add_carry

; Add DE to the score, BCD in units of 1000.
add_thousands:
    push hl
    ld hl, score + 1
    ld a, (hl)
    add a, e
    daa
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    daa
    ld (hl), a
    inc hl
add_carry:
    ld a, (hl)
    adc a, 0
    daa
    ld (hl), a
    pop hl
    ld a, 1
    ld (score_dirty), a
    ret

add_bonus:
    ld a, (bonus)
    add a, 1
    daa
    ret c
    ld (bonus), a
    ret

; Switch the elements of the targets on or off.
sync_targets:
    push bc
    ld a, (targets)
    ld c, a
    ld hl, ELEMENTS + E_KIND        ; They are the first ones.
    ld de, ELEMENT_SIZE
    ld b, 6
_target:
    res KIND_OFF, (hl)
    srl c
    jr nc, _up
    set KIND_OFF, (hl)
_up:
    add hl, de
    djnz _target
    pop bc
    ret

; --- Balls -------------------------------------------------------------------

; Put ball IX at (B, C), without speed.  The row is C + 256 if carry is set.
place_low_ball:
    scf
    jr place_any_ball
place_ball:
    or a
place_any_ball:
    ld a, 0
    adc a, a
    ld h, a
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl
    ld (ix + B_Y), 0
    ld (ix + B_Y + 1), l
    ld (ix + B_Y + 2), h
    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld (ix + B_X), 0
    ld (ix + B_X + 1), l
    ld (ix + B_X + 2), h
stop_ball:
    xor a
    ld (ix + B_VX), a
    ld (ix + B_VX + 1), a
    ld (ix + B_VY), a
    ld (ix + B_VY + 1), a
    ret

; Put a new ball on the plunger.
new_ball:
    ld ix, ball1
    ld de, B_SIZE
    ld b, BALL_COUNT
_find:
    ld a, (ix + B_STATE)
    or a
    jr z, _found
    add ix, de
    djnz _find
    ret
_found:
    ld (ix + B_STATE), BALL_PLUNGER
    ld (ix + B_SENSOR), 0
    ld bc, LANE_X * 256 + (LANE_Y & 255)
    jr place_low_ball

; Everything that happens to a ball once per frame.
update_balls:
    ld ix, ball1
    ld b, BALL_COUNT
    ld hl, balls
    ld (hl), 0
_ball:
    push bc
    ld a, (ix + B_STATE)
    or a
    jr z, _next
    ld hl, balls
    inc (hl)
    dec a
    jr z, _play
    dec a
    jr z, _on_plunger
    ; In the hole.
    dec (ix + B_TIMER)
    jr nz, _next
    ld (ix + B_STATE), BALL_PLAY
    ld (ix + B_VY + 1), $0C         ; To one of the flippers.
    call random
    ld (ix + B_VX), a
    and 1
    add a, a
    add a, a
    add a, a
    sub 4
    ld (ix + B_VX + 1), a
    ld a, SFX_LAUNCH
    call play_sfx
    jr _next
_on_plunger:
    call update_plunger
    jr _next
_play:
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    ld de, -(DRAIN_Y * 8)
    add hl, de
    jr nc, _in_play
    call lose_ball
    jr _next
_in_play:
    ld de, 8 * (DRAIN_Y - LANE_Y)
    add hl, de
    jr nc, _free
    ld a, (ix + B_X + 2)            ; x >= 236
    cp 7
    jr c, _free
    ld a, (ix + B_X + 1)
    cp $60
    jr c, _free
    bit 7, (ix + B_VY + 1)
    jr nz, _free
    ld (ix + B_STATE), BALL_PLUNGER
    jr _next
_free:
    call check_stuck
_next:
    ld bc, B_SIZE
    add ix, bc
    pop bc
    djnz _ball
    ret

; Every few seconds, see if the ball has moved.  If nobody holds it with a flipper, give it a push.
check_stuck:
    ld a, (ticks)
    and 127
    ret nz
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, h                         ; In units of 2 pixels
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    cp (ix + B_OLD_Y)
    ld (ix + B_OLD_Y), a
    ld a, b
    jr nz, _moved
    cp (ix + B_OLD_X)
    jr nz, _moved
    ld a, (flip_held)
    or a
    ret nz
    call random
    ld (ix + B_VX), a
    and 7
    sub 4
    ld (ix + B_VX + 1), a
    ld (ix + B_VY + 1), $F4
    ret
_moved:
    ld (ix + B_OLD_X), a
    ret

; Ball IX is on the plunger.
update_plunger:
    ld hl, plunger
    ld a, (launches)
    or a
    jr z, _manual
    ; By itself, after a short pause.
    ld hl, launch_wait
    inc (hl)
    ld a, (hl)
    cp 25
    jr c, _rest
    ld (hl), 0
    ld hl, launches
    dec (hl)
    ld a, 48
    jr _launch
_manual:
    ld a, (input_state)
    and 1 << BTN_DOWN | 1 << BTN_B
    jr z, _release
    ld a, (hl)
    cp 48
    jr nc, _rest
    inc (hl)
_rest:
    ld a, (plunger)
    srl a
    srl a
    add a, LANE_Y & 255
    ld c, a
    ld b, LANE_X
    jp place_low_ball
_release:
    ld a, (hl)
    or a
    jr z, _rest
    ld (hl), 0
_launch:
    ; Speed: 5200 + 36 * plunger
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de                      ; * 9
    add hl, hl
    add hl, hl
    ld de, 5200 - 1
    add hl, de
    ld a, l
    cpl
    ld (ix + B_VY), a
    ld a, h
    cpl
    ld (ix + B_VY + 1), a
    ld (ix + B_VX), 0
    ld (ix + B_VX + 1), 0
    ld (ix + B_STATE), BALL_PLAY
    ld a, (balls)
    dec a
    jr nz, _sound
    ; The first launch of a ball starts the saver.
    ld hl, saver
    ld a, (hl)
    cp 1
    jr nz, _sound
    ld de, SAVER_FRAMES
    ld (saver), de
_sound:
    ld a, SFX_LAUNCH
    jp play_sfx

; Ball IX is lost.
lose_ball:
    ld (ix + B_STATE), BALL_NONE
    ld hl, balls
    dec (hl)
    ld a, (tilted)
    or a
    ret nz
    ld de, (saver)
    ld a, d
    or e
    ld a, SFX_DRAIN
    jp z, play_sfx
    ld hl, launches
    inc (hl)
    ld a, (multiball)
    or a
    ret nz
    ld h, a
    ld l, a
    ld (saver), hl                  ; Only once.
    ld de, text_saved
    ld a, SFX_BANK
    jp announce

; --- One frame ---------------------------------------------------------------

; One frame of the game.
game_frame:
    call undraw_balls
    call read_input
    call update_well
    ; Bits 0 and 1: left and right flipper.
    ld a, (input_state)
    ld c, a
    and 1 << BTN_RIGHT | 1 << BTN_A
    jr z, _left
    ld a, 2
_left:
    bit BTN_LEFT, c
    jr z, _held
    inc a
_held:
    ld b, a
    ld a, (tilted)
    or a
    jr z, _alive
    ld b, 0
_alive:
    ld hl, flip_held
    ld a, (hl)
    ld (hl), b
    cpl
    and b
    call nz, flipper_pressed
    call check_nudge
    call count_timers
    call update_balls
    ; Balls that come from the plunger by themselves.
    ld a, (launches)
    or a
    call nz, feed_balls
    ld b, 4
_step:
    push bc
    call physics_step
    pop bc
    djnz _step
    call follow_balls
    call set_lights

; Draw everything, and show it.
show_frame:
    call draw_lights
    call draw_satellite
    call draw_flippers
    call draw_plunger
    ld ix, ball1
    call draw_ball
    ld ix, ball1 + B_SIZE
    call draw_ball
    ld ix, ball1 + 2 * B_SIZE
    call draw_ball
    call move_camera
    call draw_status
    jp present

; In the opposite order, because they can overlap.
undraw_balls:
    ld ix, ball1 + 2 * B_SIZE
    call undraw_ball
    ld ix, ball1 + B_SIZE
    call undraw_ball
    ld ix, ball1
    jp undraw_ball

; Launch the next ball if there is none on the plunger.
feed_balls:
    ld ix, ball1
    ld de, B_SIZE
    ld b, BALL_COUNT
_ball:
    ld a, (ix + B_STATE)
    cp BALL_PLUNGER
    ret z
    add ix, de
    djnz _ball
    xor a
    ld (launch_wait), a
    ld (plunger), a
    jp new_ball

; Flippers in A have just been pressed.  They also move the lights of the lanes.
flipper_pressed:
    ld hl, lanes
    ld b, a
    ld a, (table_number)
    or a
    ld a, b
    jr nz, _sound
    rrca
    ld a, (hl)
    jr nc, _right
    rrca
    jr nc, _store
    or 4
    jr _store
_right:
    add a, a
    bit 3, a
    jr z, _store
    inc a
_store:
    and 7
    ld (hl), a
_sound:
    ld a, SFX_FLIPPER
    jp play_sfx

; Up and B push the table.
check_nudge:
    ld hl, tilt
    ld a, (hl)
    or a
    jr z, _calm
    dec (hl)
_calm:
    ld a, (tilted)
    or a
    ret nz
    ld a, (input_pressed)
    ld c, a
    and 1 << BTN_UP | 1 << BTN_B
    ret z
    ; Not while a ball waits on the plunger.
    ld a, (ball1 + B_STATE)
    cp BALL_PLUNGER
    ret z
    ld ix, ball1
    ld b, BALL_COUNT
_ball:
    ld a, (ix + B_VX + 1)
    add a, 3
    bit BTN_UP, c
    jr nz, _to_right
    sub 6
_to_right:
    ld (ix + B_VX + 1), a
    ld a, (ix + B_VY + 1)
    sub 4
    ld (ix + B_VY + 1), a
    ld de, B_SIZE
    add ix, de
    djnz _ball
    ; Shake the picture.
    ld a, 8
    ld (shake), a
    ld a, SFX_NUDGE
    call play_sfx
    ld hl, tilt
    ld a, (hl)
    add a, TILT_NUDGE
    ld (hl), a
    cp TILT_LIMIT
    jr nc, _tilt
    cp TILT_NUDGE + 20
    ret c
    ld de, text_danger
    jp show_message
_tilt:
    ld a, 1
    ld (tilted), a
    xor a
    ld (launches), a
    ld (flip_held), a
    ld h, a
    ld l, a
    ld (saver), hl
    call stop_music
    ld de, text_tilt
    ld a, SFX_TILT
    jp announce

count_timers:
    ; The saver only starts with the launch: 1 means that it waits.
    ld hl, (saver)
    ld a, h
    or a
    jr nz, _saver
    ld a, l
    cp 2
    jr c, _orbit
    jr nz, _saver
    ld l, 1
_saver:
    dec hl
    ld (saver), hl
_orbit:
    ld hl, orbit_time
    call _count
    ld hl, boost
    call _count
    ld hl, bumper_time
    ld b, 5
_bumper:
    call _count
    inc hl
    djnz _bumper
    ld hl, message_time
    ld a, (hl)
    or a
    jr z, _targets
    dec (hl)
    jr nz, _targets
    ld a, 1
    ld (info_dirty), a
_targets:
    ld hl, bank_time
    ld a, (hl)
    or a
    jr z, _multiball
    dec (hl)
    jr nz, _multiball
    xor a
    ld (targets), a
    call sync_targets
    ld a, SFX_TARGET
    call play_sfx
_multiball:
    ; It ends when only one ball is left.
    ld a, (multiball)
    or a
    ret z
    ld a, (launches)
    or a
    ret nz
    ld a, (balls)
    cp 2
    ret nc
    xor a
    ld (multiball), a
    call reset_well
    ld a, (tilted)
    or a
    ret nz
    ld hl, (info_song)
    jp play_music
_count:
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret

; The camera shows the lowest ball that is in play.
follow_balls:
    ld ix, ball1
    ld b, BALL_COUNT
    ld de, 0
_ball:
    ld a, (ix + B_STATE)
    or a
    jr z, _next
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    or a
    sbc hl, de
    add hl, de
    jr c, _next
    ex de, hl
    ; Look ahead by about 8 frames.
    ld a, (ix + B_VY + 1)
    ld c, a
_next:
    push de
    ld de, B_SIZE
    add ix, de
    pop de
    djnz _ball
    ld a, d
    or e
    ret z
    ; Speed / 64 = C * 4 pixels
    ld l, c
    ld a, c
    rla
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    srl d
    rr e
    srl d
    rr e
    srl d
    rr e
    add hl, de
    ld de, -(VIEW_ROWS / 2)
    add hl, de
    bit 7, h
    jr z, _top
    ld hl, 0
_top:
    ld a, h                         ; Up to CAMERA_MAX = 256
    or a
    jr z, _store
    ld hl, CAMERA_MAX
_store:
    ld (camera_target), hl
    ret

; The spring, 17 rows in column 30 from row 483 on.
draw_plunger:
    ld a, (plunger)
    srl a
    srl a
    ld hl, plunger_shown
    cp (hl)
    ret z
    ld (hl), a
    ld c, a
    ld de, TABLE + 483 * 32 + 30
    push bc
    ld bc, 17 * 256 + 1
    call mark_box
    pop bc
    ld b, 17
_row:
    ; C = rows until the head
    ld a, c
    dec c
    or a
    jr z, _head
    jp m, _spring
    xor a
    jr _put
_head:
    ld a, $FF
    jr _put
_spring:
    cp -1 & 255
    ld a, $FF
    jr z, _put
    ld a, c
    rra
    ld a, $7E
    jr c, _put
    ld a, $18
_put:
    ld (de), a
    ld a, 32
    add a, e
    ld e, a
    jr nc, _same
    inc d
_same:
    djnz _row
    ret

; --- Lights ------------------------------------------------------------------

; Find the state of every light.
set_lights:
    ld hl, light_want
    ; Lanes
    ld a, (lanes)
    ld c, a
    ld b, 3
    call light_bits
    ; Planets: the next one blinks, and faster if it counts twice.
    ld a, (boost)
    or a
    ld e, 2
    jr z, _slow
    inc e
_slow:
    ld a, (planet)
    ld c, a
    ld b, 8
_planet:
    ld a, c
    dec c
    or a
    ld (hl), 0
    jp m, _next
    ld (hl), e
    jr z, _next
    ld (hl), 1
_next:
    inc hl
    djnz _planet
    ; Factors
    ld a, (factor)
    ld b, 4
_factor:
    dec a
    ld (hl), 0
    jr z, _none
    ld (hl), 1
    jr _more
_none:
    inc a
_more:
    inc hl
    djnz _factor
    ; Hole
    ld a, (hole_open)
    ld c, a
    ld a, (jackpots)
    or c
    ld (hl), 0
    jr z, _closed
    ld (hl), 3
_closed:
    ld a, (well)
    cp WELL_PUSH
    jr nz, _black
    ld (hl), 1
_black:
    inc hl
    ; Orbits
    ld a, (multiball)
    or a
    jr z, _orbits
    ld e, 3
_orbits:
    ld (hl), e
    inc hl
    ld (hl), e
    inc hl
    ; Saver, or an extra ball
    ld de, (saver)
    ld a, d
    or e
    ld a, 3
    jr nz, _again
    ld a, (extra_balls)
    or a
    jr z, _again
    ld a, 1
_again:
    ld (hl), a
    inc hl
    ; Targets are on while they are up.
    ld a, (targets)
    cpl
    ld c, a
    ld b, 6
    call light_bits
    ; Bumpers and slingshots
    ld de, bumper_time
    ld b, 5
_bumper:
    ld a, (de)
    inc de
    ld (hl), a
    or a
    jr z, _dark
    ld (hl), 1
_dark:
    inc hl
    djnz _bumper
    ; The lane of the skill shot
    ld a, (table_number)
    or a
    ret nz
    ld a, (skill)
    or a
    ret z
    ld hl, light_want - EV_LANE
    call add_hl_a
    ld (hl), 3
    ret

; The next B lights are the bits of C.
light_bits:
    xor a
    srl c
    rla
    ld (hl), a
    inc hl
    djnz light_bits
    ret

; Switch those that are not as they should be.
draw_lights:
    ld a, (ticks)
    ld hl, light_phase + 1
    ld (hl), 1
    inc hl
    rrca
    rrca
    ld b, a
    and 1
    xor 1
    inc hl
    ld (hl), a
    dec hl
    ld a, b
    rrca
    rrca
    and 1
    ld (hl), a
    ld de, light_want
    ld hl, light_shown
    ld b, LIGHT_COUNT
_light:
    ld a, (de)
    push hl
    ld hl, light_phase
    call add_hl_a
    ld a, (hl)
    pop hl
    cp (hl)
    jr z, _next
    ld (hl), a
    push hl
    push de
    push bc
    ld a, LIGHT_COUNT
    sub b
    call toggle_light
    pop bc
    pop de
    pop hl
_next:
    inc hl
    inc de
    djnz _light
    ret

; --- Status line -------------------------------------------------------------

draw_status:
    ld hl, score_dirty
    ld a, (hl)
    ld (hl), 0
    or a
    call nz, draw_score
    ld hl, info_dirty
    ld a, (hl)
    or a
    ret z
    ld a, (message_time)
    or a
    ret nz
    ; Player, ball and factor.
    call clear_info
    ld c, 11
    ld de, text_player
    call print
    ld a, (player)
    inc a
    call print_digit
    ld c, 21
    ld de, text_ball
    call print
    ld a, (ball_number)
    call print_digit
    inc c
    ld a, "X"
    call print_char
    ld a, (factor)
    jp print_digit

draw_score:
    ld hl, score
    ld c, 0

; Print the 4 bytes of BCD digits at HL, and a 0, from column C on.
print_score:
    inc hl
    inc hl
    inc hl
    ld b, 4
    ld d, " "                       ; Instead of zeros at the start.
_byte:
    ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call _digit
    ld a, (hl)
    call _digit
    dec hl
    djnz _byte
    ld a, "0"
    jp print_char
_digit:
    and 15
    jr nz, _number
    or d
    jp print_char
_number:
    ld d, "0"
    or d
    jp print_char

