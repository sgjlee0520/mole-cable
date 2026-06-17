# Mole Cable Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS Bash CLI (`moc`) that reclaims iPhone storage over USB — storage X-ray, media-junk cleanup, app cache reclaim — per the approved spec at `docs/superpowers/specs/2026-06-17-mole-cable-design.md`.

**Architecture:** Bash wrapping the `libimobiledevice` CLI tools. The device layer (`lib/core/device.sh`) isolates every call to the external tools behind small overridable wrapper functions, so all real logic (size formatting, path validation, junk selection, app-list parsing, report building, reclaim orchestration) is pure and unit-tested with **bats** against recorded fixture strings — no iPhone needed in CI. Destructive actions route through `lib/core/safety.sh` (validate → preview → confirm → delete → log).

**Tech Stack:** Bash 3.2+ (macOS default), `libimobiledevice` + `ideviceinstaller` (Homebrew), `bats-core` (tests), `awk` for arithmetic.

**Repo:** `/Users/slee/mole-cable` (git initialized; spec committed).

**Conventions for every task:**
- Run tests from repo root: `bats tests/`.
- Install bats once if missing: `brew install bats-core`.
- Each lib file is sourced by tests; device-touching wrappers are prefixed `_` and overridden in tests.
- Commit after each task with the message given.

**Known capability risk (verify early, on-device):** `ideviceinstaller`/instproxy disk-usage reporting is unreliable on recent iOS. Every size-consuming function therefore treats a missing/zero size as "unknown" and degrades gracefully (renders `—`, sorts unknowns last). Task 5 builds this in. If on-device testing shows sizes are universally unavailable, the `_app_list_raw` wrapper is the single swap point to a `pymobiledevice3` backend.

---

## File structure

```
mole-cable/
├── install.sh                 # brew deps + symlink moc (Task 8)
├── moc                        # entry point, arg parsing, --dry-run (Task 1, extended Task 8)
├── bin/
│   ├── status.sh              # storage X-ray report (Task 5)
│   ├── junk.sh                # media-junk scan/preview/delete (Task 6)
│   └── apps.sh                # app cache reclaim (Task 7)
├── lib/core/
│   ├── ui.sh                  # format_size, menu rendering, colors (Task 2)
│   ├── safety.sh              # validate_afc_path, is_junk_candidate, confirm, oplog (Task 3)
│   └── device.sh             # device guard + tool wrappers + parsers (Task 4)
└── tests/
    ├── test_helper.bash       # sourcing helper (Task 1)
    ├── ui.bats                # (Task 2)
    ├── safety.bats            # (Task 3)
    ├── device.bats            # (Task 4)
    ├── status.bats            # (Task 5)
    ├── junk.bats              # (Task 6)
    └── apps.bats              # (Task 7)
```

---

### Task 1: Repo scaffold + bats harness + `moc` entry point

**Files:**
- Create: `moc`
- Create: `lib/core/ui.sh` (empty placeholder, filled Task 2)
- Create: `tests/test_helper.bash`
- Create: `tests/smoke.bats`

- [ ] **Step 1: Ensure bats is installed**

Run: `command -v bats || brew install bats-core`
Expected: a path to `bats`.

- [ ] **Step 2: Write the failing smoke test**

`tests/test_helper.bash`:

```bash
# Resolve repo root regardless of where bats runs.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export REPO_ROOT
```

`tests/smoke.bats`:

```bash
load test_helper

@test "moc exists and is executable" {
  [ -x "$REPO_ROOT/moc" ]
}

@test "moc --help prints usage and exits 0" {
  run "$REPO_ROOT/moc" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Mole Cable"* ]]
  [[ "$output" == *"status"* ]]
  [[ "$output" == *"junk"* ]]
  [[ "$output" == *"apps"* ]]
}

@test "moc with unknown command exits non-zero" {
  run "$REPO_ROOT/moc" wat
  [ "$status" -ne 0 ]
}
```

- [ ] **Step 3: Run to verify it fails**

Run: `bats tests/smoke.bats`
Expected: failures — `moc` does not exist.

- [ ] **Step 4: Create the entry point**

`moc`:

```bash
#!/usr/bin/env bash
# Mole Cable — reclaim iPhone storage over USB.
set -euo pipefail

MOC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export MOC_ROOT
export MOC_DRY_RUN="${MOC_DRY_RUN:-false}"

usage() {
    cat <<'EOF'
Mole Cable (moc) — deep-clean a cabled iPhone from your Mac.

Usage:
  moc status        Storage X-ray: space, System Data, apps ranked by size
  moc junk          Find and remove media-partition junk (preview first)
  moc apps          Reclaim app cache via uninstall + reinstall (preview first)

Options:
  --dry-run         Show what would happen; touch nothing
  --help            Show this help
EOF
}

main() {
    local args=()
    for a in "$@"; do
        case "$a" in
            --dry-run) MOC_DRY_RUN=true ;;
            --help|-h) usage; return 0 ;;
            *) args+=("$a") ;;
        esac
    done
    [[ ${#args[@]} -ge 1 ]] || { usage; return 1; }
    local cmd="${args[0]}"
    case "$cmd" in
        status) source "$MOC_ROOT/bin/status.sh"; moc_status ;;
        junk)   source "$MOC_ROOT/bin/junk.sh";   moc_junk ;;
        apps)   source "$MOC_ROOT/bin/apps.sh";   moc_apps ;;
        *) echo "Unknown command: $cmd" >&2; usage >&2; return 1 ;;
    esac
}

main "$@"
```

Create an empty `lib/core/ui.sh` with just `#!/usr/bin/env bash` so later sourcing never fails. Make `moc` executable: `chmod +x moc`.

The smoke test for unknown command will run `bin/status.sh` etc. only for known commands; `wat` returns 1 before sourcing. (The `--help` path returns before dispatch, so missing `bin/` files don't break Tasks 1–4 tests.)

- [ ] **Step 5: Run to verify it passes**

Run: `chmod +x "$REPO_ROOT/moc" 2>/dev/null; bats tests/smoke.bats`
Expected: 3 tests pass.

- [ ] **Step 6: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: moc entry point and bats harness"
```

---

### Task 2: `ui.sh` — size formatting and menu rendering

**Files:**
- Modify: `lib/core/ui.sh`
- Create: `tests/ui.bats`

- [ ] **Step 1: Write the failing tests**

`tests/ui.bats`:

```bash
load test_helper

setup() { source "$REPO_ROOT/lib/core/ui.sh"; }

@test "format_size renders bytes" {
  [ "$(format_size 0)" = "0 B" ]
  [ "$(format_size 512)" = "512 B" ]
}

@test "format_size renders KB/MB/GB with one decimal" {
  [ "$(format_size 1024)" = "1.0 KB" ]
  [ "$(format_size 1536)" = "1.5 KB" ]
  [ "$(format_size 4509715660)" = "4.2 GB" ]
}

@test "format_size handles non-numeric as 0 B" {
  [ "$(format_size abc)" = "0 B" ]
  [ "$(format_size '')" = "0 B" ]
}

@test "render_menu numbers each line" {
  output="$(render_menu "Photoshop 4.2 GB" "Chrome 1.1 GB")"
  [[ "$output" == *"1) Photoshop 4.2 GB"* ]]
  [[ "$output" == *"2) Chrome 1.1 GB"* ]]
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/ui.bats`
Expected: failures — functions not defined.

- [ ] **Step 3: Implement**

`lib/core/ui.sh`:

```bash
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
```

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/ui.bats`
Expected: 4 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: ui helpers (format_size, render_menu, colors)"
```

---

### Task 3: `safety.sh` — path validation, junk allowlist, confirm, oplog

**Files:**
- Create: `lib/core/safety.sh`
- Create: `tests/safety.bats`

- [ ] **Step 1: Write the failing tests**

`tests/safety.bats`:

```bash
load test_helper

setup() {
  source "$REPO_ROOT/lib/core/ui.sh"
  source "$REPO_ROOT/lib/core/safety.sh"
  MOC_OPLOG="$BATS_TEST_TMPDIR/oplog"
  export MOC_OPLOG
}

@test "validate_afc_path accepts a normal media-relative path" {
  run validate_afc_path "Downloads/file.tmp"
  [ "$status" -eq 0 ]
}

@test "validate_afc_path rejects parent traversal" {
  run validate_afc_path "Downloads/../../etc/passwd"
  [ "$status" -ne 0 ]
}

@test "validate_afc_path rejects absolute paths" {
  run validate_afc_path "/var/mobile/Media/Downloads/x"
  [ "$status" -ne 0 ]
}

@test "validate_afc_path rejects the camera roll and PhotoData" {
  run validate_afc_path "DCIM/100APPLE/IMG_0001.JPG"; [ "$status" -ne 0 ]
  run validate_afc_path "PhotoData/Thumbnails/x"; [ "$status" -ne 0 ]
}

@test "validate_afc_path rejects photo/video extensions anywhere" {
  run validate_afc_path "Downloads/holiday.MOV"; [ "$status" -ne 0 ]
  run validate_afc_path "Downloads/pic.jpeg"; [ "$status" -ne 0 ]
}

@test "validate_afc_path rejects empty and control chars" {
  run validate_afc_path ""; [ "$status" -ne 0 ]
  run validate_afc_path "Downloads/$(printf 'a\nb')"; [ "$status" -ne 0 ]
}

@test "is_junk_candidate accepts Downloads leftovers and temp files" {
  run is_junk_candidate "Downloads/installer.tmp"; [ "$status" -eq 0 ]
  run is_junk_candidate "SomeDir/x.part"; [ "$status" -eq 0 ]
}

@test "is_junk_candidate rejects normal files and protected media" {
  run is_junk_candidate "Recordings/voice.m4a"; [ "$status" -ne 0 ]
  run is_junk_candidate "DCIM/100APPLE/IMG_0001.JPG"; [ "$status" -ne 0 ]
}

@test "oplog_append writes a line; MOC_NO_OPLOG disables it" {
  oplog_append "deleted Downloads/x.tmp"
  [ -f "$MOC_OPLOG" ]
  grep -q "deleted Downloads/x.tmp" "$MOC_OPLOG"
  MOC_NO_OPLOG=1 oplog_append "should not appear"
  ! grep -q "should not appear" "$MOC_OPLOG"
}

@test "confirm returns 0 on yes, 1 on no, and auto-no under dry-run" {
  run bash -c 'source "'"$REPO_ROOT"'/lib/core/ui.sh"; source "'"$REPO_ROOT"'/lib/core/safety.sh"; echo y | confirm "ok?"'
  [ "$status" -eq 0 ]
  run bash -c 'source "'"$REPO_ROOT"'/lib/core/ui.sh"; source "'"$REPO_ROOT"'/lib/core/safety.sh"; echo n | confirm "ok?"'
  [ "$status" -ne 0 ]
  run bash -c 'source "'"$REPO_ROOT"'/lib/core/ui.sh"; source "'"$REPO_ROOT"'/lib/core/safety.sh"; MOC_DRY_RUN=true confirm "ok?"'
  [ "$status" -ne 0 ]
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/safety.bats`
Expected: failures — functions not defined.

- [ ] **Step 3: Implement**

`lib/core/safety.sh`:

```bash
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
is_junk_candidate() {
    local p="${1-}"
    validate_afc_path "$p" || return 1
    case "$p" in
        Downloads/*) return 0 ;;
    esac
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
```

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/safety.bats`
Expected: 10 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: safety — path validation, junk allowlist, confirm, oplog"
```

---

### Task 4: `device.sh` — device guard + tool wrappers + parsers

**Files:**
- Create: `lib/core/device.sh`
- Create: `tests/device.bats`

The external-tool wrappers (prefixed `_`) are the only functions that shell out. Tests override them. The parsers are pure.

- [ ] **Step 1: Write the failing tests**

`tests/device.bats`:

```bash
load test_helper

setup() { source "$REPO_ROOT/lib/core/device.sh"; }

@test "require_single_device passes with exactly one udid" {
  _list_device_udids() { echo "abc123"; }
  run require_single_device
  [ "$status" -eq 0 ]
}

@test "require_single_device fails with zero devices" {
  _list_device_udids() { :; }
  run require_single_device
  [ "$status" -ne 0 ]
  [[ "$output" == *"No iPhone"* ]]
}

@test "require_single_device fails with multiple devices" {
  _list_device_udids() { printf 'a\nb\n'; }
  run require_single_device
  [ "$status" -ne 0 ]
  [[ "$output" == *"more than one"* ]]
}

@test "parse_storage extracts total and free bytes" {
  fixture='TotalDiskCapacity: 128000000000
TotalDataAvailable: 42000000000'
  run parse_storage "$fixture"
  [ "$status" -eq 0 ]
  [ "$output" = "128000000000 42000000000" ]
}

@test "parse_app_list yields bundle, name, static, dynamic tab-separated" {
  fixture='com.adobe.Photoshop|Photoshop|1200000000|3000000000
com.google.Chrome|Chrome|400000000|700000000'
  run parse_app_list "$fixture"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "com.adobe.Photoshop	Photoshop	1200000000	3000000000" ]]
  [[ "${lines[1]}" == "com.google.Chrome	Chrome	400000000	700000000" ]]
}

@test "parse_app_list treats missing sizes as 0 (unknown)" {
  fixture='com.x.Y|Y||'
  run parse_app_list "$fixture"
  [[ "${lines[0]}" == "com.x.Y	Y	0	0" ]]
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/device.bats`
Expected: failures — functions not defined.

- [ ] **Step 3: Implement**

`lib/core/device.sh`:

```bash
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
_afc_remove() { afcclient rm "$1" 2>/dev/null; }             # $1 = media-relative path
_app_archive() { ideviceinstaller archive "$1" 2>/dev/null; } # $1 = bundleid
_app_uninstall() { ideviceinstaller uninstall "$1" 2>/dev/null; }
_app_install() { ideviceinstaller install "$1" 2>/dev/null; }  # $1 = ipa path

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
```

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/device.bats`
Expected: 6 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: device layer — guards, tool wrappers, parsers"
```

---

### Task 5: `status.sh` — storage X-ray report

**Files:**
- Create: `bin/status.sh`
- Create: `tests/status.bats`

- [ ] **Step 1: Write the failing tests**

`tests/status.bats`:

```bash
load test_helper

setup() {
  source "$REPO_ROOT/lib/core/ui.sh"
  source "$REPO_ROOT/lib/core/device.sh"
  source "$REPO_ROOT/bin/status.sh"
}

@test "build_status_report shows used/free and ranks apps by total size desc" {
  storage="128000000000 42000000000"
  apps=$'com.adobe.Photoshop\tPhotoshop\t1200000000\t3000000000\ncom.google.Chrome\tChrome\t400000000\t700000000'
  output="$(build_status_report "$storage" "$apps")"
  [[ "$output" == *"Free"* ]]
  [[ "$output" == *"Photoshop"* ]]
  [[ "$output" == *"Chrome"* ]]
  # Photoshop (4.2GB total) must appear before Chrome (1.1GB total)
  ps_line=$(echo "$output" | grep -n Photoshop | cut -d: -f1)
  cr_line=$(echo "$output" | grep -n Chrome | cut -d: -f1)
  [ "$ps_line" -lt "$cr_line" ]
}

@test "build_status_report renders unknown (0) sizes as a dash and sorts them last" {
  storage="128000000000 42000000000"
  apps=$'com.a.A\tA\t0\t0\ncom.b.B\tB\t100\t900'
  output="$(build_status_report "$storage" "$apps")"
  b_line=$(echo "$output" | grep -n " B " | grep -n "B" | head -1 || true)
  [[ "$output" == *"—"* ]]
  # B (1000 bytes) ranks above unknown A
  a_line=$(echo "$output" | grep -n "A" | head -1 | cut -d: -f1)
  bb_line=$(echo "$output" | grep -n "B" | head -1 | cut -d: -f1)
  [ "$bb_line" -lt "$a_line" ]
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/status.bats`
Expected: failures — `build_status_report` not defined.

- [ ] **Step 3: Implement**

`bin/status.sh`:

```bash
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
```

**Note on `_app_list_raw` output shape:** Task 4's wrapper must emit `bundleid|name|static|dynamic`. `ideviceinstaller list -o list_user` does not natively produce sizes; during on-device verification (README checklist) adapt the wrapper to the installed `ideviceinstaller` version's real output (e.g. an `awk` reshape), keeping the `|`-delimited contract so `parse_app_list` is unaffected. Sizes absent → `0` → rendered `—`.

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/status.bats`
Expected: 2 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: status command — storage X-ray report"
```

---

### Task 6: `junk.sh` — media-junk scan, preview, delete

**Files:**
- Create: `bin/junk.sh`
- Create: `tests/junk.bats`

- [ ] **Step 1: Write the failing tests**

`tests/junk.bats`:

```bash
load test_helper

setup() {
  source "$REPO_ROOT/lib/core/ui.sh"
  source "$REPO_ROOT/lib/core/safety.sh"
  source "$REPO_ROOT/lib/core/device.sh"
  source "$REPO_ROOT/bin/junk.sh"
  MOC_OPLOG="$BATS_TEST_TMPDIR/oplog"; export MOC_OPLOG
}

@test "collect_junk keeps only allowlisted candidates with sizes" {
  # input lines: "<relpath>\t<bytes>"
  listing=$'Downloads/a.tmp\t1000\nDCIM/100APPLE/IMG_1.JPG\t5000000\nRecordings/v.m4a\t2000\nDownloads/b.zip\t3000'
  output="$(collect_junk "$listing")"
  [[ "$output" == *"Downloads/a.tmp"* ]]      # tmp -> junk
  [[ "$output" == *"Downloads/b.zip"* ]]      # under Downloads/ -> junk
  [[ "$output" != *"IMG_1.JPG"* ]]            # camera roll excluded
  [[ "$output" != *"Recordings/v.m4a"* ]]     # not on allowlist
}

@test "render_junk_preview totals the sizes" {
  candidates=$'Downloads/a.tmp\t1000\nDownloads/b.zip\t3000'
  output="$(render_junk_preview "$candidates")"
  [[ "$output" == *"Downloads/a.tmp"* ]]
  [[ "$output" == *"Total"* ]]
  [[ "$output" == *"3.9 KB"* ]]   # 4000 bytes
}

@test "delete_junk calls the AFC remover per candidate and logs" {
  candidates=$'Downloads/a.tmp\t1000\nDownloads/b.zip\t3000'
  removed=()
  _afc_remove() { removed+=("$1"); }
  # capture removed via a temp file since subshell scoping varies
  rmfile="$BATS_TEST_TMPDIR/removed"; : > "$rmfile"
  _afc_remove() { echo "$1" >> "$rmfile"; }
  delete_junk "$candidates"
  grep -q "Downloads/a.tmp" "$rmfile"
  grep -q "Downloads/b.zip" "$rmfile"
  grep -q "Downloads/a.tmp" "$MOC_OPLOG"
}

@test "delete_junk refuses a candidate that fails validation" {
  rmfile="$BATS_TEST_TMPDIR/removed"; : > "$rmfile"
  _afc_remove() { echo "$1" >> "$rmfile"; }
  delete_junk $'DCIM/100APPLE/IMG_1.JPG\t5000000'
  [ ! -s "$rmfile" ]   # nothing removed
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/junk.bats`
Expected: failures — functions not defined.

- [ ] **Step 3: Implement**

`bin/junk.sh`:

```bash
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
    local total=0
    printf '%s\n' "$1" | while IFS=$'\t' read -r path bytes; do
        [[ -n "$path" ]] || continue
        printf '  %s  %s\n' "$path" "$(format_size "$bytes")"
    done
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

moc_junk() {
    require_single_device || return 1
    # _afc_walk emits "<relpath>\t<bytes>" for the allowlist roots; defined here
    # as a thin wrapper so on-device behavior is adapted during verification.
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

# AFC walk wrapper (shells out; adapted on-device). Lists the allowlist roots
# recursively as "<relpath>\t<bytes>". Overridden in tests.
_afc_walk() {
    afcclient ls -r Downloads 2>/dev/null | awk '{print "Downloads/" $0 "\t0"}'
}
```

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/junk.bats`
Expected: 4 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: junk command — allowlist scan, preview, delete"
```

---

### Task 7: `apps.sh` — app cache reclaim (archive → uninstall → reinstall)

**Files:**
- Create: `bin/apps.sh`
- Create: `tests/apps.bats`

- [ ] **Step 1: Write the failing tests**

`tests/apps.bats`:

```bash
load test_helper

setup() {
  source "$REPO_ROOT/lib/core/ui.sh"
  source "$REPO_ROOT/lib/core/safety.sh"
  source "$REPO_ROOT/lib/core/device.sh"
  source "$REPO_ROOT/bin/apps.sh"
  MOC_OPLOG="$BATS_TEST_TMPDIR/oplog"; export MOC_OPLOG
  MOC_IPA_DIR="$BATS_TEST_TMPDIR/ipa"; export MOC_IPA_DIR
  CALLS="$BATS_TEST_TMPDIR/calls"; : > "$CALLS"; export CALLS
}

@test "reclaim_app archives and verifies the ipa BEFORE uninstalling" {
  _app_archive() { echo "archive $1" >> "$CALLS"; mkdir -p "$MOC_IPA_DIR"; echo data > "$MOC_IPA_DIR/$1.ipa"; }
  _app_uninstall() { echo "uninstall $1" >> "$CALLS"; }
  _app_install() { echo "install $1" >> "$CALLS"; }
  run reclaim_app "com.x.Y"
  [ "$status" -eq 0 ]
  # order: archive must come before uninstall
  arch_line=$(grep -n "archive com.x.Y" "$CALLS" | cut -d: -f1)
  unin_line=$(grep -n "uninstall com.x.Y" "$CALLS" | cut -d: -f1)
  [ "$arch_line" -lt "$unin_line" ]
  grep -q "install" "$CALLS"
}

@test "reclaim_app aborts WITHOUT uninstalling if the ipa archive is missing/empty" {
  _app_archive() { echo "archive $1" >> "$CALLS"; : ; }   # produces no ipa
  _app_uninstall() { echo "uninstall $1" >> "$CALLS"; }
  _app_install() { echo "install $1" >> "$CALLS"; }
  run reclaim_app "com.x.Y"
  [ "$status" -ne 0 ]
  ! grep -q "uninstall" "$CALLS"   # never uninstalled without a verified backup
}

@test "reclaim_app prints recovery instructions if reinstall fails" {
  _app_archive() { mkdir -p "$MOC_IPA_DIR"; echo data > "$MOC_IPA_DIR/$1.ipa"; }
  _app_uninstall() { :; }
  _app_install() { return 1; }   # reinstall fails
  run reclaim_app "com.x.Y"
  [ "$status" -ne 0 ]
  [[ "$output" == *"$MOC_IPA_DIR/com.x.Y.ipa"* ]]   # tells user the saved file
  [[ "$output" == *"ideviceinstaller"* ]]           # and the recovery command
}

@test "reclaim_app under dry-run touches nothing" {
  _app_archive() { echo "archive" >> "$CALLS"; }
  _app_uninstall() { echo "uninstall" >> "$CALLS"; }
  _app_install() { echo "install" >> "$CALLS"; }
  MOC_DRY_RUN=true run reclaim_app "com.x.Y"
  [ ! -s "$CALLS" ]
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `bats tests/apps.bats`
Expected: failures — `reclaim_app` not defined.

- [ ] **Step 3: Implement**

`bin/apps.sh`:

```bash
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
```

- [ ] **Step 4: Run to verify it passes**

Run: `bats tests/apps.bats`
Expected: 4 tests pass.

- [ ] **Step 5: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: apps command — verified-ipa-first cache reclaim"
```

---

### Task 8: `install.sh`, full-suite run, README with manual checklist

**Files:**
- Create: `install.sh`
- Create: `README.md`

- [ ] **Step 1: Create the installer**

`install.sh`:

```bash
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
```

- [ ] **Step 2: Run the full test suite**

Run: `cd /Users/slee/mole-cable && bats tests/`
Expected: all tests pass (smoke 3 + ui 4 + safety 10 + device 6 + status 2 + junk 4 + apps 4 = 33).

- [ ] **Step 3: Write the README**

`README.md`:

```markdown
# Mole Cable 🐹🔌

Reclaim iPhone storage your apps can't — from your Mac, over a USB cable.
The cable-side companion to [Mole for iOS](../mole-ios), in spirit to
[tw93/Mole](https://github.com/tw93/Mole).

## Why

An iPhone app can only clean the photo library — the sandbox forbids the rest.
Over a cable, Apple's sync services (via `libimobiledevice`) let your Mac reach
more: rank apps by size, clean media-partition junk, and reset bloated apps'
caches. Everything previews before it deletes.

## Install

```bash
./install.sh        # installs libimobiledevice + ideviceinstaller, symlinks `moc`
```

## Use

```bash
moc status          # space, System Data, apps ranked by size (read-only)
moc junk            # find + delete media-partition junk (preview first)
moc apps            # reclaim an app's cache via uninstall + reinstall (preview first)
moc --dry-run junk  # preview any command without touching the phone
```

Connect one iPhone, unlock it, and tap **Trust This Computer** first.

## Safety

- Preview before every delete; explicit confirm.
- Junk cleanup is **allowlist-only** and never touches your camera roll.
- App reclaim saves the app's installer to your Mac and verifies it **before**
  uninstalling, so reinstall always works — even offline.
- Every deletion is logged to `~/.config/mole-cable/operations.log`
  (disable with `MOC_NO_OPLOG=1`).

## Manual device test checklist

- [ ] `moc status` with no device → clear "connect one" guidance
- [ ] `moc status` with two devices → refuses
- [ ] `moc status` shows space + apps (sizes may read `—` if iOS withholds them)
- [ ] `moc --dry-run junk` lists candidates, deletes nothing
- [ ] `moc junk` previews, and after confirm the files are gone (verify in a re-scan)
- [ ] Camera-roll photos are never listed as junk
- [ ] `moc apps` ranks by data size; reclaiming a cloud app frees space and the app re-downloads
- [ ] Pull the cable mid-reclaim after backup → app restorable from `~/.config/mole-cable/ipa-backups/`
- [ ] operations.log records each deletion

## Limitations

`ideviceinstaller` may not report per-app sizes on recent iOS; sizes then show
`—`. The `_app_list_raw` wrapper in `lib/core/device.sh` is the single swap
point for a `pymobiledevice3` backend if richer data is needed.

## Scope

v1 cleans a live, cabled device. Backup-strip cache cleaning is intentionally
excluded (risky restore, low reward on modern iOS). See
`docs/superpowers/specs/2026-06-17-mole-cable-design.md`.

## License

MIT. Inspired by and grateful to [@tw93](https://github.com/tw93).
```

- [ ] **Step 4: Commit**

```bash
cd /Users/slee/mole-cable && git add -A && git commit -m "feat: installer and README with manual checklist"
```

---

## Plan self-review (completed)

**Spec coverage:** storage X-ray ✓ (Task 5) · media-junk allowlist cleanup, camera-roll excluded ✓ (Tasks 3, 6) · app cache reclaim with verified-ipa-first ✓ (Task 7) · one-device guard ✓ (Task 4) · AFC path validation ✓ (Task 3) · preview-before-delete + confirm ✓ (Tasks 3, 6, 7) · dry-run ✓ (moc + every destructive fn) · operation log + `MOC_NO_OPLOG` ✓ (Task 3) · device layer isolates libimobiledevice ✓ (Task 4) · bats tests over fixtures ✓ (all) · install.sh + manual checklist ✓ (Task 8).

**Known risk carried into the plan (not a gap):** per-app size availability via `ideviceinstaller` on modern iOS. Handled by graceful `—` degradation and a documented single swap point; flagged for early on-device verification in the README checklist.

**Type/contract consistency:** the `|`-delimited `_app_list_raw` → `parse_app_list` → TSV `bid\tname\tstatic\tdynamic` contract is consistent across Tasks 4/5/7; `<relpath>\t<bytes>` is the consistent junk shape across Task 6; wrapper names (`_app_archive/_app_uninstall/_app_install/_afc_remove/_afc_walk/_list_device_udids/_ideviceinfo_domain/_app_list_raw`) are consistent between `device.sh`, `junk.sh`, `apps.sh`, and their tests.
