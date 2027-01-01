; --- Sound effects, in the upper ROM -----------------------------------------

sfx_table:
    dw sfx_second, sfx_bump, sfx_fix, sfx_buoy, sfx_hatch, sfx_hunter, sfx_torpedo, sfx_ping
    dw sfx_ping2, sfx_growl, sfx_alarm, sfx_crate, sfx_boom, sfx_hurt, sfx_lost, sfx_done

; Parts of an effect: frames, noise mask, timer count, change per frame.  0 = end.  A count of
; 50 is too high to be heard.
sfx_second:
    db 2, 0
    dw 1517, 0
    db 0
sfx_bump:
    db 2, $0F
    dw 9000, 2000
    db 5, 0
    dw 17000, 2500
    db 0
sfx_fix:
    db 2, 0
    dw 1136, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1136, 0
    db 0
sfx_buoy:
    db 8, 0
    dw 2863, 0
    db 2, 0
    dw 50, 0
    db 3, 0
    dw 2863, 0
    db 0
sfx_hatch:
    db 4, 0
    dw 2551, 0
    db 4, 0
    dw 2025, 0
    db 4, 0
    dw 1703, 0
    db 0
sfx_hunter:
    db 10, 0
    dw 4050, -12
    db 3, 0
    dw 50, 0
    db 4, 0
    dw 3930, 0
    db 0
sfx_torpedo:
    db 18, $07
    dw 2400, 260
    db 0
sfx_ping:
    db 7, 0
    dw 1432, 0
    db 1, 0
    dw 50, 0
    db 3, 0
    dw 1432, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1432, 0
    db 3, 0
    dw 50, 0
    db 1, 0
    dw 1432, 0
    db 0
sfx_ping2:
    db 7, 0
    dw 1911, 0
    db 1, 0
    dw 50, 0
    db 3, 0
    dw 1911, 0
    db 2, 0
    dw 50, 0
    db 2, 0
    dw 1911, 0
    db 0
sfx_growl:
    db 8, $07
    dw 21000, 900
    db 5, $03
    dw 30000, -700
    db 14, $07
    dw 24000, 1500
    db 0
sfx_alarm:
    db 6, 0
    dw 1700, 0
    db 6, 0
    dw 2270, 0
    db 6, 0
    dw 1700, 0
    db 6, 0
    dw 2270, 0
    db 0
sfx_crate:
    db 3, 0
    dw 1911, 0
    db 3, 0
    dw 1517, 0
    db 3, 0
    dw 1276, 0
    db 7, 0
    dw 955, 0
    db 0
sfx_boom:
    db 6, $3F
    dw 7000, 2000
    db 26, $1F
    dw 16000, 1100
    db 0
sfx_hurt:
    db 6, $0F
    dw 3000, 900
    db 20, $3F
    dw 12000, 1400
    db 0
sfx_lost:
    db 10, $1F
    dw 4000, 1200
    db 40, $3F
    dw 14000, 1000
    db 0
sfx_done:
    db 5, 0
    dw 1703, 0
    db 5, 0
    dw 1276, 0
    db 5, 0
    dw 1014, 0
    db 14, 0
    dw 851, 0
    db 0

; Echoes, by the kind of the object that was hit: timer count next to the ping, count for 8 pixels
; of distance, change per frame, one bit for every frame in which it can be heard, frames.
echo_data:
    dw 1800, 190, 0                 ; Rock: a crackle
    db $01, 1
    dw 1100, 90, 0                  ; Submarine
    db $FF, 12
    dw 2400, 200, 300               ; Mine
    db $55, 8
    dw 2400, 200, 300               ; Drifting mine
    db $55, 8
    dw 1400, 110, -60               ; Crate
    db $77, 10
    dw 1700, 130, -40               ; Hatch
    db $7F, 15
    dw 2000, 170, 90                ; Hunter
    db $33, 14
    dw 1700, 130, 0                 ; Buoy
    db $0F, 4
    dw 2800, 230, -150              ; Head of a serpent
    db $DB, 16
    dw 2800, 230, 150               ; The rest of it
    db $5B, 9
