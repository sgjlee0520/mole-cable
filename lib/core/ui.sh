#!/usr/bin/env bash
# UI helpers: size formatting, menus, colors.

# format_size <bytes> -> "4.2 GB" (base-1024; non-numeric -> "0 B")
format_size() {
    local bytes="${1:-0}"
    [[ "$bytes" =~ ^[0-9]+$ ]] || bytes=0
    awk -v b="$bytes" 'BEGIN{
        split("B KB MB GB TB PB", u, " ");
        i = 1; v = b;
        while (v >= 1024 && i < 6) { v /= 1024; i++ }
        if (i == 1) printf "%d %s", v, u[i];
        else printf "%.1f %s", v, u[i];
    }'
}

# render_menu <item>... -> numbered list, one per line
render_menu() {
    local n=1 item
    for item in "$@"; do
        printf '%d) %s\n' "$n" "$item"
        n=$((n + 1))
    done
}

# Color helpers (no-op when not a TTY).
_c() { if [[ -t 1 ]]; then printf '\033[%sm' "$1"; fi; }
color_green() { _c 32; printf '%s' "$1"; _c 0; }
color_red()   { _c 31; printf '%s' "$1"; _c 0; }
color_dim()   { _c 90; printf '%s' "$1"; _c 0; }
