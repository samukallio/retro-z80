; --- Title, and everything between the levels --------------------------------

MARK_DONE:          equ 1
MARK_COINS:         equ 2           ; All coins
MARK_UNSEEN:        equ 4           ; No guard has begun to run.
MARK_TIME:          equ 8           ; Faster than the time in level_times.

LIVES:              equ 3
LIVES_MAX:          equ 4

title:
    ld sp, STACK_TOP
    call stop_music
    ld a, 1
    ld (no_thief), a
    ld (demo), a                    ; No sound effects.
    call clear_screen
    ld hl, level_title
    call load_level
    call show_all
    ld hl, song_title
    call start_song
    ld hl, text_title
    ld bc, 256 * (PANEL_ROW + 5)
    call print_centred
    ; How many marks there are.
    call count_marks
    or a
    jr z, _no_marks
    push af
    ld bc, 256 * (PANEL_ROW + 3) + 15
    ld a, TILE_MARK
    call put_picture
    inc c
    pop af
    call print_number
    ld hl, text_of
    call print
    ld a, LEVELS * 3
    call print_number
_no_marks:
    ld a, (reached)
    ld (chosen), a
    call show_choice
    call new_presses
_step:
    call play_step
    call new_presses
    ld c, a
    and 1 << BTN_A + 1 << BTN_START
    jp nz, start_game
    ld hl, chosen
    bit BTN_LEFT, c
    jr z, _not_left
    ld a, (hl)
    or a
    jr z, _step
    dec (hl)
    jr _new
_not_left:
    bit BTN_RIGHT, c
    jr z, _step
    ld a, (reached)
    cp (hl)
    jr z, _step
    inc (hl)
_new:
    call show_choice
    jr _step

; The level that the game begins with.
show_choice:
    ld b, PANEL_ROW + 1
    ld e, 1
    call clear_rows
    ld a, (chosen)
    call find_level
    ld b, PANEL_ROW + 1
    ld a, (reached)
    or a
    jr z, _only_one
    ; Arrows, if there is a choice.
    ld a, (chosen)
    or a
    ld c, 2
    ld a, "<"
    call nz, put_char
    ld a, (chosen)
    ld hl, reached
    cp (hl)
    ld c, 29
    ld a, ">"
    call nz, put_char
    ld a, (chosen)
    call show_marks
_only_one:
    ld b, PANEL_ROW + 1
    jp print_night

; Print the number and the name of the level in the middle of row B.
print_night:
    ; Length: "12 NAME"
    ld hl, (level_name)
    ld a, (chosen)
    inc a
    ld c, 30
    cp 10
    jr c, _count
    dec c
_count:
    ld a, (hl)
    inc hl
    dec c
    or a
    jr nz, _count
    inc c
    srl c
    ld a, (chosen)
    inc a
    call print_number
    ld a, " "
    call put_char
    ld hl, (level_name)
    jp print

; The marks of level A, below its name.
show_marks:
    ld hl, level_marks
    rst add_hl_a
    ld a, (hl)
    ld bc, 256 * (PANEL_ROW + 3) + 8
; The marks in A at row B, column C.
put_marks:
    srl a                           ; MARK_DONE
    ld e, 3
_mark:
    srl a
    push af
    ld a, TILE_MARK
    jr c, _there
    ld a, TILE_NO_MARK
_there:
    call put_picture
    pop af
    dec e
    jr nz, _mark
    ret

; A = number of all marks.
count_marks:
    ld hl, level_marks
    ld d, 0
    ld e, LEVELS
_level:
    ld a, (hl)
    inc hl
    srl a
    ld b, 3
_bit:
    srl a
    jr nc, _no
    inc d
_no:
    djnz _bit
    dec e
    jr nz, _level
    ld a, d
    ret

; Find level A, from 0 on.
find_level:
    add a, a
    add a, a
    add a, a
    ld hl, level_table
    rst add_hl_a
    ld de, level_data
    ld bc, 8
    ldir
    ret

start_game:
    ld a, LIVES
    ld (lives), a
    xor a
    ld (no_thief), a
    ld (demo), a
; Play level (chosen), and those after it.
next_level:
    call stop_music
    rst sound
    db SFX_START
    call clear_screen
    ld a, (chosen)
    call find_level
    ; Its name, and a part of the story.
    ld b, 9
    ld hl, text_night
    ld c, 12
    call print
    ld a, (chosen)
    inc a
    call print_number
    ld b, 11
    ld hl, (level_name)
    call print_centred
    ld hl, (level_story)
    ld b, 14
    call print_lines
    ld b, 70
    ld c, 250
    call wait_button
; The same level again.
try_again:
    call stop_music
    ld hl, (level_data)
    call load_level
    call count_coins
    call show_all
    call draw_panel
    call new_presses
    ld a, (chosen)
    and 1
    ld hl, song_level1
    jr z, _song
    ld hl, song_level2
_song:
    call start_song
_step:
    call play_step
    ld a, (outcome)
    or a
    jr z, _step
    dec a
    jr z, caught
    dec a
    jp nz, title
    jp level_won

count_coins:
    ld hl, THINGS
    ld de, THING_SIZE
    ld b, THINGS_MAX
    ld c, 0
_thing:
    ld a, (hl)
    cp THING_COIN
    jr nz, _next
    inc c
_next:
    add hl, de
    djnz _thing
    ld a, c
    ld (coins_all), a
    ret

; A guard has caught the thief.
caught:
    call stop_music
    rst sound
    db SFX_CAUGHT
    ld hl, lives
    dec (hl)
    ; The thief blinks.
    ld a, 12
_blink:
    push af
    call begin_list
    call restore_sprites
    call place_sprites
    pop af
    push af
    rra
    jr nc, _visible
    xor a
    ld (sprites + P_IMAGE + 1), a
_visible:
    call draw_sprites
    call list_sprites
    call end_list
    call panel_work
    call show_list
    call wait_step
    pop af
    dec a
    jr nz, _blink
    ld a, (lives)
    or a
    jr z, game_over
    ld hl, text_caught
    call show_hint
    ld b, 20
    ld c, 90
    call wait_button
    jp try_again

game_over:
    ld hl, song_over
    call start_song
    call clear_screen
    ld b, 11
    ld hl, text_over
    call print_lines
    ld b, 50
    ld c, 255
    call wait_button
    jp title

; Show the two texts at HL instead of the hint.
show_hint:
    push hl
    ld b, HINT_ROW
    ld e, 3
    call clear_rows
    pop hl
    ld b, HINT_ROW
; Print lines in the middle, from row B on, until there is an empty one.
print_lines:
    ld a, (hl)
    or a
    ret z
    push bc
    call print_centred
    pop bc
    inc b
    inc b
    jr print_lines

wait_step:
    ld a, (frame_count)
    add a, 4
    ld c, a
_wait:
    push bc
    call poll_input
    pop bc
    ld a, (frame_count)
    cp c
    jr nz, _wait
    ret

; Wait at least B frames, and then for a button, or until C frames have passed.
wait_button:
    call new_presses
    ld d, 0
_frame:
    push bc
    push de
    call wait_frame
    call poll_input
    pop de
    pop bc
    inc d
    ld a, d
    cp c
    ret z
    cp b
    jr c, _frame
    push bc
    call new_presses
    pop bc
    and 1 << BTN_A + 1 << BTN_B + 1 << BTN_START
    jr z, _frame
    ret

wait_frame:
    ld hl, frame_count
    ld a, (hl)
_wait:
    cp (hl)
    jr z, _wait
    ret

level_won:
    ld hl, song_won
    call start_song
    ld a, 12
_pause:
    push af
    call wait_step
    pop af
    dec a
    jr nz, _pause
    ; What it has earned.
    ld c, MARK_DONE
    ld a, (coins)
    ld hl, coins_all
    cp (hl)
    jr nz, _no_coins
    ld c, MARK_DONE + MARK_COINS
_no_coins:
    ld a, (times_seen)
    or a
    jr nz, _was_seen
    set 2, c                        ; MARK_UNSEEN
_was_seen:
    ld a, (chosen)
    add a, a
    ld hl, level_times
    rst add_hl_a
    ld de, (seconds)                ; D = minutes, E = seconds
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    or a
    sbc hl, de
    jr c, _slow
    set 3, c                        ; MARK_TIME
_slow:
    ld a, c
    ld (marks), a
    ld a, (chosen)
    ld hl, level_marks
    rst add_hl_a
    ld a, (hl)
    or c
    ld (hl), a
    ld a, (chosen)
    inc a
    cp LEVELS
    jr z, _last
    ld hl, reached
    cp (hl)
    jr c, _last
    ld (hl), a
_last:
    call keep_records
    call clear_screen
    ld bc, 7 * 256 + 12
    ld hl, text_night
    call print
    ld a, (chosen)
    inc a
    call print_number
    ld b, 9
    ld hl, text_won
    call print_centred
    ; One row for every mark.
    ld bc, 13 * 256 + 7
    ld a, (marks)
    bit 1, a
    call put_mark
    ld hl, text_coins
    call print
    ld a, (coins)
    call print_number
    ld hl, text_of
    call print
    ld a, (coins_all)
    call print_number
    ld bc, 15 * 256 + 7
    ld a, (marks)
    bit 2, a
    call put_mark
    ld hl, text_never
    ld a, (times_seen)
    or a
    jr z, _never
    ld hl, text_seen
    call print
    ld a, (times_seen)
    call print_number
    ld a, "X"
    call put_char
    jr _time
_never:
    call print
_time:
    ld bc, 17 * 256 + 7
    ld a, (marks)
    bit 3, a
    call put_mark
    ld hl, text_time
    call print
    ld hl, seconds
    call print_time
    inc c
    ld a, (chosen)
    add a, a
    ld hl, level_times
    rst add_hl_a
    push hl
    ld hl, text_par
    call print
    pop hl
    call print_time
    ; All coins give another life.
    ld a, (marks)
    bit 1, a
    jr z, _no_life
    ld hl, lives
    ld a, (hl)
    cp LIVES_MAX
    jr nc, _no_life
    inc (hl)
    ld b, 21
    ld hl, text_life
    call print_centred
_no_life:
    ld b, 60
    ld c, 255
    call wait_button
    ld hl, chosen
    inc (hl)
    ld a, (hl)
    cp LEVELS
    jp nz, next_level
    jr the_end

; A mark at row B, column C: NZ = it is there.
put_mark:
    ld a, TILE_MARK
    jr nz, _there
    ld a, TILE_NO_MARK
_there:
    call put_picture
    inc c
    ret

; Print the time at HL: seconds and minutes.
print_time:
    inc hl
    ld a, (hl)
    dec hl
    cp $10
    jr nc, _long
    add a, "0"
    call put_char
    jr _seconds
_long:
    call print_bcd
_seconds:
    ld a, ":"
    call put_char
    ld a, (hl)
    jp print_bcd

; The story is over: the lighthouse shines again.
the_end:
    call stop_music
    ld a, 1
    ld (no_thief), a
    ld (demo), a
    ld hl, level_end
    call load_level
    call clear_screen_end
    ld hl, song_end
    call start_song
    ld hl, text_end
_page:
    push hl
    ld b, PANEL_ROW + 1
    ld e, 4
    call clear_rows
    pop hl
    ld b, PANEL_ROW + 1
    call print_centred
    ld b, PANEL_ROW + 3
    call print_centred
    push hl
    call new_presses
    ld b, 150
_step:
    push bc
    call play_step
    pop bc
    ld a, (presses)
    and 1 << BTN_A + 1 << BTN_START
    jr z, _go_on
    ld a, b
    cp 125
    jr c, _next
_go_on:
    djnz _step
_next:
    pop hl
    ld a, (hl)
    or a
    jr nz, _page
    ; The last page stays.
_stay:
    call play_step
    call new_presses
    and 1 << BTN_A + 1 << BTN_START
    jr z, _stay
    jp title

clear_screen_end:
    ld b, 0
    ld e, 6
    ld b, PANEL_ROW
    call clear_rows
    jp show_all

; Start was pressed during a level.
pause:
    ld hl, text_pause
    call show_hint
    ld a, (music_on)
    push af
    call stop_music
    call wait_glyphs
    call new_presses
_wait:
    call wait_frame
    call poll_input
    call new_presses
    bit BTN_B, a
    jr nz, _leave
    and 1 << BTN_A + 1 << BTN_START
    jr z, _wait
    pop af
    ld (music_on), a
    call new_presses
    jp draw_hint
_leave:
    pop af
    ld a, OUTCOME_LEFT
    ld (outcome), a
    ret
