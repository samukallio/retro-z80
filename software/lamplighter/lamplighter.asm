; ============================================================================
;   LAMPLIGHTER for the Retro-Z80: a thief in the dark, and guards whose lanterns throw real shadows
;
;   Assemble:  python tools/build.py
; ============================================================================

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F
ROM_PORT:           equ $1C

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
; The ROM has 32K.  After a reset, boot copies the program in its lower half to the RAM at the same
; addresses, and then replaces it with the RAM.  The upper half is always at UPPER_ROM: all data, and
; the code that does not have to be fast, see upper.asm.
;
; A level has 32 x 26 cells of 8 x 8 pixels.  There are three pictures of it, each with the layout of the
; first 208 rows of the VRAM, so one row of cells is one page:
;
;   STATIC      what it looks like with the lamps, but without lanterns
;   SHADOW      what is on the screen: STATIC, the lanterns, and the sprites
;   LIT         what it would look like with light everywhere
;
; In the dark, the floor is LIT inverted.  Walls look the same in all pictures.

CODE_LIMIT:         equ $2000
STATIC:             equ $2000
MAP:                equ $3A00       ; 32 bytes per row, see CELL_*.
LEVEL:              equ $3D40       ; Lamps and things, see LAMPS and THINGS.
EXTENTS:            equ $3E00       ; 2 pages, see screen.asm.
SHADOW:             equ $4000
LIST:               equ $5A00       ; 2 pages, see begin_list.
SAVED:              equ $5C00       ; 2 pages: what is behind the sprites.
GLYPHS:             equ $5E00       ; 1 page: characters for the interrupt handler, see put_glyph.
SPANS:              equ $5F00       ; Half a page, see light.asm.
LIT:                equ $6000
VARS:               equ $7A00
QUEUE:              equ $7E00       ; 1 page, see path_work.
STACK_TOP:          equ $7FD0
RECORDS:            equ $7FD0       ; This part survives a reset, see boot.
RECORDS_SIZE:       equ 16
reached:            equ RECORDS     ; The last level that can be chosen, from 0 on.
level_marks:        equ RECORDS + 1 ; See MARK_*.
UPPER_ROM:          equ $8000
PANEL_ITEMS:        equ 6
LEVELS_MAX:         equ 14          ; There is one byte for each in RECORDS.
VRAM:               equ $C000

CELL_COLUMNS:       equ 32
CELL_ROWS:          equ 26

; The bits of a cell in MAP.
CELL_OPAQUE:        equ 0           ; Light stops here.
CELL_SOLID:         equ 1           ; Nobody walks here.
CELL_NARROW:        equ 2           ; A guard does not fit where the upper left corner of this cell is its centre.
CELL_GRAVEL:        equ 3           ; Steps make noise.
CELL_VISITED:       equ 4           ; For find_path.  Bits 5 and 6 are the direction to the goal.
CELL_WATER:         equ 7

; --- Lights ------------------------------------------------------------------

LIGHTS:             equ 4           ; Moving ones: one for every guard.  The thief has the last one.
LIGHT_EXTENT:       equ 64          ; Bytes in EXTENTS for each of them.

L_SHAPE:            equ 0           ; Address of the shape (word), 0 = off.
L_X:                equ 2
L_Y:                equ 3
L_PAGE:             equ 4           ; High byte of its extent.
L_CHANGED:          equ 5           ; 1 = draw it again.
L_SIZE:             equ 6

; What the interrupt handler can send in one vertical blank, in units of 128 cycles, see list_run.
SEND_COST:          equ 205
SEND_GLYPHS:        equ 48          ; Characters, in a vertical blank without picture.

; --- Sprites -----------------------------------------------------------------

SPRITES:            equ 8
SPRITE_THIEF:       equ 0
SPRITE_GUARDS:      equ 1           ; 4 of them
SPRITE_SIGNS:       equ 5           ; 2
SPRITE_EFFECT:      equ 7           ; Vial, noise, smoke

P_IMAGE:            equ 0           ; Address of the picture (word), 0 = none.
P_X:                equ 2           ; Centre
P_Y:                equ 3
P_OLD:              equ 4           ; The same for what is on the screen.
P_SIZE:             equ 8

; --- Variables ---------------------------------------------------------------

org VARS

; For the interrupt handler.
list_ready:         ds 1            ; Parts of LIST that are not on the screen yet.
list_next:          ds 2
sp_save:            ds 2
frame_count:        ds 1
glyphs_in:          ds 1            ; Low bytes of addresses in GLYPHS.
glyphs_out:         ds 1
shown:              ds 1            ; frame_count when the last picture was complete.
frames_late:        ds 1            ; Steps that took more than 2 frames.  Only for the tests.
ready:              ds 1            ; Counts the finished steps.  Only for the tests.

input_state:        ds 1
input_pressed:      ds 1
presses:            ds 1            ; All that were pressed since the last step.
seed:               ds 2

; The light that is being drawn, see light.asm.
light_x:            ds 1
light_y:            ds 1
light_target:       ds 1
light_radius:       ds 1
light_widths:       ds 2
light_offset:       ds 1
light_rows:         ds 1
light_map_step:     ds 2
light_up:           ds 1
light_extents:      ds 2
light_extent:       ds 2
light_row:          ds 2
light_row_next:     ds 2
light_map:          ds 2
light_near:         ds 1
light_far:          ds 1
recip_near:         ds 2
recip_far:          ds 2
first_slopes:       ds 4
spans_in:           ds 1
spans_read:         ds 1
spans_end:          ds 2
spans_stop:         ds 1
span_in:            ds 8
span_left:          ds 2
slope_left:         ds 2
span_right:         ds 2
slope_right:        ds 2
near_left:          ds 1
near_right:         ds 1

; The list for the interrupt handler.
list_end:           ds 2
list_left:          ds 1
list_parts:         ds 1

lights:             ds LIGHTS * L_SIZE
sprites:            ds SPRITES * P_SIZE
box:                ds 4            ; Cells that relight works on: first column, first row, columns, rows.

; The level.
level:              ds 1            ; From 0 on.
level_data:         ds 2            ; See level.asm.
level_name:         ds 2
level_hint:         ds 2
level_story:        ds 2
LEVEL_VARS:                         ; Cleared at its start.
thief_x:            ds 1            ; Centre, in pixels.
thief_y:            ds 1
thief_dir:          ds 1            ; 0 = left, 1 = right, 2 = up, 3 = down.
thief_walk:         ds 1            ; Counts steps while it walks.
thief_busy:         ds 1            ; Steps until it can move again.
thief_lit:          ds 1            ; 1 = there is light on the thief.
thief_star:         ds 1            ; 1 = it carries the star, which shines.
watched:            ds 1            ; Most alarm of any guard, see G_ALARM.
step_count:         ds 1
vials:              ds 1
coins:              ds 1
coins_all:          ds 1
has_key:            ds 1
has_treasure:       ds 1
exit_x:             ds 1
exit_y:             ds 1
times_seen:         ds 1
seconds:            ds 2            ; BCD: seconds, minutes.
second_steps:       ds 1
outcome:            ds 1            ; See OUTCOME_*.
vial_time:          ds 1            ; Steps until it falls down, 0 = there is none.
vial_x:             ds 1
vial_y:             ds 1
vial_dir:           ds 1
effect_time:        ds 1            ; A picture that disappears: steps left,
effect_x:           ds 1
effect_y:           ds 1
effect_kind:        ds 1            ; 0 = noise, 1 = smoke.
step_noise:         ds 1            ; Steps until the next loud footstep.
lamp_next:          ds 1            ; The one that the guards look for.
path_guard:         ds 2            ; The guard that find_path works for, 0 = none.
path_goal:          ds 2            ; Address in MAP.
path_from:          ds 2
path_in:            ds 1            ; Low bytes of addresses in QUEUE.
path_out:           ds 1
panel_shown:        ds PANEL_ITEMS  ; What is in the panel, see panel_work.
signs:              ds 1            ; Number of signs in this step.
LEVEL_VARS_END:

; The guards, see guards.asm.
GUARDS:             equ 4
G_SIZE:             equ 40
guards:             ds GUARDS * G_SIZE

GUARDS_END:

move_y:             ds 1            ; For move_thief.
move_x:             ds 1

; The game.
lives:              ds 1
no_thief:           ds 1            ; 1 = the title, where there is only a lantern.
marks:              ds 1            ; What the last level has earned, see MARK_*.
chosen:             ds 1            ; Level, in the title.
tile:               ds 8            ; For draw_wall.
calm_time:          ds 1            ; Steps until the music is quiet again.

; Sound, see ../library/sound3.asm.
voices:             ds 3 * 10
demo:               ds 1
music_on:           ds 1
music_speed:        ds 1
music_fast:         ds 1
music_frame:        ds 1
music_layers:       ds 1
control:            ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1

VARS_END:

if $ > QUEUE
    .error "Too many variables"
endif

; In LEVEL:
LAMPS:              equ LEVEL
LAMPS_MAX:          equ 12
LAMP_STATE:         equ 0           ; 0 = none, or LAMP_*.
LAMP_COLUMN:        equ 1
LAMP_ROW:           equ 2
LAMP_NODE_X:        equ 3           ; Where a guard stands to light it.
LAMP_NODE_Y:        equ 4
LAMP_GUARD:         equ 5           ; 1 = a guard is on the way.
LAMP_SIZE:          equ 6
LAMP_LIT:           equ 1
LAMP_OUT:           equ 2
LAMP_WET:           equ 3           ; It cannot be lit again.
LAMP_STAR:          equ 4           ; The star, which nobody can put out.

THINGS:             equ LAMPS + LAMPS_MAX * LAMP_SIZE
THINGS_MAX:         equ 16
THING_KIND:         equ 0           ; 0 = none, or THING_*.
THING_COLUMN:       equ 1
THING_ROW:          equ 2
THING_SIZE:         equ 3
THING_COIN:         equ 1
THING_KEY:          equ 2
THING_TREASURE:     equ 3           ; 2 x 2 cells
THING_STAR:         equ 4           ; 2 x 2 cells
THING_DOOR:         equ 5           ; The first cell of a door,
THING_DOOR_REST:    equ 6           ; and the others.
THING_SHIP:         equ 7           ; 2 x 2 cells, only at the end of the story.

if THINGS + THINGS_MAX * THING_SIZE > EXTENTS
    .error "Too many things"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    di
    ld sp, STACK_TOP
    jp boot

; Calls to these addresses only take one byte: rst.
    ds $08 - $
; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

    ds $10 - $
; Play the sound effect in the byte that follows the call.  Changes A.
sound:
    ex (sp), hl
    ld a, (hl)
    inc hl
    ex (sp), hl
    jp play_sfx

    ds $0066 - $

; The vertical blank interrupt puts a part of a finished picture on the screen, or characters if there
; is none, and then runs the sound.  Nothing else touches the VRAM during a level.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (list_ready)
    or a
    jp z, send_glyphs
    dec a
    ld (list_ready), a
    ld (sp_save), sp
    ld sp, (list_next)
send_run:
    pop hl
    ld a, h
    or a
    jr z, send_done
    or VRAM / 256
    ld d, a
    ld e, l
    pop bc
    ld a, c
    ld (send_end - 1), a
    ld a, b
    ld (send_step + 1), a
    or a
    jr send_start
send_chain:
    rept 30
    ldi
    endm
    ld a, l
send_step:
    add a, 0
    ld l, a
    ld e, a
send_start:
    jr nc, send_chain
send_end:
    jr send_run
send_done:
    ld (list_next), sp
    ld sp, (sp_save)
nmi_view:
    ; The picture starts from the last address that was accessed.
    ld a, (VRAM)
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

send_glyphs:
    ld hl, (glyphs_in)              ; H = glyphs_out
    ld a, l
    cp h
    jr z, nmi_view
    ld l, h
    ld h, GLYPHS / 256
    ld b, SEND_GLYPHS
_glyph:
    push bc
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    ld c, (hl)
    inc l
    ld b, (hl)
    inc l
    push hl
    ld hl, 32
    ex de, hl
    rept 7
    ld a, (bc)
    ld (hl), a
    inc bc
    add hl, de
    endm
    ld a, (bc)
    ld (hl), a
    pop hl
    pop bc
    ld a, (glyphs_in)
    cp l
    jr z, _done
    djnz _glyph
_done:
    ld a, l
    ld (glyphs_out), a
    jr nmi_view

include "game.asm"
include "guards.asm"
include "light.asm"
include "sound.asm"
include "../library/random.asm"
include "../library/read_input.asm"
include "sprites.asm"
include "screen.asm"
include "fill.asm"

code_end:

if $ > CODE_LIMIT
    .error "The program is too large"
endif

; --- Upper ROM ---------------------------------------------------------------

org UPPER_ROM

include "data.asm"                  ; The first tables have to be in pages of their own.
include "boot.asm"
include "level.asm"
include "panel.asm"
include "menus.asm"
include "texts.asm"

upper_end:

if $ > VRAM
    .error "The upper ROM is full"
endif
