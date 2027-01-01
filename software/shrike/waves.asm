; Formations and missions of SHRIKE, in the upper ROM.

; Types of objects in ENEMIES and GROUND.
T_DART:             equ 1           ; Dives straight down.
T_SAUCER:           equ 2           ; Swings from side to side.
T_WASP:             equ 3           ; Stops, and then rams the player.
T_GUNSHIP:          equ 4           ; Stays for a while and shoots.
T_BOMBER:           equ 5           ; Slow and heavy.
T_MINE:             equ 6           ; Bursts into bullets.
; First sector.
T_GLIDER:           equ 7           ; Swoops down from one side, and climbs away on the other.
T_BALLOON:          equ 8           ; In the way, but always leaves something behind.
; Second sector.
T_BEETLE:           equ 9           ; Breaks into two darts.
T_SCARAB:           equ 10          ; Can only be hurt while it is open to shoot.
; Third sector.
T_DRONE:            equ 11          ; Flies in circles.
T_CARRIER:          equ 12          ; Like a gunship, but launches seekers.
T_SEEKER:           equ 13          ; Follows the player.
T_PART:             equ 14          ; Other parts of a bomber or boss.
T_BOSS:             equ 15
T_GROUND:           equ 16          ; Something in the terrain.
T_BOOM:             equ 17

; Enemy, number, frames between them, X of the first, distance between them.
formations:
F_DARTS:            equ 0
    db T_DART, 3, 14, 60, 28
F_LINE:             equ 1           ; Of darts, side by side.
    db T_DART, 4, 1, 40, 50
F_STAIRS:           equ 2
    db T_DART, 5, 10, 24, 44
F_COLUMN:           equ 3
    db T_DART, 6, 9, 118, 0
F_SAUCERS:          equ 4
    db T_SAUCER, 5, 16, 40, 0
F_SAUCER_RAIN:      equ 5
    db T_SAUCER, 6, 12, 190, -24
F_SAUCER_LINE:      equ 6
    db T_SAUCER, 4, 1, 30, 50
F_MINES:            equ 7
    db T_MINE, 3, 8, 50, 60
F_MINEFIELD:        equ 8
    db T_MINE, 5, 20, 20, 48
F_WASPS:            equ 9
    db T_WASP, 2, 20, 60, 100
F_SWARM:            equ 10
    db T_WASP, 4, 24, 30, 56
F_GUNSHIP:          equ 11
    db T_GUNSHIP, 1, 1, 110, 0
F_GUNSHIPS:         equ 12
    db T_GUNSHIP, 2, 30, 50, 120
F_BOMBER:           equ 13
    db T_BOMBER, 1, 1, 100, 0
F_BOMBERS:          equ 14
    db T_BOMBER, 2, 50, 40, 120
; First sector.
F_GLIDERS:          equ 15
    db T_GLIDER, 3, 22, 10, 0
F_SWOOP:            equ 16
    db T_GLIDER, 6, 14, 10, 0
F_CROSSING:         equ 17          ; From both sides in turn.
    db T_GLIDER, 4, 16, 10, 220
F_BALLOONS:         equ 18
    db T_BALLOON, 2, 40, 60, 100
F_BARRAGE:          equ 19
    db T_BALLOON, 4, 12, 30, 58
; Second sector.
F_BEETLE:           equ 20
    db T_BEETLE, 1, 1, 110, 0
F_BEETLES:          equ 21
    db T_BEETLE, 3, 40, 40, 70
F_SCARABS:          equ 22
    db T_SCARAB, 2, 30, 70, 80
F_WALL:             equ 23
    db T_SCARAB, 4, 1, 24, 60
; Third sector.
F_DRONES:           equ 24
    db T_DRONE, 4, 16, 110, 0
F_CAROUSEL:         equ 25
    db T_DRONE, 8, 16, 70, 0
F_CARRIER:          equ 26
    db T_CARRIER, 1, 1, 110, 0
F_CARRIERS:         equ 27
    db T_CARRIER, 2, 40, 50, 120
F_SEEKERS:          equ 28
    db T_SEEKER, 4, 18, 30, 60

MIRROR:             equ 128
END_OF_MISSION:     equ 255

; For every wave: formation, and frames until the next one.
missions:
    dw mission1, mission2, mission3, mission4, mission5, mission6, mission7, mission8, mission9

; 1-1: one new enemy after the other.
mission1:
    db F_DARTS, 70, F_DARTS + MIRROR, 80, F_SAUCERS, 90, F_LINE, 80, F_SAUCERS + MIRROR, 90
    db F_BALLOONS, 60, F_STAIRS, 90, F_GLIDERS, 100, F_GLIDERS + MIRROR, 90, F_MINES, 60
    db F_DARTS, 60, F_SAUCER_RAIN, 90, F_BALLOONS + MIRROR, 50, F_COLUMN, 100, F_SWOOP, 110
    db F_LINE, 60, F_STAIRS + MIRROR, 80, F_CROSSING, 110, F_GUNSHIP, 90, F_SAUCERS, 60
    db END_OF_MISSION
; 1-2: gliders over the islands.
mission2:
    db F_GLIDERS, 60, F_GLIDERS + MIRROR, 80, F_LINE, 60, F_SAUCERS, 70, F_BARRAGE, 90
    db F_CROSSING, 90, F_STAIRS, 70, F_GUNSHIP, 110, F_MINES, 60, F_SWOOP, 70
    db F_SAUCER_RAIN + MIRROR, 90, F_COLUMN, 50, F_BALLOONS, 50, F_SWOOP + MIRROR, 100, F_WASPS, 90
    db F_STAIRS + MIRROR, 60, F_SAUCER_LINE, 80, F_GUNSHIP, 60, F_CROSSING, 110, F_BARRAGE, 50
    db F_LINE, 50, F_SWOOP, 60
    db END_OF_MISSION
; 1-3: the first bomber, and the cutter.
mission3:
    db F_LINE, 50, F_SAUCER_LINE, 70, F_SWOOP, 80, F_MINES, 50, F_GUNSHIP, 90
    db F_STAIRS, 50, F_CROSSING, 80, F_BARRAGE, 60, F_WASPS, 90, F_SAUCER_RAIN, 60
    db F_COLUMN, 70, F_BOMBER, 130, F_GLIDERS, 50, F_GLIDERS + MIRROR, 80, F_MINEFIELD, 70
    db F_SAUCERS, 60, F_GUNSHIP + MIRROR, 100, F_SWOOP + MIRROR, 50, F_LINE, 60, F_WASPS, 60
    db F_BALLOONS, 50, F_SAUCERS + MIRROR, 70, F_STAIRS + MIRROR, 60
    db END_OF_MISSION
; 2-1: beetles that burst into two, and scarabs that only open to shoot.
mission4:
    db F_STAIRS, 70, F_BEETLE, 90, F_DARTS, 50, F_BEETLE + MIRROR, 80, F_WASPS, 80
    db F_SCARABS, 120, F_COLUMN, 70, F_GUNSHIP, 90, F_BEETLES, 110, F_LINE, 50
    db F_MINES, 60, F_SCARABS + MIRROR, 90, F_WASPS + MIRROR, 70, F_STAIRS + MIRROR, 60, F_BEETLES + MIRROR, 110
    db F_GUNSHIP, 70, F_COLUMN, 60, F_SCARABS, 80, F_MINES + MIRROR, 50, F_BEETLE, 60
    db F_GUNSHIPS, 90, F_BEETLES, 90, F_LINE, 60
    db END_OF_MISSION
; 2-2: walls of scarabs.
mission5:
    db F_LINE, 50, F_SCARABS, 80, F_MINES, 50, F_WALL, 130, F_STAIRS, 50
    db F_WASPS, 60, F_BEETLES, 100, F_GUNSHIP, 80, F_COLUMN, 50, F_BOMBER, 130
    db F_MINEFIELD, 80, F_SCARABS + MIRROR, 80, F_LINE, 50, F_BEETLES + MIRROR, 90, F_WASPS, 60
    db F_WALL, 110, F_STAIRS + MIRROR, 50, F_GUNSHIPS, 90, F_BEETLES, 80, F_BOMBER + MIRROR, 100
    db F_SWARM, 90, F_COLUMN, 60
    db END_OF_MISSION
; 2-3: everything in the canyon, and the crab.
mission6:
    db F_COLUMN, 50, F_BEETLES, 90, F_SWARM, 90, F_SCARABS, 60, F_LINE, 60
    db F_GUNSHIPS, 120, F_MINEFIELD, 70, F_WALL, 110, F_STAIRS, 50, F_BOMBER, 110
    db F_WASPS, 50, F_BEETLES + MIRROR, 100, F_COLUMN, 50, F_SCARABS + MIRROR, 70, F_GUNSHIP, 70
    db F_SWARM + MIRROR, 100, F_LINE, 50, F_BOMBER + MIRROR, 80, F_BEETLES, 80
    db F_WASPS + MIRROR, 50, F_GUNSHIP, 80
    db END_OF_MISSION
; 3-1: drones in circles, and carriers with seekers.
mission7:
    db F_DRONES, 90, F_STAIRS, 60, F_DRONES + MIRROR, 80, F_CARRIER, 140, F_LINE, 50
    db F_WASPS, 70, F_SEEKERS, 80, F_GUNSHIPS, 110, F_CAROUSEL, 90, F_MINES, 60
    db F_COLUMN, 60, F_CARRIER + MIRROR, 120, F_DRONES, 60, F_BOMBER, 110, F_SWARM, 90
    db F_SEEKERS + MIRROR, 70, F_STAIRS + MIRROR, 50, F_GUNSHIPS, 90, F_CAROUSEL + MIRROR, 70
    db F_CARRIER, 90
    db END_OF_MISSION
; 3-2: two of everything.
mission8:
    db F_CAROUSEL, 80, F_LINE, 50, F_CARRIERS, 140, F_MINEFIELD, 60, F_SWARM, 90
    db F_BOMBER, 90, F_DRONES, 60, F_GUNSHIPS, 110, F_SEEKERS, 60, F_COLUMN, 50
    db F_CAROUSEL + MIRROR, 100, F_BOMBERS, 140, F_WASPS, 60, F_CARRIER, 100, F_STAIRS, 50
    db F_GUNSHIPS, 90, F_DRONES + MIRROR, 50, F_SEEKERS + MIRROR, 50, F_SWARM + MIRROR, 80, F_CARRIERS, 110
    db F_BOMBER + MIRROR, 80, F_CAROUSEL, 60
    db END_OF_MISSION
; 3-3: the way to the fortress.
mission9:
    db F_SWARM, 70, F_DRONES, 60, F_BOMBER, 80, F_SEEKERS, 70, F_GUNSHIPS, 110
    db F_CAROUSEL, 80, F_CARRIER, 130, F_COLUMN, 50, F_MINEFIELD, 60, F_BOMBERS, 140
    db F_SWARM + MIRROR, 80, F_LINE, 50, F_CARRIER, 100, F_DRONES + MIRROR, 60, F_GUNSHIPS, 100
    db F_SEEKERS + MIRROR, 60, F_BOMBER + MIRROR, 90, F_CAROUSEL + MIRROR, 60
    db END_OF_MISSION

; Music of every mission.
mission_songs:
    dw song_sortie, song_raid, song_sortie
    dw song_mesa, song_raid, song_mesa
    dw song_iron, song_raid, song_iron
