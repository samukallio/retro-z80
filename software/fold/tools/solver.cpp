// Solver and level generator for FOLD.  Compiled with Clang by levels.py.
//
// It moves the player pixel by pixel in exactly the same way as game.asm, so that it finds
// everything that is possible in a level, and not only what was planned.
//
//   solver solve <file>            For every level: name, least number of folds, the same with
//                                  simple movements only, inputs
//   solver search <seed> <seconds> <folds> <max rows> <target> <keys> <pins> [<file>]
//                                  starting with random pages, or the first level of the file

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <map>
#include <string>
#include <vector>
using namespace std;
using u8 = uint8_t; using u32 = uint32_t;

int const W = 15, H = 14;

// Movement per frame, see jump_table in game.asm.
int const DY[] = {-3,-3,-3,-3,-2,-2,-2,-1,-1,-1,-1,0,0, 1,1,1,2,2,2,3,3,3,4, 0, 1,1,1,2};
int const APEX = 13, LAST = 22, GROUND = 23, LEDGE = 24, LEDGE_TIME = 4, PHASES = 28;

struct Level {
	string name, hint;
	int folds = 1, most = 4;
	char c[H][W + 1];
};

using View = vector<u8>;                // Rows of the page that are visible, from the top.

struct Node { int parent; u8 x, y, phase, keys; short view; u8 action; };
// Actions: bits 0-1 direction, bit 2 jump; 128 + ... are stored in Fold.

struct Fold { u8 from, size; };         // size 0 = unfold

struct Solver {
	Level const* l;
	struct State { View rows; vector<Fold> stack; int back; vector<u32> ground; vector<int> seeds; bool queued = false; };
	vector<State> views;
	map<vector<u8>, int> index;
	vector<u32> air; vector<int> touched;
	vector<Node> nodes; vector<Fold> folds;     // folds[i] belongs to nodes[i] when action = 255
	int all_keys, start_x, start_y; int key_number[H][W];
	bool pinned[H];
	int goal = -1; long limit = 0; bool fast = false;

	int find_view(View const& rows, vector<Fold> const& stack, int back) {
		vector<u8> id;
		for (auto f : stack) id.push_back(f.from), id.push_back(f.size);
		auto it = index.find(id);
		if (it != index.end()) return it->second;
		State s; s.rows = rows; s.stack = stack; s.back = back; s.ground.assign(H * 113 * 8 / 32 + 1, 0);
		views.push_back(s); index[id] = views.size() - 1;
		return views.size() - 1;
	}
	bool ground_seen(State& s, int x, int row, int keys) {
		if (fast) x = (x + 2) / 8 * 8;      // Nearly the same place.
		int i = (row * 113 + x / 2) * 8 + keys;
		if (s.ground[i >> 5] >> (i & 31) & 1) return true;
		s.ground[i >> 5] |= 1u << (i & 31);
		return false;
	}
	// Returns the least number of folds, or -1.
	int solve(Level const& level, int max_folds, long max_nodes) {
		l = &level; limit = max_nodes; all_keys = 0; start_x = -1; goal = -1;
		views.clear(); index.clear(); nodes.clear(); folds.clear();
		int n = 0;
		for (int y = 0; y < H; y++) {
			pinned[y] = false;
			for (int x = 0; x < W; x++) {
				char c = l->c[y][x];
				if (c == 'S') start_x = x * 16, start_y = y;
				if (c == 'p') pinned[y] = true;
				if (c == 'k') key_number[y][x] = n, all_keys |= 1 << n++;
			}
		}
		if (start_x < 0 || n > 3) return -2;
		if (air.empty()) air.assign(113 * 256 * PHASES * 8 / 32, 0);
		View page; for (int i = 0; i < H; i++) page.push_back(i);
		int v = find_view(page, {}, -1);
		ground_seen(views[v], start_x, start_y, 0);
		nodes.push_back({-1, (u8)start_x, (u8)start_y, GROUND, 0, (short)v, 0}); folds.push_back({});
		views[v].seeds.push_back(0);
		vector<int> todo{v};
		for (int used = 0; used <= max_folds; used++) {
			// Everything that is possible without another fold.
			vector<int> grounded;               // Nodes from which the next fold can be made.
			vector<int> work = todo;
			for (size_t i = 0; i < work.size(); i++) {
				int w = work[i]; vector<int> reached;
				run(w, reached);
				if (goal >= 0) return used;
				if ((long)nodes.size() > limit) return -3;
				grounded.insert(grounded.end(), reached.begin(), reached.end());
				int back = views[w].back;
				if (back < 0) continue;
				for (int k : reached) enter(k, back, {0, 0});
				if (!views[back].seeds.empty()) work.push_back(back);
			}
			// Fold in all possible ways.
			vector<int> next;
			for (int k : grounded) {
				int w = nodes[k].view;
				if ((int)views[w].stack.size() >= l->folds) continue;
				int rows = views[w].rows.size();
				for (int from = 0; from < rows; from++) {
					for (int size = 1; size <= l->most && from + size <= rows; size++) {
						int r = views[w].rows[from + size - 1];
						if (r == nodes[k].y || pinned[r]) break;
						View q = views[w].rows; q.erase(q.begin() + from, q.begin() + from + size);
						auto s = views[w].stack; s.push_back({(u8)from, (u8)size});
						int t = find_view(q, s, w);
						enter(k, t, {(u8)from, (u8)size});
						if (!views[t].seeds.empty() && !views[t].queued) views[t].queued = true, next.push_back(t);
					}
				}
			}
			for (int t : next) views[t].queued = false;
			todo = next;
			if (todo.empty()) break;
		}
		return -1;
	}
	void enter(int from, int view, Fold f) {
		Node n = nodes[from];
		if (ground_seen(views[view], n.x, n.y, n.keys)) return;
		n.parent = from; n.view = view; n.action = 255;
		nodes.push_back(n); folds.push_back(f);
		views[view].seeds.push_back(nodes.size() - 1);
	}
	// The view in which the player moves.
	View now; int n; int view; u8 place[16];
	char cell(int row, int x) const {       // Row in the view + 1.
		if (row <= 0) return '#';
		if (row > n) return '.';
		return l->c[now[row - 1]][x >> 4];
	}
	void look(int v) {
		now = views[v].rows; n = now.size(); view = v;
		memset(place, 255, sizeof place);
		for (int i = 0; i < n; i++) place[now[i]] = i;
	}
	// Is there ground under a standing player?  Not always, after the page has changed.  They
	// can only fold if there is.
	bool supported(Node const& s) const {
		int r = place[s.y] + 2;
		return cell(r, s.x + 3) == '#' || cell(r, s.x + 12) == '#';
	}
	// One frame.  y is the position in the view + 16.  Returns 0 = dead, 1 = alive, 2 = at the door.
	int step(int& x, int& y, int& p, int& keys, int a) const {
		if (a >= 3) p = 0, y &= 0xF0;
		int dir = a % 3;
		int top = (y + 2) >> 4, bottom = (y + 15) >> 4;
		if (dir == 1 && x > 0 && cell(top, x + 1) != '#' && cell(bottom, x + 1) != '#') x -= 2;
		if (dir == 2 && x < 224 && cell(top, x + 14) != '#' && cell(bottom, x + 14) != '#') x += 2;
		if (p == GROUND) {
			if (cell((y >> 4) + 1, x + 3) != '#' && cell((y >> 4) + 1, x + 12) != '#') p = LEDGE;
		} else {
			int d = DY[p]; if (p == LEDGE + LEDGE_TIME - 1) p = APEX + LEDGE_TIME; else if (p != LAST) p++;
			y += d;
			if (d < 0) {
				int r = (y + 2) >> 4;
				if (cell(r, x + 3) == '#' || cell(r, x + 12) == '#') y = r * 16 + 14, p = APEX;
			} else if (d > 0) {
				int r = (y + 15) >> 4;
				if (cell(r, x + 3) == '#' || cell(r, x + 12) == '#') y = r * 16 - 16, p = GROUND;
			}
			if (y >= n * 16 + 12) return 0;
		}
		int feet = (y + 15) >> 4, head = (y + 2) >> 4;
		if (((y + 15) & 15) >= 8 && (cell(feet, x + 5) == '^' || cell(feet, x + 10) == '^')) return 0;
		if (head != feet && (cell(head, x + 5) == '^' || cell(head, x + 10) == '^')) return 0;
		int r = (y + 8) >> 4; char c = cell(r, x + 8);
		if (c == 'k') keys |= 1 << key_number[now[r - 1]][(x + 8) >> 4];
		return c == 'D' && keys == all_keys ? 2 : 1;
	}
	// Everything that the player can reach in a view.  Standing nodes have the row of the page
	// in y, flying ones the position in the view + 16.
	void run(int v, vector<int>& reached) {
		look(v);
		vector<int> queue; queue.swap(views[v].seeds);
		if (fast) return run_fast(queue, reached);
		for (size_t i = 0; i < queue.size() && goal < 0; i++) {
			Node s = nodes[queue[i]];
			bool standing = s.phase == GROUND;
			if (standing && supported(s)) reached.push_back(queue[i]);
			int y0 = standing ? place[s.y] * 16 + 16 : s.y;
			for (int a = 0; a < (s.phase >= GROUND ? 6 : 3); a++) {
				int x = s.x, y = y0, p = s.phase, keys = s.keys;
				int alive = step(x, y, p, keys, a);
				if (!alive) continue;
				Node t = {queue[i], (u8)x, (u8)y, (u8)p, (u8)keys, (short)v, (u8)a};
				if (p == GROUND) {
					t.y = now[(y >> 4) - 1];
					if (ground_seen(views[v], x, t.y, keys) && alive < 2) continue;
				} else {
					int k = ((x / 2 * 256 + y) * PHASES + p) * 8 + keys;
					if (air[k >> 5] >> (k & 31) & 1 && alive < 2) continue;
					air[k >> 5] |= 1u << (k & 31); touched.push_back(k >> 5);
				}
				nodes.push_back(t); folds.push_back({}); queue.push_back(nodes.size() - 1);
				if (alive == 2) { goal = nodes.size() - 1; break; }
			}
		}
		for (int k : touched) air[k] = 0;
		touched.clear();
	}
	// Only simple movements, without a path: jumps from the ground, with at most one change of the
	// direction.  A level may need fewer folds than this finds, but never more.
	void run_fast(vector<int>& queue, vector<int>& reached) {
		for (size_t i = 0; i < queue.size(); i++) {
			Node s = nodes[queue[i]]; if (supported(s)) reached.push_back(queue[i]);
			// Walk, or jump with one direction on the way up and another one on the way down.
			for (int a = 0; a < 12; a++) {
				if (a == 0 || a == 1 || a == 2) { if (!a) continue; }
				int x = s.x, y = place[s.y] * 16 + 16, p = GROUND, keys = s.keys, alive = 1, first = a % 3, later = a / 3 - 1;
				if (a < 3) {
					for (int before = -1; alive == 1 && p == GROUND && x != before && (before < 0 || x % 8);) before = x, alive = step(x, y, p, keys, a);
					for (int k = 0; alive == 1 && p != GROUND; k++) alive = step(x, y, p, keys, x % 16 ? a : 0);
				} else {
					alive = step(x, y, p, keys, first + 3);
					for (int k = 1; alive == 1 && p != GROUND; k++) alive = step(x, y, p, keys, k < 9 ? first : later);
				}
				if (alive == 2) { goal = queue[i]; return; }
				if (!alive) continue;
				int row = now[(y >> 4) - 1];
				if (ground_seen(views[view], x, row, keys)) continue;
				nodes.push_back({queue[i], (u8)x, (u8)row, GROUND, (u8)keys, (short)view, 0}); folds.push_back({});
				queue.push_back(nodes.size() - 1);
			}
		}
	}
	// The way to the door: Ffrom,size = fold, U = unfold, or for every frame: buttons, X, and the
	// position in the view + 16, or when standing, the row of the page + 256.
	string path() {
		vector<string> out;
		for (int k = goal; nodes[k].parent >= 0; k = nodes[k].parent) {
			char b[32];
			if (nodes[k].action == 255) {
				if (folds[k].size) snprintf(b, sizeof b, "F%d,%d", folds[k].from, folds[k].size); else strcpy(b, "U");
			} else snprintf(b, sizeof b, "%d/%d/%d", nodes[k].action, nodes[k].x, nodes[k].phase == GROUND ? 256 + nodes[k].y : nodes[k].y);
			out.push_back(b);
		}
		string s;
		for (size_t i = out.size(); i--;) s += out[i] + (i ? " " : "");
		return s;
	}
};

vector<Level> read(char const* file) {
	vector<Level> out; ifstream f(file); string line; int row = 0;
	while (getline(f, line)) {
		while (!line.empty() && (line.back() == '\r' || line.back() == ' ')) line.pop_back();
		if (line.empty() || line[0] == ';') continue;
		if (line[0] == '@') {
			Level l; char name[64]; memset(l.c, 0, sizeof l.c);
			int par; sscanf(line.c_str(), "@level %d %d %d %63[^\n]", &l.folds, &l.most, &par, name); l.name = name;
			out.push_back(l); row = 0;
		} else if (line[0] == '!') out.back().hint = line.substr(1);
		else if (row < H) { strncpy(out.back().c[row++], line.c_str(), W); }
	}
	return out;
}

// --- Search for new levels -----------------------------------------------------

struct Rng { u32 s; u32 next() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; } int operator()(int n) { return next() % n; } };

int main(int argc, char** argv) {
	Solver s;
	if (argc >= 3 && !strcmp(argv[1], "solve")) {
		for (auto& l : read(argv[2])) {
			s.fast = true; int simple = s.solve(l, 12, 60000000);
			s.fast = false; int r = s.solve(l, 12, 60000000);
			printf("%s|%d|%d|%s\n", l.name.c_str(), r, simple, r >= 0 ? s.path().c_str() : "");
		}
		return 0;
	}
	if (argc < 9) return 1;
	Rng rnd{(u32)atoi(argv[2]) * 2654435761u + 1};
	double seconds = atof(argv[3]); int folds = atoi(argv[4]), most = atoi(argv[5]), target = atoi(argv[6]), keys = atoi(argv[7]), pins = atoi(argv[8]);
	auto begin = chrono::steady_clock::now();
	auto time = [&] { return chrono::duration<double>(chrono::steady_clock::now() - begin).count(); };
	long nodes = folds > 1 ? 1500000 : 600000;

	auto fill = [&](Level& l, int x, int y, int w, int h, char c) {
		for (int j = max(y, 0); j < min(y + h, H); j++) for (int i = max(x, 0); i < min(x + w, W); i++) l.c[j][i] = c;
	};
	auto spot = [&](Level& l, char c) {         // Put it on a free cell above solid ground.
		for (int k = 0; k < 300; k++) {
			int x = rnd(W), y = rnd(H - 1);
			if (l.c[y][x] == '.' && l.c[y + 1][x] == '#') { l.c[y][x] = c; return true; }
		}
		return false;
	};
	auto remove = [&](Level& l, char c, bool all) { for (auto& r : l.c) for (int i = 0; i < W; i++) if (r[i] == c) { r[i] = '.'; if (!all) return; } };
	auto valid = [&](Level& l) {
		int n[128] = {};
		for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
			char c = l.c[y][x]; n[(int)c]++;
			if (c == '^' || c == 'S' || c == 'D' || c == 'k') if (y == H - 1 || l.c[y + 1][x] != '#') return false;
		}
		return n['S'] == 1 && n['D'] == 1 && n['k'] == keys && n['p'] <= pins && n['^'] <= 9;
	};
	auto mutate = [&](Level& l) {
		switch (rnd(13)) {
		case 0: case 1: case 2: fill(l, rnd(W + 2) - 2, 1 + rnd(H - 1), 2 + rnd(6), 1, '#'); break;
		case 3: case 4: fill(l, rnd(W), rnd(H), 1, 2 + rnd(5), '#'); break;
		case 5: case 6: fill(l, rnd(W + 2) - 2, rnd(H), 1 + rnd(5), 1 + rnd(3), '.'); break;
		case 7: fill(l, rnd(W), rnd(H), 1, 2 + rnd(4), '.'); break;
		case 8: spot(l, '^'); if (rnd(2)) spot(l, '^'); break;
		case 9: remove(l, 'S', true); spot(l, 'S'); break;
		case 10: remove(l, 'D', true); spot(l, 'D'); break;
		case 11: if (keys) { remove(l, 'k', !rnd(2)); for (int i = 0; i < 9; i++) { int n = 0; for (auto& r : l.c) for (int x = 0; x < W; x++) n += r[x] == 'k'; if (n < keys) spot(l, 'k'); } } break;
		case 12: if (pins) { if (rnd(2)) remove(l, 'p', false); int x = rnd(W), y = rnd(H); if (l.c[y][x] == '.') l.c[y][x] = 'p'; } break;
		}
	};
	auto messy = [&](Level& l) {                // Fewer corners look better.
		int n = 0;
		for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
			if (x && (l.c[y][x] == '#') != (l.c[y][x - 1] == '#')) n++;
			if (y && (l.c[y][x] == '#') != (l.c[y - 1][x] == '#')) n++;
			if (l.c[y][x] == '^' || l.c[y][x] == 'p') n += 2;
		}
		return n;
	};
	long tries = 0;
	auto rate = [&](Level& l) -> double {
		if (!valid(l)) return -1e9;
		s.fast = true; int r = s.solve(l, target, nodes); s.fast = false; tries++;
		if (r < 0) return -1e9;
		// Use the whole page, and put the start and the door far from each other.
		int used = 0, start = 0, door = 0;
		for (int y = 0; y < H; y++) {
			used += y < H - 1 && strstr(l.c[y], "##") != nullptr;
			if (strchr(l.c[y], 'S')) start = y;
			if (strchr(l.c[y], 'D')) door = y;
		}
		int looks = used * 30 + abs(start - door) * 12 - messy(l) * 4;
		return r * 1000 + looks;
	};
	int found = 0;
	while (time() < seconds) {
		Level best; best.folds = folds; best.most = most;
		for (auto& r : best.c) memcpy(r, "...............", W + 1);
		fill(best, 0, H - 1, W, 1, '#');
		if (argc > 9) best = read(argv[9])[0];
		double score = argc > 9 ? rate(best) : -1e9;
		for (int k = 0; k < 3000 && score < -1e8 && time() < seconds; k++) {
			Level l = best;
			for (int i = argc > 9 ? 1 + rnd(3) : 9; i--;) mutate(l);
			if (argc <= 9) remove(l, 'S', true), remove(l, 'D', true), remove(l, 'k', true), spot(l, 'S'), spot(l, 'D');
			for (int n = argc > 9 ? keys : 0; n < keys; n++) spot(l, 'k');
			double r = rate(l); if (r > score) score = r, best = l;
		}
		int stale = 0;
		while (time() < seconds && stale < 4000 && (score > target * 1000 - 300 || stale < 1500)) {
			Level l = best;
			for (int i = 1 + rnd(4); i--;) mutate(l);
			double r = rate(l);
			if (r >= score) { if (r > score) stale = 0; score = r; best = l; } else stale++;
		}
		fprintf(stderr, "%.0f after %ld at %.0fs\n", score, tries, time());
		// The exact solver takes much longer, so only ask it now.
		if (score < target * 1000 - 300 || s.solve(best, target, 60000000) < target) continue;
		printf("@level %d %d %d S%s-%d %.0f %ld\n", folds, most, target, argv[2], ++found, score, tries);
		for (auto& r : best.c) printf("%s\n", r);
		fflush(stdout);
	}
}
