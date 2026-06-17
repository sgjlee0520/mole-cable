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
