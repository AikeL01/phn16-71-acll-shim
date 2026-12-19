#!/usr/bin/env bash
set -euo pipefail

ORIG_ARGS=("$@")
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
FORCE=0
APPLY_ORDER=0
ACLL_VAL=""
ACLL_OFFSET=""
CHAINLOAD_ARG=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --force) FORCE=1; shift ;;
        --apply-bootorder|--apply) APPLY_ORDER=1; shift ;;
        --value|--offset|--chainload)
            [[ $# -ge 2 ]] || { echo "error: $1 requires an argument" >&2; exit 1; }
            case "$1" in
                --value) ACLL_VAL="$2" ;;
                --offset) ACLL_OFFSET="$2" ;;
                --chainload) CHAINLOAD_ARG="$2" ;;
            esac
            shift 2 ;;
        --0[xX][0-9a-fA-F]*|--[0-9]*) ACLL_VAL="${1#--}"; shift ;;
        0[xX][0-9a-fA-F]*|[0-9]*) ACLL_VAL="$1"; shift ;;
        *) echo "Usage: sudo ./install.sh [120|0x78] [--offset 0xHEX] [--chainload '\\EFI\\...'] [--apply] [--force]"; exit 1 ;;
    esac
done

[[ $EUID -eq 0 ]] || exec sudo "$SCRIPT_DIR/install.sh" "${ORIG_ARGS[@]}"

[[ -f "src/acll_shim.c" && -f "src/bench_worker.c" ]] || { echo "Missing src/acll_shim.c or src/bench_worker.c." >&2; exit 1; }
chmod +x bin/acll install.sh uninstall.sh scripts/extract-offset.sh

need_pkgs=()
command -v clang >/dev/null 2>&1 || need_pkgs+=(clang)
command -v lld-link >/dev/null 2>&1 || need_pkgs+=(lld)
command -v efibootmgr >/dev/null 2>&1 || need_pkgs+=(efibootmgr)
command -v python3 >/dev/null 2>&1 || need_pkgs+=(python3)
if (( ${#need_pkgs[@]} > 0 )); then
    if command -v pacman >/dev/null 2>&1; then pacman -S --needed --noconfirm "${need_pkgs[@]}"
    elif command -v apt-get >/dev/null 2>&1; then apt-get update && apt-get install -y "${need_pkgs[@]}"
    elif command -v dnf >/dev/null 2>&1; then dnf install -y "${need_pkgs[@]}"
    else echo "Install ${need_pkgs[*]} manually." >&2; exit 1; fi
fi

if [[ -n "${SUDO_USER:-}" && "$(stat -c '%U' . 2>/dev/null || true)" == "$SUDO_USER" ]]; then
    sudo -u "$SUDO_USER" make
else
    make
fi

find_esp() {
    local esp=""
    command -v bootctl >/dev/null 2>&1 && esp="$(bootctl --print-esp-path 2>/dev/null || true)"
    if [[ -z "$esp" || ! -d "$esp/EFI" ]]; then
        esp="$(findmnt -rn -t vfat -o TARGET 2>/dev/null | while read -r m; do
            [[ -d "$m/EFI/acll" ]] && { echo "$m"; break; }
        done || true)"
    fi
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
PKNAME="$(lsblk -no PKNAME "$SRC" | head -n1 | tr -d '[:space:]')"
PART="$(lsblk -no PARTN "$SRC" | head -n1 | tr -d '[:space:]')"
DISK="/dev/${PKNAME}"
[[ -n "$PKNAME" && -b "$DISK" && -n "$PART" ]] || { echo "Could not determine ESP disk/partition from '$SRC'." >&2; exit 1; }

PRODUCT="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
BIOS_VER="$(cat /sys/class/dmi/id/bios_version 2>/dev/null || true)"
MATCHED_ROW=""
PROFILE_CONF=""

trim() {
    local s="${1%$'\r'}"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

if [[ -f "profiles/offsets.csv" ]]; then
    while IFS=, read -r m_rx b_rx p_off p_sz p_var p_guid p_status; do
        m_rx="$(trim "$m_rx")"
        b_rx="$(trim "$b_rx")"
        p_off="$(trim "$p_off")"
        p_sz="$(trim "$p_sz")"
        p_var="$(trim "$p_var")"
        p_guid="$(trim "$p_guid")"
        p_status="$(trim "$p_status")"
        [[ -z "$m_rx" || "$m_rx" == \#* ]] && continue
        m_anchored="(^|[^A-Z0-9])(${m_rx})([^A-Z0-9]|$)"
        b_anchored="(^|[^0-9.])(${b_rx})([^0-9.]|$)"
        if [[ "${PRODUCT^^}" =~ $m_anchored && "$BIOS_VER" =~ $b_anchored ]]; then
            MATCHED_ROW="$m_rx,$b_rx,$p_off,$p_sz,$p_var,$p_guid,$p_status"
            echo "Matched profile ($p_status): $PRODUCT / $BIOS_VER -> offset=$p_off"
            break
        fi
    done < "profiles/offsets.csv"
elif [[ "${PRODUCT^^}" == *"PHN16-71"* && -f "profiles/PHN16-71.conf" ]]; then
    if [[ "$BIOS_VER" =~ (1\.18|1\.19|1\.20) || "$FORCE" -eq 1 ]]; then
        PROFILE_CONF="profiles/PHN16-71.conf"
        echo "Matched hardware profile: $PROFILE_CONF ($PRODUCT / $BIOS_VER)"
    fi
fi

if [[ -z "$MATCHED_ROW" && -z "$PROFILE_CONF" && "$FORCE" -ne 1 ]]; then
    echo "Warning: No verified profile for '$PRODUCT' BIOS '$BIOS_VER'."
    read -rp "Install in safe disabled mode (or provide --offset later)? [y/N]: " ans
    [[ "${ans,,}" == "y" ]] || exit 1
fi

if [[ -n "$CHAINLOAD_ARG" ]]; then
    CHAINLOAD="${CHAINLOAD_ARG//\//\\}"
    [[ "$CHAINLOAD" == \\* ]] || CHAINLOAD="\\$CHAINLOAD"
else
    mapfile -t FOUND < <(find "$ESP/EFI" -maxdepth 3 -type f \
        \( -iname "limine_x64.efi" -o -iname "systemd-bootx64.efi" -o -iname "bootmgfw.efi" \
           -o -iname "refind_x64.efi" -o -iname "shimx64.efi" -o -iname "grubx64.efi" \) \
        ! -ipath "$ESP/EFI/acll/*" ! -ipath "$ESP/EFI/BOOT/*" 2>/dev/null | sort -u)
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
        if [[ ! "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#FOUND[@]} )); then
            echo "Invalid bootloader selection: $choice" >&2
            exit 1
        fi
        rel="${FOUND[$((choice-1))]#"$ESP/"}"
        CHAINLOAD="\\${rel//\//\\}"
    fi
fi

install -d "$ESP/EFI/acll" /usr/local/share/acll /var/lib/acll/baselines
install -m 0644 acll_shim.efi "$ESP/EFI/acll/acll_shim.efi"
install -m 0755 bench_worker /usr/local/share/acll/bench_worker
install -m 0755 bin/acll /usr/local/bin/acll
install -m 0755 scripts/extract-offset.sh /usr/local/share/acll/extract-offset.sh
[[ -f "profiles/offsets.csv" ]] && install -m 0644 profiles/offsets.csv /usr/local/share/acll/offsets.csv

CONF="$ESP/EFI/acll/acll.conf"
if [[ ! -f "$CONF" ]]; then
    if [[ -n "$MATCHED_ROW" ]]; then
        IFS=, read -r _ _ p_off p_sz p_var p_guid p_status <<< "$MATCHED_ROW"
        cat > "$CONF" <<EOF
enabled=$([[ "$p_status" == "verified" ]] && echo 1 || echo 0)
offset=$p_off
size=$p_sz
value=120
var=$p_var
guid=$p_guid
rearm_mode=cold
chainload=$CHAINLOAD
EOF
    elif [[ -n "$PROFILE_CONF" ]]; then
        grep -v -E '^(#|bios_match=|$)' "$PROFILE_CONF" | tr -d '\r' > "$CONF"
        printf 'chainload=%s\n' "$CHAINLOAD" >> "$CONF"
    else
        tr -d '\r' < acll.conf.example > "$CONF"
    fi
fi

tmp="${CONF}.tmp"
: > "$tmp"
saw_chainload=0
saw_offset=0
while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    case "$line" in
        chainload=*)
            printf 'chainload=%s\n' "$CHAINLOAD" >> "$tmp"
            saw_chainload=1 ;;
        offset=*)
            if [[ -n "$ACLL_OFFSET" ]]; then printf 'offset=%s\n' "$ACLL_OFFSET" >> "$tmp"
            else printf '%s\n' "$line" >> "$tmp"; fi
            saw_offset=1 ;;
        *) printf '%s\n' "$line" >> "$tmp" ;;
    esac
done < "$CONF"
(( saw_offset == 0 )) && [[ -n "$ACLL_OFFSET" ]] && printf 'offset=%s\n' "$ACLL_OFFSET" >> "$tmp"
(( saw_chainload == 0 )) && printf 'chainload=%s\n' "$CHAINLOAD" >> "$tmp"
mv "$tmp" "$CONF"

if [[ -f /etc/systemd/system/acll-confirm.service ]]; then
    systemctl disable acll-confirm.service >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/acll-confirm.service
    systemctl daemon-reload
fi

rm -f "$ESP/EFI/acll/.trial_arm" "$ESP/EFI/acll/.trial_active" "$ESP/EFI/acll/.trial_failed"
if [[ -n "$ACLL_VAL" ]]; then
    set_args=("$ACLL_VAL" --yes)
    (( FORCE == 1 )) && set_args+=(--force)
    /usr/local/bin/acll set "${set_args[@]}"
elif [[ "$(awk -F= '{gsub(/\r/, "")} $1=="enabled"{print $2; exit}' "$CONF")" == "1" ]]; then
    : > "$ESP/EFI/acll/.rearm"
fi

while read -r old_id; do
    [[ -n "$old_id" ]] && efibootmgr -b "$old_id" -B >/dev/null
done < <(efibootmgr | awk '{ line=$0; sub(/\t.*/, "", line); if (line ~ /^Boot[0-9A-Fa-f]{4}\*? (ACLL-Limine|ACLL-Boot)$/) { id=$1; gsub(/Boot|\*/, "", id); print id } }')

efibootmgr --create-only --disk "$DISK" --part "$PART" \
    --label "ACLL-Boot" --loader '\EFI\acll\acll_shim.efi' >/dev/null

NEW_ID="$(efibootmgr | awk '{ line=$0; sub(/\t.*/, "", line); if (line ~ /^Boot[0-9A-Fa-f]{4}\*? ACLL-Boot$/) { id=$1; gsub(/Boot|\*/, "", id); print id; exit } }')"
[[ -n "$NEW_ID" ]] || { echo "Failed to locate newly created ACLL-Boot entry in efibootmgr output." >&2; exit 1; }
echo "Chainload target: $CHAINLOAD"

if [[ "$APPLY_ORDER" -eq 1 ]]; then
    CUR_ORDER="$(efibootmgr | awk -F': ' '/^BootOrder:/{print $2}')"
    CLEAN_ORDER="$(echo "$CUR_ORDER" | tr ',' '\n' | grep -vxi "$NEW_ID" | paste -sd, || true)"
    if [[ -n "$CLEAN_ORDER" ]]; then
        efibootmgr -o "${NEW_ID},${CLEAN_ORDER}" >/dev/null
    else
        efibootmgr -o "${NEW_ID}" >/dev/null
    fi
    echo "Installed ACLL-Boot (Boot${NEW_ID}) at top of BootOrder."
else
    efibootmgr -n "$NEW_ID" >/dev/null
    echo "Installed ACLL-Boot (Boot${NEW_ID}) with BootNext=${NEW_ID}."
    echo "Run: sudo ./install.sh --apply  (after confirming clean boot)"
fi
