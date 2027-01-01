; --- Filling a span ----------------------------------------------------------
;
; The innermost loop of light.asm.  It changes its own code, so it is at the end of the program.
;
; IYL rows from address HL on (column 0), DE = their widths (128 - width), HL' = left end less half
; a step, DE' = its slope, IX and BC' = the same for the right end.

; An end has met a wall.  Or a flat ray that goes away from the other end has left the range of a
; byte: then it stays outside.
fill_stop_left:
    ld a, (limit_left + 1)
    exx
    bit 7, d
    jr nz, _wall
    ld a, 255
_wall:
    ld h, a
    ld l, $80
    exx
    jr fill_left
fill_stop_right:
    cp 192
    jr c, _wall
    exx
    bit 7, b
    exx
    ld a, 1
    jr nz, _outside
_wall:
    ld a, (limit_right + 1)
_outside:
    ld ixh, a
    ld ixl, $80
    jr fill_right

fill_rows:
    ld a, (de)
    inc e
    ld c, a                         ; C = left side of the circle
    neg
    ld b, a                         ; B = right side
    exx
    add ix, bc
    add hl, de
    ld a, h
    exx
limit_left:
    cp 0
    jr c, fill_stop_left
fill_left:
    cp c
    jr c, $ + 3
    ld c, a
    ld a, ixh
limit_right:
    cp 0
    jr nc, fill_stop_right
fill_right:
    cp b
    jr c, $ + 3
    ld a, b
    cp c                            ; The right end can be 0, so this comes before the next one.
    jr c, fill_next
    jr z, fill_next
    dec a                           ; A = last pixel, C = first pixel
fill_offset1:
    add a, 0
    ld b, a
    ld a, c
fill_offset2:
    add a, 0
    ld c, a
    push hl
    push de
    ld d, MASKS_RIGHT / 256
    ld e, b
    ld a, (de)
    ex af, af'                      ; Mask of the last byte
    dec d                           ; MASKS_LEFT
    ld e, c
    ld a, (de)
    ld c, a                         ; C = mask of the first byte
    dec d                           ; COLUMNS
    ld a, (de)
    ld e, b
    ld b, a
    ex de, hl
    sub (hl)                        ; Less the number of bytes after the first one
    ld l, a
    ld a, d
    or LIT / 256                    ; From both pictures to LIT.
    ld h, a
    ld a, b
    or e
    ld e, a
    ld a, l
    ld l, e
    add a, a
    jr z, fill_one
    add a, fill_chain_end - fill_jump
    ld (fill_jump - 1), a
    ld a, (de)
    xor (hl)
    and c
    ld c, a
    ld a, (de)
    xor c
    ld (de), a
    inc l
    inc e
    jr $
fill_jump:
    rept 16
    ldi
    endm
fill_chain_end: equ $ + 2
    ex af, af'
fill_last:
    ld c, a
    ld a, (de)
    xor (hl)
    and c
    ld c, a
    ld a, (de)
    xor c
    ld (de), a
    pop de
    pop hl
fill_next:
fill_step:
    ld bc, 0
    add hl, bc
    dec iyl
    jp nz, fill_rows
    jp fill_done
fill_one:
    ex af, af'
    and c
    jr fill_last
