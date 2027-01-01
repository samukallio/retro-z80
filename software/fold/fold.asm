; ============================================================================
;   FOLD - a puzzle platformer on a sheet of paper, for the Retro-Z80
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
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; The page always stays in the VRAM as it is, also when it is folded.  Folding only
; changes which rows of the VRAM the lines of the screen show: every access to the VRAM
; loads the address counter of the video circuit, so reading one byte between two lines
; selects what the next line shows.  See "The kernel" below.
;
; Rows of the VRAM, and of SHADOW, its copy in the RAM:
;
;   0-3       empty
;   4-227     the page: 14 rows of 15 cells with 16 x 16 pixels
;   228-231   empty
;   232-255   three lines of text

CELLS:              equ $3000       ; The page, 16 bytes for every row.
VMAP:               equ $3100       ; Page aligned.  See below.
VARS:               equ $3110
STACK_TOP:          equ $3F00
SHADOW:             equ $4000       ; 8K
LIST:               equ $6000
LIST_BLOCKS:        equ 80          ; Blocks of 4 groups with 6 bytes.
SPRITES:            equ $6800       ; 2 directions, 4 pictures, 4 shifted versions, 96 bytes.
RECORDS:            equ $7F00       ; Survives a reset.
VRAM:               equ $C000

ROWS:               equ 14
COLUMNS:            equ 15
PAGE_TOP:           equ 4           ; Row of the page in the VRAM.
HUD_ROW:            equ 232
TEXT1:              equ SHADOW + HUD_ROW * 32
TEXT2:              equ TEXT1 + 256
TEXT3:              equ TEXT2 + 256

; Contents of a cell, and numbers of the pictures.
CELL_EMPTY:         equ 0
CELL_SOLID:         equ 1
CELL_SPIKE:         equ 2
CELL_KEY:           equ 3
CELL_DOOR:          equ 4
CELL_PIN:           equ 5
TILE_OPEN:          equ 6           ; The door when it is open.

; VMAP says which row of the page is where when some of them are folded away.  Its entries
; are the low byte of the address in CELLS.  The first is above the page, and solid.  Then
; follow the visible rows, and after them empty ones.  Positions of the player are
; relative to the start of VMAP, so the topmost visible row has the coordinates 16-31.
MAP_CEILING:        equ $E0
MAP_BELOW:          equ $F0

RUN_SIZE:           equ 6
RUN_MAX:            equ 30

; --- Variables ---------------------------------------------------------------

org VARS

frame_ready:        ds 1            ; Set when LIST and next_runs can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_blocks:        ds 1
list_groups:        ds 2
list_pos:           ds 2
next_runs:          ds 2            ; 0 = the picture is just the VRAM.
shown_runs:         ds 2
sp_save:            ds 2

run_buffer:         ds 1            ; Which of the two is used next.
run_total:          ds 1            ; Lines so far.
visible:            ds 1            ; Number of rows of the page that are visible.
band_from:          ds 1            ; Part of them that is drawn with another height:
band_size:          ds 1            ; 0 = none
band_scale:         ds 1            ; Lines for every row, 0-16.
band_gap:           ds 1            ; Empty lines above and below it.

input_state:        ds 1
input_pressed:      ds 1
text_xor:           ds 1
ticks:              ds 1            ; Counts steps of the game.

level:              ds 1
folds_free:         ds 1            ; How many more can be made at the same time.
fold_most:          ds 1            ; Largest number of rows.
par:                ds 1
folds_made:         ds 1            ; BCD.
folds_count:        ds 1            ; The same as a normal number.
keys_left:          ds 1
fold_depth:         ds 1            ; Number of entries in fold_stack.
fold_stack:         ds 3 * 8        ; First row, number of rows, and up to 6 entries of VMAP.
cursor_from:        ds 1
cursor_size:        ds 1
message:            ds 1            ; Which one is on the screen.
hint:               ds 2            ; Text of the level, message 0.
repeat_time:        ds 1

player_x:           ds 1            ; Always even.
player_y:           ds 1
player_phase:       ds 1            ; Position in jump_table, or GROUND.
player_left:        ds 1            ; Looks to the left.
player_walk:        ds 1
player_pose:        ds 1
old_x:              ds 1            ; As it is on the screen.
old_y:              ds 1
old_pose:           ds 1
jump_wait:          ds 1            ; A button that was pressed a little too early
fold_wait:          ds 1            ; still counts for some frames.
draw_column:        ds 1
draw_row:           ds 1
start_x:            ds 1
start_row:          ds 1
result:             ds 1            ; See RESULT_*.
title_level:        ds 1
title_time:         ds 1

; Sound.
sfx_time:           ds 1
sfx_noise:          ds 1
sfx_priority:       ds 1
music_on:           ds 1
music_wait:         ds 1
music_step:         ds 1
music_bar:          ds 1
control:            ds 1
sfx_period:         ds 2
sfx_delta:          ds 2
music_song:         ds 2
music_gate:         ds 2

runs_a:             ds RUN_MAX * RUN_SIZE
runs_b:             ds RUN_MAX * RUN_SIZE

if $ > $3E00
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

include "../library/count_down.asm"
include "../library/reverse_bits.asm"

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and runs the sound.
; Nothing else touches the VRAM.  If the page is folded, it also shows the picture, and only
; returns when the last three lines of text are reached.  All of the game has to run in the
; time after that.  Before the kernel, everything takes the same time in every frame,
; because there is no way to find out where the beam is.
nmi:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
    ld (sp_save), sp
    ld c, 0
    ld a, (frame_ready)
    or a
    jr z, _nothing
    ld hl, (next_runs)
    ld (shown_runs), hl
    ld a, (list_blocks)
    ld c, a
    or a
    jr z, _old
    ; Groups of an address and 4 bytes.
    ld sp, LIST
    ld b, a
_block:
    rept 4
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
    jp nz, _block                   ; 294 cycles
    jp _old
_nothing:
    ld b, 5                         ; Takes as long as the other way.
_same_time:
    djnz _same_time
_old:
    ld hl, (shown_runs)
    ld a, h
    or l
    jr nz, kernel
    ; The picture starts from the last address that was accessed.
    ld a, (VRAM)
nmi_end:
    ld sp, (sp_save)
    xor a
    ld (frame_ready), a
    ld hl, frame_count
    inc (hl)
    call sound_tick
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    retn

; --- The kernel --------------------------------------------------------------
;
; Shows the 232 lines above the text according to a list of runs, which contain:
;
;   number of lines, unused, first row of the VRAM, rows per line      (both 8.8 fixed point)
;
; The unused byte of the first run says how many times the VRAM is read: once for every line,
; and once more for the rest of the picture.
; A scanline takes 512 cycles, and so does the loop, on every path through it.  The VRAM is
; read about in the middle of the 256 cycles between the visible parts of two lines.
; HL = first run, C = number of blocks that were written.
kernel:
    ld sp, hl
    ; Take as much time as if all of the blocks had been used.
    ld a, LIST_BLOCKS
    sub c
    jr z, _full
    ld c, a
_unused:
    ld b, 20
_spend:
    djnz _spend
    ld a, 0
    ld a, 0
    nop
    dec c
    jp nz, _unused                  ; 294 cycles
_full:
kernel_delay: equ $ + 1             ; For the tests.
    ld bc, 200                      ; 24 cycles each, see tools/test.py.
_wait:
    dec bc
    ld a, b
    or c
    jp nz, _wait
    pop bc
    pop hl
    pop de
    ld iyl, b
    ld ixl, c
_line:
    ; Address of row H.
    ld a, h
    rrca
    rrca
    rrca
    ld b, a
    and $E0
    ld c, a
    ld a, b
    and $1F
    or VRAM / 256
    ld b, a
    ld a, (bc)                      ; The next line starts here.
    dec iyl
    jr z, _done
    dec ixl
    jr z, _next
    add hl, de
    ld b, 29
_delay1:
    djnz _delay1
    ld a, 0
    ld a, 0
    nop
    nop
    jp _line                        ; 512 cycles
_next:
    pop bc
    pop hl
    pop de
    ld ixl, c
    ld b, 27
_delay2:
    djnz _delay2
    nop
    nop
    nop
    nop
    jp _line                        ; 512 cycles
_done:
    ; The rows of the text follow each other, so the rest needs no help.
    jp nmi_end

; --- Runs --------------------------------------------------------------------

; Prepare the list for the kernel from VMAP and the band_ variables.  The page is centred.
; The kernel is only needed if this is different from the contents of the VRAM.
build_runs:
    ld a, (band_size)
    ld hl, visible
    or a
    jr nz, _needed
    ld a, (hl)
    cp ROWS
    jr nz, _needed
    ld hl, 0
    ld (next_runs), hl
    ret
_needed:
    ld hl, run_buffer
    ld a, (hl)
    xor 1
    ld (hl), a
    ld de, runs_a
    jr z, _first
    ld de, runs_b
_first:
    ld (next_runs), de
    xor a
    ld (run_total), a
    ld b, 1                         ; The real number is filled in at the end.
    call emit_empty
    xor a
    ld (run_total), a
    ld a, (band_size)
    or a
    jr nz, _band
    ld a, (visible)
    ld b, a
    ld c, 1
    call emit_rows
    jr _finish
_band:
    ld a, (band_from)
    ld b, a
    ld c, 1
    call emit_rows
    ld a, (band_gap)
    ld b, a
    call emit_empty
    ; Every row of the band on its own.
    ld a, (band_from)
    inc a
    ld l, a
    ld h, VMAP / 256
    ld a, (band_size)
    ld b, a
    ld a, (band_scale)
    or a
    jr z, _hidden
_squeeze:
    push bc
    push hl
    ld c, (hl)
    ; 16 / scale rows per line.
    ld a, (band_scale)
    ld b, a
    add a, a
    ld hl, scale_table - 2
    add a, l
    ld l, a
    jr nc, _step
    inc h
_step:
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call emit_run
    pop hl
    pop bc
    inc l
    djnz _squeeze
_hidden:
    ld a, (band_gap)
    ld b, a
    call emit_empty
    ld hl, band_from
    ld a, (hl)
    inc hl
    add a, (hl)
    ld c, a
    ld a, (visible)
    sub c
    ld b, a
    inc c
    call emit_rows
_finish:
    ; Half of the remaining lines go above the page.
    ld a, (run_total)
    ld c, a
    ld a, HUD_ROW
    sub c
    ld b, a
    srl a
    ld hl, (next_runs)
    ld (hl), a
    ld c, a
    ld a, b
    sub c
    ; The VRAM has 4 empty rows above the text.  If they can be used as they are, the kernel
    ; ends earlier, and the game has more time.
    ld c, 0
    cp 4
    jr c, _all
    sub 4
    ld c, 4
_all:
    ld b, a
    ld a, HUD_ROW + 1
    sub c
    inc hl
    ld (hl), a
    dec a
    push af
    call emit_empty
    ld a, 1
    ld (de), a
    inc de
    inc de
    inc de
    pop af
    ld (de), a
    ret

scale_table:
    dw 4096, 2048, 1365, 1024, 819, 682, 585, 512, 455, 409, 372, 341, 315, 292, 273, 256

; B empty lines.  DE = next run.
emit_empty:
    ld c, -PAGE_TOP & 255
    ld hl, 0

; B lines that start with row C of the page, HL = rows per line.
emit_run:
    ld a, b
    or a
    ret z
    ld (de), a
    inc de
    inc de
    ld a, (run_total)
    add a, b
    ld (run_total), a
    xor a
    ld (de), a
    inc de
    ld a, c
    add a, PAGE_TOP
    ld (de), a
    inc de
    ld a, l
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ret

; B visible rows at their normal height, from entry C of VMAP on.  An empty line marks every
; crease.
emit_rows:
    ld a, b
    or a
    ret z
    ld h, VMAP / 256
    ld l, c
    ; Is something missing above?
    ld a, l
    dec a
    jr z, _start
    ld a, (hl)
    dec l
    sub (hl)
    inc l
    cp 16
    jr z, _start
    push hl
    push bc
    ld b, 1
    call emit_empty
    pop bc
    pop hl
_start:
    ld c, (hl)                      ; First row of this part.
    push bc
    ld a, 0
_more:
    add a, 16                       ; Lines
    dec b
    jr z, _last
    push af
    ld a, (hl)
    add a, 16
    inc l
    cp (hl)
    jr nz, _crease
    pop af
    jr _more
_last:
    pop bc
    ld b, a
    ld hl, 256
    jr emit_run
_crease:
    pop af
    ld h, b                         ; Rows left.
    pop bc
    push hl
    ld b, a
    ld hl, 256
    call emit_run
    pop hl
    ld b, h
    ld c, l
    jr emit_rows

; --- Frames ------------------------------------------------------------------

; Show everything that was put into LIST, and the current runs, at the start of the next
; vertical blank.
present:
    ; The interrupt writes 4 groups at a time.
_pad:
    ld a, (list_groups)
    and 3
    jr z, _even
    ld hl, SHADOW                   ; Empty
    call list_group
    jr _pad
_even:
    ld hl, (list_groups)
    srl h
    rr l
    srl h
    rr l
    ld a, l
    ld (list_blocks), a
    ; The next interrupt shows the frame.  If it comes just before the HALT, this takes one more
    ; frame, so nothing may be between the two.
    ld a, 1
    ld (frame_ready), a
    halt
clear_list:
    ld hl, LIST
    ld (list_pos), hl
    ld hl, 0
    ld (list_groups), hl
    ret

; Present B frames.
present_many:
    push bc
    call present
    pop bc
    djnz present_many
    ret

; Copy 4 bytes from HL in SHADOW to the same place in the VRAM.
list_group:
    ld de, (list_pos)
    call copy_group
    ld (list_pos), de
    ld hl, (list_groups)
    inc hl
    ld (list_groups), hl
    ret

copy_group:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    or VRAM / 256
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    ret

; Copy B whole rows from row A on, in as many frames as needed.
list_rows:
    ld l, 0
    srl a
    rr l
    srl a
    rr l
    srl a
    rr l
    or SHADOW / 256
    ld h, a
_row:
    push bc
    push hl
    ld hl, (list_groups)
    ld de, 8
    add hl, de
    ld de, LIST_BLOCKS * 4 + 1
    or a
    sbc hl, de
    call nc, present
    pop hl
    ld de, (list_pos)
    ld b, 8
_group:
    push bc
    call copy_group
    pop bc
    djnz _group
    ld (list_pos), de
    push hl
    ld hl, (list_groups)
    ld de, 8
    add hl, de
    ld (list_groups), hl
    pop hl
    pop bc
    djnz _row
    ret

; --- Text --------------------------------------------------------------------

; Text at HL to DE in SHADOW.  Returns HL after the 0 at its end.
draw_text:
    ld a, (hl)
    inc hl
    or a
    ret z
    call draw_char
    jr draw_text

; BCD number.
draw_number:
    push af
    rrca
    rrca
    rrca
    rrca
    call draw_digit
    pop af
draw_digit:
    and 15
    add a, "0"
draw_char:
    push hl
    push bc
    push de
    sub " "
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, font_data
    add hl, bc
    ld a, (text_xor)
    ld c, a
    ld b, 8
_row:
    ld a, (hl)
    xor c
    ld (de), a
    inc hl
    ld a, e
    add a, 32
    ld e, a
    jr nc, _same
    inc d
_same:
    djnz _row
    pop de
    inc de
    pop bc
    pop hl
    ret

; Clear the line of text at HL.
clear_text:
    ld d, h
    ld e, l
    inc de
    ld (hl), 0
    ld bc, 255
    ldir
    ret

; Show the last line of text again.
show_text3:
    ld a, HUD_ROW + 16
    ld b, 8
    jp list_rows

show_text:
    ld a, HUD_ROW
    ld b, 24
    jp list_rows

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
    call clear_list
    call check_records
    call prepare_sprites
    ; Everything is empty at first.
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $1FFF
    ld (hl), l
    ldir
    xor a
    ld b, a
    call list_rows
    call present
    jp title

include "../library/read_input.asm"
include "game.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CELLS
    .error "Too much code"
endif

end
