; --- Radar -------------------------------------------------------------------
;
; The radar is a part of the picture, so it is drawn again every time.  Up is where the player
; looks.  A pixel is 512 units of the world.

RADAR_BYTE:         equ 12          ; Of its left side, in the VRAM.

; A pixel at column D, row E of the radar, from -32 and -28 on.  Keeps BC and DE.
radar_pixel:
    ld h, d
    ld l, e
; The same for column H, row L.
radar_plot:
    ld a, (demo)
    or a
    ret nz
    ld a, l
    add a, RADAR_ROWS / 2
    cp RADAR_ROWS
    ret nc
    rrca
    rrca
    rrca
    ld l, a
    ld a, h
    add a, 32
    cp 64
    ret nc
    push de
    ld d, a
    ld a, l
    and 7
    ld h, a
    ld a, (picture)
    add a, RADAR_ROW * 32 / 256
    add a, h
    ld h, a
    ld a, l
    and $E0
    ld l, a
    ld a, d
    rrca
    rrca
    rrca
    and 7
    add a, RADAR_BYTE
    or l
    ld l, a
    ld a, d
    and 7
    add a, bits & 255
    ld e, a
    ld d, bits / 256
    ld a, (de)
    or (hl)                         ; The same as put_pixels
    ld (hl), a
    ld de, (log_next)
    dec de
    ld a, h
    ld (de), a
    dec de
    ld a, l
    ld (de), a
    ld (log_next), de
    pop de
    ret

; D, E = column and row of obj_x, obj_z.
radar_place:
    ld hl, (obj_x)
    ld d, h
    sra d
    ld hl, (obj_z)
    ld a, (zoom)
    or a
    jr z, _wide
    add hl, hl
_wide:
    ld a, h
    neg
    ld e, a
    ret

; The ridge of the hill at IX, which is at obj_x, obj_z.
radar_hill:
    ; Two pixels along the ridge
    ld hl, (radar_steps)
    ld a, (ix + H_ALONG_Z)
    or a
    jr z, _along_x
    ld a, l
    neg
    ld l, h
    ld h, a
_along_x:
    ld a, (ix + H_LENGTH)
    sub (ix + H_WIDTH)
    rrca
    rrca
    rrca
    rrca
    rrca
    and 7
    inc a                           ; Pixels on both sides of the centre
    ld b, a
    push bc
    push hl
    ; The first one, from the centre, in units of 1/16, and 8 more to round it
    ld a, 8
    ld c, a
_first:
    sub h
    ld d, a
    ld a, c
    sub l
    ld c, a
    ld a, d
    djnz _first
    ld b, a
    exx
    pop de                          ; DE' = steps, BC' = position
    exx
    push bc
    exx
    pop bc
    exx
    call radar_place
    pop bc
    sla b
    inc b
_pixel:
    exx
    ld a, b
    add a, d
    ld b, a
    sub d
    exx
    sra a
    sra a
    sra a
    sra a
    add a, d
    ld h, a
    exx
    ld a, c
    add a, e
    ld c, a
    sub e
    exx
    sra a
    sra a
    sra a
    sra a
    add a, e
    ld l, a
    call radar_plot
    djnz _pixel
    ret

; The tank at IX.
radar_tank:
    ld a, (ix + E_STATE)
    cp ST_DYING
    ret z
    ld a, (ix + E_AIM)
    or a
    jr nz, _flash
    bit FLAG_SILENT, (iy + KIND_FLAGS)
    jr z, _shown
    ld a, (ix + E_SPEED)
    or a
    ret z
    jr _shown
_flash:                             ; While it aims.
    ld a, (frame_count)
    and 8
    ret z
_shown:
    call radar_place
    call radar_limit
    call radar_pixel
    inc d
    call radar_pixel
    inc e
    call radar_pixel
    dec d
    jp radar_pixel

; The building at IX: a cross that blinks, at any distance.
radar_site:
    ld a, (frame_count)
    and 16
    ret z
    call player_offset              ; Half of it, so that it does not get too large when it is turned.
    sra h
    rr l
    sra d
    rr e
    push ix
    call to_camera
    pop ix
    call radar_place
    sla d
    sla e
    call radar_limit
    call radar_pixel
    inc d
    call radar_pixel
    dec d
    dec d
    call radar_pixel
    inc d
    inc e
    call radar_pixel
    dec e
    dec e
    jp radar_pixel

; Objects that are too far away are at the edge: limit D and E.
radar_limit:
    ld a, d
    ld b, 30
    call _limit
    ld d, a
    ld a, e
    ld b, 26
    call _limit
    ld e, a
    ret
_limit:
    ; Keep A between -B and B.
    bit 7, a
    jr nz, _negative
    cp b
    ret c
    ld a, b
    ret
_negative:
    add a, b
    jr c, _inside
    xor a
_inside:
    sub b
    ret

; What the window shows, and the steps for the ridges.
radar_view:
    ld hl, view_dots
    ld b, VIEW_DOTS
_dot:
    push bc
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    push hl
    call radar_pixel
    pop hl
    pop bc
    djnz _dot
    ld a, 8
    ld de, cam_cos
    call small_multiply
    ld a, l
    push af
    ld a, 8
    ld de, cam_sin
    call small_multiply
    pop af
    ld h, a
    ld a, l
    neg
    ld l, a
    ld (radar_steps), hl
    ret

view_dots:
    db 0, 0, 0, 1, -1, 1, 1, 1
    db -4, -8, 4, -8, -7, -14, 7, -14, -10, -20, 10, -20, -13, -26, 13, -26
VIEW_DOTS:          equ 12
