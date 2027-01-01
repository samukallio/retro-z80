; ============================================================================
;   APEX - a road race at night, for the Retro-Z80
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
START_OR_A:         equ $50
LEFT_OR_RIGHT:      equ $03

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; SHADOW is a copy of the lower part of the VRAM, but without the cars and everything else that
; stands on the road.  LIST is the program that the vertical blank interrupt executes to
; change the VRAM.  It grows downwards, and is also the stack while it is made.

PAGES:              equ $3000       ; See below.
TRACK_CURVE:        equ $3F00       ; The track ahead, one byte for every block.  These three have
TRACK_HILL:         equ $3F40       ; 64 bytes, and the last one has 256.
TRACK_OBJECT:       equ $3F80
TRACK_LOOK:         equ $4000
ART_TABLE:          equ $4100       ; Address, width and height of all pictures
SHADOW:             equ $4000       ; Only used from $4C00 on.
SHIFTS:             equ $6000       ; Bytes that are rotated by 1, 3, 5 and 7 bits to the left
SKYLINE:            equ $4400       ; SKY_ROWS rows of 32 bytes
LIST:               equ $6640       ; With the sprites, 1085 commands at most: 28210 cycles
LIST_END:           equ $74C0       ; JP to the list for sprites
SPRITES_END:        equ LIST_TOP - 2 - 29 * 3 * 6      ; The player's car is always there.
LIST_TOP:           equ $7FC0
RECORDS:            equ $7FD0       ; Survives a reset.
VRAM:               equ $C000

FIRST_ROW:          equ 104         ; First row in SHADOW.
SKY_ROWS:           equ 12          ; Height of the hills at the horizon
TOP_ROW:            equ 109         ; The road never goes above this row.

; Pages.  The first 109 bytes of each belong to the lines of the road, see road.asm, and the
; others to the rows of the screen, from TOP_ROW on, or to something else.
P_ROW:              equ PAGES / 256     ; Row of the line
P_DASH:             equ P_ROW           ;   Line in the middle      In the row
P_TARGET:           equ P_ROW + 1       ; The same row, or 0 if the line is hidden
P_STYLE:            equ P_ROW + 1       ;   Style                   In the row
P_LEFT:             equ P_ROW + 2       ;   Left edge
P_RIGHT:            equ P_ROW + 3       ;   Right edge
P_ZLOW:             equ P_ROW + 4       ; Distance
P_ROWLOW:           equ P_ROW + 4       ;   Address of the row in SHADOW
P_ROWHIGH:          equ P_ROW + 5
P_LOOKS:            equ P_ROW + 6       ; Styles for the four kinds of blocks
P_PARITY:           equ P_ROW + 6       ;   Table of edges for this row
P_MARKER:           equ P_ROW + 10      ; Style for markers
P_EDGES:            equ P_ROW + 11      ; Left edges in even and odd rows, right edges
P_NEW_LEFT:         equ $46             ;   What should be in the row
P_NEW_RIGHT:        equ $47
P_NEW_STYLE:        equ $48
P_NEW_DASH:         equ $49
GAPS:               equ P_NEW_LEFT * 256 + 2
P_WIDTH:            equ $4A             ;   Width of the line in the middle.  Also ground and road.
P_DASHES:           equ $4B             ; Words for the line in the middle

VARS:               equ (P_LOOKS + 1) * 256 + 109
VARS_LIMIT:         equ (P_LOOKS + 2) * 256
VARS2:              equ (P_LOOKS + 2) * 256 + 109
VARS2_LIMIT:        equ (P_LOOKS + 3) * 256
STACK_TOP:          equ (P_LOOKS + 4) * 256

; The road, see road.asm.
LINES:              equ 108
HORIZON:            equ 111

FAR_LINE:           equ 92          ; The lines from here on are always dark.
NEAR_ROW:           equ 256 - 72    ; The rows from here on are drawn in pairs.

; Styles of a row.  The number is in bits 1 to 4.  Bit 0 is only set in P_NEW_STYLE, if it has a
; part of the line in the middle.
STYLE_FAR:          equ 3 * 2
STYLE_MARKER:       equ 11 * 2
STYLE_NONE:         equ $FF

; Sprites, see sprites.asm.
OBJECTS:            equ 12          ; Most that can be seen at the same time
OBJECT_SIZE:        equ 6           ; Size of the road there, kind, middle (word), row, number
IDS:                equ 20          ; Numbers of the cars, and of 8 objects next to the road

; The cars, see game.asm.
CARS:               equ 12          ; The first ones are the rivals, then trucks.
C_SIZE:             equ 8
QUEUE_SIZE:         equ 12          ; Number of texts that can wait
V_SIZE2:            equ 4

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

seconds:            ds 1            ; The first bytes of a stage are copied here.
scenery:            ds 1
trucks:             ds 1
rival_speed:        ds 1
finish:             ds 2            ; Blocks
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

org $3A80
group_table:        ds LINES / 4 * 2

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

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

; Wait until the last list is done, and start a new one.
begin_list:
    ld a, (frame_ready)
    or a
    jr nz, begin_list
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
_wait:
    ld a, (frame_ready)
    or a
    jr nz, _wait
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
include "data.asm"

PLAYER_PICTURES:    equ PAGES - 3 * 29 * 6          ; The last ones: straight, to the left, to the right
resident_end:

if $ > PAGES - ART_SIZE
    .error "Too much code"
endif

include "setup.asm"
include "pictures.asm"

code_end:

if $ > P_LOOKS * 256 + 256
    .error "Too much code"
endif

end
