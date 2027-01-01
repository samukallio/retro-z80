; --- One step of the game ----------------------------------------------------
;
; The game runs at 25 steps per second, which is one in 2 frames.

OUTCOME_CAUGHT:     equ 1
OUTCOME_WON:        equ 2
OUTCOME_LEFT:       equ 3           ; The player has given up.

THIEF_SIZE:         equ 5           ; Half of it
WALK_SPEED:         equ 2           ; Pixels per step
RUN_SPEED:          equ 3
REACH:              equ 15          ; How far it can reach, in pixels from centre to centre.
REACH_BELT:         equ 22          ; The same for a key on the belt of a guard.
STEP_NOISE:         equ 60          ; How far a loud footstep can be heard, in pixels.
VIAL_NOISE:         equ 96
VIAL_TIME:          equ 18          ; Steps that it flies.
LAMP_BOX:           equ 6           ; A lamp can shine on this many cells in every direction.

play_step:
    call begin_list
    call restore_sprites
    ld hl, step_count
    inc (hl)
    ld a, (no_thief)
    or a
    jr nz, _no_thief
    call count_time
    call move_thief
    call move_vial
    call touch_things
_no_thief:
    call move_guards
    call path_work
    call star_light
; Draw everything, and show it.
draw_step:
    call draw_lights
    call test_light
    call place_sprites
    call draw_sprites
    call list_lights
    call list_sprites
    call end_list
    call panel_work
    call follow_music

; Show the finished picture 2 frames after the last one, or as soon as possible.
show_list:
    ld a, (shown)
    ld c, a
    ld a, (frame_count)
    sub c
    cp 2
    jr c, _in_time
    ld hl, frames_late
    inc (hl)
_in_time:
    or a
    jr nz, _now
    ; An interrupt between a check and its HALT costs a frame, so there is as little as possible between them.
    ld hl, frame_count
    ld a, c
    cp (hl)
    jr nz, _now
    halt
_now:
    ld hl, LIST
    ld (list_next), hl
    ld a, (list_parts)
    ld (list_ready), a
_wait:
    call poll_input
    ld hl, list_ready
    xor a
    cp (hl)
    jr z, _shown
    halt
    jr _wait
_shown:
    ld a, (frame_count)
    ld (shown), a
    ld hl, ready
    inc (hl)
; Collect the buttons that are pressed in any frame.  The last time is right before they are needed.
poll_input:
    call read_input
    ld hl, presses
    ld a, (input_pressed)
    or (hl)
    ld (hl), a
    ret

list_lights:
    ld ix, lights
    ld bc, LIGHTS * 256
_light:
    push bc
    bit 0, (ix + L_CHANGED)
    call nz, list_light
    ld (ix + L_CHANGED), 0
    pop bc
    ld a, c
    add a, LIGHT_EXTENT
    ld c, a
    ld de, L_SIZE
    add ix, de
    djnz _light
    ret

; Add the cells of all sprites that have moved.
list_sprites:
    ld ix, sprites
    ld b, SPRITES
_sprite:
    push bc
    push ix
    pop hl
    ld d, h
    ld a, l
    add a, P_OLD
    ld e, a
    jr nc, _same_page
    inc d
_same_page:
    ld b, 4
_compare:
    ld a, (de)
    cp (hl)
    jr nz, _moved
    inc hl
    inc de
    djnz _compare
_next:
    pop bc
    ld de, P_SIZE
    add ix, de
    djnz _sprite
    ret
_moved:
    ; If both places are close to each other, one rectangle covers them.
    ld a, (ix + P_IMAGE + 1)
    or a
    ld e, (ix + P_OLD + P_X)
    ld d, (ix + P_OLD + P_Y)
    jr z, _only_old
    ld c, (ix + P_X)
    ld b, (ix + P_Y)
    ld a, (ix + P_OLD + P_IMAGE + 1)
    or a
    jr z, _only_new
    ld a, c
    sub e
    add a, 8
    cp 17
    jr nc, _two
    ld a, b
    sub d
    add a, 8
    cp 17
    jr nc, _two
    call list_area
    jr _listed
_two:
    push de
    ld d, b
    ld e, c
    call list_area
    pop de
_only_old:
    ld b, d
    ld c, e
    call list_area
    jr _listed
_only_new:
    ld d, b
    ld e, c
    call list_area
_listed:
    push ix
    pop hl
    ld d, h
    ld e, l
    ld bc, P_OLD
    add hl, bc
    ex de, hl
    ld c, 4
    ldir
    jr _next

; Add the cells of sprites at C, B and at E, D.
list_area:
    ld a, c
    cp e
    jr c, _ordered
    ld c, e
    ld e, a                         ; C = on the left, E = on the right
_ordered:
    ld a, b
    cp d
    jr c, _ordered2
    ld b, d
    ld d, a                         ; B = above, D = below
_ordered2:
    ld a, d
    add a, 7
    rrca
    rrca
    rrca
    and $1F
    ld d, a                         ; Last row
    ld a, b
    sub 8
    rrca
    rrca
    rrca
    and $1F
    ld b, a
    ld a, e
    add a, 7
    rrca
    rrca
    rrca
    and $1F
    ld e, a                         ; Last column
    ld a, c
    sub 8
    rrca
    rrca
    rrca
    and $1F
    ld c, a
; Add the rows B to D, columns C to E.
list_cells:
    ld a, d
    sub b
    inc a
    ld d, a
    ld a, e
    sub c
    inc a                           ; Columns
    ld e, c
    ld c, d                         ; Rows
    push af
    ld a, b
    add a, SHADOW / 256
    ld d, a
    pop af
    ld b, c
_row:
    push bc
    push de
    push af
    call list_run
    pop af
    pop de
    pop bc
    inc d
    djnz _row
    ret

; HL = address in MAP of the cell at pixel B, C.  Keeps the other registers except for A.
map_address:
    ld a, c
    and $F8
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    add a, l
    ld l, a
    ld a, h
    add a, MAP / 256
    ld h, a
    ret

; --- The thief ---------------------------------------------------------------

; Buttons that were pressed since the last call.
new_presses:
    ld hl, presses
    ld a, (hl)
    ld (hl), 0
    ret

count_time:
    ld hl, second_steps
    inc (hl)
    ld a, (hl)
    cp 25
    ret nz
    ld (hl), 0
    ld hl, seconds
    ld a, (hl)
    add a, 1
    daa
    cp $60
    jr c, _second
    xor a
_second:
    ld (hl), a
    ret nz
    inc hl
    ld a, (hl)
    cp $99
    ret z
    add a, 1
    daa
    ld (hl), a
    ret

move_thief:
    call new_presses
    ld c, a
    ld hl, thief_busy
    ld a, (hl)
    or a
    jr z, _free
    dec (hl)
    ret
_free:
    bit BTN_START, c
    jp nz, pause
    bit BTN_A, c
    call nz, use_hands
    ; Direction: B = horizontal, C = vertical.
    ld a, (input_state)
    ld e, a
    ld bc, 0
    bit BTN_LEFT, e
    jr z, _not_left
    dec b
_not_left:
    bit BTN_RIGHT, e
    jr z, _not_right
    inc b
_not_right:
    bit BTN_UP, e
    jr z, _not_up
    dec c
_not_up:
    bit BTN_DOWN, e
    jr z, _not_down
    inc c
_not_down:
    ld a, b
    or c
    jr nz, _walks
    ld (thief_walk), a
    ld (step_noise), a
    ret
_walks:
    ld (move_y), bc                 ; and move_x
    ; It looks in the direction of one of the buttons, and keeps it if there is another one.
    ld hl, thief_dir
    ld a, b
    or a
    jr z, _vertical
    ld d, 0
    jp m, _side
    inc d
_side:
    ld a, c
    or a
    jr z, _turn
    ld a, (hl)
    cp d
    jr z, _speed
    cp 2
    jr c, _turn                     ; It looked to the other side.
    ld d, 2
    bit 7, c
    jr nz, _turn
    inc d
    jr _turn
_vertical:
    ld d, 2
    bit 7, c
    jr nz, _turn
    inc d
_turn:
    ld (hl), d
_speed:
    ld d, WALK_SPEED
    bit BTN_B, e
    jr z, _slow
    inc d
_slow:
    ld a, (thief_walk)
    add a, d
    ld (thief_walk), a
    push de
    call make_noise
    pop de
    ; On a diagonal, 2 pixels in every other step, and one less when it runs.
    ld a, b
    or a
    jr z, _go
    ld a, c
    or a
    jr z, _go
    bit 0, d
    jr nz, _less                    ; 3 to 2
    ld a, (step_count)
    rra
    jr c, _go
_less:
    dec d
_go:
    ld b, d
_pixel:
    push bc
    ld a, (move_x)
    or a
    call nz, go_horizontal
    ld a, (move_y)
    or a
    call nz, go_vertical
    pop bc
    djnz _pixel
    ret

; Is there something solid at pixel B, C?  NZ = yes.
is_solid:
    call map_address
    bit CELL_SOLID, (hl)
    ret

; Go one pixel in direction A, -1 or 1.  If only one corner is in the way, go around it.
go_horizontal:
    ld e, a
    ld a, (thief_x)
    ld b, a
    bit 7, e
    ld a, THIEF_SIZE
    jr z, _right
    ld a, 255 - THIEF_SIZE
_right:
    add a, b
    ld b, a
    ld a, (thief_y)
    sub THIEF_SIZE
    ld c, a
    call is_solid
    ld d, 0
    jr z, _upper_free
    inc d
_upper_free:
    ld a, c
    add a, 2 * THIEF_SIZE - 1
    ld c, a
    call is_solid
    jr z, _lower_free
    inc d
    inc d
_lower_free:
    ; A lamp is smaller than the thief, and fits between the corners.
    ld a, c
    sub THIEF_SIZE
    ld c, a
    call is_solid
    ld a, d
    jr z, _middle_free
    or a
    ret z
_middle_free:
    or a
    jr z, _go
    ld hl, move_y
    ld b, 1                         ; Only the upper one: go down.
    dec a
    jr z, _around
    ld b, -1
    dec a
    ret nz
_around:
    ld a, (hl)
    or a
    ret nz
    ld a, b
    jr go_vertical
_go:
    ld hl, thief_x
    ld a, (hl)
    add a, e
    ld (hl), a
    ret

go_vertical:
    ld e, a
    ld a, (thief_y)
    ld c, a
    bit 7, e
    ld a, THIEF_SIZE
    jr z, _down
    ld a, 255 - THIEF_SIZE
_down:
    add a, c
    ld c, a
    ld a, (thief_x)
    sub THIEF_SIZE
    ld b, a
    call is_solid
    ld d, 0
    jr z, _left_free
    inc d
_left_free:
    ld a, b
    add a, 2 * THIEF_SIZE - 1
    ld b, a
    call is_solid
    jr z, _right_free
    inc d
    inc d
_right_free:
    ld a, b
    sub THIEF_SIZE
    ld b, a
    call is_solid
    ld a, d
    jr z, _middle_free
    or a
    ret z
_middle_free:
    or a
    jr z, _go
    ld hl, move_x
    ld b, 1
    dec a
    jr z, _around
    ld b, -1
    dec a
    ret nz
_around:
    ld a, (hl)
    or a
    ret nz
    ld a, b
    jp go_horizontal
_go:
    ld hl, thief_y
    ld a, (hl)
    add a, e
    ld (hl), a
    ret

; Footsteps are loud when the thief runs, and on gravel.  Keeps BC and DE.
make_noise:
    push bc
    push de
    ld a, (thief_x)
    ld b, a
    ld a, (thief_y)
    ld c, a
    call map_address
    pop de
    push de
    bit CELL_GRAVEL, (hl)
    jr nz, _loud
    bit 0, d
    jr z, _quiet
_loud:
    ld hl, step_noise
    ld a, (hl)
    or a
    jr z, _now
    dec (hl)
    jr _quiet
_now:
    ld (hl), 8
    rst sound
    db SFX_STEP
    ld d, STEP_NOISE
    call noise
_quiet:
    pop de
    pop bc
    ret

; A noise at B, C that can be heard up to D pixels away.
noise:
    ld a, b
    ld (effect_x), a
    ld a, c
    ld (effect_y), a
    xor a
    ld (effect_kind), a
    ld a, 6
    ld (effect_time), a
    jp guards_hear

; A was pressed: put out a lamp, take a key, or throw a vial.
use_hands:
    push bc
    ; A lamp?
    ld ix, LAMPS
    ld b, LAMPS_MAX
_lamp:
    ld a, (ix + LAMP_STATE)
    cp LAMP_LIT
    jr nz, _next_lamp
    ld a, (ix + LAMP_COLUMN)
    call near_column
    jr nc, _next_lamp
    ld a, (ix + LAMP_ROW)
    call near_row
    jr nc, _next_lamp
    ld a, LAMP_OUT
    call put_out
    ld a, 6
    ld (thief_busy), a
    jr _done
_next_lamp:
    ld de, LAMP_SIZE
    add ix, de
    djnz _lamp
    ; A key on the belt of a guard?
    ld ix, guards
    ld b, GUARDS
_guard:
    ld a, (ix + G_KEY)
    or a
    jr z, _next_guard
    ld a, (ix + G_X)
    ld hl, thief_x
    sub (hl)
    add a, REACH_BELT
    cp 2 * REACH_BELT + 1
    jr nc, _next_guard
    ld a, (ix + G_Y)
    inc hl
    sub (hl)
    add a, REACH_BELT
    cp 2 * REACH_BELT + 1
    jr nc, _next_guard
    ld (ix + G_KEY), 0
    ld a, 1
    ld (has_key), a
    rst sound
    db SFX_KEY
    jr _done
_next_guard:
    ld de, G_SIZE
    add ix, de
    djnz _guard
    ; A vial.
    ld a, (vial_time)
    or a
    jr nz, _done
    ld hl, vials
    ld a, (hl)
    or a
    jr z, _done
    dec (hl)
    ld a, VIAL_TIME
    ld (vial_time), a
    ld hl, (thief_x)
    ld (vial_x), hl
    ld a, (thief_dir)
    ld (vial_dir), a
    rst sound
    db SFX_THROW
_done:
    pop bc
    ret

; Carry is set if the thief can reach the middle of column or row A.
near_column:
    ld hl, thief_x
    jr near
near_row:
    ld hl, thief_y
near:
    add a, a
    add a, a
    add a, a
    add a, 4
    sub (hl)
    add a, REACH
    cp 2 * REACH + 1
    ret

move_vial:
    ld a, (vial_time)
    or a
    ret z
    dec a
    ld (vial_time), a
    jr z, _break
    ld b, 6
_pixel:
    push bc
    ld a, (vial_dir)
    ld hl, vial_x
    cp 2
    jr c, _horizontal
    inc hl
_horizontal:
    rra
    jr c, _more
    dec (hl)
    jr _moved
_more:
    inc (hl)
_moved:
    ld hl, (vial_x)
    ld b, l
    ld c, h
    call map_address
    bit CELL_OPAQUE, (hl)
    jr nz, _wall
    call vial_lamp
    pop bc
    ret c
    djnz _pixel
    ret
_wall:
    pop bc
    ; Back out of the wall, so that the guards can go there.
    ld a, (vial_dir)
    ld hl, vial_x
    cp 2
    jr c, _back
    inc hl
_back:
    rra
    ld a, -2
    jr c, _add
    ld a, 2
_add:
    add a, (hl)
    ld (hl), a
_break:
    xor a
    ld (vial_time), a
    rst sound
    db SFX_BREAK
    ld hl, (vial_x)
    ld b, l
    ld c, h
    ld d, VIAL_NOISE
    jp noise

; Does the vial hit a lamp?  Carry = yes.
vial_lamp:
    ld ix, LAMPS
    ld b, LAMPS_MAX
_lamp:
    ld a, (ix + LAMP_STATE)
    dec a
    jr z, _try                      ; LAMP_LIT or LAMP_OUT
    dec a
    jr nz, _next
_try:
    ld a, (ix + LAMP_COLUMN)
    ld hl, vial_x
    call _near
    jr nc, _next
    ld a, (ix + LAMP_ROW)
    inc hl
    call _near
    jr nc, _next
    xor a
    ld (vial_time), a
    ld a, LAMP_WET
    call put_out
    scf
    ret
_next:
    ld de, LAMP_SIZE
    add ix, de
    djnz _lamp
    or a
    ret
_near:
    add a, a
    add a, a
    add a, a
    add a, 4
    sub (hl)
    add a, 9
    cp 19
    ret

; Lamp IX goes out, with the new state A.
put_out:
    ld (ix + LAMP_STATE), a
    ld a, 1
    ld (effect_kind), a
    ld a, 9
    ld (effect_time), a
    ld a, (ix + LAMP_COLUMN)
    call cell_middle
    ld (effect_x), a
    ld a, (ix + LAMP_ROW)
    call cell_middle
    ld (effect_y), a
    rst sound
    db SFX_HISS
; Lamp IX has changed: draw it, and the light around it.
change_lamp:
    push ix
    ld a, (ix + LAMP_STATE)
    add a, TILE_LAMP_LIT - LAMP_LIT
    ld c, (ix + LAMP_COLUMN)
    ld b, (ix + LAMP_ROW)
    call put_tile
    pop ix
    push ix
    call relight
    pop ix
    ret
cell_middle:
    add a, a
    add a, a
    add a, a
    add a, 4
    ret

; Collect what the thief touches, and open doors.
touch_things:
    ld ix, THINGS
    ld b, THINGS_MAX
_thing:
    push bc
    push ix
    ld a, (ix + THING_KIND)
    or a
    call nz, _touch
    pop ix
    pop bc
    ld de, THING_SIZE
    add ix, de
    djnz _thing
    ; The way out.
    ld a, (has_treasure)
    or a
    ret z
    ld hl, exit_x
    ld a, (thief_x)
    sub (hl)
    add a, 8
    cp 17
    ret nc
    inc hl
    ld a, (thief_y)
    sub (hl)
    add a, 8
    cp 17
    ret nc
    ld a, OUTCOME_WON
    ld (outcome), a
    ret
_touch:
    cp THING_DOOR
    jr nc, _door
    ld c, 4                         ; Distance of its centre.
    cp THING_TREASURE
    jr c, _small
    ld c, 8
_small:
    ld hl, thief_x
    ld a, (ix + THING_COLUMN)
    call _near
    ret nc
    ld hl, thief_y
    ld a, (ix + THING_ROW)
    call _near
    ret nc
    jp take_thing
_near:
    add a, a
    add a, a
    add a, a
    add a, c
    sub (hl)
    add a, 9
    cp 19
    ret
_door:
    ld a, (has_key)
    or a
    ret z
    ld a, (ix + THING_COLUMN)
    call near_column
    ret nc
    ld a, (ix + THING_ROW)
    call near_row
    ret nc
    jp open_doors

; Carry the star: it is a light that moves.
star_light:
    ld a, (thief_star)
    or a
    ret z
    ld hl, (thief_x)
    ld ix, lights + (LIGHTS - 1) * L_SIZE
    ld de, star_shape
; Light IX is now at L, H and has the shape DE.
set_light:
    ld a, (ix + L_X)
    sub l
    ld c, a
    ld a, (ix + L_Y)
    sub h
    or c
    ld c, a
    ld a, (ix + L_SHAPE)
    sub e
    or c
    ld c, a
    ld a, (ix + L_SHAPE + 1)
    sub d
    or c
    ret z
    ld (ix + L_X), l
    ld (ix + L_Y), h
    ld (ix + L_SHAPE), e
    ld (ix + L_SHAPE + 1), d
    ld (ix + L_CHANGED), 1
    ret

; Is there light on the thief?  In the light, the pixels are the same as in LIT, and in the dark none
; of them is.  Two of five points have to be lit.  There must not be any sprites in the picture.
test_light:
    ld a, (no_thief)
    or a
    ret nz
    ld ix, light_points
    ld de, 5 * 256                  ; D = points, E = those that are lit
_point:
    ld a, (thief_x)
    add a, (ix + 0)
    ld b, a
    ld a, (thief_y)
    add a, (ix + 1)
    ld c, a
    ; Address of the pixel.
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    ld a, (hl)
    set 5, h                        ; LIT
    xor (hl)
    ld c, a
    ld a, b
    and 7
    ld b, a
    inc b
    ld a, c
_bit:
    rrca
    djnz _bit
    jr c, _dark
    inc e
_dark:
    inc ix
    inc ix
    dec d
    jr nz, _point
    ld a, e
    cp 2
    ld a, 0
    jr c, _hidden
    inc a
_hidden:
    ld (thief_lit), a
    ret
light_points:
    db 0, 0, -3, -3, 2, -3, -3, 3, 2, 3

; --- Changing the level ------------------------------------------------------

; Draw tile A at row B, column C of the floor.  Where the light is stays the same: in the dark, the floor
; is LIT inverted, so the difference between a picture and LIT does not change.
; There must not be any sprites in SHADOW.
put_tile:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, tile_data
    add hl, de
    ex de, hl                       ; DE = tile
    push bc
    ld a, b
    add a, LIT / 256
    ld h, a
    ld l, c
    ld b, 8
_row:
    ld a, (de)
    cpl                             ; In the light, it is black on white.
    xor (hl)
    ld c, a                         ; C = change
    xor (hl)
    ld (hl), a
    res 5, h                        ; SHADOW
    ld a, (hl)
    xor c
    ld (hl), a
    ld a, h
    xor (SHADOW xor STATIC) / 256
    ld h, a
    ld a, (hl)
    xor c
    ld (hl), a
    ld a, h
    xor (LIT xor STATIC) / 256
    ld h, a
    inc de
    ld a, l
    add a, 32
    ld l, a
    djnz _row
    pop bc
    ld a, b
    add a, SHADOW / 256
    ld d, a
    ld e, c
    ld a, 1
    jp list_run

; The lamp IX has changed, or something beside it: make the light in STATIC again.
relight:
    call lamp_box
    call darken_box
    call lamp_lights
; STATIC has changed in the box: show it, and draw all lanterns again.
show_box:
    ld hl, lights + L_CHANGED
    ld de, L_SIZE
    ld b, LIGHTS
_light:
    ld (hl), 1
    add hl, de
    djnz _light
    ld hl, (box)
    ld a, h
    add a, SHADOW / 256
    ld d, a
    ld e, l
    ld a, (box + 3)
    ld b, a
_row:
    push bc
    push de
    ld a, (box + 2)
    push af
    push de
    call erase_run
    pop de
    pop af
    call list_run
    pop de
    pop bc
    inc d
    djnz _row
    ret

; The box around lamp IX.
lamp_box:
    ld hl, box
    ld a, (ix + LAMP_COLUMN)
    ld c, CELL_COLUMNS - 2
    call _range
    ld a, (ix + LAMP_ROW)
    ld c, CELL_ROWS - 2
_range:
    ; First one and number.
    ld b, a
    add a, LAMP_BOX
    cp c
    jr c, _high
    ld a, c
_high:
    ld c, a
    ld a, b
    sub LAMP_BOX
    jr z, _low
    jr nc, _inside
_low:
    ld a, 1
_inside:
    ld (hl), a
    ld b, a
    ld a, c
    sub b
    inc a
    inc hl
    inc hl
    ld (hl), a
    dec hl
    ret

; Make the box dark in STATIC.
darken_box:
    ld hl, (box)
    ld a, h
    add a, LIT / 256
    ld d, a
    ld e, l                         ; DE = picture
    ld a, (box + 3)
    ld b, a
_row:
    push bc
    push de
    ld a, (box + 2)
    ld b, a
_cell:
    push bc
    ; Address in the map: row * 32 + column.
    ld a, d
    sub LIT / 256
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, e
    add a, l
    ld l, a
    ld a, h
    add a, MAP / 256
    ld h, a
    bit CELL_OPAQUE, (hl)
    jr nz, _wall
    ld h, d
    ld l, e
    ld b, 8
_line:
    ld a, (hl)
    cpl
    res 6, h                        ; LIT to STATIC
    ld (hl), a
    set 6, h
    ld a, l
    add a, 32
    ld l, a
    djnz _line
_wall:
    inc e
    pop bc
    djnz _cell
    pop de
    inc d
    pop bc
    djnz _row
    ret

; Draw all burning lamps that can reach the box into STATIC.
lamp_lights:
    ld ix, LAMPS
    ld b, LAMPS_MAX
_lamp:
    push bc
    ld a, (ix + LAMP_STATE)
    cp LAMP_LIT
    jr z, _burns
    cp LAMP_STAR
    jr nz, _next
_burns:
    ld hl, box
    ld a, (ix + LAMP_COLUMN)
    call _reaches
    jr nc, _next
    ld a, (ix + LAMP_ROW)
    call _reaches
    jr nc, _next
    ld a, (ix + LAMP_COLUMN)
    call _middle
    ld (light_x), a
    ld a, (ix + LAMP_ROW)
    call _middle
    ld (light_y), a
    ld a, STATIC / 256
    ld (light_target), a
    push ix
    ld hl, lamp_shape
    call draw_light
    pop ix
_next:
    ld de, LAMP_SIZE
    add ix, de
    pop bc
    djnz _lamp
    ret
_reaches:
    ; First - 6 <= A < first + number + 6
    add a, LAMP_BOX
    sub (hl)
    inc hl
    inc hl
    ld c, a
    ld a, (hl)
    add a, 2 * LAMP_BOX
    dec hl
    ld b, a
    ld a, c
    cp b
    ret
_middle:
    add a, a
    add a, a
    add a, a
    add a, 4
    ret
