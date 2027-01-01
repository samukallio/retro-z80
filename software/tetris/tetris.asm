; ============================================================================
;   TETRIS for the Retro-Z80, with sound, and for one or two players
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
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  DIRTY has one byte
; for every pixel row, and one bit in it for every 4 bytes of the row that have changed.
; Before the vertical blank, build_list collects these groups in LIST, which the interrupt
; handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $3800
CELLS:              equ $3800       ; Playfields of both players, one page each.
DRAWN:              equ $3A00       ; What the picture shows in every cell, one page each.
WANT:               equ $3C00       ; What it should show.
DIRTY:              equ $3D00
VARS:               equ $3E00
SHADOW:             equ $4000       ; 8K
TILES:              equ $6000       ; Blocks with all combinations of outlines.
LIST_END:           equ $7800
LIST:               equ LIST_END - LIST_GROUPS * 6
PIECES:             equ $7800       ; See prepare_pieces.
LOGO:               equ $7900
KICKS_BACK:         equ $7A00
STACK_TOP:          equ $7F00
RECORDS:            equ $7F00       ; Survives a reset.
VRAM:               equ $C000

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 47          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

; --- Tiles -------------------------------------------------------------------
;
; The number of a tile, also in CELLS, is the piece (1-7) * 16 + the sides on which the
; block is connected to others of the same piece.

LINK_UP:            equ 0
LINK_RIGHT:         equ 1
LINK_DOWN:          equ 2
LINK_LEFT:          equ 3

TILE_EMPTY:         equ 0
TILE_FLASH:         equ 1
TILE_VANISH:        equ 2           ; And the next two.
TILE_TRAIL:         equ 5           ; And the next one.
TILE_PLAIN:         equ 7           ; Number of tiles without outlines.
TILE_GARBAGE:       equ $80
TILE_GHOST:         equ $90
TILE_COUNT:         equ $A0

PIECE_I:            equ 1
PIECE_O:            equ 2
PIECE_T:            equ 3

; --- Players -----------------------------------------------------------------
;
; IX points to the player in nearly all of the code.

P_CELLS:            equ 0           ; Page of CELLS and DRAWN.
P_DRAWN:            equ 1
P_WELL:             equ 2           ; Column of the playfield in the picture, in units of 4 pixels.
P_CPU:              equ 3           ; Level of the computer, 0 = human.
P_STATE:            equ 4           ; See update_player.
P_TIMER:            equ 5
P_PIECE:            equ 6           ; 1-7, 0 = none.
P_TURN:             equ 7           ; 0-3
P_X:                equ 8           ; Upper left corner of the box around the piece.
P_Y:                equ 9
P_FALL:             equ 10          ; Fraction of a row.
P_LOCK:             equ 11          ; Frames until the piece locks when it cannot fall.
P_MOVES:            equ 12          ; How often this may start again.
P_LOWEST:           equ 13
P_KICK:             equ 14          ; Last move: 0 = shift, 1-5 = rotation with this test.
P_HOLD:             equ 15
P_HELD:             equ 16          ; Already used for this piece.
P_INPUT:            equ 17
P_PRESSED:          equ 18
P_REPEAT:           equ 19          ; Frames until the next step to the side.
P_LEVEL:            equ 20
P_TO_NEXT:          equ 21          ; Lines until the next level.
P_LINES:            equ 22          ; BCD, 2 bytes, low byte first.
P_SCORE:            equ 24          ; BCD, 4 bytes.
P_COMBO:            equ 28          ; Clears in a row, less 1.
P_B2B:              equ 29          ; The last clear was a difficult one.
P_HUD:              equ 30          ; What has to be drawn again, see HUD_*.
P_FLASH:            equ 31          ; Timer for the piece that was just placed.
P_LAST:             equ 32          ; Its piece, rotation, X, Y, and the row where it was dropped.
P_CLEAR:            equ 37          ; Number of full rows, and which ones.
P_ROWS:             equ 38
P_INCOMING:         equ 42          ; Rows of garbage.
P_SENT:             equ 43          ; BCD, 2 bytes.
P_WINS:             equ 45          ; BCD.
P_MESSAGE:          equ 46          ; Timer.
P_M_CLEAR:          equ 47          ; Message: rows, 5 = perfect clear.
P_M_SPIN:           equ 48
P_M_B2B:            equ 49
P_M_COMBO:          equ 50
P_QUEUED:           equ 51
P_QUEUE:            equ 52          ; 14 bytes.
P_SIZE:             equ 66

HUD_SCORE:          equ 0           ; Bits.
HUD_LEVEL:          equ 1
HUD_LINES:          equ 2
HUD_NEXT:           equ 3
HUD_HOLD:           equ 4
HUD_MESSAGE:        equ 5
HUD_INCOMING:       equ 6

; Playfields have 24 rows of 10 cells.  The upper 4 rows are not visible.
ROWS:               equ 24
HIDDEN:             equ 4

; --- Variables ---------------------------------------------------------------

org VARS

player1:            ds P_SIZE
player2:            ds P_SIZE
menu:                               ; Kept from one game to the next.
menu_cursor:        ds 1
menu_level:         ds 1            ; Levels are 0-19 and 0-8 here.
menu_cpu:           ds 1
menu_music:         ds 1

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
frame_last:         ds 1
list_blocks:        ds 1
list_next:          ds 1            ; Row from which build_list goes on.
sp_save:            ds 2
view:               ds 2            ; VRAM address of the start of the picture.
thump:              ds 1            ; Rows by which the picture is moved down.

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
tile_size:          ds 1            ; 12 or 8
tile:               ds 1
text_xor:           ds 1

mode:               ds 1            ; See MODE_*.
versus:             ds 1
demo:               ds 1
paused:             ds 1
over:               ds 1
clock:              ds 3            ; BCD: hundredths, seconds, minutes.
temp:               ds 4
versus_time:        ds 2
idle:               ds 2
flakes:             ds 24 * 4       ; Snow: row, column, fraction, drawn.

; Computer player, see cpu.asm.
cpu_piece:          ds 1
cpu_turn:           ds 1
cpu_x:              ds 1
cpu_phase:          ds 1
cpu_wait:           ds 1
cpu_best:           ds 2
cpu_target:         ds 3            ; Rotation, X, and whether to use the hold.
cpu_heights:        ds 11           ; First used row in every column.
cpu_counts:         ds ROWS         ; Blocks in every row.
cpu_new:            ds 11
cpu_lines:          ds 1
cpu_holes:          ds 1
cpu_noise:          ds 1

; Sound.
voices:             ds 3 * 10
music_on:           ds 1
music_speed:        ds 1
music_fast:         ds 1
music_frame:        ds 1
sfx_next:           ds 2            ; Next part.
sfx_left:           ds 1            ; Frames left in this one, 0 = no effect.
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1
control:            ds 1

VARS_END:

if $ > CELLS + $07C0                ; See loader.asm, which clears them.
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

; Groups of 4 bytes that a tile reaches, for every byte column.
tile_marks:
    db $01, $01, $01, $03, $02, $02, $02, $06, $04, $04, $04, $0C, $08, $08, $08, $18
    db $10, $10, $10, $30, $20, $20, $20, $60, $40, $40, $40, $C0, $80, $80, $80, $80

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
    ld a, r
    ld l, a
    ld h, $5A
    ld (seed), hl
    call check_records
    call prepare_pieces
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn, at the start of the next vertical blank.
present:
    call build_list
    ld hl, thump
    ld a, (hl)
    or a
    jr z, _still
    dec (hl)
_still:
    ; The VRAM appears twice, so the picture can start above row 0.
    ld hl, VRAM + $2000
    or a
    jr z, _view
    neg
    rrca
    rrca
    rrca
    and $E0
    ld l, a
    dec h
_view:
    ld (view), hl
    ld a, 1
    ld (frame_ready), a
_wait:
    ld a, (frame_ready)
    or a
    ret z                           ; The interrupt may have come already.
    halt
    jr _wait

; Present B frames.
present_many:
    push bc
    call present
    pop bc
    djnz present_many
    ret

; Collect the changed groups in LIST: address, and 4 bytes of data.  Those that do not
; fit stay marked, and the next frame goes on from there.
build_list:
    ld de, LIST
    ld h, DIRTY / 256
    ld a, (list_next)
    ld l, a
    ld b, 0
_scan:
    ld a, (hl)
    or a
    jr nz, _row
_next:
    inc l
    djnz _scan
    jr _done
_row:
    ld c, a
    ld (hl), 0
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
_group:
    srl c
    jr nc, _skip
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
    jr _next
_skip:
    ld a, l
    add a, 4
    ld l, a
    jr _group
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
    ld a, LIST_BLOCKS
    ld (list_blocks), a
    ret
_done:
    ld a, l
    ld (list_next), a
    ; Fill the last block with copies of the last group.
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

; --- Drawing -----------------------------------------------------------------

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

; Draw tile A at row B, column C, which is in units of 4 pixels.  Small tiles are always
; at even columns.  Changes everything except for IX.
draw_tile:
    ld (tile), a
    srl c
    push af                         ; Carry: odd column.
    call shadow_address
    push hl
    ld a, (tile_size)
    cp 8
    ld a, c
    jr nz, _marks
    and $1C                         ; Small ones never reach the next group.
_marks:
    add a, tile_marks               ; They are at the start of the memory.
    ld l, a
    ld h, 0
    ld c, (hl)
    ld l, b
    ld h, DIRTY / 256
    ld a, (tile_size)
    cp 8
    jp z, _small
    rept 12
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    endm
    ld a, (tile)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, h
    ld c, l
    add hl, hl
    add hl, bc
    ld bc, TILES
    add hl, bc
    ex de, hl
    pop hl
    pop af
    ld bc, 31
    jp c, _odd
    rept 12
    ld a, (de)
    ld (hl), a
    inc de
    inc l
    ld a, (de)
    xor (hl)
    and $0F
    xor (hl)
    ld (hl), a
    inc de
    add hl, bc
    endm
    ret
_odd:
    ; Shifted by 4 pixels.
    rept 12
    ld a, (de)
    inc de
    rrca
    rrca
    rrca
    rrca
    ld c, a
    xor (hl)
    and $F0
    xor (hl)
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    rrca
    rrca
    rrca
    rrca
    ld b, a
    ld a, c
    and $0F
    or b
    ld (hl), a
    ld bc, 31
    add hl, bc
    endm
    ret
_small:
    rept 8
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    endm
    ld a, (tile)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, TILES
    add hl, bc
    ex de, hl
    pop hl
    pop af
    ld bc, 32
    rept 8
    ld a, (de)
    ld (hl), a
    inc de
    add hl, bc
    endm
    ret

; Mark D rows from row B on, in byte columns C to C + E - 1.  Keeps BC and DE.
mark_area:
    push bc
    push de
    ld a, c
    rrca
    rrca
    and 7
    ld l, a                         ; First group.
    ld a, c
    add a, e
    dec a
    rrca
    rrca
    and 7
    sub l
    ld h, a                         ; Number of groups, less 1.
    ld a, 1
    inc l
    jr _shifted
_shift:
    add a, a
_shifted:
    dec l
    jr nz, _shift
    ld c, a
    ld e, h
    inc e
    xor a
_collect:
    or c
    sla c
    dec e
    jr nz, _collect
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

; Fill D rows from row B on, in E byte columns from C on, with A.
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
    inc hl
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    dec d
    jr nz, _row
    ret

clear_screen:
    ld bc, 0
    ld de, $0020
    xor a
    jr fill_area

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

; Print text number A of the list at DE.
print_choice:
    or a
    jr z, print
    ld l, a
_skip:
    ld a, (de)
    inc de
    or a
    jr nz, _skip
    dec l
    jr nz, _skip
    jr print

; Print the BCD number that ends at HL, E bytes long, with spaces instead of leading zeros.
print_number:
    ld d, ' '
print_digits:
    ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call print_digit
    ld a, e
    dec a
    jr nz, print_low_digit
    ld d, '0'                       ; The last digit is always there.
print_low_digit:                    ; Also used to leave out the first digit.
    ld a, (hl)
    call print_digit
    dec hl
    dec e
    jr nz, print_digits
    ret
print_digit:
    and $0F
    jr z, _print
    ld d, '0'
_print:
    or d
    jp print_char

; Print the BCD number A with two digits.
print_two:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and $0F
    or '0'
    jp print_char

; Print the level A + 1 (1 to 20).
print_level:
    inc a
    call to_bcd
    jr print_two

; Convert A (0 to 99) to BCD.
to_bcd:
    ld e, a
    xor a
    inc e
_loop:
    dec e
    ret z
    add a, 1
    daa
    jr _loop

; --- Pieces ------------------------------------------------------------------

; Fill the table PIECES: for all pieces and rotations, 4 times: 16 * Y + X, and the tile.
; Then do the same for the letters of LOGO, with 32 * Y + X.  Each has the number of its
; blocks before them, and a 0 follows the last one.
prepare_pieces:
    ; The offsets of kicks for the opposite direction.
    ld hl, kicks
    ld de, KICKS_BACK
    ld b, 64
_kick:
    ld a, (hl)
    neg
    ld (de), a
    inc hl
    inc de
    djnz _kick
    ld hl, shapes
    ld de, PIECES
    ld c, $10
_piece:
    push de
    ld b, 4
_first:
    ld a, (hl)
    inc hl
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    djnz _first
    ex (sp), hl                     ; HL = the rotation before.
    ld b, 12                        ; 3 more rotations.
_block:
    ld a, (hl)
    inc hl
    inc hl
    push bc
    ld b, a
    ld a, c
    cp PIECE_O * 16
    ld a, b
    jr z, _store
    ; X = size - 1 - Y, Y = X
    rrca
    rrca
    rrca
    rrca
    ld b, a
    and $0F
    neg
    add a, a
    add a, b
    add a, 2
    ld b, a
    ld a, c
    cp PIECE_I * 16
    ld a, b
    jr nz, _store
    inc a                           ; The box of the I is larger.
_store:
    pop bc
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    djnz _block
    pop hl
    ld a, c
    add a, $10
    ld c, a
    cp $80
    jr nz, _piece
    push hl
    ld ix, PIECES
    ld e, 28
    ld c, 16
_links:
    ld b, 4
    call link_blocks
    dec e
    jr nz, _links
    pop hl
    ; Letters.
    ld de, LOGO
_letter:
    ld a, (hl)
    ld (de), a
    or a
    ret z
    inc hl
    inc de
    push de
    pop ix
    ld b, a
    ld c, (hl)                      ; Tile.
    inc hl
    push bc
    ld b, (hl)                      ; Position.
    inc hl
    push hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a                         ; Shape.
_line:
    ld iyh, 3
_cell:
    srl h
    rr l
    jr nc, _gap
    ld a, b
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
_gap:
    inc b
    dec iyh
    jr nz, _cell
    ld a, b
    add a, 32 - 3
    ld b, a
    ld a, h
    or l
    jr nz, _line
    pop hl
    inc hl
    inc hl
    pop bc
    ld c, 32
    push de
    call link_blocks
    pop de
    jr _letter

; Connect the B blocks at IX, whose tiles have no links yet, and go on to the end of them.
; C = difference between the positions of two rows.  Keeps C, E and HL.
link_blocks:
    push hl
    push ix
    pop hl
    ld d, b
_from:
    push bc
    push hl
    ld b, d
_to:
    ld a, (hl)
    inc hl
    inc hl
    sub (ix)
    dec a
    jr nz, _not_right
    set LINK_RIGHT, (ix + 1)
_not_right:
    inc a
    inc a
    jr nz, _not_left
    set LINK_LEFT, (ix + 1)
_not_left:
    dec a
    cp c
    jr nz, _not_down
    set LINK_DOWN, (ix + 1)
_not_down:
    neg
    cp c
    jr nz, _not_up
    set LINK_UP, (ix + 1)
_not_up:
    djnz _to
    pop hl
    pop bc
    inc ix
    inc ix
    djnz _from
    pop hl
    ret

; --- Tiles -------------------------------------------------------------------

; Prepare all blocks for playfields with cells of A pixels, 12 or 8.
;
; Pieces have a white outline, and a gap of one pixel to the right and below.  Both are left
; out between blocks of the same piece.  A row of a block is a word with its last column in
; bit 15.
build_tiles:
    ld (tile_size), a
    ld iy, TILES
    xor a
_tile:
    ld (tile), a
    cp TILE_PLAIN
    jr nc, _piece
    add a, 9                        ; Tiles without outlines come last.
    jr _source
_piece:
    sub $10
    jr nc, _type
    xor a
_type:
    rrca
    rrca
    rrca
    rrca
    and $0F
_source:
    ld de, 24
    ld ix, patterns
_find:
    or a
    jr z, _found
    add ix, de
    dec a
    jr _find
_found:
    ld b, a                         ; Row.
_row:
    ld l, (ix)
    ld h, (ix + 1)
    ld a, (tile_size)
    cp 8
    jr nz, _outline
    ; Small blocks are the 8 x 8 pixels in the middle of the large ones.
    ld l, (ix + 4)
    ld h, (ix + 5)
    add hl, hl
    add hl, hl
_outline:
    ld a, (tile)
    cp $10
    call nc, tile_outline
    ld a, (tile_size)
    cp 8
    jr z, _store
    ld a, h                         ; H = lower 8 pixels.
    rept 4
    add hl, hl
    endm
    rept 4
    rrca
    endm
    and $0F
    ld l, h
    ld h, a
    ld (iy), l
    inc iy
_store:
    ld (iy), h
    inc iy
    inc ix
    inc ix
    inc b
    ld a, (tile_size)
    cp b
    jr nz, _row
    ld a, (tile)
    inc a
    cp TILE_COUNT
    jp nz, _tile
    ret

; Add the outline to row B, in HL, of the current tile.
tile_outline:
    ld c, a
    ; DE = all pixels, with the gap if there is one.
    ld de, $FFF0
    ld a, (tile_size)
    cp 8
    jr nz, _large
    ld e, 0
_large:
    bit LINK_RIGHT, c
    jr nz, _left
    res 7, d
    res 7, h
    set 6, h
_left:
    bit LINK_LEFT, c
    call z, tile_left
    ld a, b
    or a
    jr nz, _bottom
    bit LINK_UP, c
    jr nz, _corners
_line:
    ld a, h
    or d
    ld h, a
    ld a, l
    or e
    ld l, a
    jr _done
_bottom:
    ld a, (tile_size)               ; Rows from the end: 2 or 1.
    sub b
    cp 3
    jr nc, _done
    bit LINK_DOWN, c
    jr nz, _corners
    dec a
    jr nz, _line
    ld hl, 0
    jr _done
_corners:
    ; Two links around a corner, and nothing in between, except for the O.
    ld a, c
    and $F0
    cp PIECE_O * 16
    jr z, _done
    bit LINK_LEFT, c
    call nz, tile_left
    bit LINK_RIGHT, c
    jr z, _done
    set 6, h
    set 7, h
    ld a, (tile_size)
    dec a
    cp b
    jr nz, _done
    res 7, h
_done:
    ; The ghost is dotted.
    ld a, c
    cp TILE_GHOST
    ret c
    ld a, $AA
    bit 0, b
    jr z, _dots
    cpl
_dots:
    ld d, a
    and h
    ld h, a
    ld a, d
    and l
    ld l, a
    ret

; Set the first pixel of the row.
tile_left:
    ld a, (tile_size)
    cp 8
    jr z, _small
    set 4, l
    ret
_small:
    set 0, h
    ret

; --- Helpers -----------------------------------------------------------------

; A = random number below A.  Keeps everything else.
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

; Add the BCD number HL to the 4 bytes at DE.
add_bcd:
    ld a, (de)
    add a, l
    daa
    ld (de), a
    inc de
    ld a, (de)
    adc a, h
    daa
    ld (de), a
    ld b, 2
_carry:
    inc de
    ld a, (de)
    adc a, 0
    daa
    ld (de), a
    djnz _carry
    ret

; Add the BCD number A to the 2 bytes at HL.
add_short:
    add a, (hl)
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret

include "../library/random.asm"
include "../library/reverse_bits.asm"
include "game.asm"
include "cpu.asm"
include "menus.asm"
include "sound.asm"
include "data.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
