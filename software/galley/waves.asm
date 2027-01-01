; --- Waves --------------------------------------------------------------------
;
; The ship leans to one side for some time, and is level in between.  The tape in the picture shows
; what comes next: it is divided into units, each with a direction.  The unit that touches the left
; end is what happens now.

TAPE_FRAMES:        equ 3           ; For each pixel.  One unit takes 24 frames.
TAPE_UNITS:         equ 28          ; That can be seen.
TAPE_COLUMN:        equ 4
TAPE_ROW:           equ 36

start_tape:
    ld hl, tape
    ld b, TAPE_UNITS + 1
_unit:
    push bc
    push hl
    call next_wave
    pop hl
    pop bc
    ld (hl), a
    inc hl
    djnz _unit
    ld a, TAPE_FRAMES
    ld (tape_wait), a
    ret

; A = direction of the next unit, from the data of the kitchen: direction * 32 + units, 0 = again.
next_wave:
    ld hl, wave_left
    ld a, (hl)
    or a
    jr nz, _same
    ld de, (wave_next)
    ld a, (de)
    or a
    jr nz, _wave
    ld de, (wave_start)
    ld a, (de)
_wave:
    inc de
    ld (wave_next), de
    ld b, a
    and $1F
    ld (hl), a
    ld a, b
    rlca
    rlca
    rlca
    and 7
    ld (wave_dir), a
_same:
    dec (hl)
    ld a, (wave_dir)
    ret

; A = unit number A on the tape, and HL = its address.
tape_unit:
    ld hl, tape_pos
    add a, (hl)
    and 31
    ld hl, tape
    call add_hl_a
    ld a, (hl)
    ret

; Every frame.  The picture moves when tape_wait starts again.
update_waves:
    ld hl, tape_wait
    dec (hl)
    ret nz
    ld (hl), TAPE_FRAMES
    ld hl, tape_pixel
    inc (hl)
    bit 3, (hl)
    ret z
    ld (hl), 0
    ; The next unit
    ld hl, tape_pos
    ld a, (hl)
    inc a
    and 31
    ld (hl), a
    call next_wave
    push af
    ld a, TAPE_UNITS
    call tape_unit
    pop af
    ld (hl), a
    xor a
    call tape_unit
    ld hl, tilt
    cp (hl)
    jr z, _same
    ld (hl), a
    or a
    jr z, _level
    ; Here it comes.
    dec a
    ld hl, cell_steps
    call add_hl_a
    ld a, (hl)
    ld (tilt_step), a
    ld a, 9
    ld (shake), a
    ld a, SFX_WAVE
    jp play_sfx
_level:
    ld a, SFX_LEVEL
    jp play_sfx
_same:
    ; It can also be heard, one second before.
    ld a, 1
    call tape_unit
    ld b, a
    ld a, 2
    call tape_unit
    or a
    ret z
    cp b
    ret z
    ld a, SFX_CREAK
    jp play_sfx

; --- Things on their way ------------------------------------------------------

; Let things start to slide, in a few rows per frame.
start_slides:
    ld a, (slide_row)
    ld l, a
    ld c, 3
_row:
    ld b, KITCHEN_W
_cell:
    ld h, ITEM / 256
    ld a, (hl)
    or a
    call nz, try_slide
    call c, queue_cell
    inc l
    djnz _cell
    inc l
    ld a, l
    cp KITCHEN_H * 16
    jr c, _next
    ld l, 0
_next:
    dec c
    jr nz, _row
    ld a, l
    ld (slide_row), a
    ret

; What lies in the cell L slides to the next one, if it can.  Carry is set if it does.
; Keeps BC and L.  The cell has to be drawn then.
try_slide:
    ld h, KIND / 256
    ld a, (hl)
    or a
    jr z, _can_slide                ; The floor
    cp K_SMOOTH
    jr z, _can_slide
    or a
    ret
_can_slide:
    push bc
    push hl
    ld b, a                         ; Kind of the surface
    ld h, ITEM / 256
    ld c, (hl)
    ld a, c
    inc a
    jr z, _stays                    ; I_RESERVED
    ld e, l
    ld a, (tilt_step)
    add a, l
    ld l, a
    ld h, KIND / 256
    ld a, (hl)
    or a
    jr z, _check
    cp K_GAP
    jr z, _hole
    ld d, a
    ld a, b
    or a
    jr z, _stays                    ; From the floor, it is stopped by everything else.
    ld a, d
    cp K_SMOOTH
    jr z, _check
    cp K_BOARD
    jr c, _stays
    ; A pan, or something like that, takes it, if it fits.
    push de
    xor a
    ld (dry), a
    ld a, c
    call put
    pop de
    jr nc, _stays
    ld a, SFX_SLIDE
    call play_sfx
    jr _leaves
_check:
    ld h, ITEM / 256
    ld a, (hl)
    or a
    jr nz, _stays
_hole:
    ; B = surface, C = item, E = from, L = to.
    push ix
    call free_slider
    jr nc, _full
    ld (ix + M_KIND), 1
    ld (ix + M_ITEM), c
    ld (ix + M_DEST), l
    ld (ix + M_LEFT), 16
    ld (ix + M_AGE), b              ; Not 0: from a counter.
    ld h, KIND / 256
    ld a, (hl)
    cp K_GAP
    jr z, _no_place
    ld h, ITEM / 256
    ld (hl), I_RESERVED
_no_place:
    call cell_pixels
    ld a, (tilt)
    dec a
    ld (ix + M_DIR), a
    call mover_speed
    pop ix
_leaves:
    pop hl
    pop bc
    ld h, ITEM / 256
    ld (hl), 0
    scf
    ret
_full:
    pop ix
_stays:
    pop hl
    pop bc
    or a
    ret

; IX = a free mover, and carry is set if there is one.  Keeps the rest, but not F.  The last one is
; only for throwing.  When more things are loose, they have to wait.
free_slider:
    push bc
    ld b, MOVER_COUNT - 1
    jr find_mover
free_mover:
    push bc
    ld b, MOVER_COUNT
find_mover:
    push de
    ld ix, movers
    ld de, M_SIZE
_mover:
    inc (ix + M_KIND)
    dec (ix + M_KIND)
    scf
    jr z, _found
    add ix, de
    djnz _mover
    or a
_found:
    pop de
    pop bc
    ret

; The mover IX starts at the cell E.
cell_pixels:
    ld a, e
    and $0F
    rlca
    rlca
    rlca
    rlca
    add a, KITCHEN_X
    ld (ix + M_X), a
    ld a, e
    and $F0
    add a, KITCHEN_Y
    ld (ix + M_Y), a
    ret

; Set the speed of the mover IX for its direction A: 1 pixel per frame, or 4 if it flies.
mover_speed:
    ld d, 0
    ld e, d
    ld c, 1
    bit 0, (ix + M_KIND)
    jr nz, _speed
    ld c, 4
_speed:
    bit 0, a
    jr nz, _positive
    push af
    xor a
    sub c
    ld c, a
    pop af
_positive:
    bit 1, a
    jr nz, _vertical
    ld d, c
    jr _set
_vertical:
    ld e, c
_set:
    ld (ix + M_DX), d
    ld (ix + M_DY), e
    ret

; Where does the item A land, if it is thrown from the cell L in the direction E?  L = cell, and
; carry is set if there is one.  It flies over 4 cells, and then to the first place that takes it.
; If there is none before the next wall, it does not fly as far.  Plates need a counter,
; unless there is none.
find_target:
    ld c, a
    ld a, 1
    ld (dry), a
    ld h, 0
    ld d, h
    push hl
    ld hl, cell_steps
    add hl, de
    ld e, (hl)                      ; Step
    pop hl
    ld d, c                         ; Item
    ld a, d
    cp I_DIRTY
    jr c, _try
    xor a
    call _search
    ret c
_try:
    ld a, 1
; A = 0 if the floor does not count.
_search:
    ld (floor_counts), a
    push hl
    ld b, 1
_far:
    ld a, l
    add a, e
    ld l, a
    call _is_wall
    jr z, _near
    ld a, b
    cp THROW_CELLS
    jr c, _not_yet
    call _takes_it
    jr c, _found
_not_yet:
    inc b
    jr _far
_near:
    ; B = cells to the wall.  Back again from 3, or from the wall.
    ld a, b
    cp THROW_CELLS
    jr c, _back
    ; Go to cell 4.
_return:
    ld a, b
    cp THROW_CELLS
    jr z, _back
    ld a, l
    sub e
    ld l, a
    dec b
    jr _return
_back:
    dec b
    jr z, _nothing
    ld a, l
    sub e
    ld l, a
    call _takes_it
    jr c, _found
    jr _back
_nothing:
    pop hl
    or a
    ret
_found:
    pop af                          ; Instead of HL
    scf
    ret
_is_wall:
    ld h, KIND / 256
    ld a, (hl)
    cp K_WALL
    ret
_takes_it:
    ld h, KIND / 256
    ld a, (hl)
    or a
    jr nz, _ask
    ld a, (floor_counts)
    or a
    ret z
_ask:
    push bc
    ld a, d
    call put
    pop bc
    ret

; Throw the item A from the cell L to the cell C, in the direction E.  B = cook.  Carry is set
; if there is a free mover.
throw:
    push ix
    call free_mover
    jr nc, _full
    ld (ix + M_KIND), 2
    ld (ix + M_ITEM), a
    ld (ix + M_COOK), b
    ld (ix + M_DEST), c
    ld (ix + M_DIR), e
    ld (ix + M_AGE), 0
    ; The number of cells is the difference, in one of the directions.
    ld a, c
    sub l
    jr nc, _positive
    neg
_positive:
    cp 16
    jr c, _cells
    rrca
    rrca
    rrca
    rrca
_cells:
    add a, a
    add a, a
    ld (ix + M_LEFT), a             ; 4 frames for each
    ld a, e
    ld e, l
    push bc
    call cell_pixels
    ld a, (ix + M_DIR)
    call mover_speed
    pop bc
    ; Keep the place free.
    ld l, c
    ld h, KIND / 256
    ld a, (hl)
    or a
    jr z, _surface
    cp K_SMOOTH
    jr c, _no_place
    cp K_RAIL + 1
    jr nc, _no_place
_surface:
    ld h, ITEM / 256
    ld a, (hl)
    or a
    jr nz, _no_place                ; There is a plate.
    ld (hl), I_RESERVED
_no_place:
    scf
_full:
    pop ix
    ret

update_movers:
    ld ix, movers
    ld b, MOVER_COUNT
_mover:
    push bc
    ld a, (ix + M_KIND)
    or a
    jr z, _next
    dec a
    push af
    ld a, (ix + M_X)
    add a, (ix + M_DX)
    ld (ix + M_X), a
    ld a, (ix + M_Y)
    add a, (ix + M_DY)
    ld (ix + M_Y), a
    dec (ix + M_LEFT)
    pop af
    call nz, fly
    ld a, (ix + M_KIND)
    or a
    jr z, _next
    ld a, (ix + M_LEFT)
    or a
    call z, arrive
_next:
    ld de, M_SIZE
    add ix, de
    pop bc
    djnz _mover
    ret

; Somebody with free hands catches it.
fly:
    inc (ix + M_AGE)
    ld iy, cook1
    call _catch
    ld iy, cook2
_catch:
    ld a, (ix + M_KIND)
    or a
    ret z
    ld a, (iy + C_NUMBER)
    cp (ix + M_COOK)
    ret z
    ld a, (iy + C_HELD)
    or a
    ret nz
    ld a, (ix + M_X)
    add a, 8 + 10
    sub (iy + C_X + 1)
    cp 21
    ret nc
    ld a, (ix + M_Y)
    add a, 8 + 10
    sub (iy + C_Y + 1)
    cp 21
    ret nc
    ld a, (ix + M_ITEM)
    ld (iy + C_HELD), a
    ld (ix + M_KIND), 0
    call free_place
    ld a, SFX_CATCH
    jp play_sfx

; The cell where the mover IX would have gone is not reserved any more.  L = that cell.
free_place:
    ld l, (ix + M_DEST)
    ld h, ITEM / 256
    ld a, (hl)
    inc a
    ret nz
    ld (hl), a
    ret

arrive:
    call free_place
    ld h, KIND / 256
    ld a, (hl)
    ld e, (ix + M_KIND)
    ld (ix + M_KIND), 0
    cp K_GAP
    jr z, _lost
    dec e
    jr nz, _landed
    ; It has slid here.
    ld b, a
    ld a, (ix + M_ITEM)
    ld h, ITEM / 256
    ld (hl), a
    ld a, b
    or a
    jr nz, _goes_on                 ; On a counter
    ld a, (ix + M_AGE)
    or a
    jr z, _goes_on                  ; It was on the floor before.
    call _falls
    ret c
_goes_on:
    ld a, (tilt)
    or a
    call nz, try_slide
    ret c
    jp queue_cell
_landed:
    or a
    jr nz, _counter
    ld a, (ix + M_ITEM)
    ld h, ITEM / 256
    ld b, (hl)
    inc b
    djnz _counter                   ; There is a plate on the floor.
    ld (hl), a
    call _falls
    ret c
    jp queue_cell
_counter:
    xor a
    ld (dry), a
    ld a, (ix + M_ITEM)
    call put
    ld a, SFX_PUT
    jp c, play_sfx
    ; It does not fit any more, so it flies on.
    ld e, (ix + M_DIR)
    push de
    ld a, (ix + M_ITEM)
    push hl
    call find_target
    ld c, l
    pop hl
    pop de
    jr nc, _lost
    ld a, (ix + M_ITEM)
    ld b, (ix + M_COOK)
    jp throw
_lost:
    ld a, (ix + M_ITEM)
    cp I_DIRTY
    call nc, plate_broken
    ld a, SFX_SPLASH
    jp play_sfx
; The thing in the cell L has just fallen on the floor.  A plate breaks, and carry is set.
_falls:
    ld a, (ix + M_ITEM)
    cp I_DIRTY
    ld a, SFX_PUT
    jr c, _soft
    ld h, ITEM / 256
    ld (hl), 0
    push hl
    call plate_broken
    pop hl
    call queue_cell
    call break_plate
    ld a, SFX_BREAK
    call play_sfx
    scf
    ret
_soft:
    call play_sfx
    or a
    ret
