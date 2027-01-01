; --- Sprites -----------------------------------------------------------------
;
; A sprite has 16 x 16 pixels, or 16 x 8 for signs.  Each row consists of 2 bytes of pixels that it covers,
; and 2 bytes of those that are white.  The first byte of the picture is the number of rows.
;
; What is behind a sprite is kept in SAVED, 64 bytes for each: address, rows, and 3 bytes per row.  So the
; lights never have to be drawn again because of a sprite.  The code changes its own numbers of bits.

; Draw all sprites.
draw_sprites:
    ld ix, sprites
    ld de, SAVED
    ld b, SPRITES
_sprite:
    push bc
    push de
    ld a, (ix + P_IMAGE + 1)
    or a
    call nz, draw_sprite
    pop de
    ld hl, 64
    add hl, de
    ex de, hl
    ld bc, P_SIZE
    add ix, bc
    pop bc
    djnz _sprite
    ret

; Remove them, in the opposite order.
restore_sprites:
    ld hl, SAVED + 64 * (SPRITES - 1)
    ld b, SPRITES
_sprite:
    push bc
    push hl
    ld e, (hl)
    inc l
    ld d, (hl)
    ld a, d
    or a
    jr z, _none
    ld (hl), 0
    inc l
    ld a, (hl)                      ; Rows
    inc l
_row:
    ldi
    ldi
    ldi
    ex de, hl
    ld bc, 29
    add hl, bc
    ex de, hl
    dec a
    jr nz, _row
_none:
    pop hl
    ld bc, -64
    add hl, bc
    pop bc
    djnz _sprite
    ret

; Draw the sprite at IX, and keep what is behind it at DE.
draw_sprite:
    ; Address of its upper left corner.
    ld l, (ix + P_IMAGE)
    ld h, (ix + P_IMAGE + 1)
    ld c, (hl)                      ; Rows
    inc hl
    push hl
    ld a, (ix + P_Y)
    sub 8
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, (ix + P_X)
    sub 8
    ld b, a
    rrca
    rrca
    rrca
    and $1F
    or l
    ld l, a
    ld a, b
    and 7
    ld (sprite_shift1 + 1), a
    ld (sprite_shift2 + 1), a
    ex de, hl                       ; HL = SAVED, DE = picture
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld (hl), c
    inc l
    push de
    ; Keep the background.
    ld b, c
_keep:
    ld a, (de)
    ld (hl), a
    inc e
    inc l
    ld a, (de)
    ld (hl), a
    inc e
    inc l
    ld a, (de)
    ld (hl), a
    inc l
    ld a, e
    add a, 30
    ld e, a
    jr nc, _same_page
    inc d
_same_page:
    djnz _keep
    ld iyl, c
    pop de
    pop hl
; DE = picture, HL = sprite, IYL = rows
sprite_row:
    push de
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    inc hl
    push hl
    ld h, b
    ld l, c                         ; White
    ex de, hl                       ; HL = covered, DE = white
    call sprite_shift
    ; Covered pixels become black.
    ex (sp), hl
    pop bc                          ; BC = covered, HL = sprite
    ex (sp), hl                     ; HL = picture, the sprite is on the stack
    cpl
    push hl
    inc l
    inc l
    and (hl)
    ld (hl), a
    dec l
    ld a, b
    cpl
    and (hl)
    ld (hl), a
    dec l
    ld a, c
    cpl
    and (hl)
    ld (hl), a
    ; Then the white ones.
    ex de, hl
    call sprite_shift2
    ex de, hl
    inc l
    inc l
    or (hl)
    ld (hl), a
    dec l
    ld a, d
    or (hl)
    ld (hl), a
    dec l
    ld a, e
    or (hl)
    ld (hl), a
    pop hl
    ld de, 32
    add hl, de
    ex de, hl
    pop hl
    dec iyl
    jr nz, sprite_row
    ret

; Shift HL to A, H, L.  Changes B.
sprite_shift:
sprite_shift1:
    ld b, 0
    jr sprite_shift_go
sprite_shift2:
    ld b, 0
sprite_shift_go:
    xor a
    inc b
    jr _test
_bit:
    add hl, hl
    adc a, a
_test:
    djnz _bit
    ret

; --- Which sprites there are -------------------------------------------------

; Fill in the sprites for this step.
place_sprites:
    ld hl, sprites + P_IMAGE + 1
    ld de, P_SIZE
    ld b, SPRITES
_clear:
    ld (hl), 0
    add hl, de
    djnz _clear
    xor a
    ld (signs), a
    ld ix, sprites
    ld a, (no_thief)
    or a
    call z, place_thief
    ; Guards
    ld ix, sprites + SPRITE_GUARDS * P_SIZE
    ld iy, guards
    ld b, GUARDS
_guard:
    push bc
    ld a, (iy + G_TYPE)
    or a
    call nz, place_guard
    ld de, P_SIZE
    add ix, de
    ld de, G_SIZE
    add iy, de
    pop bc
    djnz _guard
    ; A vial, or something that disappears.
    ld ix, sprites + SPRITE_EFFECT * P_SIZE
    ld a, (vial_time)
    or a
    jr z, _effect
    rra
    ld a, IMAGE_VIAL1
    jr c, _vial
    ld a, IMAGE_VIAL2
_vial:
    ld hl, (vial_x)
    jr sprite_at
_effect:
    ld hl, effect_time
    ld a, (hl)
    or a
    ret z
    dec (hl)
    dec a
    ld c, a
    ld a, (effect_kind)
    or a
    ld b, IMAGE_NOISE0 + 2
    jr z, _kind
    ld b, IMAGE_SMOKE0 + 2
    dec a
    jr z, _slow
_kind:
    ld a, c                         ; 2 steps each
    srl a
    jr _phase
_slow:
    ld a, c                         ; 3 steps each
    ld c, -1
_third:
    inc c
    sub 3
    jr nc, _third
    ld a, c
_phase:
    neg
    add a, b
    ld hl, (effect_x)
; Sprite IX shows image A at L, H.
sprite_at:
    ld (ix + P_X), l
    ld (ix + P_Y), h
    add a, a
    ld hl, image_table
    rst add_hl_a
    ld a, (hl)
    ld (ix + P_IMAGE), a
    inc hl
    ld a, (hl)
    ld (ix + P_IMAGE + 1), a
    ret

place_thief:
    ld a, (thief_busy)
    or a
    ld a, IMAGE_THIEF_HANDS
    jr nz, _busy
    ld a, (thief_walk)
    bit 3, a
    ld a, (thief_dir)
    jr z, _busy
    add a, 4
_busy:
    add a, IMAGE_THIEF
    ld hl, (thief_x)
    jr sprite_at

place_guard:
    ld l, (iy + G_X)
    ld h, (iy + G_Y)
    ld a, (iy + G_TYPE)
    cp GUARD_DOG
    jr z, _dog
    ; Where it looks: 4 directions, in the order of the images.
    ld a, (iy + G_DIR)
    add a, 2
    rrca
    rrca
    and 3
    ld c, a
    ld a, (iy + G_WALK)
    and 2
    add a, a
    add a, c
    add a, IMAGE_GUARD
    push hl
    call sprite_at
    pop hl
    ; The sign above it.
    ld a, (iy + G_STATE)
    cp STATE_CHASE
    ld b, IMAGE_SEEN
    jr z, _sign
    ld b, IMAGE_NOTICE
    cp STATE_NOTICE
    jr z, _sign
    cp STATE_LOOK
    jr z, _sign
    cp STATE_WALK
    jr nz, _calm
    ld a, (iy + G_PURPOSE)
    or a                            ; PURPOSE_CHECK
    jr z, _sign
_calm:
    ld a, (iy + G_ALARM)
    or a
    jr nz, _sign
    ld a, (iy + G_KEY)
    or a
    ret z
    ld b, IMAGE_KEY
_sign:
    ld a, (signs)
    cp 2
    ret nc
    inc a
    ld (signs), a
    push ix
    ld ix, sprites + SPRITE_SIGNS * P_SIZE
    dec a
    jr z, _first
    ld de, P_SIZE
    add ix, de
_first:
    ld a, h
    sub 8
    ld h, a
    ld a, b
    call sprite_at
    pop ix
    ret
_dog:
    ld a, (iy + G_DIR)
    add a, 4                        ; 1 = it looks to the left
    rrca
    rrca
    rrca
    and 1
    xor 1
    ld c, a
    ld a, (iy + G_WALK)
    and 2
    add a, c
    add a, IMAGE_DOG
    push hl
    call sprite_at
    pop hl
    ld a, (iy + G_ALARM)
    or a
    ret z
    ld b, IMAGE_SEEN
    jr _sign
