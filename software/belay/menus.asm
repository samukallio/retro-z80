; --- Title -------------------------------------------------------------------

TITLE_ROW:          equ 24
TITLE_COLUMN:       equ 6
MENU_ROW:           equ 140
MENU_STEP:          equ 14
MENU_COUNT:         equ 3
MENU_COLUMN:        equ 11
RESULT_ROW:         equ 132             ; Below the sun

title:
    ld sp, STACK_TOP
    call mountain_screen
    ld de, title_text
    ld bc, TITLE_ROW * 256 + TITLE_COLUMN
_letter:
    ld a, (de)
    inc de
    or a
    jr z, _letters_done
    push de
    push bc
    call big_char
    pop bc
    pop de
    ld a, c
    add a, 4
    ld c, a
    jr _letter
_letters_done:
    ld de, menu_text
    ld bc, MENU_ROW * 256 + MENU_COLUMN
    call print
    ld bc, 256 * (MENU_ROW + MENU_STEP) + MENU_COLUMN
    call print
    ld bc, 256 * (MENU_ROW + 2 * MENU_STEP) + MENU_COLUMN
    call print
    ld b, MENU_ROW + 54
    call print_centred
    ld b, MENU_ROW + 76
    call print_record

    ; One climber holds on to the letters, and the other one swings.
    xor a
    ld (zone), a
    ld (wind), a
    ld (burst), a
    ld (cheer), a
    ld hl, climber1
    ld de, climber1 + 1
    ld bc, rope_length - climber1 - 1
    ld (hl), a
    ldir
    ld hl, 127 * 256
    ld (climber1 + C_X), hl
    ld (climber2 + C_X), hl
    ld hl, 256 * (TITLE_ROW + 33)
    ld (climber1 + C_Y), hl
    ld h, TITLE_ROW + 78
    ld (climber2 + C_Y), hl
    ld a, 1
    ld (climber2 + C_VX + 1), a
    ld a, STATE_HANG
    ld (climber1 + C_STATE), a
    ld a, 104
    ld (rope_length), a
    ld a, GRIP_MAX
    ld (climber1 + C_GRIP), a
    ld a, (choice)                  ; The last one
    ld (active), a
    ld hl, song_title
    call play_music
_loop:
    call read_input
    call random                     ; Every mountain is different.
    ld a, 2
    ld (players), a                 ; No arrow.
    ld hl, tick
    inc (hl)
    ; Keep him going.
    ld a, (climber2 + C_VX + 1)
    rla
    ld a, 1 << BTN_LEFT
    jr c, _pushes
    ld a, 1 << BTN_RIGHT
_pushes:
    ld b, a
    ld a, (climber2 + C_Y + 1)
    cp TITLE_ROW + 74
    ld a, b
    jr c, _rests
    ld a, (climber2 + C_VX + 1)     ; Not too fast.
    add a, 3
    cp 6
    ld a, b
    jr c, _push
_rests:
    xor a
_push:
    ld (climber2 + C_INPUT), a
    ld ix, climber2
    ld iy, climber1
    call update_climber
    call solve_rope
    ld ix, climber2
    ld iy, climber1
    call move_climber
    call erase_all
    call draw_rope
    ld ix, climber1
    call draw_climber
    ld ix, climber2
    call draw_climber
    ; The cursor
    ld bc, MENU_ROW * 256 + MENU_COLUMN - 2
    ld d, MENU_COUNT
    ld a, (active)
    ld e, a
_cursor:
    ld a, e
    or a
    ld a, '>'
    jr z, _here
    ld a, ' '
_here:
    call print_char
    dec c
    ld a, b
    add a, MENU_STEP
    ld b, a
    dec e
    dec d
    jr nz, _cursor
    call present
    call any_press
    ld b, a
    and 1 << BTN_UP | 1 << BTN_DOWN | 1 << BTN_SELECT
    jr z, _no_change
    ld c, 1
    bit BTN_UP, b
    jr z, _down
    ld c, MENU_COUNT - 1
_down:
    ld hl, active
    ld a, (hl)
    add a, c
    cp MENU_COUNT
    jr c, _in_menu
    sub MENU_COUNT
_in_menu:
    ld (hl), a
    ld a, SFX_CHANGE
    call play_sfx
_no_change:
    ld a, b
    and 1 << BTN_A | 1 << BTN_START
    jp z, _loop
    ; The practice climb is for one player.
    ld a, (active)
    ld (choice), a
    ld b, 0
    cp MENU_COUNT - 1
    jr nz, _players
    ld b, PRACTICE
    xor a
_players:
    inc a
    ld (players), a
    ld a, b
    jp new_game

; An empty screen with mountains at the bottom.
mountain_screen:
    call clear_screen
    ld hl, title_picture
    ld de, SHADOW + 96 * 32
    jr show_picture
; An empty screen with the sun between mountains, above the results.
sunrise_screen:
    call clear_screen
    ld hl, summit_picture
    ld de, SHADOW + 16 * 32
; Unpack HL to DE, and copy everything to BACK.
show_picture:
    call unpack
    ld hl, SHADOW
    ld de, BACK
    ld bc, $2000
    ldir
    ret

; Draw the character A with 32 x 32 pixels at row B, byte column C.
big_char:
    call glyph
    ex de, hl
    call shadow_address
    ld c, 8
_font_row:
    ld b, 4
_line:
    push bc
    push hl
    ld a, (de)
    ld b, 4
_column:
    ; Two pixels of the font are one byte.
    push af
    and 3
    push hl
    ld hl, wide_pixels
    call add_hl_a
    ld a, (hl)
    pop hl
    ld (hl), a
    set 5, h
    ld (hl), a
    res 5, h
    inc hl
    pop af
    rrca
    rrca
    djnz _column
    pop hl
    ld bc, 32
    add hl, bc
    pop bc
    djnz _line
    inc de
    dec c
    jr nz, _font_row
    ret

wide_pixels:
    db $00, $0F, $F0, $FF

; Print the record at row B: the height, or the time if somebody was on the top.
print_record:
    push bc
    ld hl, (record_time)
    ld a, h
    or l
    jr nz, _time
    ld hl, (record)
    ld a, h
    or l
    jr nz, _height
    pop bc
    ret
_height:
    call height_text
    jr _print
_time:
    call time_digits
_print:
    ld hl, record_text
    pop bc

; Print the text HL, and then DE, in the middle of row B.
print_result:
    push de
    ex de, hl
    ld c, 10
    call print
    pop de
    jp print

; DE = text for the time HL: minutes and seconds in BCD.
time_digits:
    ld de, digits
    ld a, h
    call _two
    ld a, ':'
    ld (de), a
    inc de
    ld a, l
    call _two
    xor a
    ld (de), a
    ld de, digits
    ret
_two:
    push af
    rrca
    rrca
    rrca
    rrca
    call _one
    pop af
_one:
    and $0F
    add a, '0'
    ld (de), a
    inc de
    ret

; --- Game --------------------------------------------------------------------

ROPES:              equ 3
FALL_FRAMES:        equ 90

; Start in zone A.
new_game:
    ld (zone), a
    xor a
    ld (cheer), a
    ld h, a
    ld l, a
    ld (start_height), hl
    ld (height), hl
    ld (seconds), hl                ; ... and minutes
    ld (frames), a
    ld a, ROPES
    ld (ropes), a

start_zone:
    call new_mountain
next_zone:
    ld a, (zone)
    push af
    add a, a
    ld hl, zone_songs
    call add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call play_music
    pop af
    ld de, zone_names
    ld b, a
    inc b
    jr _check
_skip:
    ld a, (de)
    inc de
    or a
    jr nz, _skip
_check:
    djnz _skip
    call show_message

game_loop:
    call read_input
    call any_press
    bit BTN_START, a
    call nz, pause
    call game_step
    call draw_game
    call present
    ; The clock.
    ld hl, frames
    inc (hl)
    ld a, (hl)
    cp 50
    jr c, _same_second
    ld (hl), 0
    inc hl
    ld a, (hl)
    add a, 1
    daa
    ld (hl), a
    cp $60
    jr nz, _same_second
    ld (hl), 0
    inc hl
    ld a, (hl)
    add a, 1
    daa
    jr c, _same_second              ; It stops after 99 minutes.
    ld (hl), a
_same_second:
    ld a, (lost)
    or a
    jr nz, fall
    ld a, (camp_reached)
    or a
    jr z, game_loop

    ; A new camp.
    xor a
    ld (camp_reached), a
    ld a, (zone_made)
    ld (zone), a
    cp ZONE_COUNT
    jp z, summit
    cp PRACTICE_END
    jp z, practised
    ld a, 100
    ld (cheer), a
    ; The next attempt starts from here.
    ld a, (climber1 + C_Y + 1)
    ld hl, camera
    sub (hl)
    ld e, a
    ld d, 0
    ld hl, (top_height)
    or a
    sbc hl, de
    ld (start_height), hl
    ld a, GRIP_MAX
    ld (climber1 + C_GRIP), a
    ld (climber2 + C_GRIP), a
    ; One more rope.
    ld hl, ropes
    ld a, (hl)
    cp ROPES
    adc a, 0
    ld (hl), a
    ld a, SFX_CAMP
    call play_sfx
    jp next_zone

pause:
    ld de, pause_text
    call show_message
_wait:
    call present
    call read_input
    call any_press
    bit BTN_SELECT, a
    jp nz, title                    ; This sets the stack pointer.
    bit BTN_START, a
    jr z, _wait
    ld a, 1
    ld (message_time), a
    ret

; Nobody held on.
fall:
    call stop_music
    ld a, SFX_FALL
    call play_sfx
    ld b, FALL_FRAMES
_frame:
    push bc
    call erase_all
    call draw_looses
    call draw_rocks
    call draw_weather
    call present
    pop bc
    djnz _frame
    ld a, (zone)
    cp PRACTICE                     ; It has no end.
    jp nc, start_zone
    ld hl, ropes
    dec (hl)
    jp nz, start_zone

    call save_height
    ld de, over_text
    ld hl, song_over
    jr end_screen

summit:
    call save_height
    ; A new record?
    ld hl, (seconds)
    ld de, (record_time)
    ld a, d
    or e
    jr z, _record
    sbc hl, de
    add hl, de
    jr nc, _no_record
_record:
    ld (record_time), hl
_no_record:
    ld b, 100                       ; Enjoy the view.
_frame:
    push bc
    ld a, (blink)
    and 8
    add a, 7
    ld (cheer), a
    call draw_game
    call present
    pop bc
    djnz _frame
    ld de, summit_text
    ld hl, song_summit
    jr end_screen

; The end of the last lesson.
practised:
    ld b, 80
_cheer:
    push bc
    call draw_game
    call present
    pop bc
    djnz _cheer
    ld hl, song_summit
    call play_music
    call mountain_screen
    ld de, practised_text
    ld b, 88
    call print_centred
    ld b, 112
    call print_centred
    ld b, 128
    call print_centred
    jr wait_for_start

; Show the text DE, and the results, with the song HL.
end_screen:
    push de
    call play_music
    ld a, (zone)
    cp ZONE_COUNT
    push af
    call z, sunrise_screen
    pop af
    call nz, mountain_screen
    pop de
    ld b, RESULT_ROW
    call print_centred
    ld hl, (height)
    call height_text
    ld hl, height_label
    ld b, RESULT_ROW + 24
    call print_result
    ld hl, (seconds)
    call time_digits
    ld hl, time_text
    ld b, RESULT_ROW + 40
    call print_result
    ld b, RESULT_ROW + 56
    call print_record
    ld de, start_text
    ld b, RESULT_ROW + 84
    call print_centred
wait_for_start:
    ld b, 40                        ; Somebody may still be jumping.
_pause:
    push bc
    call present
    call read_input
    pop bc
    djnz _pause
_wait:
    call present
    call read_input
    call any_press
    and 1 << BTN_A | 1 << BTN_START
    jr z, _wait
    jp title

save_height:
    ld hl, (height)
    ld de, (record)
    or a
    sbc hl, de
    ret c
    add hl, de
    ld (record), hl
    ret
