; ============================================================================
;   PONG for the Retro-Z80, for one or two players
;
;   Assemble:  python tools/build.py
; ============================================================================

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F

BTN_LEFT:           equ 0
BTN_RIGHT:          equ 1
BTN_UP:             equ 2
BTN_DOWN:           equ 3
BTN_A:              equ 4
BTN_B:              equ 5
BTN_START:          equ 6
BTN_SELECT:         equ 7

BUTTONS_AB:         equ $30         ; Masks: A and B,
BUTTONS_GO:         equ $50         ; A and Start.

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; The picture is composed in SHADOW, a copy of the VRAM in RAM.  GROUND is the same picture
; without anything that moves.  To remove a sprite, its area is copied from there.
;
; DIRTY has one byte for every pixel row, and one bit in it for every 4 bytes of the row that
; have changed.  Before the vertical blank, build_list collects these groups in LIST, which
; the interrupt handler can write to the VRAM at full speed.

CODE_LIMIT:         equ $33C0
LIST_END:           equ $3C00
LIST:               equ LIST_END - LIST_GROUPS * 6
DIRTY:              equ $3C00
VARS:               equ $3D00
RECORDS:            equ $3EC0       ; Survives a reset.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
GROUND:             equ $6000       ; 8K
PARTICLES:          equ $6000       ; In the first 8 rows of GROUND, which are always empty.
OBSTACLES:          equ $7F00       ; And in the last 8 rows.
VRAM:               equ $C000

; One group takes 70 cycles.  The vertical blank has 56 rows of 512 cycles.
LIST_BLOCKS:        equ 44          ; Blocks of 8 groups.
LIST_GROUPS:        equ LIST_BLOCKS * 8

LATE_FRAMES:        equ 100

; --- Objects -----------------------------------------------------------------

; Players.  Positions and speeds are in units of 1/256 pixel, low byte first.
P_SIDE:             equ 0           ; 0 = left, 1 = right.
P_CPU:              equ 1           ; Level of the computer, 0 = human.
P_INPUT:            equ 2
P_PRESSED:          equ 3
P_Y:                equ 4           ; Upper end of the paddle.
P_SPEED:            equ 6           ; Per frame, without a sign.
P_DOWN:             equ 8           ; 1 = moves down.
P_HEIGHT:           equ 9
P_GOAL_HEIGHT:      equ 10          ; The paddle grows or shrinks to this.
P_BASE_HEIGHT:      equ 11
P_X:                equ 12
P_LUNGE:            equ 13          ; Timer.
P_FLASH:            equ 14          ; Timer after hitting the ball.
P_EFFECT:           equ 15          ; Frames until the height is normal again.
P_SHIELD:           equ 17
P_POWER:            equ 18          ; The next hit is a smash.
P_SCORE:            equ 19
P_TOP_SPEED:        equ 20
P_REACT:            equ 22          ; Computer player, see cpu.asm.
P_ERROR:            equ 23
P_TARGET:           equ 24
P_SMASH:            equ 25
P_THREAT:           equ 26
P_BALL:             equ 27          ; Copy of a ball, up to B_SPIN.
P_SIZE:             equ 37

; Balls.  Speeds are per step, and there are two steps per frame.
B_ON:               equ 0
B_X:                equ 1
B_Y:                equ 3
B_VX:               equ 5
B_VY:               equ 7
B_SPIN:             equ 9           ; Added to the vertical speed in every frame.
B_LAST:             equ 10          ; Who hit it: 0, 1, or 2 = nobody.
B_FIRE:             equ 11          ; Smashed.
B_BEFORE:           equ 12          ; X before the last step.
B_TRAIL:            equ 13          ; Last 4 positions: Y, X.
B_SIZE:             equ 21
BALLS:              equ 3

; Obstacles.  The four limits are those for the upper left corner of a ball that touches it.
O_TYPE:             equ 0
O_LEFT:             equ 1
O_RIGHT:            equ 2
O_TOP:              equ 3
O_BOTTOM:           equ 4
O_SIZE:             equ 5

; Particles.
D_LIFE:             equ 0
D_X:                equ 1
D_Y:                equ 3
D_VX:               equ 5           ; In units of 1/32 pixel.
D_VY:               equ 6
D_SIZE:             equ 7
PARTICLE_COUNT:     equ 32

BUMPERS:            equ 4

; --- Variables ---------------------------------------------------------------

org VARS

player1:            ds P_SIZE
player2:            ds P_SIZE
balls:              ds B_SIZE * BALLS

frame_ready:        ds 1            ; Set when LIST can be shown.
frame_count:        ds 1            ; Counts interrupts.
late:               ds 1            ; Frames that do not wait, see present.
list_blocks:        ds 1
list_next:          ds 1            ; Row from which build_list goes on.
sp_save:            ds 2
view:               ds 2            ; VRAM address of the start of the picture.
shake:              ds 1

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
text_xor:           ds 1
sprite_shift:       ds 1
rects_next:         ds 2            ; Areas that sprites cover: row, byte column, rows.
rects:              ds 16 * 3
columns:            ds 4 * 4        ; See draw_column: paddles and gates.
particle_next:      ds 1
blink:              ds 1            ; Counts frames.

menu_cursor:        ds 1
menu_values:        ds 8
idle:               ds 2
fireworks:          ds 1

mode:               ds 1            ; See MODE_*.
court:              ds 1
demo:               ds 1
goal_points:        ds 1            ; To win.
state:              ds 1            ; See STATE_*.
state_timer:        ds 1
winner:             ds 1            ; 0 or 1.
server:             ds 1            ; Who the ball goes to.
speed_start:        ds 2
speed:              ds 2            ; Horizontal speed of a normal hit.
rally:              ds 1            ; Up to 255.
rally_text:         ds 2            ; The same in BCD, without this limit.
longest:            ds 2
hits:               ds 2            ; In a solo game.
wall_x:             ds 1
digits_timer:       ds 1            ; Until the score is dim again.
item:               ds 1            ; 0 = none.
item_y:             ds 1
item_x:             ds 1
item_timer:         ds 2
obstacle_count:     ds 1
gate_down:          ds 2            ; Directions of the gates.
vortex_phase:       ds 1
tour_round:         ds 1
tour_tries:         ds 1
trick:              ds 1            ; Of the opponent, see TRICK_*.
trick_count:        ds 1
pull:               ds 1            ; Of the vortex.
bumper_timers:      ds BUMPERS      ; Frames until a bumper is dark again.

; Sound.
voices:             ds 3 * 10
music_on:           ds 1
music_speed:        ds 1
music_fast:         ds 1
music_frame:        ds 1
music_layers:       ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1
sfx_tuned:          ds 7            ; Effect with a variable pitch.
control:            ds 1

VARS_END:

if $ > RECORDS
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $                        ; Aligned, see particle_address.

; Groups of 4 bytes that an area of 3 bytes reaches, for every byte column.
sprite_marks:
    db $01, $01, $03, $03, $02, $02, $06, $06, $04, $04, $0C, $0C, $08, $08, $18, $18
    db $10, $10, $30, $30, $20, $20, $60, $60, $40, $40, $C0, $C0, $80, $80, $80, $80

    ds $0066 - $

; The vertical blank interrupt puts a finished frame on the screen, and then runs
; the sound.  Nothing else touches the VRAM.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (frame_ready)
    or a
    jr z, _late
    ld a, (list_blocks)
    or a
    jr z, _view
    ld (sp_save), sp
    ld sp, LIST
    ld b, a
_block:
    rept 8
    pop hl
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    pop de
    ld (hl), e
    inc l
    ld (hl), d
    endm
    dec b
    jp nz, _block
    ld sp, (sp_save)
_view:
    ; The picture starts from the last address that was accessed.
    ld hl, (view)
    ld a, (hl)
    xor a
    ld (frame_ready), a
    jr _sound
_late:
    ld a, LATE_FRAMES
    ld (late), a
_sound:
    ld hl, frame_count
    inc (hl)
    push ix
    call sound_tick
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    retn

boot:
    ; Silence the timer, and select square waves.
    xor a
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a
    ld a, r
    ld l, a
    ld h, $5A
    ld (seed), hl
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $3FFF
    ld (hl), l
    ldir
    call init_menu
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn, at the start of the next vertical blank.
;
; This normally waits until then, so that the next frame reacts to the newest input.  But when
; a frame was too slow, the next ones start right away for a while.  This makes up for frames
; that take a little longer than 1/50 second.
present:
    ld a, (frame_ready)             ; The last one may still be waiting.
    or a
    jr z, _shown
    halt
    jr present
_shown:
    call build_list
    ; The VRAM appears twice, so the picture can start above row 0.
    ld hl, shake
    ld a, (hl)
    or a
    jr z, _still
    dec (hl)
    srl a
    jr nc, _still
    neg                             ; Every other frame in the opposite direction.
_still:
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, VRAM + $2000
    add hl, de
    ld (view), hl
    ld a, 1
    ld (frame_ready), a
    ld hl, blink
    inc (hl)
    ld hl, late
    ld a, (hl)
    or a
    jr z, _wait
    dec (hl)
    ret
_wait:
    ld a, (frame_ready)
    or a
    ret z
    halt
    jr _wait

; Present B frames.
present_many:
    push bc
    call present
    pop bc
    djnz present_many
    ret

; Collect the changed groups in LIST: address, and 4 bytes of data.  Those that do not
; fit stay marked, and the next frame goes on from there.
build_list:
    ld de, LIST
    ld h, DIRTY / 256
    ld a, (list_next)
    and $F8
    ld l, a
    ld b, 32
_scan:
    xor a
    rept 8
    cp (hl)
    call nz, list_row
    inc l
    endm
    djnz _scan
    ld a, l
    ld (list_next), a
    jr fill_list

; Add the groups of row L.
list_row:
    ld c, (hl)
    ld (hl), a
    push hl
    ld a, l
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
    ld a, c
    and $0F
    jr nz, _group
    ld a, c                         ; Nothing in the left half.
    rrca
    rrca
    rrca
    rrca
    ld c, a
    ld a, l
    add a, 16
    ld l, a
_group:
    srl c
    jr nc, _skip
_copy:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    or VRAM / 256
    ld (de), a
    inc de
    ld a, c
    ld c, $FF                       ; So that B does not change.
    ldi
    ldi
    ldi
    ldi
    ld c, a
    ld a, d
    cp LIST_END / 256
    jr z, _full
    ld a, c
    or a
    jr nz, _group
    pop hl
    ret                             ; A = 0
_skip:
    inc l
    inc l
    inc l
    inc l
    srl c
    jr nc, _skip
    jp _copy
_full:
    ; Put the remaining marks of this row back.
    ld a, l
    dec a
    rrca
    rrca
    and 7
    ld b, a
    inc b
_back:
    sla c
    djnz _back
    pop hl
    ld (hl), c
    ld a, l
    ld (list_next), a
    pop hl                          ; Leave build_list as well.
    ld a, LIST_BLOCKS
    ld (list_blocks), a
    ret

; Fill the last block with copies of the last group.
fill_list:
    ld hl, LIST
    xor a                           ; Count the blocks.
_find:
    sbc hl, de
    add hl, de
    jr nc, _found
    ld bc, 48
    add hl, bc
    inc a
    jr _find
_found:
    ld (list_blocks), a
    sbc hl, de                      ; Missing bytes.
    ret z
    ld b, h
    ld c, l
    ld hl, -6
    add hl, de
    ldir
    ret

; Read both controllers at the same time.
read_input:
    in a, (INPUT_LATCH_PORT)
    ld b, 8
_bit:
    in a, (INPUT_DATA_PORT)
    rra
    rl c
    rra
    rl d
    djnz _bit
    ld hl, inputs
    ld a, c
    call _update
    inc hl
    ld a, d
_update:
    cpl
    ld b, (hl)
    ld (hl), a
    ld c, a
    ld a, b
    cpl
    and c
    inc hl
    inc hl
    ld (hl), a
    dec hl
    dec hl
    ret

; A = buttons that were pressed on any controller.
any_press:
    ld hl, (presses)
    ld a, h
    or l
    ret

; --- Drawing the ground ------------------------------------------------------
;
; These routines change GROUND and SHADOW, so they have to run while no sprites are drawn.

; HL = address in SHADOW of row B, byte column C.
shadow_address:
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    add a, c
    ld l, a
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; Mark D rows from row B on, in byte columns C to C + E - 1.  Keeps BC and DE.
mark_area:
    push bc
    push de
    ld a, c
    rrca
    rrca
    and 7
    ld l, a                         ; First group.
    ld a, c
    add a, e
    dec a
    rrca
    rrca
    and 7
    sub l
    ld h, a                         ; Number of groups, less 1.
    ld a, 1
    inc l
    jr _shifted
_shift:
    add a, a
_shifted:
    dec l
    jr nz, _shift
    ld c, a
    ld e, h
    inc e
    xor a
_collect:
    or c
    sla c
    dec e
    jr nz, _collect
    ld c, a
    ld l, b
    ld h, DIRTY / 256
_row:
    ld a, (hl)
    or c
    ld (hl), a
    inc l
    dec d
    jr nz, _row
    pop de
    pop bc
    ret

; Fill D rows from row B on, in E byte columns from C on, with A.  The pattern moves by one
; pixel in every row.  Keeps BC, DE and IX.
fill_area:
    push bc
    push de
    push af
    call mark_area
    call shadow_address
    pop af
_row:
    push hl
    ld b, e
_byte:
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc hl
    djnz _byte
    pop hl
    ld bc, 32
    add hl, bc
    rrca
    dec d
    jr nz, _row
    pop de
    pop bc
    ret

; Remove everything from the screen.
clear_screen:
    ld hl, rects
    ld (rects_next), hl
    ld hl, columns
    ld b, 16
_column:
    ld (hl), 0
    inc hl
    djnz _column
    ld hl, PARTICLES
    ld de, PARTICLES + 1
    ld bc, D_SIZE * PARTICLE_COUNT
    ld (hl), 0
    ldir
    ld bc, $0800
    ld de, $F020
    xor a
    call fill_area
    ld hl, DIRTY                    ; Also the rows at the edges.
_mark:
    ld (hl), $FF
    inc l
    jr nz, _mark
    ret

; Print character A at row B, byte column C, and go to the next column.  Keeps DE and HL.
print_char:
    push hl
    push de
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    push hl
    ld de, $0801
    call mark_area
    call shadow_address
    pop de
    push bc
    ld a, (text_xor)
    ld c, a
    ld b, 8
_row:
    ld a, (de)
    xor c
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc de
    ld a, 32
    call add_hl_a
    djnz _row
    pop bc
    inc c
    pop de
    pop hl
    ret

; Print the text at DE, up to the 0, at row B, byte column C.
print:
    ld a, (de)
    inc de
    or a
    ret z
    call print_char
    jr print

; Print it in the middle of row B.
print_centred:
    push de
    ld c, 33
_count:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _count
    pop de
    srl c
    jr print

; Print text number A of the list at DE.
print_choice:
    call find_text
    jr print

; DE = text number A of the list at DE.
find_text:
    or a
    ret z
    ld l, a
_skip:
    ld a, (de)
    inc de
    or a
    jr nz, _skip
    dec l
    jr nz, _skip
    ret

; Print the BCD number in the 2 bytes at HL with 3 digits.
print_number:
    inc hl
    ld a, (hl)
    dec hl
    call print_digit
    ld a, (hl)
print_two:
    push af
    rrca
    rrca
    rrca
    rrca
    call print_digit
    pop af
print_digit:
    and $0F
    or '0'
    jp print_char

; Convert A (0 to 99) to BCD.
to_bcd:
    ld e, a
    xor a
    inc e
_loop:
    dec e
    ret z
    add a, 1
    daa
    jr _loop

; Draw the digit A with 32 x 40 pixels at row B, byte column C, in the pattern D.  Pixels of
; the pattern move in every row.  Changes everything except for IX and IY.
big_digit:
    push de
    add a, $10
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex (sp), hl                     ; H = pattern, stack = rows of the font.
    push hl
    ld de, $2804
    call mark_area
    call shadow_address
    pop bc                          ; B = pattern.
    pop de
    ld c, 8
_font_row:
    ld a, (de)
    inc de
    push de
    ld e, 5
_line:
    push af
    push hl
    ld d, 4
_column:
    ; Two pixels of the font are one byte.
    push af
    and 3
    push hl
    ld hl, wide_pixels
    call add_hl_a
    ld a, (hl)
    pop hl
    and b
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc hl
    pop af
    rrca
    rrca
    dec d
    jr nz, _column
    pop hl
    ld a, 32
    call add_hl_a
    rrc b
    pop af
    dec e
    jr nz, _line
    pop de
    dec c
    jr nz, _font_row
    ret

wide_pixels:
    db $00, $0F, $F0, $FF

; --- Sprites -----------------------------------------------------------------

; Copy everything that sprites and particles cover from GROUND.
erase_sprites:
    ld hl, (rects_next)
_rect:
    ld de, rects
    or a
    sbc hl, de
    add hl, de
    jr z, _particles
    dec hl
    ld d, (hl)                      ; Rows.
    dec hl
    ld c, (hl)
    dec hl
    ld b, (hl)
    push hl
    ld a, d
    push af
    bit 7, c
    res 7, c
    call z, mark_sprite
    call shadow_address
    ld d, h
    ld e, l
    set 5, h
    pop af
_row:
    ldi
    ldi
    ldi
    ld bc, 29
    add hl, bc
    ld d, h
    ld e, l
    res 5, d
    dec a
    jr nz, _row
    pop hl
    jr _rect
_particles:
    ld (rects_next), hl
    ld iy, PARTICLES
    ld b, PARTICLE_COUNT
_particle:
    push bc
    ld a, (iy + D_LIFE)
    or a
    jr z, _next
    call particle_address
    ld d, h
    ld e, l
    set 5, h
    ld a, (hl)
    ld (de), a
    ld bc, 32
    add hl, bc
    ex de, hl
    add hl, bc
    ld a, (de)
    ld (hl), a
_next:
    ld de, D_SIZE
    add iy, de
    pop bc
    djnz _particle
    ret

; HL = address of the particle at IY.  Also marks its 2 rows.
particle_address:
    ld a, (iy + D_X + 1)
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld b, (iy + D_Y + 1)
    ld l, c
    ld h, 0                         ; sprite_marks is in the first page.
    ld de, sprite_marks
    add hl, de
    res 0, l                        ; One byte only reaches the group that it is in.
    res 1, l
    ld a, (hl)
    ld l, b
    ld h, DIRTY / 256
    ld e, a
    or (hl)
    ld (hl), a
    inc l
    ld a, e
    or (hl)
    ld (hl), a
    jp shadow_address

; Mark A rows from row B on, in byte columns C to C + 2.  Keeps BC.
mark_sprite:
    ld d, a
    ld hl, sprite_marks
    ld a, c
    add a, l
    ld l, a
    ld e, (hl)
    ld l, b
    ld h, DIRTY / 256
_row:
    ld a, (hl)
    or e
    ld (hl), a
    inc l
    dec d
    jr nz, _row
    ret

; Remember that a sprite covers A rows from row B, byte column C on, and mark them.  Keeps BC
; and IX.  HL = address in SHADOW.
cover:
    ld hl, (rects_next)
    ld (hl), b
    inc hl
    ld (hl), c
    inc hl
    ld (hl), a
    inc hl
    ld (rects_next), hl
    call mark_sprite
    jp shadow_address

; One layer of a sprite.  The rows are at IX, 2 bytes each.  A of them go to HL.
sprite_layer: macro set_pixels
    ld iyl, a
_row:
    ld e, (ix)
    ld d, (ix + 1)
    inc ix
    inc ix
    ld a, (sprite_shift)
    ld c, 0
    cp 5
    jr nc, _right
    or a
    jr z, _shifted
    ld b, a
    xor a
_left:
    sla e
    rl d
    rla
    djnz _left
    ld c, a
    jr _shifted
_right:
    ; Shorter: 8 pixels to the left, and some back to the right.
    sub 8
    neg
    ld b, a
    xor a
_back:
    srl d
    rr e
    rra
    djnz _back
    ld c, d
    ld d, e
    ld e, a
_shifted:
    if set_pixels
    ld a, (hl)
    or e
    ld (hl), a
    inc hl
    ld a, (hl)
    or d
    ld (hl), a
    inc hl
    ld a, (hl)
    or c
    ld (hl), a
    else
    ld a, e
    cpl
    and (hl)
    ld (hl), a
    inc hl
    ld a, d
    cpl
    and (hl)
    ld (hl), a
    inc hl
    ld a, c
    cpl
    and (hl)
    ld (hl), a
    endif
    ld bc, 30
    add hl, bc
    dec iyl
    jp nz, _row
    endm

; Draw the sprite at HL at row B, column C: number of rows, and 2 bytes for each of them.
; Keeps IX.  draw_masked first clears the pixels of a mask, which follows the sprite.
draw_masked:
    push ix
    push hl
    pop ix
    call sprite_start
    push hl
    push ix
    ld e, a
    ld d, 0
    add ix, de
    add ix, de
    push af
    call clear_layer
    pop af
    pop ix
    pop hl
    call set_layer
    pop ix
    ret

; Only the black area.
clear_sprite:
    push ix
    push hl
    pop ix
    call sprite_start
    call clear_layer
    pop ix
    ret

draw_sprite:
    push ix
    push hl
    pop ix
    call sprite_start
    call set_layer
    pop ix
    ret

; A = number of rows, HL = address in SHADOW, IX = rows
sprite_start:
    ld a, c
    and 7
    ld (sprite_shift), a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld a, (ix)
    inc ix
    push af
    call cover
    pop af
    ret

set_layer:
    sprite_layer 1
    ret

clear_layer:
    sprite_layer 0
    ret

; Draw a rounded column, 6 pixels wide and E rows high, at row B, column C, with the
; pattern D (6 pixels).  IY = what is known about it: row, column, rows, pattern.  Only the
; parts that are different from the last frame are marked.
draw_column:
    ld a, (iy + 1)
    cp c
    jr nz, _changed
    ld a, (iy + 2)
    cp e
    jr nz, _changed
    ld a, (iy + 3)
    cp d
    jr nz, _changed
    ld a, (iy)
    sub b
    jr z, _marked
    ; It has only moved up or down: just the ends.
    push bc
    push de
    jr nc, _up
    neg
    ld b, (iy)
_up:
    add a, 2
    ld d, a
    call mark_column
    ld a, b
    add a, e
    sub 2
    ld b, a
    call mark_column
    pop de
    pop bc
    jr _marked
_changed:
    push bc
    push de
    call forget_column
    pop de
    pop bc
    push de
    ld d, e
    call mark_column
    pop de
_marked:
    ld (iy), b
    ld (iy + 1), c
    ld (iy + 2), e
    ld (iy + 3), d
    push de
    ld a, c
    and 7
    push af
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    ld hl, (rects_next)
    ld (hl), b
    inc hl
    or $80                          ; Already marked.
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    ld (rects_next), hl
    call shadow_address
    pop af
    ld c, a                         ; Shift.
    pop de
    ld a, $1E
    call _part
    ld a, $3F
    call _part
    ld a, e
    sub 4
    ld b, a
    push bc
    ld a, d
    call _shape
    pop bc
_middle:
    ld a, (hl)
    or e
    ld (hl), a
    inc l
    ld a, (hl)
    or d
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    djnz _middle
    ld a, $3F
    call _part
    ld a, $1E
_part:
    push de
    call _shape
    call _line
    pop de
    ret
_shape:
    ; DE = A, shifted
    ld e, a
    ld d, 0
    ld a, c
    or a
    ret z
    ld b, a
_shift:
    sla e
    rl d
    djnz _shift
    ret
_line:
    ld a, (hl)
    or e
    ld (hl), a
    inc hl
    ld a, (hl)
    or d
    ld (hl), a
    ld a, l
    add a, 31
    ld l, a
    ret nc
    inc h
    ret

; Mark the place of the column IY, and forget it.
forget_column:
    ld b, (iy)
    ld c, (iy + 1)
    ld d, (iy + 2)
    ld (iy + 2), 0
    ld a, d
    or a
    ret z

; Mark D rows from row B on, for a column at C.  Keeps everything except for AF and HL.
mark_column:
    push de
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld l, a
    inc a
    and 3
    jr z, _two                      ; It can reach the next group.
    ld a, l
    and $1C
    ld l, a
_two:
    ld a, l
    add a, sprite_marks
    ld l, a
    ld h, 0
    ld e, (hl)
    ld l, b
    ld h, DIRTY / 256
_row:
    ld a, (hl)
    or e
    ld (hl), a
    inc l
    dec d
    jr nz, _row
    pop de
    ret

; --- Helpers -----------------------------------------------------------------

; A = random number from 0 to A - 1.  Keeps everything else.
random_below:
    push hl
    push de
    push bc
    ld e, a
    ld d, 0
    call random
    ld hl, 0
    ld b, 8
_bit:
    add hl, hl
    rla
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ld a, h
    pop bc
    pop de
    pop hl
    ret

; HL = A * DE, where A has a sign.  Changes BC.
multiply:
    ld hl, 0
    or a
    jp p, _positive
    neg
    call _positive
    jr negate
_positive:
    ld b, 8
_bit:
    add hl, hl
    rla
    jr nc, _zero
    add hl, de
_zero:
    djnz _bit
    ret

; HL = -HL
negate:
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret

; Add 1 to the BCD number at HL, 2 bytes, up to 999.
increase:
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    cp 9
    jr z, _stop
    inc (hl)
    ret
_stop:
    dec hl
    ld (hl), $99
    ret

; Copy the BCD number at HL to DE if it is larger.
keep_larger:
    push hl
    push de
    inc hl
    inc de
    ld a, (de)
    cp (hl)
    jr c, _larger
    jr nz, _done
    dec hl
    dec de
    ld a, (de)
    cp (hl)
_larger:
_done:
    pop de
    pop hl
    ret nc
    ldi
    ldi
    ret

include "../library/random.asm"
include "../library/reverse_bits.asm"
include "game.asm"
include "cpu.asm"
include "menus.asm"
include "sound.asm"
include "build/upper.sym"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif
