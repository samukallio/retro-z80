; ============================================================================
;   NEGATIVE for the Retro-Z80: a fight between day and night about the picture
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

BUTTONS_GO:         equ $50         ; Mask: A and Start.

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; GROUND is the arena: 1 for every pixel that is white.  Day can be where it is white, and night
; where it is black.  The picture is composed in SHADOW, a copy of the VRAM in RAM: the same as
; GROUND, and everything that moves.  The status line is only in SHADOW, and the same rows of
; GROUND are used for the shots.
;
; SHIFTED has the figures of the players, shifted by 0 to 7 pixels.  POPS has the number of bits that are set in every byte.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $2500
SHIFTED:            equ $2500       ; FIGURES * 8 * FIGURE_SIZE bytes
POPS:               equ $3200       ; 256 bytes, aligned.
LIST_END:           equ $3C00
LIST:               equ LIST_END - LIST_GROUPS * 6
DIRTY:              equ $3C00
VARS:               equ $3D00
VARS_LIMIT:         equ $3F80       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
GROUND:             equ $6000       ; 8K
SHOTS:              equ $6000       ; In the first 8 rows of GROUND.
VRAM:               equ $C000

; The arena is the same for both players, when it is turned by 180 degrees and inverted:
; row B and column C become 265 - B and 255 - C.
ARENA_TOP:          equ 10          ; First row below the status line and the line under it.
ARENA_ROWS:         equ 256 - ARENA_TOP
MIDDLE:             equ ARENA_TOP + ARENA_ROWS / 2

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 44          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

LATE_FRAMES:        equ 100

; --- Objects -----------------------------------------------------------------

; Players.  Positions and speeds are in units of 1/256 pixel, low byte first.  The body reaches
; 3 pixels to both sides, and 5 pixels up and down.  Night falls up: P_VY is the speed towards
; the feet, and P_DOWN is the direction of the feet.
P_X:                equ 0
P_Y:                equ 2
P_VX:               equ 4           ; Per frame.
P_VY:               equ 6
P_HEALTH:           equ 8
P_LEFT:             equ 9           ; 1 = looks to the left.
P_AIM:              equ 10          ; Direction, see aim_steps.
P_GROUNDED:         equ 11
P_REST:             equ 12          ; Frames since the last shot, up to 255.
P_DEAD:             equ 13          ; Frames until it is back, 0 = alive.
P_SAFE:             equ 14          ; Frames in which it cannot be hit.
P_BULB:             equ 15          ; The next shot is a flash.
P_STEP:             equ 16          ; Counts frames while it walks.
P_INPUT:            equ 17
P_PRESSED:          equ 18
P_NUMBER:           equ 19          ; 0 = day, 1 = night.
P_SPACE:            equ 20          ; What it can move through: $FF = white, 0 = black.
P_DOWN:             equ 21          ; 1 or -1
; The computer as a player.
P_CPU:              equ 22          ; Level, 0 = controller.
P_WALK:             equ 23          ; Buttons to walk.
P_WALK_TIME:        equ 24
P_PROBE:            equ 25          ; Direction that is examined next,
P_BEST:             equ 26          ; the best one so far,
P_SCORE:            equ 27          ; and its points.
P_TARGET:           equ 28          ; The best one of the last round.
P_LAST_X:           equ 29
P_STUCK:            equ 30          ; Frames without moving.
P_WANT:             equ 31          ; Buttons for the direction of what it wants to reach.
P_SIZE:             equ 32

; Shots, and dust.  Speeds are per step, and there are two per frame.
S_TYPE:             equ 0           ; See T_*, 0 = free.
S_X:                equ 1
S_Y:                equ 3
S_VX:               equ 5
S_VY:               equ 7
S_TIMER:            equ 9           ; Only for dust.
S_SPACE:            equ 10          ; P_SPACE of its owner.
S_SIZE:             equ 12
SHOT_COUNT:         equ 21

; Grey discs where something was hit.
F_SIZE:             equ 0           ; Size of the circle + 1, 0 = free.
F_Y:                equ 1
F_X:                equ 2
F_STRUCT:           equ 3
FLASH_COUNT:        equ 8

RECT_COUNT:         equ 40

; --- Variables ---------------------------------------------------------------

org VARS

player1:            ds P_SIZE
player2:            ds P_SIZE
flashes:            ds F_STRUCT * FLASH_COUNT

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
late:               ds 1            ; Frames that do not wait, see present.
list_blocks:        ds 1
list_next:          ds 1            ; Row from which build_list goes on.
sp_save:            ds 2

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
text_xor:           ds 1
blink:              ds 1            ; Counts frames.
rects_next:         ds 2            ; Areas that sprites cover: row, byte column, rows, columns.
rects:              ds RECT_COUNT * 4
space:              ds 1            ; P_SPACE of the player for which the ground is examined.
disc_grey:          ds 1            ; 0 = paint the ground, 1 = draw a grey disc.
blasted:            ds 1            ; Something has exploded in this frame.
span_column:        ds 1            ; First byte of a span,
span_bytes:         ds 1            ; number of bytes, less 1,
span_masks:         ds 2            ; and the pixels of the last and the first one.
gain:               ds 2            ; Pixels that were painted.
white:              ds 2            ; White pixels in the arena.
bar_shown:          ds 64           ; Status line: characters, and what is behind them.
bar:                ds 64           ; What it should be.
bar_edge:           ds 1            ; Column where the white part ends.
time_left:          ds 2            ; Seconds, and frames until the next one.
bulb:               ds 1            ; 1 = there is a flashbulb in the arena.
bulb_time:          ds 2            ; Frames until the next one.
bulb_y:             ds 1
bulb_x:             ds 1
choices:                            ; In the menu.
rival:              ds 1            ; 0 = player 2, or the level of the computer.
length:             ds 1            ; 0 to 2 = 1 to 3 minutes.
menu_row:           ds 1
idle:               ds 2            ; Frames without a button in the menu.

cpu_count:          ds 1            ; For probe.
cpu_points:         ds 1

; Sound.
demo:               ds 1            ; The computer plays against itself, without sound.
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

    ds 8 - $                        ; These tables are aligned, and in the first page.
bits:
    db $01, $02, $04, $08, $10, $20, $40, $80
left_masks:                         ; This pixel, and all to the right.
    db $FF, $FE, $FC, $F8, $F0, $E0, $C0, $80
right_masks:                        ; ... and all to the left.
    db $01, $03, $07, $0F, $1F, $3F, $7F, $FF
body_masks:                         ; 7 pixels, for every position in a byte.
    dw $007F, $00FE, $01FC, $03F8, $07F0, $0FE0, $1FC0, $3F80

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
    ld a, (VRAM)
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
    ld hl, rects
    ld (rects_next), hl
    ; Count the bits of every byte.
    ld hl, POPS
_byte:
    ld a, l
    ld c, 0
_bit:
    srl a
    jr nc, _zero
    inc c
_zero:
    or a                            ; NZ while there are more.
    jr nz, _bit
    ld (hl), c
    inc l
    jr nz, _byte
    call shift_figures
    ld a, 2                         ; Normal
    ld (rival), a
    dec a
    ld (length), a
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
    ld hl, blink
    inc (hl)
    ld hl, late
    ld a, (hl)
    or a
    jr z, wait_shown
    dec (hl)
    ret

; Wait until the interrupt has shown the last frame.  If it comes just before the halt, this
; takes one frame longer, but there are only a few cycles for that.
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
    ld b, 32
_scan:
    xor a
    rept 8
    cp (hl)
    call nz, list_row
    inc l
    endm
    djnz _scan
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
    srl c
    jr nc, _skip
_copy:
    ld a, l
    ld (de), a
    inc de
    ld a, h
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
    jr z, _full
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

; Print character A at row B, byte column C, and go to the next column.  Keeps DE and HL.
; Text is only in SHADOW, so restore_area removes it.
print_char:
    push hl
    push de
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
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

; --- Ground ------------------------------------------------------------------

; Draw the ground again, without anything in front of it: D rows from row B on, in E byte
; columns from C on.  Keeps everything except for AF and HL.
restore_area:
    push ix
    push bc
    push de
    call shadow_address
    ld ixh, d
    ld ixl, e
    ld a, 32
    sub e
    ld c, a                         ; From the end of a row to the next one.
    ld d, h
    ld e, l
    set 5, h
_row:
    ld a, c
    ld b, 0
    ld c, ixl
    ldir
    ld c, a
    dec hl                          ; The last byte may be the last one of a page.
    dec de
    inc a
    add a, l
    ld l, a
    ld e, a
    jr nc, _same_page
    inc h
    inc d
_same_page:
    dec ixh
    jp nz, _row
    pop de
    pop bc
    pop ix
    ret

; NZ if a shot or a player with this (space) cannot be at row B, column C.  Keeps BC and DE.
solid:
    ld a, b
    cp ARENA_TOP
    jr c, _outside
    push de
    rrca
    rrca
    rrca
    ld e, a
    and $1F
    or GROUND / 256
    ld d, a
    ld a, e
    and $E0
    ld e, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    or e
    ld e, a
    ld a, c
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld a, (de)
    ld e, a
    ld a, (space)
    xor e
    and (hl)
    pop de
    ret
_outside:
    or $FF
    ret

; Z if a player with this (space) has room at row B, column C.  Keeps BC and DE.
body_fits:
    ; One pixel at every edge of the arena stays free, for the outline.
    ld a, b
    sub ARENA_TOP + 6
    cp 250 - ARENA_TOP - 6
    jr nc, _blocked
    ld a, c
    sub 4
    cp 248
    jr nc, _blocked
    push bc
    push de
    ld a, b
    sub 5
    ld b, a
    dec c
    dec c
    dec c
    ld a, c
    and 7
    add a, a
    add a, body_masks
    ld l, a
    ld h, 0
    ld e, (hl)
    inc l
    ld d, (hl)
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    set 5, h
    ld a, (space)
    ld c, a
    ld b, 11
_row:
    ld a, (hl)
    xor c
    and e
    jr nz, _done
    inc hl
    ld a, (hl)
    xor c
    and d
    jr nz, _done
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    xor a
_done:
    pop de
    pop bc
    ret
_blocked:
    or $FF
    ret

; HL = data of circle A: the radius, and half of the width of the rows, from the top to the
; centre.
circle_data:
    add a, a
    ld hl, circles
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Area around circle A at row B, column C, for restore_area.
circle_area:
    call circle_data
    ld l, (hl)
    ld a, b
    add a, l
    jr nc, _bottom
    ld a, 255
_bottom:
    ld d, a
    ld a, b
    sub l
    jr c, _top
    cp ARENA_TOP
    jr nc, _in_arena
_top:
    ld a, ARENA_TOP
_in_arena:
    ld b, a
    ld a, d
    sub b
    inc a
    ld d, a
    ld a, c
    add a, l
    jr nc, _right
    ld a, 255
_right:
    rrca
    rrca
    rrca
    and $1F
    ld e, a
    ld a, c
    sub l
    jr nc, _left
    xor a
_left:
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld a, e
    sub c
    inc a
    ld e, a
    ret

; Paint circle A around row B, column C of GROUND with (space), and count the pixels.  Keeps BC,
; IX and IY.
paint:
    ld hl, 0
    ld (gain), hl
    ld l, h
    call disc
    jr add_gain

; Show circle A at row B, column C of the ground.  Keeps BC.
show_circle:
    push bc
    call circle_area
    call restore_area
    call mark_area
    pop bc
    ret

; Count the painted pixels.  Keeps BC.
add_gain:
    ld de, (gain)
    ld hl, (white)
    ld a, (space)
    or a
    jr z, _less
    add hl, de
    add hl, de
_less:
    or a
    sbc hl, de
    ld (white), hl
    ret

; Make room for the body of a player with this (space) at row B, column C.  Keeps BC.
paint_body:
    push bc
    push ix
    ld hl, 0
    ld (gain), hl
    ld e, 3
    call span
    ld ixl, 0
    ld d, 11
    ld a, b
    sub 5
_row:
    push af
    push bc
    push de
    call paint_row
    pop de
    pop bc
    pop af
    inc a
    dec d
    jr nz, _row
    push af
    ld a, ixl
    ld (gain), a
    pop af
    sub 11
    ld b, a
    ld a, c
    sub 3
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld de, 11 * 256 + 2
    call restore_area
    call mark_area
    call add_gain
    pop ix
    pop bc
    ret

; Draw circle A in grey, in SHADOW only.
grey_disc:
    ld l, 1
disc:
    ld h, a
    ld a, l
    ld (disc_grey), a
    ld a, h
    push ix
    call circle_data
    ld d, (hl)                      ; Distance from the centre.
_rows:
    ; Two rows at a time, which cover the same columns.
    inc hl
    ld e, (hl)
    push hl
    call span
    ld ixl, 0                       ; Counts the pixels that change.
    ld a, b
    sub d
    jr c, _below
    cp ARENA_TOP
    call nc, _row
_below:
    ld a, d
    or a
    jr z, _last
    add a, b
    jr c, _hidden
    cp ARENA_TOP
    call nc, _row
_hidden:
    call _add
    pop hl
    dec d
    jr _rows
_last:
    call _add
    pop hl
    pop ix
    ret
_add:
    ld a, ixl
    ld hl, (gain)
    call add_hl_a
    ld (gain), hl
    ret
_row:
    push bc
    push de
    ld e, a
    ld a, (disc_grey)
    or a
    ld a, e
    jr nz, _grey
    call paint_row
    jr _row_done
_grey:
    call grey_row
_row_done:
    pop de
    pop bc
    ret

; Prepare the bytes for the pixels up to a distance of E from column C.  Keeps BC and DE.
span:
    ld a, c
    sub e
    jr nc, _left
    xor a
_left:
    ld l, a
    and 7
    add a, left_masks
    ld h, a
    ld a, l
    rrca
    rrca
    rrca
    and $1F
    ld (span_column), a
    ld l, h
    ld h, 0
    ld h, (hl)                      ; Mask of the first byte.
    ld l, a
    ld a, c
    add a, e
    jr nc, _right
    ld a, 255
_right:
    push de
    ld e, a
    rrca
    rrca
    rrca
    and $1F
    sub l
    ld (span_bytes), a
    ld d, a
    ld a, e
    and 7
    add a, right_masks
    ld e, a
    ld a, d
    ld d, 0
    or a
    ld a, (de)
    ld l, a
    pop de
    jr nz, _several
    and h
    ld h, a
_several:
    ld (span_masks), hl
    ret

; Paint the span in row A of GROUND with (space), and add the pixels that change to IXL.
; Changes everything except for IX and IY.
paint_row:
    ld l, a
    rrca
    rrca
    rrca
    and $1F
    or GROUND / 256
    ld h, a
    ld a, l
    rrca
    rrca
    rrca
    and $E0
    ld l, a
    ld a, (span_column)
    or l
    ld l, a
    ld a, (space)
    ld c, a
    ld d, POPS / 256
    ld a, (span_masks + 1)
    call _byte
    ld a, (span_bytes)
    or a
    ret z
    ld b, a
    jr _next
_full:
    ld a, (hl)
    xor c
    jr z, _next                     ; Nothing changes.
    ld (hl), c
    ld e, a
    ld a, (de)
    add a, ixl
    ld ixl, a
_next:
    inc l
    djnz _full
    ld a, (span_masks)
_byte:
    ; The pixels in A get the colour in C.
    ld e, a
    ld a, (hl)
    xor c
    and e
    ret z
    ld e, a
    xor (hl)
    ld (hl), a
    ld a, (de)
    add a, ixl
    ld ixl, a
    ret

; Draw the span in row A of SHADOW in grey.  Changes everything except for IX and IY.
grey_row:
    ld c, $55
    bit 0, a
    jr z, _even
    ld c, $AA
_even:
    ld l, a
    rrca
    rrca
    rrca
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    rrca
    rrca
    rrca
    and $E0
    ld l, a
    ld a, (span_column)
    or l
    ld l, a
    ld de, (span_masks)
    ld a, (hl)
    xor c
    and d
    xor (hl)
    ld (hl), a
    ld a, (span_bytes)
    or a
    ret z
    ld b, a
    jr _next
_full:
    ld (hl), c
_next:
    inc l
    djnz _full
    ld a, (hl)
    xor c
    and e
    xor (hl)
    ld (hl), a
    ret

; --- Sprites -----------------------------------------------------------------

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
erase_sprites:
    ld hl, (rects_next)
_rect:
    ld de, rects
    or a
    sbc hl, de
    add hl, de
    jr z, _done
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
    call mark_area
    pop hl
    jr _rect
_done:
    ld (rects_next), hl
    ret

; Invert the pixels of the shape at HL, up to 8 pixels wide, with its upper left corner at row
; B, column C: number of rows, and one byte for each.  So it is visible in front of everything.
; Changes everything except for IX and IY.
draw_small:
    ld d, (hl)
    inc hl
    push hl
    ld a, c
    and 7
    push af
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    pop af
    push af
    ld e, 1
    cp 1
    jr c, _one                      ; Exactly one byte.
    inc e
_one:
    call cover
    call shadow_address
    pop af
    ld c, a                         ; Shift.
    ld b, d
    pop de
_row:
    push bc
    push hl
    ld a, (de)
    ld l, a
    ld h, 0
    ld a, c
    or a
    jr z, _shifted
    ld b, a
_shift:
    add hl, hl
    djnz _shift
_shifted:
    ld b, h
    ld c, l
    pop hl
    ld a, (hl)
    xor c
    ld (hl), a
    ld a, b
    or a
    jr z, _narrow
    inc hl
    xor (hl)
    ld (hl), a
    dec hl
_narrow:
    ld bc, 32
    add hl, bc
    pop bc
    inc de
    djnz _row
    ret

; Figures have FIGURE_ROWS rows with the pixels that are covered, and those of the body, 2 bytes
; each.  Day is black with a white outline.  Night is white with a black outline, and upside down.
FIGURE_ROWS:        equ 13
FIGURE_SIZE:        equ FIGURE_ROWS * 4
FIGURES:            equ 8           ; 2 directions with 4 phases.

; Fill SHIFTED.
shift_figures:
    ld hl, gfx_figures
    ld de, SHIFTED
    ld c, FIGURES
_figure:
    push bc
    ld bc, FIGURE_SIZE
    ldir
    push hl
    ld hl, -FIGURE_SIZE             ; The next ones are made from the one before.
    add hl, de
    ld b, 7 * FIGURE_ROWS * 2
_word:
    ld a, (hl)
    inc hl
    add a, a
    ld (de), a
    inc de
    ld a, (hl)
    inc hl
    rla
    ld (de), a
    inc de
    djnz _word
    pop hl
    pop bc
    dec c
    jr nz, _figure
    ret

; Draw figure A with its upper left corner at row B, column C.  (space) says for which player.
draw_figure:
    add a, a                        ; * 8, and the shift
    add a, a
    add a, a
    ld l, a
    ld a, c
    and 7
    or l
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    add hl, hl
    add hl, de
    add hl, hl
    add hl, hl
    add hl, de
    add hl, hl
    add hl, hl                      ; * FIGURE_SIZE
    ld de, SHIFTED
    add hl, de
    push hl
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld de, FIGURE_ROWS * 256 + 2
    call cover
    call shadow_address
    pop de
    ld a, (space)
    or a
    jr z, _night
    ld b, FIGURE_ROWS
_row:
    ld a, (de)                      ; Covered
    inc de
    or (hl)
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    or (hl)
    ld c, a
    dec l
    ld a, (de)                      ; Body
    inc de
    xor (hl)
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    xor c
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _row
    ret
_night:
    ; From the last row to the first, and from the end of the row to its start.
    ld bc, FIGURE_SIZE - 1
    ex de, hl
    add hl, bc
    ex de, hl
    inc l
    ld b, FIGURE_ROWS
_row2:
    push bc
    ld a, (de)                      ; Body
    dec de
    ld b, a
    ld a, (de)
    dec de
    ld c, a
    ld a, (de)                      ; Covered
    dec de
    cpl
    and (hl)
    or b
    ld (hl), a
    dec l
    ld a, (de)
    dec de
    cpl
    and (hl)
    or c
    ld (hl), a
    ld bc, 33
    add hl, bc
    pop bc
    djnz _row2
    ret

; --- Helpers -----------------------------------------------------------------

; Add DE to the word at HL.  Keeps BC and DE.
add_word:
    ld a, (hl)
    add a, e
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, d
    ld (hl), a
    ret

; HL = IX + A
ix_plus_a:
    push ix
    pop hl
    jp add_hl_a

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

include "../library/random.asm"
include "game.asm"
include "cpu.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
