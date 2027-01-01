; ============================================================================
;   DISPATCH for the Retro-Z80: set the switches, and send every train to its platform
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

BUTTONS_GO:         equ $50         ; Mask: A and Start.

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  GROUND is another copy without
; the trains and the cursors, from which they are erased.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.
;
; The railway is a grid of nodes with 9 columns and 9 lanes.  Node n = column * 16 + lane.
; Trains only go to the right, to the same lane of the next column, or to one next to it.  There
; is a page with one byte for every node for each of these:

CODE_LIMIT:         equ $2E00
EDGES:              equ $2E00       ; Tracks that start here: GO_UP, GO_STRAIGHT, GO_DOWN.
DIRS:               equ $2F00       ; The one that is set.  Two bits in EDGES make a switch.
SHOWN:              equ $3000       ; What the picture shows: DIRS + 8 * LIT
LIT:                equ $3100       ; Tracks that a train is going to use.
REACH:              equ $3200       ; Platforms that can be reached, one bit for each.
WORK:               equ $3300       ; For the generator, and for planning.
NODES:              equ $90

RECORD:             equ EDGES + $F0 ; The loader does not clear it, so it survives a reset.

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 32          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8
LIST_END:           equ $3C00
LIST:               equ LIST_END - LIST_GROUPS * 6
DIRTY:              equ $3C00
VARS:               equ $3D00
VARS_LIMIT:         equ $3F80       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
GROUND:             equ $6000       ; 8K
VRAM:               equ $C000

LATE_FRAMES:        equ 100

GO_UP:              equ 1
GO_STRAIGHT:        equ 2
GO_DOWN:            equ 4

LANES:              equ 9
STAGES:             equ 8           ; Columns of switches.  Column 8 has the platforms.
LANE_SIZE:          equ 24          ; Pixels between two lanes, and between two columns.
LANE_ROW:           equ 36          ; Pixel row of lane 0.
NODE_X:             equ 32          ; Pixel column of column 0.
PLATFORM_X:         equ 232
MESSAGE_ROW:        equ 247

; --- Trains ------------------------------------------------------------------

; Positions are those of the centre of the first car, in units of 1/128 pixel.  Times are in
; units of 1/4 frame.
T_STATE:            equ 0           ; See TRAIN_*.
T_X:                equ 1
T_SPEED:            equ 3           ; Per frame.
T_KIND:             equ 4           ; See KIND_*.
T_DEST:             equ 5           ; Platform, from 0.
T_COLUMN:           equ 6           ; The node that it will reach next.
T_CARS:             equ 7
T_ROUTE:            equ 8           ; Lane in every column, up to T_COLUMN.
T_PLAN:             equ 17          ; A safe route to the platform, see plan_train.
T_TIME:             equ 26          ; When it reaches column 0,
T_STAGE:            equ 28          ; time from one column to the next,
T_LENGTH:           equ 30          ; and until the next train can follow.
T_TIMER:            equ 32          ; Frames until it comes.
T_WRONG:            equ 33          ; Set if the switches lead to another platform.
T_IMAGE_WRONG:      equ 34          ; The same for T_IMAGE.
T_PLACES:           equ 35          ; Column and row of the centre of every car.  0 = hidden.
T_OLD:              equ 43          ; Where they are in the picture.
T_IMAGE:            equ 51          ; First car with the number: 13 rows of 2 bytes.
T_MOVED:            equ 77          ; Set if T_PLACES may be different from T_OLD.
T_SIZE:             equ 78
TRAIN_COUNT:        equ 8
MAX_CARS:           equ 4

TRAIN_FREE:         equ 0
TRAIN_WAITS:        equ 1           ; Announced.
TRAIN_RUNS:         equ 2
TRAIN_ARRIVED:      equ 3
TRAIN_CRASHED:      equ 4

KIND_LOCAL:         equ 0
KIND_FREIGHT:       equ 1
KIND_EXPRESS:       equ 2

CAR_ROWS:           equ 13
CAR_PITCH:          equ 13
CAR_UP:             equ 7           ; Rows above the centre.

; Players, or rather their cursors.
P_NODE:             equ 0
P_OLD:              equ 1           ; Where it is in the picture, $FF = nowhere.
P_REPEAT:           equ 2           ; Frames until a held direction repeats.
P_LIVES:            equ 3
P_SCORE:            equ 4           ; 3 bytes, decimal, lowest first.
P_SIZE:             equ 7

MODE_SINGLE:        equ 0
MODE_TOGETHER:      equ 1
MODE_DUEL:          equ 2

MAX_LIVES:          equ 4

; --- Variables ---------------------------------------------------------------

org VARS

; Variables of the interrupt handler.
frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
late:               ds 1            ; Frames that do not wait, see present.
list_blocks:        ds 1
list_next:          ds 1            ; Row from which build_list goes on.
sp_save:            ds 2
view:               ds 2            ; VRAM address of the start of the picture.
shake:              ds 1            ; Frames until the picture is still.

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
car_drawn:          ds 1
blink:              ds 1            ; Counts frames.
text_xor:           ds 1

; Settings of the menu.
mode:               ds 1            ; See MODE_*.
start_level:        ds 1
menu_line:          ds 1
title_timer:        ds 2

; The level.
level:              ds 1
parameters:         ds 14           ; Copied from level_table, see G_*.
lane_last:          ds 1            ; The generator uses the lanes from 0 to here.
switch_count:       ds 1
platforms:          ds LANES        ; Number of the platform in every lane, or $FF.
platform_count:     ds 1
entry_count:        ds 1
entries:            ds 4            ; Lanes.
signs:              ds 4            ; What the signs at the entries show.
redraw_next:        ds 1            ; Node where update_tracks goes on.
phase:              ds 1            ; Every other frame updates the tracks, see draw_frame.
spawn_timer:        ds 2
spawn_count:        ds 1            ; Trains that are still to come,
trains_left:        ds 1            ; and those that have not arrived yet.
spawn_side:         ds 1
clock:              ds 2            ; Stands still while the game does.
freeze:             ds 1            ; Frames until the game goes on.
mistakes:           ds 1            ; In this level.
flash_lane:         ds 1            ; Platform that blinks, or $FF.
crash_place:        ds 2            ; Row and column of a collision, 0 = none.
paused:             ds 1
; A new game starts with zeros from here ...
players:            ds 2 * P_SIZE
; For the report at the end.
count_arrived:      ds 2            ; Decimal.
count_wrong:        ds 2
count_crash:        ds 2
PLAYERS_END:                        ; ... to here.
player_count:       ds 1
auto_node:          ds 1            ; Switch that the demo is about to change, or $FF,
auto_timer:         ds 1            ; and when.
after_time:         ds 2
next_switches:      ds 3 * TRAIN_COUNT

bar_shown:          ds 32           ; Text in the status line.
bar:                ds 32           ; What it should be.
text_buffer:        ds 33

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

; The trains are between the tables and LIST.
trains:             equ $3390
if trains + TRAIN_COUNT * T_SIZE > LIST
    .error "The trains overlap with the list"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $                        ; These tables are aligned, and in the first page.
left_masks:                         ; This pixel, and all to the right.
    db $FF, $FE, $FC, $F8, $F0, $E0, $C0, $80
right_masks:                        ; ... and all to the left.
    db $01, $03, $07, $0F, $1F, $3F, $7F, $FF
lane_rows:                          ; Centre of every lane.
    db 36, 60, 84, 108, 132, 156, 180, 204, 228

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
    ld a, 1
    ld (start_level), a
    call check_record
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
    ; Shake: every other frame starts 2 rows above the picture, and in the end only 1.  These are
    ; the last rows of the VRAM, which are always black.
    ld de, VRAM
    ld hl, shake
    ld a, (hl)
    or a
    jr z, _still
    dec (hl)
    rra
    jr nc, _still
    ld de, VRAM + 255 * 32
    cp 2
    jr c, _still
    ld de, VRAM + 254 * 32
_still:
    ld (view), de
    ld a, 1
    ld (frame_ready), a
    ld hl, blink
    inc (hl)
    ld hl, late
    ld a, (hl)
    or a
    jr z, wait_shown
    dec (hl)
    ret

; Sleep until the interrupt has shown LIST.  If it came between the check and the HALT, this would
; wait for the next one, so there is nothing else between them.
wait_shown:
    ld a, (frame_ready)
    or a
    ret z
    halt
    jr wait_shown

; Collect the changed groups in LIST: address, and 4 bytes of data.  Those that do not
; fit stay marked, and the next frame goes on from there.
build_list:
    ld de, LIST
    ld h, DIRTY / 256
    ld a, (list_next)
    and $F8
    ld l, a
    ld ixh, 32
_scan:
    xor a
    rept 8
    cp (hl)
    call nz, list_row
    inc l
    endm
    dec ixh
    jr nz, _scan
    ld a, l
    ld (list_next), a
    jr fill_list

; Add the groups of row L.
list_row:
    ld c, (hl)
    ld (hl), a
    push hl
    ld a, l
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
    ld b, h                         ; B = high byte of the address, A = marks.
    set 7, b
    ld a, c
    ld c, $FF                       ; So that B does not change.
    srl a
    jr nc, _skip
_copy:
    ex af, af'
    ld a, l
    ld (de), a
    inc de
    ld a, b
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    ld a, d
    cp LIST_END / 256
    jr z, _full
    ex af, af'
    srl a
    jr c, _copy
    jr nz, _skip
    pop hl
    xor a
    ret                             ; A = 0
_skip:
    inc l
    inc l
    inc l
    inc l
    srl a
    jr nc, _skip
    jp _copy
_full:
    ; Put the remaining marks of this row back.
    ld a, l
    dec a
    rrca
    rrca
    and 7
    ld b, a
    inc b
    ex af, af'
    ld c, a
_back:
    sla c
    djnz _back
    pop hl
    ld (hl), c
    ld a, l
    ld (list_next), a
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

; Read both controllers at the same time.
read_input:
    in a, (INPUT_LATCH_PORT)
    ld b, 8
_bit:
    in a, (INPUT_DATA_PORT)
    rra
    rl c
    rra
    rl d
    djnz _bit
    ld hl, inputs
    ld a, c
    call _update
    inc hl
    ld a, d
_update:
    cpl
    ld b, (hl)
    ld (hl), a
    ld c, a
    ld a, b
    cpl
    and c
    inc hl
    inc hl
    ld (hl), a
    dec hl
    dec hl
    ret

; A = buttons that were pressed on any controller.
any_press:
    ld hl, (presses)
    ld a, h
    or l
    ret

; --- Marks and text ----------------------------------------------------------

; HL = address in SHADOW of row B, byte column C.
shadow_address:
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    add a, c
    ld l, a
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; A = bits in DIRTY for byte columns C to C + E - 1.  Changes HL.
group_mask:
    ld a, c
    add a, e
    dec a
    rrca
    rrca
    and 7                           ; Last group
    add a, right_masks
    ld l, a
    ld h, 0
    ld a, c
    rrca
    rrca
    and 7                           ; First group
    add a, left_masks
    ld c, (hl)
    ld l, a
    ld a, (hl)
    and c
    ret

; Mark D rows from row B on, in byte columns C to C + E - 1.  Keeps BC and DE.
mark_area:
    push bc
    push de
    call group_mask
    ld c, a
    ld l, b
    ld h, DIRTY / 256
_row:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    dec d
    jr nz, _row
    pop de
    pop bc
    ret

; Print character A at row B, byte column C, and go to the next column.  Keeps DE and HL.
print_char:
    push hl
    push de
    ld hl, font_data - 32 * 8
    ld d, 0
    add a, a
    ld e, a
    add hl, de
    add hl, de
    add hl, de
    add hl, de
    push hl
    ld de, $0801
    call mark_area
    call shadow_address
    pop de
    push bc
    ld a, (text_xor)
    ld c, a
    ld b, 8
_row:
    ld a, (de)
    xor c
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc de
    ld a, 32
    call add_hl_a
    djnz _row
    pop bc
    inc c
    pop de
    pop hl
    ret

; Print the text at DE, up to the 0, at row B, byte column C.
print:
    ld a, (de)
    inc de
    or a
    ret z
    call print_char
    jr print

; Print it in the middle of row B.
print_centred:
    push de
    ld c, 33
_count:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _count
    pop de
    srl c
    jr print

; Remove the line of text at row B.
clear_line:
    ld c, 0
    ld de, 8 * 256 + 32

; Clear D rows from row B on, in E byte columns from C on.  Keeps BC and DE.
clear_box:
    call mark_area
    call shadow_address
    push de
_row:
    push de
    push hl
_byte:
    ld (hl), 0
    set 5, h
    ld (hl), 0
    res 5, h
    inc l
    dec e
    jr nz, _byte
    pop hl
    ld e, 32
    ld d, 0
    add hl, de
    pop de
    dec d
    jr nz, _row
    pop de
    ret

clear_screen:
    xor a
    ld (shake), a
    ld b, a
    ld c, a
    ld de, 32                       ; 256 rows.
    jr clear_box

; Copy D rows from row B on, in E byte columns from C on, from GROUND.  This removes trains and
; cursors.  Keeps BC and DE.
restore_area:
    call mark_area
    call shadow_address
    push bc
    push de
    ld b, d                         ; Rows
    ld c, e
    ld e, l
    ld d, h                         ; DE = to
    set 5, h                        ; HL = from.  Both have the same low byte.
    ld a, c
    cp 3
    jr z, _three
_row:
    push bc
    push hl
    push de
    ld b, 0
    ldir
    pop de
    pop hl
    ld c, 32
    add hl, bc
    ld d, h
    res 5, d
    ld e, l
    pop bc
    djnz _row
    jr _done
_three:
    ; Most areas have 3 bytes per row.
    ld c, $FF                       ; So that B does not change.
    ldi
    ldi
    ldi
    ld a, l
    add a, 29
    ld l, a
    ld e, a
    jr nc, _same_page
    inc h
    inc d
_same_page:
    djnz _three
_done:
    pop de
    pop bc
    ret

; --- Cars --------------------------------------------------------------------

; Draw the car at DE, CAR_ROWS rows of 2 bytes, with its upper left corner at row B, column C.
; The 14 columns in the middle of it cover what is behind them.  Uses all registers, and the
; second register set.
draw_car:
    ld a, c
    and 7
    push af
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    pop af
    push hl
    ; IY = code that shifts by A.
    ld c, a
    ld a, 7
    sub c
    add a, a
    ld hl, _shifts
    call add_hl_a
    push hl
    pop iy
    ; C' and B' = what stays of the background on the left and on the right.
    ld a, c
    ld hl, $7FFE
    ld b, 0
    or a
    jr z, _masked
_mask:
    add hl, hl
    rl b
    dec a
    jr nz, _mask
_masked:
    ld a, b
    cpl
    ld b, a
    ld a, l
    cpl
    ld c, a
    push bc
    exx
    pop bc
    exx
    pop hl
    ld ixl, CAR_ROWS
_row:
    push hl
    ld a, (de)
    ld l, a
    inc de
    ld a, (de)
    ld h, a
    inc de
    xor a
    jp (iy)
_shifts:
    rept 7
    add hl, hl
    adc a, a
    endm
    ld b, h
    ld c, l
    pop hl
    ex af, af'
    ld a, (hl)
    exx
    and c
    exx
    or c
    ld (hl), a
    inc l
    ld (hl), b
    inc l
    ex af, af'
    ld c, a
    ld a, (hl)
    exx
    and b
    exx
    or c
    ld (hl), a
    ld a, l
    add a, 30
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    dec ixl
    jp nz, _row
    ret

; --- Helpers -----------------------------------------------------------------

; A = random number from 0 to A - 1.  Keeps everything else.
random_below:
    push hl
    push de
    push bc
    ld e, a
    ld d, 0
    call random
    ld hl, 0
    ld b, 8
_bit:
    add hl, hl
    rla
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ld a, h
    pop bc
    pop de
    pop hl
    ret

; HL = IX + A
ix_plus_a:
    push ix
    pop hl
    jp add_hl_a

include "../library/random.asm"
include "map.asm"
include "game.asm"
include "cursor.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
