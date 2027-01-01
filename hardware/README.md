# Hardware Design

<p align=center>
  <img src="https://github.com/samukallio/retro-z80/blob/main/media/block-diagram.png?raw=true">
</p>

This document describes the hardware design of the machine in detail. Aside from the Z80 CPU, the design uses common 55ns SRAM and 150ns EEPROM memory chips, 74HC and 74AHC series chips for simple glue logic, and ATF22V10C-10PU programmable logics (PLDs) for more complex timing and control logic. The use of PLDs in particular makes the design relatively compact: the breadboard prototype fits on four 63-row solderless breadboards. The ATF22V10 is compatible with the (discontinued) Lattice GAL22V10 introduced in the 1980s. All of the chips used in the project are roughly contemporaneous, which was one of the design goals of the project.

For schematics, see the KiCad project under `kicad/console/`. It consists of a main sheet with the base system, a video sheet, and a peripheral sheet, which are connected together in the top-level sheet. The top-level sheet also contains the power supply. SVG renders are available for the top level (`console.svg`), the main sheet (`console-main.svg`), the video sheet (`console-video.svg`), and the peripheral sheet (`console-peripheral.svg`). The KiCad project also contains a finished PCB design (see [PCB](#pcb)).

The KiCad project for the PCB of the controllers is under `kicad/gamepad/`. The projects for the optional cartridge slot and for the cartridges are under `kicad/cartridge_deck/` and `kicad/cartridge/` (see [Cartridges](#cartridges)).

The logic functions performed by the PLDs are expressed in a programming language called CUPL (see the `.pld` files under `cupl/`). These logic description files are compiled into fuse maps (`.jed` files) using the WinCUPL tool, [available for free](https://www.microchip.com/en-us/development-tool/wincupl) from Microchip. The fuse maps are then programmed into an ATF22V10 similar to programming an EEPROM. Both commerical and open source programmers exist for these chips.

## Base System

The base system is a basic Z80 design with ROM, RAM, and address decoding for memory and I/O.

### ROM, RAM, and memory address decoding

The system has an 8K or 32K EEPROM (AT28C64B or AT28C256), a 32K SRAM (AS6C62256), and 8K of VRAM. An ATF22V10C programmable logic (PLD) decodes address lines A14 and A15 to select between them (see `cupl/address_decoder.pld`). The same PLD also generates wait states, and the read and write signals for the I/O devices.

| Address | Read | Write | Select signal |
| --- | --- | --- | --- |
| `$0000-$3FFF` | Lower 16K of the ROM after a reset, RAM once the shadowing is disabled | RAM | `/ROMSEL`, `/RAMSEL` |
| `$4000-$7FFF` | RAM | RAM | `/RAMSEL` |
| `$8000-$BFFF` | Upper 16K of the ROM | Nothing | `/ROMSEL` |
| `$C000-$DFFF` | VRAM | VRAM | `/VRAMSEL` |
| `$E000-$FFFF` | VRAM (mirror) | VRAM (mirror) | `/VRAMSEL` |

Accesses to VRAM go through the VRAM control circuitry, which arbitrates access to VRAM. The VRAM appears twice, so an address that runs past the end of the VRAM wraps around to its beginning.

The highest address line of a 32K ROM (A14) is connected to A15 of the CPU, because that is what tells the two ROM areas apart. An 8K ROM ignores its two highest address lines, so the same 8K appears twice in each of the two areas. This is also the case on Rev A of the main board, where these lines are not connected to the ROM.

The memory select signals are enabled by `/MREQ` and disabled by `/RFSH`. The `/RFSH` signal is used to refresh dynamic memories, which the system does not have. Typically, it would be fine to ignore this signal altogether, since it has no effect on SRAM and EEPROM chips. However, the VRAM circuitry is affected just by being selected, and I wanted to ensure that the `/VRAMSEL` signal would never be asserted unless a genuine memory access was being made.

### Reset

A 10&mu;F capacitor (C25) and a 4.7k&Omega; resistor (R1) hold the system in reset for roughly 50ms after power-up. A Schmitt-trigger inverter turns the slowly falling voltage across the resistor into a clean `/RESET` signal. A normally open push button can be connected to the RESET SW connector (J7) to reset the machine by hand. The connector is left open if there is no button.

### ROM shadowing

After a reset, the lower half of the ROM shadows the first 16K of the RAM: reads return the contents of the ROM, while writes go to the RAM underneath. This allows the startup code to copy the ROM into RAM by reading and writing back each byte at the same address. Writing any value to I/O port `$1C` then disables the shadowing. Since the RAM now contains the same data at the same addresses, execution simply continues from the RAM. The lower half of the ROM stays hidden until the next reset, while the upper half can always be read.

Running from RAM avoids the wait states needed by the ROM, and makes it possible to modify the reset and interrupt vectors at runtime. Only the first 16K is shadowed, so that the rest of the RAM can be used for the stack while the copy is in progress. This is important, because a non-maskable interrupt may occur at any time. For the same reason, a program must not point the stack pointer at the ROM to read data quickly, except in the interrupt handler itself: an interrupt would not be able to save its return address.

The shadowing state is stored in a register of the PLD. It is available on the `/ROMEN` output, which is low while the shadowing is enabled.

### Wait states

At 8 MHz, an opcode fetch leaves less than 100ns between the ROM being selected and the CPU reading the data, which is not enough for a 150ns EEPROM. The PLD therefore inserts one wait state into every read from the ROM, which gives it an additional 125ns to respond. While the ROM shadows the RAM, writes to the same addresses also get a wait state, even though they go to the RAM. This is because `/RD` can arrive too late for the PLD to wait for it before activating `/WAIT`. Writes to the upper half of the ROM do nothing, but get a wait state for the same reason. The RAM and VRAM do not need wait states. Writes to I/O ports get one wait state in addition to the one that the CPU always inserts by itself (see below).

The CPU samples the `/WAIT` signal on the falling edge of the system clock. For memory accesses, the PLD activates `/WAIT` as soon as the access begins, and uses a register (`/WAITED`) to remember that the CPU has already seen it, so that the signal is inactive the next time the CPU looks. To make this work, the registers must be clocked by the same edge that the CPU uses to sample `/WAIT`, which is why the PLD is clocked by the inverted system clock.

### I/O address decoding

A 74AHC138 decodes address lines A2, A3 and A4 into eight select signals, `/IOSEL0` to `/IOSEL7`. Each device therefore occupies four consecutive ports, and can use address lines A0 and A1 to select between its own registers. The upper address lines are not decoded, so the ports repeat every 32 addresses.

| Port | Select signal | Read | Write |
| --- | --- | --- | --- |
| `$00-$03` | `/IOSEL0` | Latch controller buttons | - |
| `$04-$07` | `/IOSEL1` | Read controller data and shift | - |
| `$08-$0B` | `/IOSEL2` | - | Control register |
| `$0C-$0F` | `/IOSEL3` | - | Timer (audio) |
| `$10-$17` | `/IOSEL4`, `/IOSEL5` | Unused | Unused |
| `$18-$1B` | `/IOSEL6` | - | Reserved for debugging, no device |
| `$1C-$1F` | `/IOSEL7` | - | Disable ROM shadowing |

The decoder is enabled by `/IORQ`, and disabled when `/M1` is low. The CPU activates both of these signals at the same time to acknowledge a maskable interrupt, which must not be mistaken for an access to an I/O port.

The devices use two signals generated by the PLD instead of `/RD` and `/WR`:
* `/IORD`: Active when the CPU reads from an I/O port.
* `/IOWR`: Write strobe that is active for two clock cycles when the CPU writes to an I/O port.

The CPU only holds the data for a short time after `/WR` goes high, and the select signals may go away at the same time. This is a problem for devices that store the data at the end of the write. `/IOWR` solves this by ending one clock cycle before the CPU ends the write, so that the data and the select signals are still stable. The PLD inserts one wait state to make room for this.

### Interrupts

The `/NMI` input of the CPU is connected directly to the `/VBLANK` output of the video timing circuit. This provides a non-maskable interrupt at the start of the vertical blanking interval of each frame. This is useful to synchronize CPU accesses to the VRAM so that all rendering happens during the vertical blanking interval. Maskable interrupts are currently unused, and the `/INT` input of the CPU is tied high.

## Peripherals

### Control register

The control register is a 74HC377 octal D flip-flop. Its clock enable input is connected to `/IOSEL2`, and it is clocked by `/IOWR`. Bits 0 to 2 turn the three audio voices on (1) or off (0), and the remaining bits are unused. The 74HC377 has no reset input, so the state of the register is undefined after power-up until the first write.

### Controllers

The system has two controller ports. To keep the cables thin, each controller contains a 74HC165 parallel-in, serial-out shift register, which sends the state of its eight buttons over a single wire. Each port is a DE-9 socket with the following pinout:

| Pin | Signal | 74HC165 pin |
| --- | --- | --- |
| 1 | +5V | VCC |
| 2 | Latch | `/PL` |
| 3 | Clock | CP |
| 4 | Data | Q7 |
| 5-9 | Ground | GND |

The latch and clock wires of both ports are driven by `/IOSEL0` and `/IOSEL1`, through 100&Omega; resistors that reduce ringing on the cable. The data wires are connected to a 74HC541 buffer, which puts them on the data bus when the CPU reads from port `$04`: controller 1 on bit 0, and controller 2 on bit 1. Both controllers are therefore read at the same time.

To read the controllers, the program first reads from port `$00`, which makes the shift registers store the state of the buttons. The value returned by this read is meaningless. It then reads from port `$04` eight times. Each read returns the state of one button per controller, and the shift registers move on to the next button when the read ends.

The buttons connect the inputs of the shift register to ground, with a 10k&Omega; pull-up resistor on each input, so a pressed button reads as 0. The data wires also have pull-up resistors on the board, which makes an unplugged controller look like one with no buttons pressed. Inputs D0 to D7 of the shift register are connected to left, right, up, down, A, B, start, and select. The shift register outputs D7 first, so the buttons are read in the opposite order, starting with select. In the controller, the `/CE` input of the shift register is tied to ground, and the DS input to +5V.

### Audio

An 82C54 programmable interval timer generates three independent square wave voices. Its three counters are clocked at 2 MHz by bit 1 of the video timing ripple counter. In mode 3 (square wave), a counter loaded with the value N produces a tone with a frequency of 2 MHz / N, so the lowest possible frequency is about 30.5 Hz.

| Port | Register |
| --- | --- |
| `$0C` | Counter 0 |
| `$0D` | Counter 1 |
| `$0E` | Counter 2 |
| `$0F` | Control word |

The gate inputs of the counters are connected to bits 0 to 2 of the control register, which can be used to silence each voice without reprogramming the counter. The timer is write-only, since its `/RD` input is tied high. Its state is undefined after power-up, so the program should clear the control register and set the mode of each counter at startup.

The three outputs are mixed together by 10k&Omega; resistors into a 1k&Omega; resistor to ground. This gives an amplitude of about 0.4V for each voice, or 1.15V for all three, which is suitable for a line input. A 22nF capacitor softens the square waves by filtering out frequencies above roughly 9 kHz, and a 10&mu;F capacitor removes the DC offset from the output.

## Power Supply

The board is powered by a regulated 9V DC adapter through a 5.5x2.1mm barrel jack (center positive). An L7805 linear regulator generates the +5V supply for all of the chips. A 1N5819 Schottky diode in series with the input protects the board if the adapter has the wrong polarity. A power LED is connected to the +5V supply. The POWER SW connector (J6) is in series with the input, between the barrel jack and the diode, for a power switch mounted on a case. Without a switch, its two pins must be bridged with a jumper, or the board gets no power.

The regulator turns the excess voltage into heat, so it needs a heatsink. The board draws an estimated 0.5A to 0.7A, most of it by the three PLDs, which makes the regulator dissipate roughly 2W to 2.5W. A heatsink of 15&deg;C/W or better is enough for this. The PCB has room for a Fischer SK 104 38.1 STS (11&deg;C/W), which is soldered to the board. The metal tab of the regulator is connected to ground. A switching regulator module with the same pinout, such as the Traco TSR 2-2450, can be used in place of the L7805 and does not need a heatsink.

## PCB

The PCB measures 145x120mm and has four layers. The signals are routed on the two outer layers, and the inner layers are ground and +5V planes. All of the parts are through-hole. The connectors for video, audio, the controllers, and power are along the left edge, and there are four mounting holes for M3 screws.

The project library `kicad/console/custom.pretty/` contains the footprints that KiCad does not have: the RCA jacks for audio and video (Kobiconn 156-009x-E series), the DE-9 sockets (MH Connectors MHDR-09FNS series), the regulator with its heatsink, and 100nF axial capacitors with a 7.62mm lead spacing. 3D models of the RCA jacks, the barrel jack, and the heatsink are in `kicad/console/custom.3dshapes/`.

## Cartridges

The console can be extended with a cartridge slot, so that the program can be changed without opening the case. This takes two more PCBs: the cartridge deck, which stays inside the console, and the cartridges themselves. Neither of them has been manufactured yet.

### Cartridge deck

The cartridge deck plugs into the ROM socket (U4) of the main board in place of the EEPROM. It holds the cartridge slot, the reset button, and a power switch. Two cables connect it to the POWER SW (J6) and RESET SW (J7) connectors of the main board. The power cable takes the place of the jumper on J6.

The power switch is a P-channel MOSFET (Q1) that is controlled by the cartridge. It only turns on when the cartridge connects the `SENSE1` and `SENSE2` contacts of the slot to each other, so the console is off when there is no cartridge. These two contacts are shorter than the others on the cartridge. This way, the power comes on after all of the other contacts have connected, and goes off before they disconnect. If a cartridge is inserted backward, `SENSE1` and `SENSE2` meet contacts that are not connected to anything, and the power stays off.

The two wires of the power cable must not be swapped. If they are, the console is always on, because the current can flow through the body diode of the MOSFET.

### Cartridge

The cartridge holds an AT28C64B EEPROM, which is soldered to the board. An AT28C256 also fits, and provides 32K of ROM on Rev B of the main board. The slot has two rows of 18 contacts. Row A is on the front of the cartridge, which faces the front of the console.

| Contact | Row A | Row B |
| --- | --- | --- |
| 1 | GND | `SENSE2` |
| 2 | +5V | Not connected |
| 3 | `/EXTSEL` | `/WR` |
| 4 | `/ROMSEL` | A14 |
| 5 | A7 | A12 |
| 6 | A6 | A13 |
| 7 | A5 | A8 |
| 8 | A4 | A9 |
| 9 | A3 | A11 |
| 10 | A2 | A10 |
| 11 | A1 | `/RD` |
| 12 | A0 | D7 |
| 13 | D0 | D6 |
| 14 | D1 | D5 |
| 15 | D2 | D4 |
| 16 | D3 | `/RESET` |
| 17 | `SENSE1` | +5V |
| 18 | Not connected | GND |

Contacts A18 and B2 must stay unconnected on every cartridge, because they are the ones that `SENSE1` and `SENSE2` meet when the cartridge is backward. `/EXTSEL` and `/RESET` are not available at the ROM socket. They are reserved for future use, and the main board does not generate an `/EXTSEL` signal. The cartridge deck pulls them up to +5V, and has room for a pin header (J3) where they can be connected.

The main board holds `/WR` at +5V, which protects the EEPROM from being written to by the console. To write to it, plug the cartridge into an EEPROM programmer through a second cartridge deck, which only needs the ROM socket plug (J1), the slot (J2), and one capacitor (C1).

A14 is the highest address line of the ROM, which the main board connects to A15 of the CPU. On Rev A of the main board, A13 and A14 of the ROM socket are not connected to anything. Resistors on the cartridge deck hold them low.

### PCBs

The cartridge deck measures 119x93mm, and the cartridge 61x44mm. Both PCBs have two layers, and all of the parts are through-hole. The cartridge must be 1.6mm thick to fit the slot, and needs gold-plated contacts with a beveled edge. Both projects have their own libraries with the footprints that KiCad does not have, such as the slot (EDAC 391-036-522-201) and the ROM socket plug (Samtec APA-628-T-N).

## Video Timing

### Keeping track of the raster position

The video timing circuit generates timing signals necessary for non-interlaced PAL video output. A non-interlaced PAL frame consists of 312 scanlines, including blank lines and the vertical retrace period. Each scanline is 64 &mu;s long, which on a 8 MHz system clock works out to a convenient 512 clock cycles per line. Therefore, a non-interlaced frame is exactly 312*512 = 159744 clock cycles long. This means that we can use an 18-bit binary counter to keep track of the raster position, where the top 9 bits represent the current scanline and the bottom 9 bits represent the horizontal raster position.

The video generator produces a constant stream of frames, one after another. From a timing perspective, all that matters is that things happen in the correct sequence. In particular, we are free to index the scanlines however we like. Since we are generating 256 lines of visible output per frame, it is convenient to use the scanline counter values 0 to 255 for the visible portion of the frame. Counter values 256 to 311 then cover the blank lines below the visible lines of the current frame, the vertical retrace period, and the blank lines above the visible lines of the next frame. Now, the top bit of the scanline counter directly indicates a vertical blanking period, which is useful.

### Design

The design consists of a 74HC4040 12-stage ripple counter and an ATF22V10C programmable logic (PLD). The ripple counter generates the full 9 bits of the horizontal raster position as well as the low 3 bits of the scanline counter. The PLD generates the top 6 bits of the scanline counter, as well as four timing signals that are derived from the position counter:
* `/SYNC`: PAL composite sync signal that achieves non-interlaced operation. Active low.
* `/VBLANK`: Active during the vertical blank period (lines 256 to 311). This is effectively the top bit of the scanline counter, but inverted. Active low.
* `/SCAN`: A "VRAM scan" signal that is active during the visible portion of a visible scanline (256 clock cycles). Active low.
* `PIXEN`: A "pixel shift register enable" signal that is active when the pixel shift register should output a value (272 clock cycles). Active high.

These timing signals are produced as registered outputs of the PLD. Using registered (rather than combinatorial) outputs is necessary, because the ripple counter output is unstable while the clock signal is propagating through it. A combinatorial sync pulse output might produce spurious sync pulses during this unstable period. As a result of using registers, the timing signals (derived from the counter value) lag behind the current counter value. It is useful to think of the current counter state as denoting the upcoming raster position, rather than the current one.

The output of the ripple counter is wired so that bit 3 of the counter clocks the registers of the PLD, and bits 4 to 11 are provided as inputs to the PLD. Since bit 3 of the ripple counter becomes high exactly once every 16 system clock cycles, the PLD operates at a 16-cycle (or 2 &mu;s) granularity. This is sufficient to generate the required timing signals for PAL. The reason for clocking the PLD from the ripple counter is to give the counter sufficient time to settle before the PLD is clocked. If clocked from the main clock, the ripple counter would have to settle within at most one clock period, which the 74HC4040 cannot meet. By clocking the PLD from bit 3 of the counter, bits 4 to 11 are guaranteed to be stable (since they only change when bit 3 becomes 0).

In addition to the counter value, the PLD also receives the processor `/RESET` signal as an input to clear the upper bits of the scanline counter when the machine is being reset. This is done to avoid the possibility generating an NMI immediately after reset, before the processor has had time to set up an NMI handler.

### Notes

The ripple counter clock is actually an inverted video clock (which itself is a twice-inverted system clock). As the video clock goes high, the ripple counter clock goes low, triggering a count. This then possibly clocks the PLD once the count has rippled through to bit 3, changing the PLD outputs after the PLD clock propagation delay. The `/SCAN` output must be stable before the next rising edge of the video clock, since that is when the VRAM control PLD starts the first VRAM read of the scanline. Without inverting the ripple counter clock, this all would have to happen within the 62.5ns (half a clock cycle, ignoring setup time requirements) before the video clock goes high again. Rather than gamble on this being enough, an inverted clock is used to give the signals twice as much time to propagate.

## VRAM Control

The video RAM exists on a separate address/data bus from the CPU. This design allows the CPU to run independently of the video system, without interference from raster scan VRAM accesses during the visible portion of the frame. The VRAM control logic generates the VRAM address during the active video part of the frame. It also arbitrates CPU access to VRAM by acting as a buffer between the CPU and VRAM address and data buses.

### Design

The design consists of two 74HC163 4-bit synchronous presettable counters, a 74HC245 8-bit bus transceiver, and an ATF22V10C programmable logic (PLD). The PLD implements the main control logic, as well as a synchronous counter for the low 5 bits of the VRAM address. The two 4-bit synchronous counters provide the top 8 bits of the VRAM address. The bus transceiver connects the CPU data bus to the VRAM data bus in one direction or the other, depending on whether the VRAM is being read from or written to.

The PLD generates the following control signals (in addition to the 5 address bits):
* `/VRAMOE`: Output enable signal for the VRAM chip. Also sets the direction of the data bus transceiver.
* `/VRAMWE`: Write enable signal for the VRAM chip.
* `/DATAOE`: Output enable signal for the data bus transceiver.
* `RCO`: Ripple carry output for the clock enable signal of the first 74HC163 4-bit address counter. It is generated one clock cycle before the address advances, so that the carry has a full clock cycle to pass through both counters.

These signals (with the exception of `/VRAMWE`) are generated as registered outputs from the PLD, and hence they lag the inputs by up to 1 clock cycle. The PLD is clocked by the video clock, which is derived from the system clock by inverting it twice.

### VRAM access by the CPU

The PLD receives the `/VRAMSEL` signal from the CPU address decoder, and the `/RD` and `/WR` signals from the CPU. The `/VRAMSEL` signal is also wired to the synchronous load input of the two 4-bit counters. When the CPU places a VRAM address on the address bus and asserts `/MREQ` during CPU T-state 1, the `/VRAMSEL` signal goes active, enabling the parallel load function of both 4-bit binary counters and the custom 5-bit binary counter in the PLD. On the next rising clock edge (start of CPU T-state 2), the VRAM address counter is loaded with the contents of the CPU address bus, and the address appears on the VRAM address bus.

For reads, the CPU asserts `/RD` simultaneously with `/MREQ` (during T-state 1). This causes `/VRAMOE` and `/DATAOE` to go active at the same time (start of CPU T-state 2) as the address is driven onto the VRAM address bus. This state remains active until the CPU de-asserts `/MREQ` and `/RD`, and the PLD is clocked, which happens at the end of CPU T-state 3.

For writes, `/DATAOE` also goes active at the start of CPU T-state 2, which puts the data from the CPU on the VRAM data bus. The CPU then asserts `/WR` in the middle of T-state 2, and de-asserts it in the middle of T-state 3. `/VRAMWE` follows `/WR` directly while `/DATAOE` is active, instead of being a registered output like the other signals. This way, the write ends while the CPU is still holding the data. If `/VRAMWE` was registered, it would only end at the next clock edge, when the CPU has already stopped driving the data bus. Requiring `/DATAOE` to be active ensures that the write does not start before the address has been loaded.

The arbitration logic makes it safe for the CPU to access the VRAM even when the VRAM is being scanned out during the visible portion of the frame. The CPU access overrides the scanning logic, and the VRAM address increment is suppressed. Once the CPU access is complete, the VRAM will continue being scanned out, starting from the address of the previous access.

### VRAM scan logic

The PLD receives the `/SCAN` signal from the video timing circuit. This signal is active for exactly 256 clock cycles on each visible scanline (of which there are 256 per frame). While this signal is active, the VRAM control logic reads out the contents of the VRAM to output pixels to the monitor.

Each byte in VRAM corresponds to a row of 8 pixels. When `/SCAN` is active, the VRAM control logic drives `/VRAMOE` low every 8 clock cycles to read the next 8 pixels from VRAM. After this, the VRAM address counter is incremented. To keep count of these 8 clock cycles, the PLD receives bits 0 to 2 from the ripple counter of the video timing generator. The ripple propagation delay for these lower bits is low enough to fit within the 125ns clock cycle.

Note that the VRAM address counter is never reset. Instead, the VRAM address counter ends up exactly where it started from after scanning out a single frame. It is possible for the CPU to control the starting VRAM address of the frame by (for example) performing a dummy read from a VRAM location during the vertical blanking period. This enables a crude form of hardware-accelerated scrolling.

## Video Signal Generator

The `/SYNC` signal from the video timing logic, and the pixel data from the VRAM, are combined to form a monochrome PAL video signal.

### Design

The design consists of a 74HC166 parallel-load shift register, a resistive voltage divider and adder, and an output amplifier. Every 8 clock cycles, 8 bits (corresponding to 8 pixels) from VRAM are loaded into the shift register, and shifted out one bit at a time. The `/SYNC` signal, and the serial output of the shift register, are fed into a resistive voltage divider and adder network that generates twice the PAL output voltages: roughly 0V for sync, 0.6V for black, and 2V for white. This signal is fed to an output amplifier with an output impedance of roughly 75&Omega;. Together with the 75&Omega; input impedance of the TV, this halves the signal to the correct PAL levels: 0V for sync, 0.3V for black, and 1V for white. `R5` and `R6` are normally jumpers (0&Omega;), and can be replaced with resistors to fine-tune the black and white levels.

### Pixel shift register

The shift register runs off the video clock. Its active-low load enable input is connected directly to `/VRAMOE`, so it is loaded every time the VRAM outputs a byte. The load function of the 74HC166 is synchronous: during scanout, `/VRAMOE` goes active for one clock cycle at a time, and the register loads the VRAM data on the rising clock edge that ends that cycle. On the other clock edges, the register shifts out the next pixel.

The `PIXEN` signal is connected to the active-low clear input of the shift register. When `PIXEN` is low, the register is held cleared, producing a low output. This is important, because in order to produce a correct sync pulse level, the output of the shift register must be low when `/SYNC` is asserted. Without `PIXEN`, the register would also be loaded when the CPU reads from VRAM during the vertical blank period, causing the shift register output to disrupt the synchronization pulses.

The pixels lag behind `/SCAN` by two clock cycles: one for the PLD to activate `/VRAMOE`, and another for the shift register to load the data. Clearing the register at the end of `/SCAN` would therefore cut off the last two pixels of each line. To avoid this, `PIXEN` stays active for 16 clock cycles longer than `/SCAN`, which is the smallest step that the video timing PLD can produce.

The leftmost pixel of each group of 8 is stored in bit 0 of the VRAM byte. Since the shift register outputs its D7 input first, the VRAM data bus is connected in reverse order, with bit 0 going to D7 and bit 7 going to D0.
