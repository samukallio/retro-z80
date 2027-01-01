; ============================================================================
;   CRYPT for the Retro-Z80: a dungeon crawler in which every monster shows its next move
;
;   Assemble:  python tools/build.py
; ============================================================================

include "build/upper.sym"           ; Labels of the data in the upper ROM, see upper.asm.

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F

BTN_UP:             equ 2
BTN_DOWN:           equ 3
BTN_A:              equ 4
BTN_B:              equ 5
BTN_START:          equ 6
BTN_SELECT:         equ 7
BUTTONS_MOVE:       equ $0F

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.  Pictures, texts and
; music stay in the upper half of the ROM, see upper.asm.
;
; A floor has 16 x 13 squares.  The number of a square is 16 * row + column, and the pages below
; have one byte for each.  The rows 13 to 15 are not on the screen.  MAP says that they are solid,
; and so are the squares around the floor, so nothing has to check for the edge.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  Squares that have changed are
; set in REDRAW, and render draws them.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $3C00
DIRTY:              equ $3C00
VARS:               equ $3D00
VARS_LIMIT:         equ $3F00       ; Then the stack.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
MAP:                equ $6000       ; See SQUARE_*.
OCC:                equ $6100       ; Low byte of the address of what stands there, 0 = nothing.
HARM:               equ $6200       ; Damage, for add_harm and apply_harm.
HARM_SHOWN:         equ $6300       ; Damage that is on the screen: what happens next.
MARKS:              equ $6400       ; Arrows at the edges: one bit for every direction.
TAKEN:              equ $6500       ; Something wants to go here, see TAKEN_*.
STEPS:              equ $6600       ; Steps to the hero, 255 = no way.
ITEMS:              equ $6700       ; See ITEM_*, 0 = none.
REDRAW:             equ $6800
THINGS:             equ $6A00       ; The hero, monsters, and everything else that can be hit.
QUEUE:              equ $6B00       ; For the search in flood.
HOT:                equ $6C00       ; 1 = the damage in HARM also sets fire to grass.
FIRE:               equ $6D00       ; Burning grass: 1 = it hurts in this turn, 2 = from the next one on.
LIST_END:           equ $7F00
LIST:               equ LIST_END - LIST_GROUPS * 6
RECORDS:            equ $7FE0       ; Nothing else uses this part, so they survive a reset.
VRAM:               equ $C000

MAP_SQUARES:        equ 13 * 16

; What a square is made of.  Each of them stops less than the next one.
SQUARE_FLOOR:       equ 0
SQUARE_GRASS:       equ 1           ; Burns.
SQUARE_SPIKES:      equ 2
SQUARE_STAIRS:      equ 3
SQUARE_PORTAL:      equ 4
SQUARE_PIT:         equ 5           ; Only for those that fly.
SQUARE_WALL:        equ 6           ; Only for ghosts.
SQUARE_EDGE:        equ 7

TAKEN_MOVE:         equ 1
TAKEN_GRAVE:        equ 2           ; Something rises here.

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 44          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

; --- Things ------------------------------------------------------------------
;
; The hero is the first one.  A boss takes the 4 places after it, one for each of its squares.

T_TYPE:             equ 0           ; See THING_*, 0 = free.
T_SQUARE:           equ 1
T_HEALTH:           equ 2
T_SLEEP:            equ 3           ; Turns without a move, ASLEEP = until the hero comes close.
T_PHASE:            equ 4           ; For monsters that do not do the same in every turn.
T_INTENT:           equ 5           ; What it does next, see INTENT_*,
T_DIR:              equ 6           ; in which direction,
T_ARG:              equ 7           ; and how far, or to which square.
T_X:                equ 8           ; Position on the screen in pixels.
T_Y:                equ 9
T_DX:               equ 10          ; Pixels per frame while it moves.
T_DY:               equ 11
T_SHIELD:           equ 12          ; Cannot be hurt because of 1 = its shield, 2 = a priest.
T_BOOM:             equ 13          ; Has exploded already, see add_harm_things.
THING_SIZE:         equ 16
HERO:               equ THINGS + $10
FIRST:              equ THINGS + $20

ASLEEP:             equ 255

; --- Variables ---------------------------------------------------------------

org VARS

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_blocks:        ds 1
list_next:          ds 1            ; Row from which build_list goes on.
sp_save:            ds 2

input_state:        ds 1
input_pressed:      ds 1
queued:             ds 1            ; Buttons that were pressed since the last turn.
seed:               ds 2
text_xor:           ds 1
blink:              ds 1            ; Counts frames.
bob:                ds 1            ; 1 = the monsters crouch.

hero_kind:          ds 1            ; See hero_data.

; The run.  Cleared at its start.
RUN_VARS:
floor:              ds 1            ; From 1 on.
region:             ds 1            ; 0 to 2: 4 floors each.
boss:               ds 1            ; 0 = king, 1 = queen, 2 = dragon.
shop:               ds 1            ; 1 = with the merchant, who comes after the boss of this floor.
gold:               ds 2            ; BCD, low byte first.
earned:             ds 2            ; The same, with everything that was spent.
hearts_most:        ds 1
weapon:             ds 1            ; Item numbers, 0 = none.
tools:              ds 3
charges:            ds 3
tool_chosen:        ds 1            ; 0 to 2.
charms:             ds 1            ; A bit for every CHARM_*.
fang_kills:         ds 1
run_over:           ds 1            ; See OVER_*.
RUN_VARS_END:

has_key:            ds 1
spike_time:         ds 1
start_square:       ds 1
stairs_square:      ds 1
portals:            ds 2            ; Their squares, or 0.
burning:            ds 1            ; 1 = there may be something in FIRE.
waited:             ds 1            ; The hero did not move in this turn.
kills:              ds 1            ; In this turn.
resolving:          ds 1            ; 1 = the harm is happening, 0 = it is only shown.
aim:                ds 1            ; 1 = A is held to use a tool.
action_dir:         ds 1
tool_used:          ds 1
budget:             ds 1
floor_squares:      ds 1
offers:             ds 2            ; Squares of the two items of which one can be taken.
step_best:          ds 1
hurt_total:         ds 1
king_harm:          ds 1
flashing:           ds 1            ; 255 = the squares in HARM are inverted.
hold_time:          ds 1
ready:              ds 1            ; 1 = waiting for the player.  Only for the tests.

; Sound, see ../library/sound3.asm.
voices:             ds 3 * 10
song_now:           ds 2
demo:               ds 1
music_on:           ds 1
music_speed:        ds 1
music_fast:         ds 1
music_frame:        ds 1
control:            ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1

VARS_END:

if $ > VARS_LIMIT
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

; Calls to these addresses only take one byte: rst.
    ds $08 - $

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

    ds $10 - $
; L = square of the hero.
hero_square:
    ld a, (HERO + T_SQUARE)
    ld l, a
    ret

    ds $18 - $
; Play the sound effect in the byte that follows the call.
sound:
    ex (sp), hl
    ld a, (hl)
    inc hl
    ex (sp), hl
    jp play_sfx

    ds $20 - $
; L = square next to L in direction A.  Keeps the other registers.
next_square:
    push de
    ld e, a
    ld a, directions
    jp go_next_square

    ds $28 - $
add_harm:
    jp go_add_harm

    ds $30 - $
is_free:
    jp go_is_free

    ds $38 - $
; Call the routine at HL for every thing, with its address in IX.  The hero is the last one.
each_thing:
    ld ix, THINGS + $F0
_next:
    ld a, (ix + T_TYPE)
    or a
    push hl
    call nz, _routine
    pop hl
    ld a, ixl
    sub THING_SIZE
    ld ixl, a
    jr nz, _next
    ret
_routine:
    jp (hl)

; These tables are in the first page.
bits:
    db $01, $02, $04, $08, $10, $20, $40, $80

; Squares to the next one, for every direction: left, right, up, down, and the diagonals.
directions:
    db -1, 1, -16, 16, -17, -15, 15, 17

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
    jr z, _sound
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
    ld bc, $3DFF                    ; Everything up to the records.
    ld (hl), 0
    ldir
    call check_records
    jp title

; --- Frames ------------------------------------------------------------------

; Draw the changed squares, and show them.
show_frame:
    call render

; Show everything that was drawn, at the start of the next vertical blank, and read the input.
present:
    call build_list
    ld hl, blink
    inc (hl)
    ld a, 1
    ld (frame_ready), a
_wait:
    ld a, (frame_ready)
    or a
    jr z, _shown
    halt
    jr _wait
_shown:
    call read_input
    ld hl, queued
    or (hl)
    ld (hl), a
    ret

; Show B frames.
wait_frames:
    push bc
    call show_frame
    pop bc
    djnz wait_frames
    ret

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

; Mark D rows from row B on, in byte columns C to C + E - 1.  Keeps BC and DE.
mark_area:
    push bc
    push de
    xor a
_column:
    push af
    ld a, c
    rrca
    rrca
    and 7
    add a, bits
    ld l, a
    ld h, 0
    pop af
    or (hl)
    inc c
    dec e
    jr nz, _column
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
    rst add_hl_a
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

; Make D rows from row B on black, in E byte columns from C on.
clear_box:
    call mark_area
    call shadow_address
_row:
    push hl
    ld b, e
_byte:
    ld (hl), 0
    inc hl
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _row
    ret

; --- Squares -----------------------------------------------------------------

; HL = address in SHADOW of square A.  Keeps the other registers.
square_address:
    ld h, a
    and $0F
    add a, a
    ld l, a
    ld a, h
    and $F0
    rrca
    rrca
    rrca
    or SHADOW / 256
    ld h, a
    ret

; HL = picture A of those at HL, with 32 bytes each.  Keeps BC.
picture:
    ex de, hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de
    ret

; Add the picture with 16 x 16 pixels at DE to the one at HL, in SHADOW.  Keeps C and HL.
add_picture:
    push hl
    ld b, 16
_row:
    ld a, (de)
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
    djnz _row
    pop hl
    ret

; Draw square C with everything that does not move: floor, item, and what will happen there.
; Keeps C.
draw_square:
    ld a, c
    call square_address
    push hl
    ld b, 16
    xor a
    ld de, 31
_clear:
    ld (hl), a
    inc l
    ld (hl), a
    add hl, de
    djnz _clear
    ; Kind of the square.
    ld l, c
    ld h, MAP / 256
    ld a, (hl)
    cp SQUARE_WALL
    jr c, _open
    ; A wall: its front can be seen if there is something else below.
    ld a, c
    add a, 16
    ld l, a
    ld a, (hl)
    cp SQUARE_WALL
    ld b, TILE_TOP1
    jr nc, _wall
    ld b, TILE_WALL1
_wall:
    ld a, (region)
    add a, b
    jr _tile
_open:
    ; The first tiles are in the order of the kinds.
    cp SQUARE_GRASS
    jr nz, _no_grass
    ld h, FIRE / 256
    ld l, c
    ld b, a
    ld a, (hl)
    or a
    ld a, b
    jr z, _tile
    ld a, TILE_FIRE
    jr _tile
_no_grass:
    cp SQUARE_STAIRS
    jr nz, _tile
    ld a, (has_key)
    or a
    ld a, TILE_OPEN_STAIRS
    jr nz, _tile
    ld a, SQUARE_STAIRS
_tile:
    ; The merchant and his signs stand in front of a wall, but need a black background.
    ld h, ITEMS / 256
    ld l, c
    ld b, a
    ld a, (hl)
    cp ITEM_MERCHANT
    ld a, b
    jr c, _picture
    xor a
_picture:
    ld hl, tile_data
    call picture
    ex de, hl
    pop hl
    call add_picture
    ; Item.
    ld d, ITEMS / 256
    ld e, c
    ld a, (de)
    or a
    jr z, _no_item
    push hl
    dec a
    ld hl, icon_data
    call picture
    ex de, hl
    pop hl
    call add_picture
_no_item:
    ; Stripes where something will be hurt.
    ld d, HARM_SHOWN / 256
    ld e, c
    ld a, (de)
    or a
    jr z, _marks
    push hl
    push bc
    ld bc, $1000 + STRIPES
    ld de, 31
_stripe:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    ld a, (hl)
    or c
    ld (hl), a
    add hl, de
    rrc c
    djnz _stripe
    pop bc
    pop hl
_marks:
    ld d, TAKEN / 256
    ld e, c
    ld a, (de)
    cp TAKEN_GRAVE
    ld a, SPRITE_GRAVE
    call z, _overlay
    ld d, MARKS / 256
    ld e, c
    ld a, (de)
    ld d, a
    ld e, SPRITE_ARROW0
_arrow:
    ld a, e
    srl d
    call c, _overlay
    inc e
    ld a, d
    or a
    jr nz, _arrow
    ret
; Draw sprite A on square C.  Keeps everything else.
_overlay:
    push bc
    push de
    push hl
    call draw_on_square
    pop hl
    pop de
    pop bc
    ret

STRIPES:            equ $11

; --- Sprites -----------------------------------------------------------------

; The sprites have a black outline.  Each row consists of 2 x 2 bytes: pixels that are covered, and
; those of them that are black.

; Draw sprite A on square C.
draw_on_square:
    ld b, 0                         ; The height of the sprite does not change.
    call sprite_address
    ld a, c
    call square_address
    ld b, 16
    jr sprite_rows

; DE = address of sprite A.  Changes HL and AF.
sprite_address:
    ld h, a
    ld l, 0
    srl h
    rr l
    srl h
    rr l
    ld de, sprite_data
    add hl, de
    ex de, hl
    ret

; Draw sprite A at row B, column C, where C is a multiple of 8.  If D is 1, it crouches.
draw_sprite:
    push de
    call sprite_address
    push de
    ld a, c
    rrca
    rrca
    rrca
    ld c, a
    call shadow_address
    pop de
    pop af                          ; A = D
    or a
    ld b, 16
    jr z, sprite_rows
    ld bc, 32
    add hl, bc
    ld b, 12
    call sprite_rows
    inc e                           ; Leave out one row.
    inc e
    inc e
    inc e
    ld b, 3
; Draw B rows of the sprite at DE to HL.
sprite_rows:
    ld a, (de)
    or (hl)
    ld c, a
    inc e
    ld a, (de)
    xor c
    ld (hl), a
    inc e
    inc l
    ld a, (de)
    or (hl)
    ld c, a
    inc e
    ld a, (de)
    xor c
    ld (hl), a
    inc de
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz sprite_rows
    ret

; --- Drawing the floor -------------------------------------------------------

; The thing at IX can be on up to 4 squares at the same time.  Test these squares in REDRAW: NZ
; if any of them is set.  Or set all of them.
test_squares:
    ld e, 0
    jr squares
flag_squares:
    ld e, 1
squares:
    ld a, (ix + T_X)
    ld c, a
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld l, a
    ld a, (ix + T_Y)
    ld b, a
    and $F0
    or l
    ld l, a
    ld h, REDRAW / 256
    ld d, 0
    call _one
    ld a, c
    and $0F
    jr z, _no_right
    inc l
    call _one
    dec l
_no_right:
    ld a, b
    and $0F
    jr z, _done
    ld a, l
    add a, 16
    ld l, a
    call _one
    ld a, c
    and $0F
    jr z, _done
    inc l
    call _one
_done:
    ld a, d
    or a
    ret
_one:
    ld a, (hl)
    or e
    ld (hl), a
    or d
    ld d, a
    ret

; Draw all squares again.
redraw_all:
    ld hl, REDRAW
    ld b, MAP_SQUARES
_square:
    ld (hl), 1
    inc l
    djnz _square
    ret

; Draw the squares that are set in REDRAW, and everything on them.
render:
    ; Things cannot be drawn in part, so also draw the other squares that they are on.
    ld hl, _whole
    rst each_thing
    ld de, _draw
    call _squares
    ld hl, _thing
    rst each_thing
    ld de, finish_square
_squares:
    ; Call the routine at DE for every square HL in REDRAW.
    ld hl, REDRAW
    ld b, MAP_SQUARES
_square:
    ld a, (hl)
    or a
    call nz, _call
    inc l
    djnz _square
    ret
_call:
    push hl
    push de
    push bc
    ld c, l
    call call_de
    pop bc
    pop de
    pop hl
    ret
_whole:
    call test_squares
    ret z
    jp flag_squares
_thing:
    call test_squares
    ret z
    jr draw_thing
_draw:
    call draw_square
    ; Mark it for build_list.
    ld a, c
    and $0F
    rrca                            ; 2 squares have one bit.
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld e, (hl)
    ld a, c
    and $F0
    ld l, a
    ld h, DIRTY / 256
    ld b, 16
_mark:
    ld a, (hl)
    or e
    ld (hl), a
    inc l
    djnz _mark
    ret

call_de:
    push de
    ret

; Draw the thing at IX.  The pictures of the things are in the same order as their numbers.
draw_thing:
    ld a, (ix + T_TYPE)
    dec a
    jr z, _hero
    cp THING_KING - 1
    jr nc, _boss
    cp THING_GUARD - 1
    jr nz, _sprite
    bit 0, (ix + T_SHIELD)
    jr nz, _sprite
    inc a                           ; The next picture is the one without the shield.
    jr _sprite
_boss:
    ld e, a                         ; Each of them has 4 pictures.
    ld a, (boss)
    add a, a
    add a, a
    add a, e
    jr _sprite
_hero:
    ld a, (hero_kind)
    call hero_sprite
_sprite:
    ld e, a
    ld b, (ix + T_Y)
    ld c, (ix + T_X)
    ld d, 0
    ld a, (ix + T_SLEEP)
    or a
    jr nz, _still
    ld a, (ix + T_TYPE)
    cp THING_TOTEM
    jr z, _still
    cp THING_BARREL
    jr nc, _still
    ld a, (bob)
    ld d, a
_still:
    ld a, e
    jp draw_sprite

; A = picture of hero A.
hero_sprite:
    or a
    ret z
    add a, SPRITE_HUNTER - 1
    ret

; The last part of square C: numbers and signs in front of the things, and flashes.
finish_square:
    ld l, c
    ld h, REDRAW / 256
    ld (hl), 0
    ; Damage of more than 1.
    ld h, HARM_SHOWN / 256
    ld a, (hl)
    sub 2
    jr c, _no_number
    cp 4
    jr c, _number
    ld a, 3
_number:
    add a, SPRITE_DAMAGE0
    call _overlay
_no_number:
    ld l, c
    ld h, OCC / 256
    ld a, (hl)
    cp FIRST & 255                  ; Nothing, or the hero
    jr c, _flash
    ld h, THINGS / 256
    ld l, a
    ld a, (hl)
    cp THING_KING
    jr nc, _flash
    push hl
    pop ix
    ld a, (ix + T_DX)
    or (ix + T_DY)
    jr nz, _flash
    ; Health of more than 1.
    ld a, (ix + T_HEALTH)
    sub 2
    jr c, _sign
    cp 3
    jr c, _health
    ld a, 2
_health:
    add a, SPRITE_HEALTH0
    call _overlay
_sign:
    bit 1, (ix + T_SHIELD)
    ld a, SPRITE_SHIELDED
    call nz, _overlay
    ld a, (ix + T_SLEEP)
    ld b, SPRITE_ASLEEP
    cp ASLEEP
    jr z, _status
    inc b                           ; SPRITE_STUNNED
    or a
    jr nz, _status
    ld a, (ix + T_INTENT)
    cp INTENT_ATTACKS
    jr c, _flash
    ld b, SPRITE_AWAKE
_status:
    ld a, b
    call _overlay
_flash:
    ; Invert it if something is happening here.
    ld l, c
    ld h, HARM / 256
    ld a, (flashing)
    and (hl)
    ret z
    ld a, c
    call square_address
    ld de, 31
    ld b, 16
_invert:
    ld a, (hl)
    cpl
    ld (hl), a
    inc l
    ld a, (hl)
    cpl
    ld (hl), a
    add hl, de
    djnz _invert
    ret
_overlay:
    push bc
    call draw_on_square
    pop bc
    ret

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
include "../library/read_input.asm"
include "game.asm"
include "monsters.asm"
include "floor.asm"
include "menus.asm"
include "sound.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
