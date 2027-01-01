; ============================================================================
;   APEX - a road race at night, for the Retro-Z80
;
;   Assemble:  python tools/build.py
; ============================================================================

; All constants, and the addresses in the upper half of the ROM, see upper.asm.
include "build/upper.sym"

; --- Variables ---------------------------------------------------------------

org VARS

frame_ready:        ds 1            ; Number of lists that wait for the interrupt.
frame_count:        ds 1            ; Counts interrupts.
list_first:         ds 2            ; The one that is next,
list_second:        ds 2            ; and the one after it.
sp_save:            ds 2
flush_return:       ds 2
draw_return:        ds 2

top_row:            ds 1            ; First row of the road on the screen.
rows_flat:          ds 1            ; Set if the rows of the lines are those of a flat road.


pairs:              ds 1            ; Set if rows are drawn in pairs,
pair_bit:           ds 1            ; and then 1 while that is done.
far_row:            ds 1            ; First of the rows that are far away
old_top:            ds 1            ; top_row in the last frame
start_row:          ds 1
last_row:           ds 1
half_line:          ds 2
last_value:         ds 1
save_row:           ds 2
slow_hl:            ds 2
slow_de:            ds 2
slow_bc:            ds 2
slow_iy:            ds 2
row:                ds 1
row_style:          ds 1
new_left:           ds 1
new_right:          ds 1
new_dash:           ds 1
row_start:          ds 2

; Sprites
object_count:       ds 1
objects_left:       ds 1
object:             ds 2
new_object:         ds OBJECT_SIZE
object_side:        ds 1
source:             ds 2
width:              ds 1
rows:               ds 1
shift_mask:         ds 1
player_shown:       ds 1
sky_x:              ds 1            ; Position of the hills at the horizon,
sky_curve:          ds 1            ; and the curve that the player has just driven through.
sky_line:           ds 1            ; Rows that are not there yet.

if $ > VARS_LIMIT
    .error "Too many variables"
endif

org VARS2

; The game
input_state:        ds 1
input_pressed:      ds 1
buttons:            ds 1
seed:               ds 2
mode:               ds 1
stage:              ds 1
last_frame:         ds 1
elapsed:            ds 1            ; Frames since the last step
draft:              ds 1            ; More speed behind another car
cars_frame:         ds 1
cars_elapsed:       ds 1
ahead:              ds 1            ; Rivals in front of the player
place:              ds 1
extra_time:         ds 1
points:             ds 2

seconds:            ds 1            ; The first bytes of a stage are copied here, see tools/stages.py.
trucks:             ds 1
rival_speed:        ds 1
truck_kind:         ds 1
scenery:            ds 2            ; Two kinds of objects next to the road
grip:               ds 2            ; Change of the steering per frame
finish:             ds 2            ; Blocks
stage_song:         ds 2
skyline:            ds 2            ; The hills at the horizon: SKY_ROWS rows of 32 bytes
stage_ground:       ds 2
stage_moon:         ds 2
stage_copy_end:
checkpoint:         ds 2
segment_left:       ds 1
second_frames:      ds 1
track_next:         ds 2

stage_variables:                    ; 0 at the start of a stage
pos:                ds 4            ; Position on the track: 1/256, 1, and 256 = one block.
player_x:           ds 2            ; 1/128 pixel at the bottom of the screen, 0 = middle
speed:              ds 2            ; 1/256 blocks per frame, in the upper byte
steering:           ds 2            ; Change of player_x per frame
crash_time:         ds 1
block_ahead:        ds 2
curve_target:       ds 2            ; And the curve itself.
hill_target:        ds 2
hills_ahead:        ds 1            ; Number of blocks that are not flat.
turn:               ds 1            ; The edges only move in every second frame.
hit_block:          ds 1
heavy:              ds 1            ; Frames in which the stripes only move every second time
stage_variables_end:

; Texts
clearing:           ds 1
queue_length:       ds 1
message_time:       ds 1
text_next:          ds 2
shown:              ds 3            ; Numbers on the screen: time, place, speed

; Sound
engine_on:          ds 1
music_off:          ds 1
song:               ds 2
voices:             ds 2 * V_SIZE2
music_on:           ds 1
music_speed:        ds 1
music_frame:        ds 1
music_bits:         ds 1
sfx_left:           ds 1
sfx_number:         ds 1
sfx_noise:          ds 2            ; And the change of the timer count
sfx_next:           ds 2
sfx_period:         ds 2

if $ > VARS2_LIMIT
    .error "Too many variables"
endif

org (P_ROW + 2) * 256
cars:               ds CARS * C_SIZE
org (P_ROW + 3) * 256
objects:            ds OBJECTS * OBJECT_SIZE
order:              ds OBJECTS * 2  ; Width of the road, and low byte of the address
org P_NEW_DASH * 256 + 2
queue:              ds QUEUE_SIZE * 4

org $4C00
old_boxes:          ds IDS * 4      ; First and last column and row of every sprite
boxes:              ds IDS * 4

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    call boot
    jp main

include "../library/random.asm"
include "../library/read_input.asm"

    ds $0066 - $

; The vertical blank interrupt executes the finished list, and then runs the sound.
; Nothing else touches the VRAM.  The list only changes HL.
nmi:
    push af
    push hl
    ld a, (frame_ready)
    or a
    jr z, _late
    dec a
    ld (frame_ready), a
    ld hl, (list_first)
    ld (_list + 1), hl
_list:
    call 0
    ld hl, (list_second)
    ld (list_first), hl
    ld a, (VRAM)                    ; The picture starts at the last address that was used.
_late:
    ld hl, frame_count
    inc (hl)
    push bc
    push de
    push ix
    call sound_tick
    pop ix
    pop de
    pop bc
    pop hl
    pop af
    retn

; --- Lists -------------------------------------------------------------------

LIST_SPACE:         equ $0400       ; For anything between two checks: 6 bytes for every row, or a sprite
LIST_MAX:           equ 1060 * 6    ; What fits into the vertical blank, in bytes.

; Wait until the last list is done.  Changes A.
wait_list:
    ld a, (frame_ready)
    or a
    ret z
    halt                            ; Until the interrupt
    jr wait_list

; Wait until the last list is done, and start a new one.
begin_list:
    call wait_list
    pop hl
    ld (sp_save), sp
    ld sp, LIST_END
    jp (hl)

; If the list is nearly full, show what is in it, and go on with an empty one.  Changes AF and HL'.
check_space: macro
    local enough
    exx
    ld hl, 0 - LIST - LIST_SPACE
    add hl, sp
    jr c, enough
    ld hl, enough
    jp flush_list
enough:
    exx
    endm

flush_list:
    ld (flush_return), hl
    ld hl, 0
    add hl, sp
    ld sp, (sp_save)
    push bc
    push de
    call show_list
    call wait_list
    pop de
    pop bc
    ld sp, LIST_END
    ld hl, (flush_return)
    jp (hl)

; The list is complete.
end_list:
    pop ix
    ld hl, 0
    add hl, sp
    ld sp, (sp_save)
    push ix
; HL = start of a list.  It ends with a jump to the list for the sprites.
show_list:
    ld (list_first), hl
    ex de, hl
    ld hl, (LIST_END + 1)
    ld (list_second), hl
    add hl, de                      ; Starts of both parts: how much space is left?
    ld de, LIST_MAX - LIST_END - LIST_TOP
    add hl, de
    ld a, $C3
    ld b, 1
    bit 7, h
    jr z, _fits
    ; Too long: the sprites have to wait for the next frame.
    ld a, $C9
    inc b
_fits:
    ld (LIST_END), a
    ld a, b
    ld (frame_ready), a
    ret

; HL = HL + A.  Changes A.
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

include "sound.asm"
include "road.asm"
include "sprites.asm"
include "game.asm"
include "menus.asm"

resident_end:
code_end:

if $ > PAGES
    .error "Too much code"
endif

end
