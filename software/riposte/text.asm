; --- Texts and pictures --------------------------------------------------------

; Print the text at DE in row B, byte column C.  C is the next column then, and DE the address of
; the 0 at the end.
print:
    ld a, (de)
    or a
    ret z
    push de
    call print_char
    pop de
    inc de
    jr print
print_char:
    push bc
    call glyph
    call shadow_address
    ld b, 8
_row:
    ld a, (de)
    inc de
    ld (hl), a
    call next_row
    djnz _row
    pop bc
    ld de, $0801
    call mark_area
    inc c
    ret

; DE = pixels of the character A.
glyph:
    sub 32
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex de, hl
    ret

; A = length of the text at DE.
text_length:
    push de
    ld l, -1
_next:
    inc l
    ld a, (de)
    inc de
    or a
    jr nz, _next
    ld a, l
    pop de
    ret

; Show the text at DE in large letters above the fencers, or nothing if D = 0.
MESSAGE_ROW:        equ 22
message:
    ld b, MESSAGE_ROW
big_text:
    push bc
    push de
    ; Clear the rows.
    ld c, 0
    call shadow_address
    ld d, h
    ld e, l
    inc de
    ld bc, 16 * 32 - 1
    ld (hl), 0
    ldir
    pop de
    pop bc
    ld a, d
    or a
    jr z, _shown
    call text_length
    ld c, a
    ld a, 16
    sub c
    ld c, a
_next:
    ld a, (de)
    or a
    jr z, _shown
    push de
    push bc
    call glyph
    call shadow_address
    ld b, 8
_row:
    push bc
    ld a, (de)
    inc de
    push de
    ld c, a
    call _double
    ld e, a
    ld a, c
    rrca
    rrca
    rrca
    rrca
    call _double                    ; E, A = both bytes
    ld d, a
    push hl
    ld (hl), e
    inc hl
    ld (hl), d
    dec hl
    call next_row
    ld (hl), e
    inc hl
    ld (hl), d
    pop hl
    call next_row
    call next_row
    pop de
    pop bc
    djnz _row
    pop bc
    pop de
    inc c
    inc c
    inc de
    jr _next
_shown:
    ld c, 0
    ld de, $1020
    jp mark_area
; A = the lower 4 bits of A, twice as wide
_double:
    push hl
    and 15
    ld hl, doubled
    call add_hl_a
    ld a, (hl)
    pop hl
    ret

; HL = text number A after the one at HL.
find_text:
    or a
    ret z
    ld b, a
_char:
    ld a, (hl)
    inc hl
    or a
    jr nz, _char
    djnz _char
    ret

; Mark the whole picture, and everything from now on.
show_screen:
    xor a
    ld (marks_off), a
    ld bc, 0
    ld de, $8020
    call mark_area
    ld b, $80
    call mark_area
    jp flush
; Until then, nothing is marked.
hide_screen:
    ld a, 1
    ld (marks_off), a
    ret

; Print the page at DE.
print_page:
    ld a, (de)
    inc de
    cp 255
    ret z
    ld b, a
    ld a, (de)
    inc de
    ld c, a
    call print
    inc de
    jr print_page

; Fill row B to B + D - 1 with the picture at HL, which is 8 bytes wide.
draw_tiles:
    push hl
    ld c, 0
    call shadow_address
    ex (sp), hl
    ld a, d
    pop de
    ld b, a
_row:
    push bc
    ld c, 4
_tile:
    push hl
    push bc
    ld bc, 8
    ldir
    pop bc
    pop hl
    dec c
    jr nz, _tile
    ld bc, 8
    add hl, bc
    pop bc
    djnz _row
    ret

; Invert the star around column B, row C.
draw_star:
    ld a, c
    sub 8
    ld c, a
    ld a, b
    sub 8
    ret c
    cp 232
    ret nc
    ld b, c
    ld c, a
    and 7
    ld (star_shift), a
    srl c
    srl c
    srl c
    push bc
    call shadow_address
    ld de, star
    ld b, 16
_row:
    push bc
    push hl
    ld a, (de)
    inc de
    ld l, a
    ld a, (de)
    inc de
    ld h, a
    ld (star_next), de
    ld c, 0
    ld a, (star_shift)
    or a
    jr z, _shifted
    ld b, a
_shift:
    add hl, hl
    rl c
    djnz _shift
_shifted:
    ex de, hl                       ; E, D, C = pixels
    pop hl
    push hl
    ld a, (hl)
    xor e
    ld (hl), a
    inc hl
    ld a, (hl)
    xor d
    ld (hl), a
    inc hl
    ld a, (hl)
    xor c
    ld (hl), a
    pop hl
    call next_row
    ld de, (star_next)
    pop bc
    djnz _row
    pop bc
    ld de, $1003
    jp mark_area
