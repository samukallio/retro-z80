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

i64 const VIDEO_CYCLES = 256 * 512;
i64 const FRAME_CYCLES = 312 * 512;

// The first byte of a scanline is read from the VRAM at this cycle of the line,
// and the following ones every 8 cycles.
i64 const LINE_CYCLES = 512;
i64 const FETCH_CYCLE = 0xB0;

// The timer is clocked by the pixel counter, at a quarter of the CPU clock.
i64 const TIMER_CLOCK_CYCLES = 4;
u32 const TIMER_FREQUENCY = 2000000;

u32 const AUDIO_FREQUENCY = 48000;
u32 const AUDIO_FRAME_SAMPLES = 960;

// One of the three counters of the 82C54 timer.
struct TimerCounter
{
	u8 mode;
	// Which bytes of the count are written: 1 = low, 2 = high, 3 = low, then high.
	u8 access;
	u8 bcd;
	// Set when the low byte has been written, and the high byte comes next.
	u8 high_byte_next;
	u8 low_byte;
	// Set once a count has been written after the control word.
	u8 count_valid;
	// Set when the counter starts from the beginning on the next clock.
	u8 restart;
	u8 output;
	// Number of timer clocks per output cycle.
	u32 count;
	// Number of timer clocks until the output changes.
	u32 remaining;
};

struct Machine
{
	u64 frame_cycle;
	Z80EX_CONTEXT* cpu;
	u8 ram[32768];
	u8 rom[8192];
	u8 vram[8192];
	u16 vram_address;
	// The picture as it is sent to the TV, and the number of bytes that have
	// been scanned out in the current frame.
	u8 screen[8192];
	i32 scan_position;
	// Set once the program has switched from ROM to RAM.
	u8 rom_disabled;
	// Buttons currently held down on each controller (1 = pressed).
	u8 controller_buttons[2];
	// Shift registers inside the controllers (0 = pressed).
	u8 controller_shift[2];
	// Bits 0 to 2 turn the audio voices on.
	u8 control_register;
	TimerCounter timer[3];
	// Point within the frame up to which the audio has been generated.
	i64 audio_cycle;
	// Voltages across the capacitors of the audio mixer.
	float audio_filter;
	float audio_offset;
	// Generated audio samples for the current frame.
	u32 audio_sample_rate;
	u32 audio_sample_phase;
	u32 audio_sample_clocks;
	float audio_sample_sum;
	u32 audio_sample_count;
	float audio_samples[2 * AUDIO_FRAME_SAMPLES];
};

// Scan out the picture up to the given point within the frame.
void video_run(Machine* m, i64 cycle)
{
	while (m->scan_position < 8192) {
		i32 line = m->scan_position / 32;
		i32 column = m->scan_position % 32;
		if (line * LINE_CYCLES + FETCH_CYCLE + 8 * column >= cycle)
			break;
		m->screen[m->scan_position++] = m->vram[m->vram_address];
		m->vram_address = (m->vram_address + 1) & 0x1FFF;
	}
}

// Every access by the CPU loads the address counter of the VRAM, and the
// picture continues from there.
void vram_select(Machine* m, Z80EX_WORD addr)
{
	video_run(m, m->frame_cycle + z80ex_op_tstate(m->cpu));
	// The 8K VRAM appears twice.
	m->vram_address = addr & 0x1FFF;
}

Z80EX_BYTE memory_read(Z80EX_CONTEXT* cpu, Z80EX_WORD addr, int m1_state, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) {
		vram_select(m, addr);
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
		vram_select(m, addr);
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

void timer_write(Machine* m, int address, u8 value)
{
	if (address == 3) {
		int index = value >> 6;
		int access = (value >> 4) & 3;

		// Read-back and latch commands only matter for reading the timer,
		// which is not possible on this machine.
		if (index == 3 || access == 0)
			return;

		int mode = (value >> 1) & 7;
		// Modes 6 and 7 are the same as modes 2 and 3.
		if (mode >= 6) mode -= 4;
		if (mode != 2 && mode != 3)
			printf("timer mode %d is not emulated (counter %d)\n", mode, index);

		auto c = &m->timer[index];
		c->mode = mode;
		c->access = access;
		c->bcd = value & 1;
		c->high_byte_next = 0;
		c->count_valid = 0;
		c->output = mode != 0;
		return;
	}

	auto c = &m->timer[address];
	u32 count = 0;
	switch (c->access) {
	case 0:
		// The control word has not been written yet.
		return;
	case 1:
		count = value;
		break;
	case 2:
		count = value << 8;
		break;
	case 3:
		c->high_byte_next = !c->high_byte_next;
		if (c->high_byte_next) {
			c->low_byte = value;
			return;
		}
		count = (value << 8) | c->low_byte;
		break;
	}

	if (c->bcd) {
		count = (count >> 12) * 1000
			+ ((count >> 8) & 15) * 100
			+ ((count >> 4) & 15) * 10
			+ (count & 15);
	}

	// Zero stands for the largest possible count.
	if (count == 0)
		count = c->bcd ? 10000 : 65536;

	// The first count starts the counter.  After that, a new count is taken
	// into use when the output changes.
	c->count = count;
	if (!c->count_valid) {
		c->count_valid = 1;
		c->restart = 1;
	}
}

void timer_clock(TimerCounter* c, bool gate)
{
	if (c->mode != 2 && c->mode != 3)
		return;

	if (!gate) {
		c->output = 1;
		c->restart = 1;
		return;
	}

	if (!c->count_valid)
		return;

	if (c->restart) {
		c->restart = 0;
		c->output = 1;
	}
	else {
		c->remaining -= 1;
		if (c->remaining > 0)
			return;
		c->output = !c->output;
	}

	// Mode 2 is low for the last clock, and mode 3 for half of the clocks.
	u32 low = (c->mode == 2) ? 1 : c->count / 2;
	c->remaining = c->output ? c->count - low : low;
	// A count of 1 is not allowed.
	if (c->remaining == 0) c->remaining = 1;
}

// Run the timer and the audio mixer up to the given point within the frame.
void audio_run(Machine* m, i64 cycle)
{
	// Each voice adds 0.385 V to the output of the mixer, whose resistors form
	// a low-pass filter at 9.4 kHz together with the 22 nF capacitor.  The 10 uF
	// capacitor and a line input of 10 kOhm remove the DC offset.
	float const VOICE_VOLTAGE = 0.385f;
	float const FILTER_FACTOR = 0.0291f;
	float const OFFSET_FACTOR = 5.0e-6f;

	while (m->audio_cycle + TIMER_CLOCK_CYCLES <= cycle) {
		m->audio_cycle += TIMER_CLOCK_CYCLES;

		float voltage = 0.0f;
		for (int i = 0; i < 3; i++) {
			timer_clock(&m->timer[i], (m->control_register >> i) & 1);
			if (m->timer[i].output) voltage += VOICE_VOLTAGE;
		}

		m->audio_filter += (voltage - m->audio_filter) * FILTER_FACTOR;
		m->audio_offset += (m->audio_filter - m->audio_offset) * OFFSET_FACTOR;

		// Each sample is the average over its duration.
		m->audio_sample_sum += m->audio_filter - m->audio_offset;
		m->audio_sample_clocks += 1;
		m->audio_sample_phase += m->audio_sample_rate;
		if (m->audio_sample_phase >= TIMER_FREQUENCY) {
			m->audio_sample_phase -= TIMER_FREQUENCY;
			if (m->audio_sample_count < 2 * AUDIO_FRAME_SAMPLES) {
				// Leave room for all voices starting at the same time.
				float sample = m->audio_sample_sum / m->audio_sample_clocks;
				m->audio_samples[m->audio_sample_count++] = 0.6f * sample;
			}
			m->audio_sample_sum = 0.0f;
			m->audio_sample_clocks = 0;
		}
	}
}

// Put the mixer into its resting state, so that starting it makes no sound.
void audio_reset(Machine* m)
{
	for (int i = 0; i < 3; i++)
		m->timer[i].output = 1;
	m->audio_filter = 3 * 0.385f;
	m->audio_offset = 3 * 0.385f;
	m->audio_sample_rate = AUDIO_FREQUENCY;
}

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
	case 2:
		audio_run(m, m->frame_cycle + z80ex_op_tstate(cpu));
		m->control_register = value;
		break;
	case 3:
		audio_run(m, m->frame_cycle + z80ex_op_tstate(cpu));
		timer_write(m, port & 3, value);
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
char const STATE_HEADER[8] = "Z80SBC3";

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
	fwrite(&m->control_register, sizeof(u8), 1, file);
	fwrite(m->timer, sizeof(TimerCounter), 3, file);
	fwrite(&m->audio_cycle, sizeof(i64), 1, file);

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
	fread(&m->control_register, sizeof(u8), 1, file);
	fread(m->timer, sizeof(TimerCounter), 3, file);
	fread(&m->audio_cycle, sizeof(i64), 1, file);

	fclose(file);
}

int main(int argc, char** argv)
{
	// The ROM image may be given on the command line.
	char const* path = argc > 1 ? argv[1] : "../software/image.bin";
	FILE* file = fopen(path, "rb");
	if (!file) {
		printf("cannot open %s\n", path);
		return -1;
	}

	auto m = new Machine();
	assert(m);
	audio_reset(m);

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

	SDL_AudioSpec audio_spec = {};
	audio_spec.freq = AUDIO_FREQUENCY;
	audio_spec.format = AUDIO_F32SYS;
	audio_spec.channels = 1;
	audio_spec.samples = 512;
	SDL_AudioDeviceID audio_device = 0;
	if (SDL_InitSubSystem(SDL_INIT_AUDIO) == 0)
		audio_device = SDL_OpenAudioDevice(nullptr, 0, &audio_spec, nullptr, 0);
	if (audio_device)
		SDL_PauseAudioDevice(audio_device, 0);
	else
		printf("cannot open audio device, running without sound: %s\n", SDL_GetError());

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
			video_run(m, FRAME_CYCLES);
			audio_run(m, m->frame_cycle);
			m->scan_position = 0;
			m->frame_cycle -= FRAME_CYCLES;
			m->audio_cycle -= FRAME_CYCLES;

			// Do not play the short bursts of sound from single frames.
			if (audio_device && !stepping)
				audio_play(m, audio_device);
			m->audio_sample_count = 0;
		}

		if (stepping) running = false;

		// Copy the picture onto the window surface.
		SDL_LockSurface(surface);
		u32* pixels = (u32*)surface->pixels;
		for (i32 y = 0; y < 1024; y++) {
			for (i32 x = 0; x < 32; x++) {
				u8 screen_byte = m->screen[(y >> 2) * 32 + x];
				for (i32 b = 0; b < 8; b++) {
					u32 color = ((screen_byte >> b) & 1) ? 0xFFFFFFFF : 0x00000000;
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