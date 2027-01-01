; ============================================================================
;   The upper half of the ROM for GALLEY: everything that does not change.
;
;   It can always be read, with one wait state.  tools/rom.py assembles it first, and the
;   program gets its labels from build/upper.sym.
; ============================================================================

org $8000

include "data.asm"

; --- Texts -------------------------------------------------------------------

title_text:
    db "GALLEY"
menu_text:
    db "ONE PLAYER", 0
    db "TWO PLAYERS", 0
    db "HOW TO PLAY", 0
chart_text:
    db "CHOOSE A KITCHEN", 0
no_record_text:
    db "ONE STAR OPENS THE NEXT ONE", 0
best_text:
    db "BEST ", 0
start_text:
    db "PRESS A", 0
ready_text:
    db "GET READY", 0
pause_text:
    db "PAUSE.  SELECT: LEAVE", 0
over_text:
    db "TIME IS UP", 0
verdict_texts:
    db "THE CREW IS STILL HUNGRY", 0
    db "THE CREW HAS EATEN", 0
    db "THE CREW IS HAPPY", 0
    db "THE CREW SINGS FOR YOU", 0
score_text:
    db "SCORE", 0
served_text:
    db "SERVED", 0
missed_text:
    db "MISSED", 0
new_best_text:
    db "NEW RECORD", 0
ending_text:
    db "LAND!  THE VOYAGE IS OVER,", 0
    db "AND NOBODY WENT HUNGRY.", 0
of_text:
    db " OF 36", 0
captain_texts:
    db "THE CAPTAIN SAYS:", 0
    db "WE ATE WORSE THINGS AT SEA", 0
    db "THE CAPTAIN SAYS:", 0
    db "SIGN ON FOR THE NEXT TRIP", 0
    db "THE CAPTAIN SAYS:", 0
    db "I WANT THE RECIPES", 0
    db "THE CAPTAIN IS SPEECHLESS,", 0
    db "AND ASKS FOR MORE", 0

; Row, byte column and text, and a 0 at the end.  Then pictures: row, byte column and number,
; and a 0 at the end.
help_lines:
    db 10, 10, "HOW TO PLAY", 0
    db 32, 2, "A", 0
    db 32, 5, "TAKE, PUT, HAND OVER", 0
    db 43, 5, "HOLD IT TO THROW FAR", 0
    db 60, 2, "B", 0
    db 60, 5, "CHANGE THE COOK (ALONE)", 0
    db 80, 5, "STAND HERE WITH FREE", 0
    db 91, 5, "HANDS TO WORK. YOU MAY", 0
    db 102, 5, "CHANGE THE COOK MEANWHILE", 0
    db 122, 5, "THINGS SLIDE ON THE FLOOR", 0
    db 133, 5, "AND ON SMOOTH COUNTERS,", 0
    db 150, 5, "BUT NOT ON A RIM", 0
    db 168, 5, "THE TAPE AT THE TOP SHOWS", 0
    db 179, 5, "THE NEXT WAVES", 0
    db 198, 5, "SERVE WHAT IS ORDERED", 0
    db 226, 12, "PRESS A", 0
    db 0
help_pictures:
    db 85, 1, $80 + 6
    db 125, 1, $80 + 3
    db 146, 1, $80 + 4
    db 194, 1, $80 + 15
    db 0

kitchen_songs:
    dw song_calm, song_calm, song_swell, song_calm, song_swell, song_deep
    dw song_swell, song_deep, song_calm, song_deep, song_swell, song_storm
