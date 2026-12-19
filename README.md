# phn16-71-acll-shim

Minimal UEFI shim and CLI to persist **Core/IA AC Loadline** on the **Acer Predator Helios Neo 16 (`PHN16-71`, BIOS `V1.18`–`V1.20`)**.

Intel Undervolt Protection blocks OS voltage offsets, and Acer's BIOS resets `CpuSetup[0x132]` back to `170` (`1.70 mΩ`) on every boot. `acll_shim.efi` patches `CpuSetup` in UEFI before chainloading your OS bootloader.

## Requirements

* **Secure Boot OFF** (unsigned `.efi` binary, and Linux `msr` writes require lockdown disabled)
* Build/runtime tools: `clang`, `lld`, `efibootmgr`, `make`
* **Sleep caveat:** Resuming from `s2idle` bypasses UEFI POST and can revert AC Loadline to `170`. Use **Hibernate** to keep the setting across sleep.

## Install

```sh
git clone https://github.com/AikeL01/phn16-71-acll-shim.git
cd phn16-71-acll-shim

sudo make install         # builds acll_shim.efi + acll-vr, sets BootNext for 1 test boot
# reboot once to verify clean boot, then make permanent:
sudo ./install.sh --apply
```

## Usage

```sh
acll                      # show state, config, boot chain, and live MSR 0x607
acll 120                  # set AC Loadline to 1.20 mOhm (accepts 30..250 or 0xHEX)
acll 120 --reboot         # set and reboot immediately
acll stock                # reset to stock 170
acll off / acll on        # bypass or re-enable patching (still chainloads OS)
acll offset 0x132         # change CpuSetup byte offset
acll chainload \EFI\...   # change primary chainload target
```

To read live VR values directly:

```sh
sudo acll-vr
```

## How It Works

1. `\EFI\acll\acll.conf` holds 4 keys: `enabled`, `offset`, `value`, and `chainload`.
2. When you change a value with `acll`, it writes `\EFI\acll\.rearm`.
3. On the next boot, `acll_shim.efi` writes the 16-bit `value` to `CpuSetup[offset]`, deletes `.rearm`, and issues a cold reset so the BIOS applies the value early in POST.
4. On normal boots (without `.rearm`), it ensures `CpuSetup[offset]` is set before chainloading `chainload=` (falling back to common EFI bootloaders if missing).

## Updating BIOS (`V1.21+`)

1. Run `acll off` before flashing.
2. Extract the new BIOS IFR with `UEFIExtract` + `ifrextractor` and check `CpuSetup` → `Core/IA VR Settings` → `AC Loadline` (`VarOffset`).
3. Update the offset and re-enable:
   ```sh
   acll offset 0xNEW_OFFSET
   acll 120
   ```

## Uninstall

```sh
sudo make uninstall
```
