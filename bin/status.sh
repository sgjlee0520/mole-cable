#!/usr/bin/env bash
# moc status — storage X-ray.

# build_status_report "<total> <free>" "<TSV app lines>" -> printable report.
build_status_report() {
    local storage="$1" apps="$2"
    local total free used
    total="$(echo "$storage" | awk '{print $1}')"
    free="$(echo "$storage" | awk '{print $2}')"
    used=$(( total - free ))

    echo "Storage"
    echo "  Used  $(format_size "$used")"
    echo "  Free  $(format_size "$free")"
    echo "  Total $(format_size "$total")"
    echo ""
    echo "Apps by size"

    # Sort by total (static+dynamic) descending; unknown (0) sinks to the bottom.
    printf '%s\n' "$apps" | awk -F'\t' 'NF>=4 {print ($3+$4) "\t" $0}' \
        | sort -t$'\t' -k1,1nr \
        | while IFS=$'\t' read -r totbytes bid name s d; do
            [[ -n "$name" ]] || continue
            if [[ "$totbytes" -eq 0 ]]; then
                printf '  %-28s %s\n' "$name" "—"
            else
                printf '  %-28s %s\n' "$name" "$(format_size "$totbytes")"
            fi
        done
}

moc_status() {
    require_single_device || return 1
    local storage apps
    storage="$(parse_storage "$(_ideviceinfo_domain com.apple.disk_usage)")"
    apps="$(parse_app_list "$(_app_list_raw)")"
    build_status_report "$storage" "$apps"
}
