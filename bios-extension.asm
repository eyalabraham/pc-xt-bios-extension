;********************************************************************
; bios-extension.asm
;
;  BIOS extension for PC/XT IDE CD Card and other functionality.
;
; resources:
;   general resource: http://stanislavs.org/helppc/
;   INT 13 info     : http://stanislavs.org/helppc/int_13.html
;   Peter Norton    : http://www.ousob.com/ng/peter_norton/index.php
;                   : http://www.ousob.com/ng/peter_norton/ng76349.php
;
; change log:
;   Mar 2026    Created
;
;********************************************************************
;
CPU 8086
;
;======================================
; includes
;======================================
;
%include        "config.asm"                            ; configuration settings
%include        "iodef.asm"                             ; io port definitions
%include        "memdef.asm"                            ; memory segment and data structures
;
;======================================
; module equates and definitions
;======================================
;
CODEBYTES:      equ         (CHECKSUMBYTE-SIGNITURE+1)  ; bytes of code
BLOCKS:         equ         ((CODEBYTES/512)+1)         ; 512-bytes blocks
ROMBYTES:       equ         (BLOCKS*512)                ; total bytes in ROM file
ROMPAD:         equ         (ROMBYTES-CHECKSUMBYTE-1)   ; bytes to pad ROM file
;
;======================================
; macros
;======================================
;
;-----  print a zero terminated string
;
%macro          mcrPRINT    1
                push        ax
                push        si
                push        ds
                mov         ax,cs
                mov         ds,ax
                mov         si,(%1+ROMOFF)      ; get message string address
                call        PRINTSTZ            ; and print
                pop         ds
                pop         si
                pop         ax
%endmacro
;
;======================================
; BIOS extension
;======================================
;
segment         .text       start=0                     ; start at top of EEPROM
;
SIGNITURE:      db          55h                         ; extension signature
                db          0aah
;
SIZE:           db          BLOCKS                      ; ROM size in count of 512-byte blocks
;
;   *********************************
;   ***      IDE DRIVE SETUP      ***
;   *********************************
;
ENTRY:          push        ax
                push        bx
                push        cx
                push        dx
                push        si
                push        ds
                push        es
;
;-----  configure IDE PPI
;
                mcrPRINT    IDEINITMSG                  ; print IDE initializing message
;
                mov         dx,IDEPPI                   ; PPI control register
                mov         al,IDEPPIINIT               ; PPI initialization PC=out, PA and PB=in
                out         dx,al                       ; set up 8255 PPI
                dec         dx                          ; point to IDE control register (IDE PPI PC)
                mov         al,IDEINIT                  ; initialize IDE control lines
                out         dx,al
;
;-----  initialize and test IDE drive
;
                mov         cx,2                        ; 2 retries on drive reset if not ready after power-on
.IDESetup01:    mov         ax,IDETOV                   ; time-out for ready check (~1sec = 55 x 18.2mSec)
                call        IDEREADY                    ; wait for drive to go ready
                jnc         .IDESetup02                 ; drive is ready so continue
                call        IDERESET                    ; drive not ready after power-on, try a hard reset
                mcrPRINT    IDERSTMSG                   ; notify print reset to drive
                loop        .IDESetup01
                mcrPRINT    IDENOTRDY                   ; print "not ready" error message
                jmp         .IDEFail                    ; IDE failure, drive never got out of busy state after power-on
.IDESetup02:    mov         ah,IDEDEVCTLINIT            ; IDE device control initialization disable intr req. from drive
                mov         al,IDEDEVCTL
                call        IDEREGWR                    ; write to device control register
;
                mcrPRINT    OKMSG                       ; print "Ok" message
;
;-----  ** not using interrupts for IDE IO, only polling **
;       ** if using IRQ5 for IDE then enable IDE interrupts here **
;
;-----  IDE identification using IDE IDENTITY command
;
                mcrPRINT    IDEIDENTITYMSG              ; print identity section title
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; establish BIOS data segment
                xor         ax,ax
                mov         si,ax
                mov         cx,6
.CLRCMDBlock1:  mov         [ds:si+bdIDECMDBLOCK],al    ; setup IDE command block
                inc         si
                loop        .CLRCMDBlock1               ; loop to clear command block
                mov         al,IDEIDENTIFY              ; "identify" command
                mov         [ds:si+bdIDECMDBLOCK],al    ; store in command block
                call        IDESENDCMD                  ; send command block to drive
                jc          .IDEFail                    ; command could not be sent to drive
                call        IDERECVCMD                  ; get command block with command status
                mov         al,[ds:bdIDECMDSTATUS]      ; get status byte
                and         al,IDESTATERR               ; test ERR bit
                jnz         .IDEFail                    ; print error status if error
                mov         bx,IDESTAGESEG              ; setup destination buffer for command output
                mov         es,bx                       ;  establish pointer segment
                mov         bx,IDESTAGEOFF              ;  establish pointer offset
                call        IDEREAD                     ; read command output
                jc          .IDEFail                    ; output could not be read
                mcrPRINT    OKMSG                       ; print ok
;
;-----  print "identify" command output
;
                mov         ax,IDESTAGESEG
                mov         es,ax
                mov         si,IDESTAGEOFF
                mcrPRINT    CYLMSG                      ; print cylinder count
                mov         ax,[es:si+iiCYL]
                call        PRINTDEC
                mcrPRINT    CRLF
                mcrPRINT    HEADSMSG                    ; print head count
                mov         ax,[es:si+iiHEADS]
                call        PRINTDEC
                mcrPRINT    CRLF
                mcrPRINT    SECMSG                      ; print sector per track
                mov         ax,[es:si+iiSEC]
                call        PRINTDEC
                mcrPRINT    CRLF
;
                mcrPRINT    SERIALMSG                   ; print serial number string
                mov         cx,10
                xor         bx,bx
.IDESerial:     mov         dx,[es:si+iiSERIANNUM+bx]
                mov         al,dh
                call        PRINTCHAR
                mov         al,dl
                call        PRINTCHAR
                add         bx,2
                loop        .IDESerial
                mov         al,(']')
                call        PRINTCHAR
                mcrPRINT    CRLF
;
                mcrPRINT    MODELMSG                    ; print model number string
                mov         cx,20
                xor         bx,bx
.IDEModel:   mov         dx,[es:si+iiMODEL+bx]
                mov         al,dh
                call        PRINTCHAR
                mov         al,dl
                call        PRINTCHAR
                add         bx,2
                loop        .IDEModel
                mov         al,(']')
                call        PRINTCHAR
                mcrPRINT    CRLF
;
;-----  Set Feature command to disable write cache
;
                mcrPRINT    IDEDISWRCMSG
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; establish BIOS data segment
                xor         ax,ax
                mov         si,ax
                mov         byte [ds:si+bdIDECMDBLOCK],082h  ; disable write cache
                inc         si
                mov         cx,5
.CLRCMDBlock2:  mov         [ds:si+bdIDECMDBLOCK],al    ; setup IDE command block
                inc         si
                loop        .CLRCMDBlock2               ; loop to clear command block
                mov         al,IDESETFEATURE            ; "set feature" command
                mov         [ds:si+bdIDECMDBLOCK],al    ; store in command block
                call        IDESENDCMD                  ; send command block to drive
                jc          .IDEFail                    ; command could not be sent to drive
                call        IDERECVCMD                  ; get command block with command status
                mov         al,[ds:bdIDECMDSTATUS]      ; get status byte
                and         al,IDESTATERR               ; test ERR bit
                jnz         .IDEFail                    ; print error status if error
                mcrPRINT    OKMSG                       ; print ok
;
;-----  Set Feature command 16-bit data
;
                mcrPRINT    IDEDIS8BITMSG
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; establish BIOS data segment
                xor         ax,ax
                mov         si,ax
                mov         byte [ds:si+bdIDECMDBLOCK],081h  ; Disable 8-bit
                inc         si
                mov         cx,5
.CLRCMDBlock3:  mov         [ds:si+bdIDECMDBLOCK],al    ; setup IDE command block
                inc         si
                loop        .CLRCMDBlock3               ; loop to clear command block
                mov         al,IDESETFEATURE            ; "set feature" command
                mov         [ds:si+bdIDECMDBLOCK],al    ; store in command block
                call        IDESENDCMD                  ; send command block to drive
                jc          .IDEFail                    ; command could not be sent to drive
                call        IDERECVCMD                  ; get command block with command status
                mov         al,[ds:bdIDECMDSTATUS]      ; get status byte
                and         al,IDESTATERR               ; test ERR bit
                jnz         .IDEFail                    ; print error status if error
                mcrPRINT    OKMSG                       ; print ok
;
;-----  TODO: read drive parameter table(s) and print emulated drive list
;
                nop
;
;-----  setup interrupt vectors
;
                xor         ax,ax
                mov         es,ax                       ; ES is BIOS Data segment
;
                mov         ax,(INT13+ROMOFF)           ; store INT 13h offset
                mov         [es:VECINT13],ax
                mov         ax,cs                       ; and segment
                mov         [es:VECINT13+2],ax          ; into the INT 13h vector
;
                mov         ax,(INT13+ROMOFF)           ; for compatibility, store INT 13h offset
                mov         [es:VECFLOPPY],ax
                mov         ax,cs                       ; and segment
                mov         [es:VECFLOPPY+2],ax         ; into the alternate INT 13h floppy vector
;
                mov         ax,(FLP0DBT+ROMOFF)         ; get offset of floppy DBT
                mov         [es:VECFLPDBT],ax
                mov         ax,cs                       ; get segment of DBT
                mov         [es:VECFLPDBT+2],ax
;
                mov         ax,(FD0PARAM+ROMOFF)        ; get offset of disk parameter table
                mov         [es:VECFIXDDSK0],ax         ; fixed disk 0 param table
                mov         ax,cs                       ; get segment
                mov         [es:VECFIXDDSK0+2],ax       ; fixed disk 0 param table
;
                mov         word [es:VECFIXDDSK1],0     ; fixed disk 1 param table - no second fixed disk
                mov         word [es:VECFIXDDSK1+2],0   ; fixed disk 1 param table
;
;-----  initialize BIOS data area
;
                mov         ax,BIOSDATASEG
                mov         ds,ax
                mov         byte [ds:bdDRIVESTATUS1],0
                mov         byte [ds:bdDRIVESTATUS2],0
                mov         byte [ds:bdFIXEDDISKNUM],FIXEDCNT
;
                jmp         .IDEDone
;
;-----  IDE drive failed initialization
;
.IDEFail:       mcrPRINT    FAILMSG                     ; print "fail" message
;
.IDEDone:       pop         es
                pop         ds
                pop         si
                pop         dx
                pop         cx
                pop         bx
                pop         ax
                retf
;
;======================================
; support function
;======================================
;
;-----------------------------------------------;
; this routine prints to console the ASCII code ;
; passed to it in AL                            ;
;                                               ;
; entry:                                        ;
;   AL ASCII code to output                     ;
; exit:                                         ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
PRINTCHAR:      push        ax
                push        bx
                mov         ah, 0eh                     ; INT 10 TTY function
                xor         bx, bx                      ; diaply page 0
                int         10h                         ; call interrupt
                pop         bx
                pop         ax
                ret
;
;-----------------------------------------------;
; this routing prints a string to console.      ;
; The string must be '0' terminated.            ;
;                                               ;
; entry:                                        ;
;   SI offset to string                         ;
;   DS segment address of string                ;
; exit:                                         ;
;   all work registers preserved                ;
;-----------------------------------------------;
;
PRINTSTZ:       push        ax
                push        bx
                push        si                          ; save work registers
                xor         bx,bx                       ; default page 0 and no color
.CharLoop:      lodsb                                   ; get character from string
                cmp         al,0                        ; is it '0' ('0' signals end of string)?
                je          .StringEnd                  ; yes, then done
                call        PRINTCHAR                   ; no, transmit the character byte
                jmp         .CharLoop                   ; loop for next character
.StringEnd:     pop         si                          ; restore registers and return
                pop         bx
                pop         ax
                ret
;
;-----------------------------------------------;
; this routine converts a number stored in AX   ;
; into ASCII and prints its decimal form to     ;
; the console.                                  ;
; the algorithm repeatedly divides by 10 and    ;
; keeps the remainder as the 1's 10's 100's...  ;
; digit                                         ;
;                                               ;
; entry:                                        ;
;   AX number to convert and print              ;
; exit:                                         ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
PRINTDEC:       push        ax
                push        bx
                push        cx
                push        dx
                mov         bx,10                       ; divide by ten
                mov         cx,0                        ; initialize digit counter
.DecimalLoop:   xor         dx,dx
                div         bx                          ; divide by 10, remainder is decimal digit
                add         dx,('0')                    ; convert remainder to ASCII
                push        dx                          ; save digit to print later
                inc         cx                          ; increment digit counter
                cmp         ax,0                        ; check if done if quotient is 0
                jne         .DecimalLoop
;
.PrintLoop:     pop         ax                          ; get the digits in reverse order
                call        PRINTCHAR                   ; output to console, ASCII will be in AL
                loop        .PrintLoop
                pop         dx
                pop         cx
                pop         bx
                pop         ax
                ret
;
;-----------------------------------------------;
; poll IDE device and return when it is ready   ;
; IDE bits BSY='0' and DRDY='1'                 ;
; routine will monitor time out counter         ;
;                                               ;
; entry:                                        ;
;   AX time out in BIOS ticks                   ;
; exit:                                         ;
;   CF = '1' waiting for ready timed out        ;
;   CF = '0' device is ready                    ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEREADY:       push        cx
                push        dx
                push        ds                          ; save work registers
                push        bp
                mov         bp,sp                       ; establish variable stack
;
                call        GETTIME                     ; get curent time mark in cx:dx
                push        dx                          ; save current and delta on stack
                push        ax
;
.IDEWaitLoop:   mov         al,IDECMDSTATUS             ; read the IDE status register
                call        IDEREGRD
                and         al,(IDESTATBSY+IDESTATRDY)  ; check BSY='0' and DRDY='1'
                xor         al,IDESTATRDY
                jz          .IDENotBsy                  ; continue out if drive is ready
                call        GETTIME                     ; get curent time in cx:dx
                sub         dx,word [bp-2]              ; calculate time delta between current and mark
                cmp         dx,word [bp-4]              ; have we reached end of time out period?
                jb          .IDEWaitLoop                ;  no, continue to wait
;
                stc                                     ;  yes, indicate time-out condition
                jmp         .IDEReadyExit
;
.IDENotBsy:     clc                                     ; IDE is ready, clear CY.f
;
.IDEReadyExit:  mov         sp,bp                       ; restore SP
                pop         bp
                pop         ds
                pop         dx
                pop         cx
                ret
;
;-----------------------------------------------;
; poll IDE device and return when DRQ='1'       ;
; routine will monitor time out counter         ;
;                                               ;
; entry:                                        ;
;   AX time out in BIOS ticks                   ;
; exit:                                         ;
;   CF = '1' waiting for DRQ timed out          ;
;   CF = '0' DRQ asserted                       ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEDRQ:         push        cx
                push        dx
                push        ds                          ; save work registers
                push        bp
                mov         bp,sp                       ; establish variable stack
;
                call        GETTIME                     ; get curent time mark in cx:dx
                push        dx                          ; save current and delta on stack
                push        ax
;
.IDEWaitDRQ:    mov         al,IDECMDSTATUS             ; read the IDE status register
                call        IDEREGRD
                and         al,IDESTATDRQ               ; check DRQ must be '1'
                jnz         .IDEDRQ1                    ; if DRQ='1' continue out
                call        GETTIME                     ; get curent time in cx:dx
                sub         dx,word [bp-2]              ; calculate time delta between current and mark
                cmp         dx,word [bp-4]              ; have we reached end of time out period?
                jb          .IDEWaitDRQ                 ;  no, loop to wait for DRQ
;
                stc                                     ;  yes, indicate time-out condition
                jmp         .IDEDRQExit
;
.IDEDRQ1:       clc                                     ; clear CY.f (the AND will do this anyway...)
;
.IDEDRQExit:    mov         sp,bp                       ; restore SP
                pop         bp
                pop         ds
                pop         dx
                pop         cx
                ret
;
;-----------------------------------------------;
; perform and IDE device reset                  ;
; entry:                                        ;
;   NA                                          ;
; exit:                                         ;
;   NA, all registers saved                     ;
;-----------------------------------------------;
;
IDERESET:       push        ax
                push        dx
                mov         dx,IDECNT
                mov         al,IDERST
                out         dx,al               ; assert Reset line
                xor         al,IDERST
                out         dx,al               ; negate Reset line
                pop         dx
                pop         ax
                ret
;
;-----------------------------------------------;
; write Command Block Registers from BIOS data  ;
; location bdIDECMDBLOCK:                       ;
; this will have the effect of loading and      ;
; executing the IDE command                     ;
;                                               ;
; entry:                                        ;
;   IDE command in 7 byte block at [40h:42h]    ;
; exit:                                         ;
;   CF = '1' drive timed out                    ;
;   CF = '0' read ok                            ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDESENDCMD:     push        ax
                mov         ax,IDETOV                   ; 1sec time out
                call        IDEREADY                    ; first check if drive is not busy
                jc          .SendFail                   ; drive is stuck in busy
                push        cx
                push        si
                push        ds                          ; save work registers
;
                mov         ax,BIOSDATASEG
                mov         ds,ax
                mov         si,bdIDECMDBLOCK            ; [DS:SI] pointer to IDE command block
                xor         ah,ah
                mov         cx,7                        ; to loop through all 7 Command Block Registers
                mov         al,IDEFEATUREERR            ; first register in the list
;
.SendLoop:      mov         ah,[ds:si]                  ; get data to write
                call        IDEREGWR                    ; write a register, AL holds the IDE register address + CS1
                inc         al                          ; point to next register
                inc         si                          ; point to next location
                loop        .SendLoop                   ; loop to write next register
;
                pop         ds                          ; restore work registers
                pop         si
                pop         cx
.SendFail:      pop         ax
                ret
;
;-----------------------------------------------;
; read Command Block Registers into BIOS data   ;
; location bdIDECMDBLOCK:                       ;
;                                               ;
; entry:                                        ;
;   NA                                          ;
; exit:                                         ;
;   IDE status in 7 byte block at [40h:42h]     ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDERECVCMD:     push        ax
                push        bx
                push        cx
                push        di
                push        ds                          ; save work registers
;
                mov         ax,BIOSDATASEG
                mov         ds,ax
                mov         di,bdIDECMDBLOCK            ; [DS:DI] pointer to IDE command block
                mov         cx,7                        ; to loop through all 7 Command Block Registers
                mov         bl,IDEFEATUREERR            ; first register in the list
;
.RecvLoop:      mov         al,bl
                call        IDEREGRD                    ; read a register
                mov         [ds:di],al                  ; store byte value
                inc         bl                          ; point to next register
                inc         di                          ; point to next location
                loop        .RecvLoop                   ; loop to read next register
;
                pop         ds                          ; restore work registers
                pop         di
                pop         cx
                pop         bx
.RecvFail:      pop         ax
                ret
;
;-----------------------------------------------;
; write to an IDE register. the IDE register    ;
; address to write + CS1 or CS3 are passed      ;
; in AL. data to write in AH.                   ;
;                                               ;
; entry:                                        ;
;   AL IDE register + CSx                       ;
;   AH data to write                            ;
; exit:                                         ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEREGWR:       push        dx
;
                push        ax
                mov         dx,IDEPPI
                mov         al,IDEDATAWR
                out         dx,al               ; set PPI for IDE write
                pop         ax
;
                sub         dx,3                ; PPI PA IDE data port lines
                xchg        al,ah
                out         dx,al               ; write data
                xchg        al,ah
                add         dx,2                ; PPI PC IDE control port
                and         al,00011111b
                out         dx,al               ; set the address
                xor         al,IDEWR
                out         dx,al               ; assert the WR line
                xor         al,IDEWR
                out         dx,al               ; negate the WR line
                pop         dx
                ret
;
;-----------------------------------------------;
; read an IDE register. the IDE register        ;
; address to read + CS1 or CS3 are passed       ;
; in AL.                                        ;
; returned value in AX                          ;
;                                               ;
; entry:                                        ;
;   AL IDE register + CSx                       ;
; exit:                                         ;
;   AX IDE register contents                    ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEREGRD:       push        cx
                push        dx
;
                mov         cl,al               ; save AL
                mov         dx,IDEPPI           ; PPI IDE control port
                mov         al,IDEDATARD
                out         dx,al               ; set PPI for IDE read
                mov         al,cl               ; restore AL
;
                dec         dx                  ; PPI PC IDE control port
                and         al,00011111b
                out         dx,al               ; set the address
                xor         al,IDERD
                out         dx,al               ; assert the RD line
                mov         cx,ax               ; save AX
                sub         dx,2                ; PPI PA IDE data port lines
                in          ax,dx               ; read all 16 bits
                xchg        ax,cx               ; save data read and restore AX
                add         dx,2                ; PPI PC IDE control port
                xor         al,IDERD
                out         dx,al               ; negate the RD line
                mov         ax,cx               ; restore read value
;
                pop         dx
                pop         cx
                ret
;
;-----------------------------------------------;
; write blocks of 512 bytes to IDE drive        ;
; TODO return actual blocks written counter     ;
;                                               ;
; entry:                                        ;
;   ES:BX pointer to source buffer              ;
; exit:                                         ;
;   CF = '1' drive timed out/write error        ;
;   CF = '0' write completed                    ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEWRITE:       push        ax
                push        bx
                push        cx
                push        dx
                push        di
                push        ds                          ; save work registers
;
                mov         di,bx                       ; pointer to data buffer is now in [ES:DI]
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; segment pointer to BIOS data
;
.TestBSY:       mov         ax,IDETOV                   ; 1sec time out to wait for not BSY
                call        IDEREADY                    ; first check if drive is not busy
                jc          .WriteFail                  ; drive is stuck in busy, exit
                call        IDERECVCMD                  ; get command block with command status
                mov         al,[ds:bdIDECMDSTATUS]      ; get status byte
                and         al,IDESTATERR               ; test ERR bit
                jz          .TestDRQ                    ; no error, continue
                stc                                     ; there is an error, set CY.f
                jmp         .WriteFail                  ; and exit
.TestDRQ:       mov         ax,IDEDRQWAIT               ; 1sec time out for DRQ wait
                call        IDEDRQ                      ; is DRQ asserted?
                jc          .WriteExit                  ; no, exit
                mov         dx,IDEPPI                   ; data is ready to write, PPI IDE control port
                mov         al,IDEDATAWR                ; IDE write mode
                out         dx,al                       ; set PPI for IDE write
                dec         dx                          ; set PPI PC IDE control lines
                mov         al,IDEDATA                  ; IDE data register address and CSx
                out         dx,al                       ; set the address
;
;-----  83 cycles @ 4.7MHz -> 53KBps / @ 8MH -> 91KBps
;
                mov         cx,256                      ;       word count
.WriteLoop:     xor         al,IDEWR                    ; 4
                out         dx,al                       ; 8     assert the WR line
                mov         bx,ax                       ; 2     save AX
                mov         ax,[es:di]                  ; 14    get word to write
                dec         dx                          ; 2
                dec         dx                          ; 2     PPI PA IDE data port lines
                out         dx,ax                       ; 12    write all 16 bits
                mov         ax,bx                       ; 2     restore AX
                inc         dx                          ; 2
                inc         dx                          ; 2     point to PPI PC IDE control lines
                xor         al,IDEWR                    ; 4
                out         dx,al                       ; 8     negate the WR line
                inc         di                          ; 2     advance pointer to next word
                inc         di                          ; 2
                loop        .WriteLoop                  ; 17    read next word
                jmp         .TestBSY                    ; loop for next block of 512 bytes
;
.WriteExit:     clc
.WriteFail:     pop         ds
                pop         di
                pop         dx
                pop         cx
                pop         bx
                pop         ax
                ret
;
;-----------------------------------------------;
; read blocks of 512 bytes from IDE drive       ;
; TODO return actual blocks read counter        ;
;                                               ;
; entry:                                        ;
;   ES:BX pointer to destination buffer         ;
;   AL number of 512 block to read              ;
; exit:                                         ;
;   memory buffer containes read data and/or    ;
;   CF = '1' drive timed out/read error         ;
;   CF = '0' read completed                     ;
;   all work registers saved                    ;
;-----------------------------------------------;
;
IDEREAD:        push        ax
                push        bx
                push        cx
                push        dx
                push        di
                push        ds
                push        es                          ; save work registers
;
                mov         di,bx                       ; pointer to data buffer is now in [ES:DI]
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; segment pointer to BIOS data
;
.TestBSY:       mov         ax,IDETOV                   ; 1sec time out to wait for not BSY
                call        IDEREADY                    ; first check if drive is not busy
                jc          .ReadFail                   ; drive is stuck in busy, exit
                call        IDERECVCMD                  ; get command block with command status
                mov         al,[ds:bdIDECMDSTATUS]      ; get status byte
                and         al,IDESTATERR               ; test ERR bit
                jz          .TestDRQ                    ; no error, continue
                stc                                     ; there is an error, set CY.f
                jmp         .ReadFail                   ; and exit
.TestDRQ:       mov         ax,IDEDRQWAIT               ; time out for DRQ wait
                call        IDEDRQ                      ; is DRQ asserted?
                jc          .ReadExit                   ; no, exit transfer is done
                mov         dx,IDEPPI                   ; data is ready to read, PPI IDE control port
                mov         al,IDEDATARD                ; IDE read mode
                out         dx,al                       ; set PPI for IDE read
                dec         dx                          ; set PPI PC IDE control lines
                mov         al,IDEDATA                  ; IDE data register address and CSx
                out         dx,al                       ; set the address
;
;-----  83 cycles @ 4.7MHz -> 53KBps / @ 8MH -> 91KBps
;
                mov         cx,256                      ;       word count
.ReadLoop:      xor         al,IDERD                    ; 4
                out         dx,al                       ; 8     assert the RD line
                mov         bx,ax                       ; 2     save AX
                dec         dx                          ; 2
                dec         dx                          ; 2     PPI PA IDE data port lines
                in          ax,dx                       ; 12    read all 16 bits
                mov         [es:di],ax                  ; 14    store read value in buffer
                mov         ax,bx                       ; 2     restore AX
                inc         dx                          ; 2
                inc         dx                          ; 2     point to PPI PC IDE control lines
                xor         al,IDERD                    ; 4
                out         dx,al                       ; 8     negate the RD line
                inc         di                          ; 2     advance pointer to next word
                inc         di                          ; 2
                loop        .ReadLoop                   ; 17    read next word
                jmp         .TestBSY                    ; loop for next block of 512 bytes
;
.ReadExit:      clc
.ReadFail:      pop         es
                pop         ds
                pop         di
                pop         dx
                pop         cx
                pop         bx
                pop         ax
                ret
;
;-----------------------------------------------;
; this subroutine maps cylinder-head-sector     ;
; to LBA. mapping is calculated for a given     ;
; drive per drive parameters.                   ;
; LBA formula:                                  ;
;   LBA=(c * H + h) * S + (s - 1)               ;
;       c - cylinder/track in CH/ CL b6..7      ;
;       s - sector CL b0..5                     ;
;       h - head DH                             ;
;       S - sectors per track                   ;
;       H - heads per drive                     ;
; IDE drive absolute LBA will be calculated by  ;
; adding the 'ddDRVHOSTOFF' parameter from the  ;
; drive data structure.                         ;
;                                               ;
; entry:                                        ;
;   CH track number                             ;
;   CL sector number & 2 high bits of track num ;
;   DH head number                              ;
;   DL drive                                    ;
; exit:                                         ;
;   AL low LBA byte b0..b7                      ;
;   AH mid LBA byte b8..b15                     ;
;   DL high LBA byte b16..b23                   ;
;   DH high LBA nible b24..b27                  ;
;   CY.f = 0 conversion ok                      ;
;   CY.f = 1 failed, CHS out of range           ;
;   all other work registers preserved          ;
;-----------------------------------------------;
;
CHS2LBA:        push        bx
                push        cx
                push        di
                push        es
                push        bp
                mov         bp,sp                       ; establish calculator stack
;
                call        CHECKDRV                    ; check for valid drive ID, and get [ES:DI] pointer to drive info
                jc          .chs2lba_exit               ;  not valid, exit with CY.f set
;
;-----  store formula parameters on stack
;
                mov         ax,cx                       ; get sector number
                and         ax,003fh                    ; clear cylinder bits
                dec         ax                          ; subtract 1
                push        ax                          ; save on stack (s - 1) @ [bp-2]
;
                xor         ax,ax
                mov         al,[es:di+ddDRVGEOSEC]      ; get drive sectors per track
                push        ax                          ; save on stack S @ [bp-4]
;
                xor         ax,ax
                mov         al,dh                       ; get head number
                push        ax                          ; save on stack h @ [bp-6]
;
                xor         ax,ax
                mov         al,[es:di+ddDRVGEOHEAD]     ; get drive head count
                inc         ax                          ; head count stored as '0' based!
                push        ax                          ; save on stack H @ [bp-8]
;
                mov         al,ch                       ; get low order cylinder number
                mov         ah,cl                       ; get high order cylinder bits
                rol         ah,1                        ; rotate into place
                rol         ah,1
                and         ah,00000011b                ; zero out all bit except for b0 and b1
;
;-----  calculate/translate CHS to LBA
;
                mul         word [bp-8]                 ; ( s * H
;
                add         ax,word [bp-6]              ;         + h )
                adc         dx,0
;
                mov         cx,dx                       ;               * S
                mul         word [bp-4]
                mov         bx,ax                       ; first multiplication in [CX:BX]
                mov         ax,cx
                mov         cx,dx
                mul         word [bp-4]                 ; second multiplication in [DX:AX]
                jc          .chs2lba_error              ; overflow and error in conversion
                mov         dx,ax
                xor         ax,ax
                add         ax,bx
                adc         dx,cx                       ; combine multiplications
;
                add         ax,word [bp-2]              ;                   + (s-1)
                adc         dx,0
;
                cmp         dx,[es:di+ddDRVMAXLBAHI]    ; check LBA is in drive LBA range
                ja          .chs2lba_error
                jb          .good_LBA
                cmp         ax,[es:di+ddDRVMAXLBALO]
                jae         .chs2lba_error
;
.good_LBA:      add         ax,[es:di+ddDRVHOSTOFF]     ; add LBA offset of virtual drive start LBA
                adc         dx,[es:di+ddDRVHOSTOFF+2]   ; complete the 32 bit addition
                clc
                jmp         .chs2lba_exit
;
.chs2lba_error: mov         ax,0ffffh                   ; load 28-bit bogus LBA to be safe
                mov         dx,0fffh
                stc
;
;-----  exit
;
.chs2lba_exit:
                mov         sp,bp                       ; restore SP
                pop         bp
                pop         es
                pop         di
                pop         cx
                pop         bx
                ret
;
;-----------------------------------------------;
; this subroutine checks the existence of the   ;
; drive number passed in DL, and returns a      ;
; pointer to the drive's parameter table.       ;
;                                               ;
; entry:                                        ;
;   DL drive number/ID                          ;
; exit:                                         ;
;   ES:DI drive parameter table                 ;
;   BIOS data locations                         ;
;    bdHOSTLBAOFF = LBA offset                  ;
;   CY.f = 0 drive ID is ok, ES:DI are valid    ;
;   CY.f = 1 bad drive ID                       ;
;   all other work registers preserved          ;
;-----------------------------------------------;
;
CHECKDRV:       push        ax
                push        cx
                push        si
                push        ds
;
                mov         ax,cs                       ; make ES = CS
                mov         es,ax
                mov         si,(DRVPARAM+ROMOFF)        ; establish pointer to ROM drive table
                mov         al,[es:si]                  ; get drive count
                xor         ah,ah
                mov         cx,ax                       ; make CX into a counter
                inc         si                          ; point to drive-data tables pointer list
;
.next_drive:
                mov         di,[es:si]                  ; DI = pointer offset to drive data table
                cmp         dl,[es:di]                  ; does this drive match requested drive ID in DL?
                je          .found_drive                ;  yes, return drive parameters
                add         si,2                        ;  no, point to next drive on the list
                loop        .next_drive                 ; loop to handle all drives
                stc                                     ; drive not found indicate function error
                jmp         .exit_check_drive           ; exit
;
.found_drive:
;
; @@- this is dangerous! but there is no better place for this call.
;     the issue will be if the switches are changed between multiple accesses to the drive.
;     there is no way to tell from within BIOS which set of access calls are related,
;     so we rely on the user not to change the switches
;
;                xor         ax,ax
;                or          dl,dl                       ; is this drive 0?
;                jnz         .not_drive_0                ;  no, skip LBA offset calculation
;                call        GETALTFLP0                  ;  yes, set selected alternate floppy
;                jc          .exit_check_drive           ; exit here if error
;.not_drive_0:
;                add         ax,[es:di+ddDRVHOSTOFF]     ; AX either has '0' or an alt floppy offset for drive-0
;                jc          .exit_check_drive           ; leave the CY.f from the 'add' operation
;;
;                mov         cx,BIOSDATASEG
;                mov         ds,cx
;                mov         [ds:bdHOSTLBAOFF],ax        ; store the offset
                clc                                     ; no errors at this point
;
.exit_check_drive:
                pop         ds
                pop         si
                pop         cx
                pop         ax
                ret
;
;-----------------------------------------------;
; this subroutine reads time of day clock ticks ;
; and returns the in cx:dx                      ;
;                                               ;
; entry:                                        ;
;   none                                        ;
; exit:                                         ;
;   CX: high order word                         ;
;   DX: low order word                          ;
;   all other registers preserved               ;
;-----------------------------------------------;
;
GETTIME:        push        ax
                mov         ah,0                        ; read system clock counter
                int         01ah
                pop         ax
                ret
;
;======================================
; IDE INT 13 function
;======================================
;
;
;----- INT 13 --------------------------------------------------------------;
; Disk IO service routine.                                                  ;
; source: http://stanislavs.org/helppc/int_13.html                          ;
; XTIDE:  http://xtideuniversalbios.googlecode.com/svn/trunk/               ;
; IBM BIOS page.171 / 5-23                                                  ;
;                                                                           ;
; entry:                                                                    ;
;                                                                           ;
; AH = 00 - Reset Disk System                                               ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   on return:                                                              ;
;   AH = disk operation status (see INT 13,STATUS)                          ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;                                                                           ;
;   NOTE: IBM BIOS does not need DL as drive ID. other BIOS documentation   ;
;   does have DL as an input parameter. this implementation ignores DL      ;
;                                                                           ;
; AH = 01 - Disk Status                                                     ;
;   on return:                                                              ;
;   AL = status:                                                            ;
;   Status in AL returns the status byte located at 40:41 in BIOS Data Area ;
;      00  no error                                                         ;
;      01  bad command passed to driver                                     ;
;      02  address mark not found or bad sector                             ;
;      03  diskette write protect error                                     ;
;      04  sector not found                                                 ;
;      05  fixed disk reset failed                                          ;
;      06  diskette changed or removed                                      ;
;      07  bad fixed disk parameter table                                   ;
;      08  DMA overrun                                                      ;
;      09  DMA access across 64k boundary                                   ;
;      0A  bad fixed disk sector flag                                       ;
;      0B  bad fixed disk cylinder                                          ;
;      0C  unsupported track/invalid media                                  ;
;      0D  invalid number of sectors on fixed disk format                   ;
;      0E  fixed disk controlled data address mark detected                 ;
;      0F  fixed disk DMA arbitration level out of range                    ;
;      10  ECC/CRC error on disk read                                       ;
;      11  recoverable fixed disk data error, data fixed by ECC             ;
;      20  controller error (NEC for floppies)                              ;
;      40  seek failure                                                     ;
;      80  time out, drive not ready                                        ;
;      AA  fixed disk drive not ready                                       ;
;      BB  fixed disk undefined error                                       ;
;      CC  fixed disk write fault on selected drive                         ;
;      E0  fixed disk status error/Error reg = 0                            ;
;      FF  sense operation failed                                           ;
;                                                                           ;
; AH = 02 - Read Disk Sectors                                               ;
;   AL = number of sectors to read  (1-128 dec.)                            ;
;   CH = track/cylinder number  (0-1023 dec., see below)                    ;
;   CL = sector number  (1-17 dec.)                                         ;
;   DH = head number  (0-15 dec.)                                           ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   ES:BX = pointer to buffer                                               ;
;   on return:                                                              ;
;   AH = status  (see INT 13,STATUS)                                        ;
;   AL = number of sectors read                                             ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;   - BIOS disk reads should be retried at least three times and the        ;
;     controller should be reset upon error detection                       ;
;   - be sure ES:BX does not cross a 64K segment boundary or a              ;
;     DMA boundary error will occur                                         ;
;   - many programming references list only floppy disk register values     ;
;   - only the disk number is checked for validity                          ;
;   - the parameters in CX change depending on the number of cylinders;     ;
;     the track/cylinder number is a 10 bit value taken from the 2 high     ;
;     order bits of CL and the 8 bits in CH (low order 8 bits of track):    ;
;                                                                           ;
;     |F|E|D|C|B|A|9|8||7|6|5-0|  CX                                        ;
;      | | | | | | | |  | | +-----  sector number                           ;
;      | | | | | | | |  +-+-------  high order 2 bits of track/cylinder     ;
;      +-+-+-+-+-+-+-+------------  low order 8 bits of track/cyl number    ;
;                                                                           ;
; AH = 03 - Write Disk Sectors                                              ;
;   AL = number of sectors to write  (1-128 dec.)                           ;
;   CH = track/cylinder number  (0-1023 dec.)                               ;
;   CL = sector number  (1-17 dec., see below)                              ;
;   DH = head number  (0-15 dec.)                                           ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   ES:BX = pointer to buffer                                               ;
;   on return:                                                              ;
;   AH = 0 if CF=0; otherwise disk status  (see INT 13,STATUS)              ;
;   AL = number of sectors written                                          ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;   - BIOS disk write attempts should reset the controller on error         ;
;   - be sure ES:BX does not cross a 64K segment boundary or a              ;
;     DMA boundary error will occur                                         ;
;   - IBM PC XT 286 does not require a value in AL, though it is            ;
;     recommended that one be supplied for portability                      ;
;   - many programming references list only floppy disk register values     ;
;   - only the disk number is checked for validity                          ;
;   - the parameters in CX change depending on the number of cylinders      ;
;     the track/cylinder number is a 10 bit value taken from the 2 high     ;
;     order bits of CL and the 8 bits in CH (low order 8 bits of track):    ;
;                                                                           ;
;     |F|E|D|C|B|A|9|8|7|6|5-0|  CX                                         ;
;      | | | | | | | | | |  `-----  sector number                           ;
;      | | | | | | | | `---------  high order 2 bits of track/cylinder      ;
;      `------------------------  low order 8 bits of track/cyl number      ;
;                                                                           ;
; AH = 04 - Verify Disk Sectors                                             ;
;   AL = number of sectors to verify  (1-128 dec.)                          ;
;   CH = track/cylinder number  (0-1023 dec., see below)                    ;
;   CL = sector number  (1-17 dec.)                                         ;
;   DH = head number  (0-15 dec.)                                           ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   ES:BX = pointer to buffer                                               ;
;   on return:                                                              ;
;   AH = status  (see INT 13,STATUS)                                        ;
;   AL = number of sectors verified                                         ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;   - BIOS disk reads should be retried at least three times and the        ;
;     controller should be reset upon error detection                       ;
;   - causes controller to calculate the CRC of the disk data and           ;
;     compare it against the CRC stored in the sector header                ;
;   - BIOS before 11/15/85 required ES:BX point to a valid buffer           ;
;     that doesn't cross DMA boundaries.   More recent BIOS versions        ;
;     actually ignore the buffer and the DMA boundary requirement           ;
;   - use this function to check for valid formatted diskette in a          ;
;     the specified drive and for drive ready for read                      ;
;   - only the disk number is checked for validity                          ;
;   - the parameters in CX change depending on the number of cylinders      ;
;     the track/cylinder number is a 10 bit value taken from the 2 high     ;
;     order bits of CL and the 8 bits in CH (low order 8 bits of track):    ;
;                                                                           ;
;     |F|E|D|C|B|A|9|8|7|6|5-0|  CX                                         ;
;      | | | | | | | | | |  `-----  sector number                           ;
;      | | | | | | | | `---------  high order 2 bits of track/cylinder      ;
;      `------------------------  low order 8 bits of track/cyl number      ;
;                                                                           ;
; AH = 05 - format disk                                                     ;
;   AL = interleave value (XT only)                                         ;
;   CX = track/cylinder number (see below for format)                       ;
;   DH = head number  (0-15 dec.)                                           ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   ES:BX = pointer to block of "track address fields" containing           ;
;       four byte fields for each sector to be formatted of the form:       ;
;          1 byte  track number                                             ;
;          1 byte  head number                                              ;
;          1 byte  sector number                                            ;
;          1 byte  sector size code                                         ;
;                       Size      #                                         ;
;                       Codes   Bytes                                       ;
;                         0      128                                        ;
;                         1      256                                        ;
;                         2      512                                        ;
;                         3     1024                                        ;
;   on return:                                                              ;
;   AH = status  (see INT 13,STATUS)                                        ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;                                                                           ;
;   - BIOS disk write attempts should reset the controller on error         ;
;   - INT 13,17 should be called to set the DASD type                       ;
;   - this function is capable of doing great damage if the parameters      ;
;     are incorrectly specified; only the drive number is checked           ;
;   - initializes disk address fields and data sectors                      ;
;   - interleave is specified by ordering of track address fields           ;
;   - after INT 13 disk format, if the disk is to be used with DOS the      ;
;     DOS data structure must be written                                    ;
;   - only the disk number is checked for validity                          ;
;   - the parameters in CX change depending on the number of cylinders;     ;
;     the track/cylinder number is a 10 bit value taken from the 2 high     ;
;     order bits of CL and the 8 bits in CH (low order 8 bits of track):    ;
;                                                                           ;
;   |F|E|D|C|B|A|9|8|7|6|5-0|  CX (cylinder value 0-1023 dec.)              ;
;    | | | | | | | | | |  `-----  unused                                    ;
;    | | | | | | | | `--------- high order 2 bits of track/cylinder         ;
;    `------------------------  low order 8 bits of track/cyl number        ;
;                                                                           ;
; AH = 08 - Get Current Drive Parameters (floppy only?)                     ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   on return:                                                              ;
;   AH = status  (see INT 13,STATUS)                                        ;
;   BL = CMOS drive type (*** see NOTE)                                     ;
;        01 -   360K         03 -   720K                                    ;
;        02 -   1.2Mb        04 -  1.44Mb                                   ;
;   CH = cylinders (0-1023 dec. see below)                                  ;
;   CL = sectors per track  (see below)                                     ;
;   DH = number of sides (0 based)                                          ;
;   DL = number of drives attached                                          ;
;   ES:DI = pointer to 11 byte Disk Base Table (DBT) (*** see NOTE)         ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;                                                                           ;
;   Cylinder and Sectors Per Track Format                                   ;
;   |F|E|D|C|B|A|9|8|7|6|5|4|3|2|1|0|  CX                                   ;
;    | | | | | | | | | | `------------  sectors per track                   ;
;    | | | | | | | | `------------  high order 2 bits of cylinder count     ;
;    `------------------------  low order 8 bits of cylinder count          ;
;                                                                           ;
;   - the track/cylinder number is a 10 bit value taken from the 2 high     ;
;     order bits of CL and the 8 bits in CH (low order 8 bits of track)     ;
;   - many good programming references indicate this function is only       ;
;     available on the AT, PS/2 and later systems, but all hard disk        ;
;     systems since the XT have this function available                     ;
;   - only the disk number is checked for validity                          ;
;   - *** NOTE: by analizing BIOS behavior in a VM and reviewing BIOS       ;
;               listing for HDD support, ES:DI and BX are not affected      ;
;               for HDD response, and are preserved hrough this function    ;
;                                                                           ;
; AH = 15h - Read DASD Type                                                 ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   on return:                                                              ;
;   AH = 00 drive not present                                               ;
;      = 01 diskette, no change detection present                           ;
;      = 02 diskette, change detection present                              ;
;      = 03 fixed disk present                                              ;
;   CX:DX = number of fixed disk sectors; if 3 is returned in AH            ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;                                                                           ;
;   - XT's must have a BIOS date 1/10/86 or newer                           ;
;   - used to determine if INT 13,16 can detect disk change                 ;
;                                                                           ;
; AH = 16h - Change of Disk Status                                          ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;   on return:                                                              ;
;   AH = 00 no disk change                                                  ;
;      = 01 disk changed                                                    ;
;   CF = set if disk has been removed or an error occurred                  ;
;                                                                           ;
;   - used to detect if a disk change has occurred                          ;
;   - see   INT 13,STATUS    INT 13,15                                      ;
;                                                                           ;
; AH = 17h - Set DASD Type for Format                                       ;
;   AL = 00 no disk                                                         ;
;      = 01  320k/360k diskette in 320k/360k drive                          ;
;      = 02  320k/360k diskette in 1.2Mb drive                              ;
;      = 03  1.2Mb diskette in 1.2Mb drive                                  ;
;      = 04  720k diskette in 720k drive  (BIOS 6/10/85 & newer)            ;
;        720K diskette in 1.44Mb drive (PS/2)                               ;
;        1.44Mb diskette in 1.44Mb drive (PS/2)                             ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;                                                                           ;
;   returns nothing                                                         ;
;                                                                           ;
;   - only the disk number is checked for validity                          ;
;   - tells BIOS format routine about the disk type                         ;
;                                                                           ;
; AH = 18h - Set Media Type for Format                                      ;
;   CH = lower 8 bits of number of tracks  (0-1023 dec., see below)         ;
;   CL = sectors per track (1-17 dec., see below)                           ;
;   DL = drive number (0=A:, 1=2nd floppy, 80h=drive 0, 81h=drive 1)        ;
;                                                                           ;
;   on return:                                                              ;
;   ES:DI = pointer to 11-byte Disk Base Table (DBT)                        ;
;   AH = 00h if requested combination supported                             ;
;      = 01h if function not available                                      ;
;      = 0Ch if not supported or drive type unknown                         ;
;      = 80h if there is no media in the drive                              ;
;   CF = 0 if successful                                                    ;
;      = 1 if error                                                         ;
;                                                                           ;
;   - valid only for XT BIOS dated after 1/10/86, AT after 11/15/86,        ;
;     XT 286 and the PS/2 line                                              ;
;   - only disk number is checked for validity                              ;
;   - track number is a 10 bit value taken from the 2 high order            ;
;     bits of CL and the 8 bits in CH (low order 8 bits of track):          ;
;                                                                           ;
;     |F|E|D|C|B|A|9|8|7|6|5|4|3|2|1|0|  CX                                 ;
;      | | | | | | | | | | `--------------  sectors per track count         ;
;      | | | | | | | | `--------------  high order 2 bits track/cyl count   ;
;      `--------------------------  low order 8 bits of track/cyl count     ;
;                                                                           ;
; DBT - Disk Base Table (BIOS INT 13)                                       ;
;     Offset Size       Description                                         ;
;   00   byte  specify byte 1; step-rate time, head unload time             ;
;   01   byte  specify byte 2; head load time, DMA mode                     ;
;   02   byte  timer ticks to wait before disk motor shutoff                ;
;   03   byte  bytes per sector code:                                       ;
;           0 - 128 bytes   2 - 512 bytes                                   ;
;           1 - 256 bytes   3 - 1024 bytes                                  ;
;   04   byte  sectors per track (last sector number)                       ;
;   05   byte  inter-block gap length/gap between sectors                   ;
;   06   byte  data length, if sector length not specified                  ;
;   07   byte  gap length between sectors for format                        ;
;   08   byte  fill byte for formatted sectors                              ;
;   09   byte  head settle time in milliseconds                             ;
;   0A   byte  motor startup time in eighths of a second                    ;
;                                                                           ;
; Detecting Disk Ready                                                      ;
;   1.  use INT 13,4 (Verify Sector) to check ready for read                ;
;   2.  check for error in AH of:                                           ;
;       80h  Time out, or Not Ready                                         ;
;       AAh  Drive not ready                                                ;
;       00h  drive is ready for reading                                     ;
;       other value indicates drive is ready, but an error occurred         ;
;   3.  use INT 13,2 (Read Sector) followed by INT 13,3 (Write Sector)      ;
;       to check ready for read/write.  First read sector, test for         ;
;       ready;  write sector back, check for 03h (write protect) or         ;
;       any of the other BIOS disk errors                                   ;
;                                                                           ;
; exit:                                                                     ;
;   see above, all other registers saved                                    ;
;---------------------------------------------------------------------------;
;
;--------------------------------------
; INT 13 status codes
;--------------------------------------
;
INT13NOERR:     equ         000h                    ;  no error
INT13BADCMD:    equ         001h                    ;  bad command passed to driver
INT13BADSEC:    equ         002h                    ;  address mark not found or bad sector
INT13WRPROT:    equ         003h                    ;  diskette write protect error
INT13SECNF:     equ         004h                    ;  sector not found
INT13RSTFAIL:   equ         005h                    ;  fixed disk reset failed
INT13DSKCHG:    equ         006h                    ;  diskette changed or removed
INT13BADPARAM:  equ         007h                    ;  bad fixed disk parameter table
INT13DMAOVR:    equ         008h                    ;  DMA overrun
INT13DMA64K:    equ         009h                    ;  DMA access across 64k boundary
INT13HDDBADSEC: equ         00Ah                    ;  bad fixed disk sector flag
INT13BADCYL:    equ         00Bh                    ;  bad fixed disk cylinder
INT13UNSUPMED:  equ         00Ch                    ;  unsupported track/invalid media
INT13INVSEC:    equ         00Dh                    ;  invalid number of sectors on fixed disk format
INT13HDDADDERR: equ         00Eh                    ;  fixed disk controlled data address mark detected
INT13DMAERR:    equ         00Fh                    ;  fixed disk DMA arbitration level out of range
INT13CRCERR:    equ         010h                    ;  ECC/CRC error on disk read
INT13FIXCRC:    equ         011h                    ;  recoverable fixed disk data error, data fixed by ECC
INT13FLPERR:    equ         020h                    ;  controller error (NEC for floppies)
INT13SEELFAIL:  equ         040h                    ;  seek failure
INT13TOVERR:    equ         080h                    ;  time out, drive not ready
INT13DRVNRDY:   equ         0AAh                    ;  fixed disk drive not ready
INT13UNDEFERR:  equ         0BBh                    ;  fixed disk undefined error
INT13WRFAIL:    equ         0CCh                    ;  fixed disk write fault on selected drive
INT13HDDERR:    equ         0E0h                    ;  fixed disk status error/Error reg = 0
INT13SENSEFAIL: equ         0FFh                    ;  sense operation failed
;
; '*' function implemented
; '.' function not implemented but stubbed with 'no error' return status
; '?' not sure if this function is required
;
;                                                       ; function
INT13JUMPTBL:   dw          (INT13F00+ROMOFF)           ;   00h *   - Reset disk system
                dw          (INT13F01+ROMOFF)           ;   01h *   - Get disk status
                dw          (INT13F02+ROMOFF)           ;   02h *   - Read disk sectors
                dw          (INT13F03+ROMOFF)           ;   03h *   - Write disk sectors
                dw          (INT13F04+ROMOFF)           ;   04h .   - Verify disk sectors
                dw          (INT13F05+ROMOFF)           ;   05h *   - Format disk track
                dw          (INT13IGNORE+ROMOFF)        ;   06h     - Format track and set bad sector flag (XT & portable)
                dw          (INT13IGNORE+ROMOFF)        ;   07h     - Format the drive starting at track (XT & portable)
                dw          (INT13F08+ROMOFF)           ;   08h *   - Get current drive parameters (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   09h     - Initialize fixed disk base tables (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   0ah     - Read long sector (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   0bh     - Write long sector (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   0ch     - Seek to cylinder (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   0dh     - Alternate disk reset (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   0eh     - Read sector buffer (XT & portable only)
                dw          (INT13IGNORE+ROMOFF)        ;   0fh     - Write sector buffer (XT & portable only)
                dw          (INT13IGNORE+ROMOFF)        ;   10h     - Test for drive ready (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   11h     - Re-calibrate drive (XT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   12h     - Controller ram diagnostic (XT & portable only)
                dw          (INT13IGNORE+ROMOFF)        ;   13h     - Drive diagnostic (XT & portable only)
                dw          (INT13IGNORE+ROMOFF)        ;   14h     - Controller internal diagnostic (XT & newer)
                dw          (INT13F15+ROMOFF)           ;   15h *   - Read disk type/DASD type (XT BIOS from 1/10/86 & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   16h     - Disk change line status (XT BIOS from 1/10/86 & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   17h     - Set dasd type for format (XT BIOS from 1/10/86 & newer)
                dw          (INT13F18+ROMOFF)           ;   18h *   - Set media type for format (BIOS date specific)
                dw          (INT13IGNORE+ROMOFF)        ;   19h     - Park fixed disk heads (AT & newer)
                dw          (INT13IGNORE+ROMOFF)        ;   1ah     - Format ESDI drive unit (PS/2 50+)
                dw          (INT13IGNORE+ROMOFF)        ;   1bh     - ESDI FIXED DISK - GET MANUFACTURING HEADER
                dw          (INT13IGNORE+ROMOFF)        ;   1ch     - ESDI FIXED DISK - multi function
                dw          (INT13IGNORE+ROMOFF)        ;   1dh     - Reserved
                dw          (INT13IGNORE+ROMOFF)        ;   1eh     - Reserved
                dw          (INT13IGNORE+ROMOFF)        ;   1fh     - Reserved
                dw          (INT13F20+ROMOFF)           ;   20h     - ??? called by DOS 6.22
;
INT13COUNT:     equ         ($-INT13JUMPTBL)/2          ; length of table for validation
;
;-----  check function and call through jump table
;
INT13:          sti                                     ; enable interrupts
                cmp         ah,INT13COUNT
                jb          .int_13_ok                  ; continue if function is in range
                call        INT13IGNORE                 ; call 'ignore' handler if out of range
                mov         ah,INT13BADCMD              ; signal function error
                stc
                jmp         .int_13_exit
;
.int_13_ok:
;
                push        si
                mov         si,ax                       ; save function and command in SI
                mov         al,ah
                xor         ah,ah                       ; AX has function number
                sal         ax,1                        ; convert to jump table index
                xchg        si,ax                       ; restore function/command and move jump index to SI
                call        word [cs:(si+INT13JUMPTBL+ROMOFF)]  ; call function using jump table
                pop         si
;
;-----  store function call status
;
.int_13_exit:
                push        ds
                push        ax
                mov         ax,BIOSDATASEG              ; establish pointer to BIOS data structure
                mov         ds,ax
                pop         ax
                mov         byte [ds:bdDRIVESTATUS1],ah ; store last status
                mov         byte [ds:bdDRIVESTATUS2],ah
                pop         ds
;
                retf        2                           ; return and discard saved flags
;
;-----------------------------------------------;
;       INT 13, function 00h - disk reset       ;
;-----------------------------------------------;
;
INT13F00:       call        IDERESET                    ; reset the host HDD
                mov         ah,INT13NOERR               ; return with no error
                clc                                     ; and successful completion
                ret
;
;-----------------------------------------------;
;       INT 13, function 01h - get status       ;
;-----------------------------------------------;
;
INT13F01:       push        ds
                mov         ax,BIOSDATASEG
                mov         ds,ax                       ; set a pointer to BIOS data area
                mov         al,[ds:bdDRIVESTATUS1]      ; get status byte of last command
                mov         ah,INT13NOERR               ; reset status byte to no error
                clc
                pop         ds
                ret
;
;-----------------------------------------------;
;       INT 13, function 02h - read disk        ;
;-----------------------------------------------;
;
INT13F02:       push        ds
;
                push        ax
                mov         ax,BIOSDATASEG              ; establish pointer to BIOS data
                mov         ds,ax
                pop         ax
;
;-----  convert CHS to LBA
;
                mov         byte [ds:bdIDEFEATUREERR],0 ; setup IDE command block, features not needed so '0'
                mov         [ds:bdIDESECTORS],al        ; sector count to read
                push        ax
                push        dx                          ; save parameters in AX and DX
                call        CHS2LBA                     ; convert CHS address to LBA
                jnc         .F02CMDSET                  ; no error continue with command setup
                mov         ah,INT13BADSEC              ; bad CHS error 'address mark not found or bad sector'
                mov         al,0                        ; nothing read
                add         sp,4                        ; adjust SP for saved registers AX and DX
                stc                                     ; signal error
                jmp         .F02EXIT                    ; conversion error, CHS tuple out of range
;
;-----   load and send IDE command to drive
;
.F02CMDSET:     mov         [ds:bdIDELBALO],al          ; low LBA byte (b0..b7)
                mov         [ds:bdIDELBAMID],ah         ; mid LBA byte (b8..b15)
                mov         [ds:bdIDELBAHI],dl          ; high LBA byte (b16..b23)
                and         dh,IDEDEVSELECT             ; device #0
                or          dh,IDELBASELECT             ; LBA addressing mode
                mov         [ds:bdIDEDEVLBATOP],dh      ; device, addressing and high LBA nibble (b24..b27)
                mov         byte [ds:bdIDECMDSTATUS],IDEREADSEC ; read command
                call        IDESENDCMD                  ; send command block to drive
                jnc         .F02GETRDDATA               ; no error, get read data
                mov         ah,INT13BADCMD              ; set 'bad command passed to driver'
                mov         al,0                        ; nothing read
                add         sp,4                        ; adjust SP for saved registers AX and DX
                stc
                jmp         .F02EXIT                    ; command could not be sent to drive
;
;-----  read data from drive
;
.F02GETRDDATA:  pop         dx
                pop         ax
                call        IDEREAD                     ; read data from drive
                jnc         .F02READOK                  ; no read errors
                mov         ah,INT13TOVERR              ; indicate 'time out, drive not ready' (could be something else, but all other causes elimnated before)
                mov         al,0                        ; nothing read
                stc
                jmp         .F02EXIT                    ; read failed, exit with error
.F02READOK:     mov         ah,INT13NOERR               ; no error, AL contains sectors read
                clc
;
.F02EXIT:       pop         ds                          ; restore DS and exit
                ret
;
;-----------------------------------------------;
;       INT 13, function 03h - write disk       ;
;-----------------------------------------------;
;
INT13F03:       push        ds
;
                push        ax
                mov         ax,BIOSDATASEG              ; establish pointer to BIOS data
                mov         ds,ax
                pop         ax
;
;-----  convert CHS to LBA
;
                mov         byte [ds:bdIDEFEATUREERR],0 ; setup IDE command block, features not needed so '0'
                mov         [ds:bdIDESECTORS],al        ; sector count to write
                push        ax
                push        dx                          ; save parameters in AX and DX
                call        CHS2LBA                     ; convert CHS address to LBA
                jnc         .F03CMDSET                  ; no error continue with command setup
                mov         ah,INT13BADSEC              ; bad CHS error 'address mark not found or bad sector'
                mov         al,0                        ; nothing written
                add         sp,4                        ; adjust SP for saved registers AX and DX
                stc
                jmp         .F03EXIT                    ; conversion error, CHS tuple out of range
;
;-----   load and send IDE command to drive
;
.F03CMDSET:     mov         [ds:bdIDELBALO],al          ; low LBA byte (b0..b7)
                mov         [ds:bdIDELBAMID],ah         ; mid LBA byte (b8..b15)
                mov         [ds:bdIDELBAHI],dl          ; high LBA byte (b16..b23)
                and         dh,IDEDEVSELECT             ; device #0
                or          dh,IDELBASELECT             ; LBA addressing mode
                mov         [ds:bdIDEDEVLBATOP],dh      ; device, addressing and high LBA nibble (b24..b27)
                mov         byte [ds:bdIDECMDSTATUS],IDEWRITESEC    ; write command
                call        IDESENDCMD                  ; send command block to drive
                jnc         .F03WRDATA                  ; no error, write data
                mov         ah,INT13BADCMD              ; set 'bad command passed to driver'
                mov         al,0                        ; nothing written
                add         sp,4                        ; adjust SP for saved registers AX and DX
                stc
                jmp         .F03EXIT                    ; command could not be sent to drive
;
;-----  write data to drive
;
.F03WRDATA:     pop         dx
                pop         ax
                call        IDEWRITE                    ; write data to drive
                jnc         .F03WRITEOK                 ; no write errors
                mov         ah,INT13TOVERR              ; indicate 'time out, drive not ready' (could be something else, but all other causes eliminated before)
                mov         al,0                        ; nothing written
                stc
                jmp         .F03EXIT                    ; write failed, exit with error
.F03WRITEOK:    mov         ah,INT13NOERR               ; no error, AL contains sectors written
                clc
;
.F03EXIT:       pop         ds                          ; restore DS and exit
                ret
;
;-----------------------------------------------;
;       INT 13, function 04h - verify track     ;
;-----------------------------------------------;
;
INT13F04:       mov         ah,INT13NOERR               ; return with no error
                clc                                     ; and successful completion
                ret                                     ; AL returned same as entered, sectors verified = sectors to verify
;
;-----------------------------------------------;
;       INT 13, function 05h - Format track     ;
;-----------------------------------------------;
;
INT13F05:       push        bx
                push        cx
                push        dx
                push        di
                push        es
;
                call        CHECKDRV                    ; check drive ID and point to drive data if drive is valid
                jnc         .F05VALIDDRV
                mov         ah,INT13BADCMD              ; signal 'bad parameter' error
                stc
                jmp         .F05EXIT
;
.F05VALIDDRV:   and         cl,11000000b                ; zero out lower track number bits in CL
                inc         cl                          ; CL index to track #1 on the cylinder
                mov         al,[es:di+ddDRVGEOSEC]      ; get sectors per track, [ES:DI] points to drive data table
                mov         ah,03h                      ; INT13/03h write sectors function
                mov         bx,cs
                mov         es,bx
                mov         bx,EMPTYSECTOR              ; setup [ES:BX] to point to dummy sector filled with 'format byte'
;
.SECFORMATLOOP: push        ax
                mov         al,1                        ; write 1 sector
                int         13h                         ; call function to write formatted sector
                jc          .F05ERR                      ; if error exit the formatting loop
                pop         ax                          ; retrieve AX
                inc         cl                          ; increment sector number in CL
                dec         al                          ; decrement sector count
                jnz         .SECFORMATLOOP              ; loop for remaining sectors
;
                mov         ah,INT13NOERR               ; 'no error' return code
                jmp         .F05EXIT
;
.F05ERR:        add         sp,2                        ; discard pushed AX
                stc                                     ; re-assert CY.f to indicate error
;
.F05EXIT:       pop         es
                pop         di
                pop         dx
                pop         cx
                pop         bx
                ret
;
;-----------------------------------------------;
;       INT 13, function 08h - get drive param  ;
;-----------------------------------------------;
;
INT13F08:       push        bx
                push        di
                push        es                          ; save registers assuming fixed disk call
;
                call        CHECKDRV                    ; check if drive exists
                jnc         .ValidDrive                 ; drive is valid, continue
                mov         ah,INT13BADPARAM            ; drive parameter is not valid, signal error 'bad parameter'
                stc
                jmp         .DrvNotValid
;
;-----  set common parameters for fixed disk and diskette
;
.ValidDrive:    mov         ch,[es:di+ddDRVGEOCYL]      ; ES:DI = top of drive table, get low byte of cylinder count
                mov         al,[es:di+ddDRVGEOCYL+1]    ; get high byte of cylinder count
                mov         cl,6
                shl         al,cl                       ; move 2 high order cylinder count bits
                add         al,[es:di+ddDRVGEOSEC]      ; add sectors per track
                mov         cl,al                       ; move to CL
                mov         dh,[es:di+ddDRVGEOHEAD]     ; get head count
                mov         ah,INT13NOERR               ; indicate no errors
;
;-----  distinguish between fixed disk and floppy
;
                cmp         dl,80h                      ; is this a fixed or floppy drive ID?
                jae         .FixedDisk                  ;  this is a fixed disk
;
                mov         bl,[es:di+ddCMOSTYPE]       ; get drive type
                add         di,ddDBT                    ; point DI at the DBT offset
                mov         dl,FLOPPYCNT                ;  get floppy drive count
                add         sp,6                        ; adjust stack and return
                clc
                ret
;
.FixedDisk:     mov         dl,FIXEDCNT
                clc
;
.DrvNotValid:   pop         es
                pop         di
                pop         bx
                ret
;
;-----------------------------------------------;
;       INT 13, function 15h - disk/DASD type   ;
;-----------------------------------------------;
;
INT13F15:       push        di
                push        es
                call        CHECKDRV                    ; check if drive exists
                jnc         .F15VALIDDRV                ; drive is valid, [ES:DI] points to drive info in ROM, continue
                xor         ah,ah                       ; drive not present
                stc
                jmp         .F15EXIT
.F15VALIDDRV:   mov         ah,[es:di+ddDASDTYPE]       ; get disk type
                cmp         dl,80h                      ; is this a fixed disk?
                jb          .F15FLOPPY                  ;  it is a floppy, so exit here
                mov         cx,[es:di+ddDRVMAXLBAHI]    ;  fixed disk, so get sector count high word
                mov         dx,[es:di+ddDRVMAXLBALO]    ;  and low word
.F15FLOPPY:     clc
.F15EXIT:       pop         es
                pop         di
                ret
;
;----------------------------------------------------;
;       INT 13, function 18h - media type for format ;
;----------------------------------------------------;
;
INT13F18:       push        bx
                call        CHECKDRV                    ; check if drive exists
                jnc         .F18VALIDDRV                ; drive is valid, [ES:DI] points to drive info in ROM, continue
                mov         ah,INT13UNSUPMED            ; drive parameter is not valid, signal error 'bad parameter'
                stc
                jmp         .F18EXIT
.F18VALIDDRV:   mov         bx,cx                       ; save CX
                cmp         bh,[es:di+ddDRVGEOCYL]      ; ES:DI = top of drive table, compare low byte of cylinder count
                jne         .F18NOTSUP                  ; error if not equal
                mov         al,[es:di+ddDRVGEOCYL+1]    ; get high byte of cylinder count
                mov         cl,6
                shl         al,cl                       ; move 2 high order cylinder count bits
                add         al,[es:di+ddDRVGEOSEC]      ; add sectors per track
                cmp         bl,al                       ; compare high order cylinder bits + sectors per track
                jne         .F18NOTSUP                  ; error if not equal
                add         di,ddDBT                    ; point DI at the DBT offset
                mov         ah,INT13NOERR               ; indicate no errors
                clc
                jmp         .F18EXIT
.F18NOTSUP:     mov         ah,INT13UNSUPMED            ; signal 'unsupported track/media'
                stc
.F18EXIT:       pop         bx
                ret
;
;----------------------------------------------------;
;       INT 13, function 20h - ???                   ;
;  ** implemented for DOS 6.22 compatibility !!      ;
;----------------------------------------------------;
;@@- definitions: http://www.ctyme.com/intr/rb-0667.htm
;
INT13F20:       mov         ah,INT13BADCMD              ; 01h invalid request
                stc                                     ; signal error
                ret
;
;-----------------------------------------------;
;       all ignored function exit here          ;
;-----------------------------------------------;
;
INT13IGNORE:    push        ds
                mov         ax,BIOSDATASEG              ; set pointer to BIOS data area
                mov         ds,ax
                mov         byte [ds:bdIDECMDSTATUS],0  ; clear drive errors by clearing
                mov         byte [ds:bdIDEFEATUREERR],0 ; both command block registers
                pop         ds
;
                mov         ah,INT13BADCMD              ; set error type to 'bad command passed to driver'
                stc                                     ; indicate error condition for ignored function
                ret                                     ; exit back to caller
;
;
;======================================
; static data
;======================================
;
;
;-----  drive parameters
;
; using IDE drive or CF Card in IDE mode as a host drive
; for emulated floppy and HDD.
; the table below enumerates the number of emulated
; floppy/HDD and their geometries.
; emulation will:
;  (1) calculate LBA number based on listed geometry
;  (2) add LBA offset that will position the emulated floppy/HDD
;      in the LBA range of the host drive.
;  (3) LBA from #2 shall not exceed maximum host drive addressable LBAs
;
DRVPARAM:       db          (FLOPPYCNT+FIXEDCNT)        ; attached drives (max of 3, 2 x floppy, 1 x HDD)
DRVTABLE:       dw          (FLP0+ROMOFF)               ; parameter table for drive 0 (floppy A:)
                dw          (FLP1+ROMOFF)               ; parameter table for drive 1 (floppy B:)
                dw          (FD0+ROMOFF)                ; parameter table for drive 2 (HDD C:)
;
FLP0:           db          00h                         ; [ddDRIVEID]    drive ID
                db          1                           ; [ddDASDTYPE]   diskette, no change detection present (see INT 13, 08h and 15h)
                db          4                           ; [ddCMOSTYPE]   1 = 5.25/360K, 2 = 5.25/1.2Mb, 3 = 3.5/720K, 4 = 3.5/1.44Mb
                dw          79                          ; [ddDRVGEOCYL]  # cylinders -> 3.5" floppy 1.44MB (0..79)
                db          1                           ; [ddDRVGEOHEAD] # heads (0..1)
                db          18                          ; [ddDRVGEOSEC]  # sectors/track (1..18)
                dd          FLLASTLBA                   ; zero-based last LBA number
                dd          F0HOSTOFFSET                ; [ddDRVHOSTOFF] LBA offset into IDE host drive
;
;----   values from: http://www.ctyme.com/intr/rb-2445.htm
;
FLP0DBT:        db          0dfh                        ; specify byte 1; step-rate time, head unload time
                db          02h                         ; specify byte 2; head load time, DMA mode
                db          25h                         ; timer ticks to wait before disk motor shutoff
                db          2                           ; bytes per sector code: 0 = 128, 1 = 256, 2 = 512, 3 = 1024
                db          18                          ; sectors per track (last sector number)
                db          1bh                         ; inter-block gap length/gap between sectors
                db          0ffh                        ; data length, if sector length not specified
                db          6ch                         ; gap length between sectors for format
                db          FORMATFILL                  ; fill byte for formatted sectors
                db          0fh                         ; head settle time in milliseconds
                db          5                           ; motor startup time in eighths of a second
;
FLP1:           db          01h                         ; drive ID
                db          1                           ; type = diskette, no change detection present (see INT 13, 08h and 15h)
                db          4                           ; CMOS drive type: 1 = 5.25/360K, 2 = 5.25/1.2Mb, 3 = 3.5/720K, 4 = 3.5/1.44Mb
                dw          79                          ; # cylinders -> 3.5" floppy 1.44MB (0..79)
                db          1                           ; # heads (0..1)
                db          18                          ; # sectors/track (1..18)
                dd          FLLASTLBA                   ; zero-based last LBA number
                dd          F1HOSTOFFSET                ; LBA offset into IDE host drive
FLP1DBT:        db          0dfh                        ; specify byte 1; step-rate time, head unload time
                db          02h                         ; specify byte 2; head load time, DMA mode
                db          25h                         ; timer ticks to wait before disk motor shutoff
                db          2                           ; bytes per sector code: 0 = 128, 1 = 256, 2 = 512, 3 = 1024
                db          18                          ; sectors per track (last sector number)
                db          1bh                         ; inter-block gap length/gap between sectors
                db          0ffh                        ; data length, if sector length not specified
                db          6ch                         ; gap length between sectors for format
                db          FORMATFILL                  ; fill byte for formatted sectors
                db          0fh                         ; head settle time in milliseconds
                db          5                           ; motor startup time in eighths of a second
;
FD0:            db          80h                         ; drive ID -- fixed disk 0
                db          3                           ; type = HDD, fixed disk (see INT 13, 15h)
                db          224                         ; CMOS drive type: 1 = 5.25/360K, 2 = 5.25/1.2Mb, 3 = 3.5/720K, 4 = 3.5/1.44Mb
                dw          (MAXCYL-1)                  ; # cylinders 0..(MAXCYL-1)
                db          (MAXHEAD-1)                 ; # heads 0..(MAXHEAD-1)
                db          MAXSEC                      ; # sectors/track 1..MAXSEC
                dd          FDLASTLBA                   ; zero-based last LBA number
                dd          FDHOSTOFFSET                ; LBA offset into IDE host drive
;
;-----  16-byte fixed disk parameter table
; https://www.win.tue.nl/~aeb/linux/hdtypes/hdtypes-1.html
; valus mimic VMware environement
;
FD0PARAM:       dw          MAXCYL                      ; ( 0) maximum number of cylinders
                db          MAXHEAD                     ; ( 2) maximum number of heads
                dw          3fa0h                       ; ( 3) starting reduced-write current cylinder
                dw          0ffffh                      ; ( 5) starting write precompensation cylinder
                db          0                           ; ( 7) maximum ECC data burst length
                db          00001000b                   ; ( 8) options https://www.win.tue.nl/~aeb/linux/hdtypes/hdtypes-2.html
                db          41h                         ; ( 9) standard timeout value
                db          10h                         ; (10) timeout value for format drive
                db          10h                         ; (11) timeout value for check drive
                dw          3ch                         ; (12) landing zone
                db          MAXSEC                      ; (14) sectors per track
                db          6ah                         ; (15) reserved
;
;-----  FDPT drive parameters format
;
;DRV2DBT:        dw          MAXCYL                      ; ( 0) # of cylinders @@- http://web.inter.nl.net/hcc/J.Steunebrink/bioslim.htm
;                db          MAXHEAD                     ; ( 2) # of heads
;                db          0                           ; ( 3) reserved
;                db          0                           ; ( 4) reserved
;                dw          0                           ; ( 5) starting write precompensation cylinder number
;                db          0                           ; ( 7) reserved
;                db          00001000b                   ; ( 8) control byte
;                dw          0                           ; ( 9) reserved
;                db          0                           ; (11) reserved
;                dw          0                           ; (12) cylinder number of landing zone
;                db          MAXSEC                      ; (14) # sectors per track
;                db          0                           ; (15) reserved
;
;-----  sector filled with formatting byte to use for INT13/05 format track
;
EMPTYSECTOR:    times 512 db FORMATFILL                 ; 512 bytes for sector formatting
;
;-----  text strings
;
CRZ:            db          CR, 0
LFZ:            db          LF, 0
TABZ:           db          TAB, 0
;
BANNER:         db          "XT New Bios, 8088 cpu", CR, LF
                db          "Eyal Abraham, 2013 (c)", CR, LF
                db          "build: "
                db          CR, LF
;
CRLF:           db          CR, LF, 0                   ; this is still part of the BANNER: ...
;
OKMSG:          db          "ok", CR, LF, 0
FAILMSG:        db          "fail", CR, LF, 0
ALTFLPMSG:      db          "alternate floppy-0 image number: ", 0
KBMSG:          db          "KB", 0
IDEINITMSG:     db          "IDE initialization ", 0
IDERSTMSG:      db          "(reset) ", 0
IDENOTRDY:      db          "- not ready after power-on - ", 0
IDEDIAGMSG:     db          "IDE diagnostics ", 0
IDEDISWRCMSG:   db          "IDE mode disable write cache ", 0
IDEDIS8BITMSG:  db          "IDE mode 16-bit ", 0
IDEIDENTITYMSG: db          "IDE identity ", 0
CYLMSG:         db          "  cylinders  ", 0
HEADSMSG:       db          "  heads      ", 0
SECMSG:         db          "  sectors    ", 0
SERIALMSG:      db          "  serial     [", 0
MODELMSG:       db          "  model      [", 0
DRIVEEMULMSG:   db          "emulated drive ", CR, LF, 0
TYPE1MSG:       db          "  type       01 diskette, no change detection", CR, LF, 0
TYPE2MSG:       db          "  type       02 diskette, change detection", CR, LF, 0
TYPE3MSG:       db          "  type       03 fixed disk", CR, LF, 0
LBAOFFMSG:      db          "  LBA offset ", 0
;
CHECKSUMBYTE:   db          055h                        ; value to pad checksum to 0
;
                db ROMPAD dup(0)                        ; pad with zeros through end of last 512-byte block
;
; -- end of file --
;