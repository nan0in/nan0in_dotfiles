#!/usr/bin/env bash
# Install only the SiYuan launcher, backing up any previous override.
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source_file="$root/config/.local/share/applications/siyuan.desktop"
target="${XDG_DATA_HOME:-$HOME/.local/share}/applications/siyuan.desktop"
desktop-file-validate "$source_file"
mkdir -p -- "$(dirname -- "$target")"
if [[ -e "$target" || -L "$target" ]]; then
    if [[ "$source_file" -ef "$target" ]]; then
        printf 'Already installed: %s\n' "$target"
        exit 0
    fi
    backup="$(mktemp "${target}.backup.XXXXXXXX")"
    cp -pL -- "$target" "$backup"
    printf 'Backup: %s\n' "$backup"
fi
ln -sfn -- "$source_file" "$target"
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$(dirname -- "$target")"
fi
printf 'Installed: %s\nFully quit SiYuan, then launch it from the application menu.\n' "$target"
