; Read the first controller into input_state (held buttons) and input_pressed (those that have
; just been pressed), 1 byte each.  Changes AF, BC and HL.
read_input:
    in a, (INPUT_LATCH_PORT)
    ld b, 8
_bit:
    in a, (INPUT_DATA_PORT)
    rra
    rl c
    djnz _bit
    ld a, c
    cpl
    ld hl, input_state
    ld c, (hl)
    ld (hl), a
    ld b, a
    ld a, c
    cpl
    and b
    ld (input_pressed), a
    ret
