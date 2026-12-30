; Pseudorandom number in A.  Keeps everything else.  The variable seed (2 bytes) must not be 0.
random:
    push hl
    ld hl, (seed)
    ld a, h
    rra
    ld a, l
    rra
    xor h
    ld h, a
    ld a, l
    rra
    ld a, h
    rra
    xor l
    ld l, a
    xor h
    ld h, a
    ld (seed), hl
    pop hl
    ret
