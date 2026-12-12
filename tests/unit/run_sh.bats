#!/usr/bin/env bats
# run.sh: option -> environment mapping, the rotation table, and the setup
# wizard hand-off (incl. the use-once console password in HA mode).

load helpers

setup() {
  RDIR="${BATS_TEST_TMPDIR}/rotation"
  mkdir -p "$RDIR"
  cp "${STUBS}/watchdog.sh" "${RDIR}/camera-rotation-watchdog.sh"
  cp "${STUBS}/setup-wizard.sh" "${RDIR}/setup-wizard.sh"
  export WATCHDOG_ENV="${BATS_TEST_TMPDIR}/watchdog.env"
  export WIZARD_CALLED="${BATS_TEST_TMPDIR}/wizard.called"
  export BASHIO_CALLS="${BATS_TEST_TMPDIR}/bashio.calls"
  : > "$BASHIO_CALLS"
}

# run_standalone [VAR=value ...]  - run.sh without /data/options.json
run_standalone() {
  run env -i PATH="$PATH" ROTATION_DIR="$RDIR" OPTIONS_FILE=/nonexistent \
    WATCHDOG_ENV="$WATCHDOG_ENV" WIZARD_CALLED="$WIZARD_CALLED" \
    "$@" bash "${ADDON_DIR}/run.sh"
}

# run_ha JSON [VAR=value ...]  - run.sh in Home Assistant mode with these options
run_ha() {
  local opts="${BATS_TEST_TMPDIR}/options.json"
  printf '%s' "$1" > "$opts"; shift
  run env -i PATH="$PATH" ROTATION_DIR="$RDIR" OPTIONS_FILE="$opts" \
    WATCHDOG_ENV="$WATCHDOG_ENV" WIZARD_CALLED="$WIZARD_CALLED" BASHIO_CALLS="$BASHIO_CALLS" \
    "$@" bash -c '. "$1"; . "$2"' _ "${STUBS}/bashio.bash" "${ADDON_DIR}/run.sh"
}

# watchdog_env VAR -> value run.sh handed to the watchdog
watchdog_env() { sed -n "s/^$1=//p" "$WATCHDOG_ENV"; }

assert_triple() {  # hallway flip mirror
  [ "$(watchdog_env HALLWAY_VALUE)" = "$1" ]
  [ "$(watchdog_env ISP_FLIP)" = "$2" ]
  [ "$(watchdog_env ISP_MIRROR)" = "$3" ]
}

@test "rotation 90 -> hallway disabled + ISP flip/mirror (calibrated on Doorbell Lite)" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION=90
  [ "$status" -eq 0 ]
  assert_triple 0 1 1
}

@test "rotation -90 -> hallway disabled, no ISP flip" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION=-90
  assert_triple 0 0 0
}

@test "rotation none -> hallway 2 (no net rotation)" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION=none
  assert_triple 2 1 1
}

@test "unknown rotation falls back to 90 and says so" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION=45
  [[ "$output" == *"unknown rotation='45', defaulting to 90"* ]]
  assert_triple 0 1 1
}

@test "every rotation offered in config.yaml is handled by run.sh" {
  values="$(yaml_json "${ADDON_DIR}/config.yaml" | jq -r '.schema.rotation' | sed -E 's/^list\((.*)\)$/\1/' | tr '|' ' ')"
  [ -n "$values" ]
  for r in $values; do
    run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION="$r"
    [ "$status" -eq 0 ]
    [[ "$output" != *"unknown rotation"* ]] || { echo "rotation '$r' not handled"; false; }
  done
}

@test "no ROTATION and no advanced override -> default 90" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code
  assert_triple 0 1 1
}

@test "advanced override (standalone): explicit HALLWAY/ISP values win when ROTATION is unset" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code HALLWAY_VALUE=3 ISP_FLIP=0 ISP_MIRROR=1
  assert_triple 3 0 1
}

@test "ROTATION beats the advanced override when both are set" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code ROTATION=-90 HALLWAY_VALUE=3 ISP_FLIP=1 ISP_MIRROR=1
  assert_triple 0 0 0
}

@test "literal 'null' values are normalized to empty and model defaults to auto" {
  run_standalone CAMERA_IP=null CAMERA_SSH_PASS=null CAMERA_MODEL=null CONSOLE_HOST=null
  [ "$status" -eq 0 ]
  [ "$(watchdog_env CAMERA_IP)" = "" ]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "" ]
  [ "$(watchdog_env CAMERA_MODEL)" = "auto" ]
  [ ! -e "$WIZARD_CALLED" ]
}

@test "starting the app enables the fix (ROTATION_FIX_ENABLED=1)" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code
  [ "$(watchdog_env ROTATION_FIX_ENABLED)" = "1" ]
}

@test "wizard is skipped when the camera password is already known" {
  run_standalone CAMERA_IP=10.0.0.5 CAMERA_SSH_PASS=code CONSOLE_HOST=192.168.1.1 CONSOLE_SSH_PASS=pw
  [ ! -e "$WIZARD_CALLED" ]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "code" ]
}

@test "standalone wizard: discovered code and IP reach the watchdog; other output is ignored" {
  run_standalone CONSOLE_HOST=192.168.1.1 CONSOLE_SSH_PASS=pw \
    WIZARD_STDOUT=$'noise line\nCAMERA_SSH_PASS=Rec0veryC0de\nCAMERA_IP=10.0.0.9\nCAMERA_MODEL=evil\n'
  [ "$status" -eq 0 ]
  [ -e "$WIZARD_CALLED" ]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "Rec0veryC0de" ]
  [ "$(watchdog_env CAMERA_IP)" = "10.0.0.9" ]
  [ "$(watchdog_env CAMERA_MODEL)" != "evil" ]
}

@test "wizard keeps a camera_ip the user set when the backup has none" {
  run_standalone CAMERA_IP=10.0.0.5 CONSOLE_HOST=192.168.1.1 CONSOLE_SSH_PASS=pw \
    WIZARD_STDOUT=$'CAMERA_SSH_PASS=abc\n'
  [ "$(watchdog_env CAMERA_IP)" = "10.0.0.5" ]
}

@test "wizard failure stops the app before the watchdog starts" {
  run_standalone CONSOLE_HOST=192.168.1.1 CONSOLE_SSH_PASS=pw WIZARD_EXIT=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"setup wizard FAILED"* ]]
  [ ! -e "$WATCHDOG_ENV" ]
}

@test "HA mode: options are mapped to the watchdog environment" {
  run_ha '{"model":"uvc_g6o_doorbell_lite","rotation":"-90","camera_ip":"10.0.0.5","camera_password":"code","console_host":"","console_ssh_user":"root","check_interval":45}'
  [ "$status" -eq 0 ]
  [ "$(watchdog_env CAMERA_IP)" = "10.0.0.5" ]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "code" ]
  [ "$(watchdog_env CAMERA_MODEL)" = "uvc_g6o_doorbell_lite" ]
  [ "$(watchdog_env ROTATION_CHECK_INTERVAL)" = "45" ]
  [ "$(watchdog_env CONSOLE_SSH_PASS)" = "" ]   # absent optional key -> "null" -> ""
  assert_triple 0 0 0
  [[ "$output" == *"Starting rotation watchdog for camera 10.0.0.5"* ]]
  [ ! -s "$BASHIO_CALLS" ]
}

@test "HA mode wizard: persists code + IP and deletes the console password (use-once)" {
  run_ha '{"model":"auto","rotation":"90","camera_ip":"","camera_password":"","console_host":"192.168.1.1","console_ssh_user":"root","console_ssh_password":"pw","check_interval":30}' \
    WIZARD_STDOUT=$'CAMERA_SSH_PASS=Rec0veryC0de\nCAMERA_IP=10.0.0.9\n'
  [ "$status" -eq 0 ]
  run cat "$BASHIO_CALLS"
  [ "${lines[0]}" = "set camera_password=Rec0veryC0de" ]
  [ "${lines[1]}" = "set camera_ip=10.0.0.9" ]
  [ "${lines[2]}" = "delete console_ssh_password" ]
  [ "${#lines[@]}" -eq 3 ]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "Rec0veryC0de" ]
}

@test "HA mode wizard: a Supervisor API failure while persisting does not stop the watchdog" {
  run_ha '{"model":"auto","rotation":"90","camera_ip":"","camera_password":"","console_host":"192.168.1.1","console_ssh_user":"root","console_ssh_password":"pw","check_interval":30}' \
    WIZARD_STDOUT=$'CAMERA_SSH_PASS=abc\nCAMERA_IP=10.0.0.9\n' BASHIO_OPTION_FAIL=1
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not persist camera_password"* ]]
  [[ "$output" == *"could not delete console_ssh_password"* ]]
  [ "$(watchdog_env CAMERA_SSH_PASS)" = "abc" ]
}
