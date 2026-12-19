#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$SCRIPT_DIR"

die() {
    printf 'install.sh: %s\n' "$*" >&2
    exit 1
}

[ "$(id -u)" -eq 0 ] || exec sudo sh "$SCRIPT_DIR/install.sh" "$@"

FORCE=0
APPLY=0
VAL=""
OFFSET=""
CHAINLOAD=""

while [ $# -gt 0 ]; do
    case "$1" in
        --force) FORCE=1; shift ;;
        --apply|--apply-bootorder) APPLY=1; shift ;;
        --value|--offset|--chainload)
            [ $# -ge 2 ] || die "$1 requires an argument"
            case "$1" in
                --value)     VAL=$2 ;;
                --offset)    OFFSET=$2 ;;
                --chainload) CHAINLOAD=$2 ;;
            esac
            shift 2 ;;
        0[xX][0-9a-fA-F]*|[0-9]*) VAL=$1; shift ;;
        -h|--help)
            echo "Usage: sudo ./install.sh [120|0x78] [--offset 0xHEX] [--chainload '\\EFI\\...'] [--apply] [--force]"
            exit 0 ;;
        *) die "unknown argument: $1" ;;
    esac
done

for tool in clang lld-link efibootmgr lsblk findmnt; do
    command -v "$tool" >/dev/null 2>&1 || die "missing required tool: $tool"
done

if [ -n "${SUDO_USER:-}" ] && [ "$(stat -c '%U' . 2>/dev/null || true)" = "$SUDO_USER" ]; then
    sudo -u "$SUDO_USER" make
else
    make
fi

find_esp() {
    if command -v bootctl >/dev/null 2>&1; then
        p=$(bootctl --print-esp-path 2>/dev/null || true)
        [ -n "$p" ] && [ -d "$p/EFI" ] && { printf '%s\n' "$p"; return 0; }
    fi
    old_ifs=$IFS
    IFS='
'
    for m in $(findmnt -rn -t vfat -o TARGET 2>/dev/null || true); do
        [ -d "$m/EFI/acll" ] && { IFS=$old_ifs; printf '%s\n' "$m"; return 0; }
    done
    for m in $(findmnt -rn -t vfat -o TARGET 2>/dev/null || true); do
        [ -d "$m/EFI" ] && { IFS=$old_ifs; printf '%s\n' "$m"; return 0; }
    done
    IFS=$old_ifs
    for p in /boot/efi /efi /boot; do
        [ -d "$p/EFI" ] && { printf '%s\n' "$p"; return 0; }
    done
    return 1
}

ESP=$(find_esp) || die "could not locate EFI System Partition"
SRC=$(realpath "$(findmnt -no SOURCE "$ESP")")
PKNAME=$(lsblk -no PKNAME "$SRC" | head -n1 | tr -d '[:space:]')
PART=$(lsblk -no PARTN "$SRC" | head -n1 | tr -d '[:space:]')
DISK="/dev/$PKNAME"
[ -n "$PKNAME" ] && [ -b "$DISK" ] && [ -n "$PART" ] || die "cannot determine ESP disk/partition from $SRC"

PRODUCT=$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)
BIOS_VER=$(cat /sys/class/dmi/id/bios_version 2>/dev/null || true)
ENABLED=0

if [ -n "$OFFSET" ]; then
    ENABLED=1
elif printf '%s' "$PRODUCT" | grep -qi 'PHN16-71' &&
     printf '%s' "$BIOS_VER" | grep -Eq '(^|[^0-9.])1\.(18|19|20)([^0-9.]|$)'; then
    OFFSET="0x132"
    ENABLED=1
    echo "Matched PHN16-71 ($BIOS_VER) -> offset=$OFFSET"
elif [ "$FORCE" -eq 1 ]; then
    OFFSET="0x0"
else
    printf "Warning: unverified hardware/BIOS '%s' / '%s'. Install disabled? [y/N]: " "$PRODUCT" "$BIOS_VER"
    read -r ans
    case "$ans" in y|Y) OFFSET="0x0" ;; *) exit 1 ;; esac
fi

if [ -n "$CHAINLOAD" ]; then
    CHAINLOAD=$(printf '%s' "$CHAINLOAD" | sed 's|/|\\|g')
    case "$CHAINLOAD" in \\*) ;; *) CHAINLOAD="\\$CHAINLOAD" ;; esac
else
    FOUND=$(find "$ESP/EFI" -maxdepth 3 -type f \
        \( -iname 'limine_x64.efi' -o -iname 'systemd-bootx64.efi' -o -iname 'bootmgfw.efi' \
           -o -iname 'refind_x64.efi' -o -iname 'shimx64.efi' -o -iname 'grubx64.efi' \) \
        ! -path "$ESP/EFI/acll/*" ! -path "$ESP/EFI/BOOT/*" 2>/dev/null | sort -u || true)
    COUNT=$(printf '%s\n' "$FOUND" | sed '/^$/d' | wc -l | tr -d '[:space:]')
    if [ "$COUNT" -eq 0 ]; then
        CHAINLOAD='\EFI\BOOT\BOOTX64.EFI'
    elif [ "$COUNT" -eq 1 ]; then
        rel=${FOUND#"$ESP/"}
        CHAINLOAD="\\$(printf '%s' "$rel" | sed 's|/|\\|g')"
    else
        echo "Multiple bootloaders detected on $ESP:"
        printf '%s\n' "$FOUND" | ACLL_ESP="$ESP/" awk '{
            esp = ENVIRON["ACLL_ESP"]
            p = (index($0, esp) == 1) ? substr($0, length(esp) + 1) : $0
            gsub(/\//, "\\", p)
            printf "  [%d] \\%s\n", NR, p
        }'
        printf 'Select bootloader [1]: '
        read -r choice
        choice=${choice:-1}
        case "$choice" in *[!0-9]*|"") die "invalid selection: $choice" ;; esac
        [ "$choice" -ge 1 ] && [ "$choice" -le "$COUNT" ] || die "selection out of range: $choice"
        picked=$(printf '%s\n' "$FOUND" | sed -n "${choice}p")
        rel=${picked#"$ESP/"}
        CHAINLOAD="\\$(printf '%s' "$rel" | sed 's|/|\\|g')"
    fi
fi

install -d "$ESP/EFI/acll" /usr/local/bin
install -m 0644 acll_shim.efi "$ESP/EFI/acll/acll_shim.efi"
install -m 0755 acll-vr /usr/local/bin/acll-vr
install -m 0755 bin/acll /usr/local/bin/acll

CONF="$ESP/EFI/acll/acll.conf"
if [ ! -f "$CONF" ]; then
    cat > "$CONF" <<EOF
enabled=$ENABLED
offset=$OFFSET
value=${VAL:-120}
chainload=$CHAINLOAD
EOF
    [ "$ENABLED" -eq 1 ] && : > "$ESP/EFI/acll/.rearm"
else
    /usr/local/bin/acll chainload "$CHAINLOAD" >/dev/null
    [ -n "$OFFSET" ] && [ "$OFFSET" != "0x0" ] && /usr/local/bin/acll offset "$OFFSET" >/dev/null
fi

[ -n "$VAL" ] && /usr/local/bin/acll set "$VAL" >/dev/null

efibootmgr | awk '{
    line = $0; sub(/\t.*/, "", line)
    if (line ~ /^Boot[0-9A-Fa-f]{4}\*? (ACLL-Limine|ACLL-Boot)$/) {
        id = $1; gsub(/Boot|\*/, "", id); print id
    }
}' | while IFS= read -r old_id; do
    [ -n "$old_id" ] && efibootmgr -b "$old_id" -B >/dev/null
done

efibootmgr --create-only --disk "$DISK" --part "$PART" \
    --label "ACLL-Boot" --loader '\EFI\acll\acll_shim.efi' >/dev/null

NEW_ID=$(efibootmgr | awk '{
    line = $0; sub(/\t.*/, "", line)
    if (line ~ /^Boot[0-9A-Fa-f]{4}\*? ACLL-Boot$/) {
        id = $1; gsub(/Boot|\*/, "", id); print id; exit
    }
}')
[ -n "$NEW_ID" ] || die "failed to locate created ACLL-Boot entry"

echo "Chainload target: $CHAINLOAD"
if [ "$APPLY" -eq 1 ]; then
    CUR_ORDER=$(efibootmgr | awk -F': ' '/^BootOrder:/{print $2}')
    CLEAN_ORDER=$(printf '%s\n' "$CUR_ORDER" | tr ',' '\n' | grep -vxi "$NEW_ID" | paste -sd, || true)
    if [ -n "$CLEAN_ORDER" ]; then
        efibootmgr -o "${NEW_ID},${CLEAN_ORDER}" >/dev/null
    else
        efibootmgr -o "$NEW_ID" >/dev/null
    fi
    echo "Installed ACLL-Boot (Boot${NEW_ID}) at top of BootOrder."
else
    efibootmgr -n "$NEW_ID" >/dev/null
    echo "Installed ACLL-Boot (Boot${NEW_ID}) for next boot (BootNext=${NEW_ID})."
    echo "Run: sudo ./install.sh --apply  (after verifying clean boot)"
fi
