; The upper half of the ROM, which can always be read: code that is not needed during a race, and all
; data.  It cannot use anything of the game itself, because it is assembled first.

include "memory.asm"

org $8000

; --- Start -------------------------------------------------------------------

; Called once.  The variables are already 0.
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
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, LIST - SHADOW - 1
    ld (hl), 0
    ldir
    ld hl, PAGES
    ld de, PAGES + 1
    ld bc, P_LOOKS * 256 - PAGES - 1
    ld (hl), 0
    ldir
    call make_shifts
    ; Distance of the lines, in 1/256 block.
    ld hl, line_distances
    ld e, 0
_distance:
    ld d, P_ZLOW
    ld a, (hl)
    ld (de), a
    inc hl
    inc d
    ld a, (hl)
    ld (de), a
    inc hl
    inc e
    ld a, e
    cp LINES
    jr nz, _distance
    ld hl, P_ZLOW * 256
    ld de, group_table
_group:
    ld a, (hl)
    ld (de), a
    inc h
    inc e
    ld a, (hl)
    ld (de), a
    dec h
    inc e
    ld a, l
    add a, 4
    ld l, a
    cp LINES
    jr nz, _group
    ; Styles: pairs of a number of lines and a style, for every table.
    ld hl, look_runs
    ld d, P_LOOKS
_look:
    ld e, 0
_run:
    ld b, (hl)
    inc hl
    ld a, (hl)
    inc hl
_same:
    ld (de), a
    inc e
    djnz _same
    ld a, e
    cp LINES
    jr nz, _run
    inc d
    ld a, d
    cp P_MARKER + 1
    jr nz, _look
    ; Rows
    ld e, TOP_ROW
_row:
    ld a, e
    rrca
    rrca
    rrca
    ld c, a
    and $E0
    ld d, P_ROWLOW
    ld (de), a
    ld a, c
    and $1F
    or SHADOW / 256
    inc d
    ld (de), a
    ld a, e
    and 1
    add a, P_EDGES
    inc d
    ld (de), a
    xor a
    ld d, P_DASH
    ld a, $1F                       ; None
    ld (de), a
    ld a, STYLE_NONE
    inc d
    ld (de), a                      ; STYLE_NONE
    inc e
    jr nz, _row
    ; The line in the middle: 1 to 4 pixels wide, in 8 positions.
    ld hl, P_DASHES * 256
    ld de, 1
_width:
    push de
    push hl
    ld b, 8
_position:
    ld (hl), e
    inc l
    ld (hl), d
    ld a, l
    add a, 31
    ld l, a
    sla e
    rl d
    djnz _position
    pop hl
    inc l
    inc l
    pop de
    sla e
    inc e
    bit 4, e
    jr z, _width
    ld hl, P_WIDTH * 256 + TOP_ROW
_row_width:
    ld a, l
    sub 255 - HORIZON
    jr nc, _positive
    xor a
_positive:
    rlca
    rlca
    rlca
    and 3
    add a, a
    ld (hl), a
    inc l
    jr nz, _row_width
    ret

; Tables for bytes that are rotated by 1, 3, 5 and 7 bits.
make_shifts:
    ld hl, SHIFTS
_byte:
    ld h, SHIFTS / 256
    ld a, l
    rlca
_table:
    ld (hl), a
    rlca
    rlca
    inc h
    bit 2, h
    jr z, _table
    inc l
    jr nz, _byte
    ret

; Called at the start of a stage: prepare the ground HL, which has 2 bytes for every style.
load_ground:
    ld de, P_WIDTH * 256
    ld bc, STYLE_MARKER + 2
    ldir
    ; And 32 bytes after it the road.  Bit 0 is the row.
    ld hl, road_bytes
    ld de, P_WIDTH * 256 + 32
    ld c, STYLE_MARKER + 2
    ldir
    ; Edges.  The address has the bits 0000 00ER PPPS SSSB: edge, row, position, style and byte.  The masks are
    ; the same for both rows: the white pixels, and 2 pages after them those of the ground.
    ld hl, P_EDGES * 256
_page:
    ld a, h
    sub P_EDGES
    ld b, a
    and 1
    ld ixl, a                       ; Row
    ld a, b
    rra
    add a, edge_masks / 256 + 2
    ld ixh, a
_edge:
    ld a, l
    and $1E
    or ixl
    ld e, a
    ld d, P_WIDTH
    ld a, (de)
    ld b, a                         ; Ground
    set 5, e
    ld a, (de)
    ld c, a                         ; Road
    xor b
    ld b, a
    ld e, l
    ld d, ixh
    ld a, (de)
    and b
    xor c
    ld b, a
    dec d
    dec d
    ld a, (de)
    or b
    ld (hl), a
    inc l
    jr nz, _edge
    inc h
    ld a, h
    cp P_EDGES + 4
    jr nz, _page
    ; Draw all rows again.
    ld hl, P_STYLE * 256 + TOP_ROW
_row:
    ld (hl), STYLE_NONE
    inc l
    jr nz, _row
    ret

; Number of lines and style, for the lines from the front to the back.
look_runs:
    ; Dark ground with and without a line in the middle, and bright ground without and with
    ; it.  The order is that of block & 3.
    db 11, 1, 28, 3, 29, 5, 19, 7, 21, 6
    db 11, 0, 28, 2, 29, 4, 40, 6
    db 11, 8, 13, 10, 14, 12, 13, 14, 13, 16, 14, 18, 13, 20, 17, 6
    db 11, 9, 13, 11, 14, 13, 13, 15, 13, 17, 14, 19, 9, 21, 4, 20, 17, 6
    db 92, STYLE_MARKER, 16, STYLE_FAR

road_bytes:
    ds STYLE_MARKER
    db $55, $AA

upper_code_end:

include "data.asm"
