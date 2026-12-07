# CC65 C128 Cartridge Template

A 16KB and 32KB cartridge setup for the Commodore 128 using CC65.

Inspired by the excellent C64 version:  
https://github.com/jviskari/cc65cart

The program boots in both 40- and 80-column modes.

![Demo Image](program.png)

---

## Building & Running

On macOS or Linux, simply run:

```sh
make run
```
Windows users check Makefile comments and the same applies. You need to specify path to WinVice.

This will launch VICE x128 with the correct cartridge image.

## Cartridge Notes
	•	Builds are located in the build/ folder.
	•	In VICE, use Cartridge Type: Generic and ID: Generic Function ROM.
	•	Be sure to select Raw Image format — this .bin file is ready for EEPROM flashing.
	•	A .crt is not built, by design.

⸻

## Returning to BASIC

Returning from `main()` (or calling `exit()`) goes back to BASIC, as if the
machine had booted without the cartridge: power-on banner, `READY.`, with an
empty program and BASIC fully usable.

How it works (thanks to Žarko Živanov's Magic Cartridge Generator C128 menu for the pointer):
	•	With an ID byte other than $01 (we use $FF), the KERNAL's PHOENIX routine starts the cartridge through JSRFAR at the end of the BASIC cold start. The startup code keeps that return address on the stack, and `_exit` simply returns through it.
	•	`_exit` puts back the zero page, the empty BASIC program at $1C00 (overwritten by the cc65 DATA/BSS), and the uppercase charset.
	•	The BASIC banner routine needs BASIC ROM at $8000-$BFFF, where the cartridge sits, so the last step runs from a small stub copied to RAM ($0B00).
	•	If a 16K image is mirrored at $C000 (VICE does this), PHOENIX would start it a second time; `_exit` removes that slot from the KERNAL's ROM table.

⸻

Status
	•	Fully working in VICE (16KB and 32KB)
	•	Builds are 16384 or 32768 bytes, suitable for ROM burning
	•	Clean exit to BASIC (40 and 80 columns)

## Oscar64 version 
https://github.com/LukaszDziwosz/Oscar64_C128_Cart_Template