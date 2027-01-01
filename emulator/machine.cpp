#include "machine.h"

#include <cstring>

// Cycle within the frame at which a pixel leaves the shift register.
static i64 pixel_cycle(i32 position)
{
	return (position / 256) * LINE_CYCLES + FETCH_CYCLE + position % 256;
}

static void put_pixel(Machine* m)
{
	i32 position = m->scan_position++;
	u8* byte = &m->screen[position / 8];
	if (position % 8 == 0) *byte = 0;
	if (position == 0) m->statistics.scan_address = m->vram_address;
	// Bit 0 is the leftmost pixel.
	*byte |= (m->pixel_shift & 1) << (position % 8);
}

// Scan out the picture up to the given point within the frame, while the CPU
// does not use the VRAM.
static void video_run(Machine* m, i64 cycle)
{
	while (m->scan_position < SCREEN_PIXELS) {
		i64 start = pixel_cycle(m->scan_position);
		if (start >= cycle)
			break;

		i32 slot = m->scan_position % 8;
		if (slot == 0 && start + 8 <= cycle) {
			// Nothing disturbs this byte.
			if (m->scan_position == 0) m->statistics.scan_address = m->vram_address;
			m->screen[m->scan_position / 8] = m->vram[m->vram_address];
			m->vram_address = (m->vram_address + 1) & 0x1FFF;
			m->pixel_shift = 0;
			m->scan_position += 8;
			continue;
		}

		// The shift register loads a byte on the first cycle, and the address
		// counter advances on the second.
		if (slot == 0)
			m->pixel_shift = m->vram[m->vram_address];
		else
			m->pixel_shift >>= 1;
		if (slot == 1)
			m->vram_address = (m->vram_address + 1) & 0x1FFF;
		put_pixel(m);
	}
}

// Current cycle within the frame, in the middle of an instruction.
static i64 current_cycle(Machine* m)
{
	return m->frame_cycle + z80ex_op_tstate(m->cpu);
}

// Every access by the CPU loads the address counter of the VRAM, and the
// picture continues from there.  The VRAM is selected on two clock edges, the
// first of them one cycle after the start of the access.  On these edges, the
// picture does not load its next byte or advance the address.  A read also
// loads the shift register, so the byte appears in the picture.
static void vram_select(Machine* m, Z80EX_WORD addr, bool read)
{
	i64 first = current_cycle(m) + 1;
	video_run(m, first);
	// The 8K VRAM appears twice.
	m->vram_address = addr & 0x1FFF;

	bool visible = false;
	for (i64 cycle = first; cycle < first + 2; cycle++) {
		if (m->scan_position >= SCREEN_PIXELS || pixel_cycle(m->scan_position) != cycle)
			continue;
		visible = true;
		if (read)
			m->pixel_shift = m->vram[m->vram_address];
		else if (m->scan_position % 256 == 0)
			m->pixel_shift = 0;	// It is cleared between the lines.
		else
			m->pixel_shift >>= 1;
		put_pixel(m);
	}

	m->statistics.vram_accesses++;
	if (visible) m->statistics.glitches++;
}

// The ROM is slow, so every access to it has a wait state.
static bool is_rom(Machine* m, Z80EX_WORD addr)
{
	return (addr >= 0x8000 && addr < 0xC000) || (addr < 0x4000 && !m->rom_off);
}

static Z80EX_BYTE memory_read(Z80EX_CONTEXT* cpu, Z80EX_WORD addr, int m1_state, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) {
		vram_select(m, addr, true);
		return m->vram[m->vram_address];
	}
	else if (addr >= 0x8000) {
		// The upper half of the ROM is always visible.
		z80ex_w_states(cpu, 1);
		m->statistics.upper_rom_reads++;
		if (!m->rom_has_upper_half)
			m->statistics.bad_accesses++;
		return m->rom[addr - 0x4000];
	}
	else if (addr < 0x4000 && !m->rom_off) {
		z80ex_w_states(cpu, 1);
		return m->rom[addr];
	}
	else {
		return m->ram[addr];
	}
}

static void memory_write(Z80EX_CONTEXT* cpu, Z80EX_WORD addr, Z80EX_BYTE value, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);

	if (addr >= 0xC000) {
		vram_select(m, addr, false);
		m->vram[m->vram_address] = value;
	}
	else if (addr >= 0x8000) {
		// Writes to the upper half of the ROM do nothing.
		z80ex_w_states(cpu, 1);
		m->statistics.bad_accesses++;
	}
	else {
		// Writes always go to the RAM, even when the ROM is enabled.  The
		// wait state of the ROM applies to them as well.
		if (addr < 0x4000 && !m->rom_off)
			z80ex_w_states(cpu, 1);
		if (m->rom_off && addr < m->statistics.code_limit) {
			m->statistics.code_writes++;
			m->statistics.code_write_pc = z80ex_get_reg(cpu, regPC);
		}
		m->ram[addr] = value;
	}
}

// The I/O decoder selects one of 8 devices using address lines A2 to A4.
static int port_device(Z80EX_WORD port)
{
	return (port >> 2) & 7;
}

// The controllers are latched and shifted by the device select signals, which
// do not distinguish between reads and writes.
static void controller_select(Machine* m, int device)
{
	for (int i = 0; i < 2; i++) {
		if (device == 0)
			m->controller_shift[i] = ~m->controller_buttons[i];
		if (device == 1)
			m->controller_shift[i] = (m->controller_shift[i] << 1) | 1;
	}
}

static void timer_write(Machine* m, int address, u8 value)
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
			m->statistics.bad_timer_modes |= 1 << mode;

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

static void timer_clock(TimerCounter* c, bool gate)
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
static void audio_run(Machine* m, i64 cycle)
{
	// Each voice adds 0.385 V to the output of the mixer, whose resistors form
	// a low-pass filter at 9.4 kHz together with the 22 nF capacitor.  The 10 uF
	// capacitor and a line input of 10 kOhm remove the DC offset.
	float const VOICE_VOLTAGE = 0.385f;
	float const FILTER_FACTOR = 0.0291f;
	float const OFFSET_FACTOR = 5.0e-6f;

	if (!m->audio_enabled) {
		i64 clocks = (cycle - m->audio_cycle) / TIMER_CLOCK_CYCLES;
		if (clocks > 0) m->audio_cycle += clocks * TIMER_CLOCK_CYCLES;
		return;
	}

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
static void audio_reset(Machine* m)
{
	for (int i = 0; i < 3; i++)
		m->timer[i].output = 1;
	m->audio_filter = 3 * 0.385f;
	m->audio_offset = 3 * 0.385f;
	m->audio_sample_rate = AUDIO_FREQUENCY;
}

static Z80EX_BYTE port_read(Z80EX_CONTEXT* cpu, Z80EX_WORD port, void* user_data)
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

static void port_write(Z80EX_CONTEXT* cpu, Z80EX_WORD port, Z80EX_BYTE value, void* user_data)
{
	auto m = static_cast<Machine*>(user_data);
	int device = port_device(port);

	// All I/O writes have an extra wait state.
	z80ex_w_states(cpu, 1);

	controller_select(m, device);

	switch (device) {
	case 2:
		audio_run(m, current_cycle(m));
		m->control_register = value;
		break;
	case 3:
		audio_run(m, current_cycle(m));
		timer_write(m, port & 3, value);
		break;
	case 6:
		if (m->statistics.debug_count < 256) {
			int i = m->statistics.debug_count++;
			m->statistics.debug_values[i] = value;
			m->statistics.debug_cycles[i] = (i32)m->frame_cycle;
		}
		break;
	case 7:
		m->rom_off = 1;
		break;
	}
}

static Z80EX_BYTE interrupt_read(Z80EX_CONTEXT* cpu, void* user_data)
{
	// No device drives the data bus, and /INT is not connected.
	return 0xFF;
}

Machine* machine_new(u8 const* rom, size_t size, u32 seed)
{
	auto m = new Machine();

	// This sequence must stay the same, so that the tests can be repeated.
	u32 random = seed * 2654435761u + 12345;
	auto garbage = [&] {
		random = random * 1664525u + 1013904223u;
		return (u8)(random >> 24);
	};
	for (auto& byte : m->ram) byte = garbage();
	for (auto& byte : m->vram) byte = garbage();
	m->frame_cycle = (i32)(seed * 7919) % (200 * LINE_CYCLES);

	// The part of the ROM that is not in the image is erased.  A chip smaller
	// than 32K is not connected to the highest address lines, so its contents
	// repeat.
	if (size > sizeof(m->rom)) size = sizeof(m->rom);
	memset(m->rom, 0xFF, sizeof(m->rom));
	memcpy(m->rom, rom, size);
	size_t chip = size <= 0x2000 ? 0x2000 : size <= 0x4000 ? 0x4000 : 0x8000;
	for (; chip < sizeof(m->rom); chip *= 2)
		memcpy(m->rom + chip, m->rom, chip);
	m->rom_has_upper_half = size > 0x4000;

	// Nothing is scanned out until the first vertical blank.
	m->scan_position = SCREEN_PIXELS;
	m->statistics.scan_address = -1;

	audio_reset(m);

	m->cpu = z80ex_create(
		memory_read, m,
		memory_write, m,
		port_read, m,
		port_write, m,
		interrupt_read, m);

	return m;
}

void machine_delete(Machine* m)
{
	z80ex_destroy(m->cpu);
	delete m;
}

void machine_reset(Machine* m)
{
	z80ex_reset(m->cpu);
	m->rom_off = 0;

	// The memories, the control register and the timer are not connected to the
	// reset signal.  It clears the upper bits of the line counter, so the frame
	// starts again in one of the first 8 lines.
	audio_run(m, m->frame_cycle);
	i64 cycle = m->frame_cycle % (8 * LINE_CYCLES);
	m->audio_cycle -= m->frame_cycle - cycle;
	m->frame_cycle = cycle;
	m->scan_position = 0;
}

void machine_run_frame(Machine* m)
{
	auto s = &m->statistics;
	s->halted_cycles = 0;
	s->vram_accesses = 0;
	s->glitches = 0;
	s->debug_count = 0;
	s->lowest_sp = 0xFFFF;
	m->audio_sample_count = 0;

	// Right after power-up, the vertical blank has not started yet.
	bool nmi = m->frame_cycle >= NMI_CYCLE;
	i64 end = nmi ? FRAME_CYCLES + NMI_CYCLE : NMI_CYCLE;

	while (m->frame_cycle < end) {
		// The CPU does not accept the NMI between some instructions.
		if (nmi) {
			int pc = z80ex_get_reg(m->cpu, regPC);
			int cycles = z80ex_nmi(m->cpu);
			if (cycles) {
				s->nmi_pc = pc;
				// The CPU first fetches an opcode that it ignores.  The library
				// leaves out the wait state of this fetch.
				m->frame_cycle += cycles + is_rom(m, pc);
				nmi = false;
			}
		}

		// Execute one opcode.
		int pc = s->profile_enabled ? z80ex_get_reg(m->cpu, regPC) : 0;
		bool halted = z80ex_doing_halt(m->cpu);
		int cycles = z80ex_step(m->cpu);
		m->frame_cycle += cycles;
		if (s->profile_enabled) s->profile[pc] += cycles;
		if (halted) s->halted_cycles += cycles;

		int sp = z80ex_get_reg(m->cpu, regSP);
		if (sp < s->lowest_sp && sp > 0x4000) s->lowest_sp = sp;

		// The picture starts again from the top.
		if (end > FRAME_CYCLES && m->frame_cycle >= FRAME_CYCLES) {
			audio_run(m, m->frame_cycle);
			m->frame_cycle -= FRAME_CYCLES;
			m->audio_cycle -= FRAME_CYCLES;
			end -= FRAME_CYCLES;
			m->scan_position = 0;
		}
	}

	// The last line of the picture is complete.
	video_run(m, m->frame_cycle + LINE_CYCLES);
	audio_run(m, m->frame_cycle);
}
