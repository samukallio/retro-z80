#include "menu.h"

#ifdef _WIN32

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <commdlg.h>
#include <SDL_syswm.h>

static HWND window_handle;
static HMENU menu_bar;
static HMENU recent_menu;
static HMENU slot_menu;

static void add_item(HMENU menu, int command, char const* text)
{
	AppendMenuA(menu, MF_STRING, command, text);
}

static void add_separator(HMENU menu)
{
	AppendMenuA(menu, MF_SEPARATOR, 0, nullptr);
}

static void add_menu(HMENU menu, HMENU submenu, char const* text)
{
	AppendMenuA(menu, MF_POPUP, (UINT_PTR)submenu, text);
}

static void enable_item(int command, bool enabled)
{
	EnableMenuItem(menu_bar, command, MF_BYCOMMAND | (enabled ? MF_ENABLED : MF_GRAYED));
}

static void check_item(int command, bool checked)
{
	CheckMenuItem(menu_bar, command, MF_BYCOMMAND | (checked ? MF_CHECKED : MF_UNCHECKED));
}

void menu_create(SDL_Window* window)
{
	SDL_SysWMinfo info;
	SDL_VERSION(&info.version);
	if (!SDL_GetWindowWMInfo(window, &info) || info.subsystem != SDL_SYSWM_WINDOWS)
		return;
	window_handle = info.info.win.window;

	recent_menu = CreatePopupMenu();
	slot_menu = CreatePopupMenu();

	HMENU file = CreatePopupMenu();
	add_item(file, MENU_OPEN_ROM, "&Open ROM...\tCtrl+O");
	add_menu(file, recent_menu, "&Recent ROMs");
	add_separator(file);
	add_item(file, MENU_SAVE_STATE, "&Save State\tF1");
	add_item(file, MENU_LOAD_STATE, "&Load State\tF2");
	add_menu(file, slot_menu, "S&tate Slot");
	add_separator(file);
	add_item(file, MENU_SCREENSHOT, "Save S&creenshot\tF12");
	add_separator(file);
	add_item(file, MENU_EXIT, "E&xit\tAlt+F4");

	HMENU machine = CreatePopupMenu();
	add_item(machine, MENU_PAUSE, "&Pause\tF10");
	add_item(machine, MENU_NEXT_FRAME, "&Next Frame\tF9");
	add_separator(machine);
	add_item(machine, MENU_RESET, "&Reset");
	add_item(machine, MENU_POWER_CYCLE, "Power &Cycle\tF5");
	add_item(machine, MENU_REPEAT_POWER_UP, "Repeat Power-&Up");
	add_separator(machine);
	add_item(machine, MENU_MUTE, "&Mute Sound");

	HMENU view = CreatePopupMenu();
	add_item(view, MENU_SIZE + 2, "Size &2x");
	add_item(view, MENU_SIZE + 3, "Size &3x");
	add_item(view, MENU_SIZE + 4, "Size &4x");
	add_separator(view);
	add_item(view, MENU_FULL_SCREEN, "&Full Screen\tF11");
	add_separator(view);
	add_item(view, MENU_DEBUG, "&Debug Window\tF3");

	HMENU help = CreatePopupMenu();
	add_item(help, MENU_CONTROLS, "&Controls");
	add_item(help, MENU_ABOUT, "&About");

	menu_bar = CreateMenu();
	add_menu(menu_bar, file, "&File");
	add_menu(menu_bar, machine, "&Machine");
	add_menu(menu_bar, view, "&View");
	add_menu(menu_bar, help, "&Help");

	// Selecting an item sends a message, which SDL ignores by default.
	SDL_EventState(SDL_SYSWMEVENT, SDL_ENABLE);

	menu_show(true);
}

void menu_show(bool visible)
{
	if (menu_bar)
		SetMenu(window_handle, visible ? menu_bar : nullptr);
}

void menu_update(MenuState const& state)
{
	if (!menu_bar)
		return;

	for (int command : { MENU_SAVE_STATE, MENU_SCREENSHOT, MENU_PAUSE, MENU_NEXT_FRAME,
			MENU_RESET, MENU_POWER_CYCLE, MENU_REPEAT_POWER_UP })
		enable_item(command, state.has_rom);
	enable_item(MENU_LOAD_STATE, state.has_rom && state.slot_used[state.slot]);

	check_item(MENU_PAUSE, state.paused);
	check_item(MENU_MUTE, state.muted);
	check_item(MENU_DEBUG, state.debug_visible);
	CheckMenuRadioItem(menu_bar, MENU_SIZE + 2, MENU_SIZE + 4, MENU_SIZE + state.scale, MF_BYCOMMAND);

	while (DeleteMenu(slot_menu, 0, MF_BYPOSITION));
	for (int i = 0; i < STATE_SLOTS; i++) {
		std::string text = "Slot &" + std::to_string(i + 1);
		if (!state.slot_used[i]) text += " (empty)";
		add_item(slot_menu, MENU_SLOT + i, text.c_str());
	}
	CheckMenuRadioItem(slot_menu, 0, STATE_SLOTS - 1, state.slot, MF_BYPOSITION);

	while (DeleteMenu(recent_menu, 0, MF_BYPOSITION));
	for (size_t i = 0; i < state.recent_roms.size(); i++) {
		std::string text = "&" + std::to_string(i + 1) + "  ";
		for (char c : state.recent_roms[i]) {
			// A single & would underline the next letter.
			if (c == '&') text += c;
			text += c;
		}
		add_item(recent_menu, MENU_RECENT + (int)i, text.c_str());
	}
	if (state.recent_roms.empty())
		AppendMenuA(recent_menu, MF_STRING | MF_GRAYED, 0, "(none)");
}

int menu_command(SDL_Event const& event)
{
	if (event.type != SDL_SYSWMEVENT)
		return MENU_NONE;

	auto const& message = event.syswm.msg->msg.win;
	if (message.hwnd != window_handle)
		return MENU_NONE;

	// SDL does not see the keys that are released while a menu is open.
	if (message.msg == WM_EXITMENULOOP)
		SDL_ResetKeyboard();

	// The high word is zero for menus.
	if (message.msg == WM_COMMAND && HIWORD(message.wParam) == 0)
		return LOWORD(message.wParam);

	return MENU_NONE;
}

std::string menu_select_rom(std::string const& directory)
{
	char path[1024] = "";

	OPENFILENAMEA dialog = {};
	dialog.lStructSize = sizeof(dialog);
	dialog.hwndOwner = window_handle;
	dialog.lpstrFilter = "ROM images (*.bin)\0*.bin\0All files (*.*)\0*.*\0";
	dialog.lpstrFile = path;
	dialog.nMaxFile = sizeof(path);
	dialog.lpstrInitialDir = directory.empty() ? nullptr : directory.c_str();
	dialog.lpstrTitle = "Open ROM";
	dialog.Flags = OFN_FILEMUSTEXIST | OFN_HIDEREADONLY | OFN_NOCHANGEDIR;

	return GetOpenFileNameA(&dialog) ? path : "";
}

#else

void menu_create(SDL_Window* window) {}
void menu_update(MenuState const& state) {}
void menu_show(bool visible) {}
int menu_command(SDL_Event const& event) { return MENU_NONE; }
std::string menu_select_rom(std::string const& directory) { return ""; }

#endif
