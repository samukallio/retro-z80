; --- Start --------------------------------------------------------------------

; Reset: the ROM still covers the RAM below $4000, so that writes go to the RAM, and reads do not.  Copying
; an address to itself copies the ROM to the RAM: the program and its variables, up to the record.
; The interrupt handler already runs, with the variables in the ROM.
boot:
    xor a
    out (CONTROL_PORT), a           ; No sound.
    ld hl, VRAM                     ; An empty screen
    ld de, VRAM + 1
    ld bc, $1FFF
    ld (hl), l
    ldir
    ld h, l
    ld d, l
    ld e, l
    ld bc, RECORD
    ldir
    out (ROM_PORT), a               ; The RAM replaces the ROM.
    ld sp, STACK_TOP
    ; Select square waves.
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
    ; The record is still there after a reset.
    ld hl, (best)
    ld de, (best_check)
    add hl, de
    ld de, $A55A
    or a
    sbc hl, de
    jr z, _record
    ld hl, 0
    ld (best), hl
_record:
    call make_squares
    call make_sines
    ld a, (reached)                 ; The same for the campaign.
    ld hl, reached_check
    xor (hl)
    inc a
    jr z, _reached
    ld a, 1
    ld (reached), a
    cpl
    ld (hl), a
_reached:
    call clear_pictures
    jp title

; Clear both pictures, when nothing uses them: the screen is empty, and no text is on its way.
clear_pictures:
    ld hl, PICTURE0
    ld de, PICTURE0 + 1
    ld bc, $3FFF
    ld (hl), l
    ldir
    ld hl, PICTURE1                 ; Empty logs: the address after their ends.
    ld (logs), hl
    ld hl, $8000
    ld (logs + 2), hl
    ld a, PICTURE1 / 256
    ld (picture), a
    ret

; Fill the table: N * N / 4 for 0 to 511, with the high bytes 512 bytes after the low ones.
make_squares:
    ld hl, SQUARES
    ld de, 0                        ; The square,
    ld bc, 1                        ; and N + 1.
_next:
    ld (hl), e
    set 1, h
    ld (hl), d
    res 1, h
    inc hl
    push hl
    ld h, b
    ld l, c
    srl h
    rr l
    add hl, de
    ex de, hl
    pop hl
    inc bc
    bit 1, b
    jr z, _next
    ret

; Fill the table of the sines by turning a vector: every step adds a part of one coordinate to
; the other one.
SINE_STEP:          equ 1609
COS_START:          equ 65527       ; Half a step ahead of the sine, less the rounding errors.
make_sines:
    ld iy, sines
    ld hl, 0
    ld de, COS_START
    ld b, 65
_next:
    push bc
    ld (iy + 0), l
    ld (iy + 1), h
    inc iy
    inc iy
    push de
    push hl
    ld hl, SINE_STEP
    call multiply_unsigned
    pop de
    add hl, de
    ex (sp), hl
    pop de
    push de
    push hl
    ld hl, SINE_STEP
    call multiply_unsigned
    ex de, hl
    pop hl
    or a
    sbc hl, de
    ex de, hl
    pop hl
    pop bc
    djnz _next
    ret
