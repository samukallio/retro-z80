; --- Start -------------------------------------------------------------------

; Reset: the ROM still covers the RAM below $4000, so that writes go to the RAM, and reads do not.  Copying
; an address to itself copies the ROM to the RAM.  The variables of the interrupt handler have to be 0 before the
; first vertical blank, which does not come right after a reset.
boot:
    xor a
    out (CONTROL_PORT), a           ; No sound.
    ld hl, VARS
    ld de, VARS + 1
    ld bc, VARS_END - VARS - 1
    ld (hl), a
    ldir
    ld h, a
    ld l, a
    ld d, a
    ld e, a
    ld bc, CODE_LIMIT
    ldir
    out (ROM_PORT), a               ; The RAM replaces the ROM.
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
    ; The records are still there after a reset.
    call records_sum
    cp (hl)
    jr z, _records
    ld hl, RECORDS
    ld b, RECORDS_SIZE
_clear:
    ld (hl), 0
    inc hl
    djnz _clear
    call keep_records
_records:
    jp title

; RECORDS consists of the last level that can be chosen, the marks of all levels (see MARK_*), and a check sum.
; A = the right check sum, HL = address of the one that is there.
records_sum:
    ld hl, RECORDS
    ld b, RECORDS_SIZE - 1
    ld a, $5A
_add:
    rlca
    add a, (hl)
    inc hl
    djnz _add
    ret

keep_records:
    call records_sum
    ld (hl), a
    ret
