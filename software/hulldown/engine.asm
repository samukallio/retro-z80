; --- Numbers -----------------------------------------------------------------
;
; The world is 65536 units wide and deep, and wraps around.  160 units are about a metre.
; In front of the camera, a point has three coordinates, so that all sides of the window are at
; the same angle, and the tests for them need no multiplication:
;
;   X   to the right, in units of the world.  The window shows -Z to Z.
;   Y   up, twice as fine, or 320 per metre.  The window shows -Z to Z as well.
;   Z   forward, in units of 2 (80 per metre).
;
; On the screen, this is 128 + 128 * X / Z and 64 - 64 * Y / Z.

; DE = B * C, from a table with the quarters of the square numbers.  Changes HL and AF.
MUL8 macro
    local pos
    ld a, b
    sub c
    jr nc, pos
    neg
pos:
    ld l, a
    ld h, SQUARES / 256
    ld e, (hl)
    set 1, h
    ld d, (hl)
    ld a, b
    add a, c
    ld l, a
    ld a, SQUARES / 256
    adc a, 0
    ld h, a
    ld a, (hl)
    sub e
    ld e, a
    set 1, h
    ld a, (hl)
    sbc a, d
    ld d, a
    endm

mul8:
    MUL8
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

; HL = HL * factor, where DE points to the factor: a fraction of 65536 (2 bytes), and the sign
; in bit 7 of the third byte.  HL has a sign as well.  Changes everything except for IY.
multiply:
    ex de, hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    ld a, (hl)
    xor d
    push af                         ; Sign of the result.
    bit 7, d
    jr z, _positive
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
_positive:
    ex de, hl
    ld d, b
    ld e, c
    call multiply_unsigned
    pop af
    rla
    ret nc
; HL = -HL
negate:
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret

; HL = HL * DE / 65536, without signs.  Changes everything except for IY.
multiply_unsigned:
    ld b, d
    ld c, e
    push hl
    pop ix
    push bc
    ld c, h
    MUL8                            ; High bytes
    pop bc
    push de
    ld a, c
    ex af, af'
    ld c, ixl
    MUL8
    ex af, af'
    ld c, a
    ld a, d                         ; Only the upper byte of both others is needed.
    ex af, af'
    ld b, ixh
    MUL8
    ex af, af'
    pop hl
    add a, d
    ld e, a
    ld a, 0
    adc a, a
    ld d, a
    add hl, de
    ret

; Write the factor for the cosine of the angle HL to DE, and the sine after it: see multiply.
; A full turn is 65536.  Keeps nothing except for IX and IY.
cos_sin:
    push hl
    ld a, h
    add a, $40
    ld h, a
    call sine
    pop hl
sine:
    push de
    push hl                         ; Sign
    bit 6, h
    jr z, _rising
    call negate
    ld a, h
    and $3F
    or l
    jr nz, _rising
    ld a, $40
    jr _index
_rising:
    ld a, h
    and $3F
_index:
    ld c, l
    add a, a
    ld hl, sines
    call add_hl_a
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    or a
    sbc hl, de
    ld a, h
    ld b, l
    push af
    call mul8
    pop af
    ld l, d
    ld h, 0
    or a
    jr z, _add
    ld b, a
    push hl
    call mul8
    pop hl
    add hl, de
_add:
    pop de
    add hl, de
    ld b, h
    ld c, l
    pop af                          ; A = high byte of the angle.
    pop hl
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
    ld (hl), a
    inc hl
    ex de, hl
    ret

; --- Points ------------------------------------------------------------------
;
; A point takes 16 bytes: X, Y and Z, 2 bytes each, then these.

P_CODE:             equ 6           ; Sides of the window on which it is outside, or P_NEW.
P_SX:               equ 7           ; Where it is in the window, if it is not.
P_SY:               equ 8

P_NEW:              equ $20         ; Not known yet.  edge finds it out when it needs the point.
NEAR:               equ 1           ; Nearer than Z_NEAR.
OUT_LEFT:           equ 2
OUT_RIGHT:          equ 4
OUT_BOTTOM:         equ 8
OUT_TOP:            equ 16
FAR:                equ $80         ; Too far away: see far_limit.
Z_NEAR:             equ 128

; A point that was moved to a side of the window can be outside of it again by a rounding error.
TOLERANCE:          equ 4

; 8 bits of 256 * HL / DE, inverted, in A.  HL is smaller than DE.  Changes HL.
RATIO macro
    local one0, one1, one2, one3, one4, one5, one6, one7
    add hl, hl
    sbc hl, de
    jr nc, one0
    add hl, de
one0:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one1
    add hl, de
one1:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one2
    add hl, de
one2:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one3
    add hl, de
one3:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one4
    add hl, de
one4:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one5
    add hl, de
one5:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one6
    add hl, de
one6:
    rla
    add hl, hl
    sbc hl, de
    jr nc, one7
    add hl, de
one7:
    rla
    endm

; A = 128 * HL / DE, rounded.  HL is at most DE.  Changes HL.
ratio:
    or a
    sbc hl, de
    jr nc, _all
    add hl, de
    or a
    RATIO
    cpl
    srl a
    adc a, 0
    ret
_all:
    ld a, 128
    ret

; BC = 65536 * HL / DE.  HL is smaller than DE, which has 15 bits.  Changes AF and HL.
fraction:
    RATIO
    cpl
    ld b, a
    RATIO
    cpl
    ld c, a
    ret

; HL = HL * BC / 65536, where HL has a sign.  Keeps IX and IY.
scale:
    ld a, h
scale_17:                           ; The same, but the sign is that of A.
    push ix
    push af
    rla
    call c, negate
    ld d, b
    ld e, c
    call multiply_unsigned
    pop af
    pop ix
    rla
    ret nc
    jp negate

; Find out where the point at HL is.  HL is a multiple of 16.  Changes everything but IX, IY.
vertex:
    push hl
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    ld c, (hl)
    inc l
    ld b, (hl)
    inc l
    ld a, (hl)
    inc l
    ld h, (hl)
    ld l, a                         ; X, Y, Z = DE, BC, HL
    push hl
    ld a, l
    add a, TOLERANCE
    ld l, a
    jr nc, _tolerance
    inc h
_tolerance:
    ; The sides are planes, which also exist behind the camera.
    xor a
    push hl
    sbc hl, bc                      ; Top
    call _side
    pop hl
    push hl
    or a
    adc hl, bc                      ; Bottom
    call _side
    pop hl
    push hl
    or a
    sbc hl, de                      ; Right
    call _side
    pop hl
    or a
    adc hl, de                      ; Left
    call _side
    ld b, a
    pop hl
    ld a, (far_limit)
    add a, h
    jp po, _not_far
    set 6, b
_not_far:
    ld a, l
    rla
    ld a, h
    rla
    jr c, _near
    or a
    jr nz, _not_near
_near:
    scf
_not_near:
    rl b
    ld a, b
    and FAR + NEAR + OUT_LEFT + OUT_RIGHT + OUT_BOTTOM
    jr nz, _code
    ; The distances from the centre
    ex de, hl
    ld a, h
    push af
    call absolute
    call ratio
    ld c, a
    pop af
    rla
    ld a, c
    jr c, _left
    cp 128
    adc a, 127                      ; 128 + A, at most 255
    jr _column
_left:
    neg
    add a, 128
_column:
    ld c, a
    pop hl
    push hl
    inc l
    inc l
    ld a, (hl)
    inc l
    ld h, (hl)
    ld l, a
    ld a, h
    push af
    call absolute
    call ratio
    ld h, a
    pop af
    rla
    ld a, h
    jr c, _lower
    srl a
    neg
    add a, 64
    jr _code
_lower:
    srl a
    adc a, 64
    jp p, _code
    ld a, 127
_code:
    pop hl
    inc l
    inc l
    inc l
    inc l
    inc l
    inc l
    ld (hl), b
    inc l
    ld (hl), c
    inc l
    ld (hl), a
    ret
_side:
    ; A = 2 * A, plus 1 if the result HL of the last operation is negative, which may have 17 bits.
    jp pe, _overflow
    rlc h
    rla
    ret
_overflow:
    rlc h
    ccf
    rla
    ret

; --- Edges -------------------------------------------------------------------

; Draw the line between two points.  Bits 4 to 7 of A are the number of one, and 0 to 3 the
; number of the other.  Changes everything.
edge:
    ld h, POINTS / 256
    ld d, h
    ld l, a
    add a, a
    add a, a
    add a, a
    add a, a
    or P_CODE
    ld e, a
    ld a, l
    and $F0
    or P_CODE
    ld l, a
    bit 5, (hl)
    call nz, _find
    ex de, hl
    bit 5, (hl)
    call nz, _find
    ex de, hl
    ld a, (de)
    ld b, a
    or (hl)
    jr nz, _clip
_visible:
    inc l
    inc e
    ld b, (hl)
    inc l
    ld c, (hl)
    ex de, hl
    ld d, b
    ld e, c
    ld a, (hl)
    inc l
    ld l, (hl)
    ld h, a
    jp line
_find:
    push hl
    push de
    ld a, l
    and $F0
    ld l, a
    call vertex
    pop de
    pop hl
    ret
_clip:
    ld a, b
    and (hl)
    and FAR + NEAR + OUT_LEFT + OUT_RIGHT + OUT_BOTTOM
    ret nz                          ; Both on the wrong side of the same plane.
    ; Work with copies.
    push de
    ld a, l
    and $F0
    ld l, a
    ld de, clip_p
    ld bc, 9
    ldir
    pop hl
    ld a, l
    and $F0
    ld l, a
    ld de, clip_q
    ld c, 9
    ldir
    ld a, FAR
_plane:
    ld (clip_plane), a
    ld c, a
    ld hl, clip_p
    ld de, clip_q
    ld a, (clip_q + P_CODE)
    and c
    ld b, a
    ld a, (clip_p + P_CODE)
    and c
    jr z, _p_inside
    cp b
    ret z
    ex de, hl
    ld b, a
_p_inside:
    inc b
    dec b
    call nz, clip
_next:
    ld a, (clip_plane)
    rlca
    cp OUT_TOP
    jr nz, _plane
    ; A line above the window still covers what is behind it.
    ld hl, clip_p + P_CODE
    ld de, clip_q + P_CODE
    ld a, (de)
    or (hl)
    jr z, _visible
    ld a, (de)
    and (hl)
    jr nz, _above
    ld a, OUT_TOP
    ld (clip_plane), a
    ld a, (hl)
    or a
    ld hl, clip_q
    ld de, clip_p
    jr nz, _cut
    ex de, hl
_cut:
    push de
    ld a, e
    or P_SX
    ld e, a
    ld a, (de)
    pop de
    push af                         ; Column of the point above the window.
    push de
    call clip
    pop hl
    ld a, l
    or P_SX
    ld l, a
    ld b, (hl)
    pop af
    ld c, a
    push bc
    ld hl, clip_p + P_CODE
    ld de, clip_q + P_CODE
    call _visible
    pop bc
    ld a, c
    jr cover_columns
_above:
    inc l
    inc e
    ld b, (hl)
    ld a, (de)
; Nothing that is farther away can be seen in the columns from A to B, or B to A.
cover_columns:
    cp b
    jr nc, _ordered
    ld c, a
    ld a, b
    ld b, c
_ordered:
    sub b
    ld l, b
    ld h, TOPS / 256
    ld b, a
    inc b
    xor a
_column:
    ld (hl), a
    inc l
    djnz _column
    ret

; Move the point at DE to the place where the line to the point at HL crosses clip_plane.  The
; point at HL is inside.
clip:
    push de
    push hl
    push de
    call _distance
    bit 7, h                        ; A little outside: see TOLERANCE.
    jr z, _inside
    ld hl, 0
_inside:
    ex (sp), hl                     ; The point outside
    call _distance
    call negate
    pop de
    ; T = D / (D + E), as a fraction of 65536, where D and E are the distances.
    add hl, de
    ex de, hl
    bit 7, d
    jr z, _small
    srl d
    rr e
    srl h
    rr l
_small:
    or a
    sbc hl, de
    add hl, de
    jr c, _divide
    ld bc, $FFFF
    jr _fraction
_divide:
    call fraction
_fraction:
    ld (clip_fraction), bc
    pop de                          ; The point inside
    ld a, 3
_axis:
    pop hl
    push hl
    push af
    push de
    call _between
    pop de
    inc de
    inc de
    pop af
    pop hl
    inc hl
    inc hl
    push hl
    dec a
    jr nz, _axis
    pop hl
    ld a, l
    and $F0
    ld l, a
    jp vertex

_between:
    ; (HL) = (DE) + ((HL) - (DE)) * T
    push hl
    push de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ex de, hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ex de, hl
    or a
    sbc hl, de                      ; The difference has 17 bits.
    ld a, h
    jp po, _sign
    cpl
_sign:
    ld bc, (clip_fraction)
    call scale_17
    pop de
    ld a, (de)
    add a, l
    ld c, a
    inc de
    ld a, (de)
    adc a, h
    pop hl
    ld (hl), c
    inc hl
    ld (hl), a
    ret

_distance:
    ; HL = distance of the point at HL from the plane, positive inside.
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld a, (clip_plane)
    and NEAR + OUT_LEFT + OUT_RIGHT
    jr nz, _x
    ld e, (hl)
    inc hl
    ld d, (hl)
    dec hl
_x:
    inc hl
    inc hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld a, (clip_plane)
    rla
    jr nc, _not_far
    ld a, (far_limit)
    xor $7F
    ld d, a
    ld e, 255
    ex de, hl
    jr _minus
_not_far:
    rra
    rra
    jr nc, _not_near
    ld de, Z_NEAR
    jr _minus
_not_near:
    and (OUT_LEFT + OUT_BOTTOM) / 2
    jr z, _minus
    add hl, de
    ret
_minus:
    or a
    sbc hl, de
    ret

; --- Lines -------------------------------------------------------------------
;
; Everything is drawn from near to far.  TOPS has the highest row that is covered so far, for
; every column of the window.  A pixel is only visible above it, and then covers what comes
; later.  This removes all hidden lines, because everything stands on the ground.
;
; Every byte of the picture that is written also goes on a list, the log.  It grows down
; from the end of the same 8K, and SP writes it.

; The step to the next column, when the line stays in the same row.  B = row, C = pixels for
; this byte, HL = TOPS, E = error, D = height of the line, IXL = pixels that are left.
XPIXEL macro n
    local hidden, same, empty
    ld a, b
    cp (hl)
    jr nc, hidden
    ld (hl), a
    set n, c
hidden:
    inc l
    dec ixl
    jp z, line_end
    ld a, e
    sub d
    ld e, a
    jp nc, same
    add a, ixh
    ld e, a
    ld a, c
    exx
    or a
    jr z, empty
    or (hl)
    ld (hl), a
    push hl
empty:
    add hl, de
    exx
    ld c, 0
    ld a, b
    add a, iyl
    ld b, a
same:
    endm

; The same for two pixels at once.  Only the first one is compared with TOPS, and the same row counts as
; visible: a line that starts where another one ends would lose its second pixel otherwise.
XPAIR macro n
    local hidden, same, empty
    ld a, (hl)
    cp b
    jr c, hidden
    ld (hl), b
    inc l
    ld (hl), b
    dec l
    set n, c
    set n + 1, c
hidden:
    inc l
    inc l
    dec ixl
    jp z, line_end
    ld a, e
    sub d
    ld e, a
    jp nc, same
    add a, ixh
    ld e, a
    ld a, c
    exx
    or a
    jr z, empty
    or (hl)
    ld (hl), a
    push hl
empty:
    add hl, de
    exx
    ld c, 0
    ld a, b
    add a, iyl
    ld b, a
same:
    endm

; Draw a line from column D, row E to column H, row L.  Changes everything.
line:
    ld a, (log_next + 1)
    dec a                           ; An empty log ends at a multiple of 8K.
    and $1F
    cp LOG_FULL / 256 - 1
    ret c                           ; The log is nearly full: leave it out.
    ld a, h
    sub d
    jr nc, _to_right
    ex de, hl
    neg
_to_right:
    ld c, a                         ; Width
    ld a, l
    sub e
    jr nc, _falls
    neg
    cp c
    ld b, a                         ; Height
    jr z, _flat_up
    jr nc, _steep_right
_flat_up:
    ld iyl, -1
    ld hl, -32
    jr flat_line
_falls:
    cp c
    ld b, a
    jr z, _flat_down
    jr nc, _steep_left
_flat_down:
    ld iyl, 1
    ld hl, 32
    jr flat_line
_steep_right:
    ld a, 1
    jp steep_line
_steep_left:
    ex de, hl                       ; Start at the bottom.
    ld a, -1
    jp steep_line

; From column D, row E to the right.  C = width, B = height, HL = offset of the next row, IYL = 1
; or -1.
flat_line:
    ld (line_step), hl
    ld (line_save), sp
    push de
    call picture_address
    push hl
    exx
    pop hl
    ld de, (line_step)
    exx
    pop hl
    ld a, h
    ld d, b
    ld b, l                         ; Row
    ld l, h
    ld h, TOPS / 256
    ld e, c
    ld ixh, c
    inc c
    ld ixl, c
    srl e
    ld sp, (log_next)
    ld c, 0
    ; Long lines that are nearly level are drawn in steps of 2 pixels.  This cannot be seen, and
    ; takes two thirds of the time.
    bit 7, d
    jr nz, _single
    push af
    ld a, ixh
    cp 16
    jr c, _exact
    sub d
    sub d
    jr c, _exact
    pop af
    sla d
    res 0, l
    push af
    and 1
    add a, ixh
    rra
    inc a
    ld ixl, a
    pop af
    and 6
    jp z, xq_0
    cp 4
    jp c, xq_2
    jp z, xq_4
    jp xq_6
_exact:
    pop af
_single:
    and 7
    jp z, xp_0
    dec a
    jp z, xp_1
    dec a
    jp z, xp_2
    dec a
    jp z, xp_3
    dec a
    jp z, xp_4
    dec a
    jp z, xp_5
    dec a
    jp z, xp_6
    jp xp_7
xp_0:
    XPIXEL 0
xp_1:
    XPIXEL 1
xp_2:
    XPIXEL 2
xp_3:
    XPIXEL 3
xp_4:
    XPIXEL 4
xp_5:
    XPIXEL 5
xp_6:
    XPIXEL 6
xp_7:
    XPIXEL 7
    ld a, c
    exx
    or a
    jr z, _nothing
    or (hl)
    ld (hl), a
    push hl
_nothing:
    inc l
    exx
    ld c, 0
    jp xp_0
xq_0:
    XPAIR 0
xq_2:
    XPAIR 2
xq_4:
    XPAIR 4
xq_6:
    XPAIR 6
    ld a, c
    exx
    or a
    jr z, _none
    or (hl)
    ld (hl), a
    push hl
_none:
    inc l
    exx
    ld c, 0
    jp xq_0
line_end:
    ld a, c
    or a
    jr z, line_done
    exx
    or (hl)
    ld (hl), a
    push hl
line_done:
    ld (log_next), sp
    ld sp, (line_save)
    ret

; HL = address of column D, row E in the picture.  Changes AF.
picture_address:
    ld a, e
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    ld h, a
    ld a, (picture)
    add a, h                        ; The window is one page below the start of the picture.
    inc a
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, d
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    ret

; From column D, row E up.  A = direction of the columns, C = width, B = height.
;
; Within a column, a line that goes up is hidden first and then visible, so only the rows at
; the start have to be compared.  Here HL, DE, B and C of the second set are the address, -32,
; the pixel and the error.
steep_line:
    ld (line_save), sp
    ld sp, (log_next)
    ld ixl, c
    ld ixh, b
    ld iyl, b
    inc iyl                         ; Rows that are left.
    ex af, af'
    ; picture_address, without the stack
    ld a, e
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    ld h, a
    ld a, (picture)
    add a, h
    inc a
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, d
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    push hl
    ld a, d
    and 7
    add a, bits & 255
    ld l, a
    ld h, bits / 256
    ld a, (hl)
    exx
    pop hl
    ld b, a
    ld de, -32
    ld a, ixh
    srl a
    ld c, a
    exx
    ld a, e
    sub b
    dec a
    ld c, a                         ; Row = C + IYL
    ex af, af'
    ld l, d
    ld h, TOPS / 256
    ld d, a
_column:
    ld a, iyl
    add a, c
    sub (hl)
    exx
    jr c, _visible
    inc a
    ld iyh, a
_hidden:
    add hl, de
    dec iyl
    jr z, line_done
    ld a, c
    sub ixl
    jr c, _hidden_step
    ld c, a
    dec iyh
    jp nz, _hidden
_visible:
    ld a, b
    or (hl)
    ld (hl), a
    push hl
    add hl, de
    dec iyl
    jr z, _last
    ld a, c
    sub ixl
    ld c, a
    jp nc, _visible
    add a, ixh
    ld c, a
    exx
    ld a, iyl
    add a, c
    inc a
    ld (hl), a                      ; The last row that was drawn.
_step:
    ld a, l
    add a, d
    ld l, a
    bit 7, d
    exx
    jr nz, _step_left
    rlc b
    jr nc, _next
    inc l
_next:
    exx
    jp _column
_step_left:
    rrc b
    jr nc, _next
    dec l
    exx
    jp _column
_hidden_step:
    add a, ixh
    ld c, a
    exx
    jr _step
_last:
    exx
    inc c
    ld (hl), c
    jp line_done
