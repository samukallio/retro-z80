// Functions for the automated tests of the games, around the model of the hardware in
// emulator/machine.cpp, which the emulator uses too.
//
// The model follows the video circuit byte by byte: the VRAM address counter is loaded by every
// CPU access and advances after each byte that is scanned out.  This makes raster effects visible,
// and also shows the glitches caused by touching the VRAM while the picture is being drawn.
//
// Built as a DLL and used from Python (see machine.py).

#include "../../../emulator/machine.cpp"

#define API extern "C" __declspec(dllexport)

API Machine* machine_create(u8 const* rom, int size, int seed) { return machine_new(rom, size, seed); }
API void machine_destroy(Machine* m) { machine_delete(m); }

// Runs from the start of one vertical blank to the start of the next.
API void machine_frame(Machine* m, int b1, int b2) {
	m->controller_buttons[0] = b1; m->controller_buttons[1] = b2;
	machine_run_frame(m);
}

API u8* machine_ram(Machine* m) { return m->ram; }
API u8* machine_vram(Machine* m) { return m->vram; }
API u8* machine_screen(Machine* m) { return m->screen; }

// The sound takes a third of the time, so it is only generated after it has been turned on.
API void machine_sound(Machine* m, int on) { m->audio_enabled = on; }
API float* machine_samples(Machine* m, int* n) { *n = m->audio_sample_count; return m->audio_samples; }

API unsigned* machine_profile(Machine* m, int on) { m->statistics.profile_enabled = on; return m->statistics.profile; }
API void machine_code_limit(Machine* m, int l) { m->statistics.code_limit = l; m->statistics.code_writes = 0; }

// See MachineStatistics in emulator/machine.h.
API int machine_stat(Machine* m, int i) {
	auto& s = m->statistics;
	switch (i) {
	case 0: return s.halted_cycles;
	case 1: return s.glitches;
	case 2: return s.nmi_pc;
	case 3: return s.vram_accesses;
	case 4: return s.bad_accesses;
	case 5: return s.code_writes;
	case 6: return s.code_write_pc;
	case 7: return s.lowest_sp;
	case 8: return z80ex_get_reg(m->cpu, regPC);
	case 9: return m->vram_address;
	case 10: return s.upper_rom_reads;
	}
	return 0;
}
API void machine_debug(Machine* m, u8* out, int* n) {
	*n = m->statistics.debug_count;
	memcpy(out, m->statistics.debug_values, *n);
}
