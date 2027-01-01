; ============================================================================
;   BURROW for the Retro-Z80: two worms in an arena that can be dug away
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

BUTTONS_AB:         equ $30         ; Masks: A and B,
BUTTONS_GO:         equ $50         ; A and Start,
BUTTONS_SHIFT:      equ $C0         ; Start and Select,
BUTTONS_DIG:        equ $50         ; Start and A,
BUTTONS_ROPE:       equ $60         ; Start and B,
BUTTONS_UP_DOWN:    equ $0C
BUTTONS_LEFT_RIGHT: equ $03

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; GROUND has a 1 for every pixel that is solid.  The picture is composed in SHADOW, a copy of
; the VRAM in RAM: the ground with a pattern, see restore_area, and everything that moves.
; The status line is only in SHADOW, and the same rows of GROUND are used for the shots.
;
; CELLS has one byte for every 8 x 8 pixels, with what the ground consists of: see KIND_*.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $2400
BOT_QUEUE:          equ $2400       ; 1K, aligned: see bot.asm.
BOT_MAP:            equ $2800       ; 1K, and CELLS has to follow.
CELLS:              equ $2C00       ; 1K, aligned.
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

ARENA_TOP:          equ 8           ; First row below the status line.

; Offsets in cell_patterns and cell_keeps.
KIND_DIRT:          equ 0
KIND_ROCK:          equ 8
KIND_TOP:           equ 16          ; The borders.
KIND_BOTTOM:        equ 24
KIND_LEFT:          equ 32
KIND_RIGHT:         equ 40

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 44          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

LATE_FRAMES:        equ 100

; --- Objects -----------------------------------------------------------------

; Worms.  Positions and speeds are in units of 1/256 pixel, low byte first.  The body reaches
; from 2 pixels left to 2 pixels right, and from 3 pixels above to 4 pixels below the position.
W_X:                equ 0
W_Y:                equ 2
W_VX:               equ 4           ; Per frame.
W_VY:               equ 6
W_HEALTH:           equ 8
W_LEFT:             equ 9           ; 1 = looks to the left.
W_AIM:              equ 10          ; 0 = up, 16 = horizontal, 32 = down.
W_GROUNDED:         equ 11
W_WEAPON:           equ 12
W_COOL:             equ 13          ; Frames until it can shoot or dig again.
W_AMMO:             equ 14          ; For every weapon.
W_RELOAD:           equ 17          ; Frames until the ammunition is back, for every weapon.
W_KILLS:            equ 20
W_DEAD:             equ 21          ; Frames until it is back, 0 = alive.
W_ROPE:             equ 22          ; See ROPE_*.
W_RX:               equ 23          ; Position and speed of its end.
W_RY:               equ 25
W_RVX:              equ 27
W_RVY:              equ 29
W_SHIFT:            equ 31          ; Start is held.
W_CHORD:            equ 32          ; ... and was used together with A or B.
W_STEP:             equ 33          ; Counts frames while it walks.
W_INPUT:            equ 34
W_PRESSED:          equ 35
W_NUMBER:           equ 36          ; 0 or 1.
W_SIZE:             equ 37

ROPE_NONE:          equ 0
ROPE_FLIES:         equ 1
ROPE_HOLDS:         equ 2

; Shots, and everything else that flies.  Speeds are per step, and there are two per frame.
S_TYPE:             equ 0           ; See T_*, 0 = free.
S_X:                equ 1
S_Y:                equ 3
S_VX:               equ 5
S_VY:               equ 7
S_TIMER:            equ 9
S_OWNER:            equ 10
S_AGE:              equ 11
S_SIZE:             equ 12
SHOT_COUNT:         equ 21

; Flashes of explosions.
F_SIZE:             equ 0           ; Size of the circle + 1, 0 = free.
F_PHASE:            equ 1
F_Y:                equ 2
F_X:                equ 3
FLASH_COUNT:        equ 4

RECT_COUNT:         equ 56

; --- Variables ---------------------------------------------------------------

org VARS

worm1:              ds W_SIZE
worm2:              ds W_SIZE
flashes:            ds 4 * FLASH_COUNT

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
text_xor:           ds 1
blink:              ds 1            ; Counts frames.
rects_next:         ds 2            ; Areas that sprites cover: row, byte column, rows, columns.
rects:              ds RECT_COUNT * 4
rope_x:             ds 2            ; For draw_rope.
rope_y:             ds 2
rope_dx:            ds 2
rope_dy:            ds 2
disc_mode:          ds 1            ; 0 = dig, 1 = draw a white disc.
bar_shown:          ds 32           ; Text in the status line.
bar:                ds 32           ; What it should be.
goal:               ds 1            ; Kills to win.
goal_choice:        ds 1
two_players:        ds 1            ; 0 = the computer plays worm 2.
menu_line:          ds 1            ; 0 = number of players, 1 = goal.

; Computer player, see bot.asm.
bot_buttons:        ds 1            ; What it presses in this frame,
bot_held:           ds 1            ; and in the last one.
bot_time:           ds 1            ; Counts frames.
bot_wait:           ds 1            ; Frames until it uses the rope again.
bot_detour:         ds 1            ; Frames in which it goes to bot_goal instead of the player.
bot_goal:           ds 2            ; Column and row.
bot_x:              ds 1            ; Where it was a while ago.
bot_y:              ds 1
bot_dx:             ds 2            ; Distance to the goal, right and down,
bot_dy:             ds 2
bot_distance:       ds 1            ; and the larger one without a sign.
bot_error:          ds 1
bot_miss:           ds 1
bot_sees:           ds 1
probe_left:         ds 1            ; Points that are left.
probe_x:            ds 2
probe_y:            ds 2
probe_dx:           ds 2
probe_dy:           ds 2
search_state:       ds 1            ; 0 to 3 = clears the map, 4 = searches.
search_start:       ds 2            ; The goal, and where it searches to.  In BOT_MAP.
search_end:         ds 2
search_time:        ds 1
queue_head:         ds 2
queue_tail:         ds 2
bot_target:         ds 2            ; The goal as column and row.
bot_blocked:        ds 1            ; It cannot walk on.
bot_steep:          ds 1            ; 0 if the way does not go straight up.
bot_stuck:          ds 1            ; Frames in which it was blocked.
bot_careful:        ds 1            ; Frames in which it follows the way closely.
bot_ahead:          ds 1            ; Row in which the way goes on.
bot_way:            ds 2            ; Next cell in bot_path.
bot_path_left:      ds 1
bot_path:           ds 2 * 29       ; Column and row of the cells to the goal.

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

    ds 8 - $                        ; These tables are aligned, and in the first page.
bits:
    db $01, $02, $04, $08, $10, $20, $40, $80
left_masks:                         ; This pixel, and all to the right.
    db $FF, $FE, $FC, $F8, $F0, $E0, $C0, $80
right_masks:                        ; ... and all to the left.
    db $01, $03, $07, $0F, $1F, $3F, $7F, $FF
body_masks:                         ; 5 pixels, for every position in a byte.
    dw $001F, $003E, $007C, $00F8, $01F0, $03E0, $07C0, $0F80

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
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $3FFF
    ld (hl), l
    ldir
    ld hl, rects
    ld (rects_next), hl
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
    ; the last rows of the VRAM, which always contain the white border.  The status line would be
    ; cut off if the picture also moved up.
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

; Wait until the interrupt has shown the last frame.  If it happens between the check and the
; HALT, this waits one frame longer, so nothing else belongs there.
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

; HL = address of the cell with row B and byte column C in CELLS.
cell_address:
    ld a, b
    rlca
    rlca
    ld l, a
    and 3
    or CELLS / 256
    ld h, a
    ld a, l
    and $E0
    or c
    ld l, a
    ret

; Patterns for the pixels that are solid.
cell_patterns:
    db $11, $44, $11, $44, $11, $44, $11, $44       ; Dirt
    db $7E, $FF, $FF, $FF, $FF, $FF, $FF, $7E       ; Rock
    db $FF, $FF, $11, $44, $11, $44, $11, $44       ; The four borders.
    db $11, $44, $11, $44, $11, $44, $FF, $FF
    db $13, $47, $13, $47, $13, $47, $13, $47
    db $D1, $C4, $D1, $C4, $D1, $C4, $D1, $C4
; Pixels that cannot be destroyed.
cell_keeps:
    db 0, 0, 0, 0, 0, 0, 0, 0
    db $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF
    db $FF, $FF, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, $FF, $FF
    db $03, $03, $03, $03, $03, $03, $03, $03
    db $C0, $C0, $C0, $C0, $C0, $C0, $C0, $C0

; Draw the ground again, without anything in front of it: D rows from row B on, in E byte
; columns from C on.  Keeps everything except for AF and HL.
restore_area:
    push ix
    push bc
    push de
_column:
    push bc
    push de
    ld ixh, d
_cell:
    ld a, b                         ; As in cell_address.
    rlca
    rlca
    ld l, a
    and 3
    or CELLS / 256
    ld h, a
    ld a, l
    and $E0
    or c
    ld l, a
    ld e, (hl)
    ld a, b
    and 7
    ld l, a
    add a, e
    ld e, a
    ld a, 8                         ; Rows that are left in this cell.
    sub l
    cp ixh
    jr c, _rows
    ld a, ixh
_rows:
    ld ixl, a
    ld l, a
    ld a, ixh
    sub l
    ld ixh, a
    ld d, 0
    ld hl, cell_patterns
    add hl, de
    ex de, hl
    push bc
    call shadow_address
    ld bc, 32
_row:
    set 5, h
    ld a, (hl)
    res 5, h
    ex de, hl
    and (hl)
    inc hl
    ex de, hl
    ld (hl), a
    add hl, bc
    dec ixl
    jp nz, _row
    pop bc
    ld a, b
    and $F8
    add a, 8
    ld b, a
    ld a, ixh
    or a
    jr nz, _cell
    pop de
    pop bc
    inc c
    dec e
    jr nz, _column
    pop de
    pop bc
    pop ix
    ret

; NZ if the pixel at row B, column C is solid.  Keeps BC and DE.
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
    and (hl)
    pop de
    ret
_outside:
    or $FF
    ret

; Z if a worm has room at row B, column C.  Keeps BC and DE.
body_fits:
    ld a, b
    sub 3
    cp ARENA_TOP
    jr c, _blocked
    push bc
    push de
    ld b, a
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
    ld b, 8
_row:
    ld a, (hl)
    and e
    jr nz, _done
    inc hl
    ld a, (hl)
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

; Circles: radius, and half of the width of the rows, from the top to the centre.
circles:
    dw _r2, _r4, _r5, _r7, _r9, _r12
_r2:
    db 2, 1, 2, 2
_r4:
    db 4, 1, 3, 4, 4, 4
_r5:
    db 5, 2, 3, 4, 5, 5, 5
_r7:
    db 7, 2, 4, 5, 6, 6, 7, 7, 7
_r9:
    db 9, 3, 5, 6, 7, 8, 8, 9, 9, 9, 9
_r12:
    db 12, 3, 5, 7, 8, 9, 10, 11, 11, 12, 12, 12, 12, 12

; HL = data of circle A.
circle_data:
    add a, a
    ld hl, circles
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ret

; Remove the ground in circle A around row B, column C, and draw what is left.  Keeps BC, IX
; and IY.
crater:
    push af
    call dig
    pop af
show_crater:
    push bc
    call circle_area
    call restore_area
    call mark_area
    pop bc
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
    cp ARENA_TOP                    ; A worm at the top can shoot into the border.
    jr nc, _below_top
    ld a, ARENA_TOP
_below_top:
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

; Remove circle A from GROUND only.  Keeps BC, IX and IY.
dig:
    ld l, 0
    jr circle

; Draw it in white, in SHADOW only.
white_circle:
    ld l, 1
circle:
    ld h, a
    ld a, l
    ld (disc_mode), a
    ld a, h
    push ix
    call circle_data
    ld d, (hl)                      ; Distance from the centre.
_rows:
    inc hl
    ld e, (hl)
    ld a, b
    sub d
    jr c, _below
    cp ARENA_TOP
    call nc, circle_row
_below:
    ld a, d
    or a
    jr z, _done
    add a, b
    call nc, circle_row
    dec d
    jr _rows
_done:
    pop ix
    ret

; One row, A: the pixels up to a distance of E from column C.  Keeps BC, DE and HL.
circle_row:
    push hl
    push de
    push bc
    ld b, a
    ld a, c
    sub e
    jr nc, _left
    xor a
_left:
    ld d, a
    ld a, c
    add a, e
    jr nc, _right
    ld a, 255
_right:
    ld e, a
    and $F8
    rrca
    rrca
    rrca
    ld l, a
    ld a, d
    and $F8
    rrca
    rrca
    rrca
    ld c, a
    ld a, l
    sub c
    ld ixl, a                       ; Bytes, less 1.
    ld h, 0
    ld a, d
    and 7
    add a, left_masks
    ld l, a
    ld d, (hl)
    ld a, e
    and 7
    add a, right_masks
    ld l, a
    ld e, (hl)
_byte:
    ld a, ixl
    or a
    jr nz, _not_last
    ld a, d
    and e
    ld d, a
_not_last:
    ld a, (disc_mode)
    or a
    jr nz, _white
    call cell_address
    ld a, b
    and 7
    add a, (hl)
    ld hl, cell_keeps
    call add_hl_a
    ld a, d
    cpl
    or (hl)
    ld d, a
    call shadow_address
    set 5, h
    ld a, d
    and (hl)
    jr _next
_white:
    call shadow_address
    ld a, d
    or (hl)
_next:
    ld (hl), a
    ld d, $FF
    inc c
    ld a, ixl
    dec ixl
    or a
    jr nz, _byte
    pop bc
    pop de
    pop hl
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

; Draw the small shape at HL, up to 4 pixels wide, with its upper left corner at row B, column
; C: number of rows, and one byte for each.  Changes everything except for IX and IY.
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
    cp 5
    jr c, _one                      ; It fits into one byte.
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
    or c
    ld (hl), a
    ld a, b
    or a
    jr z, _narrow
    inc hl
    or (hl)
    ld (hl), a
    dec hl
_narrow:
    ld bc, 32
    add hl, bc
    pop bc
    inc de
    djnz _row
    ret

; Draw the worm sprite at DE with its upper left corner at row B, column C: 10 rows with the
; pixels that are covered, and those that are white, 2 bytes each.
WORM_ROWS:          equ 10
draw_big:
    ld a, c
    and 7
    push af
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    push de
    ld de, WORM_ROWS * 256 + 2
    call cover
    call shadow_address
    pop de
    pop af
    ld c, a
    ld b, WORM_ROWS
_row:
    push bc
    call _word                      ; Covered
    ld a, (hl)
    or b
    xor b
    ld (hl), a
    inc hl
    ld a, (hl)
    or c
    xor c
    ld (hl), a
    dec hl
    pop bc
    push bc
    call _word                      ; White
    ld a, (hl)
    or b
    ld (hl), a
    inc hl
    ld a, (hl)
    or c
    ld (hl), a
    ld bc, 31
    add hl, bc
    pop bc
    djnz _row
    ret
_word:
    ; B, C = next 2 bytes of the sprite, shifted by C.
    ld a, c
    push hl
    ex de, hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ex de, hl
    or a
    jr z, _shifted
_shift:
    add hl, hl
    dec a
    jr nz, _shift
_shifted:
    ld b, l
    ld c, h
    pop hl
    ret

; --- Helpers -----------------------------------------------------------------

; DE = DE / 2^A, with a sign.
shift_right:
    sra d
    rr e
    dec a
    jr nz, shift_right
    ret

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

; HL = A * DE, where A has a sign.  Changes BC.
multiply:
    ld hl, 0
    or a
    jp p, _positive
    neg
    call _positive
    jr negate
_positive:
    ld b, 8
_bit:
    add hl, hl
    rla
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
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

include "../library/random.asm"
include "game.asm"
include "bot.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
