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

sudo make install          # builds acll_shim.efi, matches PHN16-71 profile, sets BootNext
sudo ./install.sh --apply  # adds ACLL-Boot to top of BootOrder (also visible in F12)
acll doctor                # verifies offset, chainload binary on ESP, BootOrder, and MSR 0x607
```
Set your starting value (see **Tuning Guide** below), reboot once, and verify:
```bash
acll 120                   # 1.20 mOhm (safe starting point)
# reboot once
acll status
```

### Windows 10 / 11
1. Grab `acll_shim.efi` from the **Actions** workflow artifact (or install LLVM via `winget install LLVM.LLVM` to compile locally).
2. Place `acll_shim.efi` in the repo root, then run PowerShell as Administrator:
```powershell
.\windows\install.ps1 -Value 120
# Reboot once to verify BootNext, then make permanent:
.\windows\install.ps1 -ApplyBootOrder
```
*(On Windows, live `IA Domain Loadline (AC/DC)` can be checked under **Central Processor(s)** in **HWiNFO64** System Summary.)*

---

## Tuning Guide (Finding Your Chip's Sweet Spot)
Values are in `1/100 mΩ` (`170` = `1.70 mΩ` stock, `120` = `1.20 mΩ`, `100` = `1.00 mΩ`). Every CPU sample behaves differently:
1. Start conservative around **`110`–`120`** and step down gradually (`5`–`10` at a time).
2. After each change + reboot, check **both** stability and **CEP (Current Excursion Protection)**:
   * On Linux, run `acll bench` (and a benchmark like `7z b` / Cinebench / compile workload) at stock `170` vs your lowered value.
   * **Warning sign of CEP:** If temps/watts drop sharply *and* clock speeds or benchmark scores suddenly plummet, CEP is clock-stretching—raise the value back up by `5`–`10`.

---

## Daily CLI (`acll`) — Linux & Windows

*(Auto-elevates via `sudo` / UAC. Accepts both decimal `120` and hex `0x78`.)*

| Command | What it does |
| :--- | :--- |
| `acll status` | Shows `acll.conf`, EFI `BootOrder`, and (on Linux) **live CPU AC/DC Loadline via `MSR 0x607`** |
| `acll <val>` | Sets AC Loadline (e.g. `acll 110` or `acll 0x6E`) and arms the 1-reboot `.rearm` handshake |
| `acll stock` | Resets AC Loadline to stock `170` (`1.70 mΩ`) |
| `acll off` / `acll on` | Bypasses or re-enables `CpuSetup` patching (still chainloads your OS normally) |
| `acll doctor` | Checks offset sanity, verifies `chainload=` file exists on ESP, and checks `BootOrder` |
| `acll bench` *(Linux)* | 5-second all-core load test reporting `MSR 0x198` (Ratio + VID), RAPL Watts, and `coretemp` |
| `acll extract <BIOS.zip>` *(Linux)* | Unpacks Insyde `.exe`/`.fd` or `flashrom` dumps and prints `CpuSetup` IFR offsets |
| `acll sleep-guard on\|off` *(Linux)* | Toggles a `systemd-sleep` hook that notifies via `notify-send` if `s2idle` reverts ACLL |

*(Changing AC Loadline values always requires a reboot—Intel locks VR mailbox writes before the OS boots.)*

---

## How It Works

### 1. Static `CpuSetup` GUID (`B08F97FF-E6E8-4193-A997-5E9E9B0ADB32`)
This GUID is Intel’s fixed reference-firmware identifier (`gCpuSetupVariableGuid`) for the `CpuSetup` NVRAM variable—it does not vary per laptop. Only the byte **`offset=`** inside `CpuSetup` (`0x132`) depends on the BIOS build.

### 2. Single-Reboot `.rearm` Handshake
During early POST, Acer’s BIOS reads `CpuSetup[0x132]`, applies it to the CPU VR, and **resets `CpuSetup[0x132]` back to `170`**. Because `acll_shim.efi` runs *after* POST, a naive patch takes two manual reboots whenever you change values.  
Instead:
1. Changing a value via `acll` writes a 0-byte `\EFI\acll\.rearm` sentinel to the ESP.
2. On the next boot, `acll_shim.efi` writes the new value to `CpuSetup`, **deletes `.rearm`**, and issues a single `EfiResetCold` reset only if deletion succeeded.
3. Seconds later, POST applies the new value, sees `.rearm` is gone, re-arms `CpuSetup` for subsequent boots, and chainloads your OS.

### 3. Linux Verification (`MSR 0x607` & `MSR 0x198`)
* `acll status` reads Intel’s **VR BIOS Mailbox (`MSR 0x607` / `0x608`)** via `SVID_GET_ACDC_LOADLINE` (`cmd 0x18`, `subcmd 0x01`) and compares live hardware mΩ against `acll.conf` (`[ACTIVE]` vs `[PENDING REBOOT]`).
* `acll bench` samples **`MSR 0x198`** (`IA32_PERF_STATUS` Ratio + VID) and **`intel-rapl`** under load to confirm real VID/power reductions without CEP throttling.

### 4. Built-in Safety Guards
* **Offset guard:** Refuses `offset <= 0x10` in both the shim and CLI unless `allow_unsafe=1` / `--unsafe` is explicitly set.
* **Fallback bootloader chain:** If `chainload=` is missing or you switch OS/bootloaders, `acll_shim.efi` automatically falls back across common EFI bootloaders (`limine`, `systemd-boot`, `bootmgfw.efi`, `refind`, `grub`) rather than stranding you unbootable.
* **Safe testing first:** `sudo make install` uses `BootNext` first before committing `BootOrder` with `--apply`.

---

## Updating to a Future BIOS (`V1.21+`)
Offsets can shift across major BIOS updates (`install.sh` checks DMI `bios_version` before applying the `PHN16-71` profile). Before re-enabling after a BIOS update:
1. Run `acll off` before flashing.
2. Extract the new BIOS IFR:
   ```bash
   acll extract ~/Downloads/BIOS_Acer_1.XX.zip
   # or from a flashrom SPI dump: acll extract bios_dump.bin
   ```
3. Verify **`Core/IA VR Settings` → `AC Loadline`** (`VarOffset` and `Size: 16` = `2`), then update:
   ```bash
   acll offset 0xNEW_OFFSET 2
   acll 120
   ```

---

## Uninstall
* **Linux:** `sudo make uninstall`
* **Windows:** `.\windows\uninstall.ps1`

Removes `ACLL-Boot` from UEFI NVRAM, deletes `\EFI\acll` from the ESP, and removes the `acll` CLI + sleep hook while leaving your OS bootloader untouched.
