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
