; Decrease (HL) down to 0.  Z is set if it is 0 now.
count_down:
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret
