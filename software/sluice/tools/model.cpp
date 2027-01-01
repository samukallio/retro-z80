// The rules of Sluice, exactly as in water.asm and game.asm.  Used to design levels, to record
// solutions, and by the tests, which compare every step of the game with this model.
//
// Compiled into a DLL by model.py, which is also the interface to it.
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <algorithm>

using u8 = uint8_t;
#define API extern "C" __declspec(dllexport)

int const ROWS = 112, COLS = 16, TW = 32, TH = 28;
enum { EMPTY, EARTH, ROCK, LAVA, DRAIN, CLOSED, OPEN, DOOR, OBJECT };

struct Level {
	u8 map[TH][TW];
	int sources, source[4][2];
	int buckets, bucket[8][5];      // x, y, width in bytes, goal, 1 = switch
	int water, digs;
};

struct Model {
	u8 w[ROWS][COLS], r[ROWS][COLS], s[ROWS][COLS], sink[ROWS][COLS];   // sink: 0, 1 = lava, 2 + n = bucket
	u8 awake[ROWS], recent[ROWS];   // One bit for every 2 bytes.  Water only moves where awake is set.
	u8 map[TH][TW];
	Level const* l;
	int left, digs, step, lost, need, valve, fill[8], idle;
};

static void solid(Model& m, int x, int y, int row, int on) {
	u8 mask = x & 1 ? 0xF0 : 0x0F;
	u8& s = m.s[y * 4 + row][x >> 1];
	s = on ? s | mask : s & ~mask;
}

static void tile(Model& m, int x, int y, int kind) {
	m.map[y][x] = kind;
	bool liquid = kind == LAVA || kind == DRAIN, deep = liquid && y && m.map[y - 1][x] == kind;
	for (int i = 0; i < 4; i++) solid(m, x, y, i, liquid ? deep || i > 1 : kind != EMPTY && kind != OPEN);
	if (liquid && !deep) m.sink[y * 4 + 1][x >> 1] = 1;
}

static void wake(Model& m, int y, u8 pairs) { m.awake[y] |= pairs; m.recent[y] |= pairs; }

// The ground has changed at this tile: wake the water around it.
static void wake_tile(Model& m, int x, int y) {
	u8 b = 0x80 >> (x >> 2); b |= b << 1 | b >> 1;
	for (int i = -1; i < 4; i++) wake(m, y * 4 + i, b);
}

API void model_load(Model* p, Level const* l) {
	Model& m = *p; memset(&m, 0, sizeof m); m.l = l;
	for (int y = 0; y < TH; y++) for (int x = 0; x < TW; x++) tile(m, x, y, l->map[y][x]);
	for (int i = 0; i < l->sources; i++) tile(m, l->source[i][0], l->source[i][1], OBJECT);
	for (int i = 0; i < l->buckets; i++) {
		int const* b = l->bucket[i];
		for (int y = 0; y < 12; y++) for (int c = 0; c < b[2]; c++) {
			u8 wall = (c ? 0 : 1) | (c == b[2] - 1 ? 0x80 : 0);
			m.s[b[1] * 4 + y][b[0] / 2 + c] = y < 3 ? wall : 0xFF;
			if (y == 2) m.sink[b[1] * 4 + y][b[0] / 2 + c] = 2 + i;
		}
		for (int y = 0; y < 3; y++) for (int x = 0; x < b[2] * 2; x++) m.map[b[1] + y][b[0] + x] = OBJECT;
		m.need += !b[4];
	}
	m.left = l->water; m.digs = l->digs;
}

// Dig at a tile, or turn a gate.  Returns 0 if it is not possible.
API int model_dig(Model* p, int x, int y) {
	Model& m = *p;
	switch (m.map[y][x]) {
	case EARTH: if (!m.digs) return 0; m.digs--; tile(m, x, y, EMPTY); break;
	case CLOSED: tile(m, x, y, OPEN); break;
	case OPEN: tile(m, x, y, CLOSED); break;
	default: return 0;
	}
	wake_tile(m, x, y); return 1;
}

static u8 reverse(u8 v) { v = v >> 4 | v << 4; v = (v & 0xCC) >> 2 | (v & 0x33) << 2; return (v & 0xAA) >> 1 | (v & 0x55) << 1; }

// The units among l that move to the left: those with a free cell in front, and whole rows behind them.
// out = there is a free cell beyond bit 0.  x = all cells that are taken.
static u8 movers(u8 l, u8 x, int out) {
	u8 head = ((u8)~x << 1 | out) & l;
	return l & ~(l + head);
}

// Take back a tile that was dug before the water came.
API void model_undo(Model* p, int x, int y) { p->digs++; tile(*p, x, y, EARTH); wake_tile(*p, x, y); }

// Movers to the right, in even steps, and to the left, in odd steps.
static void move(Model& m, bool left) {
	for (int y = ROWS - 2; y >= 0; y--) { u8 moved = 0, awake = m.awake[y]; if (!awake) continue; for (int j = 0; j < COLS; j++) {
		int i = left ? j : COLS - 1 - j, d = left ? -1 : 1, in = left ? 0x80 : 1, edge = left ? 1 : 0x80;
		u8 w = m.w[y][i]; u8 pair = 0x80 >> (i >> 1); if (!w || !(awake & pair)) continue;
		u8 f = w & ~(m.w[y + 1][i] | m.s[y + 1][i]);
		m.w[y + 1][i] |= f; m.r[y + 1][i] |= m.r[y][i] & f;
		// What moves wakes its pair of bytes, and the next one if it leaves a cell at the edge.
		if (f) moved |= pair | (i & 1 ? (f & 0x80 ? pair >> 1 : 0) : (f & 1 ? pair << 1 : 0));
		w &= ~f; u8 r = m.r[y][i] & w, l = left ? w & ~r : r;       // l = the ones that move now.
		if (l) {
			u8 x = w | m.s[y][i]; int out = 0;
			if (l & edge) out = !((m.w[y][i + d] | m.s[y][i + d]) & in);
			u8 go = left ? movers(l, x, out) : reverse(movers(reverse(l), reverse(x), out));
			u8 to = left ? go >> 1 : go << 1;
			if (go & edge) { moved |= 0x80 >> ((i + d) >> 1); m.w[y][i + d] |= in; if (!left) m.r[y][i + d] |= in; }
			if (go) moved |= pair | (left ? (i & 1 && go & 0x80 ? pair >> 1 : 0) : (!(i & 1) && go & 1 ? pair << 1 : 0));
			w = (w & ~go) | to; l = to;                                 // The others turn around.
		}
		m.w[y][i] = w; m.r[y][i] = left ? w & ~l : l;
	}
	for (int k = -1; k < 2; k++) { m.awake[y + k] |= moved; if ((m.step & 15) < 4) m.recent[y + k] |= moved; } }
}

static u8 const column[8] = { 2, 1, 2, 4, 4, 8, 4, 2 };

API void model_step(Model* p) {
	Model& m = *p; Level const& l = *m.l;
	if (m.valve) for (int i = 0; i < l.sources && m.left; i++) {
		int x = l.source[i][0], y = l.source[i][1] * 4 + 4, k = m.step >> 2 & 7; u8 c = column[k] << (x & 1 ? 4 : 0);
		if ((m.w[y][x >> 1] | m.s[y][x >> 1]) & c) continue;
		m.w[y][x >> 1] |= c; if (m.step + 1 & 2) m.r[y][x >> 1] |= c;
		m.left--; wake(m, y, 0x80 >> (x >> 2));
	}
	move(m, m.step & 1);
	m.idle++;
	for (int y = 0; y < ROWS; y++) if (m.awake[y]) for (int i = 0; i < COLS; i++) if (int k = m.sink[y][i]) {
		for (int bit = 1; bit < 256; bit <<= 1) if (m.w[y][i] & ~m.s[y][i] & bit) {
			if (k > 1) {
				int const* b = l.bucket[k - 2]; if (m.fill[k - 2] == b[3]) break;
				if (++m.fill[k - 2] == b[3]) {
					if (!b[4]) m.need--;
					else {
						bool all = true;
						for (int j = 0; j < l.buckets; j++) if (l.bucket[j][4] && m.fill[j] < l.bucket[j][3]) all = false;
						if (all) for (int ty = 0; ty < TH; ty++) for (int tx = 0; tx < TW; tx++) if (m.map[ty][tx] == DOOR) { tile(m, tx, ty, EMPTY); wake_tile(m, tx, ty); }
					}
				}
			} else m.lost++;
			m.idle = 0; m.w[y][i] &= ~bit; m.r[y][i] &= ~bit;
		}
	}
	// Every 16 steps, only what has moved in the first 4 of them stays awake.
	m.step++;
	if ((m.step & 15) == 4) { memcpy(m.awake, m.recent, sizeof m.awake); memset(m.recent, 0, sizeof m.recent); }
}

API int model_wet(Model* p) {
	int n = 0; for (int y = 0; y < ROWS; y++) for (int i = 0; i < COLS; i++) n += __builtin_popcount(p->w[y][i]); return n;
}
API int model_size() { return sizeof(Model); }
API void model_valve(Model* p, int on) { p->valve = on; }
API int model_get(Model* p, int i) {
	switch (i) { case 0: return p->left; case 1: return p->digs; case 2: return p->step; case 3: return p->lost; case 4: return p->need; case 5: return p->valve; case 6: return p->idle; }
	return p->fill[i - 8];
}
API u8* model_plane(Model* p, int i) { return i == 0 ? p->w[0] : i == 1 ? p->r[0] : i == 2 ? p->s[0] : i == 3 ? p->map[0] : i == 4 ? p->sink[0] : p->awake; }

// Dig all of these tiles, open the water, and wait.  Returns the number of steps until all buckets
// are full, or -1000000 + the units that are in the buckets.
API int model_try(Level const* l, int n, int const* tiles, int limit) {
	static thread_local Model m; model_load(&m, l);
	for (int i = 0; i < n; i++) model_dig(&m, tiles[i] % TW, tiles[i] / TW);
	m.valve = 1;
	while (m.step < limit && m.need && !(m.idle > 1200)) model_step(&m);
	if (!m.need) return m.step;
	int sum = 0; for (int i = 0; i < l->buckets; i++) if (!l->bucket[i][4]) sum += m.fill[i];
	return sum - 1000000;
}

// Look for a solution with fewer digs that are all made before the water comes, by changing the one
// in tiles at random (simulated annealing).  Gates stay as they are.  Returns the number of digs
// of the best one, which replaces tiles, or 1000 if there is none.
API int model_search(Level const* l, int* tiles, int n, int rounds, unsigned seed, int limit) {
	auto rnd = [&](int k) { seed = seed * 1664525u + 1013904223u; return int((seed >> 8) % k); };
	auto value = [&](int* t, int k) {       // Lower is better.
		int r = model_try(l, k, t, limit); return r > 0 ? k : 60 + k - (r + 1000000) / 8;
	};
	int now[128], best[128], other[128], count = n; memcpy(now, tiles, n * sizeof(int)); memcpy(best, now, sizeof now);
	int v = value(now, n), top = v, top_count = n;
	for (int i = 0; i < rounds; i++) {
		int k = count; memcpy(other, now, sizeof now);
		for (int c = 1 + rnd(3); c--;) {
			int what = rnd(3);
			if (what && k) { int a = rnd(k); other[a] = other[--k]; }
			if (what != 1 && k < 60) {
				static int const step[4] = { 1, -1, TW, -TW };
				int t = k && rnd(8) ? other[rnd(k)] + step[rnd(4)] : rnd(TW * TH);
				if (t < 0 || t >= TW * TH || l->map[t / TW][t % TW] != EARTH) continue;
				bool there = false; for (int j = 0; j < k; j++) there |= other[j] == t;
				if (!there) other[k++] = t;
			}
		}
		int w = value(other, k), heat = 1 + 3 * (rounds - i) / rounds;
		if (w <= v || rnd(1000) < 120 * heat / (1 + (w - v) * (w - v))) { v = w; count = k; memcpy(now, other, sizeof now); }
		if (v < top) { top = v; top_count = count; memcpy(best, now, sizeof best); }
		if (v > top + 12) { v = top; count = top_count; memcpy(now, best, sizeof now); }
	}
	memcpy(tiles, best, top_count * sizeof(int));
	return value(best, top_count) <= 60 && model_try(l, top_count, best, limit) > 0 ? top_count : 1000;
}

// Somebody who digs and turns gates at random, at any time, and only where it can matter: at the n tiles in
// tiles.  Returns how many of the games are won, and the least number of digs of those in best,
// with the steps and tiles of this game in log.
API int model_luck(Level const* l, int n, int const* tiles, int games, unsigned seed, int* best, int* log) {
	static thread_local Model m; int wins = 0, now[200]; *best = 1000;
	auto rnd = [&](int k) { seed = seed * 1664525u + 1013904223u; return int((seed >> 8) % k); };
	auto act = [&](int& k) { int t = tiles[rnd(n)]; if (model_dig(&m, t % TW, t / TW) && k < 99) { now[2 * k] = m.step; now[2 * k++ + 1] = t; } };
	for (int g = 0; g < games; g++) {
		model_load(&m, l); int count = 0, next = 0, pace = 20 + rnd(300), first = rnd(5);
		for (int i = 0; i < first; i++) act(count);
		m.valve = 1; next = rnd(2 * pace);
		while (m.step < 2500 && m.need && m.idle < 600) {
			if (m.step == next) { act(count); next += 1 + rnd(2 * pace); }
			model_step(&m);
			int spare = l->water - m.lost; for (int i = 0; i < l->buckets; i++) spare -= l->bucket[i][4] ? m.fill[i] : l->bucket[i][3];
			if (spare < 0) break;
		}
		if (!m.need) { wins++; if (l->digs - m.digs < *best) { *best = l->digs - m.digs; memcpy(log, now, 2 * count * sizeof(int)); log[2 * count] = -1; } }
	}
	return wins;
}
