// A window that shows the state of the CPU and the contents of the VRAM.
//
// It only looks at the machine, and never changes it.

#pragma once

#include <SDL.h>
#include "machine.h"

// The window opens next to the main window.
void debug_show(SDL_Window* main_window, bool visible);
bool debug_visible();

// Handle the mouse, and the closing of the window.
void debug_event(SDL_Event const& event);

// Draw the contents of the window, if it is visible.  The machine may be null.
void debug_draw(Machine* m, u64 frame);
