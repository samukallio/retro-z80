; --- Cursors -----------------------------------------------------------------
;
; A direction goes to the nearest switch on that side.  Switches that are further to the side than
; in this direction only count if there are no others.  Every switch can be reached like this, see
; check_cursor.
; B goes to the switch that a train will reach first, then to the second one, and so on.  A changes
; the switch.

CURSOR_ROWS:        equ 18
REPEAT_FIRST:       equ 14          ; Frames until a direction repeats, and then
REPEAT_NEXT:        equ 6           ; between two steps.

; Put the cursors on the first switch of every player, and the trains that may be lost at the start.
place_cursors:
    ld ix, players
    ld a, (player_count)
    ld b, a
    ld c, 0
_player:
    ld (ix + P_OLD), $FF
    ld h, EDGES / 256
    ld l, c
_search:
    ld a, (hl)
    call is_switch
    jr nz, _found
    call next_in_map
    jr _search
_found:
    ld (ix + P_NODE), l
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _next
    ld c, 5                         ; The second one starts below.
_next:
    ld de, P_SIZE
    add ix, de
    djnz _player
    ret

; L = next node of the grid, lane by lane.  In the lower half of a duel, it stays there, because the
; upper half has the same switches.  Keeps everything else but AF.
next_in_map:
    ld a, c
    or a
    jr z, _all
    inc l
    ld a, l
    and 15
    cp LANES
    ret nz
    ld a, l
    add a, 16 - LANES + 5
    ld l, a
    ret
_all:
    inc l
    ret

; Let both players use their cursors.
move_cursors:
    ld ix, players
    ld hl, (inputs)
    ld a, (presses)
    ld h, a
    call move_cursor
    ld a, (player_count)
    dec a
    ret z
    ld ix, players + P_SIZE
    ld a, (inputs + 1)
    ld l, a
    ld a, (presses + 1)
    ld h, a

; Move the cursor of player IX.  L = held buttons, H = those that have just been pressed.
move_cursor:
    bit BTN_A, h
    jp nz, change_switch
    bit BTN_B, h
    jp nz, next_train
    ld a, h
    and 15
    jr nz, _first
    ld a, l
    and 15
    ret z
    dec (ix + P_REPEAT)
    ret nz
    ld (ix + P_REPEAT), REPEAT_NEXT
    jr _move
_first:
    ld (ix + P_REPEAT), REPEAT_FIRST
_move:
    ld c, a
    call find_neighbour
    ret z
set_cursor:
    cp (ix + P_NODE)
    ret z
    ld (ix + P_NODE), a
    ld a, SFX_STEP
    jp play_sfx

; A = switch next to the cursor of player IX in direction C, a mask of buttons.  Z is set if there
; is none.
find_neighbour:
    ; IYL = best node, IYH = its distance.
    ld iyl, $FF
    ld iyh, $FF
    ld hl, EDGES
_node:
    ld a, (hl)
    call is_switch
    call nz, compare_switch
    inc l
    ld a, l
    cp STAGES * 16
    jr nz, _node
    ld a, iyl
    cp $FF
    ret
compare_switch:
    call same_half
    ret nz
    ; D = lanes down, E = columns to the right.
    ld a, l
    and 15
    ld d, a
    ld a, (ix + P_NODE)
    and 15
    ld e, a
    ld a, d
    sub e
    ld d, a
    ld a, l
    and $F0
    ld e, a
    ld a, (ix + P_NODE)
    and $F0
    ld b, a
    ld a, e
    sub b
    sra a
    sra a
    sra a
    sra a
    ld e, a
    bit BTN_LEFT, c
    jr nz, _left
    bit BTN_RIGHT, c
    jr nz, _right
    bit BTN_UP, c
    ld a, d
    jr z, _down
    neg
_down:
    ld d, e
    jr _distance
_left:
    ld a, e
    neg
    jr _distance
_right:
    ld a, e
_distance:
    ; A = distance in this direction, D = to one of the sides.
    or a
    ret z
    ret m
    ld e, a
    ld a, d
    or a
    jp p, _positive
    neg
_positive:
    cp e
    jr z, _in_front
    jr c, _in_front
    add a, 8
_in_front:
    add a, e
    cp iyh
    ret nc
    ld iyh, a
    ld a, l
    ld iyl, a
    ret

; Carry is set if there is a switch that no direction leads to.  This is rare, and the generator
; starts again then.
check_cursor:
    ld h, LIT / 256
    call clear_nodes
    ld ix, players
    ld hl, EDGES
_switch:
    ld a, (hl)
    call is_switch
    jr z, _no_switch
    ld (ix + P_NODE), l
    push hl
    ld c, 1 << BTN_DOWN
_button:
    call find_neighbour
    jr z, _nothing
    ld h, LIT / 256
    ld l, a
    ld (hl), 1
_nothing:
    srl c
    jr nz, _button
    pop hl
_no_switch:
    inc l
    ld a, l
    cp STAGES * 16
    jr nz, _switch
_check:
    dec l
    ld h, EDGES / 256
    ld a, (hl)
    call is_switch
    jr z, _fine
    ld h, LIT / 256
    ld a, (hl)
    sub 1
    ret c                           ; It was never found.
_fine:
    ld a, l
    or a
    jr nz, _check
    ret

; Change the switch at the cursor.
change_switch:
    ld l, (ix + P_NODE)
change_node:
    ld h, EDGES / 256
    ld a, (hl)
    ld h, DIRS / 256
    xor (hl)
    ld (hl), a
    xor a                           ; Show the new routes at once.
    ld (phase), a
    ld a, SFX_SWITCH
    jp play_sfx

; Z if node L is in the half of player IX.  Changes AF and B.
same_half:
    ld a, (mode)
    cp MODE_DUEL
    jr nz, _yes
    ld a, l
    and 15
    cp 4
    sbc a, a
    ld b, a
    ld a, (ix + P_NODE)
    and 15
    cp 4
    sbc a, a
    cp b
    ret
_yes:
    xor a
    ret

; Go to the next switch in the order in which trains reach them.
next_train:
    call list_switches
    ld hl, 0
    ld (after_time), hl
    ; Is a train coming to the switch where the cursor is?  Then the next one is after that.
    ld c, 0
    call find_switch
    jr z, _first
    inc de
    ld (after_time), de
    ld c, 1
    call find_switch
    jp nz, set_cursor
    ld hl, 0
    ld (after_time), hl
_first:
    ld c, 1
    call find_switch
    ret z
    jp set_cursor

; A = switch in next_switches with the shortest time DE, from after_time on.  Z is set if there is
; none.  C = 0 looks only at the cursor of player IX, C = 1 everywhere else, and C = 2 everywhere.
; IYH = number of trains from that one to the end.
find_switch:
    ld hl, next_switches
    ld de, $7FFF
    ld iyl, 0
    ld iyh, $FF
    ld b, TRAIN_COUNT
_entry:
    push bc
    push hl
    ld a, (hl)
    cp NODES
    jr nc, _skip
    ld b, a
    bit 1, c
    jr nz, _take
    sub (ix + P_NODE)
    jr z, _here
    ld a, 1
_here:
    cp c
    jr nz, _skip
_take:
    inc hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a                         ; Time
    push bc
    ld bc, (after_time)
    or a
    sbc hl, bc
    add hl, bc
    pop bc
    jr c, _skip
    or a
    sbc hl, de
    jr nc, _skip
    add hl, de
    ex de, hl
    ld iyl, b
    ld iyh, 0
_skip:
    pop hl
    pop bc
    ld a, iyh
    or a
    jr nz, _not_found
    ld iyh, b
_not_found:
    inc hl
    inc hl
    inc hl
    djnz _entry
    ld a, d
    cp $7F
    jr nz, _found
    ld a, e
    cp $FF
    ret z
_found:
    or $FF
    ld a, iyl
    ret

; Fill next_switches: for every train, the next switch that it reaches and the time until then, 3
; bytes.  The switch is $FF if there is none, or if it is not for player IX.
list_switches:
    ld iy, trains
    ld hl, next_switches
    ld b, TRAIN_COUNT
_train:
    push bc
    push hl
    ld (hl), $FF
    ld a, (iy + T_STATE)
    dec a
    cp TRAIN_RUNS
    jr nc, _next
    ; HL = time until it is at the next node, DE = time for one stage.
    ld l, (iy + T_TIME)
    ld h, (iy + T_TIME + 1)
    ld de, (clock)
    or a
    sbc hl, de
    ld e, (iy + T_STAGE)
    ld d, (iy + T_STAGE + 1)
    ld a, (iy + T_COLUMN)
    or a
    jr z, _at_node
    ld b, a
_add:
    add hl, de
    djnz _add
_at_node:
    bit 7, h
    jr z, _positive
    ld hl, 0
_positive:
    push hl
    push ix
    push iy
    pop ix
    call next_node
    pop ix
    ld c, l
    pop hl
_node:
    ld a, c
    cp STAGES * 16
    jr nc, _next
    ld b, EDGES / 256
    ld a, (bc)
    call is_switch
    jr nz, _switch
    ld a, (bc)
    push hl
    ld l, c
    call go
    ld c, l
    pop hl
    add hl, de
    jr _node
_switch:
    ex de, hl
    ld l, c
    call same_half
    jr nz, _next
    pop hl
    push hl
    ld (hl), c
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
_next:
    pop hl
    pop bc
    inc hl
    inc hl
    inc hl
    ld de, T_SIZE
    add iy, de
    djnz _train
    ret

; --- Drawing -----------------------------------------------------------------

; Erase the cursor of player IX if it has moved.
erase_cursor:
    ld a, (ix + P_OLD)
    cp $FF
    ret z
    cp (ix + P_NODE)
    ret z
    call cursor_area
    jp restore_area

; Area of a cursor at node A.
cursor_area:
    ld c, a
    and 15
    add a, lane_rows
    ld l, a
    ld h, 0
    ld a, (hl)
    sub 9
    ld b, a
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 15
    ld c, a
    add a, a
    add a, c
    add a, 3
    ld c, a
    ld de, CURSOR_ROWS * 256 + 3
    ret

; Draw it with the picture HL.
draw_cursor:
    push hl
    ld a, (ix + P_NODE)
    call cursor_area
    ld a, (ix + P_NODE)
    cp (ix + P_OLD)
    ld (ix + P_OLD), a
    call nz, mark_area
    call shadow_address
    pop de
    ld b, CURSOR_ROWS
_row:
    push bc
    ld b, 3
_byte:
    ld a, (de)
    inc de
    or (hl)
    ld (hl), a
    inc l
    djnz _byte
    ld bc, 29
    add hl, bc
    pop bc
    djnz _row
    ret

; --- The computer ------------------------------------------------------------

AUTO_DELAY:         equ 9           ; Frames between moving the cursor and changing the switch.

; In the demo, player 1 follows the plans of the trains.
move_auto:
    ld ix, players
    ld hl, auto_timer
    ld a, (hl)
    or a
    jr z, _ready
    dec (hl)
    ret nz
    ld a, (auto_node)
    cp $FF
    ret z
    ld l, a
    ld a, $FF
    ld (auto_node), a
    call change_node
    ld a, AUTO_DELAY
    ld (auto_timer), a
    ret
_ready:
    ; Look at the switches in the order in which trains reach them.  Only the first train counts
    ; for each of them.
    call list_switches
    ld hl, 0
    ld (after_time), hl
_next:
    ld c, 2
    call find_switch
    ld a, 3                         ; Nothing to do: look again a bit later.
    ld (auto_timer), a
    ret z
    ld a, iyl
    ld hl, next_switches
    ld b, TRAIN_COUNT
_entry:
    cp (hl)
    jr nz, _other
    ld (hl), $FF
_other:
    inc hl
    inc hl
    inc hl
    djnz _entry
    ld l, a
    ; HL = lane of this node in the plan of the train.
    push hl
    ld a, iyh
    ld hl, trains + TRAIN_COUNT * T_SIZE + T_PLAN
    ld de, 0 - T_SIZE
_train:
    add hl, de
    dec a
    jr nz, _train
    pop de
    ld a, e
    rrca
    rrca
    rrca
    rrca
    and 15
    call add_hl_a
    ld b, (hl)
    inc hl
    ld a, (hl)
    sub b
    call direction
    ld l, e
    ld h, DIRS / 256
    cp (hl)
    jr z, _next
    ld a, l
    ld (auto_node), a
    call set_cursor
    ld a, AUTO_DELAY
    ld (auto_timer), a
    ret
