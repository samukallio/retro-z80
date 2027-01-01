#define _CRT_SECURE_NO_WARNINGS
// Plays many points between two computer opponents or simple bots, for bouts.py.
//
// It calls the real routines of the game, without drawing anything.

#include "../../library/tools/machine.cpp"
#include <cstdio>
#include <cstdlib>
#include <random>

static void call(Machine* m, int address) {
	int const back = 0x7FF0;
	m->ram[0x7FEE] = back & 255; m->ram[0x7FEF] = back >> 8;
	z80ex_set_reg(m->cpu, regSP, 0x7FEE);
	z80ex_set_reg(m->cpu, regPC, address);
	for (int n = 0; z80ex_get_reg(m->cpu, regPC) != back; n++) {
		if (n > 1000000) { printf("HANGS at $%04X\n", z80ex_get_reg(m->cpu, regPC)); fflush(stdout); exit(3); }
		z80ex_step(m->cpu);
	}
}

struct Symbols { int duel_start, duel_tick, ai_start, ai_first, ai_second, fencer1, fencer2, duel_result, duel_distance, seed, ai1, ai2; };
enum { F_LEGS = 3, F_ARM = 6, F_LINE = 8, F_KEYS = 11, F_NEW = 12, F_KIND = 15, F_SIZE = 30 };
enum { FORWARD = 1, BACK = 2, LOW = 4, A = 8, B = 16 };

// Simple strategies, which see the other one without a delay, or not at all.
struct Bot {
	int kind, time = 0, keys = 0, line = 0;
	std::mt19937 rng;
	int r(int n) { return rng() % n; }
	int tick(u8* ram, Symbols const& s, int me, int other, int distance) {
		int arm = ram[other + F_ARM], t = time++;
		switch (kind) {
		case 1: return 0;                                                       // Stands still
		case 2:                                                                 // Any buttons
			if (t % 6 == 0) keys = r(32);
			return keys;
		case 3: case 4: {                                                       // Lunges again and again, high or in a random line
			if (t % 48 == 0) line = kind == 4 ? r(2) * LOW : 0;
			return line | (distance > 118 ? FORWARD : 0) | (t % 48 < 24 && distance < 140 ? A : 0);
		}
		case 5: case 6:                                                         // Walks forward and parries all the time
			if (t % 28 == 0) line = kind == 6 ? r(2) * LOW : 0;
			return line | (distance > 110 ? FORWARD : 0) | (t % 28 < 2 ? B : 0) | (ram[me + F_ARM] == 5 ? A : 0);
		case 7:                                                                 // Steps back all the time, and lunges when the other one has missed
			return ram[other + F_LEGS] >= 2 && distance < 140 || ram[me + F_ARM] == 1 ? A : distance < 150 ? BACK : 0;
		case 8:                                                                 // Extends the arm as soon as the other one does
			return arm == 1 && distance < 135 ? A : distance > 125 ? FORWARD : 0;
		case 9:                                                                 // Very short thrusts all the time
			return (distance > 96 ? FORWARD : 0) | (t % 9 < 3 ? A : 0);
		case 10:                                                                // Runs forward and lunges from as near as possible
			return distance > 100 && ram[me + F_ARM] != 1 ? FORWARD : A;
		case 11:                                                                // Forward and back, and lunges at random
			if (t % 20 == 0) keys = r(4) ? r(2) ? FORWARD : BACK : A | r(2) * LOW;
			return keys;
		case 12: case 13: {                                                     // Waits out of reach, and sees everything LAG ticks late
			int const LAG = 12;
			for (int i = LAG; i; i--) { arms[i] = arms[i - 1]; lines[i] = lines[i - 1]; legs[i] = legs[i - 1]; where[i] = where[i - 1]; }
			if (!t) for (int i = 0; i <= LAG; i++) arms[i] = lines[i] = legs[i] = 0, where[i] = 150;
			arms[0] = arm; lines[0] = ram[other + F_LINE]; legs[0] = ram[other + F_LEGS] + (ram[other + F_LEGS] == 1 && ram[other + 4] > 8); where[0] = distance;
			if (!t) plan = until = 0;
			int d = where[LAG];
			if (ram[me + F_ARM] == 5 && plan != 3) { plan = 3; line = r(2) * LOW; until = t + 24; }
			if (t >= until || plan == 1 && legs[LAG] >= 2) {
				plan = 0;
				if (legs[LAG] >= 2 && d < 145) { plan = 3; until = t + 24; line = r(2) * LOW; }
				else if (arms[LAG] == 1 && d < 145) { plan = kind == 12 ? 1 : 2; until = t + (plan == 1 ? 20 : 14); line = lines[LAG] * LOW; }
			}
			if (plan == 1) return BACK;                                         // Away from the lunge
			if (plan == 2) return line | (until - t > 11 ? 0 : B) | (d < 130 ? 0 : BACK);
			if (plan == 3) return line | A | (d > 125 ? FORWARD : 0);
			return d < 140 ? BACK : d > 156 ? FORWARD : 0;
		}
		case 14: case 15: case 16: case 17: case 18: {                          // Short thrusts, and sees the distance LAG ticks late
			int const LAG = 11;
			if (!t) for (int i = 0; i <= LAG; i++) where[i] = 150, arms[i] = lines[i] = 0;
			for (int i = LAG; i; i--) { where[i] = where[i - 1]; arms[i] = arms[i - 1]; lines[i] = lines[i - 1]; }
			where[0] = distance; arms[0] = arm; lines[0] = ram[other + F_LINE];
			int d = where[LAG];
			if (kind == 18) {                                                   // The answer: parry from nearby, riposte, lunge at who comes nearer
				if (ram[me + F_ARM] == 5) return A | line;
				if (t < until) return plan ? A | line : line | (until - t > 10 ? B : 0);
				if (arms[LAG] == 1 && d < 118) { plan = 0; until = t + 12; line = lines[LAG] * LOW; return line | B; }
				if (d < 124 && d > 100 && arms[LAG] != 1 && ram[me + F_ARM] == 0) { plan = 1; until = t + 20; line = r(2) * LOW; return line | A; }
				return d < 112 ? BACK : d > 130 ? FORWARD : 0;
			}
			int const period = kind == 15 ? 13 : kind == 16 ? 18 : 9;
			if (t % period == 0) line = kind == 17 ? r(2) * LOW : 0;
			return line | (d > 96 ? FORWARD : 0) | (t % period < 3 ? A : 0);
		}
		case 19: case 20: case 21:                                              // One lunge after the other, as fast as possible
			if (ram[me + F_ARM] != 1) { if (ram[me + F_ARM] != last) line = kind == 20 ? r(2) * LOW : 0; last = ram[me + F_ARM]; return line | FORWARD * (kind != 21 || distance > 118) | (t & 1 ? A : 0); }
			last = 1;
			return line | FORWARD * (kind != 21 || distance > 118) | A;
		}
		return 0;
	}
	int last = 0;
	int arms[16], lines[16], legs[16], where[16], plan = 0, until = 0;
};

// Results: points of both, double hits, points for leaving the piste, points that took too long,
// ticks, and then the kinds of the hits.
API int bouts(Machine* m, Symbols const* sym, int kind1, int kind2, int points, int seed, int* out) {
	Symbols const s = *sym; u8* ram = m->ram;
	m->rom_off = 1;
	Bot b[2] = { { kind1 }, { kind2 } };
	b[0].rng.seed(seed * 2 + 1); b[1].rng.seed(seed * 2 + 2);
	ram[s.seed] = seed & 255; ram[s.seed + 1] = seed >> 8 | 64;
	int f[2] = { s.fencer1, s.fencer2 }, ai[2] = { s.ai_first, s.ai_second };
	for (int p = 0; p < points; p++) {
		call(m, s.duel_start); call(m, s.ai_start);
		int held[2] = {}, t = 0;
		b[0].time = b[1].time = 0;
		for (; t < 3000 && !ram[s.duel_result]; t++) {
			int d = (int16_t)(ram[s.duel_distance] | ram[s.duel_distance + 1] << 8), k[2];
			for (int i = 0; i < 2; i++) {
				if (b[i].kind) k[i] = b[i].tick(ram, s, f[i], f[!i], d);
				else { call(m, ai[i]); k[i] = ram[f[i] + F_KEYS]; }
			}
			for (int i = 0; i < 2; i++) { ram[f[i] + F_KEYS] = k[i]; ram[f[i] + F_NEW] = k[i] & ~held[i]; held[i] = k[i]; }
			call(m, s.duel_tick);
			if (getenv("TRACE") && p < atoi(getenv("TRACE"))) {
				static char const* const legs[] = { "walk", "LUNGE", "back", "rise" };
				static char const* const arms[] = { "-", "ATTACK", "return", "PARRY", "BEATEN", "RIPOSTE" };
				printf("%3d  %4d ", t, d);
				for (int i = 0; i < 2; i++) printf("  | %-5s %2d  %-7s %2d  %s  keys %2d", legs[ram[f[i] + F_LEGS]], ram[f[i] + 4], arms[ram[f[i] + F_ARM]], ram[f[i] + 7], ram[f[i] + F_LINE] ? "low " : "high", k[i]);
				printf("  %d\n", ram[s.duel_result]); fflush(stdout);
			}
		}
		int r = ram[s.duel_result];
		out[5] += t;
		if (!r) out[4]++;
		else if (r == 3) out[2]++;
		else { out[(r & 3) - 1]++; if (r & 128) out[3]++; else out[6 + ((r & 3) - 1) * 4 + ram[f[(r & 3) - 1] + F_KIND]]++, out[14] += r >> 6 & 1; }
	}
	return 0;
}
