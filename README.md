# phn16-71-acll-shim

Silent, OS-agnostic UEFI shim + CLI to persist **Core/IA AC Loadline** on every boot for the **Acer Predator Helios Neo 16 (`PHN16-71`, tested on BIOS `V1.18`–`V1.20`)**.

On the `PHN16-71`, Intel Undervolt Protection blocks standard OS voltage offsets (ThrottleStop / XTU / `intel-undervolt`), and Acer’s BIOS resets AC Loadline back to stock (`170` = `1.70 mΩ`) on every reboot.  
`acll_shim.efi` patches `CpuSetup` in UEFI before your OS bootloader starts, then silently chainloads **Limine**, **systemd-boot**, **GRUB**, **rEFInd**, or **Windows Boot Manager**.

---

## Requirements & Notes
* **Secure Boot must be OFF** (the compiled `.efi` binary is unsigned).
* **Sleep (`s2idle`) caveat:** Resuming from Modern Standby (`s2idle`) bypasses UEFI POST and can revert AC Loadline back to `170`. Use **Hibernate** to preserve the undervolt across sleep, or enable `acll sleep-guard on` on Linux to be notified if wake reverted it.
* **Verified BIOS offset (`V1.18`–`V1.20`):** `CpuSetup` offset **`0x132`**, size **`2` bytes (16-bit)** (`Core/IA VR Settings -> AC Loadline`). Stock is `170` (`1.70 mΩ`); DC Loadline stays untouched at `170` for accurate power telemetry.

---

## Quick Install

### Linux (Any / Arch / CachyOS / Debian / Ubuntu / Fedora)
```bash
git clone https://github.com/AikeL01/phn16-71-acll-shim.git
cd phn16-71-acll-shim

sudo make install          # builds acll_shim.efi + bench_worker, sets BootNext
sudo ./install.sh --apply  # adds ACLL-Boot to top of BootOrder (also visible in F12)
acll doctor                # verifies offset, chainload binary on ESP, BootOrder, and MSR 0x607
