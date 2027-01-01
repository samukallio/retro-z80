; ============================================================================
;   PERIGEE - pinball for the Retro-Z80, on a table that is two screens high
;
;   Assemble:  python tools/build.py
; ============================================================================

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F

BTN_LEFT:           equ 0
BTN_RIGHT:          equ 1
BTN_UP:             equ 2
BTN_DOWN:           equ 3
BTN_A:              equ 4
BTN_B:              equ 5
BTN_START:          equ 6
BTN_SELECT:         equ 7

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the lower 16K of the ROM.
; The upper 16K can always be read at $8000: everything is there that does not have to be fast,
; the menus and the data.
;
; TABLE is the picture of the whole table, 256 x 502 pixels.  Everything that moves is drawn
; right into it.  Row R of the table is always shown from row R & 255 of the VRAM, and the
; picture starts at the row that is at the top of the screen.  Scrolling therefore only has
; to write the rows that appear, and the status line above them.
;
; After the program are the elements that the ball can touch, see physics.asm.  setup.asm makes
; them, and uses the memory of LIST for its variables.
;
; DIRTY has one byte for every row of the VRAM, and one bit in it for every 4 bytes of the row
; that have changed.  Before the vertical blank, build_list collects these groups in LIST,
; which the interrupt handler can write to the VRAM at full speed.

VARS2:              equ $3300       ; Variables that the interrupt handler does not need.
VARS2_LIMIT:        equ $3440
BANDS:              equ $3440       ; Lists of elements, see make_bands.
LIST_BLOCKS:        equ 40          ; Blocks of 8 groups.  A group takes 70 cycles, and the
LIST_END:           equ $3C00       ; vertical blank has 56 rows of 512 cycles.
LIST:               equ LIST_END - LIST_BLOCKS * 48
DIRTY:              equ $3C00
WIDTHS:             equ $3D00       ; Shapes, see xor_shape.
VARS:               equ $3E00
VARS_LIMIT:         equ $3F38
RECORDS:            equ $3F38       ; For both tables.  They survive a reset.
STACK_TOP:          equ $4000
TABLE:              equ $4000       ; 16K
STATUS:             equ TABLE + TABLE_ROWS * 32
VRAM:               equ $C000
UPPER:              equ $8000       ; Upper half of the ROM

TABLE_ROWS:         equ 502
STATUS_ROWS:        equ 10
VIEW_ROWS:          equ 256 - STATUS_ROWS
CAMERA_MAX:         equ TABLE_ROWS - VIEW_ROWS          ; 256

LATE_FRAMES:        equ 100

LIGHT_COUNT:        equ 30          ; As in tools/table.py.

ARROW:              equ 14          ; Shapes, see xor_shape.
BAR:                equ 15

; --- Balls -------------------------------------------------------------------

; Positions are 24 bits in units of 1/2048 pixel, so the upper two bytes are in units of 1/8
; pixel.  Speeds are in 1/2048 pixel per step, and there are 4 steps per frame.
B_STATE:            equ 0           ; See BALL_*.
B_X:                equ 1
B_Y:                equ 4
B_VX:               equ 7
B_VY:               equ 9
B_SENSOR:           equ 11          ; The one that it is on, 0 = none.
B_TIMER:            equ 12
B_DRAWN:            equ 13          ; Set if it is in TABLE.
B_ADDR:             equ 14          ; Where it is there.
B_OLD_X:            equ 16          ; To find out if it is stuck, see check_stuck.
B_OLD_Y:            equ 17
B_QUARTER:          equ 18          ; Quarter of the gravity well, 0-3 clockwise, or 255.
B_TURN:             equ 19          ; Quarters that it has turned around the hole.
B_SAVE:             equ 20          ; What was there before: 12 rows of 3 bytes.
B_SIZE:             equ 56
BALL_COUNT:         equ 3

BALL_NONE:          equ 0
BALL_PLAY:          equ 1
BALL_PLUNGER:       equ 2           ; On the plunger.
BALL_HELD:          equ 3           ; In the hole.

; --- Variables ---------------------------------------------------------------

org VARS

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
late:               ds 1            ; Frames that do not wait, see present.
list_blocks:        ds 1
sp_save:            ds 2
view:               ds 2            ; VRAM address of the start of the picture.

; Sound.
demo:               ds 1
voices:             ds 3 * 10
music_on:           ds 1
music_speed:        ds 1
music_fast:         ds 1
music_frame:        ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1
control:            ds 1

camera:             ds 2            ; First row of the table on the screen.
camera_target:      ds 2
shake:              ds 1            ; Frames until the picture is still.
status_dirty:       ds 1
info_dirty:         ds 1            ; The right part of the status line has to be drawn again.
score_dirty:        ds 1
message_time:       ds 1            ; Frames until the message disappears.
ticks:              ds 1            ; Counts frames.
seed:               ds 2
input_state:        ds 1
input_pressed:      ds 1

; Physics.
delta_x:            ds 2            ; From an element to the ball.
delta_y:            ds 2
normal_x:           ds 1            ; Direction away from the element, 127 = 1.
normal_y:           ds 1
depth:              ds 1            ; How far the ball is in it.
surface:            ds 2            ; Speed of the surface along the normal.
kind:               ds 1            ; First byte of the element.
hit_event:          ds 1
sensor:             ds 1            ; Event of the one that the ball is on, or 0.
flip_pos:           ds 2            ; Left and right flipper: 0 = down, FLIP_TOP = up.
flip_moves:         ds 2            ; Set while it goes up.
flip_shown:         ds 2            ; Number of the picture.
flip_held:          ds 1            ; Bits 0 and 1: buttons.
flip_side:          ds 1

; The table.  These belong to the current ball ...
lanes:              ds 1            ; One bit for each of the three lanes.
factor:             ds 1            ; Bonus multiplier, 1-5.
bonus:              ds 1            ; BCD, in units of 1000.
saver:              ds 2            ; Frames for which a lost ball comes back.
skill:              ds 1            ; Event of the lane for the skill shot, or 0.
bumper_value:       ds 1            ; BCD, in units of 10.
orbit_time:         ds 1            ; Frames to complete the orbit that has been started,
orbit_from:         ds 1            ; and the event of its start.
boost:              ds 1            ; Frames in which an orbit counts twice.
tilt:               ds 1            ; Grows with every nudge.
tilted:             ds 1
launches:           ds 1            ; Balls that are launched automatically.
launch_wait:        ds 1
jackpots:           ds 1            ; In this multiball.
multiball:          ds 1
balls:              ds 1            ; Number on the table.
bank_time:          ds 1            ; Frames until the targets come back.
plunger:            ds 1
plunger_shown:      ds 1
bumper_time:        ds 5            ; Bumpers and slingshots: frames for which they are lit.

; ... and these to the player.  They are exchanged with player_data.
player_vars:
score:              ds 4            ; BCD, in units of 10, lowest digits first.
ball_number:        ds 1
planet:             ds 1            ; Number of planets that have been visited.
targets:            ds 1            ; Bits 0-5: those that are down.
hole_open:          ds 1
extra_balls:        ds 1
PLAYER_SIZE:        equ $ - player_vars

player:             ds 1
players:            ds 1
light_phase:        ds 4            ; What the four states of a light mean in this frame.
title_time:         ds 2

; The table, 0 or 1, and a copy of its description, see data.asm.
table_number:       ds 1
records_start:      ds 2
table_info:
info_dots:          ds 2
info_dot_count:     ds 1
info_symmetrical:   ds 2
info_fills:         ds 2
info_fill_count:    ds 1
info_others:        ds 2
info_rings:         ds 2
info_lights:        ds 2
info_logo:          ds 2
info_song:          ds 2            ; For normal play
info_names:         ds 2            ; Messages for the 8 steps of the journey
info_open:          ds 2            ; Message when the hole opens
TABLE_INFO_SIZE:    equ $ - table_info

; Table 1: the black hole and its satellite, see horizon.asm.
well:               ds 1            ; 0 = none, WELL_PULL or WELL_PUSH.
satellite_phase:    ds 1
satellite_x:        ds 1            ; Centre
satellite_y:        ds 1
satellite_row:      ds 1            ; Half of satellite_y
satellite_time:     ds 1            ; Frames until it can be hit again.
satellite_shown:    ds 1

VARS_END:

if $ > VARS_LIMIT
    .error "Too many variables"
endif

org VARS2

ball1:              ds B_SIZE * BALL_COUNT
player_data:        ds PLAYER_SIZE * 4
light_want:         ds LIGHT_COUNT  ; 0 = off, 1 = on, 2 = blinks, 3 = blinks fast.
light_shown:        ds LIGHT_COUNT
VARS2_END:

if $ > VARS2_LIMIT
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $                        ; These tables are aligned, and in the first page.
left_masks:                         ; This group, and all to the right.
    db $FF, $FE, $FC, $F8, $F0, $E0, $C0, $80
right_masks:                        ; ... and all to the left.
    db $01, $03, $07, $0F, $1F, $3F, $7F, $FF

include "../library/random.asm"
include "../library/read_input.asm"

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and then runs
; the sound.  Nothing else touches the VRAM.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (frame_ready)
    or a
    jr z, _late
    ld a, (list_blocks)
    or a
    jr z, _view
    ld (sp_save), sp
    ld sp, LIST
    ld b, a
_block:
    rept 8
    pop hl
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    endm
    dec b
    jp nz, _block
    ld sp, (sp_save)
_view:
    ; The picture starts from the last address that was accessed.
    ld hl, (view)
    ld a, (hl)
    xor a
    ld (frame_ready), a
    jr _sound
_late:
    ld a, LATE_FRAMES
    ld (late), a
_sound:
    ld hl, frame_count
    inc (hl)
    push ix
    call sound_tick
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    retn

boot:
    ; Silence the timer, and select square waves.
    xor a
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a
    ld a, r
    ld l, a
    ld h, $5A
    ld (seed), hl
    ld hl, VARS2
    ld de, VARS2 + 1
    ld bc, VARS2_LIMIT - VARS2 - 1
    ld (hl), 0
    ldir
    ld a, 1
    ld (players), a
    call check_records
    xor a
    call load_table
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn, at the start of the next vertical blank.
;
; This normally waits until then, so that the next frame reacts to the newest input.  But when
; a frame was too slow, the next ones start right away for a while.  This makes up for frames
; that take a little longer than 1/50 second.
present:
    call wait_shown                 ; The last one may still be waiting.
    call build_list
    ld a, 1
    ld (frame_ready), a
    ld hl, ticks
    inc (hl)
    ld hl, late
    ld a, (hl)
    or a
    jr z, wait_shown
    dec (hl)
    ret

; Wait until the interrupt has shown the last frame, and LIST is free.  Returns A = 0.
;
; An interrupt between CP and HALT would cost a frame, so there is as little as possible.
wait_shown:
    ld hl, frame_ready
    xor a
_check:
    cp (hl)
    ret z
    halt
    jr _check

; Collect the changed groups in LIST: address, and 4 bytes of data.  Those that do not
; fit stay marked for the next frame.
build_list:
    ; The status line is above the first row of the table.
    ld a, (camera)
    sub STATUS_ROWS
    ld c, a
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or VRAM / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    push hl
    ; Shake: some frames start 2 rows above the status line.
    ld a, (shake)
    or a
    jr z, _still
    dec a
    ld (shake), a
    and 2
    jr z, _still
    ld de, -64
    add hl, de
    set 6, h                        ; VRAM
_still:
    ld (view), hl
    pop hl
    ld de, LIST
    ld a, (status_dirty)
    or a
    jr z, _table
    xor a
    ld (status_dirty), a
    push hl
    pop ix
    ld hl, STATUS
    ld c, STATUS_ROWS
_row:
    ld b, 8
_group:
    ld a, ixl
    ld (de), a
    inc de
    ld a, ixh
    ld (de), a
    inc de
    push bc
    ldi
    ldi
    ldi
    ldi
    ld bc, 4
    add ix, bc
    pop bc
    djnz _group
    ld a, ixh                       ; After the last row of the VRAM follows the first.
    and $1F
    or VRAM / 256
    ld ixh, a
    dec c
    jr nz, _row
_table:
    ld h, DIRTY / 256
    ld a, (camera)
    ld l, a
    ld b, VIEW_ROWS / 6
_scan:
    xor a
    rept 6
    cp (hl)
    call nz, list_row
    inc l
    endm
    djnz _scan
    jp fill_list

; Add the groups of row L of the VRAM.  Returns A = 0.
list_row:
    ld c, (hl)
    ld (hl), a
    push hl
    ; It shows row L of the table, or row L + 256.
    ld a, l
    ld hl, camera
    cp (hl)
    ld l, a
    ld a, (camera + 1)
    adc a, 0
    rrca
    rrca
    rrca
    or TABLE / 256
    ld h, a
    ld a, l
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or h
    ld h, a
    ld a, l
    and $E0
    ld l, a
    inc c
    jr z, _whole_row
_parts:
    dec c
    ld a, c
    and $0F
    jr nz, _group
    ld a, c                         ; Nothing in the left half.
    rrca
    rrca
    rrca
    rrca
    ld c, a
    ld a, l
    add a, 16
    ld l, a
_group:
    srl c
    jr nc, _skip
_copy:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    and $1F
    or VRAM / 256
    ld (de), a
    inc de
    ld a, c
    ld c, $FF                       ; So that B does not change.
    ldi
    ldi
    ldi
    ldi
    ld c, a
    ld a, d
    cp LIST_END / 256
    jp z, _full
    ld a, c
    or a
    jr nz, _group
    pop hl
    ret                             ; A = 0
_skip:
    inc l
    inc l
    inc l
    inc l
    srl c
    jr nc, _skip
    jp _copy
_whole_row:
    ; Is there room for 8 groups?
    push hl
    ld hl, LIST_END - 49
    sbc hl, de
    pop hl
    jr c, _parts
    ld a, h
    and $1F
    or VRAM / 256
    ld ixh, a
    ld c, $FF
    rept 8
    ld a, l
    ld (de), a
    inc de
    ld a, ixh
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    endm
    pop hl
    xor a
    ret
_full:
    ; Put the remaining marks of this row back.
    ld a, l
    dec a
    rrca
    rrca
    and 7
    ld b, a
    inc b
_back:
    sla c
    djnz _back
    pop hl
    ld (hl), c
    pop hl                          ; Leave build_list as well.
    ld a, LIST_BLOCKS
    ld (list_blocks), a
    ret

; Fill the last block with copies of the last group.
fill_list:
    ld hl, LIST
    xor a                           ; Count the blocks.
_find:
    sbc hl, de
    add hl, de
    jr nc, _found
    ld bc, 48
    add hl, bc
    inc a
    jr _find
_found:
    ld (list_blocks), a
    sbc hl, de                      ; Missing bytes.
    ret z
    ld b, h
    ld c, l
    ld hl, -6
    add hl, de
    ldir
    ret

; Move the camera towards camera_target, and mark the rows that appear.
move_camera:
    ld hl, (camera_target)
    ld de, (camera)
    or a
    sbc hl, de
    ret z
    ld c, h                         ; Bit 7: up
    bit 7, c
    jr z, _positive
    ex de, hl
    ld hl, 0
    or a
    sbc hl, de
    ld de, (camera)
_positive:
    ; An eighth of the distance, up to 12 rows, and the last ones slowly.
    add hl, hl
    ld a, h
    cp 3
    jr nc, _fast
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    or a
    jr nz, _limit
    ld a, (ticks)
    and 1
    ret z
    jr _go
_limit:
    cp 12
    jr c, _go
_fast:
    ld a, 12
_go:
    ld b, a
    bit 7, c
    jr nz, _up
    ld l, a
    ld h, 0
    add hl, de
    ld (camera), hl
    ld a, e
    add a, VIEW_ROWS & 255
    jr _mark
_up:
    ld a, e
    sub b
    ld e, a
    jr nc, _same
    dec d
_same:
    ld (camera), de
_mark:
    ld l, a
    ld h, DIRTY / 256
_row:
    ld (hl), $FF
    inc l
    djnz _row
    ld a, 1
    ld (status_dirty), a
    ret

; --- Drawing in the table ----------------------------------------------------

; Mark B rows of C bytes from address DE on.  Changes AF.
mark_box:
    push bc
    push de
    push hl
    ld a, e
    and 31
    ld l, a                         ; First column
    add a, c
    dec a
    rrca
    rrca
    and 7
    add a, right_masks
    ld h, a
    ld a, l
    rrca
    rrca
    and 7
    add a, left_masks
    ld l, a
    ld c, h
    ld h, 0
    ld a, (hl)
    ld l, c
    and (hl)
    ld c, a
    ; Row
    ld a, e
    rlca
    rlca
    rlca
    and 7
    ld l, a
    ld a, d
    add a, a
    add a, a
    add a, a
    or l
    ld l, a
    ld h, DIRTY / 256
_row:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    djnz _row
    pop hl
    pop de
    pop bc
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; HL = address of row DE of the table.  Changes nothing else.
row_address:
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    set 6, h                        ; TABLE
    ret

; Invert the pixels from column B to C in row DE, and mark them.  Changes everything.
xor_span:
    call row_address
    push hl
    ld h, 0
    ld a, b                         ; Groups
    rlca
    rlca
    rlca
    and 7
    add a, left_masks
    ld l, a
    ld d, (hl)
    ld a, c
    rlca
    rlca
    rlca
    and 7
    add a, right_masks
    ld l, a
    ld a, (hl)
    and d
    ld d, DIRTY / 256
    ex de, hl
    or (hl)
    ld (hl), a
    ; Bytes
    ld a, b
    rrca
    rrca
    rrca
    and 31
    ld e, a
    ld a, c
    rrca
    rrca
    rrca
    and 31
    sub e
    ld d, a                         ; Number, less 1
    ld h, 0
    ld a, b
    and 7
    add a, left_masks
    ld l, a
    ld b, (hl)
    ld a, c
    and 7
    add a, right_masks
    ld l, a
    ld c, (hl)
    pop hl
    ld a, l
    or e
    ld l, a
    ld a, d
    or a
    ld a, b
    jr z, _last
    xor (hl)
    ld (hl), a
    inc l
    ld b, d
    jr _middle
_byte:
    ld a, (hl)
    cpl
    ld (hl), a
    inc l
_middle:
    djnz _byte
    ld a, $FF
_last:
    and c
    xor (hl)
    ld (hl), a
    ret

; Invert shape A at column B, row DE.  0-13 are discs with this radius around it.  The others have
; 14 rows, and start there: ARROW, and BAR and BAR_RIGHT, which lean to the side.
xor_shape:
    ld ixh, 0
    ld hl, WIDTHS + ARROW * ARROW
    cp ARROW
    jr c, _disc
    jr z, _other
    ld hl, WIDTHS + ARROW * ARROW + 14
    ld ixh, -1 & 255
    cp BAR
    jr z, _other
    ld ixh, 1
_other:
    ld ixl, 14
    jr _start
_disc:
    push bc
    push de
    ld c, a
    call square                     ; This is where its rows start.
    ld de, WIDTHS
    add hl, de
    ex (sp), hl
    ld b, 0
    or a
    sbc hl, bc
    ex de, hl
    pop hl
    ld a, c
    add a, a
    inc a
    ld ixl, a
    pop bc
_start:
    ld c, 128                       ; For the columns of a bar
_row:
    ld a, (hl)
    inc hl
    push hl
    push de
    push bc
    ld c, a
    ld a, b
    sub c
    ld l, a
    ld a, b
    add a, c
    ld c, a
    ld b, l
    call xor_span
    pop bc
    pop de
    pop hl
    inc de
    ld a, c
    add a, 164                      ; 16 columns in 25 rows
    ld c, a
    jr nc, _same
    ld a, b
    add a, ixh
    ld b, a
_same:
    dec ixl
    jr nz, _row
    ret

; Column B and row DE at HL + 1, with the highest bit of the row in bit 7 of A.
read_position:
    ld d, 0
    rla
    rl d
    inc hl
    ld b, (hl)
    inc hl
    ld e, (hl)
    ret

; Switch light A on or off.
toggle_light:
    ld e, a
    add a, a
    add a, e
    ld hl, (info_lights)
    call add_hl_a
    ld a, (hl)
    ld c, a
    call read_position
    ld a, c
    and 127
    jr xor_shape

; Draw or remove the current picture of flipper B, 0 = left, 1 = right.
toggle_flipper:
    ld a, b
    ld (flip_side), a
    ld hl, flip_shown
    call add_hl_a
    ld a, (hl)
    add a, a
    ld hl, flip_shapes
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld e, (hl)                      ; Row - 256
    inc hl
    ld d, 1
    ld b, (hl)
    inc hl
_row:
    push bc
    ld b, (hl)
    inc hl
    ld c, (hl)
    inc hl
    push hl
    push de
    ld a, (flip_side)
    or a
    jr z, _left
    ld a, 239
    sub c
    ld c, b
    ld b, a
    ld a, 239
    sub c
    ld c, a
_left:
    call xor_span
    pop de
    pop hl
    pop bc
    inc de
    djnz _row
    ret

; Show the flippers in their current positions.
draw_flippers:
    ld b, 0
    call _one
    ld b, 1
_one:
    ld hl, flip_pos
    ld a, b
    call add_hl_a
    ld a, (hl)
    ld c, 0
    cp 3
    jr c, _picture
    inc c
    cp 9
    jr c, _picture
    inc c
_picture:
    ld hl, flip_shown
    ld a, b
    call add_hl_a
    ld a, (hl)
    cp c
    ret z
    push hl
    push bc
    call toggle_flipper
    pop bc
    pop hl
    ld (hl), c
    jp toggle_flipper

; --- Balls -------------------------------------------------------------------

; Draw ball IX, and save what is behind it.
draw_ball:
    ld a, (ix + B_STATE)
    or a
    ret z
    cp BALL_HELD                    ; In the black hole.
    jr nz, _visible
    ld a, (well)
    or a
    ret nz
_visible:
    ; Upper left corner, less 6 pixels.
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    ld de, DRAIN_Y * 8              ; Do not draw into the status line.
    or a
    sbc hl, de
    ret nc
    ld de, 8 * (DRAIN_Y - 6)
    add hl, de
    add hl, hl
    add hl, hl
    ld a, l
    and $E0
    ld e, a
    ld a, h
    or TABLE / 256
    ld d, a
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    ld bc, -48
    add hl, bc
    add hl, hl
    add hl, hl
    ld a, h                         ; Column
    or e
    ld e, a
    ld a, l
    rlca
    rlca
    rlca
    and 7
    ld c, a                         ; Position in the byte
    ld (ix + B_ADDR), e
    ld (ix + B_ADDR + 1), d
    ld (ix + B_DRAWN), 1
    push bc
    ld bc, 12 * 256 + 3
    call mark_box
    pop bc
    ; Save it first.
    push bc
    push de
    push ix
    pop hl
    ld bc, B_SAVE
    add hl, bc
    ex de, hl
    ld a, 12
    ld bc, 12 * 3 + 256             ; So that B does not change.
_save:
    ldi
    ldi
    ldi
    push bc
    ld bc, 29
    add hl, bc
    pop bc
    dec a
    jr nz, _save
    pop de
    pop bc
    ex de, hl
    ld a, c                         ; * 72
    add a, a
    add a, a
    add a, a
    ld c, a
    ld b, 0
    push hl
    ld hl, BALL_SHAPES
    add hl, bc
    add a, a
    add a, a
    ld c, a
    rl b
    add hl, bc
    add hl, bc
    ex de, hl
    pop hl
    ld c, 12
_row:
    rept 3
    ld a, (de)                      ; Pixels that stay
    inc de
    and (hl)
    ld b, a
    ld a, (de)                      ; White pixels
    inc de
    or b
    ld (hl), a
    inc hl
    endm
    ld a, 29
    add a, l
    ld l, a
    jr nc, _same
    inc h
_same:
    dec c
    jr nz, _row
    ret

; Remove ball IX.
undraw_ball:
    ld a, (ix + B_DRAWN)
    or a
    ret z
    ld (ix + B_DRAWN), 0
    ld e, (ix + B_ADDR)
    ld d, (ix + B_ADDR + 1)
    ld bc, 12 * 256 + 3
    call mark_box
    push ix
    pop hl
    ld bc, B_SAVE
    add hl, bc
    ld a, 12
    ld bc, 12 * 3 + 256
_row:
    ldi
    ldi
    ldi
    ex de, hl
    push bc
    ld bc, 29
    add hl, bc
    pop bc
    ex de, hl
    dec a
    jr nz, _row
    ret

; --- Status line -------------------------------------------------------------

; Print the text at DE from column C on, up to the 0.
print:
    ld a, (de)
    inc de
    or a
    ret z
    call print_char
    jr print

; Print character A in column C, and go to the next one.  Changes AF.
print_char:
    push hl
    push de
    push bc
    ld b, 0
    ld hl, STATUS
    add hl, bc
    ex de, hl
    call draw_char
    ld a, 1
    ld (status_dirty), a
    pop bc
    inc c
    pop de
    pop hl
    ret

; Draw character A at address DE.  Keeps C.
draw_char:
    push hl
    call char_address
    ld b, 8
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, 32
    add a, e
    ld e, a
    jr nc, _same
    inc d
_same:
    djnz _row
    pop hl
    ret

; HL = address of character A in the font.  Keeps DE.
char_address:
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    push de
    ld de, font_data
    add hl, de
    pop de
    ret

; Print A as two BCD digits.
print_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call print_digit
    pop af
print_digit:
    and 15
    add a, "0"
    jr print_char

include "physics.asm"
include "horizon.asm"
include "game.asm"
include "sound.asm"
include "setup.asm"                ; It fits, and is faster here than in the ROM.

program_end:

BALL_SHAPES:        equ program_end ; The ball in 8 positions, see draw_ball.
ELEMENTS:           equ BALL_SHAPES + 8 * 72

if ELEMENTS + 2800 > VARS2
    .error "Too much code"
endif

code_end:                           ; What loader.asm unpacks.

org LIST

include "setup_vars.asm"

; --- Upper half of the ROM ---------------------------------------------------

org UPPER

include "data.asm"                  ; Starts with tables that are aligned.
include "menus.asm"
include "texts.asm"
include "effects.asm"

upper_end:

if $ > VRAM
    .error "The upper half of the ROM is full"
endif

end
