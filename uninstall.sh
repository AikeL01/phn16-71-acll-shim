#!/bin/sh
set -eu

[ "$(id -u)" -eq 0 ] || exec sudo sh "$0" "$@"

ESP=""
if command -v bootctl >/dev/null 2>&1; then
    p=$(bootctl --print-esp-path 2>/dev/null || true)
    [ -n "$p" ] && [ -d "$p/EFI/acll" ] && ESP=$p
fi
if [ -z "$ESP" ] && command -v findmnt >/dev/null 2>&1; then
    old_ifs=$IFS
    IFS='
'
    for m in $(findmnt -rn -t vfat -o TARGET 2>/dev/null || true); do
        [ -d "$m/EFI/acll" ] && { ESP=$m; break; }
    done
    IFS=$old_ifs
fi
if [ -z "$ESP" ]; then
    for p in /boot/efi /efi /boot; do
        [ -d "$p/EFI/acll" ] && { ESP=$p; break; }
    done
fi

if command -v efibootmgr >/dev/null 2>&1; then
    efibootmgr | awk '{
        line = $0; sub(/\t.*/, "", line)
        if (line ~ /^Boot[0-9A-Fa-f]{4}\*? (ACLL-Limine|ACLL-Boot)$/) {
            id = $1; gsub(/Boot|\*/, "", id); print id
        }
    }' | while IFS= read -r id; do
        [ -n "$id" ] && efibootmgr -b "$id" -B >/dev/null
    done
fi

[ -n "$ESP" ] && rm -rf "$ESP/EFI/acll"
rm -f /usr/local/bin/acll /usr/local/bin/acll-vr
echo "Uninstalled ACLL-Boot."
