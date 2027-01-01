; --- Sound -------------------------------------------------------------------
;
; The music and the effects are played by ../library/sound3.asm.  During a level, the song gets more voices
; when somebody notices the thief, and becomes faster when a guard runs.

MUSIC_LAYERS:       equ 1
LAYERS_CALM:        equ %010        ; Only the bass
LAYERS_SEEN:        equ %110
LAYERS_ALL:         equ %111

; Call this in every step of a level.
follow_music:
    ld a, (watched)
    or a
    jr z, _calm
    ld hl, calm_time
    ld (hl), 60
    ld c, LAYERS_SEEN
    ld b, 0
    cp ALARM_MAX
    jr c, _set
    ld c, LAYERS_ALL
    ld b, 2
    jr _set
_calm:
    ld hl, calm_time
    ld a, (hl)
    or a
    jr z, _only_bass
    dec (hl)
    ret
_only_bass:
    ld c, LAYERS_CALM
    ld b, a
    ld a, (thief_lit)
    or a
    jr z, _set
    ld c, LAYERS_SEEN
_set:
    ld a, c
    ld (music_layers), a
    ld a, b
    ld (music_fast), a
    ret

; Play the song at HL with all voices.
start_song:
    ld a, LAYERS_ALL
    ld (music_layers), a
    jp play_music

include "../library/sound3.asm"
