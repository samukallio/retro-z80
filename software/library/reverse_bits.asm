; Mirror the bits of A.  Keeps BC.
reverse_bits:
    push bc
    ld b, 8
_loop:
    rrca
    rl c
    djnz _loop
    ld a, c
    pop bc
    ret
