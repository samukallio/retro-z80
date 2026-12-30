; Assemble in the software directory:  pasmo --alocal tetris/main.asm image.bin

include "library/system.asm"

main:
    jp tetris_main

include "library/common.asm"
include "tetris/tetris.asm"

if $ > PROGRAM_BASE + PROGRAM_SIZE
    .error "Maximum program size exceeded!"
endif
