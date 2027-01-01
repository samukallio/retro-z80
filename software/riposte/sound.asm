; --- Sound ---------------------------------------------------------------------
;
; The engine is in the library, see sound3.asm there.

SFX_MENU:           equ 1           ; More important ones come later.
SFX_STEP:           equ 2
SFX_ATTACK:         equ 3
SFX_LUNGE:          equ 4
SFX_PARRY:          equ 5
SFX_START:          equ 6
SFX_BEAT:           equ 7
SFX_HIT:            equ 8
SFX_POINT:          equ 9

; The sound of event A, EVENT_*
play_event:
    ld hl, event_sounds - 1
    call add_hl_a
    ld a, (hl)
    jp play_sfx
event_sounds:
    db SFX_STEP, SFX_ATTACK, SFX_LUNGE, SFX_PARRY, SFX_BEAT

include "../library/sound3.asm"
