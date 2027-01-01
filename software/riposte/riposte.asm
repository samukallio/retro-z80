; ============================================================================
;   RIPOSTE for the Retro-Z80: a fencing duel
;
;   Assemble:  python tools/build.py
; ============================================================================

include "build/upper.sym"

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
BUTTONS_GO:         equ $50         ; A and Start

; --- Memory map --------------------------------------------------------------
;
; The program runs from RAM at $0000, where loader.asm unpacks it from the lower half of the ROM.
; The fencers, songs, pictures, texts and menus are in the upper half, which can always be read
; at $8000: see upper.asm and data.asm.
;
; SHADOW is a copy of the VRAM.  Everything is drawn there, and the changes are collected in a
; list, which the interrupt handler writes to the VRAM.

CODE_LIMIT:         equ $3000
BLADE_BUFFERS:      equ $3000       ; See BL_*.
VARS:               equ $3C00
VARS_LIMIT:         equ $3F80       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
VRAM:               equ $C000

; Tables with a page for each.  The index is a column of pixels, except for the DELTA pages.
COLUMN:             equ $6000       ; The byte where it is.
MASKS1:             equ $6100       ; Ends of the lines of fencer 1: left and right in even rows, then
MASKS2:             equ $6500       ; in odd rows.  The same for fencer 2.
SOLID_LEFT:         equ $6900       ; This pixel, and all to the right.
SOLID_RIGHT:        equ $6A00       ; ... and all to the left.
DELTA:              equ $6B00       ; Changes from strip data: of the left and the right end, then both of
                                    ; them for mirrored pictures.
; The bytes that a fencer covers in every group of 4 rows: the first one, and in the next page the last
; one.  Both pages have two halves, for the current picture and the one before.
EXTENT1:            equ $6F00
EXTENT2:            equ $7100
HISTORY:            equ $7300       ; The last 64 steps of the duel, see H_*.
BODY_LIST:          equ $7600       ; List of a body, from its end down.
BODY_LIST_END:      equ BODY_LIST + 16 + FIGURE_ROWS * 4
LIST:               equ BODY_LIST_END + 4
LIST_LIMIT:         equ $7C00

; --- Picture -----------------------------------------------------------------

FIGURE_TOP:         equ 68          ; Rows that belong to the fencers
FLOOR:              equ 208
FIGURE_ROWS:        equ FLOOR - FIGURE_TOP

; The list is a sequence of groups of two words, which the stack pointer reads: the address in
; SHADOW, and the routine that copies the bytes to the VRAM, one of the entries of copy_bytes.  It
; ends with list_end, and list_link goes on with another list.
;
; It may take BUDGET units of 16 cycles: one for every byte, and two and a bit for every group.
BUDGET:             equ 1500
BODY_COST:          equ 1100        ; A body, nearly at most

; Buffers for the blades.  Their lists are filled from the end, and need 16 bytes below them for an
; interrupt, like that of the body.  The list of the last picture is needed again to remove the blade.
BLADE_ROWS:         equ 54
BEND_ROWS:          equ 20
BLADE_LIST:         equ BLADE_ROWS * 4 + 20
BLADE_SAVE:         equ BLADE_ROWS * 5 + 1
BEND_LIST:          equ BEND_ROWS * 4 + 20
BEND_SAVE:          equ BEND_ROWS * 8 + 1

; What a fencer looks like.
K_LEGS:             equ 0           ; Number of the picture of the legs,
K_BODY:             equ 1           ; and of the body.
K_X:                equ 2           ; Column of the hip.
K_SIZE:             equ 3

; Fencers as they are drawn.
D_WANTED:           equ 0           ; K_*: what he should look like,
D_SHOWN:            equ 3           ; and what has been drawn.  K_LEGS = NONE: nothing.
D_HEAD:             equ 6           ; Address of the picture of the head.
D_MASKS:            equ 8           ; Page of his MASKS,
D_EXTENT:           equ 9           ; and of his EXTENT.
D_PATTERN:          equ 10          ; In even rows, and in odd rows.
D_MIRROR:           equ 12          ; 0 or 1
D_BEND:             equ 13          ; 1 = the blade is bent, and ends at D_TIP.
D_TIP:              equ 14
D_BLADE:            equ 15          ; The blade: column and row of the guard, and the way to the tip,
                                    ; to the right and down.
D_TOP:              equ 19          ; First row of the body.
D_HALF:             equ 20          ; Half of the pages of D_EXTENT: 0 or 128.
D_SIZE:             equ 21

NONE:               equ $FF

; --- Variables ---------------------------------------------------------------

org VARS

look1:              ds D_SIZE
look2:              ds D_SIZE
hip_row:            ds 1
blade_side:         ds 2            ; Which of the lists belongs to this picture, for both fencers.
redraw_other:       ds 1            ; 0 = the blade of the other fencer stays as it is.
blade_starts:       ds 4 * 4        ; Starts of both lists of every blade.
blade_saves:        ds 4 * 2        ; Ends of their saved bytes.
blade_number:       ds 1
blade_count:        ds 1            ; 2, or 4 while blades can be bent.
blade_flat:         ds 1
had_border:         ds 2            ; The same for the blades of both fencers in the picture.
drawn_side:         ds 1            ; 1 = the second fencer has changed.
blade_border:       ds 1            ; 1 = in front of the other fencer.
blade_rows:         ds 1
blade_x:            ds 2
blade_step:         ds 2
blade_edges:        ds 40           ; Where the rows of a flat blade begin and end.
list_start:         ds 2
list_next:          ds 2            ; End of LIST.
cost:               ds 2
stack_save:         ds 2
old_top:            ds 1
marks_off:          ds 1            ; 1 = mark_area does nothing, because all of it is marked later.
areas_next:         ds 1            ; Number of areas that wait.
areas:              ds 4 * 20       ; Row, byte column, rows, columns.

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
sp_save:            ds 2
                    ds 40
nmi_stack:                          ; Of the interrupt handler.
view:               ds 1            ; First row of the picture, for shaking it.

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
blink:              ds 1            ; Counts frames.

include "vars.asm"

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

VARS_END:

if $ > VARS_LIMIT
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; A = -A if D_MIRROR is set.
mirror_a:
    bit 0, (ix + D_MIRROR)
    ret z
    neg
    ret

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and then runs the sound.
; Nothing else touches the VRAM.
nmi:
    push af
    push bc
    push de
    push hl
    ld (sp_save), sp                ; It may point into a picture or a list, so nothing more on this stack.
    ld a, (frame_ready)
    or a
    jr z, nmi_sound
    ld hl, (list_start)
list_link:
    ld sp, hl
    jr copy_done                    ; The first group of the list.
list_end:
    ; The picture starts from the last address that was accessed.
    ld a, (view)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    set 7, h
    set 6, h
    ld a, (hl)
    xor a
    ld (frame_ready), a
nmi_sound:
    ld sp, nmi_stack
    ld hl, frame_count
    inc (hl)
    push ix
    call sound_tick
    pop ix
    ld sp, (sp_save)
    pop hl
    pop de
    pop bc
    pop af
    retn

; This has to be in one page.
copy_bytes:
    rept 30
    ldi
    endm
copy_two:
    ldi
copy_one:
    ldi
copy_done:
    pop hl
    ld d, h
    ld e, l
    set 7, d                        ; VRAM
    ret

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
    ld hl, $5A17
    ld (seed), hl
    call init_picture
    jp main

include "duel.asm"
include "ai.asm"
include "match.asm"
include "menus.asm"
include "text.asm"
include "../library/random.asm"
include "sound.asm"

; The code from here on changes itself.
fixed_end:

include "draw.asm"
include "blade.asm"

code_end:
if $ > CODE_LIMIT
    .error "The program is too large"
endif
