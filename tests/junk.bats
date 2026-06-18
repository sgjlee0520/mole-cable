load test_helper

setup() {
  source "$REPO_ROOT/lib/core/ui.sh"
  source "$REPO_ROOT/lib/core/safety.sh"
  source "$REPO_ROOT/lib/core/device.sh"
  source "$REPO_ROOT/bin/junk.sh"
  MOC_OPLOG="$BATS_TEST_TMPDIR/oplog"; export MOC_OPLOG
}

@test "collect_junk keeps only temp/partial candidates, not arbitrary files" {
  listing=$'Downloads/a.tmp\t1000\nDCIM/100APPLE/IMG_1.JPG\t5000000\nRecordings/v.m4a\t2000\nDownloads/b.zip\t3000\nCloudAssets/x.part\t4000\nDownloads/downloads.28.sqlitedb\t9000'
  output="$(collect_junk "$listing")"
  [[ "$output" == *"Downloads/a.tmp"* ]]       # .tmp -> junk
  [[ "$output" == *"CloudAssets/x.part"* ]]    # .part -> junk
  [[ "$output" != *"b.zip"* ]]                 # arbitrary file -> NOT junk
  [[ "$output" != *"downloads.28.sqlitedb"* ]] # system download DB -> NEVER junk
  [[ "$output" != *"IMG_1.JPG"* ]]             # camera roll excluded
  [[ "$output" != *"Recordings/v.m4a"* ]]      # not on allowlist
}

@test "render_junk_preview totals the sizes" {
  candidates=$'Downloads/a.tmp\t1000\nDownloads/b.zip\t3000'
  output="$(render_junk_preview "$candidates")"
  [[ "$output" == *"Downloads/a.tmp"* ]]
  [[ "$output" == *"Total"* ]]
  [[ "$output" == *"3.9 KB"* ]]
}

@test "delete_junk calls the AFC remover per candidate and logs" {
  candidates=$'Downloads/a.tmp\t1000\nDownloads/b.zip\t3000'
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
  [ ! -s "$rmfile" ]
}
