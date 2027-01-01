; The hardware and the memory map.  upper.asm includes this, and the game gets it from there.

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F

BTN_LEFT:           equ 0
BTN_RIGHT:          equ 1
BTN_UP:             equ 2
BTN_DOWN:           equ 3
BTN_A:              equ 4
BTN_B:              equ 5
BTN_START:          equ 6
BTN_SELECT:         equ 7
START_OR_A:         equ $50
LEFT_OR_RIGHT:      equ $03

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the lower half of the ROM.  The
; upper half at $8000 is always readable.  It has all pictures, songs and tracks, and the code that
; prepares the tables, see upper.asm.
;
; SHADOW is a copy of the lower part of the VRAM, but without the cars and everything else that
; stands on the road.  LIST is the program that the vertical blank interrupt executes to
; change the VRAM.  It grows downwards, and is also the stack while it is made.

PAGES:              equ $3000       ; See below.
TRACK_CURVE:        equ $3F00       ; The track ahead, one byte for every block.  These three have
TRACK_HILL:         equ $3F40       ; 64 bytes, and the last one has 256.
TRACK_OBJECT:       equ $3F80
TRACK_LOOK:         equ $4000
SHADOW:             equ $4000       ; Only used from $4C00 on.
SHIFTS:             equ $6000       ; Bytes that are rotated by 1, 3, 5 and 7 bits to the left
LIST:               equ $6640       ; With the sprites, 1085 commands at most: 28210 cycles
LIST_END:           equ $74C0       ; JP to the list for sprites
SPRITES_END:        equ LIST_TOP - 2 - 29 * 3 * 6      ; The player's car is always there.
LIST_TOP:           equ $7FC0
RECORDS:            equ $7FD0       ; Survives a reset.
VRAM:               equ $C000

FIRST_ROW:          equ 104         ; First row in SHADOW.
SKY_ROWS:           equ 16          ; Height of the hills at the horizon
TOP_ROW:            equ 109         ; The road never goes above this row.

; Pages.  The first 109 bytes of each belong to the lines of the road, see road.asm, and the
; others to the rows of the screen, from TOP_ROW on, or to something else.
P_ROW:              equ PAGES / 256     ; Row of the line
P_DASH:             equ P_ROW           ;   Line in the middle      In the row
P_TARGET:           equ P_ROW + 1       ; The same row, or 0 if the line is hidden
P_STYLE:            equ P_ROW + 1       ;   Style                   In the row
P_LEFT:             equ P_ROW + 2       ;   Left edge
P_RIGHT:            equ P_ROW + 3       ;   Right edge
P_ZLOW:             equ P_ROW + 4       ; Distance
P_ROWLOW:           equ P_ROW + 4       ;   Address of the row in SHADOW
P_ROWHIGH:          equ P_ROW + 5
P_LOOKS:            equ P_ROW + 6       ; Styles for the four kinds of blocks
P_PARITY:           equ P_ROW + 6       ;   Table of edges for this row
P_MARKER:           equ P_ROW + 10      ; Style for markers
P_EDGES:            equ P_ROW + 11      ; Left edges in even and odd rows, right edges
P_NEW_LEFT:         equ $46             ;   What should be in the row
P_NEW_RIGHT:        equ $47
P_NEW_STYLE:        equ $48
P_NEW_DASH:         equ $49
GAPS:               equ P_NEW_LEFT * 256 + 2
P_WIDTH:            equ $4A             ;   Width of the line in the middle.  Also ground and road.
P_DASHES:           equ $4B             ; Words for the line in the middle

VARS:               equ (P_LOOKS + 1) * 256 + 109
VARS_LIMIT:         equ (P_LOOKS + 2) * 256
VARS2:              equ (P_LOOKS + 2) * 256 + 109
VARS2_LIMIT:        equ (P_LOOKS + 3) * 256
STACK_TOP:          equ (P_LOOKS + 4) * 256

; The road, see road.asm.
LINES:              equ 108
HORIZON:            equ 111

FAR_LINE:           equ 92          ; The lines from here on are always dark.
NEAR_ROW:           equ 256 - 72    ; The rows from here on are drawn in pairs.

; Styles of a row.  The number is in bits 1 to 4.  Bit 0 is only set in P_NEW_STYLE, if it has a
; part of the line in the middle.
STYLE_FAR:          equ 3 * 2
STYLE_MARKER:       equ 11 * 2
STYLE_NONE:         equ $FF

; Sprites, see sprites.asm.
OBJECTS:            equ 12          ; Most that can be seen at the same time
OBJECT_SIZE:        equ 6           ; Size of the road there, kind, middle (word), row, number
IDS:                equ 20          ; Numbers of the cars, and of 8 objects next to the road

; The cars, see game.asm.
CARS:               equ 12          ; The first ones are the rivals, then trucks.
C_SIZE:             equ 8
QUEUE_SIZE:         equ 24          ; Number of texts and pictures that can wait
V_SIZE2:            equ 4

group_table:        equ $3A80       ; Distance of every fourth line
