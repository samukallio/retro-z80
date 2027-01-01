; --- Tanks -------------------------------------------------------------------
;
; The player has no model.  Every enemy takes E_SIZE bytes.

E_STATE:            equ 0           ; What it does, see game.asm.  0 = none
E_LIFT:             equ 1           ; Flight of the turret, when it is destroyed.
E_AT_SITE:          equ E_LIFT      ; Before that: not 0 = it aims at the building, not at the player.
E_X:                equ 2
E_Z:                equ 4
E_HEADING:          equ 6           ; Like cam_heading.
E_TURRET:           equ 8
E_GROUND:           equ 10          ; Height, in units of Y.
E_SLOPE:            equ 12          ; See terrain.
E_HILL:             equ 13          ; The hill below it, low byte, or 0.
E_KIND:             equ 14          ; Address of its properties, see KIND_*.

; Properties of a kind of tank.  Lengths are half of the real ones, in units of 4.
KIND_LENGTH:        equ 0
KIND_WIDTH:         equ 1
KIND_HULL:          equ 2           ; Height of the hull, in units of Y / 4.
KIND_TLENGTH:       equ 3           ; The turret.
KIND_TWIDTH:        equ 4
KIND_TOP:           equ 5           ; Height of its top,
KIND_GUN:           equ 6           ; and of the gun.

; HL = the height of the ground at X = HL, Z = DE.  A = direction that leads up: 0 = it is flat,
; 1 = +X, 2 = -X, 3 = +Z, 4 = -Z.  C = low byte of the address of the hill, or 0.
;
; The world is divided into 4 x 4 squares, and each has one hill.
terrain:
    push ix
    ld a, h
    rlca
    rlca
    and 3
    ld c, a
    ld a, d
    rlca
    rlca
    rlca
    rlca
    and $0C
    or c
    add a, a
    add a, a
    add a, a
    ld c, a
    ld b, 0
    ld ix, hills
    add ix, bc
    ld c, (ix + H_X)
    ld b, (ix + H_X + 1)
    or a
    sbc hl, bc
    ex de, hl
    ld c, (ix + H_Z)
    ld b, (ix + H_Z + 1)
    or a
    sbc hl, bc                      ; DE, HL = X and Z on the hill
    ld b, (ix + H_LENGTH)
    ld c, (ix + H_WIDTH)
    bit 0, (ix + H_ALONG_Z)
    jr z, _along_x
    ld a, b
    ld b, c
    ld c, a
_along_x:
    ; How far is it from the edge?  B and C are the sizes along X and Z.
    push bc
    ld a, c
    ld c, 3
    call _inside
    jr nc, _flat
    pop af
    push bc
    push hl
    ex de, hl
    ld c, 1
    call _inside
    jr nc, _flat_2
    pop de
    or a
    sbc hl, de
    add hl, de
    jr c, _near_x                   ; The nearest edge counts.
    ex de, hl
    pop bc
    jr _slope
_near_x:
    pop af
_slope:
    srl h
    rr l
    ld a, ixl
    ld b, a
    ld a, c
    ld c, b
    pop ix
    ret
_flat_2:
    pop hl
_flat:
    pop bc
    pop ix
    ld hl, 0
    ld a, l
    ld c, l
    ret
_inside:
    ; HL = A * 32 - |HL|, and carry if it is positive.  C = C or C + 1, for the direction.
    bit 7, h
    jr nz, _size
    inc c
_size:
    push de
    push af
    call absolute
    ex de, hl
    pop af
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    scf
    sbc hl, de
    pop de
    ccf
    ret

; HL = A * factor * 4, where DE points to the factor, see multiply.  Keeps IX and IY.
small_multiply:
    inc de
    ex de, hl
    ld c, (hl)
    inc hl
    bit 7, (hl)
    push af
    ld b, a
    call mul8
    ex de, hl
    xor a                           ; * 4 / 256
    add hl, hl
    rla
    add hl, hl
    rla
    ld l, h
    ld h, a
    pop af
    ret z
    jp negate

; Write the vectors of a box with half the length B and half the width C.
box_vectors:
    push bc
    ld a, b
    ld de, obj_sin
    call small_multiply
    ld (box_x + 2), hl
    pop bc
    push bc
    ld a, b
    ld de, obj_cos
    call small_multiply
    ex de, hl
    call halve_z
    ld (box_z + 2), de
    pop bc
    push bc
    ld a, c
    ld de, obj_cos
    call small_multiply
    ld (box_x + 4), hl
    pop bc
    push bc
    ld a, c
    ld de, obj_sin
    call small_multiply
    call negate
    ex de, hl
    call halve_z
    ld (box_z + 4), de
    ; The slope: how much does it rise to the front, and to the right?
    ld hl, 0
    ld (box_y + 2), hl
    ld (box_y + 4), hl
    pop bc
    ld a, (ix + E_SLOPE)
    or a
    ret z
    push bc
    ld a, b
    ld hl, world_sin
    ld de, world_cos
    call _rise
    ld (box_y + 2), hl
    pop bc
    ld a, c
    ld hl, world_cos
    ld de, world_sin
    call _rise
    ld a, (ix + E_SLOPE)
    cp 3
    call nc, negate
    ld (box_y + 4), hl
    ret
_rise:
    ld c, a
    ld a, (ix + E_SLOPE)
    cp 3
    jr nc, _along_z
    ex de, hl
_along_z:
    ld a, c
    call small_multiply
    sra h
    rr l
    bit 0, (ix + E_SLOPE)
    ret nz
    jp negate

; C = number of the corner of the box that is nearest to the camera, where the box has the
; direction HL relative to the camera.  Keeps IX.
nearest_corner:
    ld de, (bearing)
    or a
    sbc hl, de
    ld a, h                         ; 0 to 63: the back right corner, and so on.
    rlca
    rlca
    and 3
    inc a
    and 3
    ld c, a
    ret

; bearing = direction of obj_x, obj_z, relative to the camera.
find_bearing:
    ld hl, (obj_x)
    call absolute
    ld de, (obj_z)
    call ratio
    ld b, a
    ld c, 38                        ; The edge of the window is at 38 * 128 (nearly).
    call mul8
    ex de, hl
    ld a, (obj_x + 1)
    rla
    call c, negate
    ld (bearing), hl
    ret

; Draw B edges from the list at HL.  Their numbers are relative to corner C.
draw_edges:
    push bc
    push hl
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    add a, c
    ld c, a
    ld a, (hl)
    and $33
    add a, c
    and $33
    ld c, a
    ld a, (hl)
    and $CC
    or c
    call edge
    pop hl
    inc hl
    pop bc
    djnz draw_edges
    ret

; A box, seen from corner 0: its lower edges, from near to far, and then the last two.
box_edges:
    db $01, $03, $15, $37, $04, $45, $47
top_edges:
    db $56, $76
turret_edges:
    db $9D, $BF, $8C, $CD, $CF, $DE, $FE
BOX_EDGES:          equ 7
TURRET_EDGES:       equ 7

; Carry if something covers the whole tank at IX, so that it need not be drawn.  Z if it is not
; covered, and the centre of its top is in the window.  Keeps IX and IY.
is_covered:
    ld hl, (obj_x)
    ld (POINTS), hl
    ld hl, (obj_z)
    ld (POINTS + 4), hl
    ld e, (ix + E_GROUND)
    ld d, (ix + E_GROUND + 1)
    ld l, (iy + KIND_TOP)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, de
    ld de, (cam_y)
    or a
    sbc hl, de
    ld (POINTS + 2), hl
    ld hl, POINTS
    call vertex                     ; The centre of its top
    ld a, (POINTS + P_CODE)
    or a
    ret nz                          ; Carry is 0.
    ld hl, 1000
    ld de, (obj_z)
    call ratio                      ; Columns on both sides, more than enough.
    ld b, a
    ld hl, POINTS + P_SX
    ld a, (hl)
    add a, b
    jr nc, _right
    ld a, 255
_right:
    ld c, a
    ld a, (hl)
    sub b
    jr nc, _left
    xor a
_left:
    inc l
    ld d, (hl)                      ; Row of the top
    ld l, a
    ld h, TOPS / 256
    ld a, c
    sub l
    rrca
    rrca
    and $3F
    ld b, a
    inc b
    ld a, d
_column:
    cp (hl)
    jr c, _visible
    inc l
    inc l
    inc l
    inc l
    djnz _column
    scf
    ret
_visible:
    xor a                           ; Above everything in this column
    ret

; If the gun of the player points at the tank at IX, or nearly, aim a little below the middle of
; what can be seen of it.  The centre of its top is point 0.  Keeps IX and IY.
AIM_COLUMNS:        equ 10          ; As far from its side as this.

find_target:
    bit FLAG_FRIEND, (iy + KIND_FLAGS)
    ret nz
    ld a, (aim_state)               ; A nearer one.
    or a
    ret nz
    ld l, (iy + KIND_LENGTH)
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, (obj_z)
    call ratio
    ld b, a
    ld hl, POINTS + P_SX
    ld a, (hl)
    sub 128
    jr nc, _right
    neg
_right:
    sub b
    jr c, _hit
    cp AIM_COLUMNS
    ret nc
    ld c, 1                         ; Near it
    jr _rows
_hit:
    ld c, 2
_rows:
    push bc
    ; The rows from its top to the ground
    ld l, (iy + KIND_TOP)
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, (obj_z)
    call ratio
    srl a
    ld b, a
    ld hl, POINTS + P_SX
    ld d, TOPS / 256
    ld e, (hl)
    inc l
    ld a, (de)
    ld c, a                         ; First row that is covered
    ld a, (hl)
    add a, b
    cp c
    jr c, _open
    ld a, c
_open:
    sub (hl)
    jr z, _none
    jr c, _none
    srl a                           ; 5/8: the hull, if all of it is visible.
    ld b, a
    srl a
    srl a
    add a, b
    add a, (hl)
    ld (aim_row), a
    pop bc
    ld a, c
    ld (aim_state), a
    ret
_none:
    pop bc
    ret

; Draw the barrel of the tank at IX.  The box has the vector of the turret.
;
; It does not stand on the ground, so it must not cover anything.
draw_barrel:
    bit FLAG_UNARMED, (iy + KIND_FLAGS)
    ret nz
    ld hl, (obj_x)
    ld de, (box_x + 2)
    add hl, de
    ld (POINTS), hl
    add hl, de
    add hl, de
    ld (POINTS + 16), hl
    ld hl, (obj_z)
    ld de, (box_z + 2)
    add hl, de
    ld (POINTS + 4), hl
    add hl, de
    add hl, de
    ld (POINTS + 20), hl
    call gun_height
    ld de, (cam_y)
    or a
    sbc hl, de
    ld (POINTS + 2), hl
    ld (POINTS + 18), hl
; A line from point 0 to point 1, if both are in the window, that does not cover anything.
free_line:
    ld hl, POINTS
    call vertex
    ld hl, POINTS + 16
    call vertex
    ld a, (POINTS + P_CODE)
    ld hl, POINTS + 16 + P_CODE
    or (hl)
    ret nz
    inc l
    ld b, (hl)
    ld a, (POINTS + P_SX)
    call keep_tops
    ld a, $01
    call edge
    jp restore_tops

; The mast of the building at IX, with a bar near its top.
MAST_BAR:           equ 260         ; Half of its length,
MAST_ABOVE:         equ 400         ; and what is above it.

draw_mast:
    ld hl, (obj_x)
    ld (POINTS), hl
    ld (POINTS + 16), hl
    ld hl, (obj_z)
    ld (POINTS + 4), hl
    ld (POINTS + 20), hl
    ld a, (iy + KIND_TOP)
    call _height
    ld (POINTS + 2), hl
    ex de, hl
    ld l, (iy + KIND_MAST)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de
    ld (POINTS + 18), hl
    push hl
    ld a, P_NEW
    ld (POINTS + P_CODE), a
    ld (POINTS + 16 + P_CODE), a
    ld a, $01
    call edge
    pop hl
    ld de, -MAST_ABOVE
    add hl, de
    ld (POINTS + 2), hl
    ld (POINTS + 18), hl
    ld hl, (obj_x)
    ld de, MAST_BAR
    push hl
    add hl, de
    ld (POINTS + 16), hl
    pop hl
    or a
    sbc hl, de
    ld (POINTS), hl
    jp free_line
_height:
    ; HL = height of A * 4 above the ground, from the camera
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld e, (ix + E_GROUND)
    ld d, (ix + E_GROUND + 1)
    add hl, de
    ld de, (cam_y)
    or a
    sbc hl, de
    ret

; IY = the properties of the tank at IX.  Keeps everything else.
get_kind:
    push hl
    ld l, (ix + E_KIND)
    ld h, (ix + E_KIND + 1)
    push hl
    pop iy
    pop hl
    ret

; Draw the tank at IX, at obj_x, obj_z.
draw_tank:
    ld (tank_ptr), ix
    ; It covers everything below it, but the foot of the hill it stands on is in front of it.
    ld a, (ix + E_HILL)
    or a
    jr z, _flat
    ld h, hills / 256
    ld l, a
    push hl
    pop ix
    push ix
    call player_offset
    call to_camera
    pop ix
    call draw_foot
    ld ix, (tank_ptr)
    call player_offset
    call to_camera
    ld ix, (tank_ptr)
_flat:
    call get_kind
    ; Far away, the hill in front of it may not have all its lines, so that TOPS is not enough.
    ld hl, far_tanks
    ld a, (ix + E_FAR)
    cp (hl)
    jr c, _near
    ld l, (ix + E_COVER)
    ld h, (ix + E_COVER + 1)
    ld de, (cam_y)
    or a
    sbc hl, de
    ret p                           ; The camera is below what it can see.
_near:
    call _body
    ; What the mast covers does not matter, but it has to come after the building.
    ld ix, (tank_ptr)
    call get_kind
    bit FLAG_MAST, (iy + KIND_FLAGS)
    ret z
    jp draw_mast
_body:
    call is_covered
    ret c
    call z, find_target
    call find_bearing
    ; First the barrel, if it points to the camera.
    call _turret_box
    ld a, c
    inc a
    and 3
    cp 2
    call c, draw_barrel
    call _this
    ; The direction of the hull, as the camera sees it, and in the world.
    ld l, (ix + E_HEADING)
    ld h, (ix + E_HEADING + 1)
    push hl
    ld de, world_cos
    call cos_sin
    pop hl
    call _direction
    push bc
    ld b, (iy + KIND_LENGTH)
    ld c, (iy + KIND_WIDTH)
    call _box
    xor a
    call _ring
    ld a, (iy + KIND_HULL)
    call _raise
    ld a, 64
    call _upper_ring
    pop bc
    push bc
    ld hl, box_edges
    ld b, BOX_EDGES
    call draw_edges
    ; The turret.
    call _this
    call _turret_box
    ld a, (iy + KIND_HULL)
    call _raise
    ld a, (ix + E_STATE)
    cp ST_DYING
    jr nz, _in_place
    ld b, (ix + E_LIFT)             ; It flies.
    ld a, DYING_STEPS
    sub b
    ld c, a
    call mul8
    srl d
    rr e
    srl d
    rr e
    ld a, e
    call _raise
_in_place:
    ld a, 128
    call _ring
    ld a, (iy + KIND_TOP)
    sub (iy + KIND_HULL)
    call _raise
    ld a, 192
    call _upper_ring
    ; The last edges of both are only visible from above.
    ld hl, turret_edges
    ld b, TURRET_EDGES
    ld a, (box_y + 1)
    rla
    jr c, _all
    dec b
    dec b
_all:
    ld a, (corner)
    ld c, a
    call draw_edges
    pop bc
    ld a, (POINTS + 64 + 3)
    rla
    ld hl, top_edges
    ld b, 2
    call c, draw_edges
    ; The barrel points away from the camera.
    call _this
    ld a, (corner)
    dec a
    cp 2
    ret nc
    ld a, (ix + E_STATE)
    cp ST_DYING
    ret z
    call _turret_box
    jp draw_barrel

_upper_ring:
    ; The upper edges are shorter.
    push af
    ld hl, box_x + 2
    call _taper
    ld hl, box_z + 2
    call _taper
    pop af
_ring:
    call ring
_this:
    ld ix, (tank_ptr)
    jp get_kind

_turret_box:
    ; C = corner, and the box of the turret, on the ground
    ld l, (ix + E_TURRET)
    ld h, (ix + E_TURRET + 1)
    call _direction
    ld a, c
    ld (corner), a
    push bc
    ld b, (iy + KIND_TLENGTH)
    ld c, (iy + KIND_TWIDTH)
    call _box
    pop bc
    ret
_box:
    call box_vectors
    ld hl, (obj_x)
    ld (box_x), hl
    ld hl, (obj_z)
    ld (box_z), hl
    ld l, (ix + E_GROUND)
    ld h, (ix + E_GROUND + 1)
    ld de, (cam_y)
    or a
    sbc hl, de
    ld (box_y), hl
    ret
_direction:
    ld de, (cam_heading)
    or a
    sbc hl, de
    push hl
    call nearest_corner
    pop hl
    push bc
    ld de, obj_cos
    call cos_sin
    pop bc
    ret
_raise:
    ; Box up by A * 4
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, (box_y)
    add hl, de
    ld (box_y), hl
    ret
_taper:
    ; Both vectors at HL / 4 * 3
    call _quarter
_quarter:
    push hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld b, d
    ld c, e
    sra d
    rr e
    sra d
    rr e
    ld a, c
    sub e
    ld c, a
    ld a, b
    sbc a, d
    pop hl
    ld (hl), c
    inc hl
    ld (hl), a
    inc hl
    ret
