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

# AFC walk: recurse the media partition emitting "<relpath>\t<bytes>" per file,
# pruning the big user-media trees (photos/music/etc.) for speed and safety.
# afcclient has no recursive ls, so we recurse via `ls` + per-entry `info`
# (st_ifmt distinguishes dir from file; st_size gives bytes). Overridden in tests.
_afc_walk() { _afc_walk_dir ""; }

_afc_walk_dir() {
    local dir="$1" entry path info ifmt size
    while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        path="${dir:+$dir/}$entry"
        # Prune large user-media and system stores: they never hold deletable
        # temp junk and walking them over AFC is slow (per-file round-trips).
        case "$path" in
            Photos|Photos/*|Music|Music/*|Podcasts|Podcasts/*|Books|Books/*|\
            DCIM|DCIM/*|PhotoData|PhotoData/*|PhotoStreamsData|PhotoStreamsData/*|\
            iTunes_Control|iTunes_Control/*|MediaAnalysis|MediaAnalysis/*|\
            Purchases|Purchases/*|ManagedPurchases|ManagedPurchases/*|\
            LoFiCloudAssets|LoFiCloudAssets/*|Radio|Radio/*|Espresso|Espresso/*) continue ;;
        esac
        info="$(afcclient info "$path" 2>/dev/null)"
        ifmt="$(printf '%s' "$info" | awk -F'"' '/st_ifmt/{print $4}')"
        if [[ "$ifmt" == "S_IFDIR" ]]; then
            _afc_walk_dir "$path"
        else
            size="$(printf '%s' "$info" | awk -F'[:,]' '/st_size/{gsub(/[^0-9]/,"",$2); print $2}')"
            printf '%s\t%s\n' "$path" "${size:-0}"
        fi
    done < <(afcclient ls "${dir:-/}" 2>/dev/null)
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
