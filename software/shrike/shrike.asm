; ============================================================================
;   SHRIKE - a vertically scrolling shooter for the Retro-Z80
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

include "build/upper.sym"           ; Labels of the data in the ROM, see upper.asm.

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
; There is room for 12K of code and data.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  Both are used as
; a ring of 256 pixel rows: world row Y is always stored in row Y mod 256, and
; scrolling only moves the start of the picture.  The ground scrolls down, so the
; camera moves towards lower world rows.
;
; Sprites have masks, and are stored in four versions, shifted by 0, 2, 4 and 6
; pixels.  A sprite is removed by copying the ground under it from the tiles again.
; Changed areas are copied to the VRAM through LIST, which the interrupt handler can
; write out at full speed.

MAP:                equ $3000       ; 32 x 16 cells.
NMI_STACK_TOP:      equ $3240
STACK_TOP:          equ $3300
VARS:               equ $3300
OBJECTS:            equ $3400       ; 24 bytes each.
HUD:                equ $3900       ; Status line, 8 rows of 32 bytes, and the row below it.
SMALL:              equ $3B00       ; Small sprites, 128 bytes each.
SHOT_LIST:          equ $3E80       ; Row, X and address of all shots.
DRAW_LIST:          equ $3F00       ; Addresses of the visible objects.
SHADOW:             equ $4000       ; 8K
LIST:               equ $6000
SPRITES:            equ $6780       ; Large sprites, 384 bytes each.
RECTS:              equ $7F00       ; Changed areas, 4 bytes each.
RECT_MAX:           equ 64
VRAM:               equ $C000

; LIST contains for every area: its address in the VRAM, the distance between the rows,
; the address of the code for this size, and the data.  The time for it is measured in
; units of 39 cycles, which is one row of 2 bytes.
BUDGET:             equ 660
COPY_ROWS:          equ 24          ; Largest height of an area.
COPY_COST:          equ 135         ; Status line, and one row of the picture.

; --- Objects -----------------------------------------------------------------

O_TYPE:             equ 0           ; 0 = free
O_XF:               equ 1           ; Position, 8.8 fixed point.
O_X:                equ 2
O_Y:                equ 3           ; Row on the screen + 32, 9.7 fixed point.
O_SY:               equ 5           ; Row on the screen, 255 if above the top.
O_VX:               equ 6           ; Velocity, 8.8 fixed point.
O_VY:               equ 8           ; Velocity, 9.7 fixed point.
O_TIMER:            equ 10
O_HP:               equ 11
O_SPR:              equ 12          ; Sprite, or NONE.
O_STATE:            equ 13
O_A:                equ 14          ; Depends on the type.
O_B:                equ 15
O_FLASH:            equ 16
O_DIRTY:            equ 17          ; See D_*.
; The sprite as it is in SHADOW: sprite, X, world row, visible rows, and hidden
; rows above the top of the screen.
O_OSPR:             equ 18
O_OX:               equ 19
O_OY:               equ 20
O_OROWS:            equ 22
O_OSKIP:            equ 23
O_SIZE:             equ 24

NONE:               equ $FF

; Everything except for the player is only drawn every other frame, one half of the
; objects at a time, because there is not enough time for all of them.
D_CHANGED:          equ 0           ; Bit: the object has moved, and must be drawn.
D_TURN:             equ 1           ; Bit: draw it when this is equal to the one in turn.

ENEMY_COUNT:        equ 13          ; In the air, and explosions.
GROUND_COUNT:       equ 13          ; Targets on the ground.
TARGET_COUNT:       equ ENEMY_COUNT + GROUND_COUNT
SHOT_COUNT:         equ 12
ESHOT_COUNT:        equ 11
PICKUP_COUNT:       equ 3
OBJECT_COUNT:       equ 1 + TARGET_COUNT + SHOT_COUNT + ESHOT_COUNT + PICKUP_COUNT

; Later objects are drawn on top of earlier ones.
ENEMIES:            equ OBJECTS
GROUND:             equ ENEMIES + ENEMY_COUNT * O_SIZE
PICKUPS:            equ GROUND + GROUND_COUNT * O_SIZE
SHOTS:              equ PICKUPS + PICKUP_COUNT * O_SIZE
PLAYER:             equ SHOTS + SHOT_COUNT * O_SIZE
ESHOTS:             equ PLAYER + O_SIZE

; Large sprites.
SPR_SHIP:           equ 0
SPR_BANK_RIGHT:     equ 1
SPR_BANK_LEFT:      equ 2
SPR_BOOM1:          equ 3
SPR_DART:           equ 6
SPR_SAUCER:         equ 7
SPR_WASP:           equ 8
SPR_GUNSHIP:        equ 9
SPR_MINE:           equ 10
SPR_BOMBER:         equ 11          ; Left and right half.
; In these slots, every sector has sprites of its own, see sector_sprites.
SPR_SWAP:           equ 7           ; In place of the saucer, which only flies in the first sector.
SPR_EXTRA1:         equ 13
SPR_EXTRA2:         equ 14
SPR_BOSS:           equ 9           ; 6 parts, replacing the last few enemies.

SMALL_ROWS:         equ 6           ; They are only 6 rows high.

X_MAX:              equ 238         ; So that sprites never cross the right edge.
SMALL_X_MAX:        equ 246

; --- Variables ---------------------------------------------------------------

org VARS

camera:             ds 2            ; World row at the top of the screen.
scrolled:           ds 1            ; Set if the ground moves in this frame.
frame_ready:        ds 1            ; Set when the lists can be shown.
frame_count:        ds 1            ; Counts interrupts.
copy_count:         ds 1            ; Whole rows to copy, in units of 16 bytes.
copy_to:            ds 2
copy_from:          ds 2
list_pos:           ds 2
budget:             ds 2
sp_save:            ds 2
view_start:         ds 1            ; First VRAM row shown.
rect_count:         ds 1
hud_dirty:          ds 1            ; The status line has to be copied.
hud_change:         ds 1            ; What to draw in it: 1 = money, 2 = everything.
shake:              ds 1
turn:               ds 1
draw_count:         ds 1
marks:              ds 32           ; See mark_area.
shot_count:         ds 1
last_turn:          ds 1
area_y:             ds 2            ; Parameters of restore_area.
area_rows:          ds 1
area_col:           ds 1
area_cols:          ds 1
temp:               ds 2
pixels:             ds 36           ; Sprite that is being prepared.

input_state:        ds 1
input_pressed:      ds 1
seed:               ds 2
tick:               ds 1

; Terrain.
row_below:          ds 16
row_here:           ds 16
row_above:          ds 16
chunk_pos:          ds 2
chunk_rows:         ds 1
chunk_flip:         ds 1
chunk_last:         ds 1

; Mission.
script:             ds 2            ; Next formation of the mission, see waves.asm.
wave_info:          ds 2
wave_left:          ds 1
wave_wait:          ds 1
wave_x:             ds 1
wave_flip:          ds 1
wave_gap:           ds 1
phase:              ds 1            ; What the mission is doing, see PHASE_*.
phase_timer:        ds 1
boss_hp:            ds 1            ; Length of the bar in the status line.
boss_angle:         ds 1

; Player.  The first part is saved at the start of a mission.
saved:
money:              ds 2            ; BCD, in units of 10, low byte first.
cannon:             ds 1            ; 1-4
missiles:           ds 1            ; 0-2
shield:             ds 1
shield_max:         ds 1
bombs:              ds 1
saved_end:
saved_copy:         ds 7
ships:              ds 1
mission:            ds 1            ; 0-8
sector:             ds 1            ; 0-2
tour:               ds 1            ; Times that the game was won.
bullet_speed:       ds 1
level:              ds 1            ; Mission, + 4 for every tour: how tough enemies are.
boss_armor:         ds 1            ; Damage that has not cost the boss a hit point yet.
score:              ds 3            ; BCD, in units of 10, low byte first.
best:               ds 3
cooldown:           ds 1
missile_timer:      ds 1
missile_side:       ds 1
cannon_turn:        ds 1
hurt_timer:         ds 1
cursor:             ds 1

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

if $ > OBJECTS
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

; Sprites in the right half of a column of marks also reach the next one.
mark_bits:
    db $01, $03, $02, $06, $04, $0C, $08, $18, $10, $30, $20, $60, $40, $C0, $80, $80

; Distance between the shifted versions of a sprite.
large_shifts:       dw 0, 96, 192, 288

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and then
; runs the sound.  Everything that touches the VRAM is here.
;
; It may come while draw_object is using the stack pointer to read a sprite.  The CPU
; has then written the return address over the last two bytes that were read.  They are
; still in DE, and are put back.  In all other cases, this has no effect.
nmi:
    ld (nmi_hl + 1), hl
    pop hl
    push de
    pop de
    ld (nmi_return + 1), hl
    ld (nmi_sp + 1), sp
    ld sp, NMI_STACK_TOP
    push af
    push bc
    push de
    ld a, (frame_ready)
    or a
    jp z, nmi_sound
    ld (sp_save), sp
    ld a, (copy_count)
    or a
    jr z, _list
    ld hl, (copy_to)
    ld sp, (copy_from)
_copy:
    ld b, a
_copy_block:
    rept 8
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    inc hl
    endm
    djnz _copy_block
_list:
    ld sp, LIST
    pop hl
    pop bc
    ret

; Copy an area 4 bytes wide.  The code is entered in the middle for fewer rows.
copy_wide:
    rept COPY_ROWS
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    add hl, bc
    endm
    pop hl
    pop bc
    ret

; Copy an area 2 bytes wide.
copy_narrow:
    rept COPY_ROWS
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    add hl, bc
    endm
copy_narrow_end:
    pop hl
    pop bc
    ret

; This is at the end of LIST.
copy_done:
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
nmi_sound:
    ld hl, frame_count
    inc (hl)
    call sound_tick
    pop de
    pop bc
    pop af
nmi_hl:
    ld hl, 0
nmi_sp:
    ld sp, 0
nmi_return:
    jp 0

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
    ld hl, $BEEF
    ld (seed), hl
    call prepare_small
    call prepare_sprites
    jp title

; --- Preparing sprites -------------------------------------------------------

; Every row of a prepared sprite consists of pairs of mask and data.  The masks
; leave a black outline of one pixel around the sprite.

LOAD_SYM:           equ 0           ; Left half of a symmetrical sprite.
LOAD_FULL:          equ 1
LOAD_MIRROR:        equ 2           ; Mirror image of a whole sprite.

; Formats of the large sprites, whose sources follow each other.
sprite_formats:
    db LOAD_SYM, LOAD_FULL, LOAD_MIRROR
    db LOAD_SYM, LOAD_SYM, LOAD_SYM, LOAD_SYM, LOAD_SYM
    db LOAD_SYM, LOAD_SYM, LOAD_SYM, LOAD_FULL, LOAD_MIRROR
sprite_formats_end:

prepare_sprites:
    ld de, sprite_formats
    ld hl, gfx_ship
    xor a
_next:
    push af
    push de
    ld b, a
    ld a, (de)
    ld c, a
    cp LOAD_MIRROR
    jr nz, _source
    ld de, -32                      ; The same one again.
    add hl, de
_source:
    ld a, b
    call prepare_sprite
    pop de
    pop af
    inc de
    inc a
    cp sprite_formats_end - sprite_formats
    jr nz, _next

    ; The ones of this sector.
    ld a, (sector)
    ld hl, sector_sprites
    ld de, 6
    call add_multiple
    ld a, SPR_SWAP
    call _own
    ld a, SPR_EXTRA1
    call _own
    ld a, SPR_EXTRA2
_own:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
    ld c, LOAD_SYM
    call prepare_sprite
    pop hl
    ret

sector_sprites:
    dw gfx_saucer, gfx_glider, gfx_balloon
    dw gfx_scarab_open, gfx_beetle, gfx_scarab
    dw gfx_seeker, gfx_drone, gfx_carrier

; Prepare the six parts of the boss of this sector.
prepare_boss:
    ld a, (sector)
    ld hl, gfx_cutter
    ld de, 96
    call add_multiple
    ld a, SPR_BOSS
_half:
    ; Left, right, and centre part.
    push af
    push hl
    ld c, LOAD_FULL
    call prepare_sprite
    pop hl
    pop af
    push af
    add a, 2
    ld c, LOAD_MIRROR
    call prepare_sprite
    pop af
    push af
    inc a
    ld c, LOAD_SYM
    call prepare_sprite
    pop af
    add a, 3
    cp SPR_BOSS + 6
    jr nz, _half
    ret

; HL = HL + A * DE
add_multiple:
    or a
    ret z
_loop:
    add hl, de
    dec a
    jr nz, _loop
    ret

; HL = address of the prepared sprite A: SPRITES + 384 * A
sprite_address:
    ld h, a
    ld l, 0
    ld d, h
    ld e, l
    srl d
    rr e
    add hl, de
    ld de, SPRITES
    add hl, de
    ret

; Prepare sprite A from the source at HL with format C, and go on to the next source.
prepare_sprite:
    push hl
    call sprite_address
    push hl
    pop iy
    pop hl
    ld de, pixels + 2
    ld b, 16
_row:
    ld a, (hl)
    inc hl
    bit 0, c
    jr nz, _full
    bit 1, c
    jr nz, _mirror
    ld (de), a
    inc de
    call reverse_bits
    jr _store
_full:
    ld (de), a
    inc de
    ld a, (hl)
    inc hl
    jr _store
_mirror:
    push af
    ld a, (hl)
    inc hl
    call reverse_bits
    ld (de), a
    inc de
    pop af
    call reverse_bits
_store:
    ld (de), a
    inc de
    djnz _row
    push hl
    ld bc, 16 * 256 + 3
    call make_versions
    pop hl
    ret

; Make the four shifted versions of the B rows in the pixel buffer, with C bytes
; of mask and data in every row, at IY.
make_versions:
    ld l, b
    ld h, 0
    add hl, hl
    ld de, pixels + 2
    add hl, de
    xor a
    ld (pixels), a                  ; Empty rows above and below.
    ld (pixels + 1), a
    ld (hl), a
    inc hl
    ld (hl), a
    ld e, 0                         ; E = shift
_version:
    ld ix, pixels + 2
    push bc
_row:
    push bc
    push de
    ; Make the outline from the pixels of three rows.
    ld a, (ix-2)
    or (ix+0)
    or (ix+2)
    ld l, a
    ld a, (ix-1)
    or (ix+1)
    or (ix+3)
    ld h, a
    ld e, l
    ld d, h
    xor a
    add hl, hl
    adc a, a
    push af
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    srl d
    rr e
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    pop af
    pop de
    push de
    call _shift
    ; The mask is 0 inside of the outline.
    push bc
    cpl
    ld b, a
    ld a, l
    cpl
    ld (iy+0), a
    ld a, h
    cpl
    ld (iy+2), a
    ld a, b
    pop bc
    call _third
    ld l, (ix+0)
    ld h, (ix+1)
    pop de
    push de
    xor a
    call _shift
    inc iy
    ld (iy+0), l
    ld (iy+2), h
    call _third
    dec iy
    ld b, 0
    add iy, bc
    add iy, bc
    inc ix
    inc ix
    pop de
    pop bc
    djnz _row
    pop bc
    inc e
    inc e
    bit 3, e
    jr z, _version
    ret

; The third byte only exists in large sprites.
_third:
    bit 0, c
    ret z
    ld (iy+4), a
    ret

; Shift AHL left by E bits.
_shift:
    inc e
_bit:
    dec e
    ret z
    add hl, hl
    adc a, a
    jr _bit

prepare_small:
    ld iy, SMALL
    ld hl, small_data
    ld b, SMALL_COUNT
_sprite:
    push bc
    ld de, pixels + 2
    ld bc, SMALL_ROWS * 256 + 255   ; LDI also counts down, but must not change B.
_row:
    ldi
    xor a
    ld (de), a
    inc de
    djnz _row
    ld b, 2 * (8 - SMALL_ROWS)
_rest:
    ld (de), a
    inc de
    djnz _rest
    push hl
    ld bc, 8 * 256 + 2
    call make_versions
    pop hl
    pop bc
    djnz _sprite
    ret

include "../library/reverse_bits.asm"

; --- Utilities ---------------------------------------------------------------

include "../library/random.asm"

; Random number from 0 to B - 1 in A, for small B.
random_below:
    call random
    and $7F
_loop:
    sub b
    jr nc, _loop
    add a, b
    ret

include "../library/read_input.asm"

include "../library/count_down.asm"

; Wait for the next frame, and until the finished one has been shown.
wait_frame:
    halt
wait_shown:
    ld a, (frame_ready)
    or a
    ret z
    halt
    jr wait_shown

; HL = address in SHADOW of row C, column B.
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
    or b
    ld l, a
    ret

; --- Ground ------------------------------------------------------------------

; Copy the ground from the tiles: DE = first world row, A = rows, C = column, B = columns.
restore_area:
    ld (area_y), de
    ld (area_rows), a
    ld a, c
    ld (area_col), a
    ; Stay left of the edge of the screen.
    add a, b
    sub 33
    jr c, _fits
    inc a
    ld c, a
    ld a, b
    sub c
    ld b, a
_fits:
    ld a, b
    ld (area_cols), a
_cells:
    ; Go down to the end of a row of cells.
    ld a, (area_y)
    ld e, a
    and 15
    ld d, a                         ; D = first row within the cell
    neg
    add a, 16
    ld hl, area_rows
    cp (hl)
    jr c, _count
    ld a, (hl)
_count:
    ld b, a                         ; B = rows
    ld a, (hl)
    sub b
    ld (hl), a
    ; Every row takes 4 bytes of code.
    ld a, 16
    sub b
    add a, a
    add a, a
    ld l, a
    ld h, 0
    push de
    ld de, copy_column
    add hl, de
    pop de
    ld (_jump + 1), hl
    ld a, b
    ld c, e
    ex af, af'                      ; A' = rows
    ld a, (area_col)
    ld b, a
    call shadow_address
    push hl
    exx
    pop hl                          ; HL' = destination
    exx
    ; HL = cell in the map
    ld a, (area_y + 1)
    and 1
    add a, MAP / 256
    ld h, a
    ld a, e
    and $F0
    ld l, a
    ld a, (area_col)
    srl a
    push af
    or l
    ld l, a
    pop af
    ld a, d
    jr nc, _left
    or 16                           ; Right half of the cell
_left:
    ld (_offset + 1), a
    ld a, (area_cols)
    ld b, a
_column:
    ; DE = tile_data + 32 * tile + offset.  The numbers in the map are rotated.
    ld a, (hl)
    ld e, a
    and $1F
    add a, tile_data / 256
    ld d, a
    ld a, e
    and $E0
_offset:
    or 0
    ld e, a
    push de
    exx
    pop de
    push hl
    ld bc, 32
_jump:
    call copy_column
    pop hl
    inc l
    exx
    ld a, (_offset + 1)
    xor 16
    ld (_offset + 1), a
    bit 4, a
    jr nz, _same_cell
    inc l
_same_cell:
    djnz _column
    ; Next row of cells.
    ld a, (area_rows)
    or a
    ret z
    ex af, af'
    ld hl, area_y
    add a, (hl)
    ld (hl), a
    jp nc, _cells
    inc hl
    inc (hl)
    jp _cells

; Tiles do not cross a page.  Shadow rows only wrap around between cells.
copy_column:
    rept 16
    ld a, (de)
    inc e
    ld (hl), a
    add hl, bc
    endm
    ret

; --- Sprites -----------------------------------------------------------------

; Find out where the object IX has to be drawn.  It is marked as dirty if that is a
; different place than before, and in this case removed from the old one.
prepare_object:
    ld a, (ix+O_TYPE)
    or a
    jr z, _hidden
    bit 1, (ix+O_FLASH)             ; Blink after a hit.
    jr nz, _hidden
    ld a, (ix+O_SPR)
    cp NONE
    jr z, _hidden
    ld b, 16
    rlca
    jr nc, _large
    ld b, SMALL_ROWS
_large:
    ld c, 0                         ; C = rows above the screen
    ld l, (ix+O_Y)
    ld h, (ix+O_Y+1)
    add hl, hl
    ld a, h
    jr c, _low
    sub 32
    jr nc, _inside
    ; Partly above the top.
    neg
    ld c, a
    ld a, b
    sub c
    jr c, _hidden
    jr z, _hidden
    ld b, a
    xor a
    jr _inside
_low:
    ; At the bottom: 32 - H rows are left.
    ld a, 32
    sub h
    jr c, _hidden
    jr z, _hidden
    cp b
    jr nc, _enough
    ld b, a
_enough:
    ld a, h
    sub 32
_inside:
    ; Row A, B rows visible.
    ld hl, (camera)
    ld e, a
    ld d, 0
    add hl, de
    ; HL = world row.  Has anything changed?
    ld a, (ix+O_OROWS)
    cp b
    jr nz, _changed
    ld a, (ix+O_OY)
    cp l
    jr nz, _changed
    ld a, (ix+O_OSKIP)
    cp c
    jr nz, _changed
    ld a, (ix+O_X)
    xor (ix+O_OX)
    and $FE
    jr nz, _changed
    ld a, (ix+O_SPR)
    cp (ix+O_OSPR)
    jr nz, _changed
    res D_CHANGED, (ix+O_DIRTY)
    ret
_hidden:
    ld b, 0
_changed:
    set D_CHANGED, (ix+O_DIRTY)
    ld a, (ix+O_OROWS)
    or a
    jr z, _new_only
    ; Remove the old one, and mark its place.
    push hl
    push bc
    call mark_area
    call add_place
    ld l, b
    ld b, a
    ld a, l
    call restore_area
    pop bc
    pop hl
    ld (ix+O_OROWS), 0
_new_only:
    ld a, b
    or a
    ret z
    call _store
    jp add_place
_store:
    ld (ix+O_OROWS), b
    ld (ix+O_OSKIP), c
    ld (ix+O_OY), l
    ld (ix+O_OY+1), h
    ld a, (ix+O_X)
    ld (ix+O_OX), a
    ld a, (ix+O_SPR)
    ld (ix+O_OSPR), a
    ; Go on to mark the new place.

; Mark the place of the object IX as changed.  The marks are a coarse picture of the
; screen: one byte for 8 rows, one bit for 32 columns.  Objects that have not moved are
; only drawn again if there is a mark in the same place.
mark_area:
    push hl
    push bc
    call area_marks
_row:
    ld a, (hl)
    or c
    ld (hl), a
    call next_mark
    jr nz, _row
    pop bc
    pop hl
    ret

; HL = first mark for the object IX, B = number of them, C = bits.
area_marks:
    ld a, (ix+O_OX)
    rlca
    rlca
    rlca
    rlca
    and 15
    add a, mark_bits & 255
    ld l, a
    ld h, mark_bits / 256
    ld c, (hl)
    ld a, (ix+O_OY)
    ld l, a
    and 7
    add a, (ix+O_OROWS)
    add a, 7
    rrca
    rrca
    rrca
    and 3
    ld b, a
    ld a, l
    rrca
    rrca
    rrca
    and 31
    ld hl, marks
    add a, l
    ld l, a
    ret

; Go on to the next mark, or return with Z.
next_mark:
    inc l
    ld a, l
    cp (marks + 32) & 255
    jr nz, _same
    ld l, marks & 255
_same:
    dec b
    ret

; Draw the object IX at the place that prepare_object has chosen.
draw_object:
    ld a, (ix+O_OROWS)
    or a
    ret z
    ld b, (ix+O_OX)
    ld a, (ix+O_OSPR)
    bit 7, a
    jp nz, _small

    ; DE = source: sprite + 96 * shift + 6 * hidden rows
    call sprite_address
    ex de, hl
    ld a, b
    and 6
    add a, large_shifts & 255
    ld l, a
    ld h, large_shifts / 256
    ld a, (hl)
    inc l
    ld h, (hl)
    ld l, a
    add hl, de
    ld a, (ix+O_OSKIP)
    ld e, a
    add a, a
    add a, e
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    push hl
    call _destination
    ld b, (ix+O_OROWS)
    pop de
    ; Read the sprite with the stack pointer.  DE must always be equal to the last two
    ; bytes below it, see nmi.
    ld (_stack + 1), sp
    ld (_source + 1), de
    dec de
    ld a, (de)
    dec de
    ex af, af'
    ld a, (de)
    ld e, a
    ex af, af'
    ld d, a
_source:
    ld sp, 0
_row:
    rept 2
    pop de
    ld a, (hl)
    and e
    or d
    ld (hl), a
    inc l
    endm
    pop de
    ld a, (hl)
    and e
    or d
    ld (hl), a
    ld a, l
    add a, 30
    ld l, a
    jr nc, _next
    inc h
    res 5, h
_next:
    djnz _row
_stack:
    ld sp, 0
    ret

_small:
    ; DE = source: SMALL + 128 * sprite + 32 * shift + 4 * hidden rows
    ld l, 0
    srl a
    rr l
    and $3F
    add a, SMALL / 256
    ld d, a
    ld a, b
    and 6
    add a, a
    add a, a
    add a, (ix+O_OSKIP)
    add a, a
    add a, a
    add a, l
    ld e, a
    call _destination
    ld b, (ix+O_OROWS)
_small_row:
    ld a, (de)
    inc e
    and (hl)
    ld c, a
    ld a, (de)
    inc e
    or c
    ld (hl), a
    inc l
    ld a, (de)
    inc e
    and (hl)
    ld c, a
    ld a, (de)
    inc de
    or c
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    jr nc, _small_next
    inc h
    res 5, h
_small_next:
    djnz _small_row
    ret

_destination:
    ld a, b
    rrca
    rrca
    rrca
    and $1F
    ld b, a
    ld c, (ix+O_OY)
    jp shadow_address

; --- Changed areas -----------------------------------------------------------

; Add the place of the object IX to the list.  Returns the area: DE = world row, B = rows,
; C = column, A = columns.
add_place:
    ld e, (ix+O_OY)
    ld d, (ix+O_OY+1)
    ld a, (ix+O_OX)
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld b, (ix+O_OROWS)
    ld a, (ix+O_OSPR)
    rlca
    ld a, 3
    jr nc, _wide
    dec a
_wide:
    push af
    push bc
    push de
    call add_area
    pop de
    pop bc
    pop af
    ret

; Add an area to the list: DE = world row, B = rows, C = column, A = columns, where
; 2 means 2, and everything else means 4.
add_area:
    push af
    ld a, (rect_count)
    cp RECT_MAX
    jp nc, _drop
    ld hl, (camera)
    ex de, hl
    or a
    sbc hl, de
    ; HL = row on the screen.  The old place may already be outside of it.
    ld a, h
    or a
    jr nz, _drop
    ; Leave out what is below the bottom, or under the status line.
    ld a, l
    neg
    jr z, _top
    cp b
    jr nc, _bottom
    ld b, a
_bottom:
    ld a, l
    cp 8
    jr nc, _top_ok
_top:
    ld a, 8
    sub l
    ld h, a
    ld a, b
    sub h
    jr c, _drop
    jr z, _drop
    ld b, a
    ld l, 8
_top_ok:
    ld a, (camera)
    add a, l
    ld e, a
    pop af
    ld d, 2
    cp d
    jr z, _narrow
    ld d, 4
    ld a, c
    cp 28
    jr c, _narrow
    ld c, 28
_narrow:
    ; Most objects only move a little.  Extend the last area if it is nearly the same one.
    call _end
    jr z, _new                      ; There is none.
    dec l
    ld a, (hl)
    cp d
    jr nz, _new
    dec l
    dec l
    dec l
    ld a, (hl)
    cp c
    jr nz, _new
    inc l
    ld a, (hl)
    sub e
    cp 8
    jr nc, _lower
    ; The new one starts A rows higher.
    inc l
    add a, (hl)
    cp COPY_ROWS + 1
    jr nc, _new
    cp b
    jr nc, _rows
    ld a, b
_rows:
    ld (hl), a
    dec l
    ld (hl), e
    ret
_lower:
    neg
    cp 8
    jr nc, _new
    add a, b
    inc l
    cp (hl)
    ret c
    cp COPY_ROWS + 1
    jr nc, _new
    ld (hl), a
    ret
_new:
    call _end
    ld (hl), c
    inc l
    ld (hl), e
    inc l
    ld (hl), b
    inc l
    ld (hl), d
    ld hl, rect_count
    inc (hl)
    ret
; HL = end of the list.  Z is set if it is empty.
_end:
    ld a, (rect_count)
    add a, a
    add a, a
    ld l, a
    ld h, RECTS / 256
    ret
_drop:
    pop af
    ret

; --- Rendering ---------------------------------------------------------------

; Update the picture for all objects that have changed, and for scrolling.
render:
    ld a, (tick)
    add a, a
    ld (turn), a
    ld (PLAYER+O_DIRTY), a          ; It is always the turn of the player.
    xor a
    ld (draw_count), a
    ld ix, OBJECTS
    ld b, OBJECT_COUNT
_prepare:
    ld a, (ix+O_TYPE)
    or (ix+O_OROWS)
    jr z, _prepared
    ld a, (turn)
    xor (ix+O_DIRTY)
    and 1 << D_TURN
    jr z, _turn
    res D_CHANGED, (ix+O_DIRTY)
    ; The lowest rows are about to be used for the ground at the top.
    ld a, (camera)
    cpl                             ; Row 255 may just have become row 256.
    add a, (ix+O_OY)
    cp 235
    jr c, _ready
_turn:
    push bc
    call prepare_object
    pop bc
_ready:
    ld a, (ix+O_OROWS)
    or a
    jr z, _prepared
    ld hl, draw_count
    ld a, (hl)
    inc (hl)
    add a, a
    ld l, a
    ld h, DRAW_LIST / 256
    push ix
    pop de
    ld (hl), e
    inc l
    ld (hl), d
_prepared:
    ld de, O_SIZE
    add ix, de
    djnz _prepare

    ; The rows that come into view are still covered by the status line.
    ld a, (scrolled)
    or a
    call nz, draw_ground_row

    ld a, (draw_count)
    or a
    jr z, present
    ld b, a
    ld hl, DRAW_LIST
_draw:
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    push bc
    push hl
    push de
    pop ix
    bit D_CHANGED, (ix+O_DIRTY)
    jr nz, _do_draw
    call area_marks
_look:
    ld a, (hl)
    and c
    jr nz, _again
    call next_mark
    jr nz, _look
    jr _drawn
_again:
    call mark_area                  ; Objects on top of it have to follow.
_do_draw:
    call draw_object
_drawn:
    pop hl
    pop bc
    djnz _draw
    ld hl, marks
    ld bc, 31
    call clear_area

; Then make the list of data to copy into the VRAM, and hand it to the interrupt.  Only
; this has to wait for the previous frame to be shown.  Everything else may run ahead, so
; that a frame can take longer than usual if the one before it was quick.
present:
    call wait_shown
    ld hl, LIST
    ld (list_pos), hl
    ld hl, BUDGET
    ld a, (scrolled)
    ld de, hud_dirty
    ex de, hl
    or (hl)
    ld (hl), 0
    ex de, hl
    jr z, _no_copy
    ; The status line follows the picture, and one row comes out from under it.
    ld a, (camera)
    ld c, a
    ld b, 0
    call shadow_address
    set 7, h
    ld (copy_to), hl
    ld hl, HUD
    ld (copy_from), hl
    ld a, c
    add a, 8
    ld c, a
    call shadow_address
    ld de, HUD + 256
    ld c, 32                        ; B is 0.
    ldir
    ld a, 18
    ld hl, BUDGET - COPY_COST
_no_copy:
    ld (copy_count), a
    ld (budget), hl
    call emit_rects
    call end_list

    ; Shake the picture by starting from a different row.
    ld a, (camera)
    ld b, a
    ld hl, shake
    call count_down
    jr z, _view
    srl a
    and 3
    bit 0, (hl)
    jr z, _view_add
    neg
_view_add:
    add a, b
    ld b, a
_view:
    ld a, b
    ld (view_start), a
    xor a
    ld (scrolled), a
    inc a
    ld (frame_ready), a
    ret

end_list:
    ld hl, (list_pos)
    ld de, 4
    add hl, de
    ld (hl), copy_done & 255
    inc hl
    ld (hl), copy_done / 256
    ret

; Emit as many of the changed areas as possible.  The rest stay in the list.
emit_rects:
    ld a, (rect_count)
    or a
    ret z
    ld hl, RECTS
_rect:
    push af
    push hl
    ld b, (hl)                      ; B = column
    inc l
    ld c, (hl)                      ; C = row
    inc l
    ld e, (hl)                      ; E = rows
    inc l
    ld a, (hl)
    ; Every row of 2 bytes costs one unit, and every area another one.
    ld d, 0
    ld hl, (budget)
    scf
    sbc hl, de
    jp c, _full
    cp 2
    jr z, _narrow
    or a
    sbc hl, de
    jr c, _full
    ld (budget), hl
    ; HL = code for this number of rows
    ld a, e
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, de
    add hl, hl
    ld de, copy_narrow - 3
    ex de, hl
    or a
    sbc hl, de
    ld de, 28 * 256 + 0
    jr _emit
_narrow:
    ld (budget), hl
    ld a, e
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, de
    ld de, copy_narrow_end
    ex de, hl
    or a
    sbc hl, de
    ld de, 30 * 256 + 4             ; Leave out two of the four bytes.
_emit:
    push af
    ld a, d
    ld (_stride + 1), a
    ld a, e
    ld (_width + 1), a
    push hl
    call shadow_address
    ld a, d
    ld de, (list_pos)
    ex de, hl
    ld (hl), e
    inc hl
    ld (hl), d
    set 7, (hl)
    inc hl
    inc a
    ld (hl), a
    inc hl
    ld (hl), 0
    inc hl
    pop bc
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
    ex de, hl
    pop bc                          ; B = rows
    ld c, 255
_row:
_width:
    jr $ + 2
    ldi
    ldi
    ldi
    ldi
    ld a, l
_stride:
    add a, 28
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    res 5, h                        ; LDI may also have gone past the end.
    djnz _row
    ld (list_pos), de
    pop hl
    ld de, 4
    add hl, de
    pop af
    dec a
    jp nz, _rect
    ld (rect_count), a
    ret
_full:
    ; Move the rest to the start.
    pop hl
    pop af
    ld (rect_count), a
    ld b, a
    ld a, l
    or a
    ret z
    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl
    ld b, h
    ld c, l
    ld l, a
    ld h, RECTS / 256
    ld de, RECTS
    ldir
    ret

; Show the rows of SHADOW from C on, B times 32 of them.
show_rows:
    push bc
    call wait_shown
    ld b, 0
    call shadow_address
    ld (copy_from), hl
    set 7, h
    ld (copy_to), hl
    ld hl, LIST
    ld (list_pos), hl
    call end_list
    xor a
    ld (view_start), a
    ld a, 64
    ld (copy_count), a
    ld (frame_ready), a
    call wait_frame
    pop bc
    ld a, c
    add a, 32
    ld c, a
    djnz show_rows
    ret

show_all:
    ld bc, 8 * 256
    call show_rows
    xor a
    ld (rect_count), a
    ld (hud_dirty), a
    ret

clear_shadow:
    ld hl, SHADOW
    ld bc, $1FFF

; Set BC + 1 bytes from HL on to 0.
clear_area:
    ld (hl), 0
    ld d, h
    ld e, l
    inc de
    ldir
    ret

clear_objects:
    ld hl, OBJECTS
    ld bc, OBJECT_COUNT * O_SIZE - 1
    jp clear_area

; --- Text --------------------------------------------------------------------

; HL = picture of the character A.
glyph:
    sub '0'
    jr nc, _normal
    ; The space, $ and - are stored in the place of : ; and >.
    add a, 16
    rrca
    rrca
    and 3                           ; 0, 1, 3
    cp 2
    sbc a, -11
_normal:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ret

; Draw the text at HL at column B, row C (0-31).
draw_text:
    ld a, (hl)
    inc hl
    or a
    ret z
    push hl
    call draw_char
    pop hl
    jr draw_text

; Draw the character A at column B, row C, and go on to the next column.
draw_char:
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
    inc b
    ret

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
    ld hl, _wide
    add a, l
    ld l, a
    jr nc, _page
    inc h
_page:
    ld a, (hl)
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

; Draw the BCD number of B bytes that ends at HL, and a zero, because all amounts are
; in units of 10.  DE = column and row.
draw_amount:
    ld a, (hl)
    dec hl
    push bc
    push hl
    push de
    pop bc
    push af
    rrca
    rrca
    rrca
    rrca
    call draw_digit
    pop af
    call draw_digit
    push bc
    pop de
    pop hl
    pop bc
    djnz draw_amount
    push de
    pop bc
    xor a
draw_digit:
    and 15
    add a, '0'
    jr draw_char

; Draw the number of the mission A as "1-1" at column B, row C.
draw_mission:
    ld d, 0
_sector:
    inc d
    sub 3
    jr nc, _sector
    add a, 4
    push af
    ld a, d
    call draw_digit
    ld a, '-'
    call draw_char
    pop af
    jr draw_digit

    include "world.asm"
    include "game.asm"
    include "menus.asm"
    include "sound.asm"

code_end:
