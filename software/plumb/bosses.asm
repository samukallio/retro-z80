; --- Bosses ------------------------------------------------------------------
;
; The last stage of every area ends with a boss.  It consists of four enemies side by
; side.  The first one does the thinking, and the others follow it.  O_HP is the number
; of the part.  All of this is in the ROM, because it does not have to be fast.

BOSS_PARTS:         equ ENEMIES + (ENEMY_COUNT - 4) * O_SIZE
BOSS_MIN_X:         equ 33
BOSS_MAX_X:         equ 191

; Values of boss_phase.
BOSS_NONE:          equ 0
BOSS_COMES:         equ 1           ; The shaft is changing into the arena.
BOSS_FIGHTS:        equ 2
BOSS_DEAD:          equ 3

; Hit points, first sprite, name, song.
boss_info:
    db 36, SPR_MOLE_UP
    dw text_mole, song_boss
    db 66, SPR_BAT_UP
    dw text_bat, song_boss
    db 54, SPR_GRINDER_SHUT1
    dw text_grinder, song_boss
    db 124, SPR_SKULL
    dw text_skull, song_bones

text_warning:       db "SOMETHING IS DOWN THERE", 0
text_mole:          db "OLD MOLE", 0
text_bat:           db "MOTHER BAT", 0
text_grinder:       db "THE GRINDER", 0
text_skull:         db "YORICK", 0

; Called in every frame.  Starts and ends the fight.
check_boss:
    ld a, (boss_phase)
    or a
    jr nz, _under_way
    ld a, (boss_stage)
    or a
    ret z
    ld a, (rows_left)
    cp BOSS_ROWS + 1
    ret nc
    ld a, BOSS_COMES
    ld (boss_phase), a
    ld (boss_arena), a
    ; Until the current template and everything above it have gone.
    ld a, (gen_row)
    add a, 20
    ld (boss_row), a
    ld hl, 0
    call play_music
    ld hl, text_warning
    call show_message
    ; The first boss comes early in the game.  Help with one heart before the fight.
    ld a, (stage)
    cp 2
    ret nz
    ld a, (hp_max)
    ld hl, hp
    cp (hl)
    ret z
    inc (hl)
    ld a, 1
    ld (hud_change), a
    ret
_under_way:
    cp BOSS_DEAD
    ret z
    ; The shaft goes on for as long as the boss lives.
    ld hl, rows_left
    ld (hl), BOSS_ROWS
    dec a
    jr nz, _fight
    ld a, (gen_row)
    ld hl, boss_row
    cp (hl)
    ret nz
    ld a, BOSS_FIGHTS
    ld (boss_phase), a
    jp init_boss
_fight:
    ld a, (boss_hp)
    or a
    ret nz

; The boss blinks, and is gone at the end.
boss_dies:
    ld hl, 0
    call play_music
    ld a, BOSS_DEAD
    ld (boss_phase), a
    xor a
    ld (rows_left), a
    ld (boss_under), a
    ld hl, ESHOTS
    ld de, O_SIZE
    ld b, ESHOT_COUNT
_shot:
    ld (hl), a
    add hl, de
    djnz _shot
    ld b, 4
_burst:
    push bc
    ld a, SFX_NOVA
    call play_sfx
    ld a, 20
    ld (shake), a
    call boss_centre
    call spawn_dust
    call spawn_dust
    call spawn_dust
    ld a, (boss_frame)
    call show_boss
    ld a, NONE
    call show_boss
    pop bc
    djnz _burst
    ld hl, BOSS_PARTS
    ld de, O_SIZE
    ld b, 4
_part:
    ld (hl), 0
    add hl, de
    djnz _part
    call boss_centre
    ld b, 10
    call spawn_gems
    ld a, (area)
    call area_song
    jp play_music

; E, D = middle of the boss for something of 8 x 8 pixels.
boss_centre:
    ld a, (boss_x)
    add a, 12
    ld e, a
    ld a, (boss_sy)
    add a, 12
    ld hl, camera
    add a, (hl)
    ld d, a
    ret

; Show the boss with the sprites from A on, or not at all, for 12 frames.
show_boss:
    ld hl, BOSS_PARTS + O_SPR
    ld de, O_SIZE
    ld b, 4
_part:
    ld (hl), a
    add hl, de
    cp NONE
    jr z, _hidden
    inc a
_hidden:
    djnz _part
    ld b, 12
    jp let_it_play

; HL = entry of boss_info.
get_boss_info:
    ld a, (boss_kind)
    add a, a
    ld e, a
    add a, a
    add a, e
    ld e, a
    ld d, 0
    ld hl, boss_info
    add hl, de
    ret

init_boss:
    ld a, (area)
    ld (boss_kind), a
    call get_boss_info
    ; Stronger every time the areas start over, as far as the bar reaches.
    ld b, (hl)
    ld a, (stage)
_again:
    sub STAGE_COUNT
    jr c, _hp
    ld c, a
    ld a, b
    add a, 30
    cp 124
    jr c, _more
    ld a, 124
_more:
    ld b, a
    ld a, c
    jr _again
_hp:
    ld a, b
    ld (boss_hp), a
    srl a
    ld (boss_half), a
    inc hl
    ld a, (hl)
    ld (boss_frame), a
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
    call show_message
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    call play_music
    ld a, 104
    ld (boss_x), a
    ld a, 222
    ld (boss_sy), a
    ld a, 2
    ld (boss_vx), a
    xor a
    ld (boss_timer), a
    ld (boss_dive), a
    ld (boss_flash), a
    ld (boss_hidden), a
    ld (boss_armor), a
    inc a
    ld (boss_under), a          ; Until it has moved for the first time.
    ld ix, BOSS_PARTS
    ld b, 4
_part:
    ld (ix+O_TYPE), T_BOSS
    ld a, 4
    sub b
    ld (ix+O_HP), a
    ld (ix+O_SPR), NONE
    ld a, (camera)
    add a, 200
    ld (ix+O_Y), a
    ld de, O_SIZE
    add ix, de
    djnz _part
    ret

boss:
    ld a, (ix+O_HP)
    or a
    call z, boss_think
    ; Take the place that belongs to this part.
    ld c, (ix+O_HP)
    ld a, c
    and 1
    rrca
    rrca
    rrca
    rrca
    ld hl, boss_x
    add a, (hl)
    ld (ix+O_X), a
    ld a, c
    and 2
    add a, a
    add a, a
    add a, a
    ld hl, boss_sy
    add a, (hl)
    ld hl, camera
    add a, (hl)
    ld (ix+O_Y), a
    ; Flash when it has been hit.
    ld a, (boss_frame)
    add a, c
    ld c, a
    ld a, (boss_hidden)
    ld hl, boss_under
    or (hl)
    jr z, _visible
    ld c, NONE
_visible:
    ld (ix+O_SPR), c
    ret

boss_think:
    ld hl, boss_flash
    call count_down
    ld a, (hl)
    and 1
    ld (boss_hidden), a
    ld hl, _bite
    push hl
    ld hl, boss_timer
    inc (hl)
    ld b, (hl)
    ld a, (boss_kind)
    or a
    jr z, think_mole
    dec a
    jp z, think_bat
    dec a
    jp z, think_grinder
    jp think_skull
_bite:
    ; It eats its way through the bricks.
    ld a, (boss_under)
    or a
    ret nz
    ld a, (boss_sy)
    ld hl, camera
    add a, (hl)
    add a, 8
    ld c, a
    call _bite_row
    ld a, c
    add a, 16
    ld c, a
_bite_row:
    ld a, (boss_x)
    add a, 8
    call _bite_one
    ld a, (boss_x)
    add a, 24
_bite_one:
    ld b, a
    call cell_at
    jp break_cell

; The mole digs to a place below the player, and leaps out of the ground.  A stomp sends
; it back.  At first it stays below a falling player, and throws its rocks only to the
; sides, because nobody could dodge them from so close.  When it is weak, it leaps higher,
; and throws twice.  B = boss_timer.
think_mole:
    ld a, b
    and 127
    cp 24
    jr c, _dig
    cp 50
    jr c, _warn
    jr z, _appear
    cp 78
    jr c, _leap
    ; Fall back, and rest.  When it is weak, it does not rest for long.
    ld c, a
    ld a, SPR_MOLE_UP
    ld (boss_frame), a
    ld a, c
    cp 112
    jr c, _fall
    ld a, (boss_hp)
    ld hl, boss_half
    cp (hl)
    jr nc, _fall
    xor a
    ld (boss_timer), a
_fall:
    ld bc, 206
    ld de, $0606
    jp boss_height
_dig:
    ld bc, 222
    ld de, $0606
    call boss_height
    ld a, (boss_sy)
    cp 222
    ret nz
    ld a, 1
    ld (boss_under), a
    ld c, 4
    jp boss_follow
_warn:
    ; Dust above the place where it will come out.
    bit 0, b
    ret nz
    call boss_centre
    jp spawn_one_dust
_appear:
    xor a
    ld (boss_under), a
    ld (boss_dive), a
    ld a, SPR_MOLE_ROAR
    ld (boss_frame), a
    ld a, 10
    ld (shake), a
    ld a, SFX_BREAK
    jp play_sfx
_leap:
    ld c, a
    ld a, (boss_dive)
    or a
    jr z, _up
    ; It was stomped.
    xor a
    ld (boss_dive), a
    ld a, 78
    ld (boss_timer), a
    ret
_up:
    ld a, (boss_hp)
    ld hl, boss_half
    cp (hl)
    push af
    push bc
    ld bc, 144
    jr nc, _height
    ld bc, 132
_height:
    ld de, $0505
    call boss_height
    pop bc
    pop af
    ld a, c
    jr nc, _once
    cp 76
    jp z, boss_pair
_once:
    cp 62
    ret nz
    jp boss_pair

; The bat crosses the shaft in waves, and swoops up at the player.
think_bat:
    ld a, b
    rrca
    rrca
    and 3
    cp 3
    jr nz, _wing
    ld a, 1
_wing:
    add a, a
    add a, a
    add a, SPR_BAT_UP
    ld (boss_frame), a
    xor a
    ld (boss_under), a
    ld hl, boss_dive
    call count_down
    ld bc, 214
    ld de, $0204
    jp nz, boss_height
    ld a, (boss_timer)
    and 127
    cp 92
    jr nc, _swoop
    push af
    ; Sideways, and back at the walls.
    ld hl, boss_vx
    ld a, (boss_x)
    add a, (hl)
    cp BOSS_MIN_X
    jr c, _turn
    cp BOSS_MAX_X
    jr nc, _turn
    ld (boss_x), a
    jr _wave
_turn:
    xor a
    sub (hl)
    ld (hl), a
_wave:
    ld a, (boss_timer)
    bit 5, a
    ld bc, 192
    jr z, _low
    ld bc, 152
_low:
    ld de, $0202
    call boss_height
    pop af
    cp 24
    jr z, _hatch
    cp 56
    jp z, boss_fan
    cp 80
    ret nz
    ld a, (boss_hp)             ; Two young ones at a time when it is weak.
    ld hl, boss_half
    cp (hl)
    ret nc
_hatch:
    call boss_centre
    ld a, T_BAT
    jp spawn_enemy
_swoop:
    ld a, SPR_BAT_MID
    ld (boss_frame), a
    ld c, 2
    call boss_follow
    ld bc, 92
    ld de, $0404
    jp boss_height

; The grinder rolls along at the bottom.  Nothing gets through its shutters, but it has
; to open them to shoot.
think_grinder:
    xor a
    ld (boss_under), a
    ld hl, boss_dive
    call count_down
    ld bc, 222
    jr nz, _height
    ld bc, 200
_height:
    push hl
    ld de, $0202
    call boss_height
    pop hl
    ld a, (boss_timer)
    ld b, a
    and 2
    add a, a
    ld c, a
    ld a, b
    and 127
    cp 40
    jr nc, _open
    ld a, SPR_GRINDER_SHUT1
    add a, c
    ld (boss_frame), a
    ld a, 1
    ld (boss_armor), a
    ld c, 2
    call boss_follow
    ld a, (boss_timer)
    and 127
    cp 30
    ret nz
    ; A saw when it is weak, unless there is still one.
    ld a, (boss_hp)
    ld hl, boss_half
    cp (hl)
    ret nc
    ld hl, ENEMIES
    ld de, O_SIZE
    ld b, ENEMY_COUNT
_saw:
    ld a, (hl)
    cp T_SAW
    ret z
    add hl, de
    djnz _saw
    call boss_centre
    ld a, d
    sub 36
    ld d, a
    ld a, T_SAW
    jp spawn_enemy
_open:
    push af
    ld a, SPR_GRINDER_OPEN1
    add a, c
    ld (boss_frame), a
    xor a
    ld (boss_armor), a
    pop af
    cp 40
    ld c, a
    ld a, SFX_LAND
    jp z, play_sfx
    ld a, c
    and 31
    cp 8
    jp z, boss_fan
    ret

; The skull follows the player, and rises twice per cycle.
think_skull:
    xor a
    ld (boss_under), a
    push bc
    ld c, 1
    call boss_follow
    pop bc
    ld hl, boss_dive
    call count_down
    ld c, 206
    jr nz, _height
    ld a, b
    and 127
    ld c, 184
    cp 80
    jr c, _height
    ld c, 118
    call _weak
    jr nc, _height
    ld c, 96
_height:
    push bc
    ld b, 0
    ld de, $0201
    call boss_height
    pop bc
    ; Its mouth opens when it shoots, more often when it is weak.
    call _weak
    ld c, 31
    ld d, SPR_SKULL
    jr nc, _strong
    ld c, 15
    ld d, SPR_SKULL_CRACK
_strong:
    ld a, b
    add a, 4
    and c
    cp 9
    ld a, d
    jr nc, _shut
    add a, 4
_shut:
    ld (boss_frame), a
    ld a, b
    and c
    ret nz
    ld a, b
    and 63
    jr z, _bat
    call _weak
    jr nc, _aimed
    ld a, b
    and 63
    cp 32
    jp z, boss_fan
_aimed:
    call boss_mouth
    ld bc, 0
    ld a, (PLAYER+O_X)
    sub e
    jr nc, _right
    dec b
_right:
    ld c, a                     ; Up to one pixel per frame towards the player.
    sla c
    rl b
    jr boss_shot
_bat:
    call boss_centre
    ld a, T_BAT
    jp spawn_enemy
; Carry is set in the second half of the fight.
_weak:
    push hl
    ld a, (boss_hp)
    ld hl, boss_half
    cp (hl)
    pop hl
    ret

; E, D = where the shots come from.
boss_mouth:
    call boss_centre
    ld a, d
    sub 12
    ld d, a
    ret

; Two shots upwards to the sides.
boss_pair:
    call boss_mouth
    ld bc, -$0140
    call boss_shot
    ld bc, $0140
    jr boss_shot
; The same, and one straight up.
boss_fan:
    call boss_pair
    ld bc, 0
; A shot upwards from E, D with the sideways speed BC.
boss_shot:
    call spawn_eshot
    ret nz
    ld (iy+O_VY+1), -2
    ret

; Move towards the player sideways by C.
boss_follow:
    ld a, (PLAYER+O_X)
    sub 8
    ld hl, boss_x
    sub (hl)
    jr c, _left
    cp c
    jr nc, _far_right
    ld c, a
_far_right:
    ld a, (hl)
    add a, c
    cp BOSS_MAX_X
    ret nc
    ld (hl), a
    ret
_left:
    neg
    cp c
    jr nc, _far_left
    ld c, a
_far_left:
    ld a, (hl)
    sub c
    cp BOSS_MIN_X
    ret c
    ld (hl), a
    ret

; Move towards row C of the screen: up by D, or down by E.
boss_height:
    ld hl, boss_sy
    ld a, (hl)
    cp c
    ret z
    jr c, _sink
    sub d
    cp c
    jr nc, _set
    ld a, c
    jr _set
_sink:
    add a, e
    cp c
    jr c, _set
    ld a, c
_set:
    ld (hl), a
    ret

stomp_boss:
    ld a, (boss_armor)
    or a
    ld a, SFX_EMPTY
    jp nz, play_sfx
    ld a, 36
    ld (boss_dive), a
    ld a, SFX_STOMP
    call play_sfx
    ld a, 6
; Take A hit points from the boss.
hurt_boss:
    push hl
    ld h, a
    ld a, (boss_hp)
    sub h
    jr nc, _alive
    xor a
_alive:
    ld (boss_hp), a
    pop hl
    ld a, 5
    ld (boss_flash), a
    ld a, 1
    ld (hud_change), a
    ld a, SFX_HIT
    jp play_sfx
