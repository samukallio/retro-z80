; --- Event Horizon ------------------------------------------------------------
;
; What only table 1 has: a black hole that pulls the balls, a satellite around it, and the letters
; of ESCAPE.  While it is a white hole, it pushes them away.

WELL_PULL:          equ 1
WELL_PUSH:          equ 2
LIFT:               equ 14          ; Takes away most of GRAVITY near the hole, so that balls can circle it.
WELL_RADIUS:        equ 64          ; The hole has no effect outside of this square.
SATELLITE_RADIUS:   equ 6
SATELLITE_FRAMES:   equ 12          ; Until it can be hit again.
SKILL_FRAMES:       equ 250         ; Time for the first turn after the launch.

; The normal state of the table.
reset_well:
    ld a, (table_number)            ; 1 = WELL_PULL
    ld (well), a
    ret

; Make it a white hole.
reverse_well:
    ld a, (well)
    or a
    ret z
    ld a, WELL_PUSH
    ld (well), a
    ret

; Distance from the hole for column B and row C * 2, if the ball is near enough, which is carry.
; E = column / 4, A = (row / 4) * 16, and D has bit 0 set on the left of the hole and bit 1 above it.
well_position:
    ld d, 0
    ld a, b
    sub WELL_X
    jr nc, _right
    neg
    inc d
_right:
    cp WELL_RADIUS
    ret nc
    rrca
    rrca
    and 15
    ld e, a
    ld a, c
    sub WELL_Y / 2
    jr nc, _below
    neg
    set 1, d
_below:
    cp WELL_RADIUS / 2
    ret nc
    add a, a
    add a, a
    add a, a
    and $F0
    scf
    ret

; Change the speed of ball IX at column B and row C * 2.  Keeps BC.
pull_ball:
    call well_position
    ret nc
    or e
    ld l, a
    ld h, PULL / 256
    ld a, (well)
    dec a
    jr nz, _push                    ; On the left, it pulls to the right.
    ld a, d
    cpl
    ld d, a
_push:
    ld e, (hl)
    inc h
    ld a, (hl)
    push af
    ld l, (ix + B_VX)
    ld h, (ix + B_VX + 1)
    bit 0, d
    call _change
    ld (ix + B_VX), l
    ld (ix + B_VX + 1), h
    pop af
    ld e, a
    or a
    jr z, _heavy                    ; Outside of the circle.
    ld l, (ix + B_VY)
    ld h, (ix + B_VY + 1)
    bit 1, d
    call _change
    ld de, -LIFT
    add hl, de
    ld (ix + B_VY), l
    ld (ix + B_VY + 1), h
_heavy:
    ret
; HL = HL + E, or - E if the zero flag is not set.
_change:
    push de
    ld d, 0
    jr nz, _less
    add hl, de
    pop de
    ret
_less:
    or a
    sbc hl, de
    pop de
    ret

; Ball IX at column B and row C * 2 against the satellite.
collide_satellite:
    ld hl, satellite_x
    ld a, b
    sub (hl)
    add a, 12
    cp 25
    ret nc
    ld a, (satellite_row)
    ld e, a
    ld a, c
    sub e
    add a, 6
    cp 13
    ret nc
    ld e, (hl)
    call _distance
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    or a
    sbc hl, de
    ld (delta_x), hl
    ld a, (satellite_y)
    ld e, a
    call _distance
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    or a
    sbc hl, de
    ld (delta_y), hl
    ex de, hl
    ld hl, 0
    ld (surface), hl
    ld a, MATERIAL_BUMPER
    ld (kind), a
    ld a, EV_SATELLITE
    ld (hit_event), a
    ld c, 4 * (SATELLITE_RADIUS + 5)
    jp collide_circle
; DE = E * 8
_distance:
    ld d, 0
    ex de, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    ret

; Once per frame: the turns of the balls around the hole, and the timers.
update_well:
    ld a, (table_number)
    or a
    ret z
    ld hl, satellite_time
    call _count
    ld ix, ball1
    ld a, (ix + B_STATE)
    dec a
    ld hl, skill
    call z, _count
    ld b, BALL_COUNT
_ball:
    push bc
    call count_turn
    ld bc, B_SIZE
    add ix, bc
    pop bc
    djnz _ball
    ret
_count:
    ld a, (hl)
    or a
    ret z
    dec (hl)
    ret

; Follow ball IX through the quarters around the hole.
count_turn:
    ld a, (ix + B_STATE)
    dec a
    jr nz, _away
    ld l, (ix + B_X + 1)
    ld h, (ix + B_X + 2)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld b, h
    ld l, (ix + B_Y + 1)
    ld h, (ix + B_Y + 2)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld c, h
    call well_position
    jr nc, _away
    ; Clockwise: 0 = above and right, 1 = below and right, 2 = below and left, 3 = above and left.
    ld a, d
    ld e, 0
    cp 2
    jr z, _quarter
    inc e
    or a
    jr z, _quarter
    inc e
    dec a
    jr z, _quarter
    inc e
_quarter:
    ld a, (ix + B_QUARTER)
    ld (ix + B_QUARTER), e
    inc a
    ret z                           ; It has just arrived.
    dec a
    sub e
    ret z
    neg
    and 3
    ld b, 1
    dec a
    jr z, _turned
    ld b, -1 & 255
    sub 2
    jr z, _turned
    ld (ix + B_TURN), 0             ; It went across.
    ret
_turned:
    ld a, (ix + B_TURN)
    add a, b
    ld (ix + B_TURN), a
    jp p, _positive
    neg
_positive:
    cp 4
    ret nz
    ld (ix + B_TURN), 0
    ld a, (tilted)
    or a
    ret nz
    call add_bonus
    ld hl, skill
    ld a, (hl)
    ld (hl), 0
    or a
    jp z, travel
    call travel
    ld de, $0025
    call add_thousands
    ld de, text_first_turn
    jp show_message
_away:
    ld (ix + B_QUARTER), 255
    ld (ix + B_TURN), 0
    ret

; The satellite was hit.
satellite_event:
    ld hl, satellite_time
    ld a, (hl)
    ld (hl), SATELLITE_FRAMES
    or a
    ld a, SFX_BUMPER
    jp nz, play_sfx
    ld de, $0250
    call add_score
    call add_bonus
    ld a, (multiball)
    or a
    jr z, _single
    ld hl, jackpots
    inc (hl)
    ld de, $0025
    call add_thousands
    ld de, text_satellite
    ld a, SFX_JACKPOT
    jp announce
_single:
    ; Every third hit increases the multiplier.
    ld hl, lanes
    ld a, (hl)
    scf
    adc a, a
    ld (hl), a
    cp 7
    ld a, SFX_SATELLITE
    jp c, play_sfx
    ld (hl), 0
    jp more_factor

; A complete orbit lights one of the letters that are missing.
light_letter:
    ld a, (targets)
    ld c, a
    ld b, EV_TARGET
_find:
    srl c
    jr nc, _found
    inc b
    ld a, b
    cp EV_TARGET + 6
    jr nz, _find
    ret
_found:
    ld a, b
    jp event

; Show the letters of ESCAPE that are lit.  They belong to the targets from the top down, alternating
; between left and right.
show_letters:
    call clear_info
    ld hl, text_escape
    ld a, (targets)
    ld d, a
    ld c, 18
    ld b, 6
_letter:
    ld a, "."
    srl d
    jr nc, _dark
    ld a, (hl)
_dark:
    inc hl
    call print_char
    djnz _letter
    ld a, MESSAGE_FRAMES
    ld (message_time), a
    ret

; Remove the satellite, move it, and draw it again.  Does nothing in every other frame.
draw_satellite:
    ld a, (table_number)
    or a
    ret z
    ld hl, satellite_shown
    ld a, (hl)
    or a
    ld (hl), 1
    jr z, _move                     ; The table is new.
    ld a, (ticks)
    rra
    ret c
    call _toggle
_move:
    ld hl, satellite_phase
    ld a, (hl)
    inc a
    and 127
    ld (hl), a
    add a, a
    ld l, a
    ld h, SATELLITE_PATH / 256
    ld a, (hl)
    ld (satellite_x), a
    inc l
    ld a, (hl)
    ld (satellite_y), a
    srl a
    ld (satellite_row), a
_toggle:
    ld a, (satellite_x)
    ld b, a
    ld a, (satellite_y)
    ld e, a
    ld d, 0
    ld a, SATELLITE_RADIUS
    jp xor_shape
