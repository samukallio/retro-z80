; --- Scene -------------------------------------------------------------------

RANGE:              equ 20000       ; Hills are on the radar up to here, in both directions, and tanks shoot.
HILL_FAR:           equ 6656        ; The lines of hills end here, in units of Z: 83 m.
FOG_FAR:            equ 3584        ; The same in fog: 45 m.
FOG_SIGHT:          equ 30          ; Tanks are visible up to here in fog, in units of 256: 48 m.

; Hills are roofs on a rectangle, with the same slope of 1:4 on all sides.
H_LENGTH:           equ 0           ; Half of the length and width, in units of 32.
H_WIDTH:            equ 1
H_X:                equ 2           ; Centre
H_Z:                equ 4
H_ALONG_Z:          equ 6           ; The ridge runs along Z instead of X.
H_KEY:              equ 7           ; High byte of its key, see find_hill.
H_SIZE:             equ 8

; Hills, tanks, shells and bursts have the same start: a byte that is 0 if there is none, another
; one, and the position.
O_X:                equ 2
O_Z:                equ 4

; Objects that are visible.
L_KEY:              equ 0           ; For sorting: the distance, more or less, + $8000.
; 2: obj_x and obj_z
L_PTR:              equ 6           ; The hill or the tank.
L_SIZE:             equ 8

; Prepare the factors for the direction of the camera.
set_camera:
    ld hl, (cam_heading)
    ld de, cam_cos
    jp cos_sin

; obj_x, obj_z = what the camera sees of the offset HL, DE in the world.
to_camera:
    call to_camera_z
    call to_camera_x
    ret

; Only obj_z.  The offset stays on the stack, for to_camera_x.
to_camera_z:
    pop bc
    push hl
    push de
    push bc
    push hl
    ex de, hl
    ld de, cam_cos
    call multiply                   ; Z * cos
    ex (sp), hl
    ld de, cam_sin
    call multiply                   ; X * sin
    pop de
    add hl, de
    sra h
    rr l
    ld a, (zoom)
    or a
    jr z, _wide
    sra h
    rr l
_wide:
    ld (obj_z), hl
    ret

to_camera_x:
    pop bc
    pop hl
    pop de
    push bc
    push de
    ld de, cam_sin
    call multiply                   ; Z * sin
    ex (sp), hl
    ld de, cam_cos
    call multiply                   ; X * cos
    pop de
    or a
    sbc hl, de
    ld (obj_x), hl
    ret

; Call HL for all objects of a kind that exist, with IX = the object and B = the number of those
; that are left.  Call it with IX = the first one, B = how many there are, DE = their size.
for_hills:
    ld ix, hills
    ld b, HILLS
    ld de, H_SIZE
    jr for_each
for_enemies:
    ld ix, enemies
    ld b, OBJECTS
    ld de, E_SIZE
    jr for_each
for_shells:
    ld ix, shells
    ld b, SHELLS
    ld de, S_SIZE
    jr for_each
for_bursts:
    ld ix, bursts
    ld b, BURSTS
    ld de, B_SIZE
for_each:
    push bc
    push de
    push hl
    push ix
    ld a, (ix + 0)
    or a
    call nz, _call
    pop ix
    pop hl
    pop de
    pop bc
    add ix, de
    djnz for_each
    ret
_call:
    jp (hl)

; HL, DE = X and Z of the way from the player to the object at IX.
player_offset:
    push iy
    ld iy, player
    call object_offset
    pop iy
    ret

; The same from the object at IY.
object_offset:
    ld l, (ix + O_Z)
    ld h, (ix + O_Z + 1)
    ld e, (iy + O_Z)
    ld d, (iy + O_Z + 1)
    or a
    sbc hl, de
    push hl
    ld l, (ix + O_X)
    ld h, (ix + O_X + 1)
    ld e, (iy + O_X)
    ld d, (iy + O_X + 1)
    or a
    sbc hl, de
    pop de
    ret

; Carry if |HL| < 768, and for are_close also |DE|, which are swapped then.
are_close:
    call is_close
    ret nc
    ex de, hl
is_close:
    ld a, h
    add a, 3
    cp 6
    ret

; The same.  If it is too far away, this does not return to the caller, but to the one before.
near_offset:
    call player_offset
    call _in_range
    ex de, hl
    call c, _in_range
    ex de, hl
    ret c
    pop hl
    ret
_in_range:
    ; Carry if -RANGE <= HL < RANGE, to 1/256.
    ld a, h
    add a, RANGE / 256
    cp RANGE / 256 * 2
    ret

draw_scene:
    xor a
    ld (list_count), a
    ld (aim_state), a
    ld a, 64
    ld (aim_row), a
    call radar_view
    ld hl, find_hill
    call for_hills
    ld hl, find_tank
    call for_enemies
    ld hl, find_small
    call for_shells
    ld hl, find_small
    call for_bursts
    ; Draw the nearest one that is left.
_nearest:
    ld a, (list_count)
    or a
    jp z, draw_far
    ld b, a
    ld de, $FFFF
    ld ix, list_items
_compare:
    ld l, (ix + L_KEY)
    ld h, (ix + L_KEY + 1)
    or a
    sbc hl, de
    jr nc, _next
    add hl, de
    ex de, hl
    push ix
    pop iy
_next:
    push de
    ld de, L_SIZE
    add ix, de
    pop de
    djnz _compare
    inc d
    jp z, draw_far
    push iy
    pop hl
    inc hl
    ld (hl), 255                    ; Done
    inc hl
    ld de, obj_x                    ; and obj_z
    ld bc, 4
    ldir
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    push hl
    pop ix
    ld de, hills                    ; The others come before them in the memory.
    or a
    sbc hl, de
    jr c, _other
    call draw_hill
    jr _nearest
_other:
    ld de, hills - shells
    add hl, de
    jr c, _small
    call draw_tank
    jr _nearest
_small:
    call draw_burst
    jr _nearest

; Put the hill at IX on the list if it may be visible.
find_hill:
    call near_offset
    push ix
    call to_camera_z
    ld de, 7168                     ; What the radar shows, or the largest radius of a hill, half of it in units of Z.
    add hl, de
    bit 7, h
    jr z, _in_front
    pop hl
    pop hl
    pop ix
    ret
_in_front:
    call to_camera_x
    pop ix
    call radar_hill
    ld l, (ix + H_LENGTH)
    ld h, 0
    ld d, h
    ld e, (ix + H_WIDTH)
    add hl, de
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, (obj_z)
    add hl, de                      ; Z + radius
    call beside
    ret c
    ld bc, (obj_z)
    ld c, 128
    ld (ix + H_KEY), b
; Add the object at IX to the list, with the key BC.
list_add:
    ld hl, list_count
    ld a, (hl)
    inc (hl)
    add a, a
    add a, a
    add a, a
    ld hl, list_items
    call add_hl_a
    ld (hl), c
    inc hl
    ld a, b
    xor $80
    ld (hl), a
    inc hl
    ex de, hl
    ld hl, obj_x                    ; and obj_z
    ld bc, 4
    ldir
    ex de, hl
    push ix
    pop de
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; Carry if HL < |obj_x|, or if it is negative.
beside:
    ex de, hl
    ld hl, (obj_x)
    call absolute
    ex de, hl
    bit 7, h
    scf
    ret nz
    or a
    sbc hl, de
    ret

; Put the tank at IX on the list if it may be visible.
find_tank:
    call get_kind
    ld a, (ix + E_STATE)
    cp ST_SITE
    call z, radar_site
    ld a, (fog)
    or a
    jr z, _clear
    ld a, (ix + E_FAR)
    cp FOG_SIGHT
    ret nc
_clear:
    call near_offset
    push ix
    call to_camera
    pop ix
    call radar_tank
    ld hl, (obj_z)
    ld de, -200                     ; Too close.
    add hl, de
    bit 7, h
    ret nz
    ld de, 800
    add hl, de
    call beside
    ret c
    ; On a hill, it is in front of the ridge or behind it.
    ld a, (ix + E_HILL)
    or a
    jr z, _flat
    ld h, hills / 256
    ld l, a
    push hl
    pop iy
    call object_offset              ; From the hill to the tank
    push hl
    push de
    push ix
    ld ix, player
    call object_offset              ; and to the player
    pop ix
    pop bc
    ld a, d
    xor b
    pop bc
    bit 0, (iy + H_ALONG_Z)
    jr z, _side
    ld a, h
    xor b
_side:
    ld b, (iy + H_KEY)
    rla                             ; Carry if they are on different sides.
    sbc a, a
    ld c, a                         ; 0 or 255
    jp list_add
_flat:
    ld bc, (obj_z)
    jp list_add
; The same for a shell or a burst.
find_small:
    call near_offset
    push ix
    call to_camera
    pop ix
    ld bc, (obj_z)
    bit 7, b
    ret nz
    jp list_add

; HL, DE = X and Z in front of the camera of a vector with the length HL along the axis A of
; the world: 0 = X, 1 = Z.
axis_vector:
    push hl
    or a
    jr nz, _z
    ld de, cam_sin
    call multiply
    ex (sp), hl
    ld de, cam_cos
    jr _other
_z:
    ld de, cam_cos
    call multiply
    ex (sp), hl
    call negate
    ld de, cam_sin
_other:
    call multiply
    pop de
halve_z:
    sra d
    rr e
    ld a, (zoom)
    or a
    ret z
    sra d
    rr e
    ret

; Draw the hill at IX, with its centre at obj_x, obj_z.  Only its foot if it starts at
; draw_foot.
draw_foot:
    ld a, 2
    jr draw_edges_of_hill
draw_hill:
    ld a, 11
draw_edges_of_hill:
    ld (hill_lines), a
    ld (hill_ptr), ix
    ld a, (hill_far)
    ld c, a
    ld a, (zoom)
    or a
    jr z, _far
    srl c
_far:
    ld a, $80
    sub c
    ld (far_limit), a
    ; Its height
    ld l, (ix + H_WIDTH)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, (cam_y)
    or a
    sbc hl, de
    ld (hill_top), hl
    ; The position of the camera along the two axes of the hill.  The sides of the box are chosen
    ; so that the camera is on the positive side of both.
    call player_offset              ; This has the other direction.
    ld b, h
    ld c, l
    ex de, hl
    bit 0, (ix + H_ALONG_Z)
    jr nz, _along_z
    ld d, b
    ld e, c
    ld b, h
    ld c, l
    ex de, hl
_along_z:
    ld (hill_u), hl
    ld (hill_v), bc
    ; Right side of the box: across the hill.
    ld a, (ix + H_WIDTH)
    call times_32
    bit 7, b
    call z, negate
    ld a, (ix + H_ALONG_Z)
    xor 1
    call axis_vector
    ld (box_x + 4), hl
    ld (box_z + 4), de
    ; Front: along it.
    ld ix, (hill_ptr)
    ld a, (ix + H_LENGTH)
    call _along
    ld (box_x + 2), hl
    ld (box_z + 2), de
    ld hl, (obj_x)
    ld (box_x), hl
    ld hl, (obj_z)
    ld (box_z), hl
    ld hl, (cam_y)
    call negate
    ld (box_y), hl
    ld hl, 0
    ld (box_y + 2), hl
    ld (box_y + 4), hl
    xor a
    call ring
    ; The ends of the ridge: it is shorter than the hill.
    ld ix, (hill_ptr)
    ld a, (ix + H_LENGTH)
    sub (ix + H_WIDTH)
    call _along
    push de
    ex de, hl
    ld hl, (obj_x)
    push hl
    add hl, de
    ld (POINTS + 64), hl
    pop hl
    or a
    sbc hl, de
    ld (POINTS + 80), hl
    pop de
    ld hl, (obj_z)
    push hl
    add hl, de
    ld (POINTS + 68), hl
    pop hl
    or a
    sbc hl, de
    ld (POINTS + 84), hl
    ld hl, (hill_top)
    ld (POINTS + 66), hl
    ld (POINTS + 82), hl
    ld a, P_NEW
    ld (POINTS + 64 + P_CODE), a
    ld (POINTS + 80 + P_CODE), a
    ; Which sides can be seen from above?  Those whose plane is below the camera at the place
    ; where the camera is: it rises by 1 for every 2 units.
    ld ix, (hill_ptr)
    ld hl, (hill_u)
    call absolute
    ld b, h
    ld c, l
    ld a, (ix + H_LENGTH)
    call times_32
    push hl
    or a
    sbc hl, bc                      ; End towards the camera
    sbc a, a                        ; Bits 4 to 7: the camera is beyond it.
    ld (hill_sides), a
    call _below
    ld hl, hill_sides
    rl (hl)
    pop hl
    add hl, bc                      ; The other end
    call _below
    ld hl, hill_sides
    rl (hl)
    ld hl, (hill_v)
    call absolute
    ld b, h
    ld c, l
    ld a, (ix + H_WIDTH)
    call times_32
    push hl
    or a
    sbc hl, bc
    ld hl, hill_sides
    rl (hl)                         ; The camera is beyond the side.
    pop hl
    add hl, bc                      ; The slope behind the ridge
    call _below
    ld hl, hill_sides
    rl (hl)
    ; Draw the edges that belong to one of these sides, from near to far.  Point 0 is the nearest
    ; corner, 1 is at the other end, 2 and 3 are behind the ridge, and 4 and 5 are its ends.
    ld a, (hill_lines)
    ld b, a
    ld hl, hill_edges
_edge:
    ld a, (hill_sides)
    or 32                           ; The side towards the camera.
    and (hl)
    inc hl
    jr z, _hidden
    push hl
    push bc
    ld a, (hl)
    call edge
    pop bc
    pop hl
_hidden:
    inc hl
    djnz _edge
    xor a
    ld (far_limit), a
    ret
_along:
    call times_32
    ld a, (hill_u + 1)
    rla
    call nc, negate
    ld a, (ix + H_ALONG_Z)
    jp axis_vector
_below:
    ; Carry if the height HL / 2 is below the camera.
    bit 7, h
    scf
    ret nz
    srl h
    rr l
    ld de, (cam_y)
    or a
    sbc hl, de
    ret

; When an edge is drawn: 32 = always, because its side is towards the camera, 8 = the near end can be
; seen, 4 = the far end, 1 = behind the ridge, 16 = the camera is beyond the end, 2 = beyond the side.
; Then its points.  If the camera is not beyond a side, one looks along it, and its foot is farther away
; than the edges of the face in front.  It must not cover them, so it comes later.
hill_edges:
    db 2, $01, 16, $03, 40, $04, 9, $34, 33, $45, 36, $15, 32, $01, 8, $03, 5, $25, 1, $23, 4, $12

; HL = |HL|
absolute:
    bit 7, h
    ret z
    jp negate

; The four corners of the box: front right, back right, back left and front left, from point
; number A / 16 on.  Changes everything.
ring:
    ld e, a
    ld d, POINTS / 256
    push de
    push de
    pop iy
    ld ix, box_x
    ld b, 3
_axis:
    push bc
    ld l, (ix + 0)
    ld h, (ix + 1)
    ld c, (ix + 2)
    ld b, (ix + 3)
    ld e, (ix + 4)
    ld d, (ix + 5)
    push hl
    add hl, de
    push hl
    add hl, bc
    ld (iy + 0), l
    ld (iy + 1), h
    pop hl
    or a
    sbc hl, bc
    ld (iy + 16), l
    ld (iy + 17), h
    pop hl
    or a
    sbc hl, de
    push hl
    add hl, bc
    ld (iy + 48), l
    ld (iy + 49), h
    pop hl
    or a
    sbc hl, bc
    ld (iy + 32), l
    ld (iy + 33), h
    ld de, 6
    add ix, de
    inc iy
    inc iy
    pop bc
    djnz _axis
    pop hl
    ld a, l
    or P_CODE
    ld l, a
    ld de, 16
    ld b, 4
_point:
    ld (hl), P_NEW
    add hl, de
    djnz _point
    ret

; --- Shells and bursts -------------------------------------------------------

; Point 0 = obj_x, obj_z at the height HL.  Z if it is in the window.
small_point:
    ld de, (cam_y)
    or a
    sbc hl, de
    ld (POINTS + 2), hl
    ld hl, (obj_x)
    ld (POINTS), hl
    ld hl, (obj_z)
    ld (POINTS + 4), hl
    ld hl, POINTS
    call vertex
    ld a, (POINTS + P_CODE)
    or a
    ret

; These do not stand on the ground, so they must not cover anything: remember the columns A to
; B of TOPS, which have to be less than 256, and the other way round.
keep_tops:
    cp b
    jr c, _ordered
    ld c, a
    ld a, b
    ld b, c
_ordered:
    ld h, TOPS / 256
    and $FE                         ; A line may start one pixel earlier,
    ld l, a
    ld a, b
    add a, 2                        ; and end one later.
    jr nc, _length
    ld a, 255                       ; Not behind the table.
_length:
    sub l
    ld c, a
    ld b, 0
    inc bc
    ld (kept), hl
    ld (kept_length), bc
    ld d, TOPS_COPY / 256
    ld e, l
    ldir
    ret

restore_tops:
    ld hl, (kept)
    ld bc, (kept_length)
    ld d, h
    ld e, l
    ld h, TOPS_COPY / 256
    ldir
    ret

; HL = HL / 8, which is not negative.
eighth:
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ret

; Draw the shell or the burst at IX: random rays.
draw_burst:
    ld l, (ix + B_Y)
    ld h, (ix + B_Y + 1)
    push ix
    pop de
    ld a, e
    cp bursts & 255                 ; Both are in the same page.
    ld de, 90
    jr nc, _burst
    call eighth
    jr _place
_burst:
    push hl
    ld a, (ix + B_AGE)
    add a, 4
    ld b, a
    ld c, (ix + B_KIND)
    call mul8
    pop hl
_place:
    push de
    call small_point
    pop hl
    ret nz
    ld de, (obj_z)
    call ratio
    cp 100
    jr c, _size
    ld a, 100
_size:
    or 3                            ; A shell that is far away is still visible.
    ld (burst_size), a
    ld a, 255                       ; All columns
    ld b, 0
    call keep_tops
    ld b, RAYS
_ray:
    push bc
    ld hl, (POINTS + P_SX)
    ld d, l
    ld e, h
    push de
    ld a, l
    call _near
    ld d, a
    pop hl
    jr c, _outside
    push hl
    push de
    ld a, l
    call _near
    pop hl                          ; H = column
    ld l, a
    pop de
    jr c, _outside
    or a
    call p, line
_outside:
    pop bc
    djnz _ray
    jp restore_tops
_near:
    ; A = A plus or minus a random number up to burst_size, carry if that is outside.
    push af
    call random
    ld b, a
    ld a, (burst_size)
    ld c, a
    call mul8
    pop af
    bit 0, e
    jr nz, _minus
    add a, d
    ret
_minus:
    sub d
    ret

RAYS:               equ 9

; The sight of the gun: two lines above and below the centre, two at the sides when it is loaded,
; and a frame when it points at a tank.
draw_sight:
    ld a, (reload)
    or a
    ld hl, sight_loaded
    ld b, 4
    call z, _bytes
    ld hl, sight_lines
    ld b, 8
    call _bytes
    ld a, (aim_state)
    cp 2
    ret nz
    ld hl, sight_frame
    ld b, 4
_bytes:
    ; Column, row, pixels
    push bc
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld c, (hl)
    inc hl
    push hl
    call picture_address
    ld a, c
    call put_pixels
    pop hl
    pop bc
    djnz _bytes
    ret

sight_loaded:
    db 112, 64, $FC, 104, 64, $F0, 136, 64, $7E, 144, 64, $1E
sight_lines:
    db 128, 52, 1, 128, 54, 1, 128, 56, 1, 128, 58, 1
    db 128, 70, 1, 128, 72, 1, 128, 74, 1, 128, 76, 1
sight_frame:
    db 112, 50, $3F, 136, 50, $FC, 112, 78, $3F, 136, 78, $FC

; --- Behind everything -------------------------------------------------------

; Marks on the ground, so that one can see it move: points of a grid in front of the camera.
GRID:               equ 4096
GRID_POINTS:        equ 5           ; In both directions.

draw_far:
    ; The corner of the grid.
    ld hl, 7000
    ld de, cam_cos
    call multiply
    ld de, (cam_z)
    call _corner
    push hl
    ld hl, 7000
    ld de, cam_sin
    call multiply
    ld de, (cam_x)
    call _corner
    pop de
    call to_camera
    ld hl, GRID
    ld a, 1
    call axis_vector
    ld (box_x + 2), hl
    ld (box_z + 2), de
    ld hl, GRID
    xor a
    call axis_vector
    ld (box_x + 4), hl
    ld (box_z + 4), de
    ld b, GRID_POINTS
_row:
    push bc
    ld hl, (obj_x)
    push hl
    ld hl, (obj_z)
    push hl
    ld b, GRID_POINTS
_mark:
    push bc
    call draw_mark
    ld hl, (obj_x)
    ld de, (box_x + 2)
    add hl, de
    ld (obj_x), hl
    ld hl, (obj_z)
    ld de, (box_z + 2)
    add hl, de
    ld (obj_z), hl
    pop bc
    djnz _mark
    pop hl
    ld de, (box_z + 4)
    add hl, de
    ld (obj_z), hl
    pop hl
    ld de, (box_x + 4)
    add hl, de
    ld (obj_x), hl
    pop bc
    djnz _row
    jp draw_skyline
_corner:
    ; HL = first line of the grid, 2 before the one near DE + HL, less DE.
    add hl, de
    ld a, h
    add a, GRID / 512
    and -GRID / 256
    sub GRID_POINTS / 2 * GRID / 256
    ld h, a
    ld l, 0
    or a
    sbc hl, de
    ret

; Draw a mark on the ground at obj_x, obj_z.
draw_mark:
    ld de, (obj_z)
    ld hl, (cam_y)
    call mark_ratio
    ret nc
    srl a
    adc a, 64
    ld b, a
    ld hl, (obj_x)
    ld a, h
    push af
    call absolute
    call mark_ratio
    pop hl
    ret nc
    bit 7, h
    jr z, _right
    neg
_right:
    add a, 128
    ld d, a
    ld h, TOPS / 256
    ld l, a
    ld a, b
    cp (hl)
    ret nc
    ld e, a
    call picture_address
    ex de, hl
    ld a, h
    and 7
    ld hl, bits
    add a, l
    ld l, a
    ld a, (hl)
    ex de, hl
    ld c, a
    add a, a
    or c
; Write the pixels A to the byte at HL of the picture, and to its log.  Keeps BC.
put_pixels:
    or (hl)
    ld (hl), a
    ex de, hl
    ld hl, (log_next)
    dec hl
    ld (hl), d
    dec hl
    ld (hl), e
    ld (log_next), hl
    ret
mark_ratio:
    ; Carry if 0 <= HL < DE, and then A = 128 * HL / DE.
    bit 7, d
    ret nz
    or a
    sbc hl, de
    ret nc
    add hl, de
    push bc
    call ratio
    pop bc
    scf
    ret

; The mountains: 64 heights all around, connected by lines.
SKY_STEP:           equ 27          ; Columns from one to the next.
SKY_HALF:           equ 128 * 1024 / SKY_STEP       ; Half of the window, as an angle.

draw_skyline:
    ld a, (fog)
    or a
    ret nz
    ld hl, (cam_heading)
    ld de, -SKY_HALF
    ld b, SKY_STEP
    ld a, (zoom)
    or a
    jr z, _wide
    ld de, -SKY_HALF / 2
    ld b, SKY_STEP * 2
_wide:
    add hl, de
    ; The mountain to the left of the window, and how far the window starts after it.
    ld a, h
    rrca
    rrca
    and $3F
    ld (sky_next), a
    srl h
    rr l
    srl h
    rr l
    ld c, l
    push bc
    call mul8
    pop bc
    ld a, b
    ld (sky_step), a
    sub d
    ld d, a                         ; Column of the next one.
    push de
    ld b, c
    call next_height
    ld c, a
    ld a, (sky_next)
    dec a
    call height
    call between
    ld e, a
    pop bc
    ld d, 0
_line:
    ; From column D, row E to column B.
    push bc
    ld a, (sky_next)
    call height
    ld h, b
    ld l, a
    push hl
    call line
    pop de
    pop bc
    ld hl, sky_next
    inc (hl)
    ld a, (sky_step)
    add a, b
    ld b, a
    jr nc, _line
    ; The last one ends at the edge.
    ld a, 255
    sub d
    ld c, a
    ld a, (sky_step)
    cp SKY_STEP
    ld b, 256 / SKY_STEP
    jr z, _narrow
    ld b, 128 / SKY_STEP
_narrow:
    push de
    call mul8
    ld b, e
    ld a, (sky_next)
    call height
    ld c, a
    pop de
    push de
    ld a, e
    call between
    pop de
    ld h, 255
    ld l, a
    jp line

; A = row of the top of the next mountain, or of number A.  Changes HL.
next_height:
    ld hl, sky_next
    inc (hl)
    ld a, (hl)
height:
    and $3F
    ld hl, skyline
    call add_hl_a
    ld a, 64
    sub (hl)
    ret

; A = the value B / 256 of the way from A to C.
between:
    ld h, a
    ld a, c
    sub h
    push hl
    jr nc, _up
    neg
    ld c, a
    call mul8
    pop hl
    ld a, h
    sub d
    ret
_up:
    ld c, a
    call mul8
    pop hl
    ld a, h
    add a, d
    ret
