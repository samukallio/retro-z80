; ============================================================================
;   Loader for HULL DOWN: this is what is actually in the ROM.
;
;   Unpacks the game and starts it in the RAM at $0000, like ../library/loader.asm, but with
;   a packer that makes it smaller: see tools/squeeze.py for the format.  This takes the
;   Z80 a few seconds.
;
;   Until the switch in finish, it only writes to the RAM below $4000, and never reads it: the
;   ROM covers all of it.
; ============================================================================

BUFFER:             equ $4000       ; What goes to $0000: the unpacked game (up to $3400),
STACK_TOP:          equ $7600       ; the stack and the next two pages, which do not matter there,
CHANCES:            equ STACK_TOP   ; 2 pages: the chance of a 1 in every context, out of 256,
LITERALS:           equ CHANCES + 256
VARS:               equ $7800       ; and zeros for the variables, up to the record.
VARS_SIZE:          equ $0600

; Contexts
AFTER_LITERAL:      equ 0
SAME_OFFSET:        equ 1
AFTER_MATCH:        equ 2
OFFSETS:            equ 3
LENGTHS:            equ 40

org $0000

    ld iy, BUFFER                   ; First, because the interrupt handler uses it.
    ld sp, STACK_TOP
    xor a
    out ($08), a                    ; No sound.
    ; An empty screen
    ld hl, $C000
    ld de, $C001
    ld bc, $1FFF
    ld (hl), l
    ldir
    ld hl, CHANCES
    ld de, CHANCES + 1
    ld b, 2
    ld (hl), $80
    ldir
    ld (hl), c                      ; HL = VARS, and BC = 0.
    ld b, VARS_SIZE / 256
    ldir
    ld a, $80                       ; A' = the next bits of the packed game, and a 1 after them.
    ex af, af'
    ld h, c                         ; HL = state of the decoder.
    ld l, c
    ld ix, packed
after_literal:
    ld e, AFTER_LITERAL
next:
    ld d, CHANCES / 256
    call get_bit
    jr c, match
    ld d, LITERALS / 256
    ld e, 1
_bit:
    call get_bit
    rl e
    jr nc, _bit
    ld (iy + 0), e
    inc iy
    jr after_literal

; HL' = number with the contexts from DE on.
get_number:
    exx
    ld hl, 1
_digit:
    exx
    call get_bit
    inc e
    ret nc
    call get_bit
    inc e
    exx
    adc hl, hl
    jr _digit

    ds $0066 - $
; The vertical blank interrupt shows how far it is, with a line that grows.
nmi:
    push af
    push hl
    ld a, iyh
    srl a
    ld l, a
    ld h, $CF
    ld (hl), $FF
    ld a, ($DD00)                   ; The screen starts here.
    pop hl
    pop af
    retn

match:
    ld a, e
    or a
    jr nz, _new
    inc e                           ; SAME_OFFSET
    call get_bit
    jr c, _same
_new:
    ld e, OFFSETS
    call get_number
    exx
    dec hl
    ld a, h
    or l
    jr z, finish
    ex de, hl                       ; DE' = offset
    exx
_same:
    ld e, LENGTHS
    call get_number
    exx
    ld b, h
    ld c, l
    inc bc
    push de
    push iy
    pop hl
    push hl
    sbc hl, de                      ; Carry is 0.
    pop de
    ldir
    push de
    pop iy
    pop de
    exx
    ld e, AFTER_MATCH
    jr next

MULTIPLY_BIT macro
    local zero
    add hl, hl
    jr nc, zero
    add hl, de
zero:
    endm

; Carry = the next bit, with the context at DE.  Changes A and BC.
refill:
    ex af, af'
    add a, a
    jr nz, _some
    ld a, (ix + 0)
    inc ix
    adc a, a
_some:
    adc hl, hl
    ex af, af'
get_bit:
    bit 7, h
    jr z, refill
    ld a, (de)
    ld b, a
    ld a, l
    sub b                           ; This is the bit.
    jr c, _one
    ld l, a
    xor a                           ; B = chance of what it is.
    sub b
    ld b, a
    call _learn
    neg
    ld (de), a
    call _multiply
    or a
    ret
_one:
    call _learn
    ld (de), a
    call _multiply
    scf
    ret
_learn:
    ; A = B, a little more likely
    ld a, 15                        ; With 16, a chance could get stuck.
    sub b
    rlca
    rlca
    rlca
    and 7
    add a, b
    ret
_multiply:
    ; HL = H * B + L: the new state
    push de
    ld e, b
    xor a
    ld d, a
    ld b, a
    ld c, l
    ld l, a
    add hl, hl                      ; Bit 7 of H is always set.
    add hl, de
    rept 7
    MULTIPLY_BIT
    endm
    add hl, bc
    pop de
    ret

; The game is unpacked: move it into place, with its variables, and start it.
finish:
    ld hl, BUFFER
    ld d, l
    ld e, l
    ld bc, VARS + VARS_SIZE - BUFFER
    ldir
    ; Replace the ROM with the RAM and start again: this code is on the stack.
    ld h, c                         ; BC is 0.
    ld l, $C7                       ; rst 0
    push hl
    ld hl, $1CD3                    ; out ($1C), a
    push hl
    jp STACK_TOP - 4

packed:
    incbin "build/game.squeezed"
