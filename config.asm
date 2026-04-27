;********************************************************************
; config.asm
;
;  BIOS extension for PC/XT HDD on Cf card
;
;********************************************************************
;
;======================================
; fixed disk and floppy properties
;======================================
;
MAXCYL:         equ         479                 ; cylinder count
MAXHEAD:        equ         2                   ; head count
MAXSEC:         equ         63                  ; sectors per track
;
FLOPPYCNT:      equ         2                   ; system floppy drive count. must match DIP switches!!
FIXEDCNT:       equ         1                   ; system fixed disk count
;
IDETOV:         equ         18                  ; IDE drive time out value in BIOS ticks (approx. 1sec)
IDEDRQWAIT:     equ         5                   ; wait for DRQ (approx 90mSec, perhaps too long)
;
;======================================
; floppy and fixed disk LBA offsets
; on CF card
;======================================
;
F0HOSTOFFSET:   equ         0                   ; floppy 0 (A:)
F1HOSTOFFSET:   equ         43200               ; floppy 1 (B:)
FDHOSTOFFSET:   equ         86400               ; Fixed disk

FLLASTLBA:      equ         2879                ; 1.44MB is 2,880 LBAs (0 to 2,879)
FDLASTLBA:      equ         ((MAXCYL*MAXHEAD*MAXSEC)-1) ; zero-based last LBA number
; 
; -- end of file --
;
