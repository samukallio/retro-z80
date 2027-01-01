; ============================================================================
;   The upper half of the ROM for RIPOSTE: everything that does not change.
;
;   It can always be read, with one wait state.  tools/rom.py assembles it first, and the
;   program gets its labels from build/upper.sym.
; ============================================================================

org $8000

include "poses.asm"
include "words.asm"
include "data.asm"
