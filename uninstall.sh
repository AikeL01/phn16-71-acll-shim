#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo." >&2; exit 1; }

ESP="$(bootctl --print-esp-path 2>/dev/null || findmnt -no TARGET /boot)"

while read -r id; do
    [[ -n "$id" ]] && efibootmgr -b "$id" -B >/dev/null
done < <(efibootmgr | awk '/ACLL-Limine/{gsub(/Boot|\*/,"",$1); print $1}')

rm -rf "$ESP/EFI/acll" /usr/local/bin/acll
echo "Removed ACLL-Limine boot entry, shim, and CLI. Limine remains untouched."
