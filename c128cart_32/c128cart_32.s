;
; Startup code for cc65 (C128 cartridge version)
;

    .export     _exit
    .export     __STARTUP__ : absolute = 1      ; Mark as startup
    .import     initlib, donelib
    .import     zerobss
    .import     callmain, pushax, _memcpy
    .import     BSOUT, CLRCH
    .import     __RAM_START__, __RAM_SIZE__
    .import     __DATA_LOAD__, __DATA_RUN__, __DATA_SIZE__
    .importzp   ST

    .include    "zeropage.inc"
    .include    "c128.inc"

; ------------------------------------------------------------------------
; Constants

; Identifier byte, checked by the KERNAL POLL routine at reset:
; $00 : Not started. The ROM is ignored.
; $01 : Started straight from the KERNAL reset, before BASIC is initialised.
;       The ROM must never return: the KERNAL would then initialise BASIC and
;       PHOENIX would start the ROM a second time.
; other: Started by PHOENIX ($FF56) at the end of the BASIC cold start, after
;       the power-on banner. The ROM may RTS back to BASIC.
;
; A clean return to BASIC (see _exit) needs an ID other than $00 and $01.

CART_MODE = $FF    ; Autostart flag for cartridge

; BASIC program text starts at $1C01 after a cold start ($1C00 must be 0).
; The cc65 RAM area (DATA/BSS/heap/C stack) overlays it, see the .cfg file.
BASIC_TXT   = $1C00

; BASIC 7.0 routine that clears the screen and prints the power-on banner.
; It needs BASIC LO and BASIC HI ($4000-$BFFF) banked in.
BASIC_BANNER = $419B

; KERNAL physical address table: ID bytes of the function ROMs found by
; POLL, one per slot ($0AC1 int $C000, $0AC2 int $8000, $0AC3 ext $C000,
; $0AC4 ext $8000). PHOENIX starts every slot whose entry is non-zero.
PAT_EXT_HI  = $0AC3

; Small bit of RAM for the exit stub. $0B00 is the cassette / boot sector
; buffer; it is not in use while PHOENIX is starting function ROMs.
EXIT_STUB   = $0B00

; ------------------------------------------------------------------------
; Cartridge header and startup code

.segment "STARTUP"

startup:
    ; C128 cartridge header structure (must be at $8000)
    jmp     coldstart       ; Cold-start vector at $8000
    jmp     warmstart       ; Warm-start vector at $8003
    .byte   CART_MODE       ; Identifier byte at $8006
    .byte   $43,$42,$4D     ; "CBM" string at $8007-$8009

coldstart:
warmstart:
    ; We are called by PHOENIX through JSRFAR ($02CD). The return address
    ; into JSRFAR is on the stack, so the stack pointer must NOT be reset
    ; here; _exit returns through it to BASIC.
    sei
    cld

    ; Before doing anything else, we have to set up our banking configuration.
    ; Otherwise, just the lowest 16K are actually RAM. Writing through the ROM
    ; to the underlying RAM works; but, it is bad style.

    lda     MMU_CR          ; Get current memory configuration...
    pha                     ; ...and save it for later

    ; Configure MMU for cartridge operation
    ; BIT 0   : $D000-$DFFF (0 = I/O Block)
    ; BIT 1   : $4000-$7FFF (1 = RAM)
    ; BIT 2/3 : $8000-$BFFF (10 = External ROM)
    ; BIT 4/5 : $C000-$CFFF/$E000-$FFFF (00 = Kernal ROM)
    ; BIT 6/7 : RAM used. (00 = RAM 0)
    lda #%00001010
    sta     MMU_CR

    ; Save the zero-page locations that we need.
    ; zpsave must be in RAM (INIT segment, see the .cfg file).
    ldx     #zpspace-1
L1: lda     sp,x
    sta     zpsave,x
    dex
    bpl     L1

    ; Initialize the system (this also sets up the $00/$01 processor port)
    jsr     $FF8A           ; RESTOR - Restore Kernal Vectors
    jsr     $FF84           ; IOINIT - Init I/O Devices
    jsr     $FF81           ; CINT - Init Editor & Video Chips

    ; Clear channels
    jsr     CLRCH

    ; Switch to second charset
    lda     #14
    jsr     BSOUT

    ; Clear BSS segment
    jsr     zerobss

    ; Save some system stuff; and, set up the stack.
    pla                     ; Get MMU setting
    sta     mmusave

    tsx
    stx     spsave          ; Save the system stack pointer

    ; Set up argument stack pointer
    lda    #<(__RAM_START__ + __RAM_SIZE__)
    sta sp
    lda #>(__RAM_START__ + __RAM_SIZE__)
    sta sp+1

    ; Copy initialized data from ROM to RAM
    lda #<__DATA_RUN__
    ldx #>__DATA_RUN__
    jsr pushax
    lda #<__DATA_LOAD__
    ldx #>__DATA_LOAD__
    jsr pushax
    lda #<__DATA_SIZE__
    ldx #>__DATA_SIZE__
    jsr _memcpy

    ; Call module constructors
    jsr     initlib

    ; Call main function
    jsr     callmain

    ; Fall through to exit

; ------------------------------------------------------------------------
; Exit routine

; Back from main() [this is also the exit() entry]. Run the module destructors.

_exit:
    pha                     ; Save the return code on stack
    jsr     donelib

    ; Copy back the zero-page stuff.
    ldx     #zpspace-1
L2: lda     zpsave,x
    sta     sp,x
    dex
    bpl     L2

    ; Place the program return code into BASIC's status variable.
    pla
    sta     ST

    ; Our DATA/BSS overwrote the (empty) BASIC program at $1C00.
    ; Put back the "no program" marker that the BASIC cold start wrote.
    lda     #$00
    sta     BASIC_TXT
    sta     BASIC_TXT+1
    sta     BASIC_TXT+2

    ; PHOENIX starts the external ROMs in the order $8000 (us), then $C000.
    ; If the 16K image is mirrored at $C000 (VICE does this, and so does any
    ; board that ignores A14), POLL also found our "CBM" signature there and
    ; PHOENIX would start the program a second time. Drop that slot.
    ; (A 32K image has no signature at $C007, so its slot is already 0.)
    lda     #$00
    sta     PAT_EXT_HI

    ; Switch back to the first (uppercase/graphics) charset, as at power-on.
    lda     #142
    jsr     BSOUT

    ; Copy the exit stub to RAM. It has to bank out the cartridge, and
    ; code cannot do that while it is running from the cartridge.
    ldx     #exit_stub_len-1
L3: lda     exit_stub,x
    sta     EXIT_STUB,x
    dex
    bpl     L3

    ; Reset the stack and the memory configuration.
    ldx     spsave
    txs
    ldx     mmusave
    stx     MMU_CR

    ; Stack now holds the return address into JSRFAR, as on entry.
    jmp     EXIT_STUB

; Runs from EXIT_STUB in RAM.
exit_stub:
    lda     #$00            ; Bank 15: BASIC, KERNAL, I/O (no cartridge)
    sta     MMU_CR
    jsr     BASIC_BANNER    ; Clear screen and print the power-on banner
    rts                     ; Back to JSRFAR -> PHOENIX -> BASIC READY
exit_stub_len = * - exit_stub

; ------------------------------------------------------------------------
; Data

.segment        "INIT"

zpsave: .res    zpspace

; ------------------------------------------------------------------------

.bss

spsave: .res    1
mmusave:.res    1
