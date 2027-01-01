; ============================================================================
;   HULL DOWN for the Retro-Z80: a tank duel in 3D, between hills
;
;   Assemble:  python tools/build.py
; ============================================================================

; --- Hardware ----------------------------------------------------------------

INPUT_LATCH_PORT:   equ $00
INPUT_DATA_PORT:    equ $04
CONTROL_PORT:       equ $08
TIMER_PORT:         equ $0C
TIMER_CONTROL_PORT: equ $0F
ROM_PORT:           equ $1C

BTN_LEFT:           equ 0
BTN_RIGHT:          equ 1
BTN_UP:             equ 2
BTN_DOWN:           equ 3
BTN_A:              equ 4
BTN_B:              equ 5
BTN_START:          equ 6
BTN_SELECT:         equ 7

BUTTONS_GO:         equ $05         ; Mask: A and Start, as new_presses returns them.

; --- Memory map --------------------------------------------------------------
;
; The ROM has 32K.  After a reset, boot copies its lower half to the RAM at the same addresses, and then
; replaces it with the RAM.  The upper half is always at UPPER_ROM.
;
; The picture is drawn in two buffers in turn.  Each has the layout of the first rows of the
; VRAM, so that setting bit 15 of an address leads to the same byte of the VRAM.  The rest of
; the 8K of each is its log: the addresses of all bytes that were drawn, see engine.asm.

CODE_LIMIT:         equ $3400
SQUARES:            equ $3400       ; 1K, see make_squares.
VARS:               equ $3800
RECORD:             equ $3E00       ; The best score and the last task survive a reset: boot.asm keeps them.
best:               equ RECORD
best_check:         equ RECORD + 2
reached:            equ RECORD + 4      ; The last mission that can be chosen,
reached_check:      equ RECORD + 5      ; and the same, inverted.
STACK_TOP:          equ $3FC0       ; The interrupt handler needs the rest, see begin_picture.
PICTURE0:           equ $4000
PICTURE1:           equ $6000
UPPER_ROM:          equ $8000
VRAM:               equ $C000

; Two pages of each buffer have no picture: the row at the top, and the one below the window.
TOPS:               equ $4000       ; 256 bytes, see line.
TOPS_COPY:          equ $6000       ; See keep_tops.
QUEUE:              equ $5100       ; See print_char.
POINTS:             equ $7100       ; 16 points of 16 bytes each.

WINDOW_ROW:         equ 8           ; The window has 128 rows.
RADAR_ROW:          equ 144
RADAR_ROWS:         equ 56
VIEW_ROW:           equ 232         ; The screen starts with empty rows from the end of the VRAM.

HILLS:              equ 16
ENEMIES:            equ 3
OBJECTS:            equ ENEMIES + 1 ; One more for the building of a mission.
E_SIZE:             equ 34
SHELLS:             equ 5
S_SIZE:             equ 16
BURSTS:             equ 4
B_SIZE:             equ 8
LOG_LIMIT:          equ (RADAR_ROW + RADAR_ROWS) * 32   ; The log must stay above this.
LOG_FULL:           equ LOG_LIMIT + $0200       ; No more lines below.  One takes up to 320 bytes.

; What the interrupt handler can do in one vertical blank, in units of 8 bytes of the picture:
; 4 for erasing and 5 for drawing them.
BLANK_TIME:         equ 520
REPLACE_BLOCKS:     equ 68          ; The same for SHOW_ERASE, in blocks.

; --- Variables ---------------------------------------------------------------

org VARS

clip_p:             ds 16           ; Two points for edge, aligned.
clip_q:             ds 16
clip_fraction:      ds 2
clip_plane:         ds 1

picture:            ds 1            ; High byte of the buffer that is being drawn.
log_next:           ds 2            ; Last entry of its log.
logs:               ds 4            ; The same for both, when they are complete.
line_save:          ds 2
line_step:          ds 2

; For the interrupt handler.
show:               ds 1            ; What to do next, see SHOW_*.
show_old:           ds 2            ; Logs of the picture on the screen, and the next one,
show_new:           ds 2
show_old_blocks:    ds 1            ; and their lengths.
show_new_blocks:    ds 1
since:              ds 1            ; Frames since the last picture.
ticks:              ds 1            ; Frames that the game has not run yet.
sp_save:            ds 2            ; SP of the program.
main_sp:            ds 2            ; The same, for the program itself.
frame_count:        ds 1

; The camera.
cam_y:              ds 2            ; In the units of Y.  The rest of its position is in player.
cam_cos:            ds 3            ; Factors, see multiply.
cam_sin:            ds 3

; A box around a place: its centre, and the vectors to its front and its right side.  See ring.
box_x:              ds 6
box_y:              ds 6
box_z:              ds 6
obj_x:              ds 2            ; In front of the camera, see to_camera.
obj_z:              ds 2
hill_ptr:           ds 2
hill_u:             ds 2            ; Position of the hill from the camera, along the ridge, and across.
hill_v:             ds 2
hill_top:           ds 2
hill_sides:         ds 1
hill_lines:         ds 1
list_count:         ds 1
list_items:         ds 16 * 8
bearing:            ds 2
tank_ptr:           ds 2            ; See draw_tank.
corner:             ds 1
world_cos:          ds 3            ; Direction of a tank in the world,
world_sin:          ds 3
obj_cos:            ds 3            ; and as the camera sees it.
obj_sin:            ds 3
move_cos:           ds 3            ; See quick_direction.
move_sin:           ds 3
sky_next:           ds 1
sky_step:           ds 1
skyline:            ds 64           ; Heights of the mountains, all around.

; From here to the hills, the order matters: see draw_scene.
sines:              ds 130          ; A quarter of a sine wave, in units of 1/65536.

    ds (16 - $ % 16) % 16

; A new game sets everything to 0 from here to the hills.
player:             ds E_SIZE       ; It has the same start as the enemies, see tank.asm.
cam_x:              equ player + E_X
cam_z:              equ player + E_Z
cam_heading:        equ player + E_HEADING      ; 0 = along Z, then clockwise.
speed:              equ player + E_SPEED
armour:             equ player + E_HEALTH
reload:             equ player + E_RELOAD       ; Steps until the gun is loaded.
enemies:            ds ENEMIES * E_SIZE
site:               ds E_SIZE       ; The building of the mission, with the same layout.
shells:             ds SHELLS * S_SIZE
bursts:             ds BURSTS * B_SIZE
zoom:               ds 1            ; 1 = everything looks twice as large.
shake:              ds 1            ; Steps until the picture is still.
turn_rate:          ds 2
cover_class:        ds 1            ; How well the player is hidden from all enemies, see COVER_*.
message_time:       ds 1
wave:               ds 1
wave_bcd:           ds 1
spawn_time:         ds 1
score:              ds 2            ; BCD, in hundreds.
bars:               ds 2            ; What the bars show: armour, loaded,
enemies_left:       ds 1            ; and this.
    ds (128 - $ % 128) % 128
hills:              ds HILLS * 8    ; Aligned, see terrain.

; The game.
input_state:        ds 1
input_pressed:      ds 1
presses:            ds 1            ; All that were pressed, until new_presses.
seed:               ds 2
view:               ds 2            ; VRAM address of the start of the picture.
step_count:         ds 1
aim_row:            ds 1            ; Where the gun of the player points, and at what: 0 = nothing,
aim_state:          ds 1            ; 1 = it is close to a tank, 2 = a tank.
warning:            ds 1            ; Direction of an enemy that is aiming, 255 = none.
to_come:            ds 1            ; Enemies of this wave that are not here yet.
most:               ds 1            ; How many can be here at the same time.

; The mission, see mission.asm.
mission:            ds 1            ; Its number, 0 = endless waves.
mission_ptr:        ds 2
mission_score:      ds 2            ; The score at its start.
goal:               ds 1            ; See GOAL_*.
goal_done:          ds 1            ; Posts or trucks
goal_max:           ds 1
siege:              ds 1            ; Not 0 = the enemies want to destroy the building.
guard:              ds 1            ; Not 0 = they stay near the building.
endless:            ds 1            ; Not 0 = there are always more enemies.
spawn_next:         ds 2            ; The next one on the list.
spawn_hill:         ds 1
scan_time:          ds 1
choice:             ds 1            ; In the title: 0 = campaign, 1 = waves.
fog:                ds 1
sight:              ds 1            ; How far tanks can see, in units of 256.
hill_far:           ds 1            ; High byte of HILL_FAR.
far_tanks:          ds 1            ; From this distance on, the lines of the hills are not enough to hide tanks.
old_input:          ds 1
static:             ds 1            ; Not 0 = the screen does not show a picture.
mission_guns:       ds 1            ; Are there any on the map?

; What the screen shows.
hud_shown:
shown_score:        ds 2
shown_wave:         ds 1
shown_bars:         ds 3
shown_cover:        ds 1
shown_warning:      ds 1
shown_goal:         ds 1
HUD_SHOWN:          equ $ - hud_shown
queue_head:         ds 1            ; Offsets in QUEUE: the next free entry, and the next one to draw.
queue_tail:         ds 1

see_x:              ds 2            ; For shots.
see_z:              ds 2
see_dx:             ds 2            ; For cover.
see_dz:             ds 2
eye_y:              ds 2
see_cover:          ds 2
see_du:             ds 2
see_u:              ds 2
see_v:              ds 2
shot_steps:         ds 1
next_burst:         ds 1
burst_size:         ds 1
kept:               ds 2            ; For keep_tops.
kept_length:        ds 2
radar_steps:        ds 2

; Sound.
demo:               ds 1            ; The title: no sound effects, and nobody is playing.
music_on:           ds 1
music_frame:        ds 1            ; Frames until the next step.
music_step:         ds 1
music_wait:         ds 1            ; Steps until the next note of the melody.
music_next:         ds 2
music_bass:         ds 2
music_song:         ds 2
music_note:         ds 1
sfx_next:           ds 2
sfx_left:           ds 1
sfx_number:         ds 1
sfx_period:         ds 2
sfx_change:         ds 2
sfx_noise:          ds 1
control:            ds 1
engine_period:      ds 1            ; High byte of the timer count, 0 = off.
warn_direction:     db 255          ; The same as warning.  Not 0, for boot.
warn_time:          ds 1
warn_frame:         ds 1
far_limit:          ds 1            ; $80 minus the high byte of the largest Z of a point, 0 = no limit.

VARS_END:

if $ > RECORD
    .error "Too many variables"
endif

; --- Reset and interrupt -----------------------------------------------------

org $0000

    ld sp, $8000                    ; See boot.
    jp boot

    ds 8 - $
bits:                               ; In the first page.
    db $01, $02, $04, $08, $10, $20, $40, $80

    ds $0066 - $

; The vertical blank interrupt shows a finished picture.  It erases the old one and draws the
; new one, byte by byte, with the logs.  If they are too long for one vertical blank, it draws
; the new one over the old one first, and erases the rest of the old one in the next blank.
SHOW_NOTHING:       equ 0
SHOW_ALL:           equ 1
SHOW_OVER:          equ 2
SHOW_ERASE:         equ 3

nmi:
    push af
    push bc
    push de
    push hl
    ld hl, since
    inc (hl)
    ld a, (show)
    or a
    jp z, _idle
    ld (sp_save), sp
    dec a
    jr z, _all
    dec a
    jp z, _draw
    ; Write what the new picture has in the place of the old one, as much as there is time for.
    ld sp, (show_old)
    ld hl, show_old_blocks
    ld b, REPLACE_BLOCKS
    ld a, (hl)
    sub b
    jr nc, _full
    ld b, (hl)
    xor a
_full:
    ld (hl), a
    ld c, $20
    inc b
    jr _next
_replace:
    rept 8
    pop hl
    ld e, l
    ld a, h
    xor c
    ld d, a
    ld a, (de)
    set 7, h
    ld (hl), a
    endm
_next:
    dec b
    jp nz, _replace
    ld (show_old), sp
    ld a, (show_old_blocks)
    or a
    jp z, _shown
    jp _start
_all:
    ld a, (since)                   ; At most 25 pictures per second, so that they are regular.
    cp 2
    jp c, _idle
    ld sp, (show_old)
    ld a, (show_old_blocks)
    or a
    jp z, _draw
    ld b, a
    ld e, 0
_erase:
    rept 8
    pop hl
    set 7, h
    ld (hl), e
    endm
    dec b
    jp nz, _erase
_draw:
    ld sp, (show_new)
    ld a, (show_new_blocks)
    or a
    jp z, _shown
    ld b, a
_new:
    rept 8
    pop hl
    ld a, (hl)
    set 7, h
    ld (hl), a
    endm
    dec b
    jp nz, _new
    ld a, (show)
    cp SHOW_OVER
    jr nz, _shown
    ld a, SHOW_ERASE
    ld (show), a
    jr _start
_shown:
    xor a
    ld (show), a
    ld (since), a
_start:
    ld sp, (sp_save)
    jr _view
_idle:
    ; There is time for text.
    ld a, (queue_tail)
    ld l, a
    ld b, QUEUE_TIME
_char:
    ld a, (queue_head)
    cp l
    jr z, _text_done
    push bc
    ld h, QUEUE / 256
    ld c, (hl)
    inc l
    ld b, (hl)
    inc l
    ld e, (hl)
    inc l
    ld d, (hl)
    inc l
    push hl
    ld h, b
    ld l, c
    ld bc, 32
    rept 8
    ld a, (de)
    ld (hl), a
    inc de
    add hl, bc
    endm
    pop hl
    pop bc
    djnz _char
_text_done:
    ld a, l
    ld (queue_tail), a
_view:
    ; The picture starts from the last address that was accessed.
    ld hl, VRAM + VIEW_ROW * 32
    ld a, (shake)
    or a
    jr z, _still
    rra
    jr nc, _still
    ld l, 96
_still:
    ld a, (hl)
    ld hl, ticks
    inc (hl)
    ld hl, frame_count
    inc (hl)
    call read_input
    and $F0                         ; Only the buttons, see new_presses.
    ld hl, presses
    or (hl)
    ld (hl), a
    call sound_step
    pop hl
    pop de
    pop bc
    pop af
    retn

QUEUE_TIME:         equ 40          ; Characters per vertical blank.

include "../library/read_input.asm"

; --- Pictures ----------------------------------------------------------------

; HL = address in logs for the picture that is being drawn.
this_log:
    ld a, (picture)
some_log:
    ld hl, logs
    cp PICTURE0 / 256
    ret z
    inc hl
    inc hl
    ret

; Start the next picture, in the buffer that is not on the screen.
begin_picture:
    ld a, (show)                    ; The interrupt handler still needs both.
    or a
    jr nz, begin_picture
    ld a, (picture)
    xor PICTURE1 / 256 - PICTURE0 / 256
    ld (picture), a
    ; Clear the picture that was there.
    call this_log
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    call log_blocks
    or a
    jr z, _clear
    ld b, a
    ld (main_sp), sp
    ld sp, hl
    ld e, 0
_block:
    rept 8
    pop hl
    ld (hl), e
    endm
    djnz _block
    ld sp, (main_sp)
_clear:
    ld a, (picture)
    add a, $20
    ld h, a
    ld l, 0
    ld (log_next), hl
    ; Nothing is covered yet.
    ld (main_sp), sp
    ld sp, TOPS + 256
    ld hl, $8080
    ld b, 16
_tops:
    rept 8
    push hl
    endm
    djnz _tops
    ld sp, (main_sp)
    ret

; A = length of the log at HL, in blocks of 8 entries.
log_blocks:
    push hl
    call negate                     ; The log ends at a multiple of 8K.
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, h
    pop hl
    ret

; The picture is complete: leave the rest to the interrupt handler.
end_picture:
    ; Fill the last block of the log with copies of the last entry.
    ld hl, (log_next)
_fill:
    ld a, l
    and $0F
    jr z, _filled
    ld e, (hl)
    inc hl
    ld d, (hl)
    dec hl
    dec hl
    ld (hl), d
    dec hl
    ld (hl), e
    jr _fill
_filled:
    ex de, hl
    call this_log
    ld (hl), e
    inc hl
    ld (hl), d
    ex de, hl
    ld (show_new), hl
    call log_blocks
    ld (show_new_blocks), a
    ld b, a
    ld a, (picture)
    xor PICTURE1 / 256 - PICTURE0 / 256
    call some_log
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld (show_old), hl
    call log_blocks
    ld (show_old_blocks), a
    ; Is one vertical blank enough?
    ld l, a
    ld h, 0
    ld d, h
    ld e, b
    add hl, de
    add hl, hl
    add hl, hl
    add hl, de
    ld de, -BLANK_TIME
    add hl, de
    ld a, SHOW_ALL
    jr nc, _enough
    inc a
_enough:
    ld (show), a
    ret

; HL = HL + A
add_hl_a:
    add a, l
    ld l, a
    ret nc
    inc h
    ret

include "engine.asm"
include "scene.asm"
include "tank.asm"
include "radar.asm"
include "game.asm"
include "../library/random.asm"
include "../library/count_down.asm"

code_end:

if $ > CODE_LIMIT
    .error "The game is too large"
endif

; --- Upper ROM ---------------------------------------------------------------
;
; What does not need speed: every access to the ROM takes one cycle more.

org UPPER_ROM

include "boot.asm"
include "sound.asm"
include "hud.asm"
include "menus.asm"
include "mission.asm"
include "kinds.asm"
include "data.asm"

upper_end:

if $ > VRAM
    .error "The upper ROM is full"
endif
