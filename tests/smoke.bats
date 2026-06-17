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
