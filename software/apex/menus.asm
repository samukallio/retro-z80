; --- Text on the screen ------------------------------------------------------
;
; The upper part of the picture is only changed by these jobs, one in every step.

; Show a text: DE = address of the position in the VRAM (word) and the height of a pixel (1 or
; 2), followed by the text, which ends with a 0.  The number of characters is even.  The height 0
; means that it is a picture.
show_text:
    ld hl, 3
    add hl, de
; The same with the text at HL.
show_text_at:
    push hl
    ld hl, queue_length
    ld a, (hl)
    inc (hl)
    add a, a
    add a, a
    ld hl, queue
    call add_hl_a
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    pop de
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; A message of 24 characters in the middle, for 2 seconds.
show_message:
    ld a, 100
    ld (message_time), a
    ld de, place_message
    jr show_text_at

; Clear the picture above the road, and show the stars.
clear_top:
    xor a
    ld (queue_length), a
    ld (message_time), a
    inc a
    ld (clearing), a
    ld hl, $FFFF
    ld (shown), hl
    ld (shown + 1), hl
    ret

; If there is nothing else to do: does one of the numbers have to change?
update_hud:
    ld hl, clearing
    ld a, (queue_length)
    or (hl)
    ret nz
    ld hl, message_time
    ld a, (hl)
    or a
    jr z, _no_message
    dec (hl)
    ld hl, text_empty
    ld de, place_message
    jr z, show_text_at
_no_message:
    ld a, (engine_on)               ; Not with the title or a result
    or a
    ret z
    ld bc, shown
    ld h, 0
    ld a, (seconds)
    ld l, a
    ld de, place_time
    call _compare
    ld a, (place)
    ld l, a
    ld de, place_place
    call _compare
    ld a, (frame_count)
    and 6
    ret nz                          ; Not too often
    ld hl, (speed)
    add hl, hl
    add hl, hl                      ; km/h = 4 * speed
    ld l, h
    ld a, (speed + 1)
    rlca
    rlca
    and 3
    ld h, a
    ld de, place_speed
_compare:
    ld a, (bc)
    cp l
    jr nz, _change
    inc bc
    ret
_change:
    ld a, l
    ld (bc), a
    push de
    ld de, number
    call write_number
    pop de
    ld hl, number
    pop bc                          ; Only one of them in every step
    jp show_text_at

; Write HL as 3 digits to DE.
write_number:
    inc de
    inc de
    ld c, 10
    call _digit
    call _digit_or_space
_digit_or_space:
    ld a, h
    or l
    ld a, " "
    jr z, _write
_digit:
    call divide
    add a, "0"
_write:
    ld (de), a
    dec de
    ret

hud_done:
    ld hl, (draw_return)
    jp (hl)

; Do one of the jobs: add it to the list.
hud:
    pop hl
    ld (draw_return), hl
    check_space
    exx
    ld b, $22
    ld e, $21
    exx
    ld a, (clearing)
    or a
    jp nz, clear_rows
    ld hl, queue_length
    ld a, (hl)
    or a
    jr z, hud_done
    dec (hl)
    ; Take the first text.  The others move up.
    ld hl, (queue + 2)
    ld (text_next), hl
    ld ix, (queue)
    ld hl, queue + 4
    ld de, queue
    ld bc, 4 * (QUEUE_SIZE - 1)
    ldir
    ; Print it.
    ld e, (ix + 0)
    ld d, (ix + 1)                  ; Address
    ld a, (ix + 2)
    or a
    jr z, _picture
    ld (_height + 1), a
_pair:
    ld hl, (text_next)
    ld a, (hl)
    or a
    jr z, hud_done
    inc hl
    ld c, (hl)
    inc hl
    ld (text_next), hl
    call _glyph
    push hl
    pop ix
    ld a, c
    call _glyph
    push de
    exx
    pop hl
    exx
    inc de
    inc de
    ld c, 8
_row:
    ld a, (ix + 0)
    inc ix
    exx
    ld d, a
    exx
    ld a, (hl)
    inc hl
    exx
    ld c, a
    exx
_height:
    ld b, 1
_line:
    exx
    push hl
    push bc
    push de
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    exx
    djnz _line
    dec c
    jr nz, _row
    jr _pair
    ; HL = picture of the character A.
_glyph:
    sub 32
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    push de
    ld de, font_data
    add hl, de
    pop de
    ret
    ; A picture: its width in words, number of rows, and the data
_picture:
    push de
    exx
    pop hl
    exx
    ld hl, (text_next)
    ld a, (hl)
    ld ixl, a
    inc hl
    ld a, (hl)
    ld ixh, a
    inc hl
_picture_row:
    ld b, ixl
_word:
    ld a, (hl)
    inc hl
    exx
    ld d, a
    exx
    ld a, (hl)
    inc hl
    exx
    ld c, a
    push hl
    push bc
    push de
    inc hl
    inc hl
    exx
    djnz _word
    ld a, 32
    sub ixl
    sub ixl
    exx
    add a, l
    ld l, a
    jr nc, _same_page2
    inc h
_same_page2:
    exx
    dec ixh
    jr nz, _picture_row
    jp hud_done

; Clear 4 rows, or draw a star after the last ones.  A = number + 1.
clear_rows:
    ld hl, clearing
    inc (hl)
    dec a
    cp FIRST_ROW / 4
    jr nc, _star
    rrca
    ld h, a
    and $80
    ld l, a
    ld a, h
    and $7F
    or VRAM / 256
    ld h, a
    exx
    ld c, 0
    ld d, c
    exx
    ld b, 64
_word:
    push hl
    exx
    push bc
    push de
    exx
    inc hl
    inc hl
    djnz _word
    jp hud_done
_star:
    cp FIRST_ROW / 4 + 30
    jr c, _more
    ld (hl), 0
    jp hud_done
_more:
    call random                     ; The stack is still in order after this.
    ld l, a
    call random
    and 3
    ld h, a
    res 0, l
    ld bc, VRAM + 72 * 32
    add hl, bc
    push hl
    ld a, l
    rrca
    and $11
    exx
    ld c, a
    ld d, 0
    push bc
    push de
    exx
    jp hud_done

; Places and heights
place_time:     dw VRAM + 20 * 32 + 2
                db 2
place_speed:    dw VRAM + 20 * 32 + 12
                db 2
place_place:    dw VRAM + 20 * 32 + 26
                db 2
place_message:  dw VRAM + 60 * 32 + 4
                db 1
place_moon:     dw VRAM + 76 * 32 + 26
                db 0
place_cup:      dw VRAM + 42 * 32 + 26
                db 0
place_logo:     dw VRAM + 18 * 32 + 4
                db 0
                dw VRAM + 26 * 32 + 4
                db 0
                dw VRAM + 34 * 32 + 4
                db 0
                dw VRAM + 42 * 32 + 4
                db 0

text_heads:     dw VRAM + 10 * 32 + 2
                db 1, "TIME      SPEED         PLACE ", 0
text_best:      dw VRAM + 4 * 32 + 10
                db 1, "BEST  "
best_digits:    db "    ", 0
text_start:     dw VRAM + 80 * 32 + 10
                db 1, "PRESS START ", 0
text_stage:     dw VRAM + 60 * 32 + 6
                db 1, "STAGE "
stage_digit:    db "1   "
stage_letters:  db "          ", 0
text_empty:     db "                        ", 0
text_crash:     db "         CRASH          ", 0
text_check:     db "       CHECKPOINT       ", 0
text_go:        db "           GO           ", 0
text_pause:     db "         PAUSED         ", 0
text_over:      dw VRAM + 20 * 32 + 6
                db 2, "TIME IS UP  ", 0
text_finish:    dw VRAM + 20 * 32 + 6
                db 2, "FINISH  ", 0
text_tour:      dw VRAM + 20 * 32 + 6
                db 2, "TOUR COMPLETE ", 0
text_place:     dw VRAM + 46 * 32 + 6
                db 1, "PLACE "
result_place:   db "1       "
place_points:   db "    ", 0
text_time:      dw VRAM + 58 * 32 + 6
                db 1, "TIME LEFT     "
time_points:    db "    ", 0
text_points:    dw VRAM + 70 * 32 + 6
                db 1, "POINTS        "
total_points:   db "    ", 0
number:         db "    ", 0
text_record:    dw VRAM + 84 * 32 + 6
                db 1, "RECORD", 0

; --- Title -------------------------------------------------------------------

title:
    xor a
    ld (mode), a
    ld (stage), a
    call clear_top
    ld hl, (BEST)
    ld de, best_digits
    call write_number
    ld hl, logo
    ld de, place_logo
    ld b, 4
_logo:
    push bc
    push hl
    push de
    call show_text_at
    pop hl
    ld de, 3
    add hl, de
    ex de, hl
    pop hl
    ld bc, 2 + 8 * 24
    add hl, bc
    pop bc
    djnz _logo
    ld de, text_best
    call show_text
    ld de, text_start
    call show_text
    ld hl, song_title
    call start_song
_show:
    call start_stage
_loop:
    call step
    call check_music
    ld a, (input_pressed)
    ld c, a
    and START_OR_A
    jr nz, _start
    ld a, c
    and LEFT_OR_RIGHT
    jr z, _loop
    ld b, a
    ld a, (queue_length)
    cp QUEUE_SIZE - 2
    jr nc, _loop                    ; Too fast
    ld a, b
    rra
    ld hl, stage
    ld a, (hl)
    jr nc, _next
    sub 2
_next:
    inc a
    jp p, _not_first
    ld a, STAGES - 1
_not_first:
    cp STAGES
    jr c, _chosen
    xor a
_chosen:
    ld (hl), a
    ld a, SFX_SELECT
    call play_sfx
    jr _show
_start:
    ld a, SFX_GO
    jp play_sfx

; Start the song HL, unless the music is switched off.
start_song:
    ld (song), hl
    ld a, (music_off)
    or a
    jp z, play_music
    jp stop_music

; SELECT switches the music on and off.
check_music:
    ld a, (input_pressed)
    rla
    ret nc
    ld hl, music_off
    ld a, (hl)
    xor 1
    ld (hl), a
    ld hl, (song)
    jr start_song

; --- The tour ----------------------------------------------------------------

start_game:
    ld hl, 0
    ld (points), hl
next_stage:
    call stop_music
    ld a, MODE_START
    ld (mode), a
    ld (engine_on), a
    ld a, 8
    ld (place), a
    call clear_top
    ld de, text_heads
    call show_text
    call start_stage
    ; Three tones, and go
    ld b, 90
    call wait_steps
    ld b, 3
_count:
    push bc
    ld a, SFX_COUNT
    call play_sfx
    ld b, 40
    call wait_steps
    pop bc
    djnz _count
    ld hl, text_go
    call show_message
    ld a, SFX_GO
    call play_sfx
    ld a, MODE_RACE
    ld (mode), a
    ld hl, (stage_song)
    call start_song

_race:
    call step
    call check_music
    ld a, (input_pressed)
    bit BTN_START, a
    call nz, pause
    ; Place
    ld a, (ahead)
    inc a
    ld hl, place
    cp (hl)
    ld (hl), a
    ld a, SFX_PASS
    call c, play_sfx
    ; Time
    ld hl, elapsed
    ld a, (second_frames)
    sub (hl)
    jr z, _second
    jr nc, _same_second
_second:
    add a, 50
    ld hl, seconds
    dec (hl)
    jr z, _time_up
    ld b, a
    ld a, (hl)
    cp 10
    ld a, SFX_TICK
    call c, play_sfx
    ld a, b
_same_second:
    ld (second_frames), a
    ; Checkpoint
    ld hl, (pos + 2)
    inc hl
    inc hl
    ex de, hl
    ld hl, (checkpoint)
    scf
    sbc hl, de
    jr c, _checkpoint               ; A slow step may be longer than a block.
    ld hl, (finish)
    or a
    sbc hl, de
    jr nc, _race
    jr stage_done
_checkpoint:
    ld (checkpoint), hl             ; Close to $FFFF: only once
    ld hl, seconds
    ld a, (extra_time)
    add a, (hl)
    ld (hl), a
    ld hl, text_check
    call show_message
    ld a, SFX_CHECKPOINT
    call play_sfx
    jr _race

_time_up:
    ld hl, song_lose
    ld de, text_over
    call show_result
    jp the_end

; B steps
wait_steps:
    push bc
    call step
    pop bc
    djnz wait_steps
    ret

pause:
    call stop_music
    xor a
    ld (engine_on), a
    ld hl, text_pause
    call show_message
_hold:
    ; Only the texts are still drawn.
    call begin_list
    call hud
    call end_list
    call read_input
    ld a, (input_pressed)
    bit BTN_START, a
    jr z, _hold
    ld a, 1
    ld (engine_on), a
    ld (message_time), a
    ld a, (frame_count)
    ld (last_frame), a
    ld (cars_frame), a
    ld a, (music_off)
    xor 1
    ld (music_on), a
    ret

; The player has reached the finish.
stage_done:
    ; Points for the place and for the time that is left
    ld a, (place)
    add a, "0"
    ld (result_place), a
    ld hl, place_values - "1"
    call add_hl_a
    ld l, (hl)
    ld h, 0
    push hl
    ld de, place_points
    call write_number
    pop de
    ld hl, (seconds)
    ld h, 0
    push hl
    add hl, de
    ld de, (points)
    add hl, de
    ld (points), hl
    pop hl
    ld de, time_points
    call write_number
    ld hl, stage
    inc (hl)
    ld a, (hl)
    cp STAGES
    push af
    ld hl, song_win
    ld de, text_finish
    jr c, _more
    ld de, text_tour
_more:
    call show_result
    pop af
    jp c, next_stage
the_end:
    call title
    jp start_game

; The screen after a stage: DE = its title, and HL = the song.
show_result:
    push de
    call start_song
    ld a, MODE_END
    ld (mode), a
    ld b, 100
    call wait_steps
    xor a
    ld (engine_on), a
    call clear_top
    ld hl, (points)
    ld de, total_points
    call write_number
    pop de
    call show_text
    ld a, (seconds)
    or a
    jr z, _only_points
    ld de, text_place
    call show_text
    ld de, text_time
    call show_text
    ld a, (place)
    dec a
    ld hl, cup
    ld de, place_cup
    call z, show_text_at
_only_points:
    call show_moon
    ld de, text_points
    call show_text
    ; Is this more than ever before?
    ld hl, (BEST)
    ld de, (points)
    or a
    sbc hl, de
    jr nc, _wait
    ex de, hl
    call set_best
    ld de, text_record
    call show_text
_wait:
    ; Until a button is pressed, but at least a second
    ld b, 50
    call wait_steps
_button:
    call step
    ld a, (input_pressed)
    and START_OR_A
    jr z, _button
    ret

place_values:
    db 60, 45, 35, 28, 22, 16, 10, 5
