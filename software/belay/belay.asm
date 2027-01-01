; ============================================================================
;   BELAY for the Retro-Z80: two climbers on one rope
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
; without anything that moves, and is used to remove things.  Both of them, the VRAM and MAP
; are rings: row Y of the mountain is always stored in row Y mod 256, and scrolling only
; changes the address where the picture starts.
;
; MAP has one byte for every 8 x 8 pixels, see CELL_*.  The rows that come into view are made
; 8 pixels at a time.  This happens below the status line, which covers the first 8 rows of
; the picture, and in the last 8 rows, which are always black.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $2C00
MAP:                equ $2C00       ; 32 x 32 cells, aligned.
PIECE:              equ $3000       ; The piece of the mountain that is being added, 24 rows.
PIECE_ROWS:         equ 24
HUD:                equ $3300       ; Status line, 8 rows of 32 bytes.
LIST_END:           equ $3C00
LIST:               equ LIST_END - LIST_GROUPS * 6
DIRTY:              equ $3C00
VARS:               equ $3D00
VARS_LIMIT:         equ $3F80       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
BACK:               equ $6000       ; 8K
VRAM:               equ $C000

; One group takes 70 cycles, and the status line 4500.  The vertical blank has 56 rows of 512
; cycles.
LIST_BLOCKS:        equ 36          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

HUD_ROWS:           equ 8
VIEW_ROWS:          equ 240         ; Rows between the status line and the black rows.

; --- Cells -------------------------------------------------------------------

CELL_EMPTY:         equ 0
CELL_LEDGE:         equ 1
CELL_ICY_LEDGE:     equ 2
CELL_LOOSE_LEDGE:   equ 3
CELL_HOLD:          equ 4
CELL_CRACK:         equ 5
CELL_ICE:           equ 6
CELL_LOOSE_HOLD:    equ 7
CELL_ROCK:          equ 8
CELL_CAMP:          equ 9           ; A ledge that ends a part of the mountain.
; 10 and 11 are a tent, 12 and 13 a flag.
CELL_LIFT:          equ 14          ; Rising air
CELL_BRANCH:        equ 15          ; Throws up who lands on it.
CELL_LETTERS:       equ 32          ; From here on: characters, for the instructions.

; What cells do, see cell_flags.
F_SUPPORT:          equ $01         ; Climbers can stand on it.
F_CLIMB:            equ $02         ; They can hold on to it.
F_SOLID:            equ $04
F_ICE:              equ $08
F_LOOSE:            equ $10         ; It breaks after a while.
F_CAMP:             equ $20
F_LIFT:             equ $40
F_SPRING:           equ $80

; --- Objects -----------------------------------------------------------------

; Climbers.  Positions and speeds are in units of 1/256 pixel, low byte first.  The body reaches
; from 3 pixels left to 3 pixels right, and from 6 pixels above to 5 pixels below the position.
C_X:                equ 0
C_Y:                equ 2           ; Row of the mountain mod 256.
C_VX:               equ 4           ; Per frame.
C_VY:               equ 6
C_STATE:            equ 8           ; See STATE_*.
C_LEFT:             equ 9           ; 1 = looks to the left.
C_GRIP:             equ 10          ; Strength that is left.
C_TIRE:             equ 11          ; Counts down to the next loss of strength.
C_LOCK:             equ 12          ; Frames until he can hold on again.
C_THROUGH:          equ 13          ; Frames in which he falls through ledges.
C_LATE_JUMP:        equ 14          ; Frames in which he can still jump after leaving a ledge.
C_STUN:             equ 15          ; Frames without control, after a rock has hit.
C_STEP:             equ 16          ; Counts movement, for the legs.
C_INPUT:            equ 17          ; Held buttons,
C_PRESSED:          equ 18          ; and those that have just been pressed.
C_HOLDS:            equ 19          ; 1 = wants to hold on.
C_JUMPED:           equ 20          ; 1 = has not left the hold yet from which he jumped.
C_PULL:             equ 21          ; Frames in which the other one has pulled at him.
C_FLAGS:            equ 22          ; What he touches.
C_NUMBER:           equ 23          ; 0 or 1.
C_THROWN:           equ 24          ; 1 = a branch has thrown him up.
C_SIZE:             equ 25

STATE_AIR:          equ 0
STATE_STAND:        equ 1
STATE_HANG:         equ 2           ; Holds on to the wall.

; Falling rocks.
R_STATE:            equ 0           ; 0 = free, 1 = about to fall, 2 = falls.
R_TIMER:            equ 1
R_X:                equ 2
R_Y:                equ 3
R_VY:               equ 5
R_SIZE:             equ 7
ROCK_COUNT:         equ 2

; Loose ledges and holds that somebody has touched.
L_ADDRESS:          equ 0           ; First cell in MAP.  High byte 0 = free.
L_CELL:             equ 2
L_WIDTH:            equ 3
L_TIMER:            equ 4
L_GONE:             equ 5           ; 1 = broken.
L_DRAW:             equ 6           ; 1 = the picture has to change.
L_SIZE:             equ 7
LOOSE_COUNT:        equ 6

; Specks: dust, snow and wind.
S_KIND:             equ 0           ; 0 = free, 1 = dust, 2 = weather.
S_X:                equ 1
S_Y:                equ 2
S_VX:               equ 3
S_VY:               equ 4           ; In 1/8 pixel per frame.
S_TIMER:            equ 5
S_SIZE:             equ 6
SPECK_COUNT:        equ 13

PLOT_COUNT:         equ 100
PLOT_RESERVE:       equ 40          ; Bytes
RECT_COUNT:         equ 6

; --- Variables ---------------------------------------------------------------

org VARS

climber1:           ds C_SIZE
climber2:           ds C_SIZE
rocks:              ds R_SIZE * ROCK_COUNT
looses:             ds L_SIZE * LOOSE_COUNT

; The rope, from climber 1 to climber 2.  Lengths are in units of 1/2 pixel.
rope_length:        ds 1            ; How much of it there is.
rope_limit:         ds 1            ; ... for now, see solve_rope.
rope_taut:          ds 1
rope_distance:      ds 1            ; Between the climbers.
rope_dx:            ds 1            ; Without signs.
rope_dy:            ds 1
rope_left:          ds 1            ; 1 = climber 2 is to the left,
rope_up:            ds 1            ; or above.
rope_nx:            ds 1            ; Direction, 128 = 1.
rope_ny:            ds 1
rope_force:         ds 2
rope_sag:           ds 2            ; Of the picture.

camera:             ds 1            ; Row at the top of the picture.
scrolled:           ds 1            ; Rows since the last frame was shown.
new_row:            ds 1            ; Row of MAP that has to be drawn, or NONE.
top_height:         ds 2            ; Height of the top of the picture, in pixels.
height:             ds 2            ; The highest safe place.
start_height:       ds 2
piece_left:         ds 1            ; Rows of PIECE that are still to come.
piece_side:         ds 1            ; 1 = the last ledge was on the right.
piece_last:         ds 1
zone_left:          ds 1            ; Pieces until the next camp.
zone:               ds 1            ; Part of the mountain where the climbers are,
zone_made:          ds 1            ; and the one that is being added.
camp_reached:       ds 1            ; Set when both of them stand in a camp.
lost:               ds 1            ; Set when somebody is gone.
look:               ds 1            ; Graphics of the rows that are being made.
wind:               ds 1            ; Change of the speed per frame.
wind_timer:         ds 1
wind_next:          ds 1            ; Which way it blows next.
rock_timer:         ds 1
grasping:           ds 1            ; For box_flags: set if loose cells should notice.
burst_x:            ds 1            ; Dust for the picture.
burst_y:            ds 1
burst:              ds 1

players:            ds 1
choice:             ds 1            ; In the menu: 0 to 2.
active:             ds 1            ; With one player: the climber he controls, 0 or 1.
ropes:              ds 1            ; Attempts left.
frames:             ds 1            ; Time in BCD.
seconds:            ds 1
minutes:            ds 1
record:             ds 2            ; Height
record_time:        ds 2            ; Seconds and minutes, 0 = never on the top.

tick:               ds 1            ; Counts steps of the game.

LOGIC_END:                          ; Everything after this is only for picture and sound.

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_blocks:        ds 1
list_start:         ds 2
list_next:          ds 1            ; Row from which build_list goes on, 0 = the first.
sp_save:            ds 2
cheer:              ds 1            ; Frames in which those who stand are happy.
cell_below:         ds 1            ; For draw_cell.
view:               ds 2            ; VRAM address of the start of the picture.

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
speck_seed:         ds 1
blink:              ds 1            ; Counts frames.
hud_changed:        ds 1            ; 1 = the status line has to be shown.
hud_bars:           ds 2            ; What the status line shows.
hud_height:         ds 2
hud_wind:           ds 1
message_time:       ds 1
digits:             ds 5
rects_next:         ds 2            ; Areas that sprites cover: row, byte column, rows, columns.
rects:              ds RECT_COUNT * 4
plots_next:         ds 2            ; Addresses of single pixels, from the last one to plots_end.
stack_save:         ds 2
                    ds PLOT_RESERVE ; The stack pointer is also used for them, and there may be an interrupt.
plots:              ds PLOT_COUNT * 2
plots_end:
specks:             ds S_SIZE * SPECK_COUNT
row_part:           ds 1            ; For draw_new_row: quarters that are finished.
row_drawn:          ds 1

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

NONE:               equ $FF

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
cell_flags:
    db 0                                            ; CELL_EMPTY
    db F_SUPPORT | F_CLIMB                          ; CELL_LEDGE
    db F_SUPPORT | F_CLIMB | F_ICE                  ; CELL_ICY_LEDGE
    db F_SUPPORT | F_CLIMB | F_LOOSE                ; CELL_LOOSE_LEDGE
    db F_CLIMB                                      ; CELL_HOLD
    db F_CLIMB                                      ; CELL_CRACK
    db F_CLIMB | F_ICE                              ; CELL_ICE
    db F_CLIMB | F_LOOSE                            ; CELL_LOOSE_HOLD
    db F_SUPPORT | F_SOLID                          ; CELL_ROCK
    db F_SUPPORT | F_CLIMB | F_CAMP                 ; CELL_CAMP
    db 0, 0, 0, 0                                   ; Tent and flag
    db F_LIFT                                       ; CELL_LIFT
    db F_SUPPORT | F_SPRING                         ; CELL_BRANCH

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
    jr z, _hud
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
_hud:
    ld hl, hud_changed
    ld a, (hl)
    or a
    jr z, _view
    ld (hl), 0
    ; The status line goes to the first rows of the picture.
    ld de, (view)
    ld hl, HUD
    ld a, 8
_hud_row:
    rept 32
    ldi
    endm
    res 5, d                        ; The VRAM is a ring.
    dec a
    jr nz, _hud_row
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
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn at the start of the next vertical blank, and wait until then.
present:
    call build_list
    ld a, (camera)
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
    ld hl, scrolled
    ld a, (hl)
    ld (hl), 0
    or a
    jr z, _others
    ld b, a
    ld c, a
    ; The rows that were below the status line have to be shown.
    ld a, (camera)
    add a, HUD_ROWS
    ld l, a
    ld h, DIRTY / 256
_uncover:
    ld (hl), $FF
    inc l
    djnz _uncover
    ; New black rows at the bottom.
    ld b, c
    add a, VIEW_ROWS
    ld de, 0
_black:
    ld c, a
    row_end VRAM
    ld a, 8
_black_group:
    dec l
    dec l
    dec l
    push de
    push de
    push hl
    dec l
    dec a
    jr nz, _black_group
    ld a, c
    inc a
    djnz _black
    ld a, 1
    ld (hud_changed), a
_others:
    ; Everything else, from the top to the bottom, 8 rows at a time.
    ld a, (list_next)
    ld c, a
    ld a, (camera)
    add a, HUD_ROWS
    add a, c
    ld l, a
    ld h, DIRTY / 256
    ld a, VIEW_ROWS
    sub c
    rrca
    rrca
    rrca
    ld b, a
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
    ld a, b
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, VIEW_ROWS
    sub b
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

; Go to the next row of SHADOW, which is a ring.  HL stays in the same column.  Changes AF.
next_row:
    ld a, l
    add a, 32
    ld l, a
    ret nc
    inc h
    res 5, h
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
    call next_row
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

; Draw a rope into the status line, like a character.
hud_rope:
    push hl
    push bc
    ld hl, gfx_rope
    jr hud_glyph

; Print character A into the status line at byte column C, and go to the next one.
hud_char:
    push hl
    push bc
    call glyph
hud_glyph:
    push de
    ld e, c
    ld d, HUD / 256
    ld b, 8
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 32
    ld e, a
    djnz _row
    pop de
    pop bc
    pop hl
    inc c
    ld a, 1
    ld (hud_changed), a
    ret

; Print the text at DE.
hud_print:
    ld a, (de)
    inc de
    or a
    ret z
    call hud_char
    jr hud_print

; Clear SHADOW, BACK, the map and the status line, and show all of it.
clear_screen:
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $3FFF
    ld (hl), 0
    ldir
    ld hl, MAP
    ld de, MAP + 1
    ld bc, $03FF
    ld (hl), 0
    ldir
    ld hl, HUD
    ld de, HUD + 1
    ld bc, $00FF
    ld (hl), 0
    ldir
    ld hl, rects
    ld (rects_next), hl
    ld hl, plots_end
    ld (plots_next), hl
    xor a
    ld (camera), a
    ld (list_next), a
    ld hl, specks
    ld de, specks + 1
    ld bc, S_SIZE * SPECK_COUNT - 1
    ld (hl), a
    ldir
    ld a, 8
    ld (scrolled), a
    ; Everything has changed.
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
_row:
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
    call next_row
    dec d
    jr nz, _row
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
    ld de, (plots_next)
    ld hl, plots_end
    ld (plots_next), hl
    or a
    sbc hl, de
    ret z
    srl h
    rr l
    ld b, l
    ld (stack_save), sp
    ex de, hl
    ld sp, hl
    exx
    ld h, bits / 256
    ld d, DIRTY / 256
    exx
_plot:
    pop de
    set 5, d
    ld a, (de)
    res 5, d
    ld (de), a
    ; Mark it.
    ld a, e
    rrca
    rrca
    and 7
    add a, bits
    ld c, a
    ld a, d
    xor e
    and $1F
    xor e
    rlca
    rlca
    rlca                            ; Row of the pixel.
    exx
    ld e, a
    exx
    ld a, c
    exx
    ld l, a
    ld a, (de)
    or (hl)
    ld (de), a
    exx
    djnz _plot
    ld sp, (stack_save)
    ret

; Draw the pixel at row B, column C, and remember it for erase_all.  Changes AF, DE and HL.
plot:
    call plot_bits
; The same with the pixels D in the byte HL.
plot_byte:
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

; Draw the sprite at DE: SPRITE_ROWS rows with the pixels that are covered, and those that are
; white, 2 bytes each.  B = first row, C = column of its first pixel.
SPRITE_ROWS:        equ 14
SPRITE_CENTRE:      equ 5
draw_sprite:
    ld a, c
    and 7
    ld hl, sprite_jumps
    call add_hl_a
    ld a, (hl)
    ld (sprite_shift + 1), a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    push de
    ld de, SPRITE_ROWS * 256 + 3
    call cover
    call shadow_address
    exx
    pop de
    ld b, SPRITE_ROWS
_row:
    call sprite_word                ; Covered
    exx
    ld a, (hl)
    exx
    or l
    xor l
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or h
    xor h
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or c
    xor c
    exx
    ld (hl), a
    dec l
    dec l
    exx
    call sprite_word                ; White
    exx
    ld a, (hl)
    exx
    or l
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or h
    exx
    ld (hl), a
    inc l
    ld a, (hl)
    exx
    or c
    exx
    ld (hl), a
    ld a, l
    add a, 30
    ld l, a
    jr nc, _same_page
    inc h
    res 5, h
_same_page:
    exx
    djnz _row
    exx
    ret

; --- Arithmetic --------------------------------------------------------------

; HL = DE * A / 128, for DE with a sign and A from 0 to 128.  The result is rounded towards 0.
; Changes AF, BC and DE.
multiply:
    bit 7, d
    jr z, _positive
    push af
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
    pop af
    call _positive
    jr negate
_positive:
    ld hl, 0
    ld bc, $0800
_bit:
    add hl, hl
    rl c
    rla
    jr nc, _zero
    add hl, de
    jr nc, _zero
    inc c
_zero:
    djnz _bit
    add hl, hl
    rl c
    ld l, h
    ld h, c
    ret

; HL = -HL
negate:
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret

; HL = A * A.  Changes BC and DE.
square:
    ld e, a

; HL = A * E
multiply_bytes:
    ld d, 0
    ld h, d
    ld l, d
    ld b, 8
_bit:
    add hl, hl
    rla
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ret

; A = square root of HL, rounded down.  Changes BC, DE and HL.
square_root:
    ld c, l                         ; Bits that are left in A:C.
    ld a, h
    ld d, 0                         ; Result
    ld hl, 0                        ; Remainder
    ld b, 8
_pair:
    sla c
    rla
    adc hl, hl
    sla c
    rla
    adc hl, hl
    push af
    push de
    ; Try result * 4 + 1.
    ld e, d
    ld d, 0
    ex de, hl
    add hl, hl
    add hl, hl
    inc hl
    ex de, hl
    or a
    sbc hl, de
    jr nc, _one
    add hl, de
    scf
_one:
    pop de
    ccf
    rl d
    pop af
    djnz _pair
    ld a, d
    ret

include "../library/random.asm"
include "../library/count_down.asm"
include "climb.asm"
include "mountain.asm"
include "picture.asm"
include "menus.asm"
include "sound.asm"

; Everything up to here stays as it is.  sprite_shift changes.
fixed_end:

; L, H, C = next 2 bytes of the sprite, shifted.
sprite_word:
    ld a, (de)
    inc de
    ld l, a
    ld a, (de)
    inc de
    ld h, a
    xor a
    ld c, a
sprite_shift:
    jr $ + 2                        ; draw_sprite changes this.
    rept 4
    add hl, hl
    rl c
    endm
    ret
_right:
    ; 5 to 7 pixels are 8, and then back.
    rept 3
    srl h
    rr l
    rra
    endm
    ld c, h
    ld h, l
    ld l, a
    ret

; For every shift: where the jump goes.
sprite_jumps:
    db 12, 9, 6, 3, 0, 13, 18, 23

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
