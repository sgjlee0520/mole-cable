#!/usr/bin/env bash
# moc apps — reclaim app cache via archive -> uninstall -> reinstall.

: "${MOC_IPA_DIR:=$HOME/.config/mole-cable/ipa-backups}"

# reclaim_app <bundleid> -> factory-reset one app, backing up its ipa first.
reclaim_app() {
    local bid="$1"
    local ipa="$MOC_IPA_DIR/$bid.ipa"

    if [[ "${MOC_DRY_RUN:-false}" == "true" ]]; then
        echo "[dry-run] would archive, uninstall, then reinstall $bid"
        return 0
    fi

    mkdir -p "$MOC_IPA_DIR"
    echo "Backing up $bid..."
    _app_archive "$bid" || true

    # HARD GATE: never uninstall without a verified, non-empty backup.
    if [[ ! -s "$ipa" ]]; then
        echo "Backup failed or empty for $bid — aborting, nothing was changed." >&2
        return 1
    fi

    echo "Uninstalling $bid (its data resets; cloud-synced apps re-download)..."
    _app_uninstall "$bid"

    echo "Reinstalling $bid..."
    if _app_install "$ipa"; then
        oplog_append "app reclaim $bid"
        echo "Done. $bid was reset."
        return 0
    fi

    echo "Reinstall FAILED for $bid." >&2
    echo "Your backup is safe at: $ipa" >&2
    echo "Recover with: ideviceinstaller install \"$ipa\"" >&2
    return 1
}

moc_apps() {
    require_single_device || return 1
    local apps
    apps="$(parse_app_list "$(_app_list_raw)")"
    [[ -n "$apps" ]] || { echo "No apps found."; return 0; }

    # Rank by dynamic (data+cache) size descending — that's the reclaimable space.
    local ranked
    ranked="$(printf '%s\n' "$apps" | awk -F'\t' 'NF>=4{print $4"\t"$0}' | sort -t$'\t' -k1,1nr)"

    echo "Apps by reclaimable (data + cache) size:"
    local i=1 names=() bids=()
    while IFS=$'\t' read -r dyn bid name s d; do
        [[ -n "$bid" ]] || continue
        local label; [[ "$dyn" -eq 0 ]] && label="—" || label="$(format_size "$dyn")"
        printf '  %d) %-28s %s\n' "$i" "$name" "$label"
        names+=("$name"); bids+=("$bid"); i=$((i+1))
    done <<< "$ranked"

    [[ ${#bids[@]} -gt 0 ]] || { echo "No apps to reclaim."; return 0; }
    local choice
    read -r -p "Enter the number to reclaim (or blank to cancel): " choice || return 0
    [[ "$choice" =~ ^[0-9]+$ ]] || { echo "Cancelled."; return 0; }
    local idx=$((choice-1))
    [[ $idx -ge 0 && $idx -lt ${#bids[@]} ]] || { echo "Out of range."; return 1; }

    local bid="${bids[$idx]}" name="${names[$idx]}"
    echo "This will RESET ${name}. Its on-device data is erased; cloud-synced data re-downloads."
    if confirm "Reclaim ${name}?"; then
        reclaim_app "$bid"
    else
        echo "Cancelled."
    fi
}
