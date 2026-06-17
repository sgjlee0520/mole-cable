# Mole Cable — Design

**Date:** 2026-06-17
**Status:** Approved
**Relationship:** Mac-side USB companion to [Mole for iOS](../../../mole-ios) and in spirit to [tw93/Mole](https://github.com/tw93/Mole). Reclaims iPhone storage that a sandboxed on-device app cannot reach, by talking to a cabled iPhone over USB.

## Purpose

A Mac command-line tool. Plug an iPhone into the Mac and reclaim storage the App Store sandbox forbids an on-device app from touching: rank apps by space used, clean junk on the device's media partition, and reset bloated apps' caches via uninstall+reinstall. Personal use + portfolio. Guiding principle (user's): **securing storage is the priority; preview-before-delete is the safety net.**

## Why a cable tool exists

The iOS app can only clean the photo library — the sandbox forbids reading other apps' caches, uninstalling apps, or touching the filesystem. Over a USB cable, Apple's sync services (the same ones Finder uses, reachable via the open-source `libimobiledevice` toolkit) permit meaningfully more: reading storage stats, listing/sizing/uninstalling/installing apps, and full access to the media partition (`/var/mobile/Media`). This tool turns those services into Mole-style cleanup commands.

## Scope

**v1 (this spec):** three commands against a live, cabled device — storage X-ray, media-partition junk cleanup, app cache reclaim. All destructive actions preview-before-delete.

**Explicitly dropped:** backup-strip cache cleaning (back up → edit backup → restore). It is the only operation that risks wholesale data loss via a failed restore, is slow, and on modern iOS reclaims little because app caches (`Library/Caches`) are already excluded from backups. Not worth the risk/effort; not planned.

## Requirements

- **Platform:** macOS. Bash, wrapping `libimobiledevice` CLI tools.
- **Dependencies:** `libimobiledevice` + `ideviceinstaller` via Homebrew. One `install.sh` sets them up and symlinks the `moc` entry point.
- **Device:** a single iPhone, unlocked, paired, "Trust This Computer" accepted.
- **Identity:** Mole look — numbered menus, human-readable sizes, color, an operation log.

## Architecture

```
mole-cable/
├── install.sh               # check/install brew deps, symlink `moc`
├── moc                      # entry point (Mole Cable); dispatches subcommands
├── bin/
│   ├── status.sh            # Storage X-ray: device space + System Data + app ranking
│   ├── apps.sh              # App cache reclaim: pick app(s) → uninstall + reinstall
│   └── junk.sh              # Media-partition junk: scan AFC → preview → delete
├── lib/
│   └── core/
│       ├── device.sh        # find/pair/guard device; wrap ideviceinfo/instproxy/AFC
│       ├── safety.sh        # path validation, preview/confirm, dry-run, op log
│       └── ui.sh            # numbered menus, size formatting, colors
└── tests/                   # bats tests over recorded fixture outputs
```

`device.sh` is the single seam to `libimobiledevice` (mirrors how the iOS app isolated PhotoKit behind one provider). Every destructive action routes through `safety.sh`: preview list → explicit confirm → delete → append to `~/.config/mole-cable/operations.log`. A global `--dry-run` flag previews any command's plan without touching the device. `MOC_NO_OPLOG=1` disables logging (parallels Mole's `MO_NO_OPLOG`).

## Commands and data flow

All commands begin by calling `device.sh` to establish exactly one trusted, unlocked device.

### `moc status` (read-only)
1. `ideviceinfo` → total capacity, free space.
2. `com.apple.disk_usage` lockdown domain → estimate the "System Data" blob.
3. `ideviceinstaller -l` / instproxy → per-app static (bundle) and dynamic (data+cache) sizes.
4. Render: storage summary, System Data estimate, and apps ranked by total size. No confirmation (changes nothing).

### `moc junk`
1. Walk an **allowlist** of known-safe junk locations on the media partition over AFC — e.g. `Downloads/`, `*.tmp`/`*.part` partial files, and AFC-exposed cache/temp directories.
2. **Hard exclusion of user media:** `DCIM/` (the camera roll), `PhotoData/`, and any photo/video extensions are never candidates — junk cleanup must not endanger real photos. Cleanup operates by allowlist (only flag what we positively recognize as junk), not by denylist.
3. Collect candidates with sizes; never include anything outside `/var/mobile/Media` or inside the excluded media paths.
4. `safety.sh` preview (names + sizes + total) → explicit confirm.
5. Delete each candidate through the validated-path remover → log.

### `moc apps`
1. Show apps ranked by **dynamic** (data+cache) size — this is the space that will be reclaimed, shown explicitly so the user previews what disappears.
2. User picks one or more apps (per-app confirm, never a batch nuke).
3. For each app: archive its `.ipa` to `~/.config/mole-cable/ipa-backups/` and **verify the file exists and is non-zero**; if this fails, abort this app without uninstalling.
4. Uninstall the app (removes app + all its data).
5. Reinstall from the archived `.ipa`; verify the app is present again.
6. Log. On reinstall failure, print the exact recovery command using the saved `.ipa`.

## Safety model

1. **One-device guard.** Refuse to act on zero or multiple devices; require unlocked + trusted, with plain guidance otherwise.
2. **Preview before every delete.** Junk shows file names + sizes; app reclaim shows the dynamic (data+cache) size that will be reset. Explicit confirm required.
3. **AFC path validation + media allowlist.** Reject paths containing `..`, control characters, or anything outside `/var/mobile/Media` (adapted from Mole's `file_ops.sh` `validate_path_for_deletion`), and additionally refuse anything under `DCIM/`/`PhotoData/` or with a photo/video extension. Junk is chosen by allowlist, never by scanning-and-guessing.
4. **App reclaim = factory-reset that app, honestly framed.** Cloud-synced apps re-download; local-only data is lost. Mitigated by verified-`.ipa`-first (never uninstall without a confirmed restore copy), per-app confirmation that names what resets, and showing the data-at-risk size up front.
5. **Dry-run + operation log.** `--dry-run` previews without acting; every real deletion is logged.

## Error handling

- Missing Homebrew deps → `install.sh` installs; commands detect and point there.
- No device / locked / untrusted / multiple devices → clear guidance, no action taken.
- AFC or instproxy failures → stop and report; never leave a half-finished delete silently.
- Reinstall-after-uninstall failure (the one dangerous moment) → guarded by the verified-`.ipa`-first rule; on failure print the exact `ideviceinstaller -i <path>` recovery command.

## Testing

- The device layer is isolated in `device.sh`, so pure logic — size parsing, app ranking, junk-detection rules, path validation, preview formatting — is unit-tested with **bats** against recorded fixture outputs of the libimobiledevice tools (no device needed; CI-friendly). This mirrors how the iOS engine was tested against a mock provider.
- Real on-device operations are verified with a manual checklist in the README, like the iOS app.

## Out of scope for v1

- Backup-strip cache cleaning (dropped — see Scope).
- Per-app sandbox file browsing beyond uninstall/reinstall.
- A full-screen TUI (chose simple command-line menus for auditability).
- Windows/Linux (macOS only for v1).
