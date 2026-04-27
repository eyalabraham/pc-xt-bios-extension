# -------------------------------------
#  This make file is for compiling the 
#  PC/XT BIOS extension ROM
#
#  Use:
#    clean      - clean environment
#    all        - build all outputs
#    bin        - build binary output
#    srec       - build S-record output
#
# -------------------------------------

BINDIR = .
DEPENDENCIES = bios-extension.asm iodef.asm memdef.asm

all: bin srec

bin: $(DEPENDENCIES)
	nasm -f bin bios-extension.asm -o $(BINDIR)/bios-extension.bin -l $(BINDIR)/bios-extension.lst
	./checksum.sh $(BINDIR)/bios-extension.bin

srec: $(DEPENDENCIES)
	nasm -f srec bios-extension.asm -o $(BINDIR)/bios-extension.srec -l $(BINDIR)/bios-extension.lst

.PHONY: CLEAN

clean:
	rm -f $(BINDIR)/*bin
	rm -f $(BINDIR)/*srec
	rm -f $(BINDIR)/*lst
