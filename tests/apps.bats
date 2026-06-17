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
  arch_line=$(grep -n "archive com.x.Y" "$CALLS" | cut -d: -f1)
  unin_line=$(grep -n "uninstall com.x.Y" "$CALLS" | cut -d: -f1)
  [ "$arch_line" -lt "$unin_line" ]
  grep -q "install" "$CALLS"
}

@test "reclaim_app aborts WITHOUT uninstalling if the ipa archive is missing/empty" {
  _app_archive() { echo "archive $1" >> "$CALLS"; : ; }
  _app_uninstall() { echo "uninstall $1" >> "$CALLS"; }
  _app_install() { echo "install $1" >> "$CALLS"; }
  run reclaim_app "com.x.Y"
  [ "$status" -ne 0 ]
  ! grep -q "uninstall" "$CALLS"
}

@test "reclaim_app prints recovery instructions if reinstall fails" {
  _app_archive() { mkdir -p "$MOC_IPA_DIR"; echo data > "$MOC_IPA_DIR/$1.ipa"; }
  _app_uninstall() { :; }
  _app_install() { return 1; }
  run reclaim_app "com.x.Y"
  [ "$status" -ne 0 ]
  [[ "$output" == *"$MOC_IPA_DIR/com.x.Y.ipa"* ]]
  [[ "$output" == *"ideviceinstaller"* ]]
}

@test "reclaim_app under dry-run touches nothing" {
  _app_archive() { echo "archive" >> "$CALLS"; }
  _app_uninstall() { echo "uninstall" >> "$CALLS"; }
  _app_install() { echo "install" >> "$CALLS"; }
  MOC_DRY_RUN=true run reclaim_app "com.x.Y"
  [ ! -s "$CALLS" ]
}
