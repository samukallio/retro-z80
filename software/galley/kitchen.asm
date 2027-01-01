; --- Kitchen: cells, cooking, orders ------------------------------------------

; Times in frames, for the work of cooks,
BOARD_TIME:         equ 90
TABLE_TIME:         equ 110
SINK_TIME:          equ 75
; and in steps of 4 frames for what goes on without them.
PAN_TIME:           equ 60
PAN_BURN:           equ 130
POT_TIME:           equ 90
POT_BURN:           equ 180
OVEN_TIME:          equ 75
PLATE_TIME:         equ 60          ; Until a plate comes back.

MISSED_COST:        equ 10

; Put the kitchen number (kitchen) together.
load_kitchen:
    ld hl, cook1
    ld de, cook1 + 1
    ld bc, kitchen - cook1 - 1
    ld (hl), 0
    ldir
    ld hl, frames
    ld de, frames + 1
    ld bc, LOGIC_END - frames - 1
    ld (hl), 0
    ldir
    ; Wall everywhere, and nothing else.
    ld hl, KIND
_wall:
    ld (hl), K_WALL
    inc l
    jr nz, _wall
    ld hl, ITEM
    ld de, ITEM + 1
    ld bc, $03FF
    ld (hl), 0
    ldir
    ld a, 1
    ld (cook2 + C_NUMBER), a

    call kitchen_data
    ld de, seconds
    ldi
    ldi
    ld a, (hl)
    ld (order_every), a
    inc hl
    ld a, (hl)
    ld (order_step), a
    inc hl
    ld a, (hl)
    ld (plates), a
    inc hl
    ld ix, cook1
    call _place
    ld ix, cook2
    call _place
    ld de, menu
    ld bc, 8
    ldir
    ; The goals depend on the number of players.
    ld a, (players)
    dec a
    ld bc, 6
    jr z, _goals
    add hl, bc
_goals:
    push af
    ld de, goals
    ldir
    pop af
    jr nz, _cells
    ld c, 6
    add hl, bc
_cells:
    ld e, 0                         ; Cell
_run:
    ld b, (hl)
    inc hl
    ld a, b
    or a
    jr z, _waves
    ld c, (hl)
    inc hl
_cell:
    push bc
    push hl
    ld l, e
    ld h, KIND / 256
    call set_cell
    pop hl
    pop bc
    inc e
    ld a, e
    and $0F
    cp KITCHEN_W
    jr nz, _same_row
    inc e
_same_row:
    djnz _cell
    jr _run
_waves:
    ld (wave_start), hl
    ld (wave_next), hl
    ld a, 50
    ld (frames), a
    ld a, 1
    ld (order_timer), a
    ld (clock_changed), a
    ld (score_changed), a
    jp start_tape

; Put the cook IX into the cell (HL), and go on to the next byte.
_place:
    ld a, (hl)
    inc hl
    ld b, a
    and $0F
    rlca
    rlca
    rlca
    rlca
    add a, KITCHEN_X + 8
    ld (ix + C_X + 1), a
    ld a, b
    and $F0
    add a, KITCHEN_Y + 8
    ld (ix + C_Y + 1), a
    ld (ix + C_DIR), DIR_DOWN
    ret

; HL = data of the kitchen, see kitchens() in tools/gfx.py.
kitchen_data:
    ld a, (kitchen)
    ld hl, kitchens
    jp word_at

; The cell HL gets the kind C.
set_cell:
    ld a, c
    cp K_COUNT
    jr c, _kind
    ; A crate
    ld (hl), K_CRATE
    sub K_COUNT - 1
    ld h, AUX / 256
    ld (hl), a
    ld h, ITEM / 256
    ld (hl), a
    ret
_kind:
    ld (hl), a
    cp K_RACK
    jr z, _rack
    cp K_RETURN
    jr z, _return
    cp K_POT
    ret c
    cp K_OVEN + 1
    ret nc
    ; It cooks.
    ld a, l
    ld hl, station_count
    ld c, (hl)
    inc (hl)
    ld b, 0
    ld hl, stations
    add hl, bc
    ld (hl), a
    ret
_rack:
    ld a, l
    ld (rack), a
    ld h, AUX / 256
    ld a, (plates)
    ld (hl), a
    ret
_return:
    ld a, l
    ld (return), a
    ret

; Draw the cell L soon.  Keeps everything but AF and H.
queue_cell:
    ld h, QUEUED / 256
    ld a, (hl)
    or a
    ret nz
    inc (hl)
    push bc
    ld c, l
    ld a, (queue_in)
    ld b, a
    inc a
    and QUEUE_SIZE - 1
    ld (queue_in), a
    ld a, b
    ld hl, queue
    call add_hl_a
    ld (hl), c
    ld l, c
    pop bc
    ret

; --- Putting things together --------------------------------------------------

; What the board makes of each item, and the pan.
cut_table:
    db 0, I_FILLET, I_CARROTS, I_ONIONS, 0, I_STEAK
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
fry_table:
    db 0, 0, 0, 0, 0, 0, I_FRIED, 0, 0, I_GRILLED
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

; A plate, another thing, and both of them together.
plate_table:
    db I_PLATE, I_FILLET, I_D_FILLET
    db I_PLATE, I_CARROTS, I_D_CARROT
    db I_PLATE, I_ONIONS, I_D_ONION
    db I_PLATE, I_FRIED, I_D_FRIED
    db I_PLATE, I_GRILLED, I_D_STEAK
    db I_PLATE, I_BREAD, I_D_BREAD
    db I_D_CARROT, I_ONIONS, I_D_SALAD
    db I_D_ONION, I_CARROTS, I_D_SALAD
    db I_D_CARROT, I_FRIED, I_D_FRIED_CARROT
    db I_D_FRIED, I_CARROTS, I_D_FRIED_CARROT
    db I_D_BREAD, I_FRIED, I_D_SANDWICH
    db I_D_FRIED, I_BREAD, I_D_SANDWICH
    db I_D_ONION, I_GRILLED, I_D_STEAK_ONION
    db I_D_STEAK, I_ONIONS, I_D_STEAK_ONION
; The same for what is in a pot.
pot_table:
    db 0, I_CARROTS, POT_CARROT
    db 0, I_ONIONS, POT_ONION
    db 0, I_FILLET, POT_FISH
    db POT_CARROT, I_CARROTS, POT_COOKS
    db POT_ONION, I_ONIONS, POT_COOKS + 1
    db POT_FISH, I_ONIONS, POT_COOKS + 2
    db POT_ONION, I_FILLET, POT_COOKS + 2
    db NONE

NONE:               equ $FF

; What a dish is worth, from I_PLATE on.
dish_values:
    db 0, 20, 20, 20, 40, 30, 50, 30, 60, 50, 70, 50, 50, 60

; A = what becomes of the things B and C, or 0.  One of them has to be a plate.  Keeps the rest.
combine:
    ld a, b
    cp c
    jr nc, _ordered                 ; Plates have the higher numbers.
    push bc
    ld b, c
    ld c, a
    call _ordered
    pop bc
    ret
_ordered:
    push hl
    ld hl, plate_table
    jr find_pair
; The same for the thing C in a pot with B.
pot_pair:
    push hl
    ld hl, pot_table
find_pair:
    push de
_next:
    ld a, (hl)
    cp NONE
    jr z, _nothing
    inc hl
    cp b
    ld a, (hl)
    inc hl
    ld d, (hl)
    inc hl
    jr nz, _next
    cp c
    jr nz, _next
    ld a, d
    jr _found
_nothing:
    xor a
_found:
    pop de
    pop hl
    ret

; Put the item A into the cell L.  Carry is set if this is possible.  With (dry), nothing happens
; otherwise.  Keeps L, and changes the rest except for DE, IX and IY.
put:
    push de
    ld c, a
    ld h, KIND / 256
    ld a, (hl)
    ld h, ITEM / 256
    ld b, (hl)
    push hl
    ld hl, put_kinds
    call word_at
    ex de, hl
    pop hl
    call jump_de                    ; B = what is there then.
    pop de
    ret nc
    ld a, (dry)
    or a
    scf
    ret nz
    ld (hl), b
    ld h, KIND / 256
    ld a, (hl)
    cp K_BOARD
    jr c, _no_station
    ld h, PROG / 256
    ld (hl), 0
_no_station:
    call queue_cell
    scf
    ret

jump_de:
    push de
    ret

put_kinds:
    dw put_surface, put_never, put_never, put_surface, put_surface, put_crate
    dw put_board, put_table, put_pot, put_pan, put_oven, put_never
    dw put_rack, put_never, put_sink, put_hatch, put_bin

; For all of these: C = item, B = what is there, HL = its place in ITEM.
put_surface:
    ld a, b
    or a
    jr z, put_empty
    inc a
    ret z                           ; I_RESERVED.  Carry is clear.
    call combine
    or a
    ret z
    ld b, a
    scf
    ret
put_empty:
    ld b, c
    scf
    ret
put_never:
    or a
    ret
put_crate:
    ld h, AUX / 256
    ld a, (hl)
    ld h, ITEM / 256
    cp c
    scf
    ret z
    or a
    ret
put_board:
    ld a, c
    cp I_TUNA
    jr z, put_never
    ld de, cut_table
put_by_table:
    ld a, b
    or a
    jr nz, put_never
    ld a, c
    add a, e
    ld e, a
    adc a, d
    sub e
    ld d, a
    ld a, (de)
    or a
    jr nz, put_empty
    ret
put_pan:
    ld de, fry_table
    jr put_by_table
put_table:
    ld a, c
    cp I_TUNA
    jr nz, put_never
put_if_empty:
    ld a, b
    or a
    jr z, put_empty
    or a
    ret
put_oven:
    ld a, c
    cp I_DOUGH
    jr nz, put_never
    jr put_if_empty
put_pot:
    call pot_pair
    or a
    ret z
    ld b, a
    scf
    ret
put_rack:
    ld a, c
    cp I_PLATE
    jr nz, put_never
    ld a, (plates)
    or a
    jr z, _taken
    jr one_more
_taken:
    scf
    ret
put_sink:
    ld a, c
    cp I_DIRTY
    jr nz, put_never
; One more plate in the cell, unless this is only a question.
one_more:
    ld a, (dry)
    or a
    scf
    ret nz
    ld h, AUX / 256
    inc (hl)
    ld h, ITEM / 256
    scf
    ret
put_bin:
    ld a, c
    cp I_DIRTY
    jr nc, put_never
    ld b, 0
    ld a, (dry)
    or a
    scf
    ret nz
    ld a, SFX_SPLASH
    call play_sfx
    scf
    ret
put_hatch:
    push hl
    call find_order
    jr nc, _wrong
    ld a, (dry)
    or a
    call z, serve
    scf
_wrong:
    pop hl
    ld b, 0
    ret

; Take what lies in the cell L: A = item, or 0 if there is nothing that can be taken by hand.
; Keeps L.
take:
    ld h, KIND / 256
    ld a, (hl)
    ld h, ITEM / 256
    ld c, (hl)
    cp K_CRATE
    jr z, _crate
    cp K_RACK
    jr z, _rack
    cp K_RETURN
    jr z, _return
    cp K_POT
    jr z, _pot
    cp K_PAN
    jr z, _pan
    cp K_OVEN
    jr z, _pan
    ld a, c
    or a
    ret z
    inc a
    ret z                           ; I_RESERVED
    ; There are two steaks in a tuna.
    ld h, AUX / 256
    ld a, (hl)
    or a
    jr z, _last
    dec (hl)
    ld a, c
    ret
_last:
    ld h, ITEM / 256
    ld (hl), 0
    ld h, PROG / 256
    ld (hl), 0
    call queue_cell
    ld a, c
    ret
_crate:
    ld a, c
    ret
_rack:
    ld a, (plates)
    or a
    ld a, I_PLATE
    ret z
    ld c, a
    jr _one_less
_return:
    ld c, I_DIRTY
_one_less:
    ld h, AUX / 256
    ld a, (hl)
    or a
    ret z
    dec (hl)
    call queue_cell
    ld a, c
    ret
_pot:
    ; Only the first thing, or what is burnt.
    ld a, c
    cp POT_BURNT
    ld c, I_BURNT
    jr z, _last
    cp POT_COOKS
    jr nc, _nothing
    sub POT_CARROT
    jr c, _nothing
    ld c, I_CARROTS
    jr z, _last
    dec a
    ld c, I_ONIONS
    jr z, _last
    ld c, I_FILLET
    jr _last
_pan:
    ; Not before it is done.
    ld a, c
    cp I_FRIED
    jr nc, _last
_nothing:
    xor a
    ret

; Take what is in the cell L with the plate B: A = the plate then, or 0.
take_with_plate:
    ld h, KIND / 256
    ld a, (hl)
    ld h, ITEM / 256
    cp K_CRATE
    jr z, _never
    cp K_RETURN
    jr nc, _never
    cp K_POT
    jr z, _pot
    ld c, (hl)
    cp K_PAN
    ld a, c
    jr nz, _done
    cp I_FRIED                      ; Not before it is done.
    jr c, _never
_done:
    cp I_DIRTY                      ; Not another plate.
    jr nc, _never
    call combine
    or a
    ret z
_taken:
    push af
    call take
    pop af
    ret
_pot:
    ld a, b
    cp I_PLATE
    jr nz, _never
    ld a, (hl)
    sub POT_READY
    jr c, _never
    cp 3
    jr nc, _never
    add a, I_SOUP_CARROT
    ld (hl), 0
    ld h, PROG / 256
    ld (hl), 0
    push af
    call queue_cell
    pop af
    ret
_never:
    xor a
    ret

; --- Cooking ------------------------------------------------------------------

; Every 4 frames.
update_stations:
    ld a, (station_count)
    or a
    jr z, _plates
    ld b, a
    ld de, stations
_station:
    ld a, (de)
    inc de
    push bc
    push de
    ld l, a
    call update_station
    pop de
    pop bc
    djnz _station
_plates:
    xor a
    ld (bellows_work), a
    ; Plates come back.
    ld hl, dirty_due
    ld a, (return)
    call plates_back
    ld hl, clean_due
    ld a, (rack)

; A plate for the cell A after some time, if the counter HL is not 0.  Its timer comes after it.
plates_back:
    ld e, a
    ld a, (hl)
    or a
    ret z
    inc hl
    inc (hl)
    ld a, (hl)
    cp PLATE_TIME
    ret c
    ld (hl), 0
    dec hl
    dec (hl)
    ld l, e
    ld h, AUX / 256
    inc (hl)
    call queue_cell
    ld a, SFX_PLATE
    jp play_sfx

update_station:
    ld h, KIND / 256
    ld a, (hl)
    ld h, ITEM / 256
    ld c, (hl)
    inc c
    dec c
    ret z
    cp K_POT
    jr z, _pot
    cp K_OVEN
    jr z, _oven
    ; A pan
    ld a, c
    cp I_BURNT
    ret z
    cp I_FRIED
    jr nc, _burns
    ld de, fry_table
    add a, e
    ld e, a
    adc a, d
    sub e
    ld d, a
    ld a, (de)
    ld c, a                         ; What becomes of it.
    ld b, PAN_TIME
    jr _cook
_burns:
    ld c, I_BURNT
    ld b, PAN_BURN
    jr _burn
_oven:
    ld a, c
    cp I_DOUGH
    ret nz                          ; Bread does not burn without the bellows.
    ld a, (bellows_work)
    or a
    ret z
    ld c, I_BREAD
    ld b, OVEN_TIME
    jr _cook
_pot:
    ld a, c
    cp POT_COOKS
    ret c
    cp POT_BURNT
    ret z
    cp POT_READY
    jr nc, _pot_burns
    add a, POT_READY - POT_COOKS
    ld c, a
    ld b, POT_TIME
_cook:
    call _advance
    ret nz
    ld a, SFX_DONE
    jp play_sfx
_pot_burns:
    ld c, POT_BURNT
    ld b, POT_BURN
_burn:
    call _advance
    ld a, SFX_BURNT
    jp z, play_sfx
    ; A warning at the end.
    ld a, b
    sub (hl)
    cp 50
    ret nc
    and 7
    ret nz
    ld a, SFX_WARN
    jp play_sfx

; One more step of B.  After the last one, there is C in the cell, and Z is set.
_advance:
    ld h, PROG / 256
    inc (hl)
    ld a, (hl)
    cp b
    jr nc, _done
    and 3
    push hl
    call z, queue_cell
    pop hl
    or 1
    ret
_done:
    ld (hl), 0
    ld h, ITEM / 256
    ld (hl), c
    call queue_cell
    xor a
    ret

; --- Orders -------------------------------------------------------------------

; HL = the order of the dish C that has the least time left.  Carry is set if there is one.
; Changes AF, B and DE.
find_order:
    ld hl, orders
    ld de, 0                        ; The best one so far
    ld b, ORDER_COUNT
_order:
    ld a, (hl)
    cp c
    jr nz, _other
    ld a, d
    or e
    jr z, _better
    inc hl
    inc de
    ld a, (de)
    dec de
    cp (hl)
    dec hl
    jr c, _other
_better:
    ld d, h
    ld e, l
_other:
    inc hl
    inc hl
    inc hl
    djnz _order
    ld a, d
    or e
    ret z
    ex de, hl
    scf
    ret

; The dish C is served for the order HL.
serve:
    ld (hl), 0
    call ticket_changed
    inc hl
    ; Half of the bar is the tip.
    ld e, (hl)
    srl e
    ld a, c
    sub I_PLATE
    ld hl, dish_values
    call add_hl_a
    ld a, (hl)
    add a, e
    ld hl, (score)
    call add_hl_a
    ld (score), hl
    ld hl, served
    inc (hl)
    ld a, 1
    ld (score_changed), a
    ld a, SFX_SERVE
    call play_sfx
    ; The plate comes back later.
    ld a, (return)
    or a
    jr z, plate_broken
    ld hl, dirty_due
    inc (hl)
    ret

; A new plate comes into the rack.
plate_broken:
    ld a, (plates)
    or a
    ret z
    ld hl, clean_due
    inc (hl)
    ret

; The order HL has to be drawn.  Keeps everything but AF.
ticket_changed:
    push hl
    push de
    ld de, orders
    or a
    sbc hl, de
    ld a, l
    ld l, 1
_which:
    sub O_SIZE
    jr c, _found
    sla l
    jr _which
_found:
    ld a, (tickets_changed)
    or l
    ld (tickets_changed), a
    pop de
    pop hl
    ret

; Every frame.
update_orders:
    ld hl, orders
    ld b, ORDER_COUNT
_order:
    ld a, (hl)
    or a
    jr z, _next
    inc hl
    inc hl
    dec (hl)
    jr nz, _wait
    ld a, (order_step)
    ld (hl), a
    dec hl
    dec (hl)
    ld a, (hl)
    dec hl
    push af
    call ticket_changed
    pop af
    or a
    jr nz, _last_call
    ; Too late.
    ld (hl), a
    push hl
    ld hl, missed
    inc (hl)
    ld hl, (score)
    ld de, MISSED_COST
    sbc hl, de
    jr nc, _enough
    ld hl, 0
_enough:
    ld (score), hl
    ld a, 1
    ld (score_changed), a
    ld a, SFX_MISSED
    call play_sfx
    pop hl
    jr _next
_last_call:
    cp 5
    ld a, SFX_HURRY
    call z, play_sfx
    jr _next
_wait:
    dec hl
    dec hl
_next:
    inc hl
    inc hl
    inc hl
    djnz _order
    ret

; Every second.
next_order:
    ; Nobody has to wait for work.
    ld hl, orders
    ld de, O_SIZE
    ld b, ORDER_COUNT
    xor a
_any:
    or (hl)
    add hl, de
    djnz _any
    or a
    jr z, _now
    ld hl, order_timer
    dec (hl)
    ret nz
_now:
    ld a, (order_every)
    ld (order_timer), a
    ld hl, orders
    ld b, ORDER_COUNT
_free:
    ld a, (hl)
    or a
    jr z, _found
    add hl, de
    djnz _free
    ret
_found:
    call _pick
    ld c, a
    ld a, (last_dish)
    cp c
    call z, _pick                   ; Not too many of the same.
    ld (hl), c
    ld a, c
    ld (last_dish), a
    call ticket_changed
    inc hl
    ld (hl), 24
    inc hl
    ld a, (order_step)
    ld (hl), a
    ld a, SFX_ORDER
    jp play_sfx
_pick:
    push hl
    call random
    and 7
    ld hl, menu
    call add_hl_a
    ld a, (hl)
    ld c, a
    pop hl
    ret

; The clock.  Carry is set when the time is over.
update_clock:
    or a                            ; Clear carry.
    ld hl, frames
    dec (hl)
    ret nz
    ld (hl), 50
    ld a, 1
    ld (clock_changed), a
    inc hl
    ld a, (hl)
    inc hl
    or (hl)
    scf
    ret z
    dec hl
    ld a, (hl)
    sub 1
    daa
    jr nc, _same_minute
    inc hl
    dec (hl)
    dec hl
    ld a, $59
_same_minute:
    ld (hl), a
    ; The last seconds
    inc hl
    ld b, (hl)
    inc b
    dec b
    jr nz, _enough
    cp $10
    ld a, SFX_TICK
    call c, play_sfx
_enough:
    call next_order
    or a
    ret
