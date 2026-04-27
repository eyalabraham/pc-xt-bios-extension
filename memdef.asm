;********************************************************************
; memdef.asm
;
;  BIOS extension for PC/XT
;
;  memory segment and data structures.
;  Resource https://flint.cs.yale.edu/feng/cos/resources/BIOS/Resources/biosdata.htm
;  Resource https://stanislavs.org/helppc/bios_data_area.html
;
;********************************************************************
;
;--------------------------------------
; memory map
;--------------------------------------
;
;                   OS memory map (DOS)
;               ==========================
;
;                                   20bit physical
;                                   ---------------
;   0000:0000   +--- vectors ---+   00000h
;               |     |         |
;               |    \ /        |
;               |               |
;               |               |
;               |    / \        |
;               |     |         |
;   0030:0100   |  POST stack   |
;   0040:0000   +-- BIOS data --+   00400h
;               |     |         |
;               |    \ /        |
;               |               |
;   0050:0000   +--- DOS data --+   00500h
;               |     |         |
;               |    \ /        |
;               |               |
;   0070:0000   +--- IO.SYS ----+   00700h
;               |     |         |
;               |    \ /        |
;               |               |
;               |               |
;               |               |
;               |               |
;               |               |
;               |               |
;               |               |
;               |               |
;   0000:7c00   +--- IPL seg ---+   07c00h
;               |   512 bytes   |
;               |     |         |
;               |    \ /        |
;               |               |
;               |               |
;   9000:ffff   +--- RAM top ---+   9ffffh
;               |               |
;   b000:8000   +---- CGA ------+   b8000h
;               |               |
;   d000:0000   +-- Expansion --+   d0000h
;               |               |
;   f000:0000   +-- ROM BIOS ---+   f0000h
;               |     |         |
;               |    \ /        |
;               +---------------+   fffffh
;
;--------------------------------------
; BIOS extension ROM
;--------------------------------------
;
ROMSEG:         equ         0d000h              ; using 28C256 32Kx8 EEPROM
ROMOFF:         equ         0h
;
;--------------------------------------
; BIOS and DOS data areas (BDA)
;--------------------------------------
;
BIOSDATASEG:    equ         0040h
BIOSDATAOFF:    equ         0000h
IDESTAGESEG:    equ         0050h               ; IDE temporary staging area
IDESTAGEOFF:    equ         0000h               ; ** using this only before DOS starts! **
;
;--------------------------------------
; floppy and disk parameters and vectors
; @@- http://www.ctyme.com/intr/rb-6135.htm
;--------------------------------------
;
VECINT13        equ         04ch                ; INT 13h vector
VECFLPDBT:      equ         078h                ; segment:offset for floppy DBT vector 1Eh
VECFLOPPY:      equ         100h                ; segment:offset for old INT 13h floppy
VECFIXDDSK0:    equ         104h                ; segment:offset for vector 41h
VECFIXDDSK1:    equ         118h                ; segment:offset for vector 46h
;
;--------------------------------------
; BIOS control and status data structure
; for IDE emulation floppy and disk
;--------------------------------------
;
IDEBIOSSEG      equ         BIOSDATASEG         ; located in BIOS data area
IDEBIOSOFF      equ         0b4h                ;   in what looks like unused for PC-XT
;
struc           IDEBIOSDATA
;
                resb        41h
;
bdDRIVESTATUS1: resb        1                   ; status of last floppy operation (see INT 13,1)
                                                ;   copy of BIOS location 40:41
                                                ;       |
                                                ;       - 000h   0 = no error
                                                ;       - 001h   1 = invalid command req.
                                                ;       - 002h   2 = address mark not found
                                                ;       - 004h   4 = sector not found
                                                ;       - 008h   8 = data late (DMA overrun)
                                                ;       - 010h  16 = bad CRC on floppy read
                                                ;       - 020h  32 = controller failure
                                                ;       - 040h  64 = seek operation failed
                                                ;       - 080h 128 = disk drive timed out
                resb        32h
bdDRIVESTATUS2: resb        1                   ; status of last hard disk operation (see INT 13,1)
                                                ;   copy of bios location 40:74
bdFIXEDDISKNUM: resb        1                   ; number of hard disks attached
                resb        (IDEBIOSOFF-76h)
                                                ; host CF card LBA offsets:
bdF0HOSTLBAOFF: resw        2                   ;   floppy 0
bdF1HOSTLBAOFF: resw        2                   ;   floppy 1
bdFDHOSTLBAOFF: resw        2                   ;   fixed disk
bdALTFLOPPY:    resb        1                   ; alternate floppy image selected
                                                ;   b0 .. b3: floppy A (device 0)
                                                ;   b4 .. b7: floppy B (device 1)
                                                ;   0 = no floppy in device
                                                ;   1 .. 15 = image index
bdIDECMDBLOCK:                                  ; IDE command block registers (was "7 status bytes from floppy controller")
bdIDEFEATUREERR:resb        1                   ;       IDEFEATUREERR: - Feature (wr) and error (rd) information
bdIDESECTORS:   resb        1                   ;       IDESECTORS:    - sector count to read/write
bdIDELBALO:     resb        1                   ;       IDELBALO:      - low byte of LBA (b0..b7)
bdIDELBAMID:    resb        1                   ;       IDELBAMID:     - mid byte of LBA (b8..b15)
bdIDELBAHI:     resb        1                   ;       IDELBAHI:      - high byte of LBA (b16..b23)
bdIDEDEVLBATOP: resb        1                   ;       IDEDEVLBATOP:  - drive select and/or head and top LBA address bits (b24..b27) - see below
bdIDECMDSTATUS: resb        1                   ;       IDECMDSTATUS:  - command (wr) or regular status (rd) - see below
;
endstruc
;
;--------------------------------------
; emulated drive geometry data structure
;--------------------------------------
;
struc           DRVDATA
;
ddDRIVEID:      resb        1                   ; drive ID
ddDASDTYPE:     resb        1                   ; type of drive (see INT13, 15)
ddCMOSTYPE:     resb        1                   ; CMOS drive type: 0 = HDD, 1 = 5.25/360K, 2 = 5.25/1.2Mb, 3 = 3.5/720K, 4 = 3.3/1.44Mb
ddDRVGEOCYL:    resw        1                   ; cylinders
ddDRVGEOHEAD:   resb        1                   ; heads
ddDRVGEOSEC:    resb        1                   ; sectors per track
ddDRVMAXLBAHI:  resw        1                   ; Max LBAs high word
ddDRVMAXLBALO:  resw        1                   ; Max LBAs loe word
ddDRVHOSTOFF:   resw        2                   ; LBA offset into IDE host drive
ddDBT:          resb        11                  ; Disk Base Table (DBT)
;
endstruc
;
;--------------------------------------
; INDENTIFY command returned data structure
; page 103
;--------------------------------------
;
struc           IDEIDENTIFYSTRUCT
;
                resw        1
iiCYL:          resw        1                   ; logical cylinders
                resw        1
iiHEADS:        resw        1                   ; logical heads
                resw        2
iiSEC:          resw        1                   ; sectors per track
                resw        3
iiSERIANNUM:    resb        20                  ; serial number 20 ASCII characters
                resw        3
iiFIRMWARE:     resb        8                   ; firmware level 8 ASCII characters
iiMODEL:        resb        40                  ; model number 40 ASCII characters
                resw        13
iiLBA:          resw        2                   ; total number of LBAs
                resw        193
iiCHECKSUM:     resw        1                   ; block checksum
;
endstruc
;
; -- end of file --
;
