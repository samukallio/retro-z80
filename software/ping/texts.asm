; --- Texts, in the upper ROM -------------------------------------------------

; Title
logo_text:
    db "PING"
solo_text:
    db "SOLO  SECTOR ", 0
hunt_text:
    db "HUNT  FIRST TO ", 0
rival_line:
    db "PLAYER 2  ", 0
rival_names:
    dw rival0, rival1, rival2, rival3
rival0:
    db "HUMAN", 0
rival1:
    db "CPU EASY", 0
rival2:
    db "CPU MEDIUM", 0
rival3:
    db "CPU HARD", 0
listen_text:
    db "LISTEN", 0
help_line:
    db "HOW TO PLAY", 0
best_text:
    db "BEST  ", 0
goals:
    db 3, 5, 7

; Help
help_text:
    db "A       PING. ALL HEAR IT", 0
    db "B       TORPEDO", 0
    db "SELECT  WHERE AM I? IN A HUNT", 0
    db "START   PAUSE", 0
    db "HOLD A DIRECTION FOR A SECOND", 0
    db "AND YOU GET FAST, BUT LOUD.", 0
    db 0
help_things:                        ; Sprite and text, 255 = end.
    db SPRITE_CRATE, "CRATE: AIR AND A TORPEDO", 0
    db SPRITE_HATCH + 1, "HATCH: NEEDS ALL CRATES", 0
    db SPRITE_MINE, "MINE: KEEP AWAY", 0
    db SPRITE_HUNTER, "HUNTER: FOLLOWS NOISE", 0
    db SPRITE_BUOY, "BUOY: PINGS AND CALLS THEM", 0
    db SPRITE_SERPENT, "SERPENT: BITES", 0
    db 255

; The sounds
listen_keys:
    db "A: NEAR   B: FAR   START: BACK", 0
listen_things:                      ; In the order of echo_data, and then the others.
    db 0, "ROCK", 0
    db SPRITE_SUB, "SUBMARINE", 0
    db SPRITE_MINE, "MINE", 0
    db SPRITE_MINE, "DRIFTING MINE", 0
    db SPRITE_CRATE, "CRATE", 0
    db SPRITE_HATCH + 1, "HATCH", 0
    db SPRITE_HUNTER, "HUNTER", 0
    db SPRITE_BUOY, "BUOY", 0
    db SPRITE_SERPENT, "SERPENT, HEAD", 0
    db SPRITE_BODY, "SERPENT, BODY", 0
    db 0, "ENGINE OF A HUNTER", 0
    db 0, "A SERPENT HEARS A NOISE", 0
    db 0, "YOU WERE FOUND", 0
    db 255
LISTEN_COUNT:       equ 13

; Solo
sector_text:
    db "SECTOR ", 0
hints:
    dw hint1, hint2, hint3, hint4, hint5, hint6, hint7, hint8
    dw hint9, hint10, hint11, hint12, hint13, hint14, hint15, hint16
hint1:
    db "FIND THE CRATE, THEN THE HATCH", 0
hint2:
    db "MINES ARE PATIENT", 0
hint3:
    db "SOMEONE HEARS YOUR PINGS", 0
hint4:
    db "SOME MINES DRIFT", 0
hint5:
    db "THE BUOY CALLS THE HUNTER", 0
hint6:
    db "A TORPEDO IS A DECOY AS WELL", 0
hint7:
    db "THERE ARE TWO OF THEM", 0
hint8:
    db "TAP, AND THE ENGINE IS SILENT", 0
hint9:
    db "ROCK STOPS EVERY PING", 0
hint10:
    db "A MINE KILLS HUNTERS AS WELL", 0
hint11:
    db "PING, AND BE GONE", 0
hint12:
    db "THREE HUNTERS. BE QUIET", 0
hint13:
    db "SOMETHING LONG LIVES HERE", 0
hint14:
    db "EVERY HIT MAKES IT SHORTER", 0
hint15:
    db "IT HAS FRIENDS", 0
hint16:
    db "THE LAST ONE. IT IS AWAKE", 0
pause_text:
    db "PAUSED", 0
lost_text:
    db "LOST IN SECTOR ", 0
air_text:
    db "OUT OF AIR IN SECTOR ", 0
won_text:
    db "YOU FOUND THE WAY OUT", 0
score_text:
    db "SCORE  ", 0
pings_text:
    db "PINGS  ", 0
record_text:
    db "NEW RECORD", 0
solo_bar:
    db "     &   *0/0   AIR 99     00000"

; Hunt
round_text:
    db "ROUND ", 0
win1_text:
    db "PLAYER 1 WINS", 0
win2_text:
    db "PLAYER 2 WINS", 0
win3_text:
    db "THE COMPUTER WINS", 0
hunt_bar:
    db "P1 0  &                  &  0 P2"

; How good the computer is:
;   frames until it understands what it has noticed,
;   how old that may be when it fires,
;   distance at which it pings when it hears the engine of the other submarine,
;   frames between its pings otherwise, in units of 8,
;   1 = it avoids torpedoes.
rival_skills:
    db 55, 25, 0, 32, 0
    db 21, 75, 95, 50, 0
    db 14, 90, 110, 75, 1
