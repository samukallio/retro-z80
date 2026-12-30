; ============================================================================
;   Loader for PLUMB BOB: this is what is actually in the ROM.
;
;   Unpacks the game, which is larger than the ROM, into the RAM at $0000.
;   While the ROM is enabled, reads from $0000-$1FFF return the ROM, and writes go
;   to the RAM.  The unpacker has to read its own output, so it works at $4000,
;   and the result is copied down afterwards.
; ============================================================================

BUFFER:             equ $4000
VARS:               equ $6B00
SWITCH:             equ $7F00

org $0000

    ld sp, $4000
    ; Clear the variables of the game, before its interrupt handler runs.
    ld hl, VARS
    ld de, VARS + 1
    ld bc, 255
    ld (hl), 0
    ldir
    xor a
    out ($08), a                    ; No sound.
    ld hl, packed
    ld de, BUFFER
    ld a, $80                       ; Empty bit buffer.
    jr unpack

; Next bit into carry.
get_bit:
    add a, a
    ret nz
    ld a, (hl)
    inc hl
    rla
    ret

; BC = number in interlaced Elias gamma code.
get_gamma:
    ld bc, 1
_loop:
    call get_bit
    ret c
    call get_bit
    rl c
    rl b
    jr _loop

    ds $0066 - $
nmi:
    retn

; The stream consists of
;   0 <byte>                            a literal
;   1 1 <length>                        copy again with the same offset
;   1 0 <offset high + 1> <offset low> <length - 1>     copy (offset is less 1)
; and ends with an offset high byte over $FF.  IX = last offset.
unpack:
_next:
    call get_bit
    jr c, _match
    ldi
    jr _next
_match:
    call get_bit
    jr c, _again
    call get_gamma
    dec bc
    inc b
    dec b
    jr nz, _done                    ; End mark.
    ld b, c
    ld c, (hl)
    inc hl
    push bc
    pop ix
    call get_gamma
    inc bc
    jr _copy
_again:
    call get_gamma
_copy:
    push hl
    push ix
    pop hl
    ex de, hl
    push hl
    scf
    sbc hl, de
    pop de
    ldir
    pop hl
    jr _next

_done:
    ld hl, BUFFER
    ld de, 0
    ld bc, $3000
    ldir
    ld hl, switch_code
    ld de, SWITCH
    ld bc, 5
    ldir
    jp SWITCH

switch_code:
    out ($1C), a                    ; Replace the ROM with the RAM.
    jp 0

packed:
    incbin "build/game.lz"
