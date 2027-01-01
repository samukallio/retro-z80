// Model of the Retro-Z80 hardware, without a window, sound device or keyboard.
//
// It is shared by the emulator in this directory and by the automated tests of
// the games, in ../software/library/tools.  There is no global state, so a
// program may create several machines.

#pragma once

#include <cstddef>
#include <cstdint>
#include <z80ex.h>

using u8 = std::uint8_t;
using u16 = std::uint16_t;
using u32 = std::uint32_t;
using i32 = std::int32_t;
using i64 = std::int64_t;
using u64 = std::uint64_t;

i64 const LINE_CYCLES = 512;
i64 const FRAME_CYCLES = 312 * LINE_CYCLES;

// The first byte of a scanline is loaded from the VRAM at this cycle of the line,
// and the following ones every 8 cycles.  /SCAN goes low at H=$0A8, which is also
// the first slot for reading, and the byte is loaded at the end of that cycle.
// This is 3 less than H, because the cycles are counted from the NMI: the CPU
// starts to handle it 3 cycles after /VBLANK falls, at the earliest.
i64 const FETCH_CYCLE = 0xA6;

i32 const SCREEN_PIXELS = 256 * 256;

// /VBLANK causes the NMI.  It falls when bit 3 of the pixel counter rises at the
// end of line 255.
i64 const NMI_CYCLE = 256 * LINE_CYCLES - 8;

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

// Counters for finding mistakes in a program.
struct MachineStatistics
{
	// These cover the last frame.

	// Cycles spent waiting in a HALT instruction.
	i32 halted_cycles;
	i32 vram_accesses;
	// VRAM accesses that disturb the visible picture.
	i32 glitches;
	// Address in the VRAM, from 0, where the scan-out of the picture started, or
	// -1 before the first one.
	i32 scan_address;
	// Program counter when the NMI was accepted.
	i32 nmi_pc;
	// The lowest stack pointer above $4000.
	i32 lowest_sp;
	// Values written to the debug port, and when.
	i32 debug_count;
	u8 debug_values[256];
	i32 debug_cycles[256];

	// These add up since power-up.

	// Reads of the upper half of the ROM.
	i32 upper_rom_reads;
	// Writes to the upper half of the ROM, and also reads if the ROM image has
	// nothing of its own there.
	i32 bad_accesses;
	// Writes to the RAM below the limit, after the ROM has been switched off.
	i32 code_limit;
	i32 code_writes;
	i32 code_write_pc;
	// Bit N is set if a counter of the timer was set to mode N, which is not
	// emulated.
	u8 bad_timer_modes;

	// If enabled, the cycles spent at each address.
	u8 profile_enabled;
	u32 profile[65536];
};

struct Machine
{
	Z80EX_CONTEXT* cpu;
	// Cycle within the frame.
	i64 frame_cycle;
	u8 ram[32768];
	// The contents repeat if the chip is smaller than 32K.
	u8 rom[32768];
	u8 vram[8192];
	// Set if the ROM image has its own data in the upper half of the ROM.
	u8 rom_has_upper_half;
	// Set once the program has switched from ROM to RAM.
	u8 rom_off;
	// The address counter of the VRAM.
	u16 vram_address;
	// The picture as it is sent to the TV, and the number of pixels that have
	// been scanned out in the current frame.
	u8 screen[8192];
	i32 scan_position;
	// The shift register that turns the bytes into pixels.
	u8 pixel_shift;
	// Buttons currently held down on each controller (1 = pressed): left, right,
	// up, down, A, B, start, select.
	u8 controller_buttons[2];
	// Shift registers inside the controllers (0 = pressed).
	u8 controller_shift[2];
	// Bits 0 to 2 turn the audio voices on.
	u8 control_register;
	TimerCounter timer[3];

	// The sound is only generated if this is set, because it takes time.
	u8 audio_enabled;
	// Point within the frame up to which the audio has been generated.
	i64 audio_cycle;
	// Voltages across the capacitors of the audio mixer.
	float audio_filter;
	float audio_offset;
	// Audio samples of the last frame.
	u32 audio_sample_rate;
	u32 audio_sample_phase;
	u32 audio_sample_clocks;
	float audio_sample_sum;
	u32 audio_sample_count;
	float audio_samples[2 * AUDIO_FRAME_SAMPLES];

	MachineStatistics statistics;
};

// Create a machine with the given ROM image, of up to 32K.  As on the hardware,
// the memories contain garbage after power-up.  The garbage, and the point within
// the frame where the program starts, depend only on the seed.
Machine* machine_new(u8 const* rom, size_t size, u32 seed);
void machine_delete(Machine* m);

// Press the reset button.
void machine_reset(Machine* m);

// Run from the start of one vertical blank to the start of the next.
void machine_run_frame(Machine* m);
