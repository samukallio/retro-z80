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
    xor a
    out ($08), a                    ; No sound.
    ld hl, packed
    ld de, BUFFER
    ld ix, -1                       ; Last offset, negative.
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
get_gamma_next:
    call get_bit
    ret c
get_gamma_rest:
    call get_bit
    rl c
    rl b
    jr get_gamma_next

; The game is unpacked: move it into place, clear its variables, and start it.
finish:
    ld hl, BUFFER
    ld de, 0
    ld b, $30                       ; C is 0.
    ldir
    ld hl, VARS
    ld de, VARS + 1
    ld (hl), c
    dec c
    ldir
    ld hl, switch_code
    ld de, SWITCH
    push de
    ld c, 5
    ldir
    ret

switch_code:
    out ($1C), a                    ; Replace the ROM with the RAM.
    jp 0

if $ > $0066
    .error "No room for the interrupt handler"
endif
    ds $0066 - $
nmi:
    retn

; The stream alternates between literals and copies, and starts with literals:
;
;   <length> <bytes>                literals
;   0 <length>                      copy again with the same offset
;   1 <high + 1> <low, 7 bits> <length - 1>     copy with a new offset
;
; After literals follows a copy of either kind.  After a copy, a 0 means literals,
; and a 1 is the start of a copy with a new offset.  Bit 0 of the byte with the
; low part of the offset (less 1) is already the first bit of the length.  A high
; part of 256 ends the stream.
unpack:
_literals:
    call get_gamma
    ldir
    call get_bit
    jr c, _new
    call get_gamma
_copy:
    push hl
    push ix
    pop hl
    add hl, de
    ldir
    pop hl
    call get_bit
    jr nc, _literals
_new:
    call get_gamma
    dec b
    jr z, finish
    ld b, c
    dec b
    ld c, (hl)
    inc hl
    srl b
    rr c
    ex af, af'
    ld a, b
    cpl
    ld b, a
    ld a, c
    cpl
    ld c, a
    ex af, af'
    push bc
    pop ix
    ld bc, 1
    call nc, get_gamma_rest
    inc bc
    jr _copy

packed:
    incbin "build/game.lz"
