; --- Text --------------------------------------------------------------------

text_key:
    db "THE STAIRS ARE OPEN", 0
text_first:
    db "FIND THE KEY   START: HELP", 0
text_bosses:
    db "THE KING OF THE CRYPT", 0
    db "THE QUEEN OF THE SLIMES", 0
    db "THE DRAGON IN THE GARDEN", 0
text_garden:
    db "THE GARDEN: GRASS CAN BURN", 0
text_depths:
    db "THE DEPTHS", 0
text_shop:
    db "WELCOME   A: BUY", 0
text_poor:
    db "NOT ENOUGH GOLD", 0
text_floor:
    db "FLOOR ", 0
text_merchant:
    db "MERCHANT", 0
text_gold:
    db "GOLD ", 0
text_health:
    db "HEALTH  ", 0
text_blank:
    db " ", 0

; What the items do, and what the monsters do.  Up to 28 characters.
text_items:
    db "SWORD: HITS ONE SQUARE", 0
    db "SPEAR: HITS 2 SQUARES", 0
    db "AXE: HITS ALL AROUND", 0
    db "HAMMER: HITS + PUSHES", 0
    db "RAPIER: LEAPS + HITS FOR 2", 0
    db "KNIVES: HIT FROM FAR", 0
    db "HOOK: PULLS THEM OR YOU", 0
    db "BOMBS: EXPLODE NEXT TURN", 0
    db "SWAP: CHANGE PLACES", 0
    db "FROST: STOPS A LINE", 0
    db "LEAP: OVER ONE SQUARE", 0
    db "GUST: PUSHES 3 SQUARES", 0
    db "CRATES: BLOCK THE WAY", 0
    db "FLAME: BURNS 3 SQUARES", 0
    db "HEART: ONE MORE", 0
    db "SHIELD: WAIT TO STOP 1", 0
    db "BOOTS: KILLS TAKE NO TIME", 0
    db "THORNS: HIT ALL AROUND", 0
    db "FEATHER: OVER PITS + SPIKES", 0
    db "FANG: 4 KILLS: ONE HEART", 0
    db "POUCH: TOOLS LAST LONGER", 0
    db "PURSE: COINS COUNT TWICE", 0
    db "CLOAK: FIRE CANNOT HURT", 0
    db 0
    db "POTION: ONE HEART BACK", 0
text_things:
    db "RAT: WALKS AND HITS", 0
    db "BAT: ALWAYS DIAGONAL", 0
    db "ARCHER: SHOOTS FAR", 0
    db "SLIME: HITS 4 SIDES + SPLITS", 0
    db "BLOB: HITS 4 SIDES", 0
    db "TOAD: LEAPS 2 SQUARES", 0
    db "BOAR: RUNS INTO PITS", 0
    db "GUARD: SAFE UNTIL IT HITS", 0, 0
    db "FUSE: EXPLODES", 0
    db "WITCH: HITS WHERE YOU ARE", 0
    db "OGRE: HITS 3 SQUARES FOR 2", 0
    db "GHOST: WALKS THROUGH WALLS", 0
    db "TOTEM: RAYS", 0
    db "NECROMANCER: RAISES BONES", 0
    db "IMP: SETS FIRE WHERE YOU ARE", 0
    db "PRIEST: PROTECTS OTHERS", 0
    db "GOLEM: HITS 8 SQUARES FOR 2", 0
    db "BONES: WALKS AND HITS", 0
    db "BARREL: EXPLODES", 0
    db "CRATE: BLOCKS THE WAY", 0
    db "BOMB: EXPLODES", 0
    db "THE KING", 0
    db "THE QUEEN", 0
    db "THE DRAGON", 0

; The heroes: name, and what makes them special.
text_heroes:
    db "KNIGHT", 0, "TOUGH, WITH A SHIELD", 0
    db "HUNTER", 0, "HITS FROM FAR", 0
    db "THIEF", 0, "FAST AND RICH", 0
    db "WIZARD", 0, "WEAK, BUT FULL OF TRICKS", 0

text_title:
    db "CRYPT", 0
text_controls:
    db "ARROWS     WALK AND HIT", 0
    db "A          TAKE ITEM", 0
    db "A + ARROW  USE TOOL", 0
    db "SELECT     NEXT TOOL", 0
    db "B          WAIT", 0
    db "START      HELP", 0
    db "FIND THE KEY, AND LEAVE BY", 0
    db "THE STAIRS. NOTHING MOVES", 0
    db "BEFORE YOU DO. THEN ALL HITS", 0
    db "HAPPEN WHERE THEY ARE SHOWN,", 0
    db "ALSO TO MONSTERS, AND THEN", 0
    db "THE MONSTERS WALK.", 0
    db 0
; In the order of sign_pictures.
text_signs:
    db "THIS WILL BE HIT: 1 HEART", 0
    db "... OR MORE HEARTS", 0
    db "SOMETHING COMES FROM THERE", 0
    db "SOMETHING RISES HERE", 0
    db "ATTACKS IN THIS TURN", 0
    db "SLEEPS UNTIL YOU ARE CLOSE", 0
    db "FROZEN", 0
    db "PROTECTED BY A PRIEST", 0
    db "HAS MORE THAN ONE HEART", 0
    db "SPIKES: EVERY 4TH TURN", 0
    db "FIRE: GOES ON IN THE GRASS", 0
    db "PORTAL: LEADS TO THE OTHER", 0
text_record:
    db "RECORD: GOLD ", 0
text_start:
    db "< >: HERO   START: HELP", 0
text_play:
    db "PRESS A", 0
text_dead:
    db "YOU DIED", 0
text_left:
    db "YOU GAVE UP", 0
text_won:
    db "YOU WON", 0
text_found:
    db "GOLD FOUND ", 0
text_new:
    db "A NEW RECORD", 0
text_pause:
    db "SELECT: GIVE UP", 0
