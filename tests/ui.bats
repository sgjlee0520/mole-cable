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
