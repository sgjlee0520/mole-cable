#!/usr/bin/env bash
# Device layer: the only seam to libimobiledevice. Wrappers prefixed `_` are
# overridden in tests; everything else is pure and unit-tested.

# --- External-tool wrappers (shell out; overridden in tests) ---
_list_device_udids() { idevice_id -l 2>/dev/null; }
_ideviceinfo_domain() { ideviceinfo -q "$1" 2>/dev/null; }   # $1 = domain
_app_list_raw() {
    # Emit one app per line as: bundleid|name|staticBytes|dynamicBytes
    # ideviceinstaller is the source; sizes may be blank on modern iOS (see plan risk note).
    ideviceinstaller list -o list_user 2>/dev/null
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
