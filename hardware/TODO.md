# Hardware TODO

Ideas for the next revision of the console PCB (Rev B).

## Let software disable the NMI

The NMI at the start of the vertical blanking interval cannot be turned off, so the startup code needs a working NMI handler and stack while it is still copying the ROM into RAM. A bit in the control register that disables the NMI would solve this, and would let a program finish its setup before the first NMI. It would also make a 32K ROM easier to support.

Schematic and PCB:

* Connect U17 pin 9 (Q3, control register bit 3) to U10 pin 10, which is currently grounded.
* Add a 4.7k&Omega; pull-up resistor from `/NMI` (U10 pin 17, U3 pin 17) to +5V.

Video timing PLD (U10):

```
pin 10 = NMIDIS;        /* Control register bit 3. */

V8.OE = !NMIDIS;
```

* `V8` itself cannot be gated, because the line counter and the video timing depend on it, and there is no free output for a separate `/NMI`. Turning off the output driver works, because the feedback of a registered output comes from the flip-flop and not from the pin. This has not been compiled or simulated yet.
* With 1 as the disabled state, the same PLD also works on Rev A boards, where pin 10 is grounded and the NMI is always enabled.

Software:

* The control register has no reset, so the startup code must write `$08` to port `$08` before the first NMI, which comes about 16ms after a reset.
* Enabling the NMI during the vertical blanking interval triggers one immediately.
* All other writes to the control register, such as those in the sound code, must preserve the bit.

The emulator and the hardware README also need to be updated.

## Horizontal blank interrupt

An interrupt after every visible scanline would let a program set the VRAM scan position for each line separately, by doing a dummy read from VRAM before the next line starts. This allows fixed status bars, parallax scrolling, vertical stretching, repeated or mirrored lines, and wave effects. Horizontal movement is in steps of 8 pixels, since the VRAM address counts whole bytes.

Schematic and PCB:

* Connect `/SCAN` (U10 pin 15, U11 pin 15) to U8 pin 2, which is currently grounded.
* Connect U8 pin 18, which is currently unused, to `/INT` (U3 pin 16), and disconnect `/INT` from +5V.
* Add a 4.7k&Omega; pull-up resistor from `/INT` to +5V.

Address decoder PLD (U8):

```
pin 2  = !SCAN;
pin 18 = !INT;

/* Set during the visible part of a line, until the CPU acknowledges it. */
INT.D  = SCAN # (INT & !(IORQ & !RD & !WR));

/* Only show it to the CPU once the visible part has ended. */
INT.OE = !SCAN;
```

* The CPU acknowledges an interrupt by activating `/IORQ` without `/RD` or `/WR`. On a normal I/O access, `/IORQ` and `/RD` or `/WR` become active almost at the same time. Check that the PLD cannot mistake this for an acknowledge.
* `/SCAN` stays inactive during the vertical blanking interval, so there are exactly 256 interrupts per frame.
* The same PLD should also work on Rev A boards, where pin 2 is grounded and the output therefore stays off.
* This has not been compiled or simulated yet.

Software:

* There are 256 clock cycles between the visible parts of two lines. In interrupt mode 1, the dummy read can be done after about 105 cycles. A short handler takes about 150 of the 512 cycles of each line in total (estimated).
* The interrupt after line N sets the address for line N + 1. The NMI handler sets the address for line 0, and starts over from the first line.
* The rest of the program still cannot access the VRAM during the visible part of the frame, because this moves the scan position.
* Interrupts can only be disabled for a short time. A late interrupt affects one line, and a missed one shifts the rest of the frame.
* Code that uses the stack pointer to read data needs a handler that repairs the two bytes overwritten by the return address, like the NMI handler of Shrike does.
* Programs that never enable interrupts are not affected.

The emulator and the hardware README also need to be updated.
