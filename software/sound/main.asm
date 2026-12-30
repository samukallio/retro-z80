; Assemble in the software directory:  pasmo --alocal sound/main.asm image.bin

include "library/system.asm"

main:
    jp sound_main

include "library/common.asm"
include "sound/sound.asm"

if $ > PROGRAM_BASE + PROGRAM_SIZE
    .error "Maximum program size exceeded!"
endif
