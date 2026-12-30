; Assemble in the software directory:  pasmo --alocal pong/main.asm image.bin

include "library/system.asm"

main:
    jp pong_main

include "library/common.asm"
include "pong/pong.asm"

if $ > PROGRAM_BASE + PROGRAM_SIZE
    .error "Maximum program size exceeded!"
endif
