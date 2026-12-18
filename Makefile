CC      := clang
LD      := lld-link
CFLAGS  := -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
           -fshort-wchar -mno-red-zone -mno-stack-arg-probe -mgeneral-regs-only \
           -O2 -Wall -Wextra
LDFLAGS := -subsystem:efi_application -entry:efi_main -nodefaultlib

HOST_CC     := clang
HOST_CFLAGS := -O2 -Wall -Wextra -pthread

all: acll_shim.efi bench_worker

acll_shim.obj: src/acll_shim.c
	$(CC) $(CFLAGS) -c $< -o $@

acll_shim.efi: acll_shim.obj
	$(LD) $(LDFLAGS) -out:$@ $<

bench_worker: src/bench_worker.c
	$(HOST_CC) $(HOST_CFLAGS) $< -o $@

install:
	@chmod +x bin/acll install.sh uninstall.sh scripts/extract-offset.sh
	@exec bash ./install.sh

uninstall:
	@chmod +x uninstall.sh
	@exec bash ./uninstall.sh

clean:
	rm -f acll_shim.obj acll_shim.efi bench_worker

.PHONY: all install uninstall clean
