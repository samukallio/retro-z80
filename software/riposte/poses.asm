; Pictures for every tick, see find_pose in duel.asm.  The low line comes PICTURES after the high one.
walk_pictures:
    db LEGS_GUARD, LEGS_STEP1, LEGS_STEP1, LEGS_STEP2, LEGS_STEP2, LEGS_STEP3, LEGS_STEP3, LEGS_STEP4, LEGS_STEP4
    db LEGS_STEP5, LEGS_STEP5, LEGS_GUARD
lunge_pictures:
    ds 3, LEGS_LUNGE1
    ds 3, LEGS_LUNGE2
    ds 3, LEGS_LUNGE3
    ds 9, LEGS_LUNGE4
back_pictures:
    ds 3, LEGS_LUNGE4
    ds 9, LEGS_RISE1
    ds 11, LEGS_RISE2
    ds 9, LEGS_RISE3
    ds 2, LEGS_GUARD
out_pictures:
    ds 3, BODY_HIGH_OUT1
    ds 2, BODY_HIGH_OUT2
    ds 27, BODY_HIGH_OUT3
    ds 3, BODY_LOW_OUT1
    ds 2, BODY_LOW_OUT2
    ds 27, BODY_LOW_OUT3
lunge_bodies:
    ds 3, BODY_HIGH_OUT3
    ds 4, BODY_HIGH_LUNGE1
    ds 25, BODY_HIGH_LUNGE2
    ds 3, BODY_LOW_OUT3
    ds 4, BODY_LOW_LUNGE1
    ds 25, BODY_LOW_LUNGE2
return_pictures:
    ds 3, BODY_HIGH_OUT2
    ds 29, BODY_HIGH_OUT1
    ds 3, BODY_LOW_OUT2
    ds 29, BODY_LOW_OUT1
parry_pictures:
    ds 2, BODY_HIGH_PARRY1
    ds 3, BODY_HIGH_PARRY2
    ds 10, BODY_HIGH_PARRY3
    ds 5, BODY_HIGH_PARRY2
    ds 12, BODY_HIGH_PARRY1
    ds 2, BODY_LOW_PARRY1
    ds 3, BODY_LOW_PARRY2
    ds 10, BODY_LOW_PARRY3
    ds 5, BODY_LOW_PARRY2
    ds 12, BODY_LOW_PARRY1
beaten_pictures:
    ds 4, BODY_HIGH_BEATEN1
    ds 14, BODY_HIGH_BEATEN2
    ds 14, BODY_HIGH_PARRY1
    ds 4, BODY_LOW_BEATEN1
    ds 14, BODY_LOW_BEATEN2
    ds 14, BODY_LOW_PARRY1
riposte_pictures:
    ds 16, BODY_HIGH_PARRY3
    ds 16, BODY_HIGH_PARRY1
    ds 16, BODY_LOW_PARRY3
    ds 16, BODY_LOW_PARRY1

