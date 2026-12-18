#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

ESP="$(bootctl --print-esp-path 2>/dev/null || true)"
if [[ -z "$ESP" || ! -d "$ESP/EFI/acll" ]]; then
    ESP="$(findmnt -rn -t vfat -o TARGET 2>/dev/null | while read -r m; do
        [[ -d "$m/EFI/acll" ]] && { echo "$m"; break; }
    done || true)"
fi

while read -r id; do
    [[ -n "$id" ]] && efibootmgr -b "$id" -B >/dev/null
done < <(efibootmgr | awk '/ACLL-Limine|ACLL-Boot/{gsub(/Boot|\*/,"",$1); print $1}')

if [[ -d /run/systemd/system ]]; then
    systemctl disable acll-confirm.service >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/acll-confirm.service
    systemctl daemon-reload >/dev/null 2>&1 || true
fi

[[ -n "$ESP" ]] && rm -rf "$ESP/EFI/acll"
rm -rf /usr/local/bin/acll /usr/local/share/acll /var/lib/acll /etc/systemd/system-sleep/acll-guard
echo "Uninstalled ACLL-Boot completely."
