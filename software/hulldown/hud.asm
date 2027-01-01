; --- Text --------------------------------------------------------------------
;
; Text and the instruments are not in the pictures.  print_char puts every character on a list, and
; the interrupt handler draws them in a vertical blank without a new picture.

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
    call print_tile
    pop de
    pop hl
    ret

; The same for the 8 bytes at HL.  Keeps DE.
print_tile:
    push de
    ex de, hl
_wait:
    ld a, (queue_head)
    ld l, a
    add a, 4
    ld h, a
    ld a, (queue_tail)
    cp h
    jr z, _wait
    ld h, QUEUE / 256
    ; Address in the VRAM
    ld a, b
    rrca
    rrca
    rrca
    push af
    and $E0
    or c
    ld (hl), a
    inc l
    pop af
    and $1F
    or VRAM / 256
    ld (hl), a
    inc l
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld a, l
    ld (queue_head), a
    inc c
    pop de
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
GOAL_ROW:           equ PANEL_ROW + BAR_ROWS

TILE_FULL:          equ $60
TILE_EMPTY:         equ $61

; draw_panel prints these in this order.
text_top:
    db "WAVE ", 0
    db "BEST ", 0
text_labels:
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
    ld a, (mission)
    or a
    jr nz, _mission
    ld de, text_top
    call print
    ld c, 21
    call print                      ; text_best, and so on
    ld hl, best
    call print_score
    jr _labels
_mission:
    ld de, text_task
    call print
    ld a, (fog)
    or a
    ld c, 29
    ld de, text_fog
    call nz, print
    ld a, (goal)
    ld de, text_goals
    call find_text
    ld bc, GOAL_ROW * 256 + RIGHT_COLUMN
    call print
    ld de, text_labels
_labels:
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
    ld a, (ix + E_AT_SITE)
    or a
    jr nz, _next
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
    ld a, (goal)
    or a
    call nz, _goal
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

_goal:
    ; The building, or what has been counted
    ld b, a
    ld a, (site + E_HEALTH)
    dec b                           ; GOAL_DEFEND
    jr z, _station
    dec b                           ; GOAL_CONVOY
    jr z, _number
    dec b                           ; GOAL_SCOUT
    jr z, _number
    ld b, a
    ld a, (site + E_KIND)
    cp kind_depot & 255
    ld a, b
    jr nz, _station
    inc a                           ; The depot has 16 parts,
    srl a
    jr _health
_station:                           ; and the others 24.
    add a, 2
    ld b, 255                       ; A / 3
_third:
    inc b
    sub 3
    jr nc, _third
    ld a, b
_health:
    call _new_goal
    ret z
    jr _bar
_number:
    ld a, (goal_done)
    call _new_goal
    ret z
    add a, '0'
    call print_char
    ld de, text_of
    call print
    ld a, (goal_max)
    add a, '0'
    jp print_char
_new_goal:
    ld hl, shown_goal
    ld bc, 256 * (GOAL_ROW + 9) + RIGHT_COLUMN
    cp (hl)
    ld (hl), a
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
