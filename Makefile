CC          := clang
LD          := lld-link
EFI_CFLAGS  := -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
               -fshort-wchar -mno-red-zone -mno-stack-arg-probe -mgeneral-regs-only \
               -O2 -Wall -Wextra
EFI_LDFLAGS := -subsystem:efi_application -entry:efi_main -nodefaultlib

HOST_CC     := clang
HOST_CFLAGS := -O2 -Wall -Wextra

all: acll_shim.efi acll-vr

acll_shim.obj: src/acll_shim.c
	$(CC) $(EFI_CFLAGS) -c $< -o $@

acll_shim.efi: acll_shim.obj
	$(LD) $(EFI_LDFLAGS) -out:$@ $<

acll-vr: src/acll_vr.c
	$(HOST_CC) $(HOST_CFLAGS) $< -o $@

install: all
	@chmod +x bin/acll install.sh uninstall.sh
	@exec sh ./install.sh

uninstall:
	@chmod +x uninstall.sh
	@exec sh ./uninstall.sh

clean:
	rm -f acll_shim.obj acll_shim.efi acll-vr

.PHONY: all install uninstall clean
