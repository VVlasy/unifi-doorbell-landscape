#!/usr/bin/env bats
# setup-wizard.sh against a fake UniFi console (stubs/bin/sshpass): picking
# the right camera out of the Protect backup, failure messages, and never
# logging the recovery code.

load helpers

setup() {
  export PATH="${STUBS}/bin:$PATH"
  export FAKE_SSH_LOG="${BATS_TEST_TMPDIR}/ssh.log"
  export FAKE_CONSOLE_TARGET="root@192.168.1.1"
  export FAKE_CONSOLE_PASS="console-pw"
  export CONSOLE_HOST=192.168.1.1 CONSOLE_SSH_USER=root CONSOLE_SSH_PASS=console-pw
  unset CAMERA_IP FAKE_BACKUP FAKE_CONSOLE_DOWN FAKE_ENABLE_FAIL FAKE_ENABLE_OUT
}

# make_backup CAMERAS_JSON [member path] -> sets FAKE_BACKUP to a Protect-style zip
make_backup() {
  export FAKE_BACKUP="${BATS_TEST_TMPDIR}/backup.zip"
  python3 - "$FAKE_BACKUP" "${2-db/cameras.json}" "$1" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("db/users.json", "[]")
    if sys.argv[2]:
        z.writestr(sys.argv[2], sys.argv[3])
PY
}

CAMS='[
  {"name":"Garage","type":"UVC G4 Bullet","host":"10.0.0.20","password":"bullet-code"},
  {"name":"Branka","type":"UVC G6O Doorbell Lite","host":"10.0.0.21","password":"doorbell-code"},
  {"name":"Old","modelKey":"camera","connectionHost":"10.0.0.22","password":"old-code"}
]'

run_wizard() { run --separate-stderr bash "${ROTATION_SRC}/setup-wizard.sh"; }

@test "auto-picks the only doorbell and prints its code and IP for run.sh" {
  make_backup "$CAMS"
  run_wizard
  [ "$status" -eq 0 ]
  [ "$output" = $'CAMERA_SSH_PASS=doorbell-code\nCAMERA_IP=10.0.0.21' ]
  [[ "$stderr" == *"found: Branka (UVC G6O Doorbell Lite) at 10.0.0.21"* ]]
}

@test "the recovery code never appears in the log (stderr)" {
  make_backup "$CAMS"
  run_wizard
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"doorbell-code"* ]]
  [[ "$stderr" == *"Recovery code extracted (not logged)"* ]]
}

@test "camera_ip selects that camera, also via the older connectionHost field" {
  make_backup "$CAMS"
  CAMERA_IP=10.0.0.22 run_wizard
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "CAMERA_SSH_PASS=old-code" ]
  [ "${lines[1]}" = "CAMERA_IP=10.0.0.22" ]
}

@test "camera_ip that is not in the backup fails and lists the devices" {
  make_backup "$CAMS"
  CAMERA_IP=10.0.0.99 run_wizard
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"no camera with IP 10.0.0.99"* ]]
  [[ "$stderr" == *"Garage@10.0.0.20, Branka@10.0.0.21, Old@10.0.0.22"* ]]
}

@test "two doorbells without camera_ip: refuses to guess" {
  make_backup '[{"name":"Front","type":"UVC G4 Doorbell","host":"10.0.0.30","password":"a"},
                {"name":"Back","type":"UVC G6O Doorbell Lite","host":"10.0.0.31","password":"b"}]'
  run_wizard
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"found 2 doorbells"*"Front@10.0.0.30, Back@10.0.0.31"* ]]
}

@test "camera record without a password field fails with a clear message" {
  make_backup '[{"name":"Branka","type":"UVC G6O Doorbell Lite","host":"10.0.0.21"}]'
  run_wizard
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"has no password field"* ]]
}

@test "no backup on the console fails and points to the manual Recovery Code" {
  run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no Protect backup zip found"* ]]
}

@test "backup without cameras.json fails" {
  make_backup "" ""
  run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"cameras.json not found inside the backup"* ]]
}

@test "unreachable console fails before touching anything" {
  make_backup "$CAMS"
  FAKE_CONSOLE_DOWN=1 run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"cannot SSH to console"* ]]
  [ "$(wc -l < "$FAKE_SSH_LOG")" -eq 1 ]
}

@test "a failing enable-SSH step aborts before the backup is downloaded" {
  make_backup "$CAMS"
  FAKE_ENABLE_FAIL=1 run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"enabling camera SSH failed"* ]]
  refute grep -q "cat '" "$FAKE_SSH_LOG"
}

@test "uses the configured console user, host and password" {
  make_backup "$CAMS"
  export CONSOLE_SSH_USER=admin FAKE_CONSOLE_TARGET="admin@192.168.1.1"
  run_wizard
  [ "$status" -eq 0 ]
  grep -q "admin@192.168.1.1 echo CONSOLE_OK" "$FAKE_SSH_LOG"
  CONSOLE_SSH_PASS=wrong run_wizard
  [ "$status" -eq 1 ]
}

@test "missing console host or password fails immediately" {
  CONSOLE_HOST= run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"CONSOLE_HOST not set"* ]]
  CONSOLE_SSH_PASS= run_wizard
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"CONSOLE_SSH_PASS not set"* ]]
  [ ! -e "$FAKE_SSH_LOG" ]
}
