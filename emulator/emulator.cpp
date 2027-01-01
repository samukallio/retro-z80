#define _CRT_SECURE_NO_WARNINGS
#define SDL_MAIN_HANDLED

#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <string>
#include <vector>
#include <SDL.h>
#include "debug.h"
#include "machine.h"
#include "menu.h"

namespace fs = std::filesystem;

char const* const PROGRAM_NAME = "Z80 SBC Emulator";

struct Emulator
{
	SDL_Window* window;
	SDL_AudioDeviceID audio_device;

	// These are empty until a ROM image has been opened.
	Machine* machine;
	std::string rom_path;
	// Tells apart the saved states of different ROM images.
	u32 rom_hash;
	// Number of the power-up state.
	u32 seed;
	// Number of frames since power-up.
	u64 frame;

	bool paused;
	bool next_frame;
	bool full_screen;
	bool exit;

	// Selected slot for the saved states, from 0.
	int slot;

	// A short message in the title of the window, and when it disappears.
	std::string message;
	u64 message_end;

	// These are kept in the settings file.
	int scale;
	bool muted;
	std::vector<std::string> recent_roms;
};

// Play the samples generated during the frame.
void audio_play(Machine* m, SDL_AudioDeviceID device)
{
	i32 const TARGET = 2 * AUDIO_FRAME_SAMPLES;

	i32 queued = SDL_GetQueuedAudioSize(device) / sizeof(float);

	// Start with some silence, so that small delays do not interrupt the sound.
	if (queued == 0) {
		float silence[TARGET] = {};
		SDL_QueueAudio(device, silence, sizeof(silence));
		queued = TARGET;
	}

	if (queued < 3 * TARGET)
		SDL_QueueAudio(device, m->audio_samples, m->audio_sample_count * sizeof(float));

	// The audio device does not run at exactly the same speed as the emulator.
	// Adjust the sample rate very slightly to keep the queue at the same length.
	i32 adjustment = (TARGET - queued) / 20;
	if (adjustment > 100) adjustment = 100;
	if (adjustment < -100) adjustment = -100;
	m->audio_sample_rate = AUDIO_FREQUENCY + adjustment;
}

// Identifies the layout of the save state file.
char const STATE_HEADER[8] = "Z80SBC4";

long const STATE_SIZE = sizeof(STATE_HEADER) + sizeof(u32) + 18 * sizeof(u16) + sizeof(u64)
	+ sizeof(Machine::ram) + sizeof(Machine::vram) + sizeof(u16) + sizeof(u8)
	+ 2 * sizeof(u8) + sizeof(u8) + 3 * sizeof(TimerCounter) + sizeof(i64);

// The functions for the saved states return an error message, or null if they
// succeed.
char const* save_state(Machine* m, u32 rom_hash, char const* path)
{
	FILE* file = fopen(path, "wb");
	if (!file)
		return "The file cannot be written.";

	// The library stops between the prefix of an instruction and the rest of it,
	// which the registers do not show.  Finish the instruction first.
	while (!z80ex_nmi_possible(m->cpu))
		m->frame_cycle += z80ex_step(m->cpu);

	fwrite(STATE_HEADER, 1, sizeof(STATE_HEADER), file);
	fwrite(&rom_hash, sizeof(u32), 1, file);

	u16 word = 0;

#define WRITE_REGISTER(REG) \
	word = z80ex_get_reg(m->cpu, REG); \
	fwrite(&word, sizeof(u16), 1, file);

	WRITE_REGISTER(regAF);
	WRITE_REGISTER(regBC);
	WRITE_REGISTER(regDE);
	WRITE_REGISTER(regHL);
	WRITE_REGISTER(regAF_);
	WRITE_REGISTER(regBC_);
	WRITE_REGISTER(regDE_);
	WRITE_REGISTER(regHL_);
	WRITE_REGISTER(regIX);
	WRITE_REGISTER(regIY);
	// The state is saved just before the NMI.  If the program is waiting for it
	// in a HALT instruction, it continues with the instruction after that.
	word = z80ex_get_reg(m->cpu, regPC) + (z80ex_doing_halt(m->cpu) ? 1 : 0);
	fwrite(&word, sizeof(u16), 1, file);
	WRITE_REGISTER(regSP);
	WRITE_REGISTER(regI);
	WRITE_REGISTER(regR);
	WRITE_REGISTER(regR7);
	WRITE_REGISTER(regIM);
	WRITE_REGISTER(regIFF1);
	WRITE_REGISTER(regIFF2);

#undef WRITE_REGISTER

	fwrite(&m->frame_cycle, sizeof(u64), 1, file);

	fwrite(m->ram, sizeof(u8), sizeof(m->ram), file);
	fwrite(m->vram, sizeof(u8), sizeof(m->vram), file);
	fwrite(&m->vram_address, sizeof(u16), 1, file);
	fwrite(&m->rom_off, sizeof(u8), 1, file);
	fwrite(m->controller_shift, sizeof(u8), 2, file);
	fwrite(&m->control_register, sizeof(u8), 1, file);
	fwrite(m->timer, sizeof(TimerCounter), 3, file);
	fwrite(&m->audio_cycle, sizeof(i64), 1, file);

	bool failed = ferror(file) != 0;
	if (fclose(file) != 0 || failed)
		return "The file cannot be written.";
	return nullptr;
}

char const* load_state(Machine* m, u32 rom_hash, char const* path)
{
	FILE* file = fopen(path, "rb");
	if (!file)
		return "There is no saved state in this slot.";

	char header[sizeof(STATE_HEADER)] = {};
	u32 hash = 0;
	fread(header, 1, sizeof(header), file);
	fread(&hash, sizeof(u32), 1, file);

	fseek(file, 0, SEEK_END);
	bool valid = ftell(file) == STATE_SIZE;
	fseek(file, sizeof(header) + sizeof(hash), SEEK_SET);

	char const* error = nullptr;
	if (!valid || memcmp(header, STATE_HEADER, sizeof(header)) != 0)
		error = "The state is damaged, or an incompatible version saved it.";
	else if (hash != rom_hash)
		error = "The state was saved with a different version of the ROM image.";
	if (error) {
		fclose(file);
		return error;
	}

	// The CPU must not be waiting in a HALT instruction that it did not reach in
	// the saved program.
	z80ex_reset(m->cpu);

	u16 word = 0;

#define READ_REGISTER(REG) \
	fread(&word, sizeof(u16), 1, file); \
	z80ex_set_reg(m->cpu, REG, word);

	READ_REGISTER(regAF);
	READ_REGISTER(regBC);
	READ_REGISTER(regDE);
	READ_REGISTER(regHL);
	READ_REGISTER(regAF_);
	READ_REGISTER(regBC_);
	READ_REGISTER(regDE_);
	READ_REGISTER(regHL_);
	READ_REGISTER(regIX);
	READ_REGISTER(regIY);
	READ_REGISTER(regPC);
	READ_REGISTER(regSP);
	READ_REGISTER(regI);
	READ_REGISTER(regR);
	READ_REGISTER(regR7);
	READ_REGISTER(regIM);
	READ_REGISTER(regIFF1);
	READ_REGISTER(regIFF2);

#undef READ_REGISTER

	fread(&m->frame_cycle, sizeof(u64), 1, file);

	fread(m->ram, sizeof(u8), sizeof(m->ram), file);
	fread(m->vram, sizeof(u8), sizeof(m->vram), file);
	fread(&m->vram_address, sizeof(u16), 1, file);
	fread(&m->rom_off, sizeof(u8), 1, file);
	fread(m->controller_shift, sizeof(u8), 2, file);
	fread(&m->control_register, sizeof(u8), 1, file);
	fread(m->timer, sizeof(TimerCounter), 3, file);
	fread(&m->audio_cycle, sizeof(i64), 1, file);

	// The state was saved after the picture was complete, unless the reset
	// button had just been pressed.
	m->scan_position = m->frame_cycle >= NMI_CYCLE ? SCREEN_PIXELS : 0;

	fclose(file);
	return nullptr;
}

// Print what the program did during the frame that is useful for debugging it.
void print_messages(Machine* m, u64 frame)
{
	// Each of these is printed only once after power-up.
	static bool glitches, bad_accesses;
	static u8 bad_timer_modes;
	if (frame == 0) {
		glitches = bad_accesses = false;
		bad_timer_modes = 0;
	}

	auto s = &m->statistics;

	for (i32 i = 0; i < s->debug_count; i++)
		printf("DEBUG: value=%02X frame_cycle=%d\n", s->debug_values[i], s->debug_cycles[i]);

	// Nobody minds while the program is starting.
	if (s->glitches && !glitches && frame >= 60) {
		glitches = true;
		printf("frame %llu: the VRAM is used while the picture is drawn\n", (unsigned long long)frame);
	}
	if (s->bad_accesses && !bad_accesses) {
		bad_accesses = true;
		printf("frame %llu: the program writes to $8000-$BFFF, or reads it without having data there\n",
			(unsigned long long)frame);
	}
	for (int mode = 0; mode < 6; mode++) {
		if (s->bad_timer_modes & ~bad_timer_modes & (1 << mode))
			printf("frame %llu: timer mode %d is not emulated\n", (unsigned long long)frame, mode);
	}
	bad_timer_modes = s->bad_timer_modes;
}

// --- Files -------------------------------------------------------------------

// The files of the emulator are next to the program.
static fs::path program_directory()
{
	char* path = SDL_GetBasePath();
	// SDL uses UTF-8.
	fs::path result = path ? fs::path((char8_t const*)path) : fs::path();
	SDL_free(path);
	return result;
}

static void load_settings(Emulator* e)
{
	e->scale = 4;

	FILE* file = fopen((program_directory() / "settings.txt").string().c_str(), "r");
	if (!file)
		return;

	char line[1100];
	while (fgets(line, sizeof(line), file)) {
		line[strcspn(line, "\r\n")] = 0;
		if (strncmp(line, "scale ", 6) == 0) {
			int scale = atoi(line + 6);
			if (scale >= 2 && scale <= 4) e->scale = scale;
		}
		else if (strncmp(line, "muted ", 6) == 0)
			e->muted = atoi(line + 6) != 0;
		else if (strncmp(line, "recent ", 7) == 0 && e->recent_roms.size() < MAX_RECENT_ROMS)
			e->recent_roms.push_back(line + 7);
	}
	fclose(file);
}

static void save_settings(Emulator* e)
{
	FILE* file = fopen((program_directory() / "settings.txt").string().c_str(), "w");
	if (!file) {
		printf("cannot write the settings\n");
		return;
	}
	fprintf(file, "scale %d\nmuted %d\n", e->scale, e->muted ? 1 : 0);
	for (auto const& path : e->recent_roms)
		fprintf(file, "recent %s\n", path.c_str());
	fclose(file);
}

// The saved states are next to the ROM image: pong.bin has pong.1.state, and so
// on.
static std::string state_path(Emulator* e, int slot)
{
	return fs::path(e->rom_path).replace_extension(std::to_string(slot + 1) + ".state").string();
}

// Save the picture as a PNG file with one bit per pixel.  The data is stored
// without compression, which is part of the format.
static bool save_png(u8 const* screen, char const* path)
{
	u8 data[2 + 5 + 256 * 33 + 4];
	size_t size = 0;
	auto put = [&](u32 value, int bytes) {
		while (bytes--) data[size++] = (u8)(value >> (8 * bytes));
	};

	// Header of the compressed stream, and of its only block.
	u32 const length = 256 * 33;
	put(0x7801, 2);
	put(1, 1);
	put((length & 255) << 8 | length >> 8, 2);
	put(~((length & 255) << 8 | length >> 8), 2);

	u32 a = 1, b = 0;
	for (int y = 0; y < 256; y++) {
		for (int x = -1; x < 32; x++) {
			// Every line starts with the number of its filter.
			u8 byte = 0;
			// The leftmost pixel is the highest bit.
			for (int i = 0; x >= 0 && i < 8; i++)
				byte |= ((screen[y * 32 + x] >> i) & 1) << (7 - i);
			data[size++] = byte;
			a = (a + byte) % 65521;
			b = (b + a) % 65521;
		}
	}
	put(b << 16 | a, 4);

	FILE* file = fopen(path, "wb");
	if (!file)
		return false;

	auto write_chunk = [&](char const* type, u8 const* bytes, u32 count) {
		u32 crc = ~0u;
		auto write = [&](u8 const* p, u32 n, bool sum) {
			fwrite(p, 1, n, file);
			for (u32 i = 0; sum && i < n; i++) {
				crc ^= p[i];
				for (int k = 0; k < 8; k++)
					crc = (crc >> 1) ^ (crc & 1 ? 0xEDB88320 : 0);
			}
		};
		auto write_number = [&](u32 v) {
			u8 number[4] = { (u8)(v >> 24), (u8)(v >> 16), (u8)(v >> 8), (u8)v };
			write(number, 4, false);
		};
		write_number(count);
		write((u8 const*)type, 4, true);
		write(bytes, count, true);
		write_number(~crc);
	};

	// 256 x 256 pixels, 1 bit, grayscale.
	u8 const header[13] = { 0, 0, 1, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0 };
	fwrite("\x89PNG\r\n\x1A\n", 1, 8, file);
	write_chunk("IHDR", header, sizeof(header));
	write_chunk("IDAT", data, (u32)size);
	write_chunk("IEND", nullptr, 0);

	bool failed = ferror(file) != 0;
	return fclose(file) == 0 && !failed;
}

// --- Commands ----------------------------------------------------------------

static void show_error(Emulator* e, std::string const& text)
{
	printf("%s\n", text.c_str());
	SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, PROGRAM_NAME, text.c_str(), e->window);
}

static void show_message(Emulator* e, std::string const& text)
{
	e->message = text;
	e->message_end = SDL_GetTicks64() + 2000;
}

static void update_menu(Emulator* e)
{
	MenuState state = {};
	state.has_rom = e->machine != nullptr;
	state.paused = e->paused;
	state.muted = e->muted;
	state.debug_visible = debug_visible();
	state.scale = e->scale;
	state.slot = e->slot;
	for (int i = 0; i < STATE_SLOTS; i++) {
		std::error_code error;
		state.slot_used[i] = e->machine && fs::exists(state_path(e, i), error);
	}
	state.recent_roms = e->recent_roms;
	menu_update(state);
}

// A power-up state that is different every time, as on the hardware.
static u32 random_seed()
{
	static u32 count = 0;
	return (u32)(time(nullptr) + 7919 * count++) % 1000000;
}

// Switch the machine on with a ROM image.  If the file cannot be read, the
// current machine goes on.
static bool power_up(Emulator* e, std::string const& path, u32 seed)
{
	FILE* file = fopen(path.c_str(), "rb");
	if (!file)
		return false;

	static u8 image[32768];
	size_t size = fread(image, 1, sizeof(image), file);
	bool failed = ferror(file) != 0;
	if (fgetc(file) != EOF)
		printf("%s is larger than the 32K ROM, ignoring the rest\n", path.c_str());
	fclose(file);
	if (failed)
		return false;

	if (e->machine) machine_delete(e->machine);
	e->machine = machine_new(image, size, seed);
	e->machine->audio_enabled = 1;

	e->rom_hash = 2166136261u;
	for (u8 byte : e->machine->rom)
		e->rom_hash = (e->rom_hash ^ byte) * 16777619u;

	e->rom_path = path;
	e->seed = seed;
	e->frame = 0;
	e->paused = false;
	e->message.clear();
	if (e->audio_device) SDL_ClearQueuedAudio(e->audio_device);

	printf("power-up state %u\n", seed);
	return true;
}

static void open_rom(Emulator* e, std::string path, u32 seed)
{
	std::error_code error;
	fs::path full = fs::absolute(path, error).lexically_normal();
	if (!error) path = full.string();

	bool opened = power_up(e, path, seed);

	// The latest one comes first.
	auto& recent = e->recent_roms;
	for (size_t i = 0; i < recent.size(); i++)
		if (recent[i] == path) recent.erase(recent.begin() + i--);
	if (opened) {
		recent.insert(recent.begin(), path);
		if (recent.size() > MAX_RECENT_ROMS) recent.pop_back();
	}
	save_settings(e);

	if (!opened)
		show_error(e, "Cannot open " + path);
}

static void set_scale(Emulator* e, int scale)
{
	e->scale = scale;
	if (!e->full_screen)
		SDL_SetWindowSize(e->window, 256 * scale, 256 * scale);
}

static void set_full_screen(Emulator* e, bool full_screen)
{
	e->full_screen = full_screen;
	if (full_screen) menu_show(false);
	SDL_SetWindowFullscreen(e->window, full_screen ? SDL_WINDOW_FULLSCREEN_DESKTOP : 0);
	if (!full_screen) menu_show(true);
	SDL_ShowCursor(full_screen ? SDL_DISABLE : SDL_ENABLE);
	set_scale(e, e->scale);
}

static void save_screenshot(Emulator* e)
{
	fs::path directory = program_directory() / "screenshots";
	std::error_code error;
	fs::create_directories(directory, error);

	char date[32];
	time_t now = time(nullptr);
	strftime(date, sizeof(date), "-%Y%m%d-%H%M%S", localtime(&now));
	std::string name = fs::path(e->rom_path).stem().string() + date;
	fs::path path = directory / (name + ".png");
	for (int i = 2; fs::exists(path, error); i++)
		path = directory / (name + "-" + std::to_string(i) + ".png");

	if (save_png(e->machine->screen, path.string().c_str())) {
		printf("saved %s\n", path.string().c_str());
		show_message(e, "Screenshot saved");
	}
	else
		show_error(e, "Cannot write " + path.string());
}

static void run_command(Emulator* e, int command)
{
	auto m = e->machine;
	std::string slot = std::to_string(e->slot + 1);

	switch (command) {
	case MENU_NONE:
		return;
	case MENU_OPEN_ROM: {
		std::string path = menu_select_rom(fs::path(e->rom_path).parent_path().string());
		if (!path.empty()) open_rom(e, path, random_seed());
		break;
	}
	case MENU_EXIT:
		e->exit = true;
		break;
	case MENU_MUTE:
		e->muted = !e->muted;
		if (e->audio_device) SDL_ClearQueuedAudio(e->audio_device);
		save_settings(e);
		break;
	case MENU_FULL_SCREEN:
		set_full_screen(e, !e->full_screen);
		break;
	case MENU_DEBUG:
		debug_show(e->window, !debug_visible());
		break;
	case MENU_CONTROLS:
		SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_INFORMATION, "Controls",
			"Controller 1\n"
			"    Directions:  arrow keys\n"
			"    A:  Space\n"
			"    B:  Enter\n"
			"    Start:  P\n"
			"    Select:  Backspace\n"
			"\n"
			"Controller 2\n"
			"    Directions:  W, A, S, D\n"
			"    A:  F\n"
			"    B:  G\n"
			"    Start:  R\n"
			"    Select:  T",
			e->window);
		break;
	case MENU_ABOUT:
		SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_INFORMATION, "About",
			"Z80 SBC Emulator\n"
			"\n"
			"An emulator for the Retro-Z80 computer.\n"
			"It uses the Z80Ex and SDL libraries.",
			e->window);
		break;
	default:
		if (command >= MENU_SIZE + 2 && command <= MENU_SIZE + 4) {
			set_scale(e, command - MENU_SIZE);
			save_settings(e);
		}
		else if (command >= MENU_SLOT && command < MENU_SLOT + STATE_SLOTS)
			e->slot = command - MENU_SLOT;
		else if (command >= MENU_RECENT && command < MENU_RECENT + (int)e->recent_roms.size())
			open_rom(e, e->recent_roms[command - MENU_RECENT], random_seed());
		break;
	}

	// The rest need a machine.
	if (m) switch (command) {
	case MENU_SAVE_STATE:
		if (auto error = save_state(m, e->rom_hash, state_path(e, e->slot).c_str()))
			show_error(e, "Cannot save the state in slot " + slot + ".\n" + error);
		else
			show_message(e, "State saved in slot " + slot);
		break;
	case MENU_LOAD_STATE:
		if (auto error = load_state(m, e->rom_hash, state_path(e, e->slot).c_str()))
			show_error(e, "Cannot load the state from slot " + slot + ".\n" + error);
		else
			show_message(e, "State loaded from slot " + slot);
		break;
	case MENU_SCREENSHOT:
		save_screenshot(e);
		break;
	case MENU_PAUSE:
		e->paused = !e->paused;
		break;
	case MENU_NEXT_FRAME:
		e->paused = true;
		e->next_frame = true;
		break;
	case MENU_RESET:
		machine_reset(m);
		show_message(e, "Reset");
		break;
	case MENU_POWER_CYCLE:
		open_rom(e, e->rom_path, random_seed());
		break;
	case MENU_REPEAT_POWER_UP:
		open_rom(e, e->rom_path, e->seed);
		break;
	}

	update_menu(e);
}

// The keyboard shortcuts do not use the keys of the controllers.
static int key_command(Emulator* e, SDL_KeyboardEvent const& key)
{
	// Only the next frame repeats while the key is held down.
	if (key.keysym.scancode == SDL_SCANCODE_F9) return MENU_NEXT_FRAME;
	if (key.repeat) return MENU_NONE;

	switch (key.keysym.scancode) {
	case SDL_SCANCODE_F1: return MENU_SAVE_STATE;
	case SDL_SCANCODE_F2: return MENU_LOAD_STATE;
	case SDL_SCANCODE_F3: return MENU_DEBUG;
	case SDL_SCANCODE_F5: return MENU_POWER_CYCLE;
	case SDL_SCANCODE_F10: return MENU_PAUSE;
	case SDL_SCANCODE_F11: return MENU_FULL_SCREEN;
	case SDL_SCANCODE_F12: return MENU_SCREENSHOT;
	case SDL_SCANCODE_ESCAPE: return e->full_screen ? MENU_FULL_SCREEN : MENU_NONE;
	case SDL_SCANCODE_O: return key.keysym.mod & KMOD_CTRL ? MENU_OPEN_ROM : MENU_NONE;
	default: return MENU_NONE;
	}
}

// --- Main loop ---------------------------------------------------------------

static void read_controllers(Machine* m)
{
	const u8* keys = SDL_GetKeyboardState(nullptr);
	// Left, right, up, down, A, B, start, select.
	m->controller_buttons[0]
		= (keys[SDL_SCANCODE_LEFT]      << 0)
		| (keys[SDL_SCANCODE_RIGHT]     << 1)
		| (keys[SDL_SCANCODE_UP]        << 2)
		| (keys[SDL_SCANCODE_DOWN]      << 3)
		| (keys[SDL_SCANCODE_SPACE]     << 4)
		| (keys[SDL_SCANCODE_RETURN]    << 5)
		| (keys[SDL_SCANCODE_P]         << 6)
		| (keys[SDL_SCANCODE_BACKSPACE] << 7);
	m->controller_buttons[1]
		= (keys[SDL_SCANCODE_A] << 0)
		| (keys[SDL_SCANCODE_D] << 1)
		| (keys[SDL_SCANCODE_W] << 2)
		| (keys[SDL_SCANCODE_S] << 3)
		| (keys[SDL_SCANCODE_F] << 4)
		| (keys[SDL_SCANCODE_G] << 5)
		| (keys[SDL_SCANCODE_R] << 6)
		| (keys[SDL_SCANCODE_T] << 7);
}

// Draw the picture in the middle of the window, as large as it fits with square
// pixels.
static void draw_picture(Emulator* e)
{
	// The surface changes when the size of the window changes.
	SDL_Surface* surface = SDL_GetWindowSurface(e->window);
	if (!surface)
		return;

	static SDL_Surface* picture = nullptr;
	if (!picture || picture->format->format != surface->format->format) {
		SDL_FreeSurface(picture);
		picture = SDL_CreateRGBSurfaceWithFormat(0, 256, 256, 32, surface->format->format);
		assert(picture);
	}

	SDL_LockSurface(picture);
	for (i32 y = 0; y < 256; y++) {
		u32* pixels = (u32*)((u8*)picture->pixels + y * picture->pitch);
		for (i32 x = 0; x < 256; x++) {
			bool lit = e->machine && ((e->machine->screen[y * 32 + x / 8] >> (x % 8)) & 1);
			*pixels++ = lit ? 0xFFFFFFFF : 0x00000000;
		}
	}
	SDL_UnlockSurface(picture);

	int scale = (surface->w < surface->h ? surface->w : surface->h) / 256;
	if (scale < 1) scale = 1;
	SDL_Rect area = { (surface->w - 256 * scale) / 2, (surface->h - 256 * scale) / 2, 256 * scale, 256 * scale };
	if (area.x || area.y)
		SDL_FillRect(surface, nullptr, 0);
	SDL_BlitScaled(picture, nullptr, surface, &area);
	SDL_UpdateWindowSurface(e->window);
}

static void update_title(Emulator* e)
{
	std::string title;
	if (e->machine) {
		// SDL uses UTF-8.
		auto name = fs::path(e->rom_path).stem().u8string();
		title = std::string(name.begin(), name.end()) + " - ";
	}
	title += PROGRAM_NAME;
	if (e->paused) title += " (paused)";
	if (!e->message.empty()) {
		if (SDL_GetTicks64() < e->message_end) title += " - " + e->message;
		else e->message.clear();
	}

	if (title != SDL_GetWindowTitle(e->window))
		SDL_SetWindowTitle(e->window, title.c_str());
}

int main(int argc, char** argv)
{
	static Emulator emulator;
	Emulator* e = &emulator;

	SDL_SetMainReady();

	load_settings(e);

	// Let Alt and a letter open the menus.
	SDL_SetHint(SDL_HINT_WINDOWS_ENABLE_MENU_MNEMONICS, "1");

	e->window = SDL_CreateWindow(
		PROGRAM_NAME,
		SDL_WINDOWPOS_UNDEFINED,
		SDL_WINDOWPOS_UNDEFINED,
		256 * e->scale, 256 * e->scale,
		SDL_WINDOW_SHOWN);
	assert(e->window);

	// The menu bar takes some space from the picture, so set the size again.
	menu_create(e->window);
	SDL_PumpEvents();
	set_scale(e, e->scale);

	SDL_AudioSpec audio_spec = {};
	audio_spec.freq = AUDIO_FREQUENCY;
	audio_spec.format = AUDIO_F32SYS;
	audio_spec.channels = 1;
	audio_spec.samples = 512;
	if (SDL_InitSubSystem(SDL_INIT_AUDIO) == 0)
		e->audio_device = SDL_OpenAudioDevice(nullptr, 0, &audio_spec, nullptr, 0);
	if (e->audio_device)
		SDL_PauseAudioDevice(e->audio_device, 0);
	else
		printf("cannot open audio device, running without sound: %s\n", SDL_GetError());

	// The ROM image may be given on the command line.  To repeat a run, give the
	// number of its power-up state as the second argument.
	char const* path = argc > 1 ? argv[1] : "../software/image.bin";
	u32 seed = argc > 2 ? strtoul(argv[2], nullptr, 10) : random_seed();
	// Without the default image, start with an empty window.
	std::error_code error;
	if (argc > 1 || fs::exists(path, error))
		open_rom(e, path, seed);
	if (argc > 1 && !e->machine)
		return -1;
	update_menu(e);

	u64 initial_ticks = SDL_GetTicks64();
	u64 frame_count = 0;

	while (!e->exit) {
		SDL_Event event;
		while (SDL_PollEvent(&event)) {
			if (event.type == SDL_QUIT)
				e->exit = true;
			debug_event(event);
			if (event.type == SDL_WINDOWEVENT && event.window.event == SDL_WINDOWEVENT_CLOSE) {
				// Closing the debug window does not end the program.
				if (event.window.windowID == SDL_GetWindowID(e->window)) e->exit = true;
				update_menu(e);
			}
			if (event.type == SDL_KEYDOWN)
				run_command(e, key_command(e, event.key));
			run_command(e, menu_command(event));
		}

		if (e->machine && (!e->paused || e->next_frame)) {
			read_controllers(e->machine);
			machine_run_frame(e->machine);
			print_messages(e->machine, e->frame);
			e->frame += 1;

			// Do not play the short bursts of sound from single frames.
			if (e->audio_device && !e->paused && !e->muted)
				audio_play(e->machine, e->audio_device);
		}
		e->next_frame = false;

		draw_picture(e);
		debug_draw(e->machine, e->frame);
		update_title(e);

		// Windows stops the program while a menu or a dialog is open, or while the
		// window is moved.  Do not try to catch up after that.
		frame_count += 1;
		u64 target_ticks = initial_ticks + u64((frame_count * 1000) / 50.080128);
		if (SDL_GetTicks64() > target_ticks + 200) {
			initial_ticks = SDL_GetTicks64();
			frame_count = 0;
		}
		while (SDL_GetTicks64() < target_ticks);
	}

	return 0;
}
