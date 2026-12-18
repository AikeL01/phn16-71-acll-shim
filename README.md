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
acll doctor                # verifies offset, chainload binary, bench_worker, BootOrder, and MSR 0x607
```

Capture your stock baseline and step down safely:
```bash
acll baseline              # while on stock 170, saves reference for your power profile
acll 120 --dry-run         # preview change & estimated mV droop
acll 120                   # 1.20 mOhm (safe starting point)
# reboot once
acll bench                 # compares against stock 170 & checks CSR / CEP
```
Or run the guided multi-reboot stepping workflow:
```bash
acll tune start
# reboot when prompted and re-run `acll tune` after each boot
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
1. Capture a stock `170` baseline first (`acll baseline`) on AC power.
2. Start conservative around **`120`** and step down gradually (`10` at a time, then `5` near `100`).
3. After each reboot, run `acll bench`:
   * **`CSR` (`f_busy / f_pstate` via `APERF`/`MPERF`)** should stay `>= 0.97` on P-cores.
   * **Warning sign of CEP:** If `CSR` drops below `0.94` or throughput + power drop together while `MSR 0x198` stays high (and `0x64F` shows no Thermal/PROCHOT limit), CEP is clock-stretching—raise the value back up by `5`–`10`.

---

## Daily CLI (`acll`) — Linux

*(Auto-elevates via `sudo`. Accepts both decimal `120` and hex `0x78`.)*

| Command | What it does |
| :--- | :--- |
| `acll status [--json\|-v]` | Shows live CPU AC/DC Loadline (`MSR 0x607`), power profile, `BootOrder`, and state |
| `acll <val> [--dry-run]` | Sets AC Loadline (e.g. `acll 110` or `acll 0x6E`), arms `.rearm` & trial rollback |
| `acll stock` | Resets AC Loadline to stock `170` (`1.70 mΩ`) |
| `acll off` / `acll on` | Bypasses or re-enables `CpuSetup` patching (still chainloads your OS normally) |
| `acll doctor` | Checks offset sanity, DMI/BIOS match, chainload binary, `bench_worker`, `BootOrder`, `MSR 0x607` |
| `acll baseline` | Saves/inspects/clears a stock `170` reference for the active `platform_profile` & AC state |
| `acll bench [--quick]` | 2-phase (`P-Core Peak` + `All-Core`) AVX2/FMA load checking `CSR`, `VID`, RAPL, `0x64F`, and MCEs |
| `acll tune` | Stateful multi-boot coarse-to-binary-search stepping workflow against your `170` baseline |
| `acll history` | Displays historical `bench` / `tune` runs from `/var/lib/acll/history.jsonl` |
| `acll extract <BIOS.zip>` | Unpacks Insyde `.exe`/`.fd` or `flashrom` dumps and prints `CpuSetup` IFR offsets |
| `acll sleep-guard on\|off` | Toggles a `systemd-sleep` hook that notifies via `notify-send` if `s2idle` reverts ACLL |

*(Changing AC Loadline values always requires a reboot—Intel locks VR mailbox writes before the OS boots.)*

---

## How It Works

### 1. Static `CpuSetup` GUID (`B08F97FF-E6E8-4193-A997-5E9E9B0ADB32`)
This GUID is Intel’s fixed reference-firmware identifier (`gCpuSetupVariableGuid`) for the `CpuSetup` NVRAM variable—it does not vary per laptop. Only the byte **`offset=`** inside `CpuSetup` (`0x132`) depends on the BIOS build.

### 2. Single-Reboot `.rearm` & Trial Auto-Rollback
During early POST, Acer’s BIOS reads `CpuSetup[0x132]`, applies it to the CPU VR, and **resets `CpuSetup[0x132]` back to `170`**.
1. Changing a value via `acll` writes `\EFI\acll\.rearm` (and `\EFI\acll\.trial_arm` containing `last_good` for aggressive drops).
2. Boot 1: `acll_shim.efi` patches `CpuSetup`, **deletes `.rearm`**, and issues one `EfiResetCold` reset.
3. Boot 2: POST applies the value; `acll_shim.efi` moves `.trial_arm` -> `.trial_active` and chainloads the OS. Once Linux reaches `multi-user.target`, `acll-confirm.service` confirms live `MSR 0x607` and removes `.trial_active`.
4. If Boot 2 crashes before confirming, the next boot detects `.trial_active`, automatically reverts `CpuSetup` back to `last_good`, writes `.trial_failed`, and resets cleanly.

### 3. Linux Verification (`MSR 0x607`, `APERF`/`MPERF`, `0x198`, `0x64F`, & RAPL)
* `acll status` reads Intel’s **VR BIOS Mailbox (`MSR 0x607` / `0x608`)** via `SVID_GET_ACDC_LOADLINE` (`cmd 0x18`, `subcmd 0x01`) and distinguishes `[ACTIVE]`, `[PENDING REBOOT]`, and `[REVERTED BY SLEEP/BIOS]`.
* `acll bench` splits P-cores vs E-cores, measures `APERF`/`MPERF` effective clocks against `MSR 0x198` (`CSR`), disambiguates `PL1`/`PL2`/`Thermal`/`PROCHOT`/`EDP` via `MSR 0x64F`, checks `IA32_MCi_STATUS` for new MCEs, and compares throughput/power against your saved `170` baseline.

### 4. Built-in Safety Guards
* **Value & Offset guards:** Refuses `offset <= 0x10` unless `allow_unsafe=1`, clamps values to `30..250` in the shim (`50..250` in CLI), checks BIOS version against `profiles/offsets.csv`, and warns on large downward drops.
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

Removes `ACLL-Boot` from UEFI NVRAM, deletes `\EFI\acll` from the ESP, and removes the `acll` CLI, systemd units, and `/var/lib/acll` while leaving your OS bootloader untouched.
