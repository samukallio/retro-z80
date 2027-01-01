; --- Kinds of tanks ----------------------------------------------------------
;
; See KIND_* in tank.asm and game.asm.  The first ones are in the order of IS_*, and take 16 bytes each.

kind_tank:
    db 120, 68, 110, 52, 44, 240, 200
    db 30, 22, 3, 40, 70, 9, 1, 1, 2
kind_scout:
    db 92, 56, 80, 36, 32, 170, 150
    db 46, 40, 1, 32, 75, 12, 2, 1, 1
kind_heavy:
    db 150, 86, 130, 70, 62, 250, 215
    db 20, 14, 5, 55, 80, 8, 0, 2, 4
kind_hunter:
    db 132, 72, 90, 40, 54, 160, 140
    db 24, 18, 2, 28, 100, 4, 5, 2, 3
; A gun on a ridge.  It cannot drive.
kind_gun:
    db 130, 130, 60, 62, 58, 170, 140
    db 0, 12, 4, 60, 95, 7, 0, 2, 4
kind_truck:
    db 130, 54, 56, 84, 50, 190, 150
    db 14, 16, 1, 0, 0, 0, 1 << FLAG_UNARMED, 0, 2
if ($ - kind_tank) != 6 * 16
    .error "Kinds must take 16 bytes"
endif

; Buildings.  KIND_TURN is the height of the mast.
kind_station:
    db 150, 130, 150, 60, 60, 240, 200
    db 0, 150, 24, 0, 0, 0, 1 << FLAG_UNARMED | 1 << FLAG_FRIEND | 1 << FLAG_MAST, 0, 0
kind_post:
    db 36, 36, 50, 22, 22, 90, 80
    db 0, 130, 1, 0, 0, 0, 1 << FLAG_UNARMED | 1 << FLAG_FRIEND | 1 << FLAG_MAST, 0, 0
kind_depot:
    db 180, 110, 180, 150, 50, 250, 200
    db 0, 0, 16, 0, 0, 0, 1 << FLAG_UNARMED, 0, 6
kind_headquarters:
    db 180, 180, 120, 100, 100, 240, 200
    db 0, 110, 24, 0, 0, 0, 1 << FLAG_UNARMED | 1 << FLAG_MAST, 0, 9
