; --- Picture -----------------------------------------------------------------

; Draw everything that has changed since the last frame.
draw_game:
    ld hl, cheer
    call count_down
    call erase_all
    call draw_new_row
    call draw_looses
    call draw_weather
    call draw_rope
    call draw_rocks
    ld ix, climber1
    call draw_climber
    ld ix, climber2
    call draw_climber
    jp draw_hud

; --- Climbers ----------------------------------------------------------------

; The poses are POSE_*, in data.asm.

gfx_arrow:
    db $7C, $38, $10, 0, 0, 0, 0, 0

draw_climber:
    ld a, (players)
    dec a
    jr nz, _no_arrow
    ; With one player, an arrow shows who it is.
    ld a, (active)
    cp (ix + C_NUMBER)
    jr nz, _no_arrow
    ld a, (blink)
    rra
    rra
    rra
    rra
    and 1
    add a, (ix + C_Y + 1)
    sub 9
    ld b, a
    ld c, (ix + C_X + 1)
    ld de, gfx_arrow
    call draw_small
_no_arrow:
    ; The sprites in the ROM: climber, pose, direction.  56 bytes for each.
    call choose_pose
    add a, a
    add a, (ix + C_LEFT)
    bit 0, (ix + C_NUMBER)
    jr z, _first
    add a, POSE_COUNT * 2
_first:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, hl
    or a
    sbc hl, de
    ld de, gfx_climbers
    add hl, de
    ex de, hl
    ld a, (ix + C_Y + 1)
    sub 7
    ld b, a
    ld c, (ix + C_X + 1)
    ; He trembles when his strength is almost gone.
    ld a, (ix + C_STATE)
    cp STATE_HANG
    jr nz, _calm
    ld a, (ix + C_GRIP)
    cp 60
    jr nc, _calm
    ld a, (blink)
    rra
    rra
    jr nc, _calm
    inc c
_calm:
    ld a, (ix + C_LEFT)
    or a
    ld a, c
    jr z, _right
    sub 15 - 2 * SPRITE_CENTRE
_right:
    sub SPRITE_CENTRE
    ld c, a
    jp draw_sprite

; A = pose of climber IX.
choose_pose:
    ld a, (ix + C_STATE)
    dec a
    jr z, _stands
    dec a
    jr z, _climbs
    ld a, (ix + C_STUN)
    or a
    ld a, POSE_STUN
    ret nz
    ld a, (rope_taut)
    or a
    jr z, _flies
    ld a, (ix + C_INPUT)
    and 1 << BTN_UP | 1 << BTN_DOWN
    jr nz, _climbs
    ; He swings: the legs go first.
    ld l, (ix + C_VX)
    ld h, (ix + C_VX + 1)
    ld de, $0060
    add hl, de
    ld a, h
    or a
    ld a, POSE_DANGLE
    jr nz, _swings
    ld a, l
    cp $C0
    ld a, POSE_DANGLE
    ret c
_swings:
    ld a, (ix + C_VX + 1)
    rlca
    xor (ix + C_LEFT)
    and 1
    add a, POSE_SWING
    ret
_flies:
    ld l, (ix + C_VY)
    ld h, (ix + C_VY + 1)
    ld de, -$0180
    add hl, de
    bit 7, h
    ld a, POSE_AIR
    ret nz
    ld a, (blink)
    rra
    rra
    and 1
    add a, POSE_FALL
    ret
_climbs:
    ld a, (ix + C_STEP)
    rra
    rra
    rra
    and 1
    add a, POSE_HANG
    ret
_stands:
    ld a, (cheer)
    and 8
    ld a, POSE_CHEER
    ret nz
    ld a, (players)
    dec a
    jr nz, _two
    ld a, (active)
    cp (ix + C_NUMBER)
    jr z, _walks
_two:
    ld a, (ix + C_HOLDS)
    or a
    ld a, POSE_BRACE
    ret nz
_walks:
    ld a, (ix + C_VX + 1)
    or a
    jr nz, _moves
    ld a, (ix + C_VX)
    and $C0
    ret z                           ; POSE_STAND
_moves:
    ld a, (ix + C_STEP)
    rra
    rra
    rra
    jr nc, _between
    and 1
    add a, POSE_WALK
    ret
_between:
    xor a                           ; POSE_STAND
    ret

; --- Rope --------------------------------------------------------------------

ROPE_STEPS:         equ 48
ROPE_HIDDEN:        equ 3           ; The climbers cover so many at both ends.

; Draw the rope from one climber to the other.  It hangs down in the middle if it is loose, by
; about the square root of (length^2 - distance^2) / 8 pixels.
draw_rope:
    ld a, (rope_distance)
    ld e, a
    ld a, (rope_limit)
    ld d, a
    add a, e
    rra
    ld b, a
    ld a, d
    sub e
    jr nc, _loose
    xor a
_loose:
    ld e, b
    call multiply_bytes
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    jr nc, _in_range
    ld a, 255
_in_range:
    ld hl, $FF80
    ld de, $0100
    ld b, 1
_root:
    add hl, de
    sub b
    inc b
    inc b
    jr nc, _root
    ; The picture follows slowly.
    ld de, (rope_sag)
    or a
    sbc hl, de
    sra h
    rr l
    sra h
    rr l
    add hl, de
    ld (rope_sag), hl
    ; The rows are a parabola: H is the change of the step, which starts from 23.5 * H.
    ld a, h
    ld ixh, a
    ld b, a
    add a, a
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    srl b
    ld e, b
    ld d, 0
    or a
    sbc hl, de
    push hl

    ld a, (climber1 + C_Y + 1)
    ld h, a
    ld a, (climber2 + C_Y + 1)
    call _axis
    push hl
    pop iy                          ; IY = row
    pop hl
    add hl, de
    push hl
    ld a, (climber1 + C_X + 1)
    ld h, a
    ld a, (climber2 + C_X + 1)
    call _axis                      ; HL = column
    pop bc                          ; BC and DE = their steps
    ld ixl, ROPE_HIDDEN
_hidden:
    add hl, de
    add iy, bc
    ld a, c
    sub ixh
    ld c, a
    jr nc, _no_borrow1
    dec b
_no_borrow1:
    dec ixl
    jr nz, _hidden

    ; This is like plot, but the stack pointer is faster.
    ld (stack_save), sp
    ld sp, (plots_next)
    ld ixl, ROPE_STEPS - 2 * ROPE_HIDDEN
_step:
    add hl, de
    add iy, bc
    ld a, c
    sub ixh
    ld c, a
    jr nc, _no_borrow2
    dec b
_no_borrow2:
    ld a, h
    exx
    ld c, a
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld d, (hl)
    ld b, iyh
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, c
    rrca
    rrca
    rrca
    ld e, a
    xor l
    and $1F
    xor l
    ld l, a
    ld a, (hl)
    or d
    ld (hl), a
    push hl
    ld a, e
    rrca
    rrca
    and 7
    add a, bits
    ld l, a
    ld h, 0
    ld a, (hl)
    ld h, DIRTY / 256
    ld l, b
    or (hl)
    ld (hl), a
    exx
    dec ixl
    jr nz, _step
    ld (plots_next), sp
    ld sp, (stack_save)
    ret
_axis:
    ; HL = start and DE = step of one coordinate, from H to A.  The step is 256 / 48 of the distance.
    sub h
    push hl
    ld l, a
    rla
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    ld a, 85
    call multiply
    ex de, hl
    pop hl
    ld l, 128
    ret

; --- Rocks, dust and weather -------------------------------------------------

; Draw the small shape at DE, 8 pixels wide and high, with its centre at row B, column C.
draw_small:
    ld a, b
    sub 4
    ld b, a
    ld a, c
    sub 4
    ld c, a
    and 7
    push af
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    push de
    ld de, $0802
    call cover
    call shadow_address
    pop de
    pop af
    ld c, a
    ld b, 8
_row:
    push bc
    ld a, (de)
    inc de
    ld b, c
    ld c, 0
    inc b
    jr _check
_shift:
    add a, a
    rl c
_check:
    djnz _shift
    or (hl)
    ld (hl), a
    inc l
    ld a, c
    or (hl)
    ld (hl), a
    dec l
    call next_row
    pop bc
    djnz _row
    ret

draw_rocks:
    ld ix, rocks
    ld b, ROCK_COUNT
_rock:
    push bc
    ld a, (ix + R_STATE)
    ld b, (ix + R_Y + 1)
    ld c, (ix + R_X)
    ld de, gfx_rock
    dec a
    jr z, _warning
    dec a
    jr z, _draw
    jr _next
_warning:
    ld a, (ix + R_TIMER)
    and 8
    jr z, _next
    ld de, gfx_warning
_draw:
    call draw_small
_next:
    pop bc
    ld de, R_SIZE
    add ix, de
    djnz _rock
    ret

; Random number for things that do not matter for the game, in A.  Keeps everything else.
speck_random:
    push hl
    ld hl, speck_seed
    ld a, (hl)
    add a, a
    jr nc, _even
    xor $1D
_even:
    add a, 73
    ld (hl), a
    rrca
    rrca
    rrca
    xor (hl)
    pop hl
    ret

BURST_SPECKS:       equ 5
WEATHER_SPECKS:     equ 8
WIND_SPECKS:        equ 7

; Dust, snow and wind.
draw_weather:
    ld hl, burst
    ld a, (hl)
    ld (hl), 0
    or a
    jr z, _no_burst
    ld ix, specks + WEATHER_SPECKS * S_SIZE
    ld b, BURST_SPECKS
_dust:
    ld (ix + S_KIND), 1
    call speck_random
    ld (ix + S_TIMER), 18
    and 15
    sub 8
    ld (ix + S_VX), a
    ld e, a
    ld a, (burst_x)
    add a, e
    ld (ix + S_X), a
    call speck_random
    and 7
    ld (ix + S_VY), a
    ld a, (burst_y)
    ld (ix + S_Y), a
    ld de, S_SIZE
    add ix, de
    djnz _dust
_no_burst:
    ld ix, specks + WEATHER_SPECKS * S_SIZE
    ld b, BURST_SPECKS
_fall:
    push bc
    ld a, (ix + S_KIND)
    or a
    jr z, _no_dust
    dec (ix + S_TIMER)
    jr nz, _still_there
    ld (ix + S_KIND), 0
_still_there:
    inc (ix + S_VY)
    ld a, (ix + S_VY)
    call _eighth
    add a, (ix + S_Y)
    ld (ix + S_Y), a
    ld b, a
    ld a, (ix + S_VX)
    call _eighth
    add a, (ix + S_X)
    ld (ix + S_X), a
    ld c, a
    call plot
    inc c
    call plot
_no_dust:
    pop bc
    ld de, S_SIZE
    add ix, de
    djnz _fall

    ; Snow and wind share the other ones.
    call weather
    and WEATHER_SNOW
    ld c, a
    ld a, (wind)
    or c
    ret z
    ld ix, specks
    ld a, (wind)
    or a
    ld b, WEATHER_SPECKS
    jr z, _flake
    ld b, WIND_SPECKS               ; They are larger.
_flake:
    push bc
    ld a, (camera)
    ld e, a
    ld a, (ix + S_Y)
    sub e
    sub 10
    cp 226
    jr c, _in_view
    call speck_random
    and 127
    add a, 12
    add a, e
    ld (ix + S_Y), a
    call speck_random
    ld (ix + S_X), a
_in_view:
    ld a, (wind)
    or a
    jr nz, _blows
    ; Snow falls slowly.
    ld a, (blink)
    add a, (ix + S_X)
    and 1
    add a, (ix + S_Y)
    ld (ix + S_Y), a
    ld b, a
    ld c, (ix + S_X)
    call plot
    jr _next
_blows:
    ; 4 pixels, which are always in the same byte.
    rlca
    ld a, 4
    jr nc, _right
    ld a, -4
_right:
    add a, (ix + S_X)
    and $FC
    ld (ix + S_X), a
    ld c, a
    ld b, (ix + S_Y)
    call plot_bits
    ld d, $0F
    bit 2, c
    jr z, _left_half
    ld d, $F0
_left_half:
    call plot_byte
    ; In a different row after every round.
    ld a, c
    or a
    jr nz, _next
    ld a, (ix + S_Y)
    add a, 37
    ld (ix + S_Y), a
_next:
    pop bc
    ld de, S_SIZE
    add ix, de
    djnz _flake
    ret
_eighth:
    sra a
    sra a
    sra a
    ret

; --- Status line -------------------------------------------------------------

HUD_BAR1:           equ 1
HUD_BAR2:           equ 25
HUD_ROPES:          equ 8
HUD_HEIGHT:         equ 13
HUD_WIND:           equ 20
HUD_MESSAGE:        equ 8
MESSAGE_LENGTH:     equ 16

; Start with an empty one.
start_hud:
    ld hl, hud_bars
    ld a, NONE
    ld (hl), a
    inc hl
    ld (hl), a
    ld c, 0
    ld a, '1'
    call hud_char
    ld c, 31
    ld a, '2'
    call hud_char
    xor a
    ld (message_time), a
show_status:
    ld de, empty_text
    ld c, HUD_MESSAGE
    call hud_print
    ld hl, hud_height
    ld (hl), NONE
    inc hl
    ld (hl), NONE
    xor a
    ld (hud_wind), a
    ld a, (ropes)
    ld b, a
    ld c, HUD_ROPES
_rope:
    call hud_rope
    djnz _rope
    ret

empty_text:
    db "                ", 0

; Show the text at DE in the status line for a while.
show_message:
    push de
    ld de, empty_text
    ld c, HUD_MESSAGE
    call hud_print
    pop de
    ld a, 150
    ld (message_time), a
    ; In the middle.
    push de
    ld c, HUD_MESSAGE * 2 + MESSAGE_LENGTH + 1
_count:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _count
    inc c
    srl c
    pop de
    jp hud_print

draw_hud:
    ld a, (climber1 + C_GRIP)
    ld hl, hud_bars
    ld c, HUD_BAR1
    call _bar
    ld a, (climber2 + C_GRIP)
    ld hl, hud_bars + 1
    ld c, HUD_BAR2
    call _bar
    ld hl, message_time
    ld a, (hl)
    or a
    jr z, _no_message
    dec (hl)
    ret nz
    call show_status
_no_message:
    ; Height of the last safe place, in metres.
    ld hl, (height)
    ld de, (hud_height)
    or a
    sbc hl, de
    add hl, de
    jr z, _same_height
    ld (hud_height), hl
    call height_text
    ld c, HUD_HEIGHT
    call hud_print
_same_height:
    ; Arrows for the wind.  They blink before it starts.
    call weather
    and WEATHER_WIND
    ret z
    ld a, (wind)
    or a
    jr nz, _shown
    ld a, (wind_timer)
    cp WIND_WARNING
    ld b, 0
    jr nc, _calm
    bit 3, a
    jr z, _calm
    ld a, (wind_next)
_shown:
    ld b, a
_calm:
    ld hl, hud_wind
    ld a, (hl)
    cp b
    ret z
    ld (hl), b
    ld a, b
    or a
    ld e, ' '
    jr z, _arrows
    rla
    ld e, '>'
    jr nc, _arrows
    ld e, '<'
_arrows:
    ld c, HUD_WIND
    ld b, 3
_arrow:
    ld a, e
    call hud_char
    djnz _arrow
    ret

    ; Bar for A from 0 to 255, at byte column C, unless it looks the same as (HL).
_bar:
    srl a
    srl a
    ld b, a
    srl a
    srl a
    ld e, a
    ld a, b
    sub e                           ; 0 to 48
    cp (hl)
    ret z
    ld (hl), a
    ld e, a
    ld l, c
    ld h, HUD / 256
    ld b, 6
_byte:
    ld c, $FF
    ld a, e
    sub 8
    jr nc, _full
    ld a, e
    ld c, 0
    or a
    jr z, _full
    push bc
    ld b, a
    xor a
_pixel:
    scf
    rla
    djnz _pixel
    pop bc
    ld c, a
    xor a
_full:
    ld e, a
    push hl
    ld (hl), $FF
    ld d, b
    ld b, 5
_row:
    ld a, l
    add a, 32
    ld l, a
    ld (hl), c
    djnz _row
    ld a, l
    add a, 32
    ld l, a
    ld (hl), $FF
    ld b, d
    pop hl
    inc l
    djnz _byte
    ld a, 1
    ld (hud_changed), a
    ret

; DE = text for the height HL, in metres: 4 pixels are one.
height_text:
    srl h
    rr l
    srl h
    rr l
    ld de, digits
    ld bc, -100
    call _digit
    ld bc, -10
    call _digit
    ld a, l
    add a, '0'
    ld (de), a
    inc de
    ld a, 'M'
    ld (de), a
    inc de
    xor a
    ld (de), a
    ld de, digits
    ret
_digit:
    ld a, '0' - 1
_count:
    inc a
    add hl, bc
    jr c, _count
    sbc hl, bc
    ld (de), a
    inc de
    ret
