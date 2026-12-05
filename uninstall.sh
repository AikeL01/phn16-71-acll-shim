#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

ESP="$(bootctl --print-esp-path 2>/dev/null || findmnt -rn -t vfat -o TARGET | head -n1)"
while read -r id; do
    [[ -n "$id" ]] && efibootmgr -b "$id" -B >/dev/null
done < <(efibootmgr | awk '/ACLL-Limine|ACLL-Boot/{gsub(/Boot|\*/,"",$1); print $1}')

[[ -n "$ESP" ]] && rm -rf "$ESP/EFI/acll"
rm -rf /usr/local/bin/acll /usr/local/share/acll /etc/systemd/system-sleep/acll-guard
echo "Uninstalled ACLL-Boot completely."
