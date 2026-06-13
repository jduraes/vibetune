ROOT := ..
SDCC   := C:/Program Files/SDCC/bin
TOOLS  := $(ROOT)/../RomWBW/Tools
TASM   := $(TOOLS)/tasm32/tasm.exe

INCLUDES := -Iinclude
CFLAGS   := -mz80 -c --std-sdcc99 $(INCLUDES)
LDFLAGS  := -mz80 --no-std-crt0 --code-loc 0x0100 --data-loc 0x4100
RELS     := src/classify.rel src/cli.rel src/cpm.rel src/engine.rel src/load.rel \
            src/main.rel src/playlist.rel src/shared.rel src/ui.rel src/vtunecfg.rel
DEST     := $(ROOT)/cvtune.com
ENGINE_OFF := 6F00

.PHONY: all clean engine deploy

all: $(DEST)

$(ROOT)/cvtune/asm/engine.bin: $(ROOT)/cvtune/asm/engine.asm
	cd $(ROOT) && $(TASM) -t80 -b -g3 -dWBW cvtune/asm/engine.asm cvtune/asm/engine.bin

asm/engine_asm.rel: asm/engine_asm.asm
	cd asm && $(SDCC)/sdasz80 -o engine_asm.rel engine_asm.asm

asm/crt0.rel: asm/crt0.asm
	cd asm && $(SDCC)/sdasz80 -o crt0.rel crt0.asm

asm/cpm_asm.rel: asm/cpm_asm.asm
	cd asm && $(SDCC)/sdasz80 -o cpm_asm.rel cpm_asm.asm

src/%.rel: src/%.c
	cd src && $(SDCC)/sdcc $(CFLAGS) $<

obj/cvtune.ihx: $(RELS) asm/crt0.rel asm/engine_asm.rel asm/cpm_asm.rel $(ROOT)/cvtune/asm/engine.bin
	cd src && $(SDCC)/sdcc $(LDFLAGS) -o ../obj/cvtune.ihx ../asm/crt0.rel ../asm/engine_asm.rel ../asm/cpm_asm.rel \
	  classify.rel cli.rel cpm.rel engine.rel load.rel main.rel playlist.rel shared.rel ui.rel vtunecfg.rel

$(DEST): obj/cvtune.ihx $(ROOT)/cvtune/asm/engine.bin
	cd obj && $(SDCC)/packihx cvtune.ihx > cvtune.bin
	cd obj && $(SDCC)/makebin -p -o 256 cvtune.ihx cvtune.com
	powershell -NoProfile -Command "$$off=0x$(ENGINE_OFF); $$com=[IO.File]::ReadAllBytes('obj/cvtune.com'); $$eng=[IO.File]::ReadAllBytes('$(ROOT)/cvtune/asm/engine.bin'); $$need=$$off+$$eng.Length; if($$com.Length -lt $$need){ $$n=New-Object byte[] $$need; [Array]::Copy($$com,0,$$n,0,$$com.Length); $$com=$$n }; [Array]::Copy($$eng,0,$$com,$$off,$$eng.Length); [IO.File]::WriteAllBytes('obj/cvtune.com',$$com)"
	cp obj/cvtune.com $(DEST)
	-cp $(DEST) $(ROOT)/../RomWBW/Binary/Apps/

clean:
	rm -f asm/*.rel $(ROOT)/cvtune/asm/engine.bin obj/* src/*.rel src/*.asm src/*.lst src/*.sym src/*.map

deploy: $(DEST)
	cp $(DEST) $(ROOT)/../RomWBW/Binary/Apps/
