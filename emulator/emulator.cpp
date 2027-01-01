#define _CRT_SECURE_NO_WARNINGS
#define SDL_MAIN_HANDLED

#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <SDL.h>
#include "machine.h"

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
char const STATE_HEADER[8] = "Z80SBC3";

void save_state(Machine* m, char const* path)
{
	FILE* file = fopen(path, "wb");
	if (!file) {
		printf("cannot write %s\n", path);
		return;
	}

	// The library stops between the prefix of an instruction and the rest of it,
	// which the registers do not show.  Finish the instruction first.
	while (!z80ex_nmi_possible(m->cpu))
		m->frame_cycle += z80ex_step(m->cpu);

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

	// Older versions saved the state at the top of the picture, instead of the
	// start of the vertical blank.
	m->scan_position = m->frame_cycle >= NMI_CYCLE ? sizeof(m->screen) : 0;

	fclose(file);
}

// Create a machine with the contents of the ROM from a file.
Machine* load_machine(char const* path, u32 seed)
{
	FILE* file = fopen(path, "rb");
	if (!file) {
		printf("cannot open %s\n", path);
		return nullptr;
	}

	static u8 image[32768];
	size_t size = fread(image, 1, sizeof(image), file);
	if (fgetc(file) != EOF)
		printf("%s is larger than the 32K ROM, ignoring the rest\n", path);
	fclose(file);

	return machine_new(image, size, seed);
}

// Print what the program did during the frame that is useful for debugging it.
void print_messages(Machine* m, u64 frame)
{
	// Each of these is printed only once.
	static bool glitches, bad_accesses;
	static u8 bad_timer_modes;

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

int main(int argc, char** argv)
{
	// The ROM image may be given on the command line.
	char const* path = argc > 1 ? argv[1] : "../software/image.bin";

	// The memories contain different garbage every time, as on the hardware.  To
	// repeat a run, give its number as the second argument.
	u32 seed = argc > 2 ? strtoul(argv[2], nullptr, 10) : (u32)time(nullptr) % 1000000;
	printf("power-up state %u\n", seed);

	auto m = load_machine(path, seed);
	if (!m)
		return -1;
	m->audio_enabled = 1;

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
			machine_run_frame(m);
			print_messages(m, current_frame);

			// Do not play the short bursts of sound from single frames.
			if (audio_device && !stepping)
				audio_play(m, audio_device);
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