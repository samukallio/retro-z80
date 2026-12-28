#define _CRT_SECURE_NO_WARNINGS
#define SDL_MAIN_HANDLED

#include <cstdint>
#include <cstdio>
#include <cassert>
#include <cstring>
#include <memory>
#include <SDL.h>
#include <z80ex.h>

using u8 = std::uint8_t;
using u16 = std::uint16_t;
using u32 = std::uint32_t;
using i32 = std::int32_t;
using i64 = std::int64_t;
using u64 = std::uint64_t;

struct Machine
{
	u64 frame_cycle;
	Z80EX_CONTEXT* cpu;
	u8 ram[32768];
	u8 rom[8192];
	u8 vram[8192];
	u16 vram_address;
	// Set once the program has switched from ROM to RAM.
	u8 rom_disabled;
	// Buttons currently held down on each controller (1 = pressed).
	u8 controller_buttons[2];
	// Shift registers inside the controllers (0 = pressed).
	u8 controller_shift[2];
};

Z80EX_BYTE memory_read(Z80EX_CONTEXT* cpu, Z80EX_WORD addr, int m1_state, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) {
		// The 8K VRAM appears twice.
		m->vram_address = addr & 0x1FFF;
		return m->vram[m->vram_address];
	}
	else if (addr >= 0x8000) {
		// Unused, but has a wait state.
		z80ex_w_states(cpu, 1);
		return 0;
	}
	else if (addr < 0x2000 && !m->rom_disabled) {
		z80ex_w_states(cpu, 1);
		return m->rom[addr];
	}
	else {
		return m->ram[addr];
	}
}

void memory_write(Z80EX_CONTEXT* cpu, Z80EX_WORD addr, Z80EX_BYTE value, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) {
		m->vram_address = addr & 0x1FFF;
		m->vram[m->vram_address] = value;
	}
	else if (addr >= 0x8000) {
		// Unused, but has a wait state.
		z80ex_w_states(cpu, 1);
	}
	else {
		// Writes always go to the RAM, even when the ROM is enabled.
		m->ram[addr] = value;
	}
}

// The I/O decoder selects one of 8 devices using address lines A2 to A4.
int port_device(Z80EX_WORD port)
{
	return (port >> 2) & 7;
}

// The controllers are latched and shifted by the device select signals, which
// do not distinguish between reads and writes.
void controller_select(Machine* m, int device)
{
	for (int i = 0; i < 2; i++) {
		if (device == 0)
			m->controller_shift[i] = ~m->controller_buttons[i];
		if (device == 1)
			m->controller_shift[i] = (m->controller_shift[i] << 1) | 1;
	}
}

Z80EX_BYTE port_read(Z80EX_CONTEXT* cpu, Z80EX_WORD port, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);
	int device = port_device(port);

	// No device drives the data bus, except for the controller data port.
	u8 value = 0xFF;
	if (device == 1)
		value = (m->controller_shift[0] >> 7) | ((m->controller_shift[1] >> 7) << 1);

	// The controllers shift at the end of the read.
	controller_select(m, device);

	return value;
}

void port_write(Z80EX_CONTEXT* cpu, Z80EX_WORD port, Z80EX_BYTE value, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);
	int device = port_device(port);

	// All I/O writes have an extra wait state.
	z80ex_w_states(cpu, 1);

	controller_select(m, device);

	switch (device) {
	case 2: // Control register (audio is not emulated).
	case 3: // Timer (audio is not emulated).
		break;
	case 6:
		printf("DEBUG: value=%02X frame_cycle=%llu\n", value, (unsigned long long)m->frame_cycle);
		break;
	case 7:
		m->rom_disabled = 1;
		break;
	}
}

Z80EX_BYTE interrupt_read(Z80EX_CONTEXT* cpu, void* user_data)
{
	return 0;
}

// Identifies the layout of the save state file.
char const STATE_HEADER[8] = "Z80SBC2";

void save_state(Machine* m, char const* path)
{
	FILE* file = fopen(path, "wb");
	if (!file) {
		printf("cannot write %s\n", path);
		return;
	}

	fwrite(STATE_HEADER, 1, sizeof(STATE_HEADER), file);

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
	WRITE_REGISTER(regPC);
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
	fwrite(&m->rom_disabled, sizeof(u8), 1, file);
	fwrite(m->controller_shift, sizeof(u8), 2, file);

	fclose(file);
}

void load_state(Machine* m, char const* path)
{
	FILE* file = fopen(path, "rb");
	if (!file) {
		printf("cannot open %s\n", path);
		return;
	}

	char header[sizeof(STATE_HEADER)] = {};
	fread(header, 1, sizeof(header), file);
	if (memcmp(header, STATE_HEADER, sizeof(header)) != 0) {
		printf("%s was saved by an incompatible version\n", path);
		fclose(file);
		return;
	}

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
	fread(&m->rom_disabled, sizeof(u8), 1, file);
	fread(m->controller_shift, sizeof(u8), 2, file);

	fclose(file);
}

int main()
{
	FILE* file = fopen("../software/image.bin", "rb");
	if (!file) {
		printf("cannot open image.bin\n");
		return -1;
	}

	auto m = new Machine();
	assert(m);

	fread(m->rom, 1, sizeof(m->rom), file);
	fclose(file);

	m->cpu = z80ex_create(
		memory_read, m,
		memory_write, m,
		port_read, m,
		port_write, m,
		interrupt_read, m);
	assert(m->cpu);

	SDL_SetMainReady();

	SDL_Window* window = SDL_CreateWindow(
		"Z80 SBC Emulator",
		SDL_WINDOWPOS_UNDEFINED,
		SDL_WINDOWPOS_UNDEFINED,
		1024, 1024,
		SDL_WINDOW_SHOWN);
	assert(window);

	SDL_Surface* surface = SDL_GetWindowSurface(window);
	assert(surface);

	// Accumulates cycles.
	u64 initial_ticks = SDL_GetTicks64();
	u64 current_frame = 0;

	bool stepping = false;
	bool running = true;

	bool exit = false;
	while (!exit) {
		SDL_Event event;
		while (SDL_PollEvent(&event)) {
			if (event.type == SDL_QUIT) {
				exit = true;
				break;
			}

			if (event.type == SDL_KEYDOWN) {
				if (event.key.keysym.scancode == SDL_SCANCODE_F1)
					save_state(m, "state.dat");
				if (event.key.keysym.scancode == SDL_SCANCODE_F2)
					load_state(m, "state.dat");

				if (event.key.keysym.scancode == SDL_SCANCODE_F9) {
					stepping = true;
					running = true;
				}
				if (event.key.keysym.scancode == SDL_SCANCODE_F10) {
					stepping = false;
					running = true;
				}
			}
		}

		const u8* keys = SDL_GetKeyboardState(nullptr);
		m->controller_buttons[0]
			= (keys[SDL_SCANCODE_LEFT]   << 0)
			| (keys[SDL_SCANCODE_RIGHT]  << 1)
			| (keys[SDL_SCANCODE_UP]     << 2)
			| (keys[SDL_SCANCODE_DOWN]   << 3)
			| (keys[SDL_SCANCODE_SPACE]  << 4)
			| (keys[SDL_SCANCODE_RETURN] << 5);

		i64 const VIDEO_CYCLES = 256 * 512;
		i64 const FRAME_CYCLES = 312 * 512;

		if (running) {
			// Run for one frame.
			bool nmi_accepted = false;
			while (m->frame_cycle < FRAME_CYCLES) {
				// Execute one opcode.
				m->frame_cycle += z80ex_step(m->cpu);

				// Entering vertical blank, assert NMI.
				if (m->frame_cycle >= VIDEO_CYCLES && !nmi_accepted) {
					i64 nmi_cycles = z80ex_nmi(m->cpu);
					m->frame_cycle += nmi_cycles;
					nmi_accepted = nmi_cycles > 0;
				}
			}
			m->frame_cycle -= FRAME_CYCLES;
		}

		if (stepping) running = false;

		// Copy VRAM contents onto the window surface.
		SDL_LockSurface(surface);
		u32* pixels = (u32*)surface->pixels;
		for (i32 y = 0; y < 1024; y++) {
			for (i32 x = 0; x < 32; x++) {
				i32 vram_offset = (y >> 2) * 32 + x;
				i32 vram_address = (m->vram_address + vram_offset) & 0x1FFF;
				u8 vram_byte = m->vram[vram_address];
				for (i32 b = 0; b < 8; b++) {
					u32 color = ((vram_byte >> b) & 1) ? 0xFFFFFFFF : 0x00000000;
					*pixels++ = color;
					*pixels++ = color;
					*pixels++ = color;
					*pixels++ = color;
				}
			}
		}
		SDL_UnlockSurface(surface);
		SDL_UpdateWindowSurface(window);

		current_frame += 1;

		u64 target_ticks = initial_ticks + u64((current_frame * 1000) / 50.080128);
		while (SDL_GetTicks64() < target_ticks);
	}

	return 0;
}