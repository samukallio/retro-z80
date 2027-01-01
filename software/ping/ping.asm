; ============================================================================
;   PING for the Retro-Z80: submarines in the dark
;
;   Assemble:  python tools/build.py
; ============================================================================

include "build/upper.sym"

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

BUTTONS_MOVE:       equ $0F         ; Masks: the four directions,
BUTTONS_GO:         equ $50         ; A and Start.

; --- Memory map --------------------------------------------------------------
;
; The game runs from RAM at $0000, where loader.asm unpacks it from the ROM.
;
; OUTLINE has a 1 for every pixel of rock that is at most 2 pixels away from water.  This is all
; of the rock that can ever be seen, and it is enough to stop everything that moves, because
; nothing moves by more than 2 pixels at a time.
;
; LIGHT has one byte for every 8 x 8 pixels: how long its outline can still be seen, 0 = dark.
; Bit 7 is set while the cell waits in HITS.
;
; SHADOW is a copy of the VRAM in RAM.  It always is the combination, with XOR, of
;
;   OUTLINE and the pattern for the brightness in LIGHT,
;   the dots of the rings, see ring_pages,
;   all sprites, whose records say what was drawn and where, and all text.
;
; So everything can be drawn and removed in any order, without drawing anything else again.
;
; QUEUE has the addresses of the bytes in SHADOW that have changed.  The interrupt handler copies
; them to the VRAM.  It grows downward like a stack, and the routines that draw much use the
; stack pointer to fill it.  An interrupt in between only writes below, where nothing is yet.

CODE_LIMIT:         equ $2C00
LIGHT:              equ $2C00       ; 1K, aligned.  The cells of the status line are not used:
BAR:                equ $2C00       ; What it should be,
BAR_SHOWN:          equ $2C20       ; and what it is.
RING_PAGES:         equ $3000       ; 4 pages, see R_*.
RING_SUMS:          equ $3400       ; 1 page
HITS:               equ $3500       ; 128 bytes: cells that a ring has just touched.
VARS:               equ $3580
VARS_LIMIT:         equ $38C0
RECORDS:            equ $38C0       ; Survives a reset.
QUEUE_LIMIT:        equ $3940       ; The interrupt needs some room below.
QUEUE_TOP:          equ $3F40       ; Aligned to 32 bytes.
STACK_TOP:          equ $4000
SHADOW:             equ $4000       ; 8K
OUTLINE:            equ $6000       ; 8K.  The first 16 rows are not used for this:
FIELD:              equ $6000       ; 1 page, see flood in terrain.asm.
FIELD_QUEUE:        equ $6100       ; 1 page
VRAM:               equ $C000

MAP_TOP:            equ 16          ; First row below the status line.

LIGHT_MAX:          equ 31
LEVEL_MAX:          equ 6           ; Brightness: 0 = black.

; --- Rings -------------------------------------------------------------------

; A ring consists of 128 rays, which move by 2 pixels per frame until they hit something.  The
; rays of the four quadrants are mirrored, so only the 32 distances of one of them are
; calculated.  Half of the rays, those with parity 0, only draw their dots in every other
; frame, and the other half in the frames between.
;
; The page of a ring contains the state of the rays: quadrant * 32 + parity * 16 + number.
; 0 = gone, 1 = moves, 2 = gone, but its dot is still there.  Then follow two tables with
; the distances of the last two frames, for parity 0 and 1: 32 * (down, right).  RING_SUMS has the
; fractions of the same distances.
R_STATE:            equ 0           ; 0 = free, 1 = expands, 2, 3 = frames until it is removed + 1.
R_X:                equ 1
R_Y:                equ 2
R_RADIUS:           equ 3
R_MAX:              equ 4
R_PARITY:           equ 5
R_KIND:             equ 6           ; See RING_*.
R_ALIVE:            equ 7           ; Number of rays that move.
R_PAGE:             equ 8
R_OWNER:            equ 9           ; Number of the object that it does not touch.
R_BIT:              equ 10          ; In O_TOUCHED and O_HEARD.
R_MOVED:            equ 11          ; 1 = it has moved in this frame.
R_SIZE:             equ 12
RING_COUNT:         equ 4

RING_BUMP:          equ 0           ; Hunters hear all kinds up to RING_BOOM.
RING_PING:          equ 1           ; Player 1,
RING_PING2:         equ 2           ; and player 2.
RING_BOOM:          equ 3
RING_HUNTER:        equ 4
RING_BUOY:          equ 5
RING_HATCH:         equ 6
RING_QUIET:         equ 7           ; The first one of a sector.

RING_DOTS:          equ 10          ; There are no dots at smaller distances.
FULL_RADIUS:        equ 90          ; Smaller rings have only 64 rays.
; How long things take, in units of 320 cycles.  If there is too much to do, rings have to wait.
FRAME_BUDGET:       equ 232         ; What is left for the rings and the things below.
COST_MOVE:          equ 72          ; A ring, and half a unit more for every ray.
COST_RING:          equ 22          ; A new one
COST_SPRITE:        equ 6
COST_FLOOD:         equ 32
COST_TOUCH:         equ 2

; --- Objects -----------------------------------------------------------------

; Something that was drawn with a sprite.
I_SPRITE:           equ 0           ; 0 = nothing.
I_LEVEL:            equ 1
I_X:                equ 2
I_Y:                equ 3
I_SIZE:             equ 4

; Object 0 is the submarine of the player.  In a hunt, 1 is that of the other player.
; Positions and speeds are in units of 1/256 pixel, low byte first.
O_TYPE:             equ 0           ; See OBJ_*, 0 = free.
O_X:                equ 1
O_Y:                equ 3
O_VX:               equ 5
O_VY:               equ 7
O_SEEN:             equ 9           ; Frames until its echo has faded.
O_SX:               equ 10          ; Where the echo is.
O_SY:               equ 11
O_TOUCHED:          equ 12          ; One bit for every ring: it has touched or passed this object,
O_HEARD:            equ 13          ; or come as far.
O_IMAGE:            equ 14          ; What is on the screen: I_SIZE bytes.
O_LEFT:             equ 18          ; 1 = looks to the left.
O_STATE:            equ 19          ; Hunters: see HUNTER_*.  Submarines: frames they are safe.
O_TIMER:            equ 20
O_HOLD:             equ 21          ; Submarines: frames that a direction is held.
O_COOL:             equ 22          ; Frames until the next ping,
O_LOAD:             equ 23          ; and the next torpedo.
O_INPUT:            equ 24
O_PRESSED:          equ 25
O_NUMBER:           equ 26
O_SLEFT:            equ 27          ; The direction in the echo.
O_SIZE:             equ 28          ; See object_offset.
OBJECT_COUNT:       equ 16

O_GOAL_X:           equ O_VX        ; Hunters: pixel where it goes next.
O_GOAL_Y:           equ O_VY
O_HEADING:          equ O_HOLD      ; 0 = up, 1 = left, 2 = down, 3 = right.

OBJ_SUB:            equ 1
OBJ_START:          equ 1           ; Only in the data of the sectors.
OBJ_MINE:           equ 2
OBJ_DRIFTER:        equ 3
OBJ_CRATE:          equ 4
OBJ_HATCH:          equ 5
OBJ_HUNTER:         equ 6
OBJ_BUOY:           equ 7
OBJ_SERPENT:        equ 8           ; Its head.  The objects after it are the other parts:
OBJ_BODY:           equ 9

; Torpedoes.
T_OWNER:            equ 0           ; Number of the object + 1, 0 = free.
T_X:                equ 1
T_Y:                equ 3
T_VX:               equ 5
T_VY:               equ 7
T_AGE:              equ 9
T_IMAGE:            equ 10
T_SIZE:             equ 14
TORPEDO_COUNT:      equ 4

; Explosions, and the marks that show a player where they are in a hunt.
F_TIMER:            equ 0
F_SPRITE:           equ 1
F_X:                equ 2
F_Y:                equ 3
F_IMAGE:            equ 4
F_SIZE:             equ 8
FLASH_COUNT:        equ 12          ; 4 explosions, and 4 marks for each player.

BUBBLE_COUNT:       equ 20          ; Each has a timer, row and column.

; --- Variables ---------------------------------------------------------------

org VARS

objects:            ds OBJECT_COUNT * O_SIZE
rings:              ds RING_COUNT * R_SIZE
torpedoes:          ds TORPEDO_COUNT * T_SIZE
flashes:            ds FLASH_COUNT * F_SIZE
bubbles:            ds BUBBLE_COUNT * 3
frame_ready:        ds 1            ; Set when QUEUE can be shown.
frame_count:        ds 1            ; Counts interrupts.
list_blocks:        ds 1
queue:              ds 2            ; Last address in QUEUE.
sp_save:            ds 2            ; For the interrupt,
sp_main:            ds 2            ; and for everything else.

inputs:             ds 2            ; Held buttons of both controllers,
presses:            ds 2            ; and those that have just been pressed.
seed:               ds 2
blink:              ds 1            ; Counts frames.

ring_now:           ds 1            ; The first ring of this frame.
ring_budget:        ds 1
ring_states:        ds 1            ; For the macros below: low bytes of the addresses
ring_table:         ds 1            ; of the states and the distances,
ring_base:          ds 1            ; and that of both parities.
ring_centre:        ds 2
ring_signs:         ds 2            ; See QUADRANT_START.
ring_gone:          ds 1            ; State of a ray that has hit something.
ring_hits:          ds 1            ; Rays that have hit something in this frame.
hits_next:          ds 2
fade_phase:         ds 1
sprite_row:         ds 1

field_head:         ds 1            ; In FIELD_QUEUE.  The flood is done when they are equal.
field_tail:         ds 1
noise_tile:         ds 1            ; Where the next flood starts, 0 = nothing new.

hunt:               ds 1            ; 1 = two players.
sector:             ds 1            ; Less 1.
hull:               ds 1
torpedoes_left:     ds 1
crates:             ds 1            ; Collected,
crates_total:       ds 1            ; and how many there are.
air:                ds 1            ; Seconds
air_frames:         ds 1
score:              ds 2
pings:              ds 2
hunter_speed:       ds 1
end_timer:          ds 1            ; Frames until the sector or the round ends, 0 = it goes on.
outcome:            ds 1            ; See END_*.
wins:               ds 2            ; Rounds won in a hunt.
dead:               ds 2            ; Who was hit in this round.
mark_wait:          ds 2            ; Frames until the next fix.
goal:               ds 1            ; Rounds to win.
bubble_next:        ds 1
menu_line:          ds 1
goal_choice:        ds 1
throb_wait:         ds 1
digits:             ds 6

; Sound.
voices:             ds 3 * 10
music_on:           ds 1
music_speed:        ds 1
music_frame:        ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1
control:            ds 1
echo_left:          ds 1            ; Frames
echo_mask:          ds 1            ; One bit per frame: it can be heard.
echo_period:        ds 2
echo_change:        ds 2
throb_left:         ds 1
throb_period:       ds 2

VARS_END:

if $ > VARS_LIMIT
    .error "Too many variables"
endif

record_mark:        equ RECORDS     ; RECORD_MARK if the rest is valid.
record_score:       equ RECORDS + 2
record_sector:      equ RECORDS + 4 ; The highest sector that was reached.
record_rival:       equ RECORDS + 5 ; Player 2 in a hunt: 0 = human, otherwise how strong it is.

; The loader does not clear these.  They are set before they are used.
org RECORDS + 6

serpent_speed:      ds 1
listen_line:        ds 1
listen_far:         ds 1

; See rival.asm.
rival_place:        ds 2            ; Where player 1 was: column and row,
rival_age:          ds 1            ; how many frames ago, 255 = long ago,
rival_new:          ds 2            ; and what it has just noticed,
rival_delay:        ds 1            ; but not understood for so many frames.
rival_next:         ds 1            ; Tile where it goes now.
rival_time:         ds 1            ; Frames that it has tried to get there.
rival_wait:         ds 2            ; Frames until it wants to ping.
rival_input:        ds 1            ; Its buttons,
rival_press:        ds 1            ; and those that it has just pressed.
rival_skill:        ds 5            ; See rival_skills.

if $ > QUEUE_LIMIT - 64
    .error "No room for the interrupt"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, STACK_TOP
    jp boot

    ds 8 - $
bits:                               ; Aligned, and in the first page.
    db $01, $02, $04, $08, $10, $20, $40, $80
body_masks:                         ; 9 pixels, for every position in a byte.
    dw $01FF, $03FE, $07FC, $0FF8, $1FF0, $3FE0, $7FC0, $FF80

    ds $0066 - $

; The vertical blank interrupt copies what has changed to the VRAM, and then runs the sound.
; Nothing else touches the VRAM.
nmi:
    push af
    push bc
    push de
    push hl
    ld a, (frame_ready)
    or a
    jr z, _sound
    ld a, (list_blocks)
    or a
    jr z, _view
    ld b, a
    ld (sp_save), sp
    ld sp, (queue)
_block:
    rept 16
    pop hl
    ld a, (hl)
    set 7, h
    ld (hl), a
    endm
    djnz _block2
    ld sp, (sp_save)
_view:
    ; The picture starts from the last address that was accessed.
    ld a, (VRAM)
    xor a
    ld (frame_ready), a
_sound:
    ld hl, frame_count
    inc (hl)
    push ix
    call sound_frame
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    retn
_block2:
    jp _block

boot:
    ; Silence the timer, and select square waves.
    xor a
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a
    ld a, r
    ld l, a
    ld h, $5A
    ld (seed), hl
    call empty_queue
    ld hl, LIGHT
    ld de, LIGHT + 1
    ld bc, VARS - LIGHT - 1
    ld (hl), 0
    ldir
    ; Compare the patterns.
    ld hl, patterns
    ld ix, patterns_missing
    ld b, 48
_pattern:
    ld a, (hl)
    cpl
    ld (ix), a
    cpl
    ld de, 8
    add hl, de
    xor (hl)                        ; The next level
    ld (ix + 48), a                 ; In patterns_fade
    sbc hl, de
    inc hl
    inc ix
    djnz _pattern
    call check_records
    jp title

; --- Frames ------------------------------------------------------------------

; Show everything that was drawn, at the start of the next vertical blank, and read the
; controllers.
present:
    ; Fill the last block with harmless addresses.
    ld hl, (queue)
_fill:
    ld a, l
    and 31
    jr z, _full
    dec hl
    ld (hl), SHADOW / 256
    dec hl
    ld (hl), 0
    jr _fill
_full:
    ld (queue), hl
    ex de, hl
    ld hl, QUEUE_TOP
    or a
    sbc hl, de
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    ld (list_blocks), a
    ld a, 1
    ld (frame_ready), a
_wait:
    ld a, (frame_ready)
    or a
    jr z, _shown
    halt                            ; Until the interrupt.
    jr _wait
_shown:
    call empty_queue
    ld hl, blink
    inc (hl)
    call random

; Read both controllers at the same time.
read_input:
    in a, (INPUT_LATCH_PORT)
    ld b, 8
_bit:
    in a, (INPUT_DATA_PORT)
    rra
    rl c
    rra
    rl d
    djnz _bit
    ld hl, inputs
    ld a, c
    call _update
    inc hl
    ld a, d
_update:
    cpl
    ld b, (hl)
    ld (hl), a
    ld c, a
    ld a, b
    cpl
    and c
    inc hl
    inc hl
    ld (hl), a
    dec hl
    dec hl
    ret

; A = buttons that were pressed on any controller.
any_press:
    ld hl, (presses)
    ld a, h
    or l
    ret

; Wait for B frames.
present_many:
    push bc
    call present
    pop bc
    djnz present_many
    ret

; Carry if QUEUE only has room for the most important things.
queue_busy:
    ld a, (queue + 1)
    cp QUEUE_LIMIT / 256 + 1
    ret

; Copy all of SHADOW to the screen, 24 rows per frame, and remove what was waiting in QUEUE.
show_screen:
    call empty_queue
    ld hl, SHADOW
    ld c, 11
_rows:
    ld (sp_main), sp
    ld sp, (queue)
    ld b, 192
_byte:
    rept 4                          ; 8192 can be divided by it.
    push hl
    inc hl
    endm
    res 5, h                        ; After the end, it starts again.
    djnz _byte
    ld (queue), sp
    ld sp, (sp_main)
    push bc
    push hl
    call present
    pop hl
    pop bc
    dec c
    jr nz, _rows
    ret

; Nothing in SHADOW has changed.
empty_queue:
    ld hl, QUEUE_TOP
    ld (queue), hl
    ret

; Make SHADOW and everything in it dark, and forget all of the things that were drawn in it.
clear_screen:
    call empty_queue
    ld hl, SHADOW
    ld de, SHADOW + 1
    ld bc, $1FFF
    ld (hl), 0
    ldir
    ld hl, LIGHT
    ld de, LIGHT + 1
    ld bc, $03FF
    ld (hl), 0
    ldir
    ld hl, BAR
    ld de, BAR + 1
    ld bc, 63
    ld (hl), ' '
    ldir
    ld hl, objects
    ld de, objects + 1
    ld bc, frame_ready - objects - 1
    ld (hl), 0
    ldir
    ld hl, HITS
    ld (hits_next), hl
    ret

; --- Text --------------------------------------------------------------------

; HL = address in SHADOW of row B, byte column C.
shadow_address:
    ld a, b
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or SHADOW / 256
    ld h, a
    ld a, l
    and $E0
    add a, c
    ld l, a
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

; Draw or remove character A at row B, byte column C, and go to the next column.  Keeps DE and
; HL.  Row B must be a multiple of 8.
print_char:
    push hl
    push de
    sub $20
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, font_data
    add hl, de
    ex de, hl
    call shadow_address
    push bc
    ld (sp_main), sp
    ld sp, (queue)
    ld b, 8
_row:
    ld a, (de)
    inc de
    or a
    jr z, _same
    xor (hl)
    ld (hl), a
    push hl
_same:
    ld a, l
    add a, 32
    ld l, a
    djnz _row
    ld (queue), sp
    ld sp, (sp_main)
    pop bc
    inc c
    pop de
    pop hl
    ret

; Draw or remove the text at DE, up to the 0, at row B, byte column C.
print:
    ld a, (de)
    inc de
    or a
    ret z
    call print_char
    jr print

; The same in the middle of row B.
print_centred:
    push de
    ld c, 33
_count:
    ld a, (de)
    inc de
    dec c
    or a
    jr nz, _count
    pop de
    srl c
    jr print

; --- Light -------------------------------------------------------------------

; Change the outline in the cell at HL in LIGHT: the pixels that are set in the pattern at DE.
xor_cell:
    ld a, l
    and $1F
    ld c, a
    xor l
    ld l, a
    ld a, h
    and 3
    or l
    rlca
    rlca
    rlca
    or SHADOW / 256
    ld h, a
    ld l, c
    ld (sp_main), sp
    ld sp, (queue)
    ld bc, $0820
_row:
    ld a, (de)
    inc de
    set 5, h
    and (hl)
    res 5, h
    jr z, _same
    xor (hl)
    ld (hl), a
    push hl
_same:
    ld a, l
    add a, c
    ld l, a
    djnz _row
    ld (queue), sp
    ld sp, (sp_main)
    ret

; Light the cells that were touched by a ring.
light_hits:
    ld hl, (hits_next)
    ld a, l
    cp HITS & 255
    ret z
    call queue_busy
    ret c
    dec hl
    ld d, (hl)
    dec hl
    ld e, (hl)
    ld (hits_next), hl
    ex de, hl
    ld a, (hl)
    ld (hl), LIGHT_MAX
    and $7F
    call light_level
    cp LEVEL_MAX
    jr z, light_hits
    add a, a
    add a, a
    add a, a
    ld de, patterns_missing
    call add_de_a
    call xor_cell
    jr light_hits

; A = brightness after which A more steps follow until it is dark.
light_level:
    add a, 3
    srl a
    srl a
    cp LEVEL_MAX
    ret c
    ld a, LEVEL_MAX
    ret

; DE = DE + A
add_de_a:
    add a, e
    ld e, a
    ret nc
    inc d
    ret

; Make the cells of every eighth column darker.
fade_cells:
    ld hl, fade_phase
    ld a, (hl)
    inc a
    and 7
    ld (hl), a
    add a, 64
    ld l, a
    ld h, LIGHT / 256
    ld de, 8
    ld b, 120
_cell:
    ld a, (hl)
    dec a
    jp m, _next                     ; Dark, or in HITS.
    ld (hl), a
    and 3
    jr nz, _next
    ld a, (hl)
    cp LEVEL_MAX * 4
    jr nc, _next
    ld c, a
    call queue_busy
    jr c, _wait
    push bc
    push hl
    ld a, c
    add a, a                        ; 4 * level
    ld de, patterns_fade
    call add_de_a
    call xor_cell
    pop hl
    pop bc
    ld de, 8
_next:
    add hl, de
    djnz _cell
    ret
_wait:
    inc (hl)
    jr _next

; --- Rings -------------------------------------------------------------------

; In the loops over the rays, DE is the address of the state and HL that of the distances, both with
; the page of the ring.  To subtract a distance from the centre instead of adding it, all bits are
; inverted before and after the addition.  IXH and IXL are the row and column of the centre.  In the
; second register set, D and E are 255 if they are inverted, HL is the address of the pixel, and
; B = 0.  The stack pointer fills QUEUE.

; HL' = address of the pixel, with the high byte "base", and BC' = address of its bit in the byte.
RAY_ADDRESS macro base
    ld a, ixh
    add a, (hl)
    inc l
    exx
    xor d
    rrca
    rrca
    rrca
    ld l, a
    and $1F
    or base
    ld h, a
    exx
    ld a, ixl
    add a, (hl)
    inc l
    exx
    xor e
    ld c, a
    rrca
    rrca
    rrca
    xor l
    and $1F
    xor l
    ld l, a
    ld a, c
    and 7
    add a, bits
    ld c, a
endm

; Start of the loops over the 16 rays of every quadrant with this parity.
RAYS_START macro
    ld a, (ring_states)
    ld e, a
endm
QUADRANT_START macro
    ld a, e
    ; Right, left, and the same above the centre.
    ld bc, (ring_centre)
    exx
    ld de, 0
    bit 5, a
    jr z, $ + 3
    dec e
    bit 6, a
    jr z, $ + 3
    dec d
    ld (ring_signs), de
    ld b, d
    ld a, e
    exx
    xor c
    ld ixl, a
    exx
    ld a, b
    ld b, 0
    exx
    xor b
    ld ixh, a
    ld a, (ring_table)
    ld l, a
    ld b, 16
endm
; Go on with the next quadrant.
QUADRANT_END macro loop
    ld a, e
    add a, 16
    ld e, a
    jp p, loop
endm

; A ray has hit a rock: list its cell.
ray_hit:
    ld a, h
    rrca
    rrca
    rrca
    ld e, a
    and 3
    or LIGHT / 256
    ld h, a
    ld a, e
    xor l
    and $E0
    xor l
    ld l, a
    ld a, (hl)
    or a
    jp m, _listed
    ld a, (hits_next)
    add a, a
    jr c, _listed                   ; The list is full.
    set 7, (hl)
    ex de, hl
    ld hl, (hits_next)
    ld (hl), e
    inc l
    ld (hl), d
    inc l
    ld (hits_next), hl
_listed:
    ld hl, ring_hits
    inc (hl)
    ld de, (ring_signs)
    exx
    ld a, (ring_gone)
    ld (de), a
    jp (iy)

; Something takes A units of time, which the rings do not get.  Changes AF and HL.
spend:
    ld hl, ring_budget
    neg
    add a, (hl)
    jr c, _enough
    xor a
_enough:
    ld (hl), a
    ret

; Move all rings.  If there is too much to do, some of them have to wait.
update_rings:
    ld hl, ring_now
    ld a, (hl)
    inc a
    and RING_COUNT - 1
    ld (hl), a
    ld c, a
    ld b, RING_COUNT
_ring:
    push bc
    ld a, c
    call ring_address
    ld (ix + R_MOVED), 0
    ld a, (ix + R_STATE)
    or a
    jr z, _next
    ; It needs up to 128 addresses in QUEUE.
    ld hl, (queue)
    ld de, -(QUEUE_LIMIT + 256)
    add hl, de
    jr nc, _next
    ld a, (ix + R_ALIVE)
    srl a
    add a, COST_MOVE
    ld b, a
    ld a, (ring_budget)
    sub b
    jr c, _next
    ld (ring_budget), a
    call move_ring
_next:
    pop bc
    ld a, c
    inc a
    and RING_COUNT - 1
    ld c, a
    djnz _ring
    ld a, FRAME_BUDGET
    ld (ring_budget), a
    ret

; IX = ring A.
ring_address:
    ld e, a
    add a, a
    add a, e
    add a, a
    add a, a                        ; * R_SIZE
    ld e, a
    ld d, 0
    ld ix, rings
    add ix, de
    ret

move_ring:
    inc (ix + R_MOVED)
    ld a, (ix + R_PARITY)
    xor 1
    ld (ix + R_PARITY), a
    rrca
    rrca
    rrca
    rrca                            ; 16
    ld (ring_states), a
    add a, a
    ld c, a                         ; 32
    add a, a
    add a, $80
    ld (ring_base), a
    add a, c
    ld (ring_table), a
    ; Remove the dots of this parity, which are from the frame before the last.
    push ix
    ld a, (ix + R_RADIUS)
    sub RING_DOTS + 2
    call nc, erase_dots
    pop ix
    ld a, (ix + R_STATE)
    dec a
    jr z, _expands
    ; It only has to disappear.
    ld (ix + R_STATE), a
    dec a
    jr nz, _radius
    ld (ix + R_STATE), a
_radius:
    inc (ix + R_RADIUS)
    inc (ix + R_RADIUS)
    ret
_expands:
    ld h, (ix + R_PAGE)
    call ring_distances
    xor a
    ld (ring_hits), a
    call _radius
    push ix
    call test_rays
    pop ix
    ld a, (ring_hits)
    ld e, a
    ld a, (ix + R_ALIVE)
    sub e
    ld (ix + R_ALIVE), a
    jr z, _end
    ld a, (ix + R_RADIUS)
    cp (ix + R_MAX)
    jr c, _crackle
_end:
    call end_ring
_crackle:
    ; The echoes of the own pings can be heard.
    ld a, (ring_hits)
    or a
    ret z
    ld a, (ix + R_KIND)
    dec a
    cp RING_PING2
    ret nc
    ld e, (ix + R_RADIUS)
    ld a, ECHO_ROCK
    jp play_echo

; The remaining rays of ring IX disappear.
end_ring:
    ld (ix + R_STATE), 3
    ld h, (ix + R_PAGE)
    ld l, 0
    ld b, 128
_ray:
    sla (hl)                        ; 1 becomes 2.
    inc l
    djnz _ray
    ret

; Prepare the loops for ring IX.
rays_begin:
    ld c, (ix + R_X)
    ld b, (ix + R_Y)
    ld (ring_centre), bc
    ld h, (ix + R_PAGE)
    ld d, h
    ret

; Remove the dots of this parity of ring IX.  Changes IX.
erase_dots:
    call rays_begin
    ld (sp_main), sp
    ld sp, (queue)
    RAYS_START
erase_quadrant:
    QUADRANT_START
erase_ray:
    ld a, (de)
    or a
    jr z, erase_gone
    dec a
    jr z, erase_moves
    xor a
    ld (de), a
erase_moves:
    RAY_ADDRESS SHADOW / 256
    ld a, (bc)
    xor (hl)
    ld (hl), a
    push hl
    exx
erase_next:
    inc e
    djnz erase_ray
    QUADRANT_END erase_quadrant
    ld (queue), sp
    ld sp, (sp_main)
    ret
erase_gone:
    inc l
    inc l
    jr erase_next

; Add 2 pixels to the distances of a ring.  H = its page.
ring_distances:
    ld a, (ring_base)
    ld l, a
    add a, 63
    ld e, a
    ld d, h                         ; DE = end of the table
    ld a, h
    sub RING_PAGES / 256
    rrca
    rrca                            ; * 64
    exx
    ld l, a
    ld h, RING_SUMS / 256
    ld de, ray_steps
    ld b, 32
_ray:
    ; The sums are words, which are sorted like the table.
    ld a, (de)
    inc de
    add a, (hl)
    ld (hl), a
    inc l
    ld a, (de)
    inc de
    adc a, (hl)
    ld (hl), a
    inc hl
    exx
    ld (hl), a                      ; Down
    ld (de), a                      ; The same distance to the right, in the opposite order.
    inc l
    inc l
    dec e
    dec e
    exx
    djnz _ray
    exx
    ret

; Look for rocks, and draw the dots of this parity of ring IX.  Changes IX.
test_rays:
    ld a, (ix + R_RADIUS)
    ld iyl, a
    call rays_begin
    ld a, iyl
    ld (sp_main), sp
    ld sp, (queue)
    ; First the other rays.  They still have a dot from the last frame, unless it is too near.
    ld c, 2
    cp RING_DOTS + 2
    jr nc, test_pass
    ld c, 0
test_pass:
    ex af, af'
    ld a, c
    ld (ring_gone), a
    ld hl, ring_states
    ld a, (hl)
    xor 16
    ld (hl), a
    inc hl
    ld a, (hl)
    xor 32
    ld (hl), a
    ld h, d
    ld iy, test_next
    RAYS_START
test_quadrant:
    QUADRANT_START
test_ray:
    ld a, (de)
    dec a
    jp nz, test_gone
    RAY_ADDRESS OUTLINE / 256
    ld a, (bc)
    and (hl)
    jp nz, ray_hit
    exx
test_next:
    inc e
    djnz test_ray
    QUADRANT_END test_quadrant
    ; Then those of this parity, without dots if it is too near.  A = 255 means that it is done.
    ld c, 0
    ex af, af'
    inc a
    jp z, test_done
    cp RING_DOTS + 1
    ld a, 255
    jp c, test_pass
    xor a
    ld (ring_gone), a
    ld hl, ring_states
    ld a, (hl)
    xor 16
    ld (hl), a
    inc hl
    ld a, (hl)
    xor 32
    ld (hl), a
    ld h, d
    ld iy, draw_next
    RAYS_START
draw_quadrant:
    QUADRANT_START
draw_ray:
    ld a, (de)
    dec a
    jr nz, draw_gone
    RAY_ADDRESS OUTLINE / 256
    ld a, (bc)
    and (hl)
    jp nz, ray_hit
    res 5, h
    ld a, (bc)
    xor (hl)
    ld (hl), a
    push hl
    exx
draw_next:
    inc e
    djnz draw_ray
    QUADRANT_END draw_quadrant
test_done:
    ld (queue), sp
    ld sp, (sp_main)
    ret
test_gone:
    inc l
    inc l
    jp test_next
draw_gone:
    inc l
    inc l
    jr draw_next

; Start a ring of kind A at row B, column C, with the radius E, from object D.  Player 1 can
; use every one, and the others leave the first one free.
start_ring:
    push ix
    push af
    sub RING_PING
    jr z, _find
    ld a, 1
_find:
    push af
    push de
    call ring_address
    pop de
    pop af
    ld l, a
    ld a, (ix + R_STATE)
    or a
    ld a, l
    jr z, _free
    inc a
    cp RING_COUNT
    jr c, _find
    pop af
    pop ix
    ret
_free:
    ld h, a
    add a, RING_PAGES / 256
    ld (ix + R_PAGE), a
    ld a, h
    add a, bits
    ld l, a
    ld h, 0
    ld a, (hl)
    ld (ix + R_BIT), a
    pop af
    ld (ix + R_KIND), a
    ld (ix + R_X), c
    ld (ix + R_Y), b
    ld (ix + R_MAX), e
    ld (ix + R_OWNER), d
    ld (ix + R_RADIUS), 0
    ld (ix + R_MOVED), 0
    push bc
    ; Only large rings have all of the rays.  The others have those with an even number.
    push af
    ld a, COST_RING
    call spend
    ld h, (ix + R_PAGE)
    ld l, 0
    ld c, 1
    ld a, e
    cp FULL_RADIUS
    ld a, 128
    jr nc, _full
    dec c
    ld a, 64
_full:
    ld (ix + R_ALIVE), a
    ld e, 4
_quadrant:
    ld b, 16
_even:
    ld (hl), 1
    inc l
    djnz _even
    ld b, 16
_odd:
    ld (hl), c
    inc l
    djnz _odd
    dec e
    jr nz, _quadrant
    ; The distances are 0.
    ld a, h
    sub RING_PAGES / 256
    rrca
    rrca
    ld l, a
    ld h, RING_SUMS / 256
    ld b, 64
_sum:
    ld (hl), 0
    inc l
    djnz _sum
    ; No object was touched by it yet.
    ld a, (ix + R_BIT)
    cpl
    ld c, a
    ld hl, objects + O_TOUCHED
    ld de, O_SIZE - 1
    ld b, OBJECT_COUNT
_object:
    ld a, (hl)
    and c
    ld (hl), a
    inc hl
    ld a, (hl)
    and c
    ld (hl), a
    add hl, de
    djnz _object
    pop af
    pop bc
    ld (ix + R_STATE), 1
    pop ix
    ret

; --- Sprites -----------------------------------------------------------------

; Change the image at HL to sprite D with the brightness E, and its centre at row B, column C.
; D = 0 removes it.  If QUEUE is full, this happens later.
show_image:
    ld a, d
    or a
    jr z, _nothing
    ld a, e
    or a
    jr nz, _compare
_nothing:
    ld d, 0
    ld a, (hl)
    or a
    ret z
_compare:
    ld a, (hl)
    cp d
    jr nz, _change
    inc hl
    ld a, (hl)
    inc hl
    cp e
    jr nz, _change2
    ld a, (hl)
    cp c
    jr nz, _change2
    inc hl
    ld a, (hl)
    dec hl
    cp b
    ret z
_change2:
    dec hl
    dec hl
_change:
    push hl
    ld hl, (queue)
    push de
    ld de, -(QUEUE_LIMIT + 96)
    add hl, de
    pop de
    pop hl
    ret nc
    push bc
    push de
    push hl
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    ld a, d
    or a
    call nz, xor_sprite
    pop hl
    pop de
    pop bc
    ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    ld (hl), c
    inc hl
    ld (hl), b
    ld a, d
    or a
    ret z

; Draw or remove sprite D with the brightness E, and its centre at row B, column C.  Keeps IX.
xor_sprite:
    push ix
    ld a, COST_SPRITE
    call spend
    ld a, e
    add a, a
    add a, a
    add a, a
    ld hl, patterns
    call add_hl_a
    push hl
    pop ix
    ld l, d
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, sprites - 16
    add hl, de
    ex de, hl                       ; DE = sprite
    ld a, c
    sub 8
    ld c, a
    and 7
    ; Jump over the instructions for the shifts that are not needed.
    xor 7
    add a, a
    ld hl, _shift
    call add_hl_a
    push hl
    pop iy
    ld a, b
    sub 4
    ld b, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    push hl
    exx
    pop hl
    exx
    ld b, 8
    ld (sp_main), sp
    ld sp, (queue)
_row:
    ld c, (ix + 0)
    inc ix
    ld a, (de)
    inc de
    and c
    ld l, a
    ld a, (de)
    inc de
    and c
    ld h, a
    or l
    jr z, _empty
    xor a
    jp (iy)
_shift:
    rept 7
    add hl, hl
    rla
    endm
    ld c, a
    ld a, l
    exx
    or a
    jr z, _skip1
    xor (hl)
    ld (hl), a
    push hl
_skip1:
    inc l
    exx
    ld a, h
    exx
    or a
    jr z, _skip2
    xor (hl)
    ld (hl), a
    push hl
_skip2:
    inc l
    exx
    ld a, c
    exx
    or a
    jr z, _skip3
    xor (hl)
    ld (hl), a
    push hl
_skip3:
    dec l
    dec l
    exx
_empty:
    exx
    ld a, l
    add a, 32
    ld l, a
    jr nc, _same_page
    inc h
_same_page:
    exx
    djnz _row
    ld (queue), sp
    ld sp, (sp_main)
    pop ix
    ret

; Draw or remove a bubble at row B, column C.
xor_bubble:
    push bc
    ld a, c
    and 7
    add a, bits
    ld e, a
    ld d, 0
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld c, a
    call shadow_address
    ld a, (de)
    xor (hl)
    ld (hl), a
    ex de, hl
    ld hl, (queue)
    dec hl
    ld (hl), d
    dec hl
    ld (hl), e
    ld (queue), hl
    pop bc
    ret

include "../library/random.asm"
include "../library/count_down.asm"
include "terrain.asm"
include "game.asm"
include "rival.asm"
include "menus.asm"
include "sound.asm"
include "tables.asm"

code_end:

; What is missing in the first 6 patterns, and the difference between two of them.
patterns_missing:   ds 48
patterns_fade:      ds 48

if $ > CODE_LIMIT
    .error "The game is too large"
endif
