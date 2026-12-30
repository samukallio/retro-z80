; Assemble in the software directory:  pasmo --alocal twister/main.asm image.bin

include "library/system.asm"

main:
    jp twister_main

include "library/common.asm"
include "twister/twister.asm"

if $ > PROGRAM_BASE + PROGRAM_SIZE
    .error "Maximum program size exceeded!"
endif
