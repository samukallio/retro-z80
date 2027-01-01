; --- Texts and tables in the ROM ----------------------------------------------

; Opponents: their habits, see O_* in ai.asm, head, pattern of the clothes, backdrop, name, hint.
opponents:
    db 14, 144, 20, 6, 90, 70, 0, 0, 0, 40, 30, 50, 40, HEAD_PLAIN, $AA, $55, 0, "PIP", 0, 0, 0, 0, 0
    dw hint_pip
    db 13, 142, 20, 8, 120, 70, 0, 30, 20, 128, 40, 80, 60, HEAD_BAND, $CC, $CC, 2, "DORA", 0, 0, 0, 0
    dw hint_dora
    db 12, 150, 20, 7, 50, 206, 0, 50, 30, 128, 170, 120, 200, HEAD_HAT, $FF, $11, 3, "OTTO", 0, 0, 0, 0
    dw hint_otto
    db 12, 138, 14, 24, 90, 90, 20, 20, 60, 90, 70, 140, 60, HEAD_HORNS, $77, $DD, 1, "BRUNO", 0, 0, 0
    dw hint_bruno
    db 11, 142, 16, 15, 120, 110, 10, 200, 60, 128, 70, 130, 160, HEAD_TAIL, $33, $CC, 2, "MIRA", 0, 0, 0, 0
    dw hint_mira
    db 11, 142, 20, 10, 80, 60, 110, 70, 50, 128, 90, 150, 120, HEAD_BOW, $EE, $BB, 0, "COLETTE", 0
    dw hint_colette
    db 10, 146, 20, 6, 200, 50, 0, 90, 50, 128, 150, 230, 160, HEAD_PLUME, $FF, $00, 3, "VASCO", 0, 0, 0
    dw hint_vasco
    db 8, 146, 16, 13, 200, 46, 6, 100, 70, 128, 200, 230, 200, HEAD_CROWN, $FF, $55, 1, "REGINA", 0, 0
    dw hint_regina
OPPONENTS:          equ 8
P_HEAD:             equ 13          ; After O_SIZE
P_PATTERN:          equ 14
P_BACK:             equ 16
P_NAME:             equ 17
P_HINT:             equ 25
P_SIZE:             equ 27

BACK_ROWS:          equ 24
CROWD_ROWS:         equ 30
PISTE_BYTES:        equ 72

hint_pip:
    db "HIS FIRST YEAR", 0
hint_dora:
    db "PARRIES WELL", 0
hint_otto:
    db "ALWAYS RUNS AWAY", 0
hint_bruno:
    db "NEVER STOPS", 0
hint_mira:
    db "LOVES TO FEINT", 0
hint_colette:
    db "HITS YOU FIRST", 0
hint_vasco:
    db "WAITS FOR YOU", 0
hint_regina:
    db "THE CHAMPION", 0

backdrops:
    dw back_hall, back_castle, back_garden, back_harbour

word_you:
    db "YOU", 0
word_one:
    db "ONE", 0
word_two:
    db "TWO", 0

; Why somebody gets the point: KIND_*, and then the other reasons.
reasons:
    dw word_lunge, word_thrust, word_riposte, word_stop, word_first, word_off, word_double
REASON_FIRST:       equ 4
REASON_OFF:         equ 5
REASON_DOUBLE:      equ 6
word_lunge:
    db "LUNGE", 0
word_thrust:
    db "THRUST", 0
word_riposte:
    db "RIPOSTE", 0
word_stop:
    db "STOP HIT", 0
word_first:
    db "ATTACKED FIRST", 0
word_off:
    db "OFF THE PISTE", 0
word_double:
    db "DOUBLE HIT", 0
word_en_garde:
    db "EN GARDE", 0
word_fence:
    db "FENCE!", 0
word_time:
    db "TIME", 0
word_last:
    db "LAST HIT WINS", 0
word_replay:
    db "REPLAY", 0
word_pause:
    db "PAUSE", 0
word_wins:
    db " WINS", 0
word_bout:
    db "BOUT 1 OF 8", 0
word_tries:
    db "TRIES", 0
word_over:
    db "OUT OF THE", 0
word_over2:
    db "TOURNAMENT", 0

; The title
menu_names:
    db "TOURNAMENT", 0, "VS ", 0, "VS PLAYER 2", 0, "POINTS ", 0, "REPLAY ", 0, "MUSIC ", 0, "HOW TO PLAY", 0
MENU_TOURNAMENT:    equ 0
MENU_COMPUTER:      equ 1
MENU_PLAYERS:       equ 2
MENU_POINTS:        equ 3
MENU_REPLAY:        equ 4
MENU_MUSIC:         equ 5
MENU_HELP:          equ 6
MENU_ITEMS:         equ 7
menu_counts:
    db 1, OPPONENTS, 1, 3, 3, 2, 1
point_names:
    db "3", 0, "5", 0, "7", 0
points_to_win:
    db 3, 5, 7
replay_names:
    db "LAST", 0, "ALL", 0, "OFF", 0
music_names:
    db "ON", 0, "OFF", 0

; Pages of text: row, column, text.  255 = end.
page_help:
    db 8, 11, "HOW TO PLAY", 0
    db 28, 1, "ONE HIT WINS THE POINT.", 0
    db 44, 1, "LEFT RIGHT  STEP", 0
    db 56, 1, "DOWN        LOW LINE", 0
    db 68, 1, "A HOLD      ATTACK AND LUNGE", 0
    db 80, 1, "A TAP       FEINT", 0
    db 92, 1, "B           PARRY", 0
    db 108, 1, "PARRY HIGH ATTACKS HIGH, AND", 0
    db 118, 1, "LOW ONES LOW.  THEN PRESS A AT", 0
    db 128, 1, "ONCE: A RIPOSTE IS FASTER.", 0
    db 144, 1, "A FEINT MAKES THEM PARRY.", 0
    db 154, 1, "ATTACK WHEN THE PARRY IS OVER,", 0
    db 164, 1, "OR CHANGE THE LINE WITH DOWN.", 0
    db 180, 1, "A LUNGE THAT MISSES IS SLOW TO", 0
    db 190, 1, "COME BACK. STEP AWAY, AND HIT.", 0
    db 206, 1, "IF BOTH HIT, THE ONE WHO HAS", 0
    db 216, 1, "ATTACKED FIRST GETS THE POINT.", 0
    db 226, 1, "AT THE SAME TIME: NOBODY.", 0
    db 255
page_ending:
    db 84, 3, "EIGHT BOUTS, AND NO", 0
    db 96, 3, "BLADE IS QUICKER.", 0
    db 120, 3, "REGINA BOWS, AND", 0
    db 132, 3, "HANDS YOU THE CUP.", 0
    db 255
word_champion:
    db "CHAMPION", 0

; The one who has been hit: legs, body, frames
scene_hit:
    db LEGS_HIT1, BODY_HIT1, 5
    db LEGS_HIT2, BODY_HIT2, 9
    db LEGS_HIT3, BODY_HIT3, 26
    db 255

; Scenes: legs and body of both fencers, and frames.  255 = end.
scene_salute:
    db LEGS_STAND, BODY_DOWN, LEGS_STAND, BODY_DOWN, 24
    db LEGS_STAND, BODY_SALUTE1, LEGS_STAND, BODY_SALUTE1, 5
    db LEGS_STAND, BODY_SALUTE2, LEGS_STAND, BODY_SALUTE2, 5
    db LEGS_STAND, BODY_SALUTE3, LEGS_STAND, BODY_SALUTE3, 32
    db LEGS_STAND, BODY_SALUTE2, LEGS_STAND, BODY_SALUTE2, 4
    db LEGS_STAND, BODY_SALUTE1, LEGS_STAND, BODY_SALUTE1, 8
    db LEGS_UP2, BODY_HIGH_REST, LEGS_UP2, BODY_HIGH_REST, 4
    db LEGS_UP1, BODY_HIGH_REST, LEGS_UP1, BODY_HIGH_REST, 4
    db LEGS_GUARD, BODY_HIGH, LEGS_GUARD, BODY_HIGH, 2
    db 255
; For the winner on the left.  The other way round, the pairs change places.
scene_win:
    db LEGS_UP1, BODY_HIGH_REST, LEGS_UP1, BODY_LOW_REST, 6
    db LEGS_STAND, BODY_SALUTE2, LEGS_STAND, BODY_DOWN, 8
    db LEGS_STAND, BODY_CHEER1, LEGS_STAND, BODY_DOWN, 6
    db LEGS_JUMP1, BODY_CHEER2, LEGS_STAND, BODY_DOWN, 4
    db LEGS_JUMP2, BODY_CHEER2, LEGS_STAND, BODY_DOWN, 8
    db LEGS_JUMP1, BODY_CHEER3, LEGS_STAND, BODY_DOWN, 4
    db LEGS_STAND, BODY_CHEER3, LEGS_STAND, BODY_DOWN, 12
    db LEGS_STAND, BODY_CHEER2, LEGS_STAND, BODY_BOW1, 8
    db LEGS_STAND, BODY_CHEER2, LEGS_STAND, BODY_BOW2, 24
    db LEGS_STAND, BODY_CHEER3, LEGS_STAND, BODY_BOW1, 8
    db LEGS_STAND, BODY_CHEER2, LEGS_STAND, BODY_DOWN, 2
    db 255

; 4 pixels twice as wide
doubled:
    db $00, $03, $0C, $0F, $30, $33, $3C, $3F, $C0, $C3, $CC, $CF, $F0, $F3, $FC, $FF

TITLE_PLACE:        equ 135
; Legs and body of both, and frames.  255 = end.
scene_title:
    db LEGS_STAND, BODY_DOWN, 60
    db LEGS_STAND, BODY_SALUTE2, 5
    db LEGS_STAND, BODY_SALUTE3, 150
    db LEGS_STAND, BODY_SALUTE2, 5
    db LEGS_STAND, BODY_DOWN, 200
    db 255

scene_champion:
    db LEGS_STAND, BODY_CHEER3, 20
    db LEGS_STAND, BODY_CHEER2, 20
    db LEGS_KNEEL1, BODY_CHEER2, 4
    db LEGS_JUMP1, BODY_CHEER3, 4
    db LEGS_JUMP2, BODY_CHEER3, 8
    db LEGS_JUMP1, BODY_CHEER2, 4
    db LEGS_KNEEL1, BODY_CHEER2, 4
    db 255

pip_empty:
    db $7E, $42, $42, $42, $42, $7E
pip_full:
    db $7E, $7E, $7E, $7E, $7E, $7E

; Sound effects, see sound3.asm in the library.  Parts: frames, noise mask, timer count, change per
; frame.  0 = end.
sfx_table:
    dw sfx_menu, sfx_step, sfx_attack, sfx_lunge, sfx_parry, sfx_start, sfx_beat, sfx_hit, sfx_point
sfx_menu:
    db 2, 0
    dw 1500, 0
    db 0
sfx_step:
    db 1, $07
    dw 7000, 0
    db 0
sfx_attack:
    db 5, $03
    dw 1500, -160
    db 0
sfx_lunge:
    db 2, $0F
    dw 9000, 2000
    db 5, $03
    dw 1100, 140
    db 0
sfx_parry:
    db 4, $03
    dw 1000, 120
    db 0
sfx_start:
    db 4, 0
    dw 2025, 0
    db 8, 0
    dw 1350, 0
    db 0
sfx_beat:
    ; Steel on steel: two high tones that do not fit
    db 2, 0
    dw 400, 0
    db 2, 0
    dw 563, 0
    db 2, 0
    dw 417, 0
    db 2, 0
    dw 590, 0
    db 4, 0
    dw 425, 3
    db 0
sfx_hit:
    db 4, $1F
    dw 6000, 1500
    db 24, 0
    dw 2800, 0
    db 0
sfx_point:
    db 5, 0
    dw 1517, 0
    db 5, 0
    dw 1205, 0
    db 12, 0
    dw 1012, 0
    db 0
