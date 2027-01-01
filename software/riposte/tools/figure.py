"""Draws the fencers: legs and bodies from a few numbers per pose, and their heads.

  python tools/figure.py [file.png]     Save a picture of all poses

All positions are in pixels from the hip, with x to the front and y up.  The blade is not a part of
the pictures: the game draws it as a line.  Every picture is cut into strips, see strips().
"""
import math, sys
import numpy as np

THIGH, SHIN, FOOT = 26, 26, 14
TORSO, UPPER_ARM, FOREARM = 31, 16, 16
SCALE = .93                                 # All numbers below are for a figure of 1
BLADE = 48 / SCALE
X0, Y0, W, H = 64, 90, 128, 160             # Origin and size of the canvas


class Canvas:
    def __init__(s):
        s.on = np.zeros((H, W), bool); y, x = np.mgrid[:H, :W]
        s.x = (x - X0 + .5) / SCALE; s.y = (Y0 - y - .5) / SCALE

    def capsule(s, a, b, ra, rb):
        """Distance to a thick line with these radii at its ends."""
        (ax, ay), (bx, by) = a, b; dx, dy = bx - ax, by - ay; n = dx * dx + dy * dy or 1e-9
        t = np.clip(((s.x - ax) * dx + (s.y - ay) * dy) / n, 0, 1)
        return np.hypot(s.x - ax - t * dx, s.y - ay - t * dy) - (ra + (rb - ra) * t)

    def add(s, *shapes, gap=1.2):
        """Draw shapes as one part, with a black line around it where it covers something."""
        d = np.minimum.reduce(shapes); s.on &= d > gap; s.on |= d <= 0

    def cut(s, d): s.on &= d > 0


def turn(p, angle, n):
    """The point n pixels from p.  0 is up, 90 is to the front."""
    a = math.radians(angle); return p[0] + math.sin(a) * n, p[1] + math.cos(a) * n


def joint(a, b, la, lb, side):
    """Where a limb from a to b bends: to the left of the line for side = 1, or to the right for -1."""
    dx, dy = b[0] - a[0], b[1] - a[1]; d = math.hypot(dx, dy); m = min(d, la + lb - .2)
    u = (la * la - lb * lb + m * m) / (2 * m); h = math.sqrt(max(0, la * la - u * u))
    return a[0] + dx / d * u - dy / d * h * side, a[1] + dy / d * u + dx / d * h * side


def legs(p):
    """p: height of the hip, then for the rear and the front foot: x, height, angle of the heel."""
    h, rx, ry, ra, fx, fy, fa, bend = p; c = Canvas(); h = round(h * SCALE) / SCALE
    for x, y, angle, side, rear in (rx, ry, ra, -1, 1), (fx, fy, fa, 1, 0):
        hip = (-2, 0) if rear else (2, 0)
        ankle = (x, y - h + 6)
        # The rear foot points to the side, and looks shorter.
        knee = joint(hip, ankle, THIGH, SHIN, bend if rear else side)
        n = 8 if rear else FOOT - 4; d = -1 if rear else 1
        a = math.radians(angle); toe = ankle[0] + math.cos(a) * n * (1 if not rear else -.6), ankle[1] - 3.2 - math.sin(a) * n
        heel = ankle[0] - 2.2 * (1 if not rear else -1.6), ankle[1] - 3.2
        c.add(c.capsule(hip, knee, 7.4, 5.2), c.capsule(knee, ankle, 5.0, 2.7), c.capsule(ankle, heel, 2.6, 2.8),
              c.capsule(heel, toe, 2.8, 2.3), c.capsule(ankle, toe, 2.6, 2.2))
        # The end of the breeches, and the shoe
        t = lambda k: (knee[0] + (ankle[0] - knee[0]) * k, knee[1] + (ankle[1] - knee[1]) * k)
        vx, vy = ankle[0] - knee[0], ankle[1] - knee[1]; l = math.hypot(vx, vy); nx, ny = -vy / l, vx / l
        for k in .3, .93:
            q = t(k); c.cut(c.capsule((q[0] - nx * 8, q[1] - ny * 8), (q[0] + nx * 8, q[1] + ny * 8), .55, .55))
    return c.on


def body(p, arm=True):
    """p: lean, hand x, y, angle of the blade, and of the rear arm: upper arm, forearm, hand."""
    lean, hx, hy, blade, u, f, w = p; c = Canvas()
    neck = turn((0, 2), lean, TORSO); chest = turn((0, 2), lean, TORSO - 9); waist = turn((0, 2), lean, 8)
    shoulder = turn(chest, lean + 90, 3); shoulder = (shoulder[0], shoulder[1] + 2); back = turn(chest, lean - 90, 4)
    e = turn(back, u, UPPER_ARM); h = turn(e, f, FOREARM - 2); t = turn(h, w, 5)
    c.add(c.capsule(back, e, 5.2, 4.2), c.capsule(e, h, 4.0, 2.7)); c.add(c.capsule(h, t, 2.6, 1.8), gap=1)
    c.add(c.capsule(turn(chest, lean + 90, 1), waist, 9.4, 7.2), c.capsule(waist, (0, 3), 7.2, 7.6), c.capsule(chest, neck, 7, 4.5))
    if not arm: return c.on
    hand = (hx, hy); elbow = joint(shoulder, hand, UPPER_ARM, FOREARM, -1)
    c.add(c.capsule(shoulder, elbow, 5.2, 4.3), c.capsule(elbow, hand, 4.1, 3.0))
    # Cuff of the glove, and the guard of the weapon
    q = (elbow[0] + (hand[0] - elbow[0]) * .55, elbow[1] + (hand[1] - elbow[1]) * .55)
    vx, vy = hand[0] - elbow[0], hand[1] - elbow[1]; l = math.hypot(vx, vy); nx, ny = -vy / l * 7, vx / l * 7
    c.cut(c.capsule((q[0] - nx, q[1] - ny), (q[0] + nx, q[1] + ny), .5, .5))
    g = turn(hand, blade, 4.5); a, b = turn(g, blade + 90, 4.2), turn(g, blade - 90, 4.2)
    c.add(c.capsule(a, b, 1.5, 1.5), gap=1)
    c.on[Y0 - 1:] = False                       # A dark belt between the body and the legs
    return c.on


def head(kind):
    """Origin at the neck."""
    c = Canvas(); o = (2, 9.5)
    c.add(c.capsule((1, 0), (3, 2), 4.5, 4.5))                      # Bib
    if kind == "mask" or kind in HEADS:
        c.add(c.capsule((1, 9), (2.5, 8), 8.2, 7.6), c.capsule((3, 8), (5, 3), 6, 4.2))
        c.cut(c.capsule((5.4, 10), (6.4, 5), 3.3, 2.2))              # The mesh in front of the face
    HEADS.get(kind, lambda c: None)(c)
    return c.on


def _band(c): c.cut(c.capsule((-9, 9), (-2, 14.5), .8, .8)); 
def _tail(c): c.add(c.capsule((-7, 12), (-15, 9), 2.6, 2.4), c.capsule((-15, 9), (-18, 0), 2.4, .8))
def _plume(c): c.add(c.capsule((0, 17), (-6, 24), 2, 3), c.capsule((-6, 24), (-15, 21), 3, 2.6), c.capsule((-15, 21), (-19, 13), 2.4, 1))
def _hat(c): c.add(c.capsule((-10, 15), (13, 15.5), 1.5, 1.2), c.capsule((-3, 18), (4, 18), 5, 5))
def _bow(c): c.add(c.capsule((-7, 14), (-14, 19), 1.5, 3.4), c.capsule((-7, 14), (-15, 9), 1.5, 3.4))
def _horns(c): c.add(c.capsule((2, 15), (-2, 22), 2.4, 1), c.capsule((-2, 22), (2, 27), 1.2, .6)); c.add(c.capsule((-4, 15), (-10, 20), 2.4, 1), c.capsule((-10, 20), (-9, 26), 1.2, .6))
def _crest(c):
    for i in range(6): a = -60 + i * 19; c.add(c.capsule(turn((1, 9), a, 7), turn((1, 9), a, 14), 2, 1.2), gap=.6)
def _crown(c): c.add(c.capsule((-5, 17), (7, 17), 2, 2), *[c.capsule((x, 17), (x, 23), 1.7, .5) for x in (-5, 1, 7)])
HEADS = dict(plain=lambda c: None, band=_band, tail=_tail, plume=_plume, hat=_hat, bow=_bow, horns=_horns, crest=_crest, crown=_crown)

# --- Poses -------------------------------------------------------------------

#      hip  rear: x  y  angle  front: x  y  angle  rear knee
GUARD = (43, -22, 0, 0, 20, 0, 0, -1)
LUNGE = (25, -50, 0, 0, 35, 0, 0, -1)
STAND = (55, -5, 0, 0, 5, 0, 0, 1)
KNEEL = (25, -24, 0, 0, 14, 0, 0, 1)


def mix(a, b, t, **change): return tuple(x + (y - x) * t for x, y in zip(a, b))


# A step to the front is STEP1 to STEP5 and GUARD, and one to the back is the same in reverse.
LEGS = dict(
    guard=GUARD,
    step1=(42.5, -24.7, 0, 0, 22.6, 3, 8, -1),
    step2=(42, -27.3, 0, 0, 25.4, 2, 10, -1),
    step3=(41, -30, 0, 0, 28, 0, 0, -1),
    step4=(42, -27.3, 2, -8, 25.3, 0, 0, -1),
    step5=(42.5, -24.7, 2, -8, 22.7, 0, 0, -1),
    lunge1=(41, -26, 0, 0, 27, 6, 18, -1),
    lunge2=(36, -34, 0, 0, 34, 7, 22, -1),
    lunge3=(30, -43, 0, 0, 37, 3, 16, -1),
    lunge4=LUNGE,
    rise1=(31, -44, 1, -6, 30, 0, 0, -1),
    rise2=(37, -34, 3, -8, 25, 0, 0, -1),
    rise3=(41, -27, 2, -6, 21, 0, 0, -1),
    hit1=(42, -23, 0, 0, 17, 3, 10, -1),
    hit2=(40, -29, 0, 0, 12, 6, 20, -1),
    hit3=(41, -27, 0, 0, 14, 0, 0, -1),
    up1=(48, -15, 0, 0, 12, 1, 0, -1),
    up2=(53, -8, 1, 0, 8, 0, 0, 1),
    stand=STAND,
    jump1=(60, -5, 6, -25, 6, 4, -20, 1),
    jump2=(65, -7, 13, -30, 8, 9, -25, 1),
    kneel1=(42, -14, 2, -10, 11, 0, 0, 1),
    kneel2=KNEEL,
)

#       lean hand x  y  blade  rear arm
HIGH = (0, 27, 20, 82, -75, 5, 60)
LOW = (5, 27, 12, 98, -80, 0, 60)
HIGH_OUT = (14, 43, 28, 91, -85, -35, 20)
LOW_OUT = (20, 42, 14, 101, -85, -35, 20)
HIGH_LUNGE = (24, 46, 31, 88, -108, -112, -105)
LOW_LUNGE = (28, 46, 20, 90, -108, -112, -105)
HIGH_PARRY = (-4, 25, 24, 14, -70, 8, 60)
LOW_PARRY = (4, 26, 14, 160, -72, 8, 60)
HIT = (-16, 20, 8, 125, -60, -20, 10)
DOWN = (0, 16, 2, 140, -168, -178, 180)
SALUTE = (0, 13, 32, 2, -165, -175, -170)
CHEER = (-6, 16, 52, 20, -40, -20, 0)

BODIES = dict(
    high=HIGH, line1=mix(HIGH, LOW, .25), line2=mix(HIGH, LOW, .5), line3=mix(HIGH, LOW, .75), low=LOW,
    high_rest=(1, 26.5, 19, 81, -74, 8, 64), low_rest=(6, 26.5, 11, 99, -78, 3, 64),
    high_out1=mix(HIGH, HIGH_OUT, .4), high_out2=mix(HIGH, HIGH_OUT, .75), high_out3=HIGH_OUT,
    low_out1=mix(LOW, LOW_OUT, .4), low_out2=mix(LOW, LOW_OUT, .75), low_out3=LOW_OUT,
    out_change=(17, 42, 20, 104, -85, -35, 20),
    high_lunge1=mix(HIGH_OUT, HIGH_LUNGE, .5), high_lunge2=HIGH_LUNGE,
    low_lunge1=mix(LOW_OUT, LOW_LUNGE, .5), low_lunge2=LOW_LUNGE,
    high_parry1=mix(HIGH, HIGH_PARRY, .55), high_parry2=HIGH_PARRY, high_parry3=(-6, 22, 25, 2, -66, 10, 62),
    low_parry1=mix(LOW, LOW_PARRY, .55), low_parry2=LOW_PARRY, low_parry3=(2, 23, 15, 172, -68, 10, 62),
    high_beaten1=(18, 40, 36, 52, -100, -90, -80), high_beaten2=(8, 31, 37, 24, -95, -60, -40),
    low_beaten1=(18, 41, 16, 130, -100, -90, -80), low_beaten2=(8, 32, 12, 152, -95, -60, -40),
    hit1=mix(HIGH, HIT, .5), hit2=HIT, hit3=(-10, 22, 2, 138, -90, -60, -20),
    down=DOWN, salute1=(0, 20, 14, 70, -165, -175, -170), salute2=(0, 16, 26, 25, -165, -175, -170), salute3=SALUTE,
    cheer1=mix(SALUTE, CHEER, .5), cheer2=CHEER, cheer3=(-4, 18, 50, 35, -20, -35, -10),
    bow1=(14, 16, 0, 145, -160, -168, -175), bow2=(32, 15, -4, 150, -150, -160, -170),
)


def strips(on):
    """Cut a picture into strips: row, left, right (from the origin), and the changes of both in the rows below."""
    out, active = [], []
    for r in range(H):
        row = on[r].astype(int); e = np.flatnonzero(np.diff(np.r_[0, row, 0])); runs = list(zip(e[::2], e[1::2] - 1)); now = []
        for s in active:
            l, x = s["now"]; best = None
            for q in runs:
                d = q[0] - l, q[1] - x
                if all(-8 <= k <= 7 for k in d) and q[0] <= x + 1 and q[1] >= l - 1 and (best is None or sum(map(abs, d)) < best[0]): best = sum(map(abs, d)), q, d
            if best: runs.remove(best[1]); s["now"] = best[1]; s["rows"].append(best[2]); now.append(s)
        for q in runs: s = dict(top=r - Y0, left=q[0] - X0, right=q[1] - X0, now=q, rows=[]); out.append(s); now.append(s)
        active = now
    return out


def pack(on):
    """A picture as bytes.

    First the row of its top, how many groups of 4 rows it has, and the first and last column in each.
    Then how many strips, and for each of them row, left, right, number of rows, and the changes of both in the rows below,
    4 bits each.
    """
    rows = np.nonzero(on.any(1))[0]; top, n = rows[0], (rows[-1] - rows[0]) // 4 + 1; out = [top - Y0 & 255, n]
    for g in range(n): c = np.nonzero(on[top + g * 4:top + g * 4 + 4].any(0))[0]; out += [c[0] - X0 & 255, c[-1] - X0 & 255]
    all_strips = strips(on); out.append(len(all_strips))
    for s in all_strips: out += [s["top"] & 255, s["left"] & 255, s["right"] & 255, len(s["rows"]) + 1] + [(a & 15) << 4 | b & 15 for a, b in s["rows"]]
    return [int(k) for k in out]


def front(on, low, high):
    """The pixel furthest to the front between these heights."""
    return int(np.nonzero(on[Y0 - high:Y0 - low].any(0))[0].max()) - X0


def legs_frame(p):
    """Height of the hip, columns needed behind it, front foot, front of the thigh, and the picture."""
    on = legs(p); behind = X0 - np.flatnonzero(on.any(0))[0]
    return [round(p[0] * SCALE), max(40, int(behind) + 1), round(p[4] * SCALE), front(on, -8, 0)] + pack(on)


def body_frame(p):
    """Neck x, y, front of the head and of the chest, guard x, y, blade x, y (up), and the picture."""
    neck = turn((0, 2), p[0], TORSO); g = turn(p[1:3], p[3], 5); tip = turn(g, p[3], BLADE); bare = body(p, False)
    neck, g, tip = (tuple(round(k * SCALE) for k in q) for q in (neck, g, tip))
    v = [*neck, neck[0] + 9, front(bare, 8, 24), *g, tip[0] - g[0], tip[1] - g[1]]
    return [round(k) & 255 for k in v] + pack(body(p))


def picture(legs_name, body_name, head_name="plain", blade=True):
    """All of it in a field of 170 x 170, with the floor below row 160, and the hip in column 60."""
    im = np.zeros((170, 170), np.uint8); l, u = LEGS[legs_name], BODIES[body_name]; oy, ox = 160 - round(l[0] * SCALE), 60
    def paste(a, dx=0, dy=0): y, x = np.nonzero(a); im[np.clip(y - Y0 + oy - dy, 0, 169), np.clip(x - X0 + ox + dx, 0, 169)] = 1
    f = [k - 256 if k > 127 else k for k in body_frame(u)[:8]]
    paste(legs(l)); paste(body(u)); paste(head(head_name), f[0], f[1])
    if blade:
        for t in np.linspace(0, 1, 200):
            x, y = ox + f[4] + f[6] * t, oy - 1 - f[5] - f[7] * t; im[int(y):int(y) + 2, int(x)] = 1
    im[160] = 1
    return im


if __name__ == "__main__":
    from PIL import Image
    ims = [picture(l, "down" if l in ("stand", "up2") else "cheer2" if "jump" in l else "bow2" if "kneel" in l else "high_lunge2" if "lunge" in l else "high") for l in LEGS]
    ims += [picture("lunge4" if "lunge" in b or "beaten" in b else "stand" if b in ("down", "bow1", "bow2") or "salute" in b or "cheer" in b else "guard", b) for b in BODIES]
    ims += [picture("guard", "high", h)[:, ::-1] for h in HEADS]
    while len(ims) % 10: ims.append(ims[0] * 0)
    out = np.vstack([np.hstack(ims[i:i + 10]) for i in range(0, len(ims), 10)]) * 255
    Image.fromarray(out.astype(np.uint8)).save(sys.argv[1])
    n = [sum(len(f(p)) for p in d) for f, d in ((legs_frame, LEGS.values()), (body_frame, BODIES.values()), (lambda h: pack(head(h)), HEADS))]
    print("bytes: legs %d, bodies %d, heads %d, together %d" % (*n, sum(n)))
