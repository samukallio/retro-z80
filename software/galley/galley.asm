; ============================================================================
;   GALLEY for the Retro-Z80: two cooks in the kitchen of a rolling ship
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

; --- Memory map --------------------------------------------------------------
;
; The program runs from RAM at $0000, where loader.asm unpacks it from the lower half of the ROM.
; All data that does not change is in the upper half, which can always be read at $8000: see
; upper.asm and data.asm.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  BACK is the same picture
; without anything that moves, and is used to remove things.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.
;
; The kitchen has 15 x 12 cells of 16 x 16 pixels.  Cell X, Y is number Y * 16 + X, and there is
; a page for everything that is known about the cells, so that H selects what L is about.
; The rest of each page looks like a wall.

CODE_LIMIT:         equ $2E00
LIST_END:           equ $3500
LIST:               equ LIST_END - LIST_GROUPS * 6
DIRTY:              equ $3500
KIND:               equ $3600       ; See K_*.
ITEM:               equ $3700       ; What lies there, see I_*.
PROG:               equ $3800       ; How far the work or the cooking is.
AUX:                equ $3900       ; How many plates, or what is in a crate.
QUEUED:             equ $3A00       ; 1 = is going to be drawn.
VARS:               equ $3B00
VARS_LIMIT:         equ $3E80
RECORDS:            equ $3E80       ; Survives a reset.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
BACK:               equ $6000       ; 8K
VRAM:               equ $C000

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 30          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

KITCHEN_X:          equ 8           ; In pixels.
KITCHEN_Y:          equ 48
KITCHEN_W:          equ 15          ; In cells.
KITCHEN_H:          equ 12

; --- Cells -------------------------------------------------------------------

; In the order of TILES in tools/gfx.py.
K_FLOOR:            equ 0
K_WALL:             equ 1
K_GAP:              equ 2           ; A hole to the cargo.
K_SMOOTH:           equ 3           ; A counter on which things slide.
K_RAIL:             equ 4           ; One with a rim, where they stay.
K_CRATE:            equ 5
K_BOARD:            equ 6           ; From here on: takes what slides into it.
K_TABLE:            equ 7           ; For the tuna, and two cooks.
K_POT:              equ 8
K_PAN:              equ 9
K_OVEN:             equ 10
K_BELLOWS:          equ 11
K_RACK:             equ 12
K_RETURN:           equ 13
K_SINK:             equ 14
K_HATCH:            equ 15
K_BIN:              equ 16
K_COUNT:            equ 17          ; In the data: a crate with item 1, and so on.

; --- Items -------------------------------------------------------------------

; In the order of ITEMS in tools/gfx.py.
I_FISH:             equ 1
I_CARROT:           equ 2
I_ONION:            equ 3
I_DOUGH:            equ 4
I_TUNA:             equ 5
I_FILLET:           equ 6
I_CARROTS:          equ 7
I_ONIONS:           equ 8
I_STEAK:            equ 9
I_FRIED:            equ 10
I_GRILLED:          equ 11
I_BREAD:            equ 12
I_BURNT:            equ 13
I_DIRTY:            equ 14
I_PLATE:            equ 15          ; From here on: a plate with something on it.
I_D_FILLET:         equ 16
I_D_CARROT:         equ 17
I_D_ONION:          equ 18
I_D_SALAD:          equ 19
I_D_FRIED:          equ 20
I_D_FRIED_CARROT:   equ 21
I_D_BREAD:          equ 22
I_D_SANDWICH:       equ 23
I_D_STEAK:          equ 24
I_D_STEAK_ONION:    equ 25
I_SOUP_CARROT:      equ 26
I_SOUP_ONION:       equ 27
I_SOUP_FISH:        equ 28

; What is in a pot.  These are only found in the cells of pots.
POT_CARROT:         equ 32
POT_ONION:          equ 33
POT_FISH:           equ 34
POT_COOKS:          equ 35          ; The three soups in the order of the items,
POT_READY:          equ 38          ; and then finished.
POT_BURNT:          equ 41

I_RESERVED:         equ $FF         ; Something is on its way to this cell.

; --- Objects -----------------------------------------------------------------

; Cooks.  Positions are in units of 1/256 pixel, low byte first.  The body reaches from 6 pixels
; left to 5 pixels right, and from 7 pixels above to 5 pixels below the position.
C_X:                equ 0
C_Y:                equ 2
C_DIR:              equ 4           ; See DIR_*.
C_HELD:             equ 5           ; Item in his hands.
C_INPUT:            equ 6           ; Held buttons,
C_PRESSED:          equ 7           ; and those that have just been pressed.
C_MOVES:            equ 8           ; 1 = walks.
C_STEP:             equ 9           ; Counts frames of walking, for the legs.
C_WORKS:            equ 10          ; 1 = works.
C_AIM:              equ 11          ; Frames since A was pressed to throw something, 0 = no.
C_FRONT:            equ 12          ; The cell in front of him.
C_TARGET:           equ 13          ; Where it will land.
C_SHOUT:            equ 14          ; Frames in which he shouts.
C_NUMBER:           equ 15          ; 0 or 1.
C_SIZE:             equ 16

DIR_LEFT:           equ 0
DIR_RIGHT:          equ 1
DIR_UP:             equ 2
DIR_DOWN:           equ 3

; Things on their way from one cell to another.
M_KIND:             equ 0           ; 0 = free, 1 = slides, 2 = flies.
M_ITEM:             equ 1
M_X:                equ 2           ; Pixel of the top left corner.
M_Y:                equ 3
M_DX:               equ 4           ; Per frame.
M_DY:               equ 5
M_LEFT:             equ 6           ; Frames until it arrives.
M_DEST:             equ 7           ; Cell
M_AGE:              equ 8
M_COOK:             equ 9           ; Who has thrown it.
M_DIR:              equ 10
M_SIZE:             equ 11
MOVER_COUNT:        equ 5

; Orders
O_DISH:             equ 0           ; Item, 0 = free.
O_BAR:              equ 1           ; What is left of the time, 24 to 1.
O_TIMER:            equ 2           ; Frames until the next step of the bar.
O_SIZE:             equ 3
ORDER_COUNT:        equ 5

STATION_COUNT:      equ 12          ; Pots, pans and ovens
QUEUE_SIZE:         equ 64
SPECK_COUNT:        equ 8
PLOT_COUNT:         equ 10
PLOT_RESERVE:       equ 40          ; Bytes
RECT_COUNT:         equ 20

KITCHEN_LIMIT:      equ 16          ; Space for records.

; --- Variables ---------------------------------------------------------------

org VARS

cook1:              ds C_SIZE
cook2:              ds C_SIZE
movers:             ds M_SIZE * MOVER_COUNT
orders:             ds O_SIZE * ORDER_COUNT

kitchen:            ds 1            ; Number
players:            ds 1
active:             ds 1            ; With one player: the cook that he controls, 0 or 1.
frames:             ds 1            ; Time left, in BCD.
seconds:            ds 1
minutes:            ds 1
score:              ds 2
served:             ds 1
missed:             ds 1
goals:              ds 6            ; Scores for one, two and three stars.
stars:              ds 1

menu:               ds 8            ; What may be ordered.
last_dish:          ds 1
order_every:        ds 1            ; Seconds between two orders,
order_timer:        ds 1            ; and until the next one.
order_step:         ds 1            ; Frames for each step of the bar.

plates:             ds 1            ; How many there are, 0 = no limit.
rack:               ds 1            ; Cells, 0 = none.
return:             ds 1
dirty_due:          ds 1            ; Plates that come back,
dirty_timer:        ds 1            ; the next one after this many frames / 4.
clean_due:          ds 1            ; The same for new ones in the place of broken ones.
clean_timer:        ds 1

stations:           ds STATION_COUNT
station_count:      ds 1
bellows_work:       ds 1            ; 1 = somebody works the bellows.
table_hands:        ds 1            ; How many cooks are at the tuna in this frame.
table_cell:         ds 1

tilt:               ds 1            ; 0, or the direction + 1.
tilt_step:          ds 1            ; From a cell to the next one.
tape:               ds 32           ; The next directions, a ring.
tape_pos:           ds 1
tape_pixel:         ds 1            ; 0 to 7
tape_wait:          ds 1            ; Frames until the next pixel.
wave_next:          ds 2            ; In the data of the kitchen,
wave_start:         ds 2
wave_left:          ds 1            ; units that are left of this one,
wave_dir:           ds 1            ; and its direction.
slide_row:          ds 1            ; For start_slides.

slip:               ds 1            ; For move_x and move_y: 0 = may go around a corner.
floor_counts:       ds 1            ; For find_target.
dry:                ds 1            ; For put: 1 = only check.
tick:               ds 1            ; Counts steps of the game.

LOGIC_END:                          ; Everything after this is only for picture and sound.

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_blocks:        ds 1
list_start:         ds 2
list_next:          ds 1            ; Row from which build_list goes on, 0 = the first.
sp_save:            ds 2
shake:              ds 1            ; Frames in which the picture shakes.
view:               ds 2            ; VRAM address of the start of the picture.

queue_in:           ds 1            ; Cells that have to be drawn: a ring.
queue_out:          ds 1

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
blink:              ds 1            ; Counts frames.
digits:             ds 6
clock_changed:      ds 1            ; 1 = has to be drawn.
score_changed:      ds 1
tickets_changed:    ds 1            ; A bit for every order.
ship_shown:         ds 1
drawn_cell:         ds 1            ; For draw_cell,
drawn_address:      ds 2            ; and its first byte in BACK.
water_left:         ds 1            ; Rows of water at both sides of the picture.
water_right:        ds 1
broken_cell:        ds 1            ; Where a plate has just been broken,
broken_time:        ds 1            ; and for how many more frames that can be seen.
cursor:             ds 1            ; In menus
choice:             ds 1
new_best:           ds 1
text_row:           ds 1

specks:             ds 2 * SPECK_COUNT
rects_next:         ds 2            ; Areas that sprites cover: row, byte column, rows, columns.
rects:              ds RECT_COUNT * 4
plots_next:         ds 2            ; Addresses of single pixels, from the last one to plots_end.
stack_save:         ds 2
                    ds PLOT_RESERVE ; The stack pointer is also used for them, and there may be an interrupt.
plots:              ds PLOT_COUNT * 2
plots_end:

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

queue:              ds QUEUE_SIZE

VARS_END:

if $ > VARS_LIMIT
    .error "Too many variables"
endif

org RECORDS

record_stars:       ds KITCHEN_LIMIT * 2    ; With one player, and then with two.
record_scores:      ds KITCHEN_LIMIT * 4
records_sum:        ds 1
RECORDS_END:

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $                        ; These tables are aligned, and in the first page.
bits:
    db $01, $02, $04, $08, $10, $20, $40, $80
left_masks:                         ; This group, and all to the right.
    db $FF, $FE, $FC, $F8, $F0, $E0, $C0, $80
right_masks:                        ; ... and all to the left.
    db $01, $03, $07, $0F, $1F, $3F, $7F, $FF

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
    jp z, _sound
    ld a, (list_blocks)
    or a
    jr z, _view
    ld (sp_save), sp
    ld sp, (list_start)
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
    ld hl, $5A17
    ld (seed), hl
    call check_records
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn at the start of the next vertical blank, and wait until then.
present:
    call build_list
    ; A wave hits the ship: the whole picture moves by one or two rows.  The first and the last
    ; ones are black.
    ld hl, shake
    call count_down
    ld a, (hl)
    ld hl, VRAM
    srl a
    jr z, _still
    ld l, 32
    rra
    jr c, _still
    ld hl, VRAM + 255 * 32
_still:
    ld (view), hl
    ld hl, blink
    inc (hl)
    ld a, 1
    ld (frame_ready), a
_wait:
    ld a, (frame_ready)
    or a
    ret z
    halt
    jr _wait

; HL = address of the last byte of row A.
row_end: macro base
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or base / 256
    ld h, a
    ld a, l
    or $1F
    ld l, a
    endm

; Collect the changes in LIST: groups of an address, and 4 bytes of data.  Those that do not
; fit stay marked, and the next frame goes on from there.  The stack pointer writes them, from
; LIST_END down.  An interrupt only changes what is below.
build_list:
    ld (stack_save), sp
    ld sp, LIST_END
    ; From the top to the bottom, 8 rows at a time.
    ld a, (list_next)
    ld c, a
    ld l, a
    ld h, DIRTY / 256
    xor a
    sub c
    rrca
    rrca
    rrca
    and $1F
    ld b, a
    jr nz, _scan
    ld b, 32
_scan:
    xor a
    rept 8
    or (hl)
    inc l
    endm
    or a
    jr nz, _changed
    djnz _scan
    jr _all
_changed:
    ; Is there space for 8 rows?
    ld (list_start), sp
    ld a, (list_start + 1)
    cp (LIST + 72 * 6 + 255) / 256
    jr c, _full
    ld a, l
    sub 8
    ld l, a
    ld c, 8
_row:
    ld a, (hl)
    or a
    jr z, _same
    ld (hl), 0
    ld d, a
    ld a, l
    exx
    row_end SHADOW
    exx
    ld a, d
    exx
    cp 16
    jr nc, _group
    add a, a                        ; Nothing in the right half.
    add a, a
    add a, a
    add a, a
    ld e, a
    ld a, l
    sub 16
    ld l, a
    ld a, e
_group:
    add a, a
    jr nc, _skip
_add:
    ld d, (hl)
    dec l
    ld e, (hl)
    dec l
    ld b, (hl)
    dec l
    ld c, (hl)
    push de
    push bc
    set 7, h                        ; VRAM
    push hl
    res 7, h
    dec l
    or a
    jr nz, _group
    exx
_same:
    inc l
    dec c
    jr nz, _row
    djnz _scan
_all:
    xor a
    jr _listed
_skip:
    dec l
    dec l
    dec l
    dec l
    add a, a
    jr nc, _skip
    jr _add
_full:
    ; The next frame goes on here.  B = groups of 8 rows that are left.
    xor a
    sub b
    add a, a
    add a, a
    add a, a
_listed:
    ld (list_next), a

    ; Count the blocks.
    ld hl, 0
    add hl, sp
    ex de, hl
    ld hl, LIST_END
    ld bc, -48
    xor a
_find:
    sbc hl, de
    add hl, de
    jr z, _found
    jr c, _found
    add hl, bc
    inc a
    or a
    jr _find
_found:
    ld (list_blocks), a
    ld (list_start), hl
    ; Fill the last one with copies of a group.
    ld a, e
    sub l
    jr z, _complete
    pop hl
    pop de
    pop bc
    push bc
    push de
    push hl
_fill:
    push bc
    push de
    push hl
    sub 6
    jr nz, _fill
_complete:
    ld sp, (stack_save)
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
    or c
    ld l, a
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; HL = the word number A of the table at HL.
word_at:
    add a, a
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Mark D rows from row B on, in byte columns C to C + E - 1.  Keeps BC and DE.
mark_area:
    push bc
    push de
    ld a, c
    add a, e
    dec a
    rrca
    rrca
    and 7                           ; Last group
    add a, right_masks
    ld l, a
    ld h, 0
    ld e, (hl)
    ld a, c
    rrca
    rrca
    and 7                           ; First group
    add a, left_masks
    ld l, a
    ld a, (hl)
    and e
    ld c, a
    ld l, b
    ld h, DIRTY / 256
    ; 4 rows at a time
    ld a, d
    and 3
    jr z, _fours
    ld b, a
_row:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    djnz _row
_fours:
    srl d
    srl d
    jr z, _marked
    ld b, d
_four:
    rept 4
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    endm
    djnz _four
_marked:
    pop de
    pop bc
    ret

; HL = glyph of the character A.  Changes AF.
glyph:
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

; Print character A at row B, byte column C, and go to the next column.  Keeps DE and HL.
print_char:
    push hl
    push de
    call glyph
    push hl
    ld de, $0801
    call mark_area
    call shadow_address
    pop de
    push bc
    ld b, 8
_row:
    ld a, (de)
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc de
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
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

; Go to the text after this one.
skip_text:
    ld a, (de)
    inc de
    or a
    jr nz, skip_text
    ret

; Clear D rows from row B on, in byte columns C to C + E - 1, also in BACK.
clear_area:
    xor a
; Fill them with A.
fill_area:
    push af
    call mark_area
    call shadow_address
    pop af
_row:
    push hl
    ld b, e
_byte:
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc l
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _row
    ret

; Clear SHADOW and BACK, and show all of it.
clear_screen:
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $3FFF
    ld (hl), 0
    ldir
    ld hl, rects
    ld (rects_next), hl
    ld hl, plots_end
    ld (plots_next), hl
    xor a
    ld (list_next), a
    ld (shake), a
    ld (queue_in), a
    ld (queue_out), a
    ld hl, DIRTY
_mark:
    ld (hl), $FF
    inc l
    jr nz, _mark
    ret

; --- Pictures ----------------------------------------------------------------

; Unpack HL to DE.  The format is the one of ../library/loader.asm, and so is the code:
;
;   <length> <bytes>                literals
;   0 <length>                      copy again with the same offset
;   1 <high + 1> <low, 7 bits> <length - 1>     copy with a new offset
;
; After literals follows a copy of either kind.  After a copy, a 0 means literals,
; and a 1 is the start of a copy with a new offset.  Bit 0 of the byte with the
; low part of the offset (less 1) is already the first bit of the length.  A high
; part of 256 ends the stream.  The bits of the offset are inverted, except for those
; that say whether another one follows, because that makes it negative.
unpack:
    ld ix, -1                       ; Offset of the last copy, negative.
    ld a, $80                       ; Empty bit buffer.
_literals:
    call get_length
    ldir
    call get_bit
    jr c, _new
    call get_length
_copy:
    push hl
    push ix
    pop hl
    add hl, de
    ldir
    pop hl
    call get_bit
    jr nc, _literals
_new:
    ld c, $FE
    call get_gamma
    inc c                           ; C = -(high + 1), and carry is set.
    ret z
    ld b, c
    ld c, (hl)
    inc hl
    rr b
    rr c
    push bc
    pop ix                          ; IX = -offset
    ld bc, 1
    call nc, get_gamma_rest
    inc bc
    jr _copy

; BC = number in interlaced Elias gamma code.
get_length:
    ld bc, 1
get_gamma:
    call get_bit
    ret c
get_gamma_rest:
    call get_bit
    rl c
    rl b
    jr get_gamma

; Next bit into carry.
get_bit:
    add a, a
    ret nz
    ld a, (hl)
    inc hl
    rla
    ret

; --- Sprites and pixels ------------------------------------------------------

; Copy D rows from row B on, in E byte columns from C on, from BACK, and mark them.
restore_area:
    call mark_area
    call shadow_address
    ; Most of them are 3 bytes wide.
    ld a, e
    cp 3
    jr nz, _any
    ld a, d
    ld d, h
    ld e, l
    set 5, h
    ld c, a                         ; BC = number of bytes, 3 for each row
    add a, a
    add a, c
    ld c, a
    ld b, 0
_narrow:
    ldi
    ldi
    ldi
    ret po
    ld a, l
    add a, 32 - 3
    ld l, a
    ld e, a
    jp nc, _narrow
    inc h
    inc d
    jp _narrow
_any:
    push hl
    ld b, e
_byte:
    set 5, h
    ld a, (hl)
    res 5, h
    ld (hl), a
    inc l
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _any
    ret

; Remember that something covers this area, and mark it.  Keeps everything but AF and HL.
cover:
    ld hl, (rects_next)
    ld (hl), b
    inc hl
    ld (hl), c
    inc hl
    ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    ld (rects_next), hl
    jp mark_area

; Remove everything that moves from the picture.
erase_all:
    ld hl, (rects_next)
_rect:
    ld de, rects
    or a
    sbc hl, de
    add hl, de
    jr z, _rects_done
    dec hl
    ld e, (hl)
    dec hl
    ld d, (hl)
    dec hl
    ld c, (hl)
    dec hl
    ld b, (hl)
    push hl
    call restore_area
    pop hl
    jr _rect
_rects_done:
    ld (rects_next), hl
    ld hl, (plots_next)
_plot:
    ld de, plots_end
    or a
    sbc hl, de
    add hl, de
    jr z, _plots_done
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    set 5, d
    ld a, (de)
    res 5, d
    ld (de), a
    push hl
    ; Mark it.  C = column and B = row of the pixel.
    ld a, e
    add a, a
    add a, a
    add a, a
    ld c, a
    ld a, d
    xor e
    and $1F
    xor e
    rlca
    rlca
    rlca
    ld b, a
    call plot_mark
    pop hl
    jr _plot
_plots_done:
    ld (plots_next), hl
    ret

; Draw the pixel at row B, column C, and remember it for erase_all.  Changes AF, DE and HL.
plot:
    call plot_bits
    ld a, (hl)
    or d
    ld (hl), a
    ex de, hl
    ld hl, (plots_next)
    dec hl
    ld (hl), d
    dec hl
    ld (hl), e
    ld (plots_next), hl

; Mark the pixel at row B, column C.
plot_mark:
    ld a, c
    rlca
    rlca
    rlca
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld a, (hl)
    ld h, DIRTY / 256
    ld l, b
    or (hl)
    ld (hl), a
    ret

; HL = address in SHADOW of the pixel at row B, column C, and D = its bit.
plot_bits:
    ld a, c
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld d, (hl)
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, c
    rrca
    rrca
    rrca
    xor l
    and $1F
    xor l
    ld l, a
    ret

; DE = sprite number A of those at HL.  Changes HL.
sprite_address:
    push bc
    ld b, a
    ld c, 0
    srl b
    rr c
    srl b
    rr c
    add hl, bc
    ex de, hl
    pop bc
    ret

; Skip the empty rows at the top and at the bottom of the sprite DE.  A = the other ones, and B = row
; of the first one.  Keeps C.
trim_sprite:
    ex de, hl
    ld e, 16
_top:
    ld a, (hl)
    inc hl
    or (hl)
    jr nz, _first
    inc hl
    inc hl
    inc hl
    inc b
    dec e
    jr _top
_first:
    dec hl
    push hl
    ld a, e
    dec a
    add a, a
    add a, a
    call add_hl_a
_bottom:
    ld a, (hl)
    inc hl
    or (hl)
    jr nz, _last
    dec e
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    jr _bottom
_last:
    ld a, e
    pop de
    ret

; The same as draw_sprite, if the sprite fits into two bytes.
draw_aligned:
    call trim_sprite
    ld h, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    push de
    ld d, h
    ld e, 2
    call cover
    call shadow_address
    ld a, d
    pop de
    ld b, a
    jr draw_rows

; Draw 16 rows of it at the address HL.
draw_pair:
    ld b, 16
draw_rows:
    ld a, (de)                      ; Covered
    cpl
    and (hl)
    ld (hl), a
    inc de
    inc l
    ld a, (de)
    cpl
    and (hl)
    ld (hl), a
    inc de
    dec l
    ld a, (de)                      ; White
    or (hl)
    ld (hl), a
    inc de
    inc l
    ld a, (de)
    or (hl)
    ld (hl), a
    inc de
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz draw_rows
    ret

include "../library/random.asm"
include "../library/count_down.asm"
include "kitchen.asm"
include "cooks.asm"
include "waves.asm"
include "picture.asm"
include "menus.asm"
include "sound.asm"

; Everything up to here stays as it is.  draw_sprite changes itself.
fixed_end:

; Draw the sprite at DE: 16 rows with the pixels that are covered, and those that are white,
; 2 bytes each.  B = first row, C = column of its first pixel.
draw_sprite:
    ld a, c
    and 7
    jp z, draw_aligned
    ld hl, sprite_jumps
    call add_hl_a
    ld a, (hl)
    ld (cover_shift + 1), a
    ld (white_shift + 1), a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call trim_sprite
    push de
    ld d, a
    ld e, 3
    call cover
    call shadow_address
    ld a, d
    pop de
    ld b, a
sprite_row:
    ; The pointers and the counter stay in this set of registers.
    ld a, (de)
    inc de
    exx
    ld l, a
    exx
    ld a, (de)
    inc de
    exx
    ld h, a
    exx
    ld a, (de)
    inc de
    exx
    ld e, a
    exx
    ld a, (de)
    inc de
    exx
    ld d, a
    xor a
    ld b, a
    ld c, a
; Shift HL by 1 to 7 pixels into a third byte.  By 5 to 7 is by 8, and then back.
shift_word: macro third
    rept 4
    add hl, hl
    rl third
    endm
    jr $ + 20
    rept 3
    srl h
    rr l
    rra
    endm
    ld third, h
    ld h, l
    ld l, a
    endm
cover_shift:
    jr $ + 2                        ; draw_sprite changes this.
    shift_word c
    ex de, hl
    xor a
white_shift:
    jr $ + 2                        ; ... and this.
    shift_word b
    exx
    ld a, (hl)
    exx
    or e
    xor e
    or l
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or d
    xor d
    or h
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or c
    xor c
    or b
    exx
    ld (hl), a
    ld a, l
    add a, 30
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    dec b
    jp nz, sprite_row
    ret

; For every shift: where the jumps go.
sprite_jumps:
    db 12, 9, 6, 3, 0, 14, 19, 24

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
