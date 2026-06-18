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

@test "moc sources its core libs before dispatching (no missing-function crash)" {
  # Stub idevice_id to report no device, on a PATH the real moc will use.
  stub="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stub"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$stub/idevice_id"  # outputs nothing -> 0 devices
  chmod +x "$stub/idevice_id"
  run env PATH="$stub:$PATH" "$REPO_ROOT/moc" status
  # Must reach the device guard, not crash with "command not found".
  [ "$status" -ne 0 ]
  [[ "$output" == *"No iPhone"* ]]
  [[ "$output" != *"command not found"* ]]
}
