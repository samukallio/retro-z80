; The upper 16K of the ROM.  perigee.asm contains the source of both halves, because they use labels of
; each other.  tools/build.py assembles it, and puts this half into build/top.bin.

org $8000

incbin "build/top.bin"
