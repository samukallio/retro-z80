// Headless, scanline-accurate model of the Retro-Z80 for automated testing.
//
// Unlike the SDL emulator, this one follows the video circuit byte by byte: the
// VRAM address counter is loaded by every CPU access and advances after each
// byte that is scanned out.  This makes raster effects visible, and also shows
// the glitches caused by touching the VRAM while the picture is being drawn.
//
// There are two memory maps, see machine_map.  I/O, RAM at $0000-$7FFF and VRAM at $C000 are
// the same in both:
//
//   Old   $0000-$1FFF   ROM until port $1C is written     $8000-$BFFF   unused
//   New   $0000-$3FFF   lower 16K of the ROM until then   $8000-$BFFF   upper 16K of the ROM
//
// Built as a DLL and used from Python (see machine.py).

#include <cstdint>
#include <cstring>
#include "z80ex.h"

using u8 = uint8_t; using u16 = uint16_t; using i64 = int64_t;

#define API extern "C" __declspec(dllexport)

int const LINE = 512, LINES = 312, FRAME = LINE * LINES;
// First byte of a scanline is fetched at this cycle of the line: /SCAN goes low
// at H=$0A8, and the next fetch slot (H mod 8 = 0) after that is H=$0B0.
int const FETCH = 0xB0;
// /VBLANK falls when bit 3 of the ripple counter rises at the end of line 255.
int const NMI_CYCLE = 256 * LINE - 8;

struct Machine {
	Z80EX_CONTEXT* cpu;
	u8 ram[32768], rom[32768], vram[8192];   // rom: repeated if the chip is smaller
	int new_map, low_rom; // low_rom: size of the ROM at $0000
	u8 rom_off, buttons[2], shift[2], control;
	u16 va;
	i64 cycle;            // cycle within the frame
	int scan;             // next byte to scan out, 0..8191
	u8 screen[8192];      // what the television shows
	// audio
	u8 mode[3], lohi[3], lo[3], out[3], valid[3];
	int count[3], left[3];
	i64 acycle; int aphase; float filt; int nsamp; float samp[2048];
	// statistics of the last frame
	int halted;           // cycles spent in HALT
	int glitches;         // VRAM accesses that disturb the visible picture
	int nmi_pc;
	int vram_accesses;
	u8 watch_debug[256]; int ndebug;
	int bad_access;       // old map: accesses to the unused segment, new map: writes to the upper ROM
	int upper_reads;      // new map: reads of the upper ROM
	int code_writes;      // writes below the limit
	int code_limit; int code_write_pc;
	int pchist_on; unsigned pchist[65536];
	int min_sp;
};

static void video_run(Machine* m, i64 cycle) {
	while (m->scan < 8192) {
		i64 t = (i64)(m->scan >> 5) * LINE + FETCH + 8 * (m->scan & 31);
		if (t >= cycle) break;
		m->screen[m->scan++] = m->vram[m->va];
		m->va = (m->va + 1) & 0x1FFF;
	}
}

static i64 now(Machine* m) { return m->cycle + z80ex_op_tstate(m->cpu); }

static void vram_access(Machine* m, u16 addr) {
	i64 t = now(m);
	video_run(m, t);
	m->va = addr & 0x1FFF;
	m->vram_accesses++;
	i64 line = t / LINE, h = t % LINE;
	if (line < 256 && h >= FETCH - 4 && h < FETCH + 256) m->glitches++;
}

static Z80EX_BYTE mread(Z80EX_CONTEXT* c, Z80EX_WORD a, int, void* u) {
	auto m = (Machine*)u;
	if (a >= 0xC000) { vram_access(m, a); return m->vram[a & 0x1FFF]; }
	if (a >= 0x8000) {
		z80ex_w_states(c, 1);
		if (m->new_map) { m->upper_reads++; return m->rom[a & 0x3FFF | 0x4000]; }
		m->bad_access++; return 0xFF;
	}
	if (a < m->low_rom && !m->rom_off) { z80ex_w_states(c, 1); return m->rom[a]; }
	return m->ram[a];
}
static void mwrite(Z80EX_CONTEXT* c, Z80EX_WORD a, Z80EX_BYTE v, void* u) {
	auto m = (Machine*)u;
	if (a >= 0xC000) { vram_access(m, a); m->vram[a & 0x1FFF] = v; }
	else if (a >= 0x8000) { z80ex_w_states(c, 1); m->bad_access++; }
	else {
		// The hardware also inserts a wait state here while the ROM is on.
		if (a < m->low_rom && !m->rom_off) z80ex_w_states(c, 1);
		if (m->rom_off && a < m->code_limit) { m->code_writes++; m->code_write_pc = z80ex_get_reg(c, regPC); }
		m->ram[a] = v;
	}
}
static void ctl(Machine* m, int dev) {
	for (int i = 0; i < 2; i++) {
		if (dev == 0) m->shift[i] = ~m->buttons[i];
		if (dev == 1) m->shift[i] = (m->shift[i] << 1) | 1;
	}
}
static void audio_run(Machine* m, i64 cycle) {
	while (m->acycle + 4 <= cycle) {
		m->acycle += 4;
		float v = 0;
		for (int i = 0; i < 3; i++) {
			if (!((m->control >> i) & 1)) { m->out[i] = 1; m->left[i] = 0; }
			else if (m->valid[i] && --m->left[i] <= 0) {
				m->out[i] = !m->out[i];
				m->left[i] = m->out[i] ? m->count[i] - m->count[i] / 2 : m->count[i] / 2;
			}
			if (m->out[i]) v += 0.385f;
		}
		m->filt += (v - m->filt) * 0.0291f;
		m->aphase += 44100;
		if (m->aphase >= 2000000) {
			m->aphase -= 2000000;
			if (m->nsamp < 2048) m->samp[m->nsamp++] = m->filt;
		}
	}
}
static Z80EX_BYTE pread(Z80EX_CONTEXT*, Z80EX_WORD p, void* u) {
	auto m = (Machine*)u; int dev = (p >> 2) & 7;
	u8 v = 0xFF;
	if (dev == 1) v = (m->shift[0] >> 7) | ((m->shift[1] >> 7) << 1);
	ctl(m, dev);
	return v;
}
static void pwrite(Z80EX_CONTEXT* c, Z80EX_WORD p, Z80EX_BYTE v, void* u) {
	auto m = (Machine*)u; int dev = (p >> 2) & 7;
	z80ex_w_states(c, 1);
	ctl(m, dev);
	if (dev == 2) { audio_run(m, now(m)); m->control = v; }
	if (dev == 3) {
		audio_run(m, now(m));
		int a = p & 3;
		if (a == 3) { int i = v >> 6; if (i < 3) { m->mode[i] = v; m->lohi[i] = 0; m->valid[i] = 0; m->out[i] = 1; } }
		else if (!m->lohi[a]) { m->lo[a] = v; m->lohi[a] = 1; }
		else { m->lohi[a] = 0; m->count[a] = (v << 8) | m->lo[a]; if (!m->count[a]) m->count[a] = 65536; m->valid[a] = 1; }
	}
	if (dev == 6 && m->ndebug < 256) m->watch_debug[m->ndebug++] = v;
	if (dev == 7) m->rom_off = 1;
}
static Z80EX_BYTE iread(Z80EX_CONTEXT*, void*) { return 0xFF; }

API Machine* machine_create(u8 const* rom, int size, int seed) {
	auto m = new Machine();
	// The memories contain garbage after power-up.
	unsigned r = seed * 2654435761u + 12345;
	auto rnd = [&] { r = r * 1664525u + 1013904223u; return (u8)(r >> 24); };
	for (auto& b : m->ram) b = rnd();
	for (auto& b : m->vram) b = rnd();
	memset(m->rom, 0xFF, sizeof m->rom);
	memcpy(m->rom, rom, size < 32768 ? size : 32768);
	for (int chip = size <= 8192 ? 8192 : size <= 16384 ? 16384 : 32768; chip < 32768; chip *= 2)
		memcpy(m->rom + chip, m->rom, chip);
	m->low_rom = 0x2000;
	m->cpu = z80ex_create(mread, m, mwrite, m, pread, m, pwrite, m, iread, m);
	m->cycle = (seed * 7919) % (200 * LINE);
	m->scan = 8192;
	return m;
}
// Selects the memory map, before the first frame.
API void machine_map(Machine* m, int new_map) { m->new_map = new_map; m->low_rom = new_map ? 0x4000 : 0x2000; }
API void machine_destroy(Machine* m) { z80ex_destroy(m->cpu); delete m; }

API void machine_frame(Machine* m, int b1, int b2) {
	m->buttons[0] = b1; m->buttons[1] = b2;
	m->halted = m->glitches = m->vram_accesses = m->ndebug = 0;
	m->nsamp = 0;
	m->min_sp = 0xFFFF;
	// A frame runs from the start of one vertical blank to the start of the next.
	bool nmi = false;
	i64 end = FRAME + NMI_CYCLE;
	if (m->cycle < NMI_CYCLE) end = NMI_CYCLE;   // only right after power-up
	else nmi = true;
	int wrapped = 0;
	while (true) {
		if (nmi) {
			int pc = z80ex_get_reg(m->cpu, regPC);
			int t = z80ex_nmi(m->cpu);
			if (t) { m->nmi_pc = pc; m->cycle += t; nmi = false; }
		}
		int halt = z80ex_doing_halt(m->cpu);
		if (m->pchist_on) {
			int pc = z80ex_get_reg(m->cpu, regPC);
			int t = z80ex_step(m->cpu); m->cycle += t; m->pchist[pc] += t;
			if (halt) m->halted += t;
		} else {
			int t = z80ex_step(m->cpu); m->cycle += t;
			if (halt) m->halted += t;
		}
		int sp = z80ex_get_reg(m->cpu, regSP);
		if (sp < m->min_sp && sp > 0x4000) m->min_sp = sp;
		if (!wrapped && m->cycle >= FRAME) {
			audio_run(m, m->cycle);
			m->cycle -= FRAME; m->acycle -= FRAME; end -= FRAME; wrapped = 1; m->scan = 0;
		}
		if (m->cycle >= end) break;
	}
	video_run(m, m->cycle + LINE);
	audio_run(m, m->cycle);
}
API u8* machine_ram(Machine* m) { return m->ram; }
API u8* machine_vram(Machine* m) { return m->vram; }
API u8* machine_screen(Machine* m) { return m->screen; }
API float* machine_samples(Machine* m, int* n) { *n = m->nsamp; return m->samp; }
API unsigned* machine_profile(Machine* m, int on) { m->pchist_on = on; return m->pchist; }
API void machine_code_limit(Machine* m, int l) { m->code_limit = l; m->code_writes = 0; }
API int machine_stat(Machine* m, int i) {
	switch (i) {
	case 0: return m->halted;
	case 1: return m->glitches;
	case 2: return m->nmi_pc;
	case 3: return m->vram_accesses;
	case 4: return m->bad_access;
	case 5: return m->code_writes;
	case 6: return m->code_write_pc;
	case 7: return m->min_sp;
	case 8: return z80ex_get_reg(m->cpu, regPC);
	case 9: return m->va;
	case 10: return m->upper_reads;
	}
	return 0;
}
API void machine_debug(Machine* m, u8* out, int* n) { memcpy(out, m->watch_debug, m->ndebug); *n = m->ndebug; }
