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

## Development

```bash
brew install bats-core
bats tests/          # 33 unit tests, no device required
```

The device layer (`lib/core/device.sh`) isolates every libimobiledevice call
behind overridable wrappers, so all logic is tested against fixtures.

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
