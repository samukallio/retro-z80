; ============================================================================
;   The upper half of the ROM for BELAY: everything that does not change.
;
;   It can always be read, with one wait state.  tools/rom.py assembles it first, and the
;   program gets its labels from build/upper.sym.
; ============================================================================

org $8000

include "data.asm"

; --- Texts -------------------------------------------------------------------

title_text:
    db "BELAY", 0
menu_text:
    db "1 CLIMBER", 0
    db "2 CLIMBERS", 0
    db "PRACTICE", 0
help_text:
    db "A JUMP  B HOLD", 0
record_text:
    db "RECORD ", 0
time_text:
    db "TIME ", 0
start_text:
    db "PRESS A", 0
pause_text:
    db "PAUSE", 0
over_text:
    db "NOBODY HELD ON", 0
summit_text:
    db "YOU REACHED THE SUMMIT", 0
height_label:
    db "HEIGHT ", 0
practised_text:
    db "WELL DONE", 0
    db "NOW THE MOUNTAIN WAITS", 0
    db "PRESS A", 0

zone_names:
    db "FOOTHILLS", 0
    db "LOOSE ROCK", 0
    db "WINDY RIDGE", 0
    db "GLACIER", 0
    db "STORM PEAK", 0
    db 0                            ; The summit
    db "WALK AND JUMP", 0
    db "HOLD ON", 0
    db "ONE ROPE", 0
    db "SWING", 0
    db "HELP EACH OTHER", 0

zone_songs:
    dw song_foothills, song_loose, song_ridge, song_glacier, song_storm, song_storm
    dw song_practice, song_practice, song_practice, song_practice, song_practice
