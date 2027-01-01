; The upper 16K of the ROM: pictures, font, texts, sound effects and songs.  The game can always
; read them there, so they do not need any RAM.  tools/build.py assembles this first, and crypt.asm
; gets the labels from build/upper.sym.

org $8000

include "data.asm"                  ; The sprites come first, because each of them has to be in one page.
include "text.asm"
