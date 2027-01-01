// Searches for a way up the mountain, for solve.py.
//
// The search runs the real code of the game: it copies the variables of a situation into the
// RAM, calls game_step for a few frames with some buttons, and looks at the variables again.

#include "../../library/tools/machine.cpp"
#include <algorithm>
#include <cstdio>
#include <memory>
#include <queue>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using Map = std::vector<u8>;

// Addresses in the RAM, in this order.
struct Symbols { int game_step, map, map_size, vars, vars_size, climber1, climber2, top_height, camera,
	active, rope_length, lost, inputs, presses, new_row, scrolled, players, wind, camp_reached, rope_distance; };

enum { X = 0, Y = 2, VX = 4, VY = 6, STATE = 8, GRIP = 10, JUMPED = 20, THROWN = 24 };
int const BRANCH = 15;    // CELL_BRANCH
enum Button : int { LEFT = 1, RIGHT = 2, UP = 4, DOWN = 8, A = 16, B = 32 };

static void call(Machine* m, int address) {
	int const back = 0x3FF0;
	m->ram[0x3FEE] = back & 255; m->ram[0x3FEF] = back >> 8;
	z80ex_set_reg(m->cpu, regSP, 0x3FEE);
	z80ex_set_reg(m->cpu, regPC, address);
	// One frame has 160000 cycles.  If this takes much longer, the game hangs: say where.
	for (int n = 0; z80ex_get_reg(m->cpu, regPC) != back; n++) {
		if (n < 1000000) { z80ex_step(m->cpu); continue; }
		printf("HANGS at $%04X, SP $%04X, IX $%04X, HL $%04X, BC $%04X, DE $%04X\n", z80ex_get_reg(m->cpu, regPC), z80ex_get_reg(m->cpu, regSP),
			z80ex_get_reg(m->cpu, regIX), z80ex_get_reg(m->cpu, regHL), z80ex_get_reg(m->cpu, regBC), z80ex_get_reg(m->cpu, regDE));
		fflush(stdout);
		exit(3);
	}
}

API void machine_call(Machine* m, int address, int a) {
	m->rom_off = 1;
	z80ex_set_reg(m->cpu, regAF, a << 8);
	call(m, address);
}

struct Node { std::vector<u8> vars; std::shared_ptr<Map> map; int parent; std::vector<u8> buttons; int time; };

static int word(Machine* m, int a) { return m->ram[a] | m->ram[a + 1] << 8; }
static int speed(Machine* m, int a) { return (int16_t)word(m, a); }
static int height(Machine* m, Symbols const& s, int c) {
	return word(m, s.top_height) - (u8)(m->ram[c + Y + 1] - m->ram[s.camera]);
}

// One frame, like read_input and game_loop.
static void frame(Machine* m, Symbols const& s, int b1, int b2) {
	int b[2] = { b1, b2 };
	for (int i = 0; i < 2; i++) { m->ram[s.presses + i] = b[i] & ~m->ram[s.inputs + i]; m->ram[s.inputs + i] = b[i]; }
	m->ram[s.new_row] = 0xFF; m->ram[s.scrolled] = 0;
	call(m, s.game_step);
}

// Find buttons that bring both climbers to a ledge at this height, or to a camp if that is set.
// The field has an estimate of the remaining way for every cell, 32 per row, from the goal down.
// Returns the number of frames, or the negative number of situations that were tried.
API int solve(Machine* m, Symbols const* sym, int goal, int camp, float const* field, int rows, int limit, double weight,
	u8* out1, u8* out2, int size) {
	Symbols const s = *sym;
	m->rom_off = 1;
	std::vector<Node> nodes;
	std::unordered_set<uint64_t> seen;
	std::priority_queue<std::pair<double, int>> open;
	auto key = [&] {
		uint64_t k = 0;
		for (int c : { s.climber1, s.climber2 }) {
			int st = m->ram[c + STATE];
			k = k * 1000003 + st;
			k = k * 1000003 + m->ram[c + X + 1] / 8;
			k = k * 1000003 + height(m, s, c) / 8;
			if (!st) k = k * 1000003 + (speed(m, c + VX) + 4096) / 256;
			k = k * 1000003 + (m->ram[c + GRIP] < 90);
		}
		k = k * 1000003 + m->ram[s.active];
		k = k * 1000003 + m->ram[s.rope_length] / 24;
		return k;
	};
	double best = 1e9;
	std::vector<u8> best_ram;
	auto add = [&](int parent, std::vector<u8> const& buttons) {
		if (!seen.insert(key()).second) return;
		Node n;
		n.vars.assign(m->ram + s.vars, m->ram + s.vars + s.vars_size);
		u8* map = m->ram + s.map;
		if (parent >= 0 && !memcmp(nodes[parent].map->data(), map, s.map_size)) n.map = nodes[parent].map;
		else n.map = std::make_shared<Map>(map, map + s.map_size);
		n.parent = parent; n.buttons = buttons;
		n.time = (int)buttons.size() + (parent < 0 ? 0 : nodes[parent].time);
		double left = 0;
		for (int c : { s.climber1, s.climber2 }) {
			int row = (goal - height(m, s, c) + 802) / 8 - 100;
			left += field[std::min(std::max(row, 0), rows - 1) * 32 + m->ram[c + X + 1] / 8] + (m->ram[c + STATE] ? 0 : 3);
		}
		if (left < best) { best = left; best_ram.assign(m->ram, m->ram + 32768); }
		open.push({ -(n.time + weight * left), (int)nodes.size() });
		nodes.push_back(std::move(n));
	};
	add(-1, {});

	// The moves of the active climber.  A move returns the buttons for frame n, or -1 at its end.
	struct Move { int kind, a, b, c; };
	std::vector<Move> moves;
	enum { WALK, JUMP, PUMP, ROPE, SWITCH, BOUNCE };
	for (int d : { LEFT, RIGHT, UP, DOWN }) for (int n : { 7, 15, 40 }) moves.push_back({ WALK, d, n, 0 });
	for (int d : { 0, 1, 2 }) for (int b : { 2, 15, 22 }) for (int e : { 0, 1, 2 })
		if (e == d || b == 15) moves.push_back({ JUMP, d, b, e });
	moves.push_back({ JUMP, DOWN, 20, 0 });
	moves.push_back({ JUMP, DOWN, 20, LEFT });
	moves.push_back({ JUMP, DOWN, 20, RIGHT });
	for (int d : { LEFT, RIGHT }) for (int n : { 70, 300 }) moves.push_back({ PUMP, d, n, 0 });
	for (int d : { 0, 1, 2 }) for (int b : { 2, 15 }) moves.push_back({ ROPE, d, b, 0 });
	moves.push_back({ SWITCH, 0, 0, 0 });
	// Onto a branch and off again, with or without holding on at the end.
	for (int d : { 0, 1, 2 }) for (int e : { 0, 1, 2 }) for (int b : { 0, (int)B }) moves.push_back({ BOUNCE, d, b, e });

	while (!open.empty() && (int)nodes.size() < limit) {
		int i = open.top().second; open.pop();
		bool const branches = memchr(nodes[i].map->data(), BRANCH, 1024);
		for (auto& move : moves) {
			if (move.kind == BOUNCE && !branches) continue;
			memcpy(m->ram + s.vars, nodes[i].vars.data(), s.vars_size);
			memcpy(m->ram + s.map, nodes[i].map->data(), s.map_size);
			int me = m->ram[s.active] ? s.climber2 : s.climber1, other = m->ram[s.active] ? s.climber1 : s.climber2;
			auto state = [&](int c) { return m->ram[c + STATE]; };
			bool const hangs = !state(me) && state(other);
			if ((move.kind == WALK || move.kind == JUMP || move.kind == BOUNCE) && !state(me)) continue;
			if (move.kind == WALK && move.a >= UP && state(me) != 2 && move.b != 15) continue;
			if ((move.kind == PUMP || move.kind == ROPE) && !hangs || move.kind == SWITCH && !state(me)) continue;
			std::vector<u8> buttons;
			bool done = false, ok = false;
			int jumped = -1, thrown = -1;
			for (int n = 0; n < 400 && !done; n++) {
				int b = 0, st = state(me);
				if (!st && !state(other) && n > 90) break;
				switch (move.kind) {
				case WALK:
					ok = n >= move.b && st || n > 110;
					b = st ? move.a : B;
					break;
				case ROPE:
					// Up to the other one, and a jump from there.
					if (jumped < 0) {
						b = UP;
						if (m->ram[s.rope_distance] < 38 && n > 1) { jumped = n; b = A | move.a; }
						else if (n > 150 || st) ok = true;
						break;
					}
					n -= jumped;
					// Fall through.
				case JUMP:
					if (n > 1 && st || n > 100) ok = true;
					b = n < move.b ? (n < 15 ? A : 0) | move.a : B | (move.kind == JUMP ? move.c : move.a) | (n < 15 ? A : 0);
					if (jumped >= 0) n += jumped;
					break;
				case BOUNCE:
					if (thrown < 0 && m->ram[me + THROWN]) thrown = n;
					if (n > 1 && st || n > 150 || thrown < 0 && n > 60) ok = true;
					b = thrown < 0 ? (n < 15 ? A : 0) | move.a : move.c | (speed(m, me + VY) >= 0 ? move.b : 0);
					break;
				case PUMP: {
					int v = speed(m, me + VX);
					b = B | (n < 20 ? move.a : v < 0 ? LEFT : RIGHT);
					if (st || n == move.b) ok = true;
					break;
				}
				case SWITCH:
					if (n == 0) b = B;
					else ok = true;
				}
				if (ok) break;
				frame(m, s, b, 0);
				buttons.push_back(b);
				if (m->ram[s.lost]) break;
				done = state(me) == 1 && state(other) == 1;
				if (camp) done = m->ram[s.camp_reached];
				else done = done && height(m, s, s.climber1) == goal && height(m, s, s.climber2) == goal;
			}
			if (done) {
				int total = nodes[i].time + (int)buttons.size(), at = total;
				if (total > size) return -(int)nodes.size();
				auto put = [&](std::vector<u8> const& b) { for (size_t k = b.size(); k--; ) { at--; out1[at] = b[k]; out2[at] = 0; } };
				put(buttons);
				for (int j = i; j > 0; j = nodes[j].parent) put(nodes[j].buttons);
				return total;
			}
			if (ok && !buttons.empty()) {
				if (buttons.back() & B) { frame(m, s, 0, 0); buttons.push_back(0); }     // Let go of the buttons before the next move.
				if (!m->ram[s.lost]) add(i, buttons);
			}
		}
		nodes[i].vars.clear(); nodes[i].vars.shrink_to_fit();
	}
	// Leave the best situation in the RAM, to see where it got stuck.
	memcpy(m->ram, best_ram.data(), 32768);
	return -(int)nodes.size();
}
