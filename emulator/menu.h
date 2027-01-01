// The menu bar of the emulator window.
//
// SDL has no menus, so this uses the functions of Windows directly.  On other
// systems there is no menu bar, and only the keyboard shortcuts work.

#pragma once

#include <string>
#include <vector>
#include <SDL.h>

int const STATE_SLOTS = 4;
int const MAX_RECENT_ROMS = 8;

enum MenuCommand
{
	MENU_NONE = 0,

	MENU_OPEN_ROM = 100,
	MENU_SAVE_STATE,
	MENU_LOAD_STATE,
	MENU_SCREENSHOT,
	MENU_EXIT,
	MENU_PAUSE,
	MENU_NEXT_FRAME,
	MENU_RESET,
	MENU_POWER_CYCLE,
	MENU_REPEAT_POWER_UP,
	MENU_MUTE,
	MENU_FULL_SCREEN,
	MENU_DEBUG,
	MENU_CONTROLS,
	MENU_ABOUT,

	// The number of the item is added to these.
	MENU_RECENT = 200,
	MENU_SLOT = 300,
	MENU_SIZE = 400,
};

// What the menus show.
struct MenuState
{
	bool has_rom;
	bool paused;
	bool muted;
	bool debug_visible;
	// Size of a pixel: 2 to 4.
	int scale;
	// Selected slot for the saved states, from 0, and which slots are in use.
	int slot;
	bool slot_used[STATE_SLOTS];
	std::vector<std::string> recent_roms;
};

void menu_create(SDL_Window* window);
void menu_update(MenuState const& state);
// The menu bar is hidden in full screen mode.
void menu_show(bool visible);

// The command that was selected from the menu, if the event is about that.
int menu_command(SDL_Event const& event);

// Let the user select a ROM image.  Returns an empty string if they cancel.
std::string menu_select_rom(std::string const& directory);
