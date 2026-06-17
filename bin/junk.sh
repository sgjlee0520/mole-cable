#!/usr/bin/env bash
# moc junk — media-partition junk cleanup.

# collect_junk "<relpath>\t<bytes>" lines -> same shape, only junk candidates.
collect_junk() {
    printf '%s\n' "$1" | while IFS=$'\t' read -r path bytes; do
        [[ -n "$path" ]] || continue
        if is_junk_candidate "$path"; then
            printf '%s\t%s\n' "$path" "$bytes"
        fi
    done
}

# render_junk_preview "<relpath>\t<bytes>" lines -> preview text + total.
render_junk_preview() {
    printf '%s\n' "$1" | while IFS=$'\t' read -r path bytes; do
        [[ -n "$path" ]] || continue
        printf '  %s  %s\n' "$path" "$(format_size "$bytes")"
    done
    local total
    total="$(printf '%s\n' "$1" | awk -F'\t' '{s+=$2} END{print s+0}')"
    echo "  ----"
    echo "  Total $(format_size "$total")"
}

# delete_junk "<relpath>\t<bytes>" lines -> validate, remove via AFC, log each.
delete_junk() {
    printf '%s\n' "$1" | while IFS=$'\t' read -r path bytes; do
        [[ -n "$path" ]] || continue
        validate_afc_path "$path" || { echo "Skipped (unsafe): $path" >&2; continue; }
        if [[ "${MOC_DRY_RUN:-false}" == "true" ]]; then
            echo "[dry-run] would delete $path"
            continue
        fi
        if _afc_remove "$path"; then
            oplog_append "junk delete $path ($bytes bytes)"
        else
            echo "Failed to delete: $path" >&2
        fi
    done
}

# AFC walk wrapper (shells out; adapted on-device). Lists the allowlist roots
# recursively as "<relpath>\t<bytes>". Overridden in tests.
_afc_walk() {
    afcclient ls -r Downloads 2>/dev/null | awk '{print "Downloads/" $0 "\t0"}'
}

moc_junk() {
    require_single_device || return 1
    local listing candidates
    listing="$(_afc_walk)"
    candidates="$(collect_junk "$listing")"
    if [[ -z "$candidates" ]]; then
        echo "No junk found. 🐹"
        return 0
    fi
    echo "Found junk:"
    render_junk_preview "$candidates"
    if confirm "Delete these files?"; then
        delete_junk "$candidates"
        echo "Done."
    else
        echo "Cancelled."
    fi
}
