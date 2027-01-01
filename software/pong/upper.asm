; The upper 16K of the ROM: graphics, songs, the font, and the texts of the opponents.  The game can
; always read them there, so they do not need any RAM.  tools/build.py assembles this first, and
; pong.asm includes the addresses.

org $8000

; What the opponents say, and what is special about them.  Up to 30 characters.
opponent_words:
    db "IS THIS YOUR FIRST TIME?", 0
    db "LOOK UP!", 0
    db "STRAIGHT LINES ARE BORING.", 0
    db "EVERYTHING FALLS TO ME.", 0
    db "ACCESS DENIED.", 0
    db "I AM HARD TO HIT, TOO.", 0
    db "BLINK, AND IT IS OVER.", 0
    db "NOBODY GETS THROUGH.", 0
opponent_tricks:
    db "PLAYS FAIR AND SLOW", 0
    db "HITS THE BALL UP AND DOWN", 0
    db "EVERY HIT SPINS", 0
    db "THE VORTEX IS TWICE AS STRONG", 0
    db "A NEW SHIELD FOR EVERY POINT", 0
    db "SMALL, BUT VERY FAST", 0
    db "EVERY THIRD HIT IS A SMASH", 0
    db "MUCH LARGER THAN YOU", 0

include "data.asm"
