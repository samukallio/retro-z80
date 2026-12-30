;
;   Everything that a program needs to start: the memory map, the I/O ports, the
;   character data, the interrupt vectors, and the code that runs after a reset.
;
;   Include this file first.  The program follows it, and begins with the label
;   "main".
;

; --- Constants ---------------------------------------------------------------

; Physical memory map.
; After a reset, reads from the first 8K return the contents of the ROM, while
; writes go to the RAM underneath.  Writing any value to the ROM disable port
; makes the RAM readable there as well, until the next reset.
ROM_BASE:               equ $0000
ROM_SIZE:               equ $2000
RAM_BASE:               equ $2000
VRAM_BASE:              equ $C000

; Logical memory map.
COMMON_RAM_BASE:        equ $2000   ; RAM for common functionality.
COMMON_RAM_SIZE:        equ 512
GAME_RAM_BASE:          equ $2400   ; RAM for the active game.
GAME_RAM_SIZE:          equ 1536
STACK_BASE:             equ $3F00
STACK_SIZE:             equ 256

; If the RAM loader mode is enabled, place the program and character data into
; the RAM part of the address space, so that they can be loaded into memory
; by copying bytes $2000-$3FFF of the assembled binary into memory while the
; machine is running.  In this mode, there is less space available for the
; program, since the RAM space is shared between instructions and the runtime
; state.
if defined USE_LOADER

PROGRAM_BASE:           equ $2800
PROGRAM_SIZE:           equ 4096
FONT_BASE:              equ $3800
FONT_SIZE:              equ 1024

else

PROGRAM_BASE:           equ $0100
PROGRAM_SIZE:           equ 6912
FONT_BASE:              equ $1C00
FONT_SIZE:              equ 1024

endif

; Input button bitmask indices.
INPUT_LEFT:             equ 0
INPUT_RIGHT:            equ 1
INPUT_UP:               equ 2
INPUT_DOWN:             equ 3
INPUT_A:                equ 4
INPUT_B:                equ 5
INPUT_START:            equ 6
INPUT_SELECT:           equ 7

; I/O ports.  Every device occupies four consecutive ports.
INPUT_LATCH_PORT:       equ $00     ; Read to latch the controller buttons.
INPUT_DATA_PORT:        equ $04     ; Read one button per controller, and shift.
CONTROL_PORT:           equ $08     ; Control register, bits 0-2 enable voices.
TIMER_PORT:             equ $0C     ; 82C54 timer (audio), counters 0-2.
TIMER_CONTROL_PORT:     equ $0F     ; 82C54 control word.
DEBUG_PORT:             equ $18     ; No device, writes are for debugging only.
ROM_DISABLE_PORT:       equ $1C     ; Write to switch from ROM to RAM.

if defined USE_LOADER

; TODO: The loader still expects the two parallel input ports, which no longer
; exist, so it does not work until it has been adapted to the new hardware.
INPUT_PORT1:            equ $00
INPUT_PORT2:            equ $01

endif

; --- Character Data ----------------------------------------------------------

org FONT_BASE

include "library/font.asm"

; --- Zero Page ---------------------------------------------------------------

org $0000

rst00:
    ld sp, STACK_BASE + STACK_SIZE
    jp boot
    db 0, 0
rst08:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst10:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst18:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst20:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst28:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst30:
    db 0, 0, 0, 0, 0, 0, 0, 0
rst38:
    ei
    reti

org $0066

nmi:
    push af
    push hl
    ld a, (nmi_handler_enable)
    and a
    call nz, _call
_exit:
    pop hl
    pop af
    retn
_call:
    ld hl, (nmi_handler_vector)
    jp (hl)

; --- Entry Point -------------------------------------------------------------

boot:
    ; An NMI may occur during the copy, so disable the custom handler first.
    xor a
    ld (nmi_handler_enable), a

    ; The state of the audio hardware is undefined after power-up.  Silence all
    ; voices, and set the counters to mode 3 (square wave).  A counter does not
    ; run until its frequency has been written.
    out (CONTROL_PORT), a
    ld a, $36
    out (TIMER_CONTROL_PORT), a
    ld a, $76
    out (TIMER_CONTROL_PORT), a
    ld a, $B6
    out (TIMER_CONTROL_PORT), a

    ; Copy the ROM into the RAM underneath it.  Both are at the same address,
    ; so the source and the destination are the same.
    ld hl, ROM_BASE
    ld de, ROM_BASE
    ld bc, ROM_SIZE
    ldir

    ; Switch to the RAM.  Execution continues from the copy.
    out (ROM_DISABLE_PORT), a

if defined USE_LOADER

start:
    im 1
    ei
    ld hl, 0
    ld (nmi_handler_vector), hl
_wait_clock_low:
    in a, (INPUT_PORT1)
    bit 7, a
    jr nz, _wait_clock_low
_wait_clock_high:
    in a, (INPUT_PORT1)
    bit 7, a
    jr z, _wait_clock_high
    and $07
    cp $00
    jr z, _set_h
    cp $01
    jr z, _set_l
    cp $02
    jr z, _write
    cp $03
    jr z, _debug
    cp $04
    jr z, _execute
    jp _wait_clock_low
_set_h:
    in a, (INPUT_PORT2)
    ld h, a
    jp _wait_clock_low
_set_l:
    in a, (INPUT_PORT2)
    ld l, a
    jp _wait_clock_low
_write:
    in a, (INPUT_PORT2)
    ld (hl), a
    inc hl
    jp _wait_clock_low
_debug:
    in a, (INPUT_PORT2)
    out (DEBUG_PORT), a
    jp _wait_clock_low
_execute:
    jp (hl)

else

start:
    jp main

endif

; --- Program -----------------------------------------------------------------

org PROGRAM_BASE
