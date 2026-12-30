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
