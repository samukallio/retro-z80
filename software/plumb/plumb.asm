; ============================================================================
;   PLUMB BOB - a falling shooter for the Retro-Z80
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

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the lower half of
; the ROM.  There is room for 13K of code.  The upper half of the ROM is always visible
; at $8000.  It contains the graphics, levels, songs and texts, and code that does not
; have to be fast.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  Both are used as
; a ring of 256 pixel rows: world row Y is always stored in row Y mod 256, and
; scrolling only moves the start of the picture.  Sprites are drawn with XOR,
; which means that drawing one a second time removes it, and that nothing else
; ever has to be redrawn.  Changed areas are copied to the VRAM through STREAM,
; a list that the interrupt handler can write out at full speed.

RECTS:              equ $3400       ; Changed areas, 4 bytes each.
RECT_MAX:           equ 64
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
STREAM:             equ $6000       ; Groups of address and 4 bytes of data.
STREAM_MAX:         equ 384
HUD:                equ $6900       ; 8 rows of 32 bytes.
MAP:                equ $6A00       ; 16 x 16 cells.
VARS:               equ $6B00
OBJECTS:            equ $6C00
SHIFT_TABLE:        equ $7000       ; For every shift, 256 low and 256 high bytes.
ROM:                equ $8000       ; Upper half of the ROM, 16K.
VRAM:               equ $C000

; --- Objects -----------------------------------------------------------------

O_TYPE:             equ 0           ; 0 = free
O_XF:               equ 1           ; Position, 8.8 fixed point.
O_X:                equ 2
O_YF:               equ 3
O_Y:                equ 4           ; World row mod 256.
O_VX:               equ 5           ; Velocity, 8.8 fixed point.
O_VY:               equ 7
O_TIMER:            equ 9
O_HP:               equ 10
O_SPR:              equ 11          ; Sprite, or NONE.
O_OSPR:             equ 12          ; Sprite, X and Y as they are on the screen.
O_OX:               equ 13
O_OY:               equ 14
O_DIRTY:            equ 15
O_SIZE:             equ 16

NONE:               equ $FF
; Add FLIP to a 16x16 sprite to face left.

ENEMY_COUNT:        equ 14
SHOT_COUNT:         equ 8
GEM_COUNT:          equ 12
ESHOT_COUNT:        equ 6
DUST_COUNT:         equ 12
OBJECT_COUNT:       equ 1 + ENEMY_COUNT + SHOT_COUNT + GEM_COUNT + ESHOT_COUNT + DUST_COUNT

PLAYER:             equ OBJECTS
ENEMIES:            equ PLAYER + O_SIZE
SHOTS:              equ ENEMIES + ENEMY_COUNT * O_SIZE
GEMS:               equ SHOTS + SHOT_COUNT * O_SIZE
ESHOTS:             equ GEMS + GEM_COUNT * O_SIZE
DUSTS:              equ ESHOTS + ESHOT_COUNT * O_SIZE

; Enemy types.
T_SLUG:             equ 1
T_BAT:              equ 2
T_URCHIN:           equ 3
T_BEETLE:           equ 4
T_JELLY:            equ 5
T_TURRET:           equ 6
T_GHOST:            equ 7
T_CRATE:            equ 8
T_BOOM:             equ 9
T_BOSS:             equ 10
T_STALACTITE:       equ 11
T_SAW:              equ 12
T_FUSE:             equ 13
T_SPIDER:           equ 14
T_HOPPER:           equ 15
T_EYE:              equ 16

; Map cells.
C_EMPTY:            equ 0
C_ROCK:             equ 1
C_BRICK:            equ 2
C_PLATFORM:         equ 3
C_ORE:              equ 4
C_KEG:              equ 5
C_SPIKES:           equ 6

; Tuning.
GRAVITY:            equ 48
MAX_FALL:           equ 4
JUMP_SPEED:         equ -$0400
BOUNCE_SPEED:       equ -$0380
RUN_SPEED:          equ $01E0
CAMERA_LINE:        equ 88
CAMERA_MAX:         equ 6
STAGE_ROWS:         equ 90
STAGE_COUNT:        equ 12          ; Stages in the four areas, before they start over.
BOSS_ROWS:          equ 50          ; A boss appears when so many rows are left.
STAGE_LAST:         equ 254         ; Counted from 0, like the variable stage.
STAGE_LONGEST:      equ 82          ; Stages do not get longer after this one.
STAGE_FULL:         equ 25          ; From here on, enemies appear at the highest rate.
BROKEN_MAX:         equ 12          ; Cells that can break in one frame.

; --- Variables ---------------------------------------------------------------

org VARS

camera:             ds 1            ; World row at the top of the screen.
camera_step:        ds 1            ; Rows scrolled in this frame.
frame_ready:        ds 1            ; Set when STREAM can be shown.
frame_count:        ds 1            ; Counts interrupts.
stream_blocks:      ds 1            ; Length of STREAM in units of 16 groups.
stream_free:        ds 2
stream_pos:         ds 2
sp_save:            ds 2
view_start:         ds 1            ; First VRAM row shown.
rect_count:         ds 1
gen_y:              ds 1            ; Next half row of cells to draw.
gen_lead:           ds 1
gen_row:            ds 1            ; Map row of the next row.
rows_left:          ds 1            ; Rows of the stage that are still to come.
tail_rows:          ds 1
tmpl_ptr:           ds 2
tmpl_rows:          ds 1
tmpl_gap:           ds 1
tmpl_flip:          ds 1
next_row:           ds 16
broken_count:       ds 1
broken_cells:       ds BROKEN_MAX
broken_types:       ds BROKEN_MAX
rock_tile:          ds 2

input_state:        ds 1
input_pressed:      ds 1
seed:               ds 2
tick:               ds 1

stage:              ds 1
area:               ds 1            ; 0-3
hp:                 ds 1
hp_max:             ds 1
ammo:               ds 1
ammo_max:           ds 1
weapon:             ds 1
cooldown:           ds 1
combo:              ds 1
combo_best:         ds 1
gems:               ds 2            ; BCD, low byte first.
gems_heal:          ds 1            ; Gems until the next repair.
grounded:           ds 1            ; Frames left in which a jump is possible.
jump_buffer:        ds 1
facing:             ds 1
hurt_timer:         ds 1
shake:              ds 1
hud_dirty:          ds 1
freeze:             ds 1            ; Hit stop.
firing:             ds 1            ; A was pressed in the air.
hud_change:         ds 1
idle_timer:         ds 2            ; Frames since the camera last moved.
perk_magnet:        ds 1
perk_spring:        ds 1
perk_heavy:         ds 1
perk_recycle:       ds 1
perk_shrapnel:      ds 1
perk_rich:          ds 1
perk_hat:           ds 1
perk_rivets:        ds 1
perk_oil:           ds 1
perk_spare:         ds 1
perk_coffee:        ds 1
perk_cutter:        ds 1
gems_total:         ds 2            ; BCD, including the ones that were spent.
nova_combo:         ds 1            ; Combo needed for a blast.
perks_end:
hat_on:             ds 1            ; The hard hat has not been used in this stage.
message:            ds 2            ; Text in the status line.
message_timer:      ds 1
blast_size:         ds 1
boss_stage:         ds 1            ; This stage has a boss.
boss_phase:         ds 1            ; See check_boss.
boss_arena:         ds 1            ; Set if the generator has to leave out rock.
boss_row:           ds 1            ; Value of gen_row at which the boss appears.
boss_kind:          ds 1
boss_half:          ds 1            ; Half of the hit points at the start.
boss_frame:         ds 1            ; First of the four sprites.
boss_vx:            ds 1
boss_armor:         ds 1            ; Shots bounce off.
boss_under:         ds 1            ; It is below the ground, and cannot be touched.
boss_hp:            ds 1            ; 0 = there is no boss.
boss_x:             ds 1
boss_sy:            ds 1            ; Row on the screen.
boss_timer:         ds 1
boss_dive:          ds 1
boss_flash:         ds 1
boss_hidden:        ds 1            ; For all of its parts, so that it flashes as one.
perk_choice:        ds 3
in_shop:            ds 1
shop_weapon:        ds 1
shop_perk:          ds 1
shop_sold:          ds 4
perk_repair:        ds 1            ; Not used, but every upgrade changes something.
no_rows:            ds 1            ; Set to create an empty shaft.
temp_text:          ds 2
cursor:             ds 1
best:               ds 2
best_stage:         ds 1
temp:               ds 4

sfx_time:           ds 1
sfx_period:         ds 2
sfx_delta:          ds 2
sfx_noise:          ds 1
sfx_priority:       ds 1
music_on:           ds 1
music_song:         ds 2
music_wait:         ds 1
music_step:         ds 1
music_bar:          ds 1
music_gate:         ds 2            ; Frames until voices 0 and 1 go quiet.
control:            ds 1
perk_count:         ds 1            ; Number of upgrades to choose from.

if $ > OBJECTS
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and then
; runs the sound.  Everything that touches the VRAM is here.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (frame_ready)
    or a
    jp z, _sound
    ld (sp_save), sp
    ld a, (stream_blocks)
    or a
    jp z, _scroll
    ld sp, STREAM
    ld b, a
_block:
    rept 16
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
_scroll:
    ld sp, (sp_save)
    ; The picture starts from the last address that was accessed.
    ld a, (view_start)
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
    ld a, (hl)
    xor a
    ld (frame_ready), a
_sound:
    ld hl, frame_count
    inc (hl)
    call sound_tick
    pop hl
    pop de
    pop bc
    pop af
    retn

boot:
    ; Silence the timer, and select square waves.
    xor a
    ld (frame_ready), a
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a

    call make_shift_table
    ld hl, $BEEF
    ld (seed), hl
    jp title

; Shift table: for each shift 0-7 a page with the low byte of (N << shift), and
; a page with the high byte.
make_shift_table:
    ld hl, SHIFT_TABLE
    ld c, 0
_shift:
_value:
    ld e, l
    ld d, 0
    ld a, c
    or a
    jr z, _store
    ld b, a
_bits:
    sla e
    rl d
    djnz _bits
_store:
    ld (hl), e
    inc h
    ld (hl), d
    dec h
    inc l
    jr nz, _value
    inc h
    inc h
    inc c
    bit 3, c
    jr z, _shift
    ret

; --- Utilities ---------------------------------------------------------------

include "../library/random.asm"

; Random number from 0 to B - 1 in A (B < 128).
random_below:
    push hl
    push de
    call random
    ld e, a
    ld d, 0
    ld h, d
    ld l, d
    ld a, b
    push bc
    ld b, 7
    add a, a
_loop:
    add hl, hl
    add a, a
    jr nc, _skip
    add hl, de
_skip:
    djnz _loop
    pop bc
    ld a, h
    pop de
    pop hl
    ret

include "../library/read_input.asm"

; Wait until the finished frame has been shown.
wait_frame:
    halt
    ld a, (frame_ready)
    or a
    jr nz, wait_frame
    ret

; --- Drawing -----------------------------------------------------------------

; HL = address in SHADOW of the pixel at X = B, Y = C.
shadow_address:
    ld a, c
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
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    ret

; Draw or remove sprite A at X = B, Y = C.
xor_sprite:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    bit 7, a
    jr nz, xor_small
    add hl, hl
    add hl, hl
    set 7, h                        ; The sprites are at the start of the ROM.
    ex de, hl
    call shadow_address
    ld a, b
    and 7
    add a, a
    add a, SHIFT_TABLE / 256
    push de
    exx
    pop de
    ld h, a
    exx
    ld b, 16
_row:
    exx
    ld a, (de)
    inc de
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ld a, (de)
    inc de
    ld l, a
    ld a, (hl)
    dec h
    ex af, af'
    ld a, (hl)
    or b
    ld b, a
    ld a, c
    exx
    xor (hl)
    ld (hl), a
    inc l
    exx
    ld a, b
    exx
    xor (hl)
    ld (hl), a
    inc l
    ex af, af'
    xor (hl)
    ld (hl), a
    ld a, l
    add a, 30
    ld l, a
    jr nc, _next
    inc h
    res 5, h
_next:
    djnz _row
    ret

xor_small:
    ld de, spr8_data - $80 * 8
    add hl, de
    ex de, hl
    call shadow_address
    ld a, b
    and 7
    add a, a
    add a, SHIFT_TABLE / 256
    push de
    exx
    pop de
    ld h, a
    exx
    ld b, 8
_row:
    exx
    ld a, (de)
    inc de
    ld l, a
    ld a, (hl)
    inc h
    ld c, (hl)
    dec h
    exx
    xor (hl)
    ld (hl), a
    inc l
    exx
    ld a, c
    exx
    xor (hl)
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    jr nc, _next
    inc h
    res 5, h
_next:
    djnz _row
    ret

; Add an area 4 bytes wide to the list of changes: X = B, Y = C, height = D.
add_rect:
    ld a, (rect_count)
    cp RECT_MAX
    ret nc
    ld l, a
    inc a
    ld (rect_count), a
    ld h, RECTS / 1024
    add hl, hl
    add hl, hl
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    cp 28
    jr c, _fits
    ld a, 28
_fits:
    ld (hl), a
    inc l
    ld (hl), c
    inc l
    ld (hl), d
    ret

; Update the picture for all objects that have changed, and for scrolling.
render:
    ; Remove the changed objects from their old positions.
    ld ix, OBJECTS
    ld b, OBJECT_COUNT
_erase:
    ld a, (ix+O_TYPE)
    or a
    jr nz, _used
    ld (ix+O_SPR), NONE
_used:
    ld a, (ix+O_SPR)
    cp (ix+O_OSPR)
    jr nz, _changed
    inc a
    jr z, _same
    ld a, (ix+O_X)
    cp (ix+O_OX)
    jr nz, _changed
    ld a, (ix+O_Y)
    cp (ix+O_OY)
    jr nz, _changed
    ; New cells are about to be drawn under objects at the top.
    ld hl, camera
    sub (hl)
    add a, 16
    cp 24
    jr c, _changed
_same:
    ld (ix+O_DIRTY), 0
    jr _erase_next
_changed:
    ld (ix+O_DIRTY), 1
    ld a, (ix+O_OSPR)
    cp NONE
    jr z, _erase_next
    push bc
    ld b, (ix+O_OX)
    ld c, (ix+O_OY)
    call xor_sprite
    pop bc
_erase_next:
    ld de, O_SIZE
    add ix, de
    djnz _erase

    call remove_broken_cells
    call draw_new_cells

    ; Draw the changed objects.
    ld ix, OBJECTS
    ld b, OBJECT_COUNT
_draw:
    push bc
    ld a, (ix+O_DIRTY)
    or a
    call nz, draw_object
    pop bc
    ld de, O_SIZE
    add ix, de
    djnz _draw

; Build the list of data to copy into the VRAM, and hand it to the interrupt.
present:
    ld hl, STREAM
    ld (stream_pos), hl
    ld hl, STREAM_MAX
    ld (stream_free), hl

    ; Rows that have scrolled into view.
    ld a, (camera_step)
    or a
    jr z, _still
    ld d, a
    ld a, (camera)
    sub d
    ld c, a
    ld a, d
    call emit_rows
    jr _hud
_still:
    ld a, (hud_dirty)
    or a
    jr z, _rects
_hud:
    call emit_hud
_rects:
    call emit_rects

    ; Fill up the last block with harmless writes.
    ld hl, STREAM_MAX
    ld de, (stream_free)
    or a
    sbc hl, de
    ld a, l
    ld b, h
    neg
    and 15
    ld c, a
    ld a, l
    add a, 15
    jr nc, _blocks
    inc b
_blocks:
    srl b
    rra
    srl b
    rra
    rrca
    rrca
    and $3F
    ld (stream_blocks), a
    ld a, c
    or a
    jr z, _done
    ld b, a
    ld hl, (stream_pos)
    ld de, 5
_fill:
    ld (hl), temp & 255
    inc hl
    ld (hl), temp / 256
    add hl, de
    djnz _fill
_done:
    ; Shake the picture by starting from a different row.
    ld a, (camera)
    ld b, a
    ld a, (shake)
    or a
    jr z, _view
    dec a
    ld (shake), a
    srl a
    bit 0, a
    jr z, _view_add
    neg
_view_add:
    add a, b
    ld b, a
_view:
    ld a, b
    ld (view_start), a
    ld a, 1
    ld (frame_ready), a
    xor a
    ld (camera_step), a
    ld (hud_dirty), a
    ret

; Draw the object IX, and mark its old and new position as changed.
draw_object:
    ld a, (ix+O_SPR)
    cp NONE
    jr z, _old_only
    ld b, (ix+O_X)
    ld c, (ix+O_Y)
    call xor_sprite
    ld a, (ix+O_OSPR)
    cp NONE
    jr z, _new_only

    ; Use one area for both if they are close to each other.
    ld a, (ix+O_X)
    ld b, a
    sub (ix+O_OX)
    jr c, _left
    ld b, (ix+O_OX)
    jr _dx
_left:
    neg
_dx:
    cp 9
    jr nc, _separate
    call sprite_height
    ld a, (ix+O_Y)
    ld c, a
    sub (ix+O_OY)
    jp p, _down
    neg
    jr _dy
_down:
    ld c, (ix+O_OY)
_dy:
    cp 13
    jr nc, _separate
    add a, d
    ld d, a
    call add_rect
    jr _remember
_separate:
    call _add_old
_new_only:
    ld b, (ix+O_X)
    ld c, (ix+O_Y)
    ld a, (ix+O_SPR)
    call sprite_height_a
    call add_rect
_remember:
    ld a, (ix+O_SPR)
    ld (ix+O_OSPR), a
    ld a, (ix+O_X)
    ld (ix+O_OX), a
    ld a, (ix+O_Y)
    ld (ix+O_OY), a
    ret
_old_only:
    call _add_old
    ld (ix+O_OSPR), NONE
    ret
_add_old:
    ld b, (ix+O_OX)
    ld c, (ix+O_OY)
    call sprite_height
    jp add_rect

; D = height of the sprite on the screen.
sprite_height:
    ld a, (ix+O_OSPR)
sprite_height_a:
    ld d, 16
    rlca
    ret nc
    ld d, 8
    ret

; Emit A full rows, starting from row C.  At most STREAM_MAX / 8 rows.
emit_rows:
    ld b, 0
    push af
    call shadow_address
    pop af
    push af
    add a, a
    add a, a
    add a, a
    ld c, a
    ld b, 0
    jr nc, _count
    inc b
_count:
    push hl
    ld hl, (stream_free)
    or a
    sbc hl, bc
    ld (stream_free), hl
    pop hl
    ld de, (stream_pos)
    pop af
_row:
    ex af, af'
    ld bc, 8 * 256 + 255
_group:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    or $80
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    djnz _group
    res 5, h
    ex af, af'
    dec a
    jr nz, _row
    ld (stream_pos), de
    ret

; Emit the status line, which covers the first 8 rows of the picture.
emit_hud:
    ld a, (camera)
    ld c, a
    ld b, 0
    call shadow_address
    set 7, h
    ld de, (stream_pos)
    ex de, hl
    ; HL = stream, DE = VRAM
    ld bc, HUD
    ld a, 64
_group:
    ex af, af'
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    rept 4
    ld a, (bc)
    inc c
    ld (hl), a
    inc hl
    endm
    ld a, e
    add a, 4
    ld e, a
    jr nc, _next
    inc d
    res 5, d
_next:
    ex af, af'
    dec a
    jr nz, _group
    ld (stream_pos), hl
    ld hl, (stream_free)
    ld de, -64
    add hl, de
    ld (stream_free), hl
    ret

; Emit as many of the changed areas as possible.  The rest stay in the list.
emit_rects:
    ld a, (rect_count)
    or a
    ret z
    ld b, a
    ld hl, RECTS
_rect:
    push bc
    push hl
    ld b, (hl)
    inc l
    ld c, (hl)
    inc l
    ld d, (hl)
    ; Leave out the rows that are covered by the status line.
    ld a, (camera)
    ld e, a
    ld a, c
    sub e
    cp 8
    jr nc, _inside
    ld e, a
    ld a, 8
    sub e
    ld e, a
    add a, c
    ld c, a
    ld a, d
    sub e
    jr c, _skip
    jr z, _skip
    ld d, a
    jr _emit
_inside:
    neg                         ; Rows down to the bottom of the screen.
    cp d
    jr nc, _emit
    ; An area that crosses the bottom goes on at the top, because the rows are a
    ; ring.  It is cut in two if it reaches past the status line.
    ld e, a
    ld a, d
    sub e
    ld d, e
    sub 9
    jr c, _emit
    inc a
    push af
    push bc
    call emit_area
    pop bc
    pop de
    jr c, _full
    ld a, (camera)
    add a, 8
    ld c, a
_emit:
    call emit_area
    jr c, _full
_skip:
    pop hl
    pop bc
    ld de, 4
    add hl, de
    djnz _rect
    xor a
    ld (rect_count), a
    ret
_full:
    pop hl
    pop bc
    ld a, b
    ld (rect_count), a
    ld de, RECTS
    ld a, l
    cp e
    ret z
    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl
    ld b, h
    ld c, l
    ld l, a
    ld h, RECTS / 256
    ldir
    ret

; Emit an area 4 bytes wide: column B, row C, height D.  Carry is set if there is
; not enough room left.
emit_area:
    ld hl, (stream_free)
    ld a, l
    sub d
    ld l, a
    jr nc, _room
    ld a, h
    or a
    scf
    ret z
    dec h
_room:
    ld (stream_free), hl
    ld a, b
    add a, a
    add a, a
    add a, a
    ld b, a
    push de
    call shadow_address
    pop bc
    ld c, 255
    ld de, (stream_pos)
_row:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    or $80
    ld (de), a
    inc de
    ldi
    ldi
    ldi
    ldi
    ld a, l
    add a, 28
    ld l, a
    jr nc, _next
    inc h
_next:
    res 5, h
    djnz _row
    ld (stream_pos), de
    or a
    ret

; Show all of SHADOW, 32 rows at a time.
show_all:
    ld b, 32
    ld c, 0
_loop:
    push bc
    ld hl, STREAM
    ld (stream_pos), hl
    ld hl, STREAM_MAX
    ld (stream_free), hl
    ld a, 32
    call emit_rows
    ld a, 16
    ld (stream_blocks), a
    xor a
    ld (view_start), a
    ld (camera), a
    inc a
    ld (frame_ready), a
    call wait_frame
    pop bc
    ld a, c
    add a, 32
    ld c, a
    jr nz, _loop
    ld (rect_count), a
    ret

clear_shadow:
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $1FFF
    ld (hl), 0
    ldir
    ret

clear_objects:
    ld hl, OBJECTS
    ld de, OBJECTS + 1
    ld bc, OBJECT_COUNT * O_SIZE - 1
    ld (hl), 0
    ldir
    ld b, OBJECT_COUNT
    ld hl, OBJECTS + O_OSPR
    ld de, O_SIZE
_loop:
    ld (hl), NONE
    add hl, de
    djnz _loop
    ret

; HL = glyph of character A.
glyph:
    sub ' '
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

; Draw the text at HL to SHADOW, at column B and row C (in characters).  Returns
; HL after the end of the text.
draw_text:
    ld a, (hl)
    inc hl
    or a
    ret z
    push hl
    call glyph
    ld d, c
    set 6, d
    ld e, b
    push bc
    ld b, 8
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 32
    ld e, a
    djnz _row
    pop bc
    pop hl
    inc b
    jr draw_text

; Draw the text at HL with every pixel enlarged to 4 x 4, at column B, row C.
draw_big_text:
    ld a, (hl)
    inc hl
    or a
    ret z
    push hl
    call glyph
    push bc
    ld d, c
    set 6, d
    ld e, b
    ld b, 7
_row:
    push bc
    ld c, (hl)
    inc hl
    push hl
    ld b, 4
_line:
    push bc
    push de
    ld b, 4
_byte:
    ; Two bits of the glyph make one byte.
    ld a, c
    and 3
    push hl
    ld hl, _wide
    add a, l
    ld l, a
    jr nc, _page
    inc h
_page:
    ld a, (hl)
    pop hl
    ld (de), a
    inc e
    srl c
    srl c
    djnz _byte
    pop de
    ld a, e
    add a, 32
    ld e, a
    jr nc, _same_page
    inc d
_same_page:
    pop bc
    djnz _line
    pop hl
    pop bc
    djnz _row
    pop bc
    pop hl
    ld a, b
    add a, 4
    ld b, a
    jr draw_big_text
_wide:
    db $00, $0F, $F0, $FF

; --- Status line -------------------------------------------------------------

; Draw character A into the status line at DE, and advance.
hud_char:
    push hl
    call glyph
hud_glyph:
    push de
    push bc
    ld b, 7
_row:
    ld a, (hl)
    ld (de), a
    inc hl
    ld a, e
    add a, 32
    ld e, a
    djnz _row
    pop bc
    pop de
    pop hl
    inc e
    ret

hud_icon:
    push hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    push de
    ld de, spr8_data - $80 * 8
    add hl, de
    pop de
    jr hud_glyph

; Draw A as two BCD digits.
hud_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and 15
    add a, '0'
    jr hud_char

update_hud:
    ld hl, HUD
    ld de, HUD + 1
    ld bc, 224
    ld (hl), 0
    ldir
    ; A line below the text.  It shows the strength of the boss.
    ld hl, HUD + 224
    ld b, 32
    ld a, (boss_hp)
    or a
    jr z, _line
    add a, 5
    srl a
    srl a
    ld b, a
_line:
    ld (hl), $FF
    inc l
    djnz _line

    ld a, (message_timer)
    or a
    jr z, _no_message
    ; A text in the middle instead of everything else.
    ld hl, (message)
    ld b, 32
_length:
    ld a, (hl)
    inc hl
    or a
    jr z, _centre
    dec b
    jr _length
_centre:
    srl b
    ld e, b
    ld d, HUD / 256
    ld hl, (message)
_char:
    ld a, (hl)
    inc hl
    or a
    ret z
    call hud_char
    jr _char
_no_message:

    ld de, HUD + 1
    ld a, (hp)
    ld c, a
    ld a, (hp_max)
    ld b, a
_hp:
    ld a, c
    or a
    ld a, SPR_DUST2
    jr z, _heart
    dec c
    ld a, SPR_PATCH
_heart:
    call hud_icon
    djnz _hp
    ld a, (hat_on)
    or a
    ld a, SPR_HAT
    call nz, hud_icon

    ld a, (combo)
    cp 2
    jr c, _no_combo
    ld de, HUD + 11
    push af
    ld a, 'X'
    call hud_char
    pop af
    call to_bcd
    call hud_bcd
    ld a, (combo)
    ld hl, nova_combo
    cp (hl)
    ld a, '!'
    call nc, hud_char
_no_combo:
    ld de, HUD + 16
    ld a, SPR_GEM1
    call hud_icon
    ld a, (gems+1)
    call hud_bcd
    ld a, (gems)
    call hud_bcd

    ; Ammunition, two shots per character.
    ld a, (ammo_max)
    ld b, a
    ld a, (ammo)
    ld c, a
    ld hl, HUD + 31
_ammo:
    ld a, b
    or a
    ret z
    dec b
    ld a, c
    or a
    ld de, $0060        ; Empty: a small mark
    jr z, _shot
    dec c
    ld de, $7070
_shot:
    bit 0, b
    jr nz, _mask
    srl d
    srl d
    srl d
    srl d
    srl e
    srl e
    srl e
    srl e
_mask:
    push hl
    push bc
    ld b, 6
_shot_row:
    ld a, d
    or (hl)
    ld (hl), a
    ld a, l
    add a, 32
    ld l, a
    djnz _shot_row
    ld a, e
    or (hl)
    ld (hl), a
    pop bc
    pop hl
    ld a, b
    rrca
    jr c, _ammo
    dec l
    jr _ammo

; Show the text at HL in the status line for a while.
show_message:
    ld (message), hl
    ld a, 80
    ld (message_timer), a
    ld a, 1
    ld (hud_change), a
    ret

; Unpack a picture from HL to DE.  The format is the same as in ../library/loader.asm.
unpack:
    ld ix, -1
    ld a, $80
_literals:
    call _get_length
    ldir
    call _get_bit
    jr c, _new
    call _get_length
_copy:
    push hl
    push ix
    pop hl
    add hl, de
    ldir
    pop hl
    call _get_bit
    jr nc, _literals
_new:
    ld c, $FE
    call _get_gamma
    inc c
    ret z
    ld b, c
    ld c, (hl)
    inc hl
    rr b
    rr c
    push bc
    pop ix
    ld bc, 1
    call nc, _get_gamma_rest
    inc bc
    jr _copy
_get_length:
    ld bc, 1
_get_gamma:
    call _get_bit
    ret c
_get_gamma_rest:
    call _get_bit
    rl c
    rl b
    jr _get_gamma
_get_bit:
    add a, a
    ret nz
    ld a, (hl)
    inc hl
    rla
    ret

; Convert A (0-99) to BCD.
to_bcd:
    push bc
    ld b, -1
_tens:
    inc b
    sub 10
    jr nc, _tens
    add a, 10
    ld c, a
    ld a, b
    rrca
    rrca
    rrca
    rrca
    or c
    pop bc
    ret

include "world.asm"
include "actors.asm"
include "sound.asm"

code_end:
if $ > RECTS
    .error "The game does not fit into the RAM"
endif

; --- Upper half of the ROM ---------------------------------------------------

org ROM

include "gfx.asm"                   ; Starts with the sprites.
include "bosses.asm"
include "menus.asm"

rom_end:
if $ > VRAM
    .error "The upper half of the ROM is full"
endif
