#define _CRT_SECURE_NO_WARNINGS

#include "debug.h"

#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <z80ex_dasm.h>
#include "debug_font.h"

// The characters have 8 x 8 pixels, and are drawn at twice the height.
i32 const CHAR_WIDTH = 8;
i32 const CHAR_HEIGHT = 16;

// The CPU is on the left, and the VRAM is on the right at twice the size, with
// some of its bytes below the picture.
i32 const MARGIN = 16;
i32 const LEFT_WIDTH = 34 * CHAR_WIDTH;
i32 const VRAM_X = MARGIN + LEFT_WIDTH + MARGIN;
i32 const VRAM_Y = MARGIN + CHAR_HEIGHT + 8;
i32 const VRAM_SIZE = 512;
i32 const BYTES_Y = VRAM_Y + VRAM_SIZE + 8 + CHAR_HEIGHT + 8;
i32 const BYTE_ROWS = 8;
i32 const ROW_BYTES = 16;
i32 const WINDOW_WIDTH = VRAM_X + VRAM_SIZE + MARGIN;
i32 const WINDOW_HEIGHT = BYTES_Y + BYTE_ROWS * CHAR_HEIGHT + MARGIN;

u32 const BACKGROUND = 0x202428;
u32 const TITLE = 0x60C0FF;
u32 const LABEL = 0x909090;
u32 const TEXT = 0xFFFFFF;
u32 const DIM = 0x687078;
u32 const BAR = 0x60C0FF;
u32 const BAR_EMPTY = 0x404850;
// The background of the bytes that are listed below the picture.
u32 const SELECTED = 0x204880;
// The line where the scan-out started, and the pixels on it that are lit.
u32 const SCAN_LINE = 0xD00000;
u32 const SCAN_LINE_LIT = 0xFF9090;
u32 const SCAN_DOT = 0xFF2020;

static SDL_Window* window;
static SDL_Surface* canvas;

// Position of the mouse in the picture of the VRAM, or -1.
static i32 mouse_x = -1, mouse_y = -1;
// Offset of the first byte in the list.
static i32 first_byte;

static void draw_text(i32 x, i32 y, u32 color, char const* format, ...)
{
	char text[128];
	va_list arguments;
	va_start(arguments, format);
	vsnprintf(text, sizeof(text), format, arguments);
	va_end(arguments);

	for (char const* c = text; *c && x + CHAR_WIDTH <= canvas->w; c++, x += CHAR_WIDTH) {
		if (*c < 0x20 || *c > 0x7E)
			continue;
		for (i32 row = 0; row < CHAR_HEIGHT && y + row < canvas->h; row++) {
			u8 bits = DEBUG_FONT[*c - 0x20][row / 2];
			u32* pixels = (u32*)((u8*)canvas->pixels + (y + row) * canvas->pitch) + x;
			for (i32 i = 0; i < CHAR_WIDTH; i++)
				if ((bits >> i) & 1) pixels[i] = color;
		}
	}
}

// Read the memory as the CPU sees it, without the side effects of an access.
static Z80EX_BYTE peek(Z80EX_WORD addr, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) return m->vram[addr & 0x1FFF];
	if (addr >= 0x8000) return m->rom[addr - 0x4000];
	if (addr < 0x4000 && !m->rom_off) return m->rom[addr];
	return m->ram[addr];
}

// Disassemble an instruction, and return its length.
static i32 disassemble(Machine* m, u16 addr, std::string* text)
{
	char output[64];
	int cycles, other_cycles;
	i32 length = z80ex_dasm(output, sizeof(output), 0, &cycles, &other_cycles, peek, addr, m);

	// The library counts the offset of these instructions twice.
	u8 opcode = peek(addr, m);
	if ((opcode == 0xDD || opcode == 0xFD) && peek(addr + 1, m) == 0xCB)
		length = 4;

	*text = output;
	// A negative offset has too many digits, such as (IX+#FFFFFFFB).
	size_t i = text->find("+#FFFFFF");
	if (i != std::string::npos) {
		u32 offset = strtoul(text->substr(i + 8, 2).c_str(), nullptr, 16);
		char number[8];
		snprintf(number, sizeof(number), "-$%02X", 256 - offset);
		text->replace(i, 10, number);
	}
	for (char& c : *text)
		if (c == '#') c = '$';
	return length;
}

static void draw_cpu(Machine* m, u64 frame)
{
	i32 const x = MARGIN;
	i32 const column = x + 17 * CHAR_WIDTH;
	i32 y = MARGIN;
	auto next_line = [&] { y += CHAR_HEIGHT + 2; };
	auto title = [&](char const* text) {
		draw_text(x, y, TITLE, "%s", text);
		y += CHAR_HEIGHT + 6;
	};
	auto reg = [&](Z80_REG_T r) { return (u32)z80ex_get_reg(m->cpu, r); };
	auto value = [&](i32 left, char const* name, char const* format, u32 v) {
		draw_text(left, y, LABEL, "%s", name);
		draw_text(left + 5 * CHAR_WIDTH, y, TEXT, format, v);
	};

	title("CPU");
	value(x, "AF", "%04X", reg(regAF));
	value(column, "AF'", "%04X", reg(regAF_));
	next_line();
	value(x, "BC", "%04X", reg(regBC));
	value(column, "BC'", "%04X", reg(regBC_));
	next_line();
	value(x, "DE", "%04X", reg(regDE));
	value(column, "DE'", "%04X", reg(regDE_));
	next_line();
	value(x, "HL", "%04X", reg(regHL));
	value(column, "HL'", "%04X", reg(regHL_));
	next_line();
	value(x, "IX", "%04X", reg(regIX));
	value(column, "IY", "%04X", reg(regIY));
	next_line();
	value(x, "PC", "%04X", reg(regPC));
	value(column, "SP", "%04X", reg(regSP));
	next_line();
	value(x, "I", "%02X", reg(regI));
	// The library keeps the highest bit separately.
	value(column, "R", "%02X", (reg(regR) & 0x7F) | (reg(regR7) & 0x80));
	next_line();
	value(x, "IM", "%u", reg(regIM));
	value(column, "IFF", "%u", reg(regIFF1));
	draw_text(column + 7 * CHAR_WIDTH, y, TEXT, "%u", reg(regIFF2));
	next_line();

	// The flags that are set are bright.  The two that have no name are the
	// copies of bits 5 and 3.
	draw_text(x, y, LABEL, "Flags");
	for (i32 i = 0; i < 8; i++) {
		bool set = (reg(regAF) >> (7 - i)) & 1;
		draw_text(x + (7 + 2 * i) * CHAR_WIDTH, y, set ? TEXT : DIM, "%c", "SZ5H3PNC"[i]);
	}
	if (z80ex_doing_halt(m->cpu))
		draw_text(x + 25 * CHAR_WIDTH, y, TEXT, "HALTED");
	next_line();
	y += 10;

	title("Program");
	u16 addr = reg(regPC);
	for (i32 i = 0; i < 9; i++) {
		std::string text;
		i32 length = disassemble(m, addr, &text);
		draw_text(x, y, LABEL, "%04X", addr);
		for (i32 k = 0; k < length && k < 4; k++)
			draw_text(x + (6 + 2 * k) * CHAR_WIDTH, y, DIM, "%02X", peek(addr + k, m));
		draw_text(x + 15 * CHAR_WIDTH, y, i == 0 ? TEXT : 0xC0C0C0, "%s", text.c_str());
		addr += length;
		next_line();
	}
	y += 10;

	title("Stack");
	u16 sp = reg(regSP);
	for (i32 i = 0; i < 8; i++) {
		u16 a = sp + 2 * i;
		i32 left = i % 2 ? column : x;
		draw_text(left, y, LABEL, "%04X", a);
		draw_text(left + 6 * CHAR_WIDTH, y, TEXT, "%04X", peek(a, m) | peek(a + 1, m) << 8);
		if (i % 2) next_line();
	}
	y += 10;

	title("Machine");
	auto const& s = m->statistics;
	auto item = [&](char const* name, char const* format, auto v) {
		draw_text(x, y, LABEL, "%s", name);
		draw_text(x + 18 * CHAR_WIDTH, y, TEXT, format, v);
		next_line();
	};
	item("Frame", "%llu", (unsigned long long)frame);
	item("$0000-$3FFF", "%s", m->rom_off ? "RAM" : "ROM");
	item("Control register", "$%02X", m->control_register);

	// The CPU is in use when it is not waiting in a HALT instruction.
	i64 used_cycles = FRAME_CYCLES - s.halted_cycles;
	if (used_cycles < 0) used_cycles = 0;
	SDL_Rect bar = { x + 23 * CHAR_WIDTH, y + 2, 11 * CHAR_WIDTH, CHAR_HEIGHT - 4 };
	SDL_FillRect(canvas, &bar, BAR_EMPTY);
	bar.w = (i32)(bar.w * used_cycles / FRAME_CYCLES);
	SDL_FillRect(canvas, &bar, BAR);
	item("CPU usage", "%d%%", (i32)(100 * used_cycles / FRAME_CYCLES));

	item("VRAM accesses", "%d", s.vram_accesses);
	item("Glitches", "%d", s.glitches);
}

static void draw_vram(Machine* m)
{
	draw_text(VRAM_X, MARGIN, TITLE, "VRAM");

	i32 scan = m->statistics.scan_address;
	if (scan >= 0)
		draw_text(VRAM_X + 6 * CHAR_WIDTH, MARGIN, SCAN_DOT, "Scan-out started at $%04X", 0xC000 + scan);

	i32 last_byte = first_byte + BYTE_ROWS * ROW_BYTES;
	for (i32 y = 0; y < VRAM_SIZE; y++) {
		u32* pixels = (u32*)((u8*)canvas->pixels + (VRAM_Y + y) * canvas->pitch) + VRAM_X;
		for (i32 i = 0; i < 32; i++) {
			i32 offset = y / 2 * 32 + i;
			u8 bits = m->vram[offset];
			u32 dark = offset >= first_byte && offset < last_byte ? SELECTED : 0;
			u32 lit = 0xFFFFFF;
			if (scan >= 0 && offset / 32 == scan / 32) {
				dark = SCAN_LINE;
				lit = SCAN_LINE_LIT;
			}
			// Bit 0 is the leftmost pixel.
			for (i32 k = 0; k < 8; k++) {
				u32 color = (bits >> k) & 1 ? lit : dark;
				*pixels++ = color;
				*pixels++ = color;
			}
		}
	}

	if (scan >= 0) {
		// The dot is at the left edge of the first byte.
		i32 const DOT_SIZE = 8;
		SDL_Rect dot = {
			VRAM_X + scan % 32 * 16 - DOT_SIZE / 2,
			VRAM_Y + scan / 32 * 2 + 1 - DOT_SIZE / 2,
			DOT_SIZE, DOT_SIZE
		};
		SDL_FillRect(canvas, &dot, SCAN_DOT);
	}

	i32 y = VRAM_Y + VRAM_SIZE + 8;
	if (mouse_x >= 0) {
		i32 offset = mouse_y * 32 + mouse_x / 8;
		draw_text(VRAM_X, y, LABEL, "$%04X = $%02X   x = %d, y = %d, bit %d",
			0xC000 + offset, m->vram[offset], mouse_x, mouse_y, mouse_x % 8);
	}
	else
		draw_text(VRAM_X, y, DIM, "Click on the picture to list its bytes, or scroll");

	for (i32 row = 0; row < BYTE_ROWS; row++) {
		i32 offset = first_byte + row * ROW_BYTES;
		y = BYTES_Y + row * CHAR_HEIGHT;
		draw_text(VRAM_X, y, LABEL, "%04X", 0xC000 + offset);
		for (i32 i = 0; i < ROW_BYTES; i++) {
			u8 byte = m->vram[offset + i];
			draw_text(VRAM_X + (6 + 3 * i) * CHAR_WIDTH, y, byte ? TEXT : DIM, "%02X", byte);
		}
	}
}

static void select_bytes(i32 offset)
{
	i32 last = (i32)sizeof(Machine::vram) - BYTE_ROWS * ROW_BYTES;
	if (offset > last) offset = last;
	if (offset < 0) offset = 0;
	first_byte = offset / ROW_BYTES * ROW_BYTES;
}

void debug_show(SDL_Window* main_window, bool visible)
{
	if (!visible) {
		if (window) SDL_HideWindow(window);
		return;
	}

	if (!window) {
		// To the right of the main window, as far as the screen allows.
		int x, y, width, height;
		SDL_GetWindowPosition(main_window, &x, &y);
		SDL_GetWindowSize(main_window, &width, &height);
		x += width + 8;
		SDL_Rect area;
		if (SDL_GetDisplayUsableBounds(SDL_GetWindowDisplayIndex(main_window), &area) == 0) {
			if (x > area.x + area.w - WINDOW_WIDTH) x = area.x + area.w - WINDOW_WIDTH;
			if (y > area.y + area.h - WINDOW_HEIGHT) y = area.y + area.h - WINDOW_HEIGHT;
			// Leave room for the title bar.
			if (y < area.y + 32) y = area.y + 32;
		}

		// A click also works when it brings the window to the front.
		SDL_SetHint(SDL_HINT_MOUSE_FOCUS_CLICKTHROUGH, "1");

		window = SDL_CreateWindow("Debug - Z80 SBC Emulator", x, y,
			WINDOW_WIDTH, WINDOW_HEIGHT, SDL_WINDOW_HIDDEN);
		canvas = SDL_CreateRGBSurfaceWithFormat(0, WINDOW_WIDTH, WINDOW_HEIGHT, 32, SDL_PIXELFORMAT_RGB888);
		if (!window || !canvas) {
			printf("cannot open the debug window: %s\n", SDL_GetError());
			SDL_FreeSurface(canvas);
			if (window) SDL_DestroyWindow(window);
			window = nullptr;
			canvas = nullptr;
			return;
		}
	}

	SDL_ShowWindow(window);
	SDL_RaiseWindow(window);
}

bool debug_visible()
{
	return window && (SDL_GetWindowFlags(window) & SDL_WINDOW_SHOWN);
}

void debug_event(SDL_Event const& event)
{
	if (!window)
		return;
	u32 id = SDL_GetWindowID(window);

	if (event.type == SDL_WINDOWEVENT && event.window.windowID == id) {
		if (event.window.event == SDL_WINDOWEVENT_CLOSE) SDL_HideWindow(window);
		if (event.window.event == SDL_WINDOWEVENT_LEAVE) mouse_x = mouse_y = -1;
	}

	if (event.type == SDL_MOUSEWHEEL && event.wheel.windowID == id)
		select_bytes(first_byte - event.wheel.y * 2 * ROW_BYTES);

	i32 x, y;
	bool pressed;
	if (event.type == SDL_MOUSEMOTION && event.motion.windowID == id) {
		x = event.motion.x;
		y = event.motion.y;
		pressed = event.motion.state & SDL_BUTTON_LMASK;
	}
	else if (event.type == SDL_MOUSEBUTTONDOWN && event.button.windowID == id) {
		x = event.button.x;
		y = event.button.y;
		pressed = event.button.button == SDL_BUTTON_LEFT;
	}
	else
		return;

	x -= VRAM_X;
	y -= VRAM_Y;
	if (x < 0 || x >= VRAM_SIZE || y < 0 || y >= VRAM_SIZE) {
		mouse_x = mouse_y = -1;
		return;
	}
	mouse_x = x / 2;
	mouse_y = y / 2;
	if (pressed) select_bytes(mouse_y * 32 + mouse_x / 8);
}

void debug_draw(Machine* m, u64 frame)
{
	if (!debug_visible() || (SDL_GetWindowFlags(window) & SDL_WINDOW_MINIMIZED))
		return;
	SDL_Surface* surface = SDL_GetWindowSurface(window);
	if (!surface)
		return;

	SDL_FillRect(canvas, nullptr, BACKGROUND);
	if (m) {
		draw_cpu(m, frame);
		draw_vram(m);
	}
	else
		draw_text(MARGIN, MARGIN, LABEL, "No ROM image is open.");

	SDL_BlitSurface(canvas, nullptr, surface, nullptr);
	SDL_UpdateWindowSurface(window);
}
