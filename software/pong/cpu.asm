; --- Computer player ---------------------------------------------------------
;
; The computer looks ahead: it lets a copy of the nearest ball fly to its paddle, some frames
; at a time, and moves there.  It has the same buttons as a human.  What makes it weaker is a
; slow paddle, a delay before it reacts to a hit, and a random mistake.

THINK_FRAMES:       equ 9           ; Of the flight, in every frame.

; Top speed, delay in frames, largest mistake in pixels, probability of a smash / 256.
levels:
    dw $01C0
    db 22, 27, 0
    dw $0200
    db 18, 25, 16
    dw $0240
    db 15, 23, 32
    dw $0280
    db 12, 21, 48
    dw $02C0
    db 10, 20, 64
    dw $0300
    db 8, 19, 80
    dw $0340
    db 6, 18, 100
    dw $0380
    db 4, 17, 120
    dw $0420
    db 2, 15, 150

; HL = entry of level A.
find_level:
    dec a
    ld l, a
    add a, a
    add a, a
    add a, l
    ld hl, levels
    jp add_hl_a

; Make new plans for player IY after the other one has hit the ball.  Keeps IX.
plan_reply:
    ld a, (iy + P_CPU)
    or a
    ret z
    call find_level
    inc hl
    inc hl
    ld a, (hl)
    ld (iy + P_REACT), a
    inc hl
    ld a, (hl)
    ld e, a
    add a, a
    inc a
    call random_below
    sub e
    ld (iy + P_ERROR), a
    inc hl
    call random
    cp (hl)
    sbc a, a
    ld (iy + P_SMASH), a
    ld (iy + P_BALL + B_ON), 0
    ret

; Decide which buttons player IX presses.  Keeps IX.
think:
    push ix
    push ix
    pop iy
    ; Find the nearest ball that comes closer.
    ld (iy + P_THREAT), 255
    ld ix, balls
    ld b, BALLS
_ball:
    ld a, (ix + B_ON)
    or a
    jr z, _next
    ld a, (ix + B_VX + 1)
    rla
    sbc a, a
    inc a                           ; 0 = to the left.
    cp (iy + P_SIDE)
    jr nz, _next
    or a
    ld a, (ix + B_X + 1)
    jr z, _distance
    neg
    add a, 256 - BALL
_distance:
    cp (iy + P_THREAT)
    jr nc, _next
    ld (iy + P_THREAT), a
    push ix
    pop hl
_next:
    ld de, B_SIZE
    add ix, de
    djnz _ball
    ld a, (iy + P_REACT)
    or a
    jr z, _ready
    dec (iy + P_REACT)
_ready:
    push iy
    pop ix
    ld de, P_BALL
    add ix, de                      ; IX = the copy.
    ld a, (ix + B_ON)
    or a
    jr nz, _look
    ld a, (iy + P_THREAT)
    inc a
    jr nz, _copy
    ld (iy + P_TARGET), MIDDLE
    jr _buttons
_copy:
    push ix
    pop de
    ld bc, B_SPIN + 1
    ldir
_look:
    ld b, THINK_FRAMES
_frame:
    push bc
    call bend_ball
    call move_ball
    call move_ball
    pop bc
    ld a, (ix + B_X + 1)
    bit 0, (iy + P_SIDE)
    jr nz, _right
    cp PADDLE_LEFT + PADDLE_WIDTH + 1
    jr c, _arrived
    jr _fly
_right:
    cp PADDLE_RIGHT - BALL
    jr nc, _arrived
_fly:
    djnz _frame
    jr _buttons
_arrived:
    ld (ix + B_ON), 0
    ld a, (iy + P_REACT)
    or a
    jr nz, _buttons
    ld a, (ix + B_Y + 1)
    add a, BALL / 2
    add a, (iy + P_ERROR)
    ld (iy + P_TARGET), a
_buttons:
    pop ix
    ld a, (ix + P_HEIGHT)
    srl a
    add a, (ix + P_Y + 1)
    ld c, 1 << BTN_UP
    sub (ix + P_TARGET)
    jr nc, _far
    neg
    ld c, 1 << BTN_DOWN
_far:
    ld b, a
    ld a, (ix + P_SPEED + 1)        ; It needs this distance to stop.
    add a, 2
    cp b
    jr c, _press
    ld c, 0
_press:
    ld (ix + P_INPUT), c
    ld b, 0
    ld a, (ix + P_THREAT)
    cp 46
    jr nc, _no_smash
    ld a, (ix + P_SMASH)
    or a
    jr z, _no_smash
    ld (ix + P_SMASH), b
    ld b, 1 << BTN_A
_no_smash:
    ld (ix + P_PRESSED), b
    ret
