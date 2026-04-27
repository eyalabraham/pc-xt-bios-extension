;********************************************************************
; iodef.asm
;
;  BIOS extension for PC/XT
;
;  io port definitions.
;  Resource: https://wiki.preterhuman.net/XT,_AT_and_PS/2_I/O_port_addresses
;
;********************************************************************
;
;======================================
; general equates
;======================================
;
LF:             equ         0ah                         ; line feed
CR:             equ         0dh                         ; carriage return
TAB:            equ         09h                         ; horizontal tab
BS:             equ         08h                         ; back space
BELL:           equ         07h
SPACE:          equ         20h                         ; space
FORMATFILL:     equ         0f6h                        ; formatted sector fill byte
;
;======================================
; expansion IO port range
;======================================
;
;--------------------------------------
; 8255 IDE ($3f0 - $3f3)
;
; source: http://wiki.osdev.org/ATA_PIO_Mode
;         http://www.angelfire.com/de2/zel/
;--------------------------------------
;
;-----  IDE PPI IO ports
;
IDEDATALO:      equ         3f0h                ; IDE data bus low  D0..D7
IDEDATAHI:      equ         3f1h                ; IDE data bus high D8..D15
IDECNT:         equ         3f2h                ; IDE control
;
;-----  IDE control signals on PPI port C (IDECNT:)
;
IDEINIT:        equ         00000000b
IDECS1:         equ         00001000b
IDECS3:         equ         00010000b
IDERD:          equ         00100000b
IDEWR:          equ         01000000b
IDERST:         equ         10000000b
;                           76543210
;                           ||||||||
;                           |||||||+--- b0.. A0
;                           ||||||+---- b1.. A1
;                           |||||+----- b2.. A2
;                           ||||+------ b3.. CS1
;                           |||+------- b4.. CS3
;                           ||+-------- b5.. RD
;                           |+--------- b6.. WR
;                           +---------- b7.. Reset
;
;-----  IDE Command Block Registers: internal register addressed with PPI port C b0..b2 (IDECNT:)
;
IDEDATA:        equ         00001000b           ; Read/write data (16 bit register accessed from PPI PA(low byte) and PB(high byte)
IDEFEATUREERR:  equ         00001001b           ; Feature (wr) and error (rd) information
IDESECTORS:     equ         00001010b           ; sector count to read/write
IDELBALO:       equ         00001011b           ; Sector / low byte of LBA (b0..b7)
IDELBAMID:      equ         00001100b           ; cylinder low / mid byte of LBA (b8..b15)
IDELBAHI:       equ         00001101b           ; cylinder high / high byte of LBA (b16..b23)
IDEDEVLBATOP:   equ         00001110b           ; drive select and/or head and top LBA address bits (b24..b27) - see below
IDECMDSTATUS:   equ         00001111b           ; command (wr) or regular status (rd) - see below
IDEALTSTATUS:   equ         00010110b           ; Alternate Status (rd), used for software reset and to enable/disable interrupts
IDEDEVCTL:      equ         00010110b           ; Device Control Register (wr)
;                              |||||
;                              ||||+--- b0.. A0
;                              |||+---- b1.. A1
;                              ||+----- b2.. A2
;                              |+------ b3.. CS1
;                              +------- b4.. CS3
;
;-----  IDE drive select and top LBA bit register (IDEDEVLBATOP:)
;
IDEDEVSELECT:   equ         11101111b           ; master device select 'AND' mask
IDELBASELECT:   equ         01000000b           ; LBA addressing mode 'OR' mask
;                           76543210
;                           ||||||||
;                           |||||||+--- b0.. LBA b24
;                           ||||||+---- b1.. LBA b25
;                           |||||+----- b2.. LBA b26
;                           ||||+------ b3.. LBA b27
;                           |||+------- b4.. DEV device select bit (dev#1='0', dev#2='1')
;                           ||+-------- b5..
;                           |+--------- b6.. LBA/CHS mode select (LBA='1')
;                           +---------- b7..
;
;-----  IDE status and alternate-status register bits (IDECMDSTATUS: and IDEALTSTATUS:)
;
IDESTATERR:     equ         00000001b           ; IDE reports error condition if '1'
IDESTATDRQ:     equ         00001000b           ; PIO data request ready for rd or wr
IDESTATRDY:     equ         01000000b           ; Device is ready='1', not ready='0'
IDESTATBSY:     equ         10000000b           ; Device busy='1', not busy (but check RDY)='0'
;                           76543210
;                           ||||||||
;                           |||||||+--- b0.. ERR Indicates an error occurred, read error register (IDEFEATUREERR:) or resend command or reset drive.
;                           ||||||+---- b1..
;                           |||||+----- b2..
;                           ||||+------ b3.. DRQ Set when the drive has PIO data to transfer, or is ready to accept PIO data.
;                           |||+------- b4.. SRV Overlapped Mode Service Request.
;                           ||+-------- b5.. DF  Drive Fault Error (does not set ERR).
;                           |+--------- b6.. DRDY bit is clear when drive is spun down, or after an error. Set otherwise.
;                           +---------- b7.. BSY Indicates the drive is preparing to send/receive data (wait for it to clear). In case of 'hang' (it never clears), do a software reset.
;
;-----  IDE Device Control register bits (IDEDEVCTL:)
;
IDEDEVCTLINIT:  equ         00000010b           ; device control register initialization
;                           76543210
;                           ||||||||
;                           |||||||+--- b0..
;                           ||||||+---- b1.. nIEN Set this to stop the current device from sending interrupts.
;                           |||||+----- b2.. SRST Set this to do a "Software Reset" on all ATA drives on a bus, if one is misbehaving.
;                           ||||+------ b3..
;                           |||+------- b4..
;                           ||+-------- b5..
;                           |+--------- b6..
;                           +---------- b7.. HOB  Set this to read back the High Order Byte of the last LBA48 value sent to an IO port.
;
;-----  IDE commands
;
; source: ATA/ATAPI-5 'd1321r3-ATA-ATAPI-5.pdf'
IDECHKPWR:      equ         0e5h                ;   8.6  CHECK POWER MODE (pg. 91)
IDEDEVRST:      equ         008h                ;   8.7  DEVICE RESET (pg. 92)
IDEDEVDIAG:     equ         090h                ;   8.9  EXECUTE DEVICE DIAGNOSTIC (pg. 96)
IDEFLUSHCACHE:  equ         0e7h                ;   8.10 FLUSH CACHE (pg. 97)
IDEIDENTIFY:    equ         0ech                ; > 8.12 IDENTIFY DEVICE (pg. 101)
IDEINITPARAM:   equ         091h                ;   8.16 INITIALIZE DEVICE PARAMETERS (pg. 134)
IDEREADBUF:     equ         0e4h                ;   8.22 READ BUFFER (pg. 149)
IDEREADSEC:     equ         020h                ; > 8.27 READ SECTOR(S) (pg. 161)
IDESEEK:        equ         070h                ;   8.35 SEEK (pg. 176)
IDESETFEATURE:  equ         0efh                ; > 8.37 Set IDE feature (for CF card)
IDEWRITEBUF:    equ         0e8h                ;   8.44 WRITE BUFFER (pg. 227)
IDEWRITESEC:    equ         030h                ; > 8.48 WRITE SECTOR(S) (pg. 237)
;
;-----  PPI control port
;
IDEPPI:         equ         3f3h                ; IDE PPI 8255 control register
;
IDEPPIINIT:     equ         10010010b           ; 8255 mode '0', PC output, PA and PB input
IDEDATARD:      equ         10010010b           ; PC output, PA and PB input (IDE read)
IDEDATAWR:      equ         10000000b           ; PC output, PA and PB output (IDE write)
;                           76543210
;                           ||||||||
;                           |||||||+--- b0.. PC lo in/out
;                           ||||||+---- b1.. PB in/out
;                           |||||+----- b2.. mode
;                           ||||+------ b3.. PC hi in/out
;                           |||+------- b4.. PA in/out
;                           ||+-------- b5.. mode-0
;                           |+--------- b6.. mode-1
;                           +---------- b7.. mode set '1'
;
; -- end of file --
;
