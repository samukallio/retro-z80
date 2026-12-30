; ============================================================================
;   Loader for SHRIKE: this is what is actually in the ROM.
;
;   Unpacks the game, which is larger than the ROM, into the RAM at $0000.
;   While the ROM is enabled, reads from $0000-$1FFF return the ROM, and writes go
;   to the RAM.  The unpacker has to read its own output, so it works at $4000,
;   and the result is copied down afterwards.
; ============================================================================

BUFFER:             equ $4000
VARS:               equ $3300
VARS_SIZE:          equ $0600
SWITCH:             equ $7F00

org $0000

    ld sp, $4000                    ; Above everything that is cleared.
    xor a
    out ($08), a                    ; No sound.
    ld hl, packed
    ld de, BUFFER
    ld ix, -1                       ; Offset of the last copy, negative.
    ld a, $80                       ; Empty bit buffer.

; The stream alternates between literals and copies, and starts with literals:
;
;   <length> <bytes>                literals
;   0 <length>                      copy again with the same offset
;   1 <high + 1> <low, 7 bits> <length - 1>     copy with a new offset
;
; After literals follows a copy of either kind.  After a copy, a 0 means literals,
; and a 1 is the start of a copy with a new offset.  Bit 0 of the byte with the
; low part of the offset (less 1) is already the first bit of the length.  A high
; part of 256 ends the stream.  The bits of the offset are inverted, except for those
; that say whether another one follows, because that makes it negative.
_literals:
    call get_length
    ldir
    call get_bit
    jr c, _new
    call get_length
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
    ld c, $FE
    call get_gamma
    inc c                           ; C = -(high + 1), and carry is set.
    jr z, finish
    ld b, c
    ld c, (hl)
    inc hl
    rr b
    rr c
    push bc
    pop ix                          ; IX = -offset
    ld bc, 1
    call nc, get_gamma_rest
    inc bc
    jr _copy

; BC = number in interlaced Elias gamma code.
get_length:
    ld bc, 1
get_gamma:
    call get_bit
    ret c
get_gamma_rest:
    call get_bit
    rl c
    rl b
    jr get_gamma

; Next bit into carry.
get_bit:
    add a, a
    ret nz
    ld a, (hl)
    inc hl
    rla
    ret

    ; The vertical blank interrupt comes while the game is unpacked.
    ds $0066 - $
nmi:
    retn

; The game is unpacked: move it into place, clear its variables, and start it.
finish:
    ld hl, BUFFER
    ld de, 0
    ld bc, $3000
    ldir
    ld hl, VARS                     ; Also the objects and the status line.
    ld de, VARS + 1
    ld (hl), c
    ld bc, VARS_SIZE - 1
    ldir
    ld hl, switch_code
    ld de, SWITCH
    push de
    ld c, 5                         ; B is 0.
    ldir
    ret

switch_code:
    out ($1C), a                    ; Replace the ROM with the RAM.
    jp 0

packed:
    incbin "build/game.lz"
