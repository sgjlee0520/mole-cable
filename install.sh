#!/usr/bin/env bash
# Mole Cable installer: ensure deps, symlink `moc` onto PATH.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1; }

if ! need brew; then
    echo "Homebrew required: https://brew.sh" >&2; exit 1
fi

deps=(libimobiledevice ideviceinstaller)
for d in "${deps[@]}"; do
    if ! brew list "$d" >/dev/null 2>&1; then
        echo "Installing $d..."
        brew install "$d"
    fi
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
chmod +x "$ROOT/moc"
target="/usr/local/bin/moc"
[[ -d /opt/homebrew/bin ]] && target="/opt/homebrew/bin/moc"
ln -sf "$ROOT/moc" "$target"
echo "Installed. Run: moc --help"
