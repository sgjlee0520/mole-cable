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
  apps=$'com.a.Alpha\tAlpha\t0\t0\ncom.b.Bravo\tBravo\t100\t900'
  output="$(build_status_report "$storage" "$apps")"
  [[ "$output" == *"—"* ]]
  # Bravo (1000 bytes, known) ranks above Alpha (unknown)
  alpha_line=$(echo "$output" | grep -n "Alpha" | cut -d: -f1)
  bravo_line=$(echo "$output" | grep -n "Bravo" | cut -d: -f1)
  [ "$bravo_line" -lt "$alpha_line" ]
}
