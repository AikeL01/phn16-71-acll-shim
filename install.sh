#!/usr/bin/env bash
set -euo pipefail

FORCE=0
APPLY_ORDER=0
ACLL_VAL=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force) FORCE=1; shift ;;
        --apply-bootorder) APPLY_ORDER=1; shift ;;
        --value) ACLL_VAL="${2:-}"; shift 2 ;;
        *) echo "Usage: sudo ./install.sh [--value 88] [--apply-bootorder] [--force]"; exit 1 ;;
    esac
done

[[ $EUID -eq 0 ]] || { echo "Run with sudo." >&2; exit 1; }

# 1. Hardware & BIOS sanity check
PRODUCT="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
BIOS_VER="$(cat /sys/class/dmi/id/bios_version 2>/dev/null || true)"
if [[ "$FORCE" -ne 1 ]]; then
    [[ "${PRODUCT^^}" == *"PHN16-71"* ]] || { echo "Unexpected model: $PRODUCT (use --force to override)" >&2; exit 1; }
    [[ "${BIOS_VER^^}" == *"1.20"* ]]    || { echo "Unexpected BIOS: $BIOS_VER, expected 1.20 (use --force to override)" >&2; exit 1; }
fi

# 2. Build shim as invoking user if SUDO_USER is set
if [[ -n "${SUDO_USER:-}" ]]; then
    sudo -u "$SUDO_USER" make
else
    make
fi

# 3. Auto-detect ESP, disk, partition, and Limine binary
ESP="$(bootctl --print-esp-path 2>/dev/null || findmnt -no TARGET /boot)"
SRC="$(realpath "$(findmnt -no SOURCE "$ESP")")"
DISK="/dev/$(lsblk -no PKNAME "$SRC")"
PART="$(lsblk -no PARTN "$SRC")"

LIMINE_PATH="$(find "$ESP/EFI" -maxdepth 3 -iname "limine_x64.efi" 2>/dev/null | head -n1 || true)"
[[ -n "$LIMINE_PATH" ]] || { echo "Could not find limine_x64.efi under $ESP/EFI" >&2; exit 1; }
CHAINLOAD="\\${LIMINE_PATH#"$ESP/"}"
CHAINLOAD="${CHAINLOAD//\//\\}"

# 4. Install shim, CLI, and config (preserve existing acll.conf on upgrades)
install -d "$ESP/EFI/acll"
install -m 0644 acll_shim.efi "$ESP/EFI/acll/acll_shim.efi"
install -m 0755 bin/acll /usr/local/bin/acll

CONF="$ESP/EFI/acll/acll.conf"
if [[ ! -f "$CONF" ]]; then
    cp acll.conf.example "$CONF"
    sed -i "s|^chainload=.*|chainload=${CHAINLOAD}|" "$CONF"
    if [[ -n "$ACLL_VAL" ]]; then
        sed -i "s|^value=.*|value=${ACLL_VAL}|" "$CONF"
    fi
    echo "Created $CONF (verify offset= before testing!)"
else
    echo "Kept existing $CONF"
fi

# 5. Register/refresh EFI entry without duplicating
EXISTING_ID="$(efibootmgr | awk '/ACLL-Limine/{gsub(/Boot|\*/,"",$1); print $1; exit}')"
if [[ -n "$EXISTING_ID" ]]; then
    efibootmgr -b "$EXISTING_ID" -B >/dev/null
fi

efibootmgr --create-only --disk "$DISK" --part "$PART" \
    --label "ACLL-Limine" --loader '\EFI\acll\acll_shim.efi' >/dev/null

NEW_ID="$(efibootmgr | awk '/ACLL-Limine/{gsub(/Boot|\*/,"",$1); print $1; exit}')"

if [[ "$APPLY_ORDER" -eq 1 ]]; then
    CUR_ORDER="$(efibootmgr | awk -F': ' '/^BootOrder:/{print $2}')"
    CLEAN_ORDER="$(echo "$CUR_ORDER" | tr ',' '\n' | grep -vx "$NEW_ID" | paste -sd,)"
    efibootmgr -o "${NEW_ID},${CLEAN_ORDER}" >/dev/null
    echo "Installed ACLL-Limine (Boot${NEW_ID}) as primary BootOrder."
else
    efibootmgr -n "$NEW_ID" >/dev/null
    echo "Installed ACLL-Limine (Boot${NEW_ID}) and set BootNext=${NEW_ID} for a safe 1-reboot test."
    echo "If it boots cleanly, run: sudo ./install.sh --apply-bootorder"
fi
