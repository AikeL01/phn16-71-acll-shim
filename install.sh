#!/usr/bin/env bash
set -euo pipefail

FORCE=0
APPLY_ORDER=0
ACLL_VAL=""
ACLL_OFFSET=""
CHAINLOAD_ARG=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force) FORCE=1; shift ;;
        --apply-bootorder|--apply) APPLY_ORDER=1; shift ;;
        --value) ACLL_VAL="${2:-}"; shift 2 ;;
        --offset) ACLL_OFFSET="${2:-}"; shift 2 ;;
        --chainload) CHAINLOAD_ARG="${2:-}"; shift 2 ;;
        --[0-9]*) ACLL_VAL="${1#--}"; shift ;;
        [0-9]*) ACLL_VAL="$1"; shift ;;
        *) echo "Usage: sudo ./install.sh [88 | --value 88] [--offset 0xHEX] [--chainload '\\EFI\\...'] [--apply] [--force]"; exit 1 ;;
    esac
done

[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

# 1. Hardware & BIOS sanity check
PRODUCT="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
BIOS_VER="$(cat /sys/class/dmi/id/bios_version 2>/dev/null || true)"
if [[ "$FORCE" -ne 1 ]]; then
    if [[ "${PRODUCT^^}" != *"PHN16-71"* || "${BIOS_VER^^}" != *"1.20"* ]]; then
        echo "Warning: Detected '$PRODUCT' BIOS '$BIOS_VER' (expected PHN16-71 / V1.20)."
        read -rp "Continue anyway? [y/N]: " ans
        [[ "${ans,,}" == "y" ]] || exit 1
    fi
fi

# 2. Ensure dependencies exist (distro-agnostic)
need_pkgs=()
command -v clang >/dev/null 2>&1 || need_pkgs+=(clang)
command -v lld-link >/dev/null 2>&1 || need_pkgs+=(lld)
command -v efibootmgr >/dev/null 2>&1 || need_pkgs+=(efibootmgr)
if (( ${#need_pkgs[@]} > 0 )); then
    echo "Missing tools: ${need_pkgs[*]}"
    if command -v pacman >/dev/null 2>&1; then
        pacman -S --needed --noconfirm "${need_pkgs[@]}"
    elif command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y "${need_pkgs[@]}"
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y "${need_pkgs[@]}"
    else
        echo "Install ${need_pkgs[*]} manually and re-run." >&2; exit 1
    fi
fi

# 3. Build shim
if [[ -n "${SUDO_USER:-}" ]]; then
    sudo -u "$SUDO_USER" make
else
    make
fi

# 4. Auto-detect ESP, disk, partition
find_esp() {
    local esp=""
    command -v bootctl >/dev/null 2>&1 && esp="$(bootctl --print-esp-path 2>/dev/null || true)"
    if [[ -z "$esp" || ! -d "$esp/EFI" ]]; then
        esp="$(findmnt -rn -t vfat -o TARGET 2>/dev/null | while read -r m; do
            [[ -d "$m/EFI" ]] && { echo "$m"; break; }
        done || true)"
    fi
    if [[ -z "$esp" ]]; then
        for m in /boot/efi /efi /boot; do [[ -d "$m/EFI" ]] && { esp="$m"; break; }; done
    fi
    echo "$esp"
}

ESP="$(find_esp)"
[[ -n "$ESP" && -d "$ESP/EFI" ]] || { echo "Could not locate ESP mountpoint." >&2; exit 1; }
SRC="$(realpath "$(findmnt -no SOURCE "$ESP")")"
DISK="/dev/$(lsblk -no PKNAME "$SRC")"
PART="$(lsblk -no PARTN "$SRC")"

# 5. Auto-detect bootloader (any OS)
if [[ -n "$CHAINLOAD_ARG" ]]; then
    CHAINLOAD="${CHAINLOAD_ARG//\//\\}"
    [[ "$CHAINLOAD" == \\* ]] || CHAINLOAD="\\$CHAINLOAD"
else
    mapfile -t FOUND < <(find "$ESP/EFI" -maxdepth 3 -type f \
        \( -iname "limine_x64.efi" -o -iname "systemd-bootx64.efi" -o -iname "bootmgfw.efi" \
           -o -iname "refind_x64.efi" -o -iname "shimx64.efi" -o -iname "grubx64.efi" \) \
        ! -path "$ESP/EFI/acll/*" ! -path "$ESP/EFI/BOOT/*" 2>/dev/null | sort -u)

    if (( ${#FOUND[@]} == 0 )); then
        CHAINLOAD='\EFI\BOOT\BOOTX64.EFI'
    elif (( ${#FOUND[@]} == 1 )); then
        rel="${FOUND[0]#"$ESP/"}"
        CHAINLOAD="\\${rel//\//\\}"
    else
        echo "Multiple bootloaders detected on $ESP:"
        for i in "${!FOUND[@]}"; do
            rel="${FOUND[$i]#"$ESP/"}"
            echo "  [$((i+1))] \\${rel//\//\\}"
        done
        read -rp "Select bootloader to chainload [1]: " choice
        choice="${choice:-1}"
        idx=$((choice - 1))
        rel="${FOUND[$idx]#"$ESP/"}"
        CHAINLOAD="\\${rel//\//\\}"
    fi
fi

# 6. Install binary, CLI, and config cleanly (no sed!)
install -d "$ESP/EFI/acll"
install -m 0644 acll_shim.efi "$ESP/EFI/acll/acll_shim.efi"
install -m 0755 bin/acll /usr/local/bin/acll

CONF="$ESP/EFI/acll/acll.conf"
SRC_CONF="$CONF"
[[ -f "$CONF" ]] || SRC_CONF="acll.conf.example"

tmp="${CONF}.tmp"
: > "$tmp"
while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
        chainload=*) printf 'chainload=%s\n' "$CHAINLOAD" >> "$tmp" ;;
        offset=*)
            if [[ -n "$ACLL_OFFSET" ]]; then printf 'offset=%s\n' "$ACLL_OFFSET" >> "$tmp"
            else printf '%s\n' "$line" >> "$tmp"; fi ;;
        value=*)
            if [[ -n "$ACLL_VAL" ]]; then printf 'value=%s\n' "$ACLL_VAL" >> "$tmp"
            else printf '%s\n' "$line" >> "$tmp"; fi ;;
        *) printf '%s\n' "$line" >> "$tmp" ;;
    esac
done < "$SRC_CONF"
mv "$tmp" "$CONF"

# Safety guard if offset isn't configured yet
CUR_OFF="$(awk -F= '$1=="offset"{print $2; exit}' "$CONF")"
if [[ -z "$CUR_OFF" || "$CUR_OFF" == "0x0" || "$CUR_OFF" == "0xYOUR_OFFSET" ]]; then
    /usr/local/bin/acll off >/dev/null
    echo "NOTE: offset= is not configured yet, so shim is installed with enabled=0 (safe passthrough)."
    echo "      Run: sudo acll offset 0xYOUR_V120_OFFSET && sudo acll 88"
elif [[ -n "$ACLL_VAL" ]]; then
    /usr/local/bin/acll set "$ACLL_VAL" >/dev/null
fi

# 7. Register ACLL-Boot cleanly & purge legacy ACLL-Limine entries
while read -r old_id; do
    [[ -n "$old_id" ]] && efibootmgr -b "$old_id" -B >/dev/null
done < <(efibootmgr | awk '/ACLL-Limine|ACLL-Boot/{gsub(/Boot|\*/,"",$1); print $1}')

efibootmgr --create-only --disk "$DISK" --part "$PART" \
    --label "ACLL-Boot" --loader '\EFI\acll\acll_shim.efi' >/dev/null

NEW_ID="$(efibootmgr | awk '/ACLL-Boot/{gsub(/Boot|\*/,"",$1); print $1; exit}')"
echo "Chainload target: $CHAINLOAD"

if [[ "$APPLY_ORDER" -eq 1 ]]; then
    CUR_ORDER="$(efibootmgr | awk -F': ' '/^BootOrder:/{print $2}')"
    CLEAN_ORDER="$(echo "$CUR_ORDER" | tr ',' '\n' | grep -vx "$NEW_ID" | paste -sd,)"
    efibootmgr -o "${NEW_ID},${CLEAN_ORDER}" >/dev/null
    echo "Installed ACLL-Boot (Boot${NEW_ID}) at top of BootOrder."
else
    efibootmgr -n "$NEW_ID" >/dev/null
    echo "Installed ACLL-Boot (Boot${NEW_ID}) with BootNext=${NEW_ID} for a safe 1-reboot test."
    echo "After verifying boot, make permanent with: sudo ./install.sh --apply"
fi
