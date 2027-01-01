; ============================================================================
;   SLUICE for the Retro-Z80: a puzzle game about water that has to be led into buckets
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
; The field has 128 x 112 cells of 2 x 2 pixels.  A cell is one bit in each of four planes, with
; 16 bytes for every row, and the leftmost cell in bit 0:
;
;   WATER       there is water
;   RIGHT       ... and it moves to the right (otherwise to the left)
;   SOLID       water cannot enter
;   SHOWN       what WATER was when the picture was last changed
;
; The planes are 2K apart, so that setting a bit of H goes from one to the next.  The last page
; of each of them is below the field: in WATER and SHOWN it is always 0, because the text at
; the bottom of the picture is there, and the others are used for other things.
;
; SHADOW contains the picture without the water, and without the cursor.
;
; MAP has one byte for every tile of 8 x 8 pixels (4 x 4 cells), see TILE_*.
;
; AWAKE has one byte for every row, with one bit for every 2 bytes of it: water only moves where
; the bit is set.  RECENT is the next version of it, and MOVED marks where the water may look
; different since the last time.  VIEW marks in the same way where SHADOW has changed.  It also
; has rows for the text.

CODE_LIMIT:         equ $2C00
MAP:                equ $2C00       ; 28 rows of 32 tiles, aligned to 1K.
VIEW:               equ $2F80       ; 128 bytes.
AWAKE:              equ $3000       ; 128 bytes, aligned.
RECENT:             equ AWAKE + 128
MOVED:              equ AWAKE + 256
EXPAND:             equ $3200       ; Every bit twice: bits 0-3 in the first page, 4-7 in the second.
LIST:               equ $3680
LIST_END:           equ $3DF8       ; A multiple of 8.  Followed by an address of 0.
VARS:               equ $3E00
VARS_LIMIT:         equ $3F80       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
WATER:              equ $6000       ; 2K for every plane.
RIGHT:              equ $6800
SOLID:              equ $7000
SHOWN:              equ $7800
REVERSED:           equ $6F00       ; Every byte with its bits in reverse.
SINKS:              equ $7700       ; 4 bytes each: address, cells, and number of the bucket or SINK_*.
RECORDS:            equ $77C0       ; Survives a reset.
VRAM:               equ $C000

ROWS:               equ 112
TILE_ROWS:          equ 28
TILE_COLUMNS:       equ 32
MAX_SINKS:          equ 46
LIST_ROOM:          equ 170         ; For one row, and for the stack of an interrupt.

; Contents of a tile.
TILE_EMPTY:         equ 0
TILE_EARTH:         equ 1
TILE_ROCK:          equ 2
TILE_LAVA:          equ 3
TILE_DRAIN:         equ 4
TILE_CLOSED:        equ 5           ; A gate.
TILE_OPEN:          equ 6
TILE_DOOR:          equ 7
TILE_OBJECT:        equ 8           ; Part of a source or a bucket.
TILE_DEEP:          equ 10          ; Only a picture, for rock inside of rock.

; Events, 4 bytes each.  The interrupt handler adds them, and the game takes them.
EVENTS:             equ 16

; --- Variables ---------------------------------------------------------------

org VARS

frame_ready:        ds 1            ; Set when the list can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_start:         ds 2
sp_save:            ds 2
touched:            ds 1            ; VIEW is not empty.
unfinished:         ds 1            ; The list was too small for everything that has changed.
row_save:           ds 2

input_state:        ds 1
input_pressed:      ds 1
repeat_time:        ds 1
event_in:           ds 1            ; Offsets in events.
event_out:          ds 1
event:              ds 1            ; The buttons of the last one.
cursor_on:          ds 1
cursor_x:           ds 1            ; In tiles.
cursor_y:           ds 1
cursor_drawn:       ds 1            ; It is on the screen, at:
cursor_old:         ds 2            ; Address in SHADOW.

ticks:              ds 2            ; Steps of the water since the start of the level.
water_on:           ds 1
water_left:         ds 2            ; Units that have not come out of the source yet.
water_text:         ds 1            ; As it is on the screen, in tens of units.
digs_text:          ds 1
spare:              ds 2            ; Units that can be lost.
acted:              ds 2            ; The step at which the player has last changed something, for the tests.
digs_left:          ds 1
digs_made:          ds 1
par:                ds 1
buckets_left:       ds 1            ; How many are not full.
switches_left:      ds 1
bucket_count:       ds 1
source_count:       ds 1
sources:            ds 4 * 3        ; Address in WATER, and 1 if it is the right half of the byte.
sinks_end:          ds 2
opened:             ds 1            ; The water has been on.
plan_count:         ds 1            ; Tiles that were dug before that.
lava_phase:         ds 1
hint:               ds 2            ; Text of the level.
message:            ds 2            ; What is on the screen.
level:              ds 1
result:             ds 1            ; See RESULT_*.
level_choice:       ds 1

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

events:             ds EVENTS * 4
buckets:            ds 8 * 12       ; See B_*.
plan:               ds 2 * 50       ; Column and row.

if $ > VARS_LIMIT
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $
pair_bits:                          ; Bits in AWAKE.  Aligned, and in the first page.
    db $80, $40, $20, $10, $08, $04, $02, $01

include "../library/count_down.asm"

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, with the cursor above it, and
; then reads the controller and runs the sound.  Nothing else touches the VRAM.  The cursor
; does not depend on the speed of the water, because all of it happens here.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (frame_ready)
    or a
    jr z, _listed
    ; Each entry is an address in the VRAM, and 2 bytes for each of 2 rows.
    ld (sp_save), sp
    ld sp, (list_start)
_block:
    pop hl
    bit 7, h
    jr z, _list_end
    rept 3
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    set 5, l
    pop de
    ld (hl), d
    dec l
    ld (hl), e
    pop hl
    endm
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    set 5, l
    pop de
    ld (hl), d
    dec l
    ld (hl), e
    jp _block
_list_end:
    ld sp, (sp_save)
    xor a
    ld (frame_ready), a
_listed:
    call show_cursor
    ; The picture starts from the last address that was accessed.
    ld a, (VRAM)
    ld hl, frame_count
    inc (hl)
    call read_input
    call move_cursor
    call sound_tick
    pop hl
    pop de
    pop bc
    pop af
    retn

; Remove the cursor from where it was, and draw it where it is now.
show_cursor:
    ld hl, cursor_drawn
    ld a, (hl)
    ld (hl), 0
    ld hl, (cursor_old)
    ld c, 0
    or a
    call nz, _tile
    ld a, (cursor_on)
    or a
    ret z
    ld (cursor_drawn), a
    ld hl, (cursor_x)               ; SHADOW + row * 256 + column
    ld a, h
    or SHADOW / 256
    ld h, a
    ld (cursor_old), hl
    ld a, (frame_count)
    and $18
    ld c, $FF                       ; All of it is inverted for a moment, and then a frame.
    jr z, _tile
    ld c, $81
    call _tile
    ; The first and the last row.
    ld d, $7E
    ld a, l
    sub 32
    ld l, a
    call _row
    and $1F
    ld l, a
_row:
    ld a, (hl)
    xor d
    ld (hl), a
    ld a, l
    ret

; Show the tile at HL in SHADOW with its water, inverted by C.  Returns with HL below it in the VRAM.
_tile:
    ; The address in SHOWN: row * 64 + column / 2.
    ld a, h
    rrca
    rrca
    ld e, a
    and 7
    or SHOWN / 256
    ld d, a
    ld a, l
    rra
    xor e
    and $3F
    xor e
    ld e, a
    ld b, 4
_cells:
    push bc
    ; The left or right half of the byte, with every cell 2 pixels wide.
    ld a, (de)
    push hl
    bit 0, l
    ld h, EXPAND / 256
    jr z, _half
    inc h
_half:
    ld l, a
    ld b, (hl)
    pop hl
    ld a, e
    add a, 16
    ld e, a
    call _line
    call _line
    pop bc
    djnz _cells
    set 7, h
    ret
_line:
    res 7, h
    ld a, (hl)
    or b
    xor c
    set 7, h
    ld (hl), a
    res 7, h
    ld a, l
    add a, 32
    ld l, a
    ret

; Move the cursor, and add what the player does to the events.
move_cursor:
    ld a, (cursor_on)
    or a
    ld c, 0                         ; C = 1: it has moved.
    jr z, _stays
    ld hl, repeat_time
    ld a, (input_state)
    and 1 << BTN_LEFT | 1 << BTN_RIGHT | 1 << BTN_UP | 1 << BTN_DOWN
    jr z, _stays
    ld b, a
    ld a, (input_pressed)
    and b
    ld a, 9                         ; Frames until it goes on,
    jr nz, _go
    dec (hl)
    jr nz, _stays
    ld a, 3                         ; and then for every tile.
_go:
    ld (hl), a
    inc c
    ld hl, cursor_x
    ld a, (hl)
    bit BTN_LEFT, b
    jr z, _right
    dec a
_right:
    bit BTN_RIGHT, b
    jr z, _column
    inc a
_column:
    or a
    jr z, _up
    cp TILE_COLUMNS - 1
    jr nc, _up
    ld (hl), a
_up:
    inc hl
    ld a, (hl)
    bit BTN_UP, b
    jr z, _down
    dec a
_down:
    bit BTN_DOWN, b
    jr z, _row
    inc a
_row:
    or a
    jr z, _stays
    cp TILE_ROWS - 1
    jr nc, _stays
    ld (hl), a
_stays:
    ld a, (input_pressed)
    or a
    jr nz, _add
    ; Going on with A held digs as well.
    dec c
    ret nz
    ld b, a
    ld a, (input_state)
    and 1 << BTN_A
    ret z
    ld a, b
_add:
    ld b, a
    ld hl, event_in
    ld a, (hl)
    ld e, a
    add a, 4
    and EVENTS * 4 - 1
    inc hl
    cp (hl)
    ret z                           ; There is no room.
    dec hl
    ld d, 0
    push hl
    ld hl, events
    add hl, de
    ld (hl), b
    inc hl
    ld de, (cursor_x)
    ld (hl), e
    inc hl
    ld (hl), d
    pop hl
    ld (hl), a
    ret

; Take the next event: its buttons in A and the variable event, its column in E, and its row
; in D.  Z is set if there is none.
take_event:
    ld hl, event_in
    ld a, (hl)
    inc hl
    cp (hl)
    ret z
    ld a, (hl)
    ld e, a
    ld d, 0
    push hl
    ld hl, events
    add hl, de
    ld b, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    pop hl
    add a, 4
    and EVENTS * 4 - 1
    ld (hl), a
    ld a, b
    ld (event), a
    cp $FF                          ; Never: this clears Z.
    ret

; Wait for an event from one of the buttons in C, and for nothing else.  A = its buttons.
wait_event:
    push bc
    call present
    call take_event
    pop bc
    jr z, wait_event
    and c
    jr z, wait_event
    ret

; --- Changes of the picture --------------------------------------------------

; Show what has changed in SHADOW, and wait until the list is on its way.
present:
    call wait_list
    call build_list
    ld a, (unfinished)
    or a
    jr nz, present
; Wait until the last list is on the screen.
wait_list:
    ld a, (frame_ready)
    or a
    jr nz, wait_list
    ret

; Wait B frames.
wait_frames:
    push bc
    call present
    ld hl, frame_count
    ld a, (hl)
_same:
    cp (hl)
    jr z, _same
    pop bc
    djnz wait_frames
    ret

; Write a byte of the field to the list: 2 rows of 2 bytes.  A = its water, and L = the low byte of
; its address.  select_row must have prepared the other registers.  Changes AF and the alternate
; registers, except for D'.
entry macro
    ex af, af'
    ld a, l
    and 15
    add a, a
    exx
    or ixh
    ld e, a
    ex af, af'
    ld h, EXPAND / 256
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ; The second row first, because the list is read in the other direction.
    set 5, e
    ld a, (de)
    or c
    ld l, a
    inc e
    ld a, (de)
    or b
    ld h, a
    push hl
    res 5, e
    ld a, (de)
    or b
    ld h, a
    dec e
    ld a, (de)
    or c
    ld l, a
    push hl
    set 7, d
    push de
    res 7, d
    exx
    endm

; Collect everything that has changed in the list: first the water where MOVED is set, by comparing WATER
; and SHOWN, and then where SHADOW is different, which is marked in VIEW.  If the list is full,
; unfinished is set, and the next call goes on.
;
; The list is written with the stack pointer, from its end towards its start, so the interrupt
; handler sees the last entry first.  This is why the water has to come before the rest: of two
; entries for the same place, the second one is at least as new.  An interrupt can
; come at any time, and uses the free space below it as its stack.
build_list:
    ld (sp_save), sp
    ld sp, LIST_END
    xor a
    ld (unfinished), a
    ld hl, MOVED
_row:
    ld a, (hl)
    or a
    jp nz, _busy
_next:
    inc l
    jp p, _row                      ; 128 rows.  There is nothing in the last ones.
    xor a
    ld hl, touched
    or (hl)
    jr z, _finish
    ld hl, VIEW
_view_row:
    ld a, (hl)
    or a
    jr nz, _view
_view_next:
    inc l
    jr nz, _view_row
    xor a
    ld (touched), a
_finish:
    ; The interrupt handler writes 4 entries at a time, so repeat the last one.
    ld hl, 0
    add hl, sp
    ld a, l
    and 7
    jr z, _even
    pop hl
    pop de
    pop bc
    push bc
    push de
    push hl
    push bc
    push de
    push hl
    jr _finish
_even:
    ld (list_start), sp
    ld sp, (sp_save)
    ld a, 1
    ld (frame_ready), a
    ret
_full:
    ld a, 1
    ld (unfinished), a
    jr _finish

_view:
    ld (row_save), hl
    ld iyl, a
    call check_room
    jr nc, _full
    ld hl, (row_save)
    ld (hl), 0
    ld a, l
    and $7F
    call select_row
_view_pair:
    ld a, iyl
    add a, a
    ld iyl, a
    jr nc, _view_skip
    call _view_byte
    call _view_byte
    jr _view_pair
_view_skip:
    or a
    jr z, _view_end
    inc l
    inc l
    inc e
    inc e
    jr _view_pair
_view_end:
    ld hl, (row_save)
    jr _view_next
_view_byte:
    ld a, (de)
    pop bc                          ; The return address is in the way.
    entry
    inc l
    inc e
    push bc
    ret

_busy:
    ld (row_save), hl
    ld c, a
    call check_room
    jr nc, _full
    ld hl, (row_save)
    ld (hl), 0
    ld a, l
    ld iyl, c
    call select_row
    ld c, iyl
_pair:
    sla c
    jr nc, _skip
    ld a, (hl)
    ex de, hl
    cp (hl)
    jr nz, _left_byte
_left_done:
    inc l
    inc e
    ld a, (de)
    cp (hl)
    jr nz, _right_byte
_right_done:
    ex de, hl
    inc l
    inc e
    jp _pair
_skip:
    jr z, _row_end
    inc l
    inc l
    inc e
    inc e
    jp _pair
_left_byte:
    ld (hl), a                      ; HL is the address in SHOWN now.
    entry
    jp _left_done
_right_byte:
    ld (hl), a
    entry
    jp _right_done
_row_end:
    ld hl, (row_save)
    jp _next

; Carry is set if there is enough space for one more row in the list.
check_room:
    ld hl, -(LIST + LIST_ROOM) & $FFFF
    add hl, sp
    ret

; Prepare the registers for row A: HL = its address in WATER, DE = the one in SHOWN, and for the
; entries, D' = high byte and IXH = low byte of the address in SHADOW.
select_row:
    ld c, a
    rrca
    rrca
    ld b, a
    and $C0
    ld ixh, a
    ld a, b
    and $1F
    or SHADOW / 256
    exx
    ld d, a
    exx
    ld a, c
    rlca
    rlca
    rlca
    rlca
    ld b, a
    and $F0
    ld l, a
    ld e, a
    ld a, b
    and 7
    or WATER / 256
    ld h, a
    add a, (SHOWN - WATER) / 256
    ld d, a
    ret

; --- Changes of the picture --------------------------------------------------

; Mark the whole picture as changed.
touch_all:
    ld hl, VIEW
_row:
    ld (hl), $FF
    inc l
    jr nz, _row
    ld a, 1
    ld (touched), a
    ret

; Mark B rows of cells, from the address HL in SHADOW on, as changed.  This is a pair of bytes
; in WATER, or 4 in SHADOW.  Keeps HL and DE.
touch:
    push hl
    push de
    ; The row is bits 12-6 of the address, and the pair is bits 4-2.
    ld a, l
    rra
    rra
    and 7
    or pair_bits & 255
    ld e, a
    ld d, pair_bits / 256
    ld a, (de)
    ld c, a
    add hl, hl
    add hl, hl
    ld a, h
    or $80                          ; VIEW is the upper half of its page.
    ld l, a
    ld h, VIEW / 256
_row:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    djnz _row
    ld a, 1
    ld (touched), a
    pop de
    pop hl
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
    ; Everything from MAP on is empty at first, except for the variables and the records.
    ld hl, MAP
    ld de, MAP + 1
    ld bc, VARS - MAP - 1
    ld (hl), 0
    ldir
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, RECORDS - SHADOW - 1
    ld (hl), 0
    ldir
    ld hl, SHOWN
    ld de, SHOWN + 1
    ld bc, $7FF
    ld (hl), 0
    ldir
    ; Tables: every bit twice, and bits in reverse.
    ld hl, EXPAND
_expand:
    ld a, l
    call _twice
    ld (hl), d
    inc h
    call _twice
    ld (hl), d
    dec h
    ld b, 8
    ld a, l
_reverse:
    rra
    rl c
    djnz _reverse
    ld b, h
    ld h, REVERSED / 256
    ld (hl), c
    ld h, b
    inc l
    jr nz, _expand
    call touch_all
    call check_records
    jp title
_twice:
    ld b, 4
_bit:
    rra
    rr d
    sra d
    djnz _bit
    ret

include "../library/read_input.asm"
include "water.asm"
include "game.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CODE_LIMIT
    .error "Too much code"
endif

end
