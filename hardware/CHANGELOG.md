# Hardware changelog

Changes that are already in the KiCad files. Planned changes are listed in [TODO.md](TODO.md).

## Console PCB

### Rev B (not manufactured yet)

* Connected address lines A13 and A15 to the EEPROM (U4 pins 26 and 1). This allows a 32K AT28C256 to be used in place of the 8K AT28C64B, where these pins are not connected. A15 goes to the highest address line of the EEPROM (A14), because the address decoder PLD maps the lower half of the ROM to `$0000-$3FFF` and the upper half to `$8000-$BFFF`.
* Removed the `/EXTSEL` signal (U8 pin 21), because its address range is now used by the ROM.

### Rev A

* First manufactured version.

## Cartridge deck PCB

### Rev A (not manufactured yet)

* First version, with the cartridge slot, the reset button, and a power switch that is controlled by the cartridge.

## Cartridge PCB

### Rev A (not manufactured yet)

* First version, with an 8K AT28C64B EEPROM.
