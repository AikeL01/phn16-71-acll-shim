CC      := clang
LD      := lld-link
CFLAGS  := -target x86_64-unknown-windows -ffreestanding -fno-stack-protector \
           -fshort-wchar -mno-red-zone -mno-stack-arg-probe -mgeneral-regs-only \
           -O2 -Wall -Wextra
LDFLAGS := -subsystem:efi_application -entry:efi_main -nodefaultlib

PREFIX  ?= /usr/local
ESP     ?= /boot/efi

all: acll_shim.efi

acll_shim.obj: acll_shim.c
	$(CC) $(CFLAGS) -c $< -o $@

acll_shim.efi: acll_shim.obj
	$(LD) $(LDFLAGS) -out:$@ $<

install: acll_shim.efi
	install -d "$(DESTDIR)$(ESP)/EFI/acll" "$(DESTDIR)$(PREFIX)/bin"
	install -m 0644 acll_shim.efi "$(DESTDIR)$(ESP)/EFI/acll/acll_shim.efi"
	[ -f "$(DESTDIR)$(ESP)/EFI/acll/acll.conf" ] || \
		install -m 0644 acll.conf.example "$(DESTDIR)$(ESP)/EFI/acll/acll.conf"
	install -m 0755 acll "$(DESTDIR)$(PREFIX)/bin/acll"
	@echo "Installed to $(ESP)/EFI/acll and $(PREFIX)/bin/acll"
	@echo "Configure $(ESP)/EFI/acll/acll.conf, then create a UEFI entry with efibootmgr (see README.md)."

uninstall:
	rm -rf "$(DESTDIR)$(ESP)/EFI/acll" "$(DESTDIR)$(PREFIX)/bin/acll"
	@echo "Removed files. Delete the NVRAM entry manually with: efibootmgr -b <ID> -B"

clean:
	rm -f acll_shim.obj acll_shim.efi

.PHONY: all install uninstall clean
