; A fencer, see duel.asm.
F_P:                equ 0           ; Place of the hip at the start of the step or the lunge.
F_OFF:              equ 2           ; Pixels from there to where he is now.
F_LEGS:             equ 3           ; WALK to RISE: what his legs do,
F_STEP:             equ 4           ; and for how long.
F_DIR:              equ 5           ; 1 = forward, -1 = back
F_ARM:              equ 6           ; REST to RIPOSTE,
F_TIME:             equ 7           ; and for how long.
F_LINE:             equ 8           ; 0 = high, 1 = low
F_GUARD:            equ 9           ; Height of his blade when he is on guard: 0 to 4.
F_CHANGE:           equ 10          ; Ticks for which the blade still moves to the other line.
F_KEYS:             equ 11          ; Buttons, see K_FORWARD,
F_NEW:              equ 12          ; and those that were just pressed.
F_WANT_A:           equ 13          ; A button that was pressed a little too early still counts.
F_WANT_B:           equ 14
F_KIND:             equ 15          ; Kind of his attack, for the text after a hit.
F_FEET:             equ 16          ; Pictures
F_BODY:             equ 17
F_TIP:              equ 18          ; Of the blade, in front of his hip,
F_TIP_Y:            equ 19          ; and above the floor.
F_HIP:              equ 20          ; Above the floor
F_THIGH:            equ 21          ; The front of his thigh, chest and head.
F_CHEST:            equ 22
F_HEAD:             equ 23
F_HIT:              equ 24          ; 1 = he has hit.
F_URGENT:           equ 25          ; Set when something begins that has to be seen at once.
F_PLACE:            equ 26          ; F_P + F_OFF
F_BEGAN:            equ 28          ; Duel_time at the start of his attack.
F_TARGET:           equ 29          ; After his hit: how far in front of the hip it was.
F_SIZE:             equ 30

; Buttons
K_FORWARD:          equ 0
K_BACK:             equ 1
K_LOW:              equ 2
K_A:                equ 3
K_B:                equ 4

; What a computer opponent thinks, see ai.asm.
AI_DATA:            equ 0           ; His habits: O_*.
AI_NEXT:            equ 2           ; Next part of his plan.
AI_LEFT:            equ 4           ; Ticks of this part, or 0 without a plan.
AI_KEYS:            equ 5
AI_FLIP:            equ 6           ; 1 << K_LOW if the plan goes to the low line.
AI_SOFT:            equ 7           ; 1 = the plan can be given up at any time.
AI_SEEN:            equ 8           ; 1 = he has reacted to this attack.
AI_WANT:            equ 9           ; The distance that he wants now.
AI_WAIT:            equ 10          ; Ticks until he chooses a new one.
AI_BIAS:            equ 11          ; Positive if the other one parries low more often.
AI_PARRIED:         equ 12          ; 1 = this parry has been counted.
AI_THRUSTS:         equ 13          ; Short attacks of the other one, less his lunges.
AI_ARM_OUT:         equ 14          ; 1 = his arm is out, 2 = and he has lunged.
AI_SIZE:            equ 15

; Duel, see duel.asm.
fencer1:            ds F_SIZE
fencer2:            ds F_SIZE
duel_distance:      ds 2            ; Between their hips
duel_event:         ds 1            ; EVENT_* of this tick.
duel_result:        ds 1            ; Who has won the point.
duel_late:          ds 1            ; Ticks since the first hit.
duel_time:          ds 1            ; Counts ticks: the place in HISTORY.
duel_age:           ds 1            ; Grows slowly during a point, up to AGE_LAST.
ai1:                ds AI_SIZE
ai2:                ds AI_SIZE
view_state:         ds 1            ; What he sees of the other one: H_STATE,
view_time:          ds 1            ; and H_TIME.

; Match, see match.asm.
mode:               ds 1            ; MODE_*
opponent:           ds 1
opponent_data:      ds 2            ; P_*
name1:              ds 2
name2:              ds 2
computer1:          ds 1            ; 1 = the computer fences for him.
computer2:          ds 1
back:               ds 1            ; Number of the backdrop.
score1:             ds 1
score2:             ds 1
win_points:         ds 1
steps_left:         ds 1            ; Steps that have been missed in slow frames
clock_ticks:        ds 1
clock_seconds:      ds 1
clock_shown:        ds 1
sudden:             ds 1            ; 1 = the next hit wins.
fencing:            ds 1            ; 1 = the clock runs.
camera:             ds 2            ; Column of the piste at the left side of the picture.
camera_moves:       ds 1
marks_shown:        ds 1            ; Low byte of the camera for which the floor was drawn.
last_frame:         ds 1
last_drawn:         ds 1
star_shift:         ds 1
star_next:          ds 2
message_left:       ds 1            ; Ticks until the message disappears.
tries:              ds 1
quit:               ds 1            ; 1 = back to the title.
replay_tick:        ds 1

; Title
menu_cursor:        ds 1
menu_values:        ds MENU_ITEMS
idle:               ds 2
swap_scene:         ds 1            ; 1 = the scene is played with the sides exchanged.
text_buffer:        ds 16
