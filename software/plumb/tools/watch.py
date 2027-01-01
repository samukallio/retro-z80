"""Watch the bot play PLUMB BOB in a window, without sound.

  python tools/watch.py [reaction delay in frames] [seed] [first stage]

Up and down change the speed, space pauses, and escape quits.  Needs Pillow.
"""
import random, sys, time
from bot import *


def player(m, seed, delay, first=0):
    """Yields the buttons for every frame, including those for the menus."""
    rng = random.Random(seed)
    press = lambda n: (A if i % 25 < 3 else 0 for i in range(n))
    for _ in range(90 + seed * 7 % 50): yield 0
    while True:
        yield A
        yield A
        if first: m.poke("stage", first - 1); m.poke("rows_left", 1)
        bot = Bot(rng, delay, 0.004 if delay < 6 else 0.02)
        for i in range(3): m.poke("perk_choice", 0, i)
        while m.b("hp"):
            if m.b("perk_choice") or m.b("perk_choice", 1):
                stage, pick, n = m.b("stage"), rng.randrange(3), 0
                while m.b("stage") == stage:
                    n += 1
                    if n > 100: yield A if n % 20 < 3 else 0
                    else: yield DOWN if n > 60 and n % 10 < 3 and m.b("cursor") < pick else 0
                for i in range(3): m.poke("perk_choice", 0, i)
                bot.hist.clear()
            elif m.b("in_shop"):
                # Repair what is possible, and go on.
                for _ in range(80): yield 0
                while m.b("in_shop"):
                    want = 0 if m.b("hp") < m.b("hp_max") and m.w("gems") >= 0x20 else 4
                    c = m.b("cursor")
                    for i in range(40): yield (A if c == want else DOWN if c < want else UP) if i < 3 else 0
                bot.hist.clear()
            elif m.b("boss_phase") == 3 and m.b("tail_rows") >= 20 and m.b("area") == 3:
                # Look at the ending, and then dig deeper.
                for _ in range(250): yield 0
                while not m.b("in_shop"): yield from press(25)
            else: yield bot.decide(m)
        # Game over: back to the title, and once more.
        for _ in range(250): yield 0
        yield from press(25)
        for _ in range(150): yield 0


def main():
    import tkinter
    from PIL import Image, ImageTk
    a = [int(x) for x in sys.argv[1:]] + [None] * 3
    delay = 5 if a[0] is None else a[0]
    seed = random.randrange(1, 10000) if a[1] is None else a[1]
    m = new(seed)
    buttons = player(m, seed, delay, a[2] or 0)
    top = tkinter.Tk(); top.resizable(False, False)
    label = tkinter.Label(top, bg="black", bd=0); label.pack()
    state = dict(speed=1, paused=False, due=time.perf_counter())

    def title():
        top.title("Plumb Bob - bot, delay %d, seed %d, speed %dx%s" % (delay, seed, state["speed"], " (paused)" if state["paused"] else ""))

    def speed(f): state["speed"] = max(1, min(16, int(state["speed"] * f))); title()
    def pause(e): state["paused"] = not state["paused"]; title()

    def update():
        now = time.perf_counter(); step = 0.02 / state["speed"]
        if state["paused"] or now - state["due"] > 0.2: state["due"] = now      # Do not try to catch up.
        drawn = False
        while state["due"] < now:
            m.frame(next(buttons)); state["due"] += step; drawn = True
        if drawn:
            state["image"] = ImageTk.PhotoImage(Image.fromarray(m.image() * 255).resize((768, 768), 0))
            label.config(image=state["image"])
        top.after(5, update)

    top.bind("<Up>", lambda e: speed(2)); top.bind("<Down>", lambda e: speed(0.5))
    top.bind("<space>", pause); top.bind("<Escape>", lambda e: top.destroy())
    title(); update(); top.mainloop()


if __name__ == "__main__":
    main()
