"""A simple player for the tests: it drives to the nearest tank or to the goal, leads its target, and dodges."""
import math
from play import A, B, LEFT, RIGHT, UP, DOWN, signed, enemies

DYING, SITE = 7, 6
DESTROY, DEFEND, CONVOY, SCOUT, RAID = range(5)


class Bot:
    time = 0

    def act(s, m):
        s.time += 1
        goal = m.b("goal"); everything = [e for e in enemies(m, 4) if e.state != DYING]
        alive = [e for e in everything if e.state != SITE]; site = next((e for e in everything if e.state == SITE), None)
        if goal == SCOUT and site:
            # Drive there, and shoot at what is ahead.
            if site.distance < 1200: return 0 if m.b("speed") in (0, 1, 255) else 0
            e = site; near = [q for q in alive if q.cover < 2 and q.distance < 9000]
            if near: e = min(near, key=lambda q: q.distance)
        elif goal == RAID and site:
            near = [q for q in alive if q.cover < 2 and q.distance < 14000]
            e = site if site.distance < 9000 or not near else min(near, key=lambda q: q.distance)
        elif not alive: return 0
        else:
            trucks = m.sym["kind_truck"]
            e = min(alive, key=lambda e: e.distance + (0 if e.cover < 2 else 9000) - (12000 if e.kind == trucks else 0))
        steps = e.distance / 320; h = e.heading / 65536 * 2 * math.pi
        x, z = e.x + e.speed * steps * math.sin(h), e.z + e.speed * steps * math.cos(h)
        error = signed(int(math.atan2(x, z) / (2 * math.pi) * 65536 - m.w("cam_heading")))
        keys = RIGHT if error > 120 else LEFT if error < -120 else 0
        if e.cover < 2:
            if abs(error) < 1500 and not (e.speed > 40 and e.distance < 7000): keys |= B
            if abs(error) < max(150, 1e6 / e.distance) and not m.b("reload") and not (e is site and goal == SCOUT): keys |= A
        if m.b("reload") > 20 and any(q.aim > 12 for q in alive): keys |= DOWN if s.time // 70 % 2 else UP
        elif e is site and goal == SCOUT or e.distance > 14000 or e.cover == 2 and (e.distance > 5000 or e is site): keys |= UP if abs(error) < 6000 else 0
        return keys
