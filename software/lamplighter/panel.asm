; --- Text and the panel ------------------------------------------------------
;
; The six rows of cells below the level are only in the VRAM.  The interrupt handler writes characters there
; when it has no picture to send.  GLYPHS is its queue: address in the VRAM, and address of 8 bytes.

; Put the 8 bytes at DE at row B, column C, and go to the next column.  Keeps the rest, except for A.
put_glyph:
    push hl
_full:
    ld a, (glyphs_in)
    ld l, a
    add a, 4
    ld h, a
    ld a, (glyphs_out)
    cp h
    jr z, _full                     ; Until the interrupt handler has made room.
    ld h, GLYPHS / 256
    ld (hl), c                      ; The address is row * 256 + column.
    inc l
    ld a, b
    add a, VRAM / 256
    ld (hl), a
    inc l
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld a, l
    ld (glyphs_in), a
    inc c
    pop hl
    ret

; Character A.
put_char:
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
    ex de, hl
    call put_glyph
    pop de
    pop hl
    ret

; Tile A.
put_picture:
    push hl
    push de
    call tile_address
    ex de, hl
    call put_glyph
    pop de
    pop hl
    ret

; Print the text at HL, up to the 0, at row B, column C.  HL = address after it.
print:
    ld a, (hl)
    inc hl
    or a
    ret z
    call put_char
    jr print

; Print it in the middle of row B.
print_centred:
    push hl
    ld c, 33
_count:
    ld a, (hl)
    inc hl
    dec c
    or a
    jr nz, _count
    pop hl
    srl c
    jr print

; Print A as a number with one or two digits.
print_number:
    ld d, "0" - 1
_ten:
    inc d
    sub 10
    jr nc, _ten
    add a, "0" + 10
    ld e, a
    ld a, d
    cp "0"
    call nz, put_char
    ld a, e
    jr put_char

; The two BCD digits of A.
print_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and 15
    add a, "0"
    jr put_char

; Make the rows from B on empty, E of them.
clear_rows:
    ld c, 0
_cell:
    ld a, " "
    call put_char
    ld a, c
    cp CELL_COLUMNS
    jr nz, _cell
    inc b
    dec e
    jr nz, clear_rows
    ret

; Wait until all characters are on the screen.
wait_glyphs:
    ld hl, glyphs_in
    ld a, (glyphs_out)
    cp (hl)
    jr nz, wait_glyphs
    ret

PANEL_ROW:          equ 26
STATUS_ROW:         equ 27
HINT_ROW:           equ 29

; Draw the panel of a level.
draw_panel:
    ld hl, panel_shown
    ld b, PANEL_ITEMS
_unknown:
    ld (hl), 255
    inc hl
    djnz _unknown
    ld b, PANEL_ROW
    ld e, 6
    call clear_rows
    ld bc, STATUS_ROW * 256 + 12
    ld a, TILE_VIAL
    call put_picture
    ld c, 17
    ld a, TILE_COIN
    call put_picture
; The two lines of text below it.
draw_hint:
    ld b, HINT_ROW
    ld e, 3
    call clear_rows
    ld hl, (level_hint)
    ld b, HINT_ROW
    call print_centred
    inc b
    inc b
    jp print_centred

; Draw the parts of the panel that have changed.
panel_work:
    ld a, (no_thief)
    or a
    ret nz
    ld hl, panel_shown
    ld bc, STATUS_ROW * 256 + 4
    ; Hidden, in the light, or seen?
    ld a, (thief_lit)
    ld d, a
    ld a, (watched)
    cp ALARM_GLIMPSE
    jr c, _eye
    ld d, 2
_eye:
    ld a, d
    call _changed
    call nz, _draw_eye
    ld a, (vials)
    ld c, 14
    call _changed
    call nz, print_number
    ld a, (coins)
    ld c, 19
    call _changed
    call nz, _draw_coins
    ld a, (has_key)
    ld c, 23
    call _changed
    ld d, TILE_KEY
    call nz, _draw_one
    ld a, (has_treasure)
    ld c, 25
    call _changed
    ld d, TILE_GEM
    call nz, _draw_one
    ld a, (lives)
    ld c, 27
    call _changed
    ret z
    ld d, a
    ld e, 4
_life:
    ld a, d
    or a
    ld a, TILE_BLANK
    jr z, _none
    dec d
    ld a, TILE_LIFE
_none:
    call put_picture
    dec e
    jr nz, _life
    ret
; Has the value at HL changed?  It is A now.
_changed:
    cp (hl)
    ld (hl), a
    inc hl
    ret
_draw_one:
    or a
    ld a, d
    jp nz, put_picture
    ld a, TILE_BLANK
    jp put_picture
_draw_coins:
    call print_number
    ld a, "/"
    call put_char
    ld a, (coins_all)
    jp print_number
_draw_eye:
    push hl
    push bc
    ld e, a
    push de
    add a, a
    add a, a
    add a, TILE_EYE0
    ld bc, STATUS_ROW * 256 + 1
    call _two
    ld bc, 256 * (STATUS_ROW + 1) + 1
    call _two
    pop de
    ; A word as well
    ld a, e
    ld hl, text_eyes
    call find_text
    pop bc
    push bc
    call print
    pop bc
    pop hl
    ret
_two:
    call _half
_half:
    push af
    call put_picture
    pop af
    inc a
    ret

; HL = text A of those at HL.
find_text:
    or a
    ret z
    ld b, a
    xor a
_text:
    cp (hl)
    inc hl
    jr nz, _text
    djnz _text
    ret

; --- Whole screens -----------------------------------------------------------

; Show all of SHADOW, 3 rows of cells in each vertical blank.
show_all:
    ld h, SHADOW / 256
    ld a, CELL_ROWS
; Copy A pages from H to the VRAM, from its start on.
show_pages:
    ld d, VRAM / 256
_page:
    ld c, a
    ld a, (frame_count)
    ld b, a
_wait:
    ld a, (frame_count)
    cp b
    jr z, _wait
    ld a, c
    ld c, 3
_copy:
    push bc
    ld l, 0
    ld e, l
    ld bc, 256
    ldir
    pop bc
    dec a
    jr z, _done
    dec c
    jr nz, _copy
_done:
    ld bc, (VRAM)                   ; The picture starts there.
    or a
    jr nz, _page
    ld a, (frame_count)
    ld (shown), a
    ret

; An empty screen.  Also clears SHADOW.
clear_screen:
    call wait_glyphs
    ld hl, SHADOW
    ld bc, CELL_ROWS * 256
    call clear_memory
    call show_all
    ld b, PANEL_ROW
    ld e, 6
    jp clear_rows
