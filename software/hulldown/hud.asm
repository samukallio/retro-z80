; --- Text --------------------------------------------------------------------
;
; Text and the instruments are not in the pictures.  print_char puts every character on a list, and
; the interrupt handler draws them in a vertical blank without a new picture.

; Print character A at row B, byte column C, and go to the next column.  Keeps DE and HL.
print_char:
    push hl
    push de
    ld e, a
_wait:
    ld a, (queue_head)
    ld l, a
    add a, 4
    ld h, a
    ld a, (queue_tail)
    cp h
    jr z, _wait
    ld h, QUEUE / 256
    push hl
    ; Address in the VRAM
    ld a, b
    rrca
    rrca
    rrca
    ld d, a
    and $E0
    or c
    ld (hl), a
    inc l
    ld a, d
    and $1F
    or VRAM / 256
    ld (hl), a
    inc l
    ; Address in the font
    push hl
    ld a, e
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex de, hl
    pop hl
    ld (hl), e
    inc l
    ld (hl), d
    pop hl
    ld a, l
    add a, 4
    ld (queue_head), a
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

; Print it in the middle of row B, with spaces on both sides.
print_centred:
    push de
    ld l, 0
_count:
    ld a, (de)
    inc de
    inc l
    or a
    jr nz, _count
    pop de
    ld a, 33
    sub l
    srl a
    ld l, a
    ld c, 0
    call _spaces
    call print
    ld a, 32
    sub c
    ld l, a
_spaces:
    inc l
_space:
    dec l
    ret z
    ld a, ' '
    call print_char
    jr _space

; Print the two digits of A, which is BCD.
print_bcd:
    push af
    rrca
    rrca
    rrca
    rrca
    call _digit
    pop af
_digit:
    and $0F
    add a, '0'
    jp print_char

; Print the score at HL: BCD, in hundreds.
print_score:
    inc hl
    ld a, (hl)
    call print_bcd
    dec hl
    ld a, (hl)
    call print_bcd
    xor a
    jr print_bcd

; Clear the whole screen, and everything about the pictures.
clear_screen:
    ld a, (show)
    or a
    jr nz, clear_screen
    ld a, (queue_head)
    ld hl, queue_tail
    cp (hl)
    jr nz, clear_screen
    halt                            ; Not while it is visible, so it takes a few frames.
    ld hl, VRAM
    ld b, 8
_part:
    push bc
    ld d, h
    ld e, l
    inc de
    ld (hl), 0
    ld bc, 1023
    ldir
    inc hl
    ld a, (VRAM)
    pop bc
    halt
    djnz _part
    ret

; --- Instruments -------------------------------------------------------------

MESSAGE_ROW:        equ 136
PANEL_ROW:          equ 146
LEFT_COLUMN:        equ 1
RIGHT_COLUMN:       equ 22
BAR_ROWS:           equ 20          ; From one bar to the next.

TILE_FULL:          equ $60
TILE_EMPTY:         equ $61

; draw_panel prints these in this order.
text_top:
    db "WAVE ", 0
    db "BEST ", 0
    db "ARMOUR", 0
    db "GUN", 0
    db "ENEMIES", 0
    db "COVER", 0
; In the order of COVER_*.
text_none:
    db "VISIBLE  ", 0
    db "HULL DOWN", 0
    db "HIDDEN   ", 0
; In the order of the directions.
text_ahead:
    db "GUN AHEAD", 0
    db "GUN RIGHT", 0
    db "GUN BEHIND", 0
    db "GUN LEFT", 0
text_destroyed:
    db "TARGET DOWN", 0
text_from_cover:
    db "DOUBLE SCORE", 0
text_empty:
    db 0

; The parts that do not change.
draw_panel:
    ld hl, hud_shown                ; Everything else is new.
    ld b, HUD_SHOWN
_new:
    ld (hl), 255
    inc hl
    djnz _new
    halt
    ; A frame for the radar
    ld hl, VRAM + RADAR_ROW * 32 - 32 + 11
    ld b, RADAR_ROWS + 2
_frame:
    ld (hl), $80
    ld a, l
    add a, 9
    ld l, a
    ld (hl), 1
    ld de, 23
    add hl, de
    djnz _frame
    ld c, 7
    ld de, text_top
    call print
    ld c, 21
    call print                      ; text_best, and so on
    ld hl, best
    call print_score
    ld b, PANEL_ROW
_label:
    ld c, LEFT_COLUMN
    call print
    ld a, b
    add a, BAR_ROWS
    ld b, a
    cp PANEL_ROW + 3 * BAR_ROWS
    jr nz, _label
    ld bc, PANEL_ROW * 256 + RIGHT_COLUMN
    jp print

; Print whatever has changed.
draw_hud:
    ; How much can the enemies see of the player?
    ld ix, enemies
    ld bc, ENEMIES * 256 + COVER_ALL
    ld de, E_SIZE
    ld l, 255                       ; The direction of the one that aims.
_enemy:
    ld a, (ix + E_STATE)
    dec a
    cp ST_DYING - 1
    jr nc, _next
    ld a, (ix + E_CLASS)
    cp c
    jr nc, _hidden
    ld c, a
_hidden:
    ld a, (ix + E_AIM)
    or a
    jr z, _next
    ld a, (cam_heading + 1)
    ld h, a
    ld a, (ix + E_BEARING + 1)
    add a, 128 + 32
    sub h
    rlca
    rlca
    and 3
    ld l, a
_next:
    add ix, de
    djnz _enemy
    ld a, c
    ld (cover_class), a
    ld a, l
    ld (warning), a
    ; Score, wave
    ld hl, (score)
    ld de, (shown_score)
    or a
    sbc hl, de
    jr z, _same_score
    ld hl, (score)
    ld (shown_score), hl
    ld hl, score
    ld bc, 0
    call print_score
_same_score:
    ld hl, wave_bcd
    ld de, shown_wave
    ld bc, 12
    call _changed
    call nz, print_bcd
    ; Bars
    ld a, (reload)
    add a, 14
    rrca
    rrca
    rrca
    rrca
    and $0F
    neg
    add a, 8
    ld h, a
    ld a, (armour)
    ld l, a
    ld (bars), hl
    ld hl, bars
    ld de, shown_bars
    ld b, PANEL_ROW + 9
_bars:
    ld c, LEFT_COLUMN
    push de
    call _changed
    call nz, _bar
    pop de
    inc hl
    inc de
    ld a, b
    add a, BAR_ROWS
    ld b, a
    cp PANEL_ROW + 9 + 3 * BAR_ROWS
    jr nz, _bars
    ; Cover
    ld hl, cover_class
    ld de, shown_cover
    ld bc, 256 * (PANEL_ROW + 9) + RIGHT_COLUMN
    call _changed
    call nz, _cover
    ; Messages
    ld a, (message_time)
    or a
    ret nz
    ld hl, warning
    ld de, shown_warning
    call _changed
    ret z
    ld de, text_empty
    cp 255
    jr z, _message
    ld de, text_ahead
    call find_text
_message:
    ld b, MESSAGE_ROW
    jp print_centred

_changed:
    ; A = the byte at HL.  Z if it is the same as the one at DE, which becomes the same.
    ld a, (de)
    cp (hl)
    ld a, (hl)
    ld (de), a
    ret

_bar:
    ; A tiles of 8
    ld d, a
    ld e, 8
_tile:
    ld a, d
    or a
    ld a, TILE_EMPTY
    jr z, _draw
    dec d
    ld a, TILE_FULL
_draw:
    call print_char
    dec e
    jr nz, _tile
    ret

_cover:
    ld de, text_none
    call find_text
    jp print

; DE = text number A from DE on.
find_text:
    or a
    ret z
    ld h, a
_next:
    ld a, (de)
    inc de
    or a
    jr nz, _next
    dec h
    jr nz, _next
    ret

; Show the text at DE for a while.
show_message:
    ld a, 90
    ld (message_time), a
    ld a, 254                       ; Then a warning is new again.
    ld (shown_warning), a
    ld b, MESSAGE_ROW
    push ix
    call print_centred
    pop ix
    ret

; Add A * 100 to the score, where A is less than 10.
add_score:
    ld hl, score
    add a, (hl)
    daa
    ld (hl), a
    ret nc
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    ret

; --- Radar -------------------------------------------------------------------
;
; The radar is a part of the picture, so it is drawn again every time.  Up is where the player
; looks.  A pixel is 512 units of the world.

RADAR_X:            equ 128
RADAR_Y:            equ RADAR_ROW + RADAR_ROWS / 2 - WINDOW_ROW     ; Counted from the window.

; A pixel at column D, row E of the radar, from -32 and -28 on.  Keeps BC and DE.
radar_pixel:
    push de
    call _draw
    pop de
    ret
_draw:
    ld a, (demo)
    or a
    ret nz
    ld a, d
    add a, 32
    cp 64
    ret nc
    add a, RADAR_X - 32
    ld d, a
    ld a, e
    add a, RADAR_ROWS / 2
    cp RADAR_ROWS
    ret nc
    add a, RADAR_Y - RADAR_ROWS / 2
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
    jp put_pixels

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
    call radar_place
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
    ld c, a
    ; The first one, from the centre, in units of 1/16
    xor a
_first:
    sub h
    djnz _first
    ld (radar_x), a
    ld b, c
    xor a
_first_y:
    sub l
    djnz _first_y
    ld (radar_y), a
    ld a, c
    add a, a
    inc a
    ld b, a
_pixel:
    push bc
    push de
    push hl
    ld a, (radar_x)
    call _round
    add a, d
    ld d, a
    ld a, (radar_y)
    call _round
    add a, e
    ld e, a
    call radar_pixel
    pop hl
    ld a, (radar_x)
    add a, h
    ld (radar_x), a
    ld a, (radar_y)
    add a, l
    ld (radar_y), a
    pop de
    pop bc
    djnz _pixel
    ret
_round:
    add a, 8
    sra a
    sra a
    sra a
    sra a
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
    ; Those that are farther away are at the edge.
    ld a, d
    ld b, 30
    call _limit
    ld d, a
    ld a, e
    ld b, 26
    call _limit
    ld e, a
    call radar_pixel
    inc d
    call radar_pixel
    inc e
    call radar_pixel
    dec d
    jp radar_pixel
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
