; --- Match ---------------------------------------------------------------------

MODE_TOURNAMENT:    equ 0
MODE_COMPUTER:      equ 1
MODE_PLAYERS:       equ 2
MODE_DEMO:          equ 3
SECONDS:            equ 120
REPLAY_TICKS:       equ 46
BACK_ROW:           equ 42
CROWD_ROW:          equ 224
MARKS_ROW:          equ 211
PIPS_ROW:           equ 12
LAMP_ROW:           equ 2
LAMP_ROWS:          equ 16

; A match.  Returns with A = winner, 1 or 2, or with quit set.
match:
    xor a
    ld (score1), a
    ld (score2), a
    ld (sudden), a
    ld (quit), a
    ld (fencing), a
    ld (message_left), a
    ld (ai1 + AI_BIAS), a
    ld (ai2 + AI_BIAS), a
    ld (ai1 + AI_THRUSTS), a
    ld (ai2 + AI_THRUSTS), a
    ld a, SECONDS
    ld (clock_seconds), a
    ld a, 50
    ld (clock_ticks), a
    call clear_screen
    call flush
    call hide_screen
    call draw_court
    call show_screen
    call duel_start
    call center_camera
    ld hl, scene_salute
    call play_scene
next_point:
    call duel_start
    call ai_start
    ld a, 2
    ld (blade_count), a
    call center_camera
    call draw_marks
    call set_looks
    ld de, word_en_garde
    call message
    ld b, 30
    call idle_frames
    ld de, word_fence
    call message
    ld a, SFX_START
    call play_sfx
    ld a, 30
    ld (message_left), a
    ld a, (frame_count)
    ld (last_frame), a
    xor a
    ld (steps_left), a
    inc a
    ld (fencing), a
_fence:
    call present
    call read_input
    ld a, (presses)
    ld hl, presses + 1
    or (hl)
    and 1 << BTN_START
    call nz, pause
    ld a, (quit)
    or a
    ret nz
    ; In the demo, every button leads back to the title.
    ld a, (mode)
    cp MODE_DEMO
    jr nz, _play
    call any_press
    jr z, _play
    ld a, 1
    ld (quit), a
    ret
_play:
    ; After a slow frame, one more step is needed.  It waits for a frame with less work, as two
    ; steps would make this one slow again.
    ld a, (frame_count)
    ld hl, last_frame
    ld c, (hl)
    ld (hl), a
    sub c
    jr z, _steps
    dec a
_steps:
    ld hl, steps_left
    add a, (hl)
    cp 4
    jr c, _few
    ld a, 3
_few:
    ld (hl), a
    call tick
    ld a, (duel_result)
    or a
    jr nz, _result
    ld a, (steps_left)
    cp 3
    call z, _one_more
    ld a, (duel_result)
    or a
    jr nz, _result
    call draw_marks
    call set_looks
    call update_picture
    jr z, _light
    ld a, (redraw_other)
    or a
    jr z, _light
    ; The clock does not wait for long.
    ld a, (frame_count)
    and 15
    call z, update_clock
    jr _message
_light:
    call update_clock
    ld a, (steps_left)
    or a
    call nz, _one_more
    ld a, (duel_result)
    or a
    jr nz, _result
_message:
    call update_message
    jp _fence
_one_more:
    ld hl, steps_left
    dec (hl)
    jp tick
_result:
    xor a
    ld (fencing), a
    call draw_marks
    call set_looks
    call show_all
    call end_point
    ; Is the match over?
    ld a, (win_points)
    ld b, a
    ld hl, score1
    ld a, (hl)
    inc hl
    cp b
    jr z, _first
    ld a, (hl)
    cp b
    jr z, _second
    ld a, (clock_seconds)
    or a
    jp nz, next_point
    ld a, (score1)
    cp (hl)
    jp z, next_point
    jr nc, _first
_second:
    ld a, 2
    ret
_first:
    ld a, 1
    ret

; One step of the duel.
tick:
    ld a, (computer1)
    or a
    call nz, _ai1
    ld a, (computer2)
    or a
    call nz, _ai2
    ld a, (inputs)
    ld ix, fencer1
    ld hl, computer1
    call _keys
    ld a, (inputs + 1)
    ; The other one looks to the left.
    ld b, a
    rrca
    and 1
    bit 0, b
    jr z, _mirrored
    or 2
_mirrored:
    ld c, a
    ld a, b
    and $FC
    or c
    ld ix, fencer2
    ld hl, computer2
    call _keys
    call duel_tick
    ld a, (duel_event)
    or a
    call nz, play_event
    call move_camera
    ; Clock
    ld a, (clock_seconds)
    or a
    ret z
    ld hl, clock_ticks
    dec (hl)
    ret nz
    ld (hl), 50
    ld hl, clock_seconds
    dec (hl)
    ret nz
    ; If nobody leads, the next hit decides.
    ld a, (score1)
    ld hl, score2
    cp (hl)
    jr nz, _time
    ld a, 1
    ld (sudden), a
    ld de, word_last
    call message
    ld a, 90
    ld (message_left), a
    ret
_time:
    ld a, (duel_result)
    or a
    ret nz
    ld a, $FF
    ld (duel_result), a
    ret
_ai1:
    ld a, (fencer1 + F_KEYS)
    ld (fencer1 + F_NEW), a
    jp ai_first
_ai2:
    ld a, (fencer2 + F_KEYS)
    ld (fencer2 + F_NEW), a
    jp ai_second
; The buttons A for the fencer IX, unless (HL) is set: F_KEYS is right then, and F_NEW has the old ones.
_keys:
    ld b, a
    ld a, (hl)
    or a
    jr nz, _computer
    ld a, (ix + F_KEYS)
    ld (ix + F_NEW), a
    ; Right is forward.
    ld a, b
    rrca
    ld c, a
    and 1                           ; K_FORWARD
    bit 0, b
    jr z, _no_back
    or 1 << K_BACK
_no_back:
    ld b, a
    ld a, c
    and $1C                         ; Down, A and B
    or b
    ld (ix + F_KEYS), a
_computer:
    ld a, (ix + F_NEW)
    cpl
    and (ix + F_KEYS)
    ld (ix + F_NEW), a
    ret

PAUSE_BUTTONS:      equ (1 << BTN_START) | (1 << BTN_SELECT)
pause:
    ld de, word_pause
    call message
_held:
    call _frame
    jr nz, _held
_wait:
    call _frame
    jr z, _wait
    and 1 << BTN_SELECT
    jr z, _go_on
    ld a, 1
    ld (quit), a
_go_on:
    ld d, 0
    call message
    ld a, (frame_count)
    ld (last_frame), a
    ret
_frame:
    call present
    call read_input
    ld a, (inputs)
    ld hl, inputs + 1
    or (hl)
    and PAUSE_BUTTONS
    ret

; --- After a hit -----------------------------------------------------------------

end_point:
    ld a, (duel_result)
    cp $FF
    jr nz, _hit
    ld de, word_time
    call message
    ld b, 60
    jp idle_frames
_hit:
    ld a, SFX_HIT
    call play_sfx
    call show_hit
    ; Lamps
    ld a, (fencer1 + F_HIT)
    ld b, 10
    or a
    call nz, draw_lamp
    ld a, (fencer2 + F_HIT)
    ld b, 19
    or a
    call nz, draw_lamp
    ; Why?
    ld a, (duel_result)
    ld c, REASON_DOUBLE
    cp 3
    jr z, _reason
    ld c, REASON_OFF
    bit 7, a
    jr nz, _reason
    ld c, REASON_FIRST
    bit 6, a
    jr nz, _reason
    ld hl, fencer1 + F_KIND
    dec a
    jr z, _kind
    ld hl, fencer2 + F_KIND
_kind:
    ld c, (hl)
_reason:
    ld a, c
    add a, a
    ld hl, reasons
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    call message
    ld b, 20
    call idle_frames
    ; The point
    ld a, (duel_result)
    and 3
    cp 3
    jr z, _nobody
    ld hl, score1 - 1
    call add_hl_a
    inc (hl)
    call draw_pips
    ld a, SFX_POINT
    call play_sfx
_nobody:
    ld b, 14
    call idle_frames
    call hide_hit
    ; The ones who were hit
    ld hl, scene_hit
_recoil:
    ld a, (hl)
    cp 255
    jr z, _recovered
    inc hl
    ld c, a
    ld b, (hl)                      ; BC = body and legs
    inc hl
    ld a, (fencer1 + F_HIT)
    or a
    jr z, _not_second
    ld (look2 + D_WANTED), bc
_not_second:
    ld a, (fencer2 + F_HIT)
    or a
    jr z, _not_first
    ld (look1 + D_WANTED), bc
_not_first:
    ld b, (hl)
    inc hl
    push hl
    call idle_frames
    pop hl
    jr _recoil
_recovered:
    ; Replay
    ld a, (mode)
    cp MODE_DEMO
    jr z, _clean
    ld a, (menu_values + MENU_REPLAY)
    dec a
    jr z, _replay
    dec a
    jr z, _clean
    ; Only the last point
    ld a, (win_points)
    ld hl, score1
    cp (hl)
    jr z, _replay
    inc hl
    cp (hl)
    jr z, _replay
    ld a, (sudden)
    or a
    call nz, _decided
    jr z, _clean
_replay:
    call replay
_clean:
    ld d, 0
    call message
    jp draw_lamps
_decided:
    ld a, (duel_result)
    cp 3
    ret

; Bend the blades that have hit, and show a star at their tips.
show_hit:
    call allow_bends
    ld ix, look1
    ld iy, fencer1
    call draw_bent
    ld ix, look2
    ld iy, fencer2
    call draw_bent
    call present
stars:
    ld a, (fencer1 + F_HIT)
    or a
    ld ix, look1
    ld iy, fencer1
    call nz, _star
    ld a, (fencer2 + F_HIT)
    or a
    ret z
    ld ix, look2
    ld iy, fencer2
_star:
    ld b, (ix + D_TIP)
    ld a, FLOOR
    sub (iy + F_TIP_Y)
    ld c, a
    jp draw_star
draw_bent:
    ld a, (iy + F_HIT)
    or a
    ret z
    push ix
    push iy
    call present
    pop iy
    pop ix
    call bend_blade
    jp draw_fencer

; The tip stops at the surface of the other one.
bend_blade:
    ld a, (iy + F_HIT)
    or a
    ret z
    ld a, (duel_distance)
    sub (iy + F_TARGET)
    add a, 3
    ld c, a
    ld a, (iy + F_TIP)
    sub c
    cp 30
    jr nc, _straight                ; The other one has moved on.
    ld (ix + D_BEND), 1
    ; He pushes until it is bent enough.
    sub 8
    jr nc, _enough
    ld b, a
    add a, c
    ld c, a
    ld a, b
    bit 0, (ix + D_MIRROR)
    jr nz, _push
    neg
_push:
    add a, (ix + D_WANTED + K_X)
    ld (ix + D_WANTED + K_X), a
_enough:
    jr _tip
_straight:
    ld c, (iy + F_TIP)
_tip:
    ld a, c
    bit 0, (ix + D_MIRROR)
    jr z, _right
    neg
_right:
    add a, (ix + D_WANTED + K_X)
    ld (ix + D_TIP), a
    ret

hide_hit:
    call stars
    call set_looks                  ; Nobody pushes any more.
    ld ix, look1
    call _straighten
    ld ix, look2
_straighten:
    ld a, (ix + D_BEND)
    or a
    ret z
    push ix
    call present
    pop ix
    ld (ix + D_BEND), 0
    jp draw_fencer

; The last moments again, three times slower.
replay:
    ld de, word_replay
    call message
    ld a, (duel_time)
    sub REPLAY_TICKS
    ld (replay_tick), a
_tick:
    ld a, (replay_tick)
    call find_history
    ld de, fencer1
    call _load
    ld de, fencer2
    call _load
    call center_camera
    call draw_marks
    call set_looks
    ld b, 3
_frame:
    push bc
    call present
    call update_picture
    call read_input
    call any_press
    pop bc
    ret nz
    djnz _frame
    ld hl, replay_tick
    ld a, (duel_time)
    cp (hl)
    jr z, _end
    inc (hl)
    jr _tick
_end:
    call show_all
    ld ix, fencer1
    call measure_pose
    ld ix, fencer2
    call measure_pose
    call show_hit
    ld a, SFX_HIT
    call play_sfx
    ld b, 40
    call idle_frames
    jp hide_hit
; What fencer DE looked like in the entry at HL
_load:
    push de
    pop ix
    ld a, (hl)
    ld (ix + F_PLACE), a
    inc hl
    ld a, (hl)
    ld (ix + F_PLACE + 1), a
    inc hl
    ld a, (hl)
    ld (ix + F_FEET), a
    inc hl
    ld a, (hl)
    ld (ix + F_BODY), a
    inc hl
    inc hl
    inc hl
    ret

; --- Pictures of the fencers -------------------------------------------------------

; HL = where the camera should be: in the middle between both.
camera_target:
    ld hl, WIDTH - 256
    ld de, (fencer1 + F_PLACE)
    add hl, de
    ld de, (fencer2 + F_PLACE)
    or a
    sbc hl, de
    sra h
    rr l
    res 0, l
    ret
LEFT_LIMIT:         equ 40          ; Columns where the hips can be
RIGHT_LIMIT:        equ 215
center_camera:
    call camera_target
    ld (camera), hl
    ret
; Follow them with 2 pixels per step, if they are not near the middle.
move_camera:
    call camera_target
    ld de, (camera)
    or a
    sbc hl, de
    ld a, h
    or l
    jr z, _stop
    ld a, l                         ; It is never far away.
    bit 7, a
    jr z, _positive
    neg
_positive:
    cp 17
    jr nc, _go
    ld b, a
    ld a, (camera_moves)
    or a
    jr z, _stop
    ld a, b
    cp 3
    jr c, _stop
_go:
    ld a, 1
    ld (camera_moves), a
    bit 7, h
    ld hl, 2
    jr z, _add
    ld hl, -2
_add:
    add hl, de
    jr _inside
_stop:
    xor a
    ld (camera_moves), a
    ld hl, (camera)
_inside:
    ; In any case, both have to be in the picture.
    push hl
    ex de, hl
    ld hl, (fencer1 + F_PLACE)
    ld bc, -LEFT_LIMIT
    add hl, bc
    res 0, l                        ; The last camera that shows the first one
    push hl
    or a
    sbc hl, de
    pop hl
    pop de
    jp m, _set
    ld hl, WIDTH - RIGHT_LIMIT + 1
    ld bc, (fencer2 + F_PLACE)
    or a
    sbc hl, bc
    res 0, l                        ; The first one that shows the other one
    push hl
    or a
    sbc hl, de
    pop hl
    jp p, _set
    ex de, hl
_set:
    ld (camera), hl
    ret

; Tell the drawing routines what both look like.
set_looks:
    ld hl, (fencer1 + F_FEET)
    ld (look1 + D_WANTED), hl
    ld hl, (fencer2 + F_FEET)
    ld (look2 + D_WANTED), hl
    ld hl, (fencer1 + F_PLACE)
    ld de, (camera)
    or a
    sbc hl, de
    ld a, l
    ld (look1 + D_WANTED + K_X), a
    ld hl, WIDTH
    or a
    sbc hl, de
    ld de, (fencer2 + F_PLACE)
    or a
    sbc hl, de
    ld a, l
    ld (look2 + D_WANTED + K_X), a

; Nobody may reach over the side of the picture, also with a foot far behind.
keep_inside:
    ld a, (look1 + D_WANTED + K_LEGS)
    call _behind
    ld a, (look1 + D_WANTED + K_X)
    cp b
    jr nc, _other
    ld a, b
    ld (look1 + D_WANTED + K_X), a
_other:
    ld a, (look2 + D_WANTED + K_LEGS)
    call _behind
    ld a, 255
    sub b
    ld b, a
    ld a, (look2 + D_WANTED + K_X)
    cp b
    ret c
    ld a, b
    ld (look2 + D_WANTED + K_X), a
    ret
_behind:
    ld hl, legs
    call find_picture
    inc hl
    ld b, (hl)
    ret

LONGEST_WAY:        equ 16          ; Columns from one picture to the next one

; Draw one of them, if he looks different now.  Zero if there is nothing to do.
update_picture:
    ld ix, look1
    call _differs
    ld c, 0
    jr z, _second
    inc c
_second:
    ld ix, look2
    call _differs
    jr z, _which
    set 1, c
_which:
    ld a, c
    or a
    ret z
    dec a
    jr z, _first
    dec a
    jr z, _draw
    ; Both: first the one who begins something, or the one who has waited.
    ld a, (fencer1 + F_URGENT)
    or a
    jr nz, _first
    ld a, (fencer2 + F_URGENT)
    or a
    jr nz, _draw
    ld a, (last_drawn)
    or a
    jr z, _draw
_first:
    ld ix, look1
    xor a
    ld (fencer1 + F_URGENT), a
    jr _do
_draw:
    ld a, 0
    ld (fencer2 + F_URGENT), a
    inc a
_do:
    ld (last_drawn), a
    ; If he jumps to another place, he goes away first, and comes back in the next frame.  The list for
    ; both places together would be too long for the vertical blank.  In a bout, nobody moves that far.
    ld a, (fencing)
    or a
    jr nz, _draw_him
    ld a, (ix + D_SHOWN)
    inc a
    jr z, _draw_him
    ld a, (ix + D_SHOWN + K_X)
    sub (ix + D_WANTED + K_X)
    jr nc, _way
    neg
_way:
    cp LONGEST_WAY + 1
    jr nc, _remove
_draw_him:
    call draw_fencer
    or 1
    ret
_remove:
    ld a, (ix + D_WANTED + K_LEGS)
    push af
    ld (ix + D_WANTED + K_LEGS), NONE
    push ix
    call draw_fencer
    pop ix
    pop af
    ld (ix + D_WANTED + K_LEGS), a
    or 1
    ret
_differs:
    push ix
    pop hl
    ld d, h
    ld e, l
    inc de
    inc de
    inc de
    ld b, 3
_byte:
    ld a, (de)
    cp (hl)
    ret nz
    inc hl
    inc de
    djnz _byte
    ret

; Go on until both are right.
show_all:
    call present
    call update_picture
    jr nz, show_all
    ret

; B frames in which nothing else happens.
idle_frames:
    push bc
    call present
    call update_picture
    pop bc
    djnz idle_frames
    ret

; Play the scene at HL.
play_scene:
    ld a, 255
    ld (fencer1 + F_URGENT), a
_step:
    ld a, (hl)
    cp 255
    ret z
    ld (look1 + D_WANTED + K_LEGS), a
    inc hl
    ld a, (hl)
    ld (look1 + D_WANTED + K_BODY), a
    inc hl
    ld a, (hl)
    ld (look2 + D_WANTED + K_LEGS), a
    inc hl
    ld a, (hl)
    ld (look2 + D_WANTED + K_BODY), a
    inc hl
    ld a, (swap_scene)
    or a
    jr z, _same
    push hl
    ld hl, (look1 + D_WANTED)
    ld de, (look2 + D_WANTED)
    ld (look2 + D_WANTED), hl
    ld (look1 + D_WANTED), de
    pop hl
_same:
    ld a, (fencer1 + F_PLACE)
    ld de, (camera)
    sub e
    ld (look1 + D_WANTED + K_X), a
    ld a, WIDTH & 255
    sub e
    ld de, (fencer2 + F_PLACE)
    sub e
    ld (look2 + D_WANTED + K_X), a
    push hl
    call keep_inside
    pop hl
    ld b, (hl)
    inc hl
    push hl
    call idle_frames
    pop hl
    jr _step

; --- Around them --------------------------------------------------------------------

; Everything that does not move.
draw_court:
    ld de, (name1)
    ld bc, LAMP_ROW * 256 + 1
    call print
    ld de, (name2)
    call text_length
    ld c, a
    ld a, 31
    sub c
    ld c, a
    ld b, LAMP_ROW
    call print
    call draw_lamps
    call draw_pips
    ld a, 255
    ld (clock_shown), a
    call update_clock
    ; Backdrop
    ld a, (back)
    add a, a
    ld hl, backdrops
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld b, BACK_ROW
    ld d, BACK_ROWS
    call draw_tiles
    call draw_crowd
draw_floor:
    ld bc, FLOOR * 256
    call _line
    ld bc, 256 * (FLOOR + 7)
    call _line
    ld a, 1
    ld (marks_shown), a             ; The camera is never there.
    ret
_line:
    call shadow_address
    ld b, 32
_byte:
    ld (hl), $FF
    inc hl
    djnz _byte
    ret

; The marks on the floor move with the camera.
draw_marks:
    ld hl, marks_shown
    ld a, (camera)
    cp (hl)
    ret z
    ld (hl), a
    ; One of four pictures
    and 6
    ld hl, piste_0
    ld de, PISTE_BYTES
    jr z, _found
_next:
    add hl, de
    dec a
    dec a
    jr nz, _next
_found:
    ex de, hl
    ld hl, (camera)
    ld bc, 64
    add hl, bc
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    push hl
    ld bc, MARKS_ROW * 256
    call shadow_address
    ex de, hl
    pop hl
    ld b, 3
_row:
    push bc
    push hl
    ld bc, 32
    ldir
    pop hl
    pop bc
    djnz _row
    ld bc, MARKS_ROW * 256
    ld de, $0320
    jp mark_area

; The lamps are off.
draw_lamps:
    ld b, 10
    ld d, 0
    call lamp
    ld b, 19
    ld d, 0
    jr lamp
; The lamp in column B is on.
draw_lamp:
    ld d, $FF
lamp:
    ld c, b
    ld b, LAMP_ROW
    push bc
    call shadow_address
    ld b, LAMP_ROWS
_row:
    ld e, d
    ld a, b
    dec a
    jr z, _edge
    cp LAMP_ROWS - 1
    jr nz, _inside
_edge:
    ld e, $FF
_inside:
    push hl
    ld a, e
    or 1
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    ld a, e
    or $80
    ld (hl), a
    pop hl
    call next_row
    djnz _row
    pop bc
    ld de, LAMP_ROWS * 256 + 3
    jp mark_area

; The points as boxes, which are filled from the outside.
draw_pips:
    ld a, (score1)
    ld d, a
    ld c, 1
    ld e, 1
    call _side
    ld a, (score2)
    ld d, a
    ld c, 30
    ld e, -1
_side:
    ld a, (win_points)
    ld b, a
_pip:
    push bc
    push de
    ld a, d
    or a
    ld de, pip_empty
    jr z, _draw
    ld de, pip_full
_draw:
    ld b, PIPS_ROW
    push bc
    call shadow_address
    ld b, 6
_row:
    ld a, (de)
    inc de
    ld (hl), a
    call next_row
    djnz _row
    pop bc
    ld de, $0601
    call mark_area
    pop de
    pop bc
    ld a, d
    or a
    jr z, _none
    dec d
_none:
    ld a, c
    add a, e
    ld c, a
    djnz _pip
    ret

update_clock:
    ld a, (clock_seconds)
    ld hl, clock_shown
    cp (hl)
    ret z
    ld (hl), a
    ld b, '0'
_minute:
    cp 60
    jr c, _minutes
    inc b
    sub 60
    jr _minute
_minutes:
    push af
    ld a, b
    ld bc, 256 * (LAMP_ROW + 4) + 14
    call print_char
    ld a, ':'
    call print_char
    pop af
    ld d, '0'
_ten:
    cp 10
    jr c, _tens
    inc d
    sub 10
    jr _ten
_tens:
    push af
    ld a, d
    call print_char
    pop af
    add a, '0'
    jp print_char

update_message:
    ld hl, message_left
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret nz
    ld d, 0
    jp message
