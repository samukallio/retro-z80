// Look for difficult levels: caves that are connected by plugs of earth, gates and doors.
//
//   clang++ -O2 -march=native -std=c++17 tools/design.cpp -o build/design.exe
//   build/design.exe <seed> <seconds> [<number of levels to print> [plan|timing [<theme 0 to 5>]]]
//
// Caves are put at random places and connected.  Two kinds of actions are possible: to dig away a whole plug, and
// to turn a gate.  Normally, all of it is done before the water starts.  With "timing", the solver also does
// something whenever a bucket is full or nothing happens any more.  Starting from a random level, changes are
// kept if they make it better:
//
//   * there are few solutions, and many games that fill all buckets but one
//   * opening everything does not work
//   * a player who always does what fills the next bucket first does not find a solution
//   * nothing is useless: every plug and gate is part of the solution, or of a game that nearly works, and there
//     every action counts.  The water reaches all caves and doors, the switches are needed, and lava and
//     drains rule out something that would work without them.
//
// Every level has a theme: nothing special, switches, lava or drains, two springs, a gate to close, or three buckets.
#include "model.cpp"
#include <cstdio>
#include <ctime>
#include <cmath>
#include <vector>
#include <string>
using std::vector;

static unsigned long long state;
static int rnd(int n) { state = state * 6364136223846793005ull + 1442695040888963407ull; return int((state >> 33) % n); }
static bool chance(int percent) { return rnd(100) < percent; }

enum Link { NONE, FREE, PLUG, GATE, GATE_OPEN, LOCKED, WIDE };
enum Content { NOTHING, BUCKET, SWITCH, DRAINS, FIRE };
struct Connection { int link, at, size; };
struct Room { int used, content, x, goal, size, ledge, corners; Connection down, second, right; };
// Every row of rooms has its own number of rooms, and walls in its own places.
struct Design { int rows, cols[4], wall[4][3], springs, spring[2], slack; Room room[4][4]; };

struct Action { int gate, x, y, n, dx, dy; };
struct Place { int x, y, w, h, kind; };
struct Built { Level l; vector<Action> a; vector<Place> rooms, things; int goals, buckets, switches, sinks; bool ok; };

static void new_link(Connection& c, bool side) {
	static int const k[] = { NONE, NONE, FREE, PLUG, PLUG, PLUG, PLUG, GATE, GATE_OPEN, LOCKED, LOCKED, FREE, WIDE };
	c.link = k[rnd(side ? 13 : 12)]; c.at = rnd(32);
}
static void new_room(Room& r) {
	static int const k[] = { NOTHING, NOTHING, BUCKET, BUCKET, BUCKET, SWITCH, SWITCH, DRAINS, FIRE };
	r.used = chance(70); r.content = k[rnd(9)]; r.x = rnd(32); r.goal = r.content == SWITCH ? 20 + 10 * rnd(5) : 60 + 10 * rnd(15); r.size = 1 + rnd(4); r.ledge = chance(15) ? 1 + rnd(4) : 0; r.corners = rnd(4);
}
static void new_row(Design& d, int y) { d.cols[y] = 2 + rnd(3); for (int i = 0; i < 3; i++) d.wall[y][i] = rnd(5) - 2; }

static Design new_design() {
	Design d; memset(&d, 0, sizeof d); d.rows = 3 + chance(60); d.springs = 1 + chance(25); d.slack = 15 + rnd(25);
	for (int& s : d.spring) s = rnd(28);
	for (int y = 0; y < 4; y++) { new_row(d, y); for (Room& r : d.room[y]) { new_room(r); new_link(r.down, false); new_link(r.second, false); if (chance(60)) r.second.link = NONE; new_link(r.right, true); } }
	return d;
}

static void mutate(Design& d) {
	for (int n = 1 + rnd(3); n--;) {
		int y = rnd(d.rows); Room& r = d.room[y][rnd(d.cols[y])];
		switch (rnd(18)) {
		// Taking something away is tried often, so that nothing stays without a reason.
		case 12: r.used = !r.used; break;
		case 13: r.content = NOTHING; break;
		case 14: r.down.link = NONE; break;
		case 15: r.right.link = NONE; break;
		case 16: r.second.link = NONE; break;
		case 17: if (chance(50)) r.ledge = 0; else d.springs = 1; break;
		case 0: new_room(r); break;
		case 1: r.goal = r.content == SWITCH ? 20 + 10 * rnd(5) : 60 + 10 * rnd(15); break;
		case 2: r.x = rnd(32); break;
		case 3: case 4: new_link(r.down, false); break;
		case 5: new_link(r.second, false); break;
		case 6: case 7: new_link(r.right, true); break;
		case 8: r.down.at = rnd(32); break;
		case 9: if (chance(30)) d.springs = 1 + chance(25); d.spring[rnd(2)] = rnd(28); break;
		case 10: if (chance(30)) new_row(d, y); else d.wall[y][rnd(3)] = rnd(5) - 2; break;
		case 11: if (chance(50)) r.ledge = rnd(5); else d.slack = 12 + rnd(28); break;
		}
	}
}

static Built build(Design const& d) {
	Built b; Level& l = b.l; memset(&l, 0, sizeof l); b.goals = b.buckets = b.switches = b.sinks = 0; b.ok = false;
	int const H = 24 / d.rows, floor = H > 6 ? 2 : 1;
	for (auto& r : l.map) for (u8& t : r) t = ROCK;
	static int const kind[] = { ROCK, EMPTY, EARTH, CLOSED, OPEN, DOOR }; int doors = 0;
	int x0[4][5]; auto top = [&](int r) { return 2 + r * H; };
	for (int r = 0; r < d.rows; r++) {
		int n = d.cols[r]; x0[r][0] = 2; x0[r][n] = 31;
		for (int c = 1; c < n; c++) x0[r][c] = 2 + 29 * c / n + d.wall[r][c - 1];        // First column of room c, behind its wall.
		for (int c = 0; c < n; c++) if (x0[r][c + 1] - x0[r][c] < 5) return b;
		for (int c = 0; c < n; c++) if (d.room[r][c].used) for (int y = top(r); y < top(r) + H - floor; y++) for (int x = x0[r][c]; x < x0[r][c + 1] - 1; x++) l.map[y][x] = EMPTY;
	}
	for (int r = 0; r < d.rows; r++) for (int c = 0; c < d.cols[r]; c++) {
		Room const& m = d.room[r][c]; int base = top(r) + H - floor, a = x0[r][c], n = x0[r][c + 1] - 1 - a;
		if (!m.used) continue;
		b.rooms.push_back({ a, top(r), n, H - floor, 0 });
		if (m.corners & 1) l.map[top(r)][a] = ROCK;
		if (m.corners & 2) l.map[top(r)][a + n - 1] = ROCK;
		if (m.content == BUCKET || m.content == SWITCH) {
			int w = m.content == BUCKET ? 4 : 2, x = (a + m.x % std::max(1, n - w + 1)) & ~1; if (x < a) x += 2;
			if (x + w > a + n || l.buckets == 8) return b;
			int* k = l.bucket[l.buckets++]; k[0] = x; k[1] = base - 3; k[2] = w / 2; k[3] = m.goal; k[4] = m.content == SWITCH;
			for (int i = 0; i < w; i++) for (int j = 0; j < 3; j++) l.map[base - 3 + j][x + i] = OBJECT;
			(m.content == BUCKET ? b.buckets : b.switches)++; b.goals += m.goal; b.sinks += w / 2;
		} else if (m.content) {
			int s = std::min(m.size, n), x = a + m.x % (n - s + 1);
			for (int i = 0; i < s; i++) l.map[base][x + i] = m.content == FIRE ? LAVA : DRAIN;
			b.sinks += s; b.things.push_back({ x, base, s, 1, m.content });
		}
		if (m.ledge) for (int i = 0; i < std::min(n - 2, 1 + m.ledge); i++) { u8& t = l.map[base - 1][m.corners & 1 ? a + i : a + n - 1 - i]; if (t == EMPTY && l.map[base][m.corners & 1 ? a + i : a + n - 1 - i] == ROCK) t = ROCK; }
	}
	if (b.buckets < 2 || b.sinks > 40) return b;
	for (int r = 0; r < d.rows; r++) for (int c = 0; c < d.cols[r]; c++) {
		Room const& m = d.room[r][c]; int base = top(r) + H - floor, a = x0[r][c], n = x0[r][c + 1] - 1 - a;
		if (!m.used) continue;
		for (Connection const* v : { &m.down, &m.second }) if (v->link && r + 1 < d.rows) {
			int x = a + v->at % n, y = base; if (l.map[y - 1][x] == ROCK) y--;
			if (l.map[y - 1][x] != EMPTY || l.map[y][x] != ROCK || l.map[base][x] != ROCK || l.map[base + floor][x] != EMPTY) continue;
			int s = base + floor - y; bool all = v->link == PLUG || v->link == LOCKED;
			for (int i = 0; i < s; i++) l.map[y + i][x] = i && !all ? EMPTY : kind[v->link];
			if (v->link == PLUG) b.a.push_back({ 0, x, y, s, 0, 1 });
			if (v->link == GATE || v->link == GATE_OPEN) b.a.push_back({ 1, x, y, 1, 0, 0 });
			doors += v->link == LOCKED; if (all && v->link == LOCKED || v->link == FREE) b.things.push_back({ x, y, 1, s, v->link == LOCKED ? 10 : 11 });
		}
		Connection const& h = m.right;
		if (h.link && c + 1 < d.cols[r] && d.room[r][c + 1].used) {
			int x = a + n;
			if (h.link == WIDE) { for (int y = top(r); y < base; y++) l.map[y][x] = EMPTY; continue; }
			int y = base - 1 - h.at % 3; if (l.map[y][x - 1] == ROCK || l.map[y][x + 1] == ROCK) y--;
			l.map[y][x] = kind[h.link];
			if (h.link == PLUG) b.a.push_back({ 0, x, y, 1, 1, 0 });
			if (h.link == GATE || h.link == GATE_OPEN) b.a.push_back({ 1, x, y, 1, 0, 0 });
			doors += h.link == LOCKED; if (h.link == LOCKED || h.link == FREE) b.things.push_back({ x, y, 1, 1, h.link == LOCKED ? 10 : 11 });
		}
	}
	if (!doors != !b.switches || b.a.size() > 13 || b.a.size() < 4) return b;
	for (int i = 0; i < d.springs; i++) {
		int x = 2 + d.spring[i]; if (i && abs(x - l.source[0][0]) < 2) return b;
		if (l.map[2][x] != EMPTY) return b;
		l.source[l.sources][0] = x; l.source[l.sources++][1] = 1;
	}
	// Can water get everywhere at all?
	bool seen[TH][TW] = {}; vector<int> todo; for (int i = 0; i < l.sources; i++) todo.push_back((l.source[i][1] + 1) * TW + l.source[i][0]);
	while (todo.size()) {
		int p = todo.back(), x = p % TW, y = p / TW; todo.pop_back(); if (seen[y][x] || l.map[y][x] == ROCK || l.map[y][x] == OBJECT) continue;
		seen[y][x] = true; if (l.map[y][x] == LAVA || l.map[y][x] == DRAIN) continue;
		todo.insert(todo.end(), { p - 1, p + 1, p + TW, p - TW });
	}
	for (int i = 0; i < l.buckets; i++) if (!seen[l.bucket[i][1] - 1][l.bucket[i][0]]) return b;
	for (size_t i = 0; i < b.a.size(); i++) if (!seen[b.a[i].y][b.a[i].x]) return b;
	for (int y = 1; y < TH; y++) for (int x = 1; x < TW; x++) if (l.map[y][x] == DOOR && !seen[y][x]) return b;
	// In the order from the top to the bottom, as in levels.txt.
	for (int i = 0; i < l.buckets; i++) for (int j = i + 1; j < l.buckets; j++) if (l.bucket[j][1] * 32 + l.bucket[j][0] < l.bucket[i][1] * 32 + l.bucket[i][0]) for (int k = 0; k < 5; k++) std::swap(l.bucket[i][k], l.bucket[j][k]);
	l.water = std::min(990, b.goals * (100 + d.slack) / 100 / 10 * 10); l.digs = 50; b.ok = true; return b;
}

// The same rules as in model.cpp for whole rows at once, which is several times as fast.  Parts of rows never
// sleep here, so a few units can be in other places, and the levels must be checked with model.cpp.
typedef unsigned __int128 Row;
struct Sink { short row, kind; Row mask; };
struct Fast {
	Row w[ROWS], r[ROWS], s[ROWS]; u8 map[TH][TW], awake[ROWS + 2]; Sink sink[48]; int sinks;
	Level const* l; int left, digs, step, lost, need, valve, fill[8], idle;
};
static Row bits(int x, int n) { return ((Row(1) << n) - 1) << x; }

static void put(Fast& m, int x, int y, int kind) {
	m.map[y][x] = kind; bool solid = kind != EMPTY && kind != OPEN;
	for (int i = 0; i < 4; i++) { Row& s = m.s[y * 4 + i]; s = solid ? s | bits(x * 4, 4) : s & ~bits(x * 4, 4); }
	for (int i = -1; i < 5; i++) if (y * 4 + i >= 0 && y * 4 + i < ROWS) m.awake[y * 4 + i] = 40;
}
static void load(Fast& f, Level const* l) {
	static thread_local Model m; model_load(&m, l); memset(&f, 0, sizeof f); f.l = l;
	for (int y = 0; y < ROWS; y++) { for (int i = 0; i < COLS; i++) { f.s[y] |= Row(m.s[y][i]) << i * 8; if (m.sink[y][i]) {
		Row mask = Row(u8(~m.s[y][i])) << i * 8; int k = m.sink[y][i];
		if (f.sinks && f.sink[f.sinks - 1].row == y && f.sink[f.sinks - 1].kind == k) f.sink[f.sinks - 1].mask |= mask; else f.sink[f.sinks++] = { short(y), short(k), mask };
	} } f.awake[y] = 40; }
	memcpy(f.map, m.map, sizeof f.map); f.left = l->water; f.digs = l->digs; f.need = m.need;
}
static int dig(Fast& m, int x, int y) {
	switch (m.map[y][x]) {
	case EARTH: if (!m.digs) return 0; m.digs--; put(m, x, y, EMPTY); return 1;
	case CLOSED: put(m, x, y, OPEN); return 1;
	case OPEN: put(m, x, y, CLOSED); return 1;
	}
	return 0;
}
static int count(Row v) { return __builtin_popcountll((uint64_t)v) + __builtin_popcountll(uint64_t(v >> 64)); }
static Row mirror(Row v) { return Row(__builtin_bitreverse64((uint64_t)v)) << 64 | __builtin_bitreverse64(uint64_t(v >> 64)); }

static void step(Fast& m) {
	Level const& l = *m.l;
	if (m.valve) for (int i = 0; i < l.sources && m.left; i++) {
		int y = l.source[i][1] * 4 + 4; Row c = Row(column[m.step >> 2 & 7]) << l.source[i][0] * 4;
		if ((m.w[y] | m.s[y]) & c) continue;
		m.w[y] |= c; if (m.step + 1 & 2) m.r[y] |= c;
		m.left--; m.awake[y] = 40;
	}
	bool left = m.step & 1;
	for (int y = ROWS - 2; y > 0; y--) {
		if (!m.awake[y]) continue;
		m.awake[y]--; Row w = m.w[y]; if (!w) continue;
		Row f = w & ~(m.w[y + 1] | m.s[y + 1]); m.w[y + 1] |= f; m.r[y + 1] |= m.r[y] & f; w &= ~f;
		Row r = m.r[y] & w, k = left ? w & ~r : r, go = 0;
		if (k) {
			Row x = w | m.s[y];
			if (left) { Row head = ~x << 1 & k; go = k & ~(k + head); k = go >> 1; }
			else { Row q = mirror(k), head = ~mirror(x) << 1 & q; go = mirror(q & ~(q + head)); k = go << 1; }
			w = (w & ~go) | k;
		}
		m.w[y] = w; m.r[y] = left ? w & ~k : k;
		if (f || go) m.awake[y - 1] = m.awake[y] = m.awake[y + 1] = 40;
	}
	m.idle++;
	for (int i = 0; i < m.sinks; i++) {
		Sink const& s = m.sink[i]; Row v = m.w[s.row] & s.mask; if (!v) continue;
		int n = count(v);
		if (s.kind > 1) {
			int j = s.kind - 2, room = l.bucket[j][3] - m.fill[j]; if (!room) continue;
			while (n > room) { v &= v - 1; n--; }
			if ((m.fill[j] += n) == l.bucket[j][3]) {
				if (!l.bucket[j][4]) m.need--;
				else {
					bool all = true; for (int a = 0; a < l.buckets; a++) if (l.bucket[a][4] && m.fill[a] < l.bucket[a][3]) all = false;
					if (all) for (int ty = 0; ty < TH; ty++) for (int tx = 0; tx < TW; tx++) if (m.map[ty][tx] == DOOR) put(m, tx, ty, EMPTY);
				}
			}
		} else m.lost += n;
		m.idle = 0; m.w[s.row] &= ~v; m.r[s.row] &= ~v; m.awake[s.row] = m.awake[s.row - 1] = 40;
	}
	m.step++;
}

// --- Solver

struct Move { int epoch, action; };
struct Solver {
	Built const& b; int sims = 0, limit = 99, delay = 20, cap = 6000, found = 0; vector<Move> path, first; double best = 0; vector<vector<Move>>* near = nullptr;
	Solver(Built const& b) : b(b) {}

	int spare(Fast const& m) { int s = b.l.water - m.lost; for (int i = 0; i < b.l.buckets; i++) s -= b.l.bucket[i][4] ? m.fill[i] : b.l.bucket[i][3]; return s; }
	static int full(Fast const& m) { int n = 0; for (int i = 0; i < m.l->buckets; i++) n += m.fill[i] == m.l->bucket[i][3]; return n; }

	// Until something is full, and a little longer.  Returns false if this can never be solved any more.
	bool run(Fast& m) {
		bool ok = run2(m); double p = 0;
		for (int i = 0; i < b.l.buckets; i++) p += double(m.fill[i]) / b.l.bucket[i][3];
		best = std::max(best, p / b.l.buckets); return ok;
	}
	bool run2(Fast& m) {
		sims++; int before = full(m), quiet = 0, old = -1, rest = delay; m.valve = 1; m.idle = 0;
		for (int i = 0; i < 2500; i++) {
			step(m); if (!m.need) return true;
			if (spare(m) < 0) return false;
			if (full(m) > before && !rest--) return true;
			quiet = m.left == old ? quiet + 1 : 0; old = m.left;
			if (m.idle > 250 && quiet > 250) break;
		}
		return true;
	}
	static int cost(Action const& a) { return a.gate ? 0 : a.n; }
	static bool act(Fast& m, Action const& a) {
		if (cost(a) > m.digs || (!a.gate && m.map[a.y][a.x] != EARTH)) return false;
		for (int i = 0; i < a.n; i++) if (!dig(m, a.x + i * a.dx, a.y + i * a.dy)) return false;
		return true;
	}
	// Sequences with exactly n more actions.  The actions of an epoch are in ascending order.
	void search(Fast const& m, int n, int epoch, int last, int fulls) {
		if (sims > cap || found > 200) return;
		if (n) for (int i = last + 1; i < (int)b.a.size(); i++) {
			Fast k = m; if (!act(k, b.a[i])) continue;
			path.push_back({ epoch, i }); search(k, n - 1, epoch, i, fulls); path.pop_back();
		}
		if (epoch && last < 0) return;                  // The water has done all it can without an action.
		Fast k = m;
		for (;;) {
			int old = full(k); bool alive = run(k);
			if (near && k.need && near->size() < 400) { int f = 0; for (int i = 0; i < b.l.buckets; i++) f += !b.l.bucket[i][4] && k.fill[i] == b.l.bucket[i][3]; if (f == b.buckets - 1 && path.size()) near->push_back(path); }
			if (!alive) return;
			if (!k.need) { if (!n) { if (!found++) first = path; } return; }
			epoch++;
			if (n) for (int i = 0; i < (int)b.a.size(); i++) {
				Fast q = k; if (!act(q, b.a[i])) continue;
				path.push_back({ epoch, i }); search(q, n - 1, epoch, i, 0); path.pop_back();
			}
			if (full(k) == old || sims > cap) return;   // Nothing happens any more.
		}
	}
	// The fewest actions, or 0.
	int solve(int most) {
		Fast m; load(m, &b.l); m.digs = std::min(50, limit);
		for (int n = 0; n <= most; n++) { found = 0; search(m, n, 0, -1, 0); if (sims > cap) return 0; if (found) return n ? n : -1; }
		return 0;
	}
	// Plays a sequence with another reaction time.
	bool check(vector<Move> const& p, int wait) {
		Fast m; load(m, &b.l); m.digs = limit; size_t i = 0; delay = wait;
		for (int epoch = 0; epoch < 12; epoch++) {
			while (i < p.size() && p[i].epoch == epoch) if (!act(m, b.a[p[i++].action])) return false;
			if (!run(m)) return false;
			if (!m.need) return true;
		}
		return false;
	}
	// Always the one or two actions that fill something soonest.
	bool greedy() {
		Fast m; load(m, &b.l); m.digs = limit;
		for (int epoch = 0; epoch < 9; epoch++) {
			Fast best; int top = 1 << 30; int n = b.a.size();
			for (int i = -1; i < n; i++) for (int j = i; j < n; j++) {
				if (i < 0 && j >= 0) break;
				Fast k = m; int c = 0;
				if (i >= 0) { if (!act(k, b.a[i])) continue; c++; }
				if (j > i) { if (!act(k, b.a[j])) continue; c++; }
				int old = full(k), at = k.step; if (!run(k)) continue;
				if (!k.need) return true;
				if (full(k) == old) continue;
				int v = k.step - at + 60 * c + k.lost - m.lost; if (v < top) { top = v; best = k; }
			}
			if (top == 1 << 30) return false;
			m = best;
		}
		return false;
	}
};

struct Result { double score = -1e9; int useless = 0, near = 0, temptations = 0, n = 0, count = 0, digs = 0, epochs = 0; bool greedy = true; vector<Move> moves; };

// --- Judge

struct Play { int full, lost; bool won; unsigned wet[TH]; };

// Play a sequence until nothing happens any more, also if it cannot be solved.  wet = the tiles where water was.
static Play play(Built const& b, vector<Move> const& p, int digs, bool look) {
	Play r; memset(&r, 0, sizeof r); Fast m; load(m, &b.l); m.digs = digs; size_t i = 0; m.valve = 1; int epoch = 0, rest = -1, old = 0, quiet = 0, left = -1;
	for (int k = 0; k < 6000 && m.need; k++) {
		if (rest == 0 || !k || (rest < 0 && quiet > 250)) {
			if (k) { epoch++; quiet = 0; }
			rest = -1; if (k && i >= p.size() && m.idle > 250) break;
			while (i < p.size() && p[i].epoch == epoch) Solver::act(m, b.a[p[i++].action]);
			if (i < p.size() && p[i].epoch < epoch) break;
		}
		if (rest > 0) rest--;
		step(m); int n = Solver::full(m); if (n > old) { old = n; if (rest < 0) rest = 20; }
		quiet = m.left == left && m.idle > 1 ? quiet + 1 : 0; left = m.left;
		if (look && !(k & 3)) for (int y = 0; y < ROWS; y++) if (m.w[y]) for (int x = 0; x < TW; x++) if (m.w[y] >> x * 4 & 15) r.wet[y / 4] |= 1u << x;
	}
	for (int j = 0; j < b.l.buckets; j++) r.full += !b.l.bucket[j][4] && m.fill[j] == b.l.bucket[j][3];
	r.lost = m.lost; r.won = !m.need; return r;
}

// All plans that are made before the water starts, with up to most actions and at most digs digs.
struct Plans {
	Built const& b; int digs; vector<vector<Move>> won, near; vector<Move> path; double best = 0; int sims = 0;
	Plans(Built const& b, int digs) : b(b), digs(digs) {}
	void search(int n, int last, int spent) {
		if (!n) {
			sims++; Play p = play(b, path, digs, false); best = std::max(best, double(p.full) / b.buckets);
			if (p.won) won.push_back(path); else if (p.full >= b.buckets - 1) near.push_back(path);
			return;
		}
		for (int i = last + 1; i < (int)b.a.size(); i++) {
			int c = Solver::cost(b.a[i]); if (spent + c > digs) continue;
			path.push_back({ 0, i }); search(n - 1, i, spent + c); path.pop_back();
		}
	}
};

static int digs_of(Built const& b, vector<Move> const& p) { int d = 0; for (Move m : p) d += Solver::cost(b.a[m.action]); return d; }

// Is there an unfinished game in which every action matters, this one too?
static bool tempting(Built const& b, vector<vector<Move>> const& near, int action, int digs) {
	int tries = 0;
	for (auto& p : near) {
		bool has = false; for (Move m : p) has |= m.action == action;
		if (!has) continue;
		if (++tries > 6) break;
		int full = play(b, p, digs, false).full; bool all = true;
		for (size_t i = 0; i < p.size() && all; i++) { auto q = p; q.erase(q.begin() + i); all = play(b, q, digs, false).full < full; }
		if (all) return true;
	}
	return false;
}

// plan: everything is done before the water starts.  Otherwise, something has to be done while it flows.
static int theme;                       // What the level should have.

static Result judge(Built& b, int cap, int least, bool plan) {
	Result r; if (!b.ok) return r;
	bool liquid = false; for (Place& q : b.things) liquid |= q.kind < 10;
	if (theme == 1 && !b.switches || theme == 2 && !liquid || theme == 3 && b.l.sources < 2 || theme == 5 && b.buckets < 3) { r.score = -90; return r; }
	vector<vector<Move>> near; int n = 0, temptations = 0;
	if (plan) {
		Plans all(b, 50); for (n = 0; n <= 5 && all.won.empty(); n++) all.search(n, -1, 0);
		if (all.won.empty()) { r.score = -50 + 45 * all.best; return r; }
		n--; r.n = n; if (n < 2) { r.score = -100; return r; } if (n < least) { r.score = 1; return r; }
		r.digs = 99; for (auto& p : all.won) if (digs_of(b, p) < r.digs) { r.digs = digs_of(b, p); r.moves = p; }
		Plans fit(b, r.digs); for (int k = 1; k <= n + 1; k++) { int old = fit.won.size(); fit.search(k, -1, 0); if (k > n) { // With one more action: only if it is not one of the others with something useless.
			auto extra = vector<vector<Move>>(fit.won.begin() + old, fit.won.end()); fit.won.resize(old);
			for (auto& p : extra) { bool part = false; for (int w = 0; w < old; w++) { size_t in = 0; for (Move m : fit.won[w]) for (Move q : p) in += m.action == q.action; part |= in == fit.won[w].size(); } if (!part) fit.won.push_back(p); } } }
		r.count = fit.won.size(); near = fit.near; r.epochs = 1;
	} else {
		Solver s(b); s.cap = cap; n = s.solve(5); r.n = n;
		if (n <= 0) { r.score = n ? -100 : -50 + 45 * s.best; return r; }
		if (n < least) { r.score = 1; return r; }
		r.digs = digs_of(b, s.first); Solver t(b); t.limit = r.digs; t.cap = 9000; t.near = &near; t.solve(n); r.count = std::max(1, t.found); r.moves = t.found ? t.first : s.first;
		int last = -1; for (Move m : r.moves) { r.epochs += m.epoch != last; last = m.epoch; }
	}
	Solver g(b); g.limit = r.digs; r.greedy = g.greedy();
	// What is there without a reason?
	Play p = play(b, r.moves, r.digs, true); int useless = 0;
	auto wet = [&](int x, int y, int w, int h) { for (int i = y; i < y + h; i++) for (int j = x; j < x + w; j++) if (p.wet[i] >> j & 1) return true; return false; };
	for (int i = 0; i < (int)b.a.size(); i++) {
		bool used = false; for (Move m : r.moves) used |= m.action == i;
		if (!used) { if (tempting(b, near, i, r.digs)) temptations++; else if (!b.a[i].gate || !wet(b.a[i].x, b.a[i].y, 1, 1)) useless += 2; else useless++; }
	}
	for (Place& q : b.rooms) if (!wet(q.x, q.y, q.w, q.h)) useless += 2;
	for (Place& q : b.things) {
		if (q.kind >= 10) { if (!wet(q.x, q.y, q.w, q.h)) useless += q.kind == 10 ? 2 : 1; continue; }
		// Lava and drains have to rule something out.
		Built c = b; for (int i = 0; i < q.w; i++) c.l.map[q.y][q.x + i] = ROCK;
		int more = 0; for (size_t k = 0; k < near.size() && k < 60 && !more; k++) more = play(c, near[k], r.digs, false).won;
		if (!more) useless += 2;
	}
	Fast m; load(m, &b.l); m.digs = r.digs; size_t i = 0; Solver q(b);
	for (int e = 0; e < 12 && m.need; e++) { for (; i < r.moves.size() && r.moves[i].epoch == e; i++) Solver::act(m, b.a[r.moves[i].action]); q.run(m); }
	for (int k = 0; k < b.l.buckets; k++) if (b.l.bucket[k][4] && m.fill[k] < b.l.bucket[k][3]) useless += 3;
	if (b.l.sources > 1) { Built c = b; c.l.sources = 1; if (play(c, r.moves, r.digs, false).won) useless += 2; c.l.source[0][0] = b.l.source[1][0]; if (play(c, r.moves, r.digs, false).won) useless += 2; }
	// It must not need an exact amount of water, or exact timing.
	bool robust = true; for (int w : { 94, 97, 106 }) { Built c = b; c.l.water = b.l.water * w / 100; robust &= play(c, r.moves, r.digs, false).won; }
	if (!plan) { Solver c(b); c.limit = r.digs; robust &= c.check(r.moves, 5) && c.check(r.moves, 45); }
	r.useless = useless; r.near = near.size(); r.temptations = temptations;
	// Simply open everything, as far as the digs allow, from the top or from the bottom.
	bool simple = false;
	for (int way = 0; way < 2; way++) {
		vector<Move> all; int left = r.digs, size = b.a.size();
		for (int k = 0; k < size; k++) { int i = way ? size - 1 - k : k; Action const& x = b.a[i]; if (x.gate ? b.l.map[x.y][x.x] == CLOSED : x.n <= left) { all.push_back({ 0, i }); left -= Solver::cost(x); } }
		simple |= play(b, all, r.digs, false).won;
	}
	bool closes = false, sinks = false; for (Move m : r.moves) closes |= b.a[m.action].gate && b.l.map[b.a[m.action].y][b.a[m.action].x] == OPEN;
	for (Place& q : b.things) sinks |= q.kind < 10;
	bool const themes[] = { true, b.switches > 0, sinks, b.l.sources > 1, closes, b.buckets > 2 };
	r.score = 100 + 6 * n + 12 * std::min(temptations, 5) + 3 * log2(1.0 + near.size()) - 6 * log2(r.count) + 4 * b.buckets + (themes[theme] ? 30 : 0) + (r.greedy ? 0 : 15) - 10 * useless - (robust ? 0 : 40) - (simple ? 40 : 0);
	return r;
}
static void print(Built& b, Result& r, int seed) {
	static char const sign[] = ".#%~vxo|"; Level& l = b.l; vector<std::string> g;
	for (int y = 1; y < TH - 1; y++) { std::string s; for (int x = 1; x < TW - 1; x++) s += l.map[y][x] == OBJECT ? 'u' : sign[l.map[y][x]]; g.push_back(s); }
	for (int i = 0; i < l.sources; i++) g[l.source[i][1] - 1][l.source[i][0] - 1] = 'S';
	for (int i = 0; i < l.buckets; i++) { int* k = l.bucket[i]; for (int y = 0; y < 3; y++) for (int x = 0; x < k[2] * 2; x++) g[k[1] - 1 + y][k[0] - 1 + x] = k[4] ? x + y ? 'k' : 'K' : x + y ? 'u' : 'U'; }
	printf("; score %.1f, %d actions in %d parts, %d solutions, %d plugs and gates, %s, %d useless, %d near misses, %d temptations\n@level %d %d %d SEED %d\n!\ngoals", r.score, r.n, r.epochs, r.count, (int)b.a.size(), r.greedy ? "GREEDY" : "not greedy", r.useless, r.near, r.temptations, l.water, r.digs, r.digs, seed);
	for (int i = 0; i < l.buckets; i++) printf(" %d", l.bucket[i][3]);
	// The solution, with the steps at which the solver did it.
	printf("\nsolution"); Solver s(b); s.limit = r.digs; Fast m; load(m, &l); m.digs = r.digs; size_t i = 0;
	for (int epoch = 0; epoch < 12 && m.need; epoch++) {
		if (epoch && i < r.moves.size() && r.moves[i].epoch == epoch) printf(" @%d", m.step);
		for (; i < r.moves.size() && r.moves[i].epoch == epoch; i++) {
			Action const& a = b.a[r.moves[i].action]; Solver::act(m, a);
			if (a.n == 1) printf(" %d,%d", a.x, a.y); else if (a.dx) printf(" %d-%d,%d", a.x, a.x + a.n - 1, a.y); else printf(" %d,%d-%d", a.x, a.y, a.y + a.n - 1);
		}
		if (!epoch) printf(" W");
		if (!s.run(m)) break;
	}
	printf("\n"); for (auto& s : g) printf("%s\n", s.c_str()); printf("\n"); fflush(stdout);
}

// Compare the two simulations.
static void compare(Built& b) {
	Model m; model_load(&m, &b.l); Fast f; load(f, &b.l); m.valve = f.valve = 1;
	for (int i = 0; i < 1500; i++) {
		if (i % 150 == 0) { Action const& a = b.a[rnd(b.a.size())]; for (int k = 0; k < a.n; k++) { model_dig(&m, a.x + k * a.dx, a.y + k * a.dy); dig(f, a.x + k * a.dx, a.y + k * a.dy); } }
		model_step(&m); step(f); int bad = 0; for (int y = 0; y < ROWS; y++) if (memcmp(m.w[y], &f.w[y], 16)) bad++;
		if (bad) { printf("%d rows differ at step %d, lost %d %d, left %d %d\n", bad, i, m.lost, f.lost, m.left, f.left); return; }
	}
	printf("the same for 1500 steps\n");
}

int main(int argc, char** argv) {
	if (!strcmp(argv[1], "compare")) { state = 5; for (int n = 0; n < 12;) { Built b = build(new_design()); if (b.ok) n++, compare(b); } return 0; }
	int seed = atoi(argv[1]), seconds = atoi(argv[2]), wanted = argc > 3 ? atoi(argv[3]) : 2; bool plan = argc < 5 || strcmp(argv[4], "timing"); time_t start = time(0);
	for (int island = 0; island < wanted; island++) {
		state = seed * 1000003ull + island * 7919; rnd(2); theme = argc > 5 ? atoi(argv[5]) : (seed + island) % 6; time_t end = start + seconds * (island + 1) / wanted;
		Design now = new_design(); Built b = build(now); Result v = judge(b, 800, 0, plan); Result top; Built top_b = b; int idle = 0, tried = 0;
		while (time(0) < end) {
			Design d = v.score < -40 && chance(50) ? new_design() : now; mutate(d);
			Built c = build(d); if (!c.ok) continue;
			Result w = judge(c, v.score > 0 ? 6000 : 800, std::min(v.n, 4), plan); tried++;
			if (w.score >= v.score - (chance(10) ? 4 : 0)) { now = d; if (w.score > v.score) idle = 0; v = w; b = c; }
			if (v.score > top.score) { top = v; top_b = b; }
			if (++idle > 4000) { now = new_design(); b = build(now); v = judge(b, 800, 0, plan); idle = 0; }
		}
		fprintf(stderr, "seed %d: %d tried, %.1f\n", seed, tried, top.score);
		if (top.score > 100) print(top_b, top, seed * 100 + island);
	}
}
