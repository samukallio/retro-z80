; Variables of setup.asm, in the memory of LIST.  Nothing may be shown while they are used.

point_x:            ds 1            ; First point of a segment ...
point_y:            ds 2
next_x:             ds 1            ; ... and the second.
next_y:             ds 2
point_kind:         ds 1
shape_flags:        ds 1
shape_base:         ds 2
shape_event:        ds 1
shape_step:         ds 1
point_event:        ds 1
line_x:             ds 2            ; 8.8 fixed point
line_y:             ds 2
line_step_x:        ds 2
line_step_y:        ds 2
line_count:         ds 1
heap:               ds 2            ; End of the elements, and then of the lists.
element_count:      ds 1
fill_mask:          ds 1
circle_row:         ds 1
