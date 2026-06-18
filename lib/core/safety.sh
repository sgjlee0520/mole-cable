#!/usr/bin/env bash
# Safety: AFC path validation, junk allowlist, confirm, operation log.

# Operation log path (override in tests via MOC_OPLOG).
: "${MOC_OPLOG:=$HOME/.config/mole-cable/operations.log}"

# validate_afc_path <relpath> -> 0 if safe to delete over AFC, 1 otherwise.
# AFC root IS the media partition, so paths are relative (no leading slash).
validate_afc_path() {
    local p="${1-}"
    [[ -n "$p" ]] || return 1
    [[ "$p" == *".."* ]] && return 1
    [[ "$p" == /* ]] && return 1
    [[ "$p" =~ [[:cntrl:]] ]] && return 1
    case "$p" in
        DCIM|DCIM/*|PhotoData|PhotoData/*) return 1 ;;
    esac
    shopt -s nocasematch
    if [[ "$p" =~ \.(jpg|jpeg|png|heic|heif|gif|tiff|dng|raw|aae|mov|mp4|m4v|hevc)$ ]]; then
        shopt -u nocasematch; return 1
    fi
    shopt -u nocasematch
    return 0
}

# is_junk_candidate <relpath> -> 0 if path is on the junk allowlist AND valid.
# Allowlist is temp/partial-download extensions ONLY. We deliberately do NOT
# treat all of Downloads/ as junk: on a real device that folder holds the system
# download-manager database (downloads.NN.sqlitedb), not user files.
is_junk_candidate() {
    local p="${1-}"
    validate_afc_path "$p" || return 1
    shopt -s nocasematch
    if [[ "$p" =~ \.(tmp|part|partial|download|crdownload)$ ]]; then
        shopt -u nocasematch; return 0
    fi
    shopt -u nocasematch
    return 1
}

# confirm <prompt> -> 0 if user types y/yes; auto-decline under dry-run.
confirm() {
    local prompt="${1:-Proceed?}"
    if [[ "${MOC_DRY_RUN:-false}" == "true" ]]; then
        echo "[dry-run] would ask: $prompt — skipping" >&2
        return 1
    fi
    local reply
    read -r -p "$prompt [y/N] " reply || return 1
    [[ "$reply" =~ ^([yY]|[yY][eE][sS])$ ]]
}

# oplog_append <message> -> append a timestamped line unless MOC_NO_OPLOG=1.
oplog_append() {
    [[ "${MOC_NO_OPLOG:-0}" == "1" ]] && return 0
    mkdir -p "$(dirname "$MOC_OPLOG")"
    printf '%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$MOC_OPLOG"
}
