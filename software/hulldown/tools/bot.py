"""A simple player for the tests: it drives to the nearest tank, leads it, and dodges."""
import math
from play import A, B, LEFT, RIGHT, UP, DOWN, signed, enemies

DYING = 6


class Bot:
    time = 0

    def act(s, m):
        s.time += 1
        alive = [e for e in enemies(m) if e.state != DYING]
        if not alive: return 0
        e = min(alive, key=lambda e: e.distance + (0 if e.cover < 2 else 9000))
        steps = e.distance / 320; h = e.heading / 65536 * 2 * math.pi
        x, z = e.x + e.speed * steps * math.sin(h), e.z + e.speed * steps * math.cos(h)
        error = signed(int(math.atan2(x, z) / (2 * math.pi) * 65536 - m.w("cam_heading")))
        keys = RIGHT if error > 120 else LEFT if error < -120 else 0
        if e.cover < 2:
            if abs(error) < 1500 and not (e.speed > 40 and e.distance < 7000): keys |= B
            if abs(error) < max(150, 1e6 / e.distance) and not m.b("reload"): keys |= A
        if m.b("reload") > 20 and any(q.aim > 12 for q in alive): keys |= DOWN if s.time // 70 % 2 else UP
        elif e.distance > 14000 or e.cover == 2 and e.distance > 5000: keys |= UP if abs(error) < 6000 else 0
        return keys
