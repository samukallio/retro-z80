"""A simple driver: looks at the variables of the game, and holds the buttons like a person would."""
from play import A, B, LEFT, RIGHT, START


PLAYER_AT = 2.0          # Blocks from the front of the picture to the car


def signed(v): return v - 256 if v > 127 else v


class Bot:
    """skill is how much of the possible speed it uses in curves (1 = all of it)."""
    def __init__(s, m, skill=1.0): s.m, s.skill = m, skill

    def cars(s):
        """Distance in blocks and position of all cars in front."""
        m, c = s.m, s.m.sym["cars"]
        pos = m.b("pos", 1) / 256 + m.w("pos", 2) + PLAYER_AT; out = []
        for i in range(12):
            r = m.ram[c + 8 * i:c + 8 * i + 8].tolist()
            if r[6] != 255: out.append((r[0] / 256 + r[1] + 256 * r[2] - pos, signed(r[4]), r[3]))
        return out

    def buttons(s):
        m = s.m; x = signed(int(m.ram[m.sym["player_x"] + 1])); speed = int(m.ram[m.sym["speed"] + 1])
        block = m.b("pos", 2); track = m.ram[0x3F00:0x3F40]
        curve = [signed(int(track[(block + 2 + i) & 63])) for i in range(14)]
        # Steering moves the car by up to 248 per frame, and a curve by 0.625 * curve * speed.
        worst = max(abs(c) for c in curve[:10]); fastest = 236 / (.625 * worst) * s.skill if worst else 99
        # The lane with the most room in front; changing to it costs something.
        cars = [c for c in s.cars() if -.7 < c[0] < 16]
        def room(t):
            first = min([c[0] for c in cars if abs(c[1] - t) < 20 and c[2] < max(speed, 50) + 2] + [16])
            return first - abs(t - x) / 12
        target = max((-28, 0, 28), key=room)
        b = B if speed > fastest + 3 else A if speed < fastest else 0
        # No room: stay behind the car instead of driving into it.
        if any(0 < c[0] < 1 + (speed - c[2]) / 12 and abs(c[1] - x) < 17 and c[2] < speed for c in cars): b = B
        drift = -.625 * curve[0] * speed * 8 / 256           # Where the curve moves it in 8 frames
        steering = m.w("steering"); steering -= 65536 * (steering > 32767)
        aim = x + drift + steering * 6 / 256
        return b | (RIGHT if aim < target - 3 else LEFT if aim > target + 3 else 0)
