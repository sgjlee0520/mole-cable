#!/usr/bin/env bash
# Device layer: the only seam to libimobiledevice. Wrappers prefixed `_` are
# overridden in tests; everything else is pure and unit-tested.

# --- External-tool wrappers (shell out; overridden in tests) ---
_list_device_udids() { idevice_id -l 2>/dev/null; }

# Emit the two storage keys as "Key: value" lines for parse_storage. The whole
# com.apple.disk_usage domain returns nothing on iOS 17, but per-key queries work.
_device_storage_raw() {
    printf 'TotalDiskCapacity: %s\n' "$(ideviceinfo -q com.apple.disk_usage -k TotalDiskCapacity 2>/dev/null)"
    printf 'TotalDataAvailable: %s\n' "$(ideviceinfo -q com.apple.disk_usage -k TotalDataAvailable 2>/dev/null)"
}

_app_list_raw() {
    # Reshape `ideviceinstaller list --user` CSV (bid, "ver", "name") into the
    # bundleid|name|static|dynamic contract. ideviceinstaller reports no sizes,
    # so static/dynamic are left empty -> 0 -> rendered "—" (see plan risk note).
    ideviceinstaller list --user 2>/dev/null \
        | sed -e '1d' -e 's/^\([^,]*\), *"[^"]*", *"\(.*\)"$/\1|\2||/'
}
_afc_remove() { afcclient rm "$1" 2>/dev/null; }              # $1 = media-relative path
_app_archive() { ideviceinstaller archive "$1" 2>/dev/null; } # $1 = bundleid
_app_uninstall() { ideviceinstaller uninstall "$1" 2>/dev/null; }
_app_install() { ideviceinstaller install "$1" 2>/dev/null; } # $1 = ipa path

# --- Guards ---
require_single_device() {
    local udids count
    udids="$(_list_device_udids)"
    count="$(printf '%s\n' "$udids" | grep -c '[^[:space:]]' || true)"
    if [[ "$count" -eq 0 ]]; then
        echo "No iPhone detected. Connect one, unlock it, and tap Trust." >&2
        return 1
    fi
    if [[ "$count" -gt 1 ]]; then
        echo "Detected more than one device. Connect only one iPhone." >&2
        return 1
    fi
    return 0
}

# --- Parsers (pure) ---
# parse_storage <ideviceinfo-output> -> "<totalBytes> <freeBytes>"
parse_storage() {
    local out="$1" total free
    total="$(printf '%s\n' "$out" | awk -F': ' '/TotalDiskCapacity/{print $2; exit}')"
    free="$(printf '%s\n' "$out" | awk -F': ' '/TotalDataAvailable/{print $2; exit}')"
    [[ "$total" =~ ^[0-9]+$ ]] || total=0
    [[ "$free" =~ ^[0-9]+$ ]] || free=0
    echo "$total $free"
}

# parse_app_list <raw "bid|name|static|dynamic" lines> -> TSV bid\tname\tstatic\tdynamic
parse_app_list() {
    printf '%s\n' "$1" | awk -F'|' 'NF>=2 {
        s=$3; d=$4;
        if (s !~ /^[0-9]+$/) s=0;
        if (d !~ /^[0-9]+$/) d=0;
        printf "%s\t%s\t%s\t%s\n", $1, $2, s, d;
    }'
}
