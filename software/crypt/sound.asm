; --- Sound -------------------------------------------------------------------
;
; The music and the effects are played by ../library/sound3.asm.  Their data is in the upper ROM.

; The song of this floor.  It goes on if it is the same one.
start_music:
    ld hl, song_shop
    ld a, (shop)
    or a
    jr nz, go_on_music
    ld hl, song_king
    ld a, (floor)
    cp FLOORS
    jr z, go_on_music
    ld hl, song_boss
    and 3
    jr z, go_on_music
    ld a, (region)
    add a, a
    ld hl, region_songs
    rst add_hl_a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
; Play the song at HL, unless it is already playing.
go_on_music:
    ld de, (song_now)
    or a
    sbc hl, de
    ret z
    add hl, de
; ... or from the start.
start_song:
    ld (song_now), hl
    jp play_music
region_songs:
    dw song_crypt, song_garden, song_depths

include "../library/sound3.asm"
