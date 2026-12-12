#!/usr/bin/env bats
# End-to-end: the real add-on image (built from unifi_doorbell_landscape/)
# keeps a fake doorbell in landscape over SSH. The fake camera runs busybox +
# dropbear, a streamer that reads its rotation through the same C++ getters
# the shim hooks, and the model's real rot90.c rebuilt for this CPU, so a
# passing test means the shim actually changed what the streamer sees.
#
# Prebuilt images can be supplied via E2E_ADDON_IMAGE, E2E_FAKECAM_IMAGE and
# E2E_FAKECONSOLE_IMAGE; otherwise they are built here.

load helpers

setup_file() {
  cd "$REPO_ROOT"
  if [ -z "${E2E_ADDON_IMAGE:-}" ]; then
    export E2E_ADDON_IMAGE=udl-addon:e2e
    docker build -q -t "$E2E_ADDON_IMAGE" unifi_doorbell_landscape >/dev/null
  fi
  if [ -z "${E2E_FAKECAM_IMAGE:-}" ]; then
    export E2E_FAKECAM_IMAGE=udl-fakecam:e2e
    docker build -q -t "$E2E_FAKECAM_IMAGE" -f tests/e2e/fakecam/Dockerfile . >/dev/null
  fi
  if [ -z "${E2E_FAKECONSOLE_IMAGE:-}" ]; then
    export E2E_FAKECONSOLE_IMAGE=udl-fakeconsole:e2e
    docker build -q -t "$E2E_FAKECONSOLE_IMAGE" -f tests/e2e/fakeconsole/Dockerfile . >/dev/null
  fi
  export E2E_NET="udl-e2e-$$"
  docker network create "$E2E_NET" >/dev/null
  export E2E_SHIM="${BATS_FILE_TMPDIR}/rot90.so"
  local c; c="$(docker create "$E2E_FAKECAM_IMAGE")"
  docker cp "$c:/shim/${MODEL}/rot90.so" "$E2E_SHIM" >/dev/null
  docker rm "$c" >/dev/null
}

teardown_file() {
  docker network rm "$E2E_NET" >/dev/null 2>&1 || true
}

setup() { names; }

teardown() {
  [ -n "${BATS_TEST_COMPLETED:-}" ] || dump_on_failure
  docker rm -f "$ADDON" "$CAM" "$CONSOLE" >/dev/null 2>&1 || true
}

@test "rotation 90: forces landscape on a stock doorbell, then stays quiet" {
  start_cam
  start_addon -e ROTATION=90
  wait_for "streamer sees hallwayMode 0" 60 landscape 0
  isp_is 1 1
  log_has "auto-detected model: ${MODEL}"
  refute log_has "WARNING: hook symbols missing"   # names live only in mapped libs
  # The pushed shim is the add-on's, the real streamer ELF was captured.
  [ "$(cam 'sha256sum < /etc/persistent/rot90.so')" = "$(sha256sum < "$E2E_SHIM")" ]
  cam 'cmp /etc/persistent/realbin/ubnt_streamer /fakecam/ubnt_streamer_stock'
  [ "$(cam 'grep -c " /bin/ubnt_streamer " /proc/mounts')" = "1" ]

  # Steady state: nothing restarted over several check intervals.
  wait_for "first OK check" 20 bash -c "[ \$(docker logs $ADDON 2>&1 | grep -c 'apply ->') -ge 1 ]"
  sleep $((INTERVAL + 1))
  s1="$(count_lines /tmp/ubnt_streamer.starts)"; i1="$(count_lines /tmp/ubnt_ispserver.starts)"
  d1="$(addon_log | grep -c 'drift:')"
  sleep $((INTERVAL * 3 + 1))
  [ "$(count_lines /tmp/ubnt_streamer.starts)" = "$s1" ]
  [ "$(count_lines /tmp/ubnt_ispserver.starts)" = "$i1" ]
  [ "$(addon_log | grep -c 'drift:')" = "$d1" ]
}

@test "re-applies the fix after a camera reboot wipes it" {
  start_cam
  start_addon -e ROTATION=90
  wait_for "landscape" 60 landscape 0
  cam /fakecam/reboot.sh
  wait_for "drift detected after reboot" 30 log_has "drift: DRIFT hook=0 flip=0"
  wait_for "landscape again" 30 landscape 0
  isp_is 1 1
  cam 'cmp /etc/persistent/realbin/ubnt_streamer /fakecam/ubnt_streamer_stock'
}

@test "rotation -90: landscape without ISP flip; ISP server is not restarted needlessly" {
  start_cam
  start_addon -e ROTATION=-90
  wait_for "landscape" 60 landscape 0
  isp_is 0 0
  [ "$(count_lines /tmp/ubnt_ispserver.starts)" = "1" ]
}

@test "rotation none: hallway 2 reaches the streamer, ISP flipped" {
  start_cam
  start_addon -e ROTATION=none
  wait_for "hallwayMode 2" 60 landscape 2
  isp_is 1 1
}

@test "changing the rotation on a hooked camera reuses the existing mount" {
  start_cam
  start_addon -e ROTATION=90
  wait_for "landscape" 60 landscape 0
  start_addon -e ROTATION=none
  wait_for "hallwayMode 2" 60 landscape 2
  [ "$(cam 'grep -c " /bin/ubnt_streamer " /proc/mounts')" = "1" ]
  [ "$(cam 'cat /etc/persistent/hallway_val')" = "2" ]
}

@test "unsupported camera: prints a probe report for an issue and leaves the camera alone" {
  start_cam -e FAKECAM_BOARD="UVC G5 Flex"
  start_addon -e ROTATION=90
  wait_for "unsupported report" 60 log_has "UNSUPPORTED CAMERA"
  report="$(addon_log | sed -n '/BEGIN PROBE/,/END PROBE/p')"
  [[ "$report" == *"board.name=UVC G5 Flex"* ]]
  [[ "$report" == *"/bin/ubnt_streamer"* ]]
  sleep $((INTERVAL * 2))
  cam '[ ! -e /etc/persistent/rot90.so ]'
  [ "$(cam 'grep -c " /bin/ubnt_streamer " /proc/mounts')" = "0" ]
  landscape 1
}

@test "firmware with renamed hooks: warns with what it checked" {
  start_cam -e FAKECAM_FIRMWARE=renamed
  start_addon -e ROTATION=90
  wait_for "symbol warning" 60 log_has "WARNING: hook symbols missing"
  log_has "MISSING _ZN4ubnt7encoder20VideoEncoderSettings11hallwayModeEv"
  log_has "MISSING _ZN4ubnt3ipc8messages13VideoSettings11hallwayModeEv"
  addon_log | grep -qE "CHECKED /bin/ubnt_streamer \([0-9]+ bytes\) \+ [1-9][0-9]* mapped libs"
  # It still installs the hook; the streamer just keeps portrait.
  wait_for "hook installed" 60 cam 'grep -q " /bin/ubnt_streamer " /proc/mounts'
  sleep $((INTERVAL + 1))
  landscape 1
}

@test "never captures its own wrapper as the real streamer, heals on reboot" {
  start_cam
  start_addon -e ROTATION=90
  wait_for "landscape" 60 landscape 0
  # Persistence wiped while the bind mount is still active.
  applies="$(addon_log | grep -c 'apply ->')"
  cam 'rm -rf /etc/persistent/realbin /etc/persistent/rot90.so'
  wait_for "re-apply" 30 bash -c "[ \$(docker logs $ADDON 2>&1 | grep -c 'apply ->') -gt $applies ]"
  cam '[ ! -e /etc/persistent/realbin/ubnt_streamer ] || ! cmp -s /etc/persistent/realbin/ubnt_streamer /etc/persistent/streamer_wrap.sh'
  cam /fakecam/reboot.sh
  wait_for "landscape after reboot" 60 landscape 0
  cam 'cmp /etc/persistent/realbin/ubnt_streamer /fakecam/ubnt_streamer_stock'
}

@test "setup wizard: enables camera SSH, takes the code from the newest backup, hooks the camera" {
  start_cam
  start_console
  console 'echo "{\"existing\": 1}" > /srv/unifi-protect/config-overrides.json'
  # Older backup with a stale code, newer one with the real code.
  console "mkdir -p /tmp/b/old/db /tmp/b/new/db
    echo '[{\"name\":\"Branka\",\"type\":\"UVC G6O Doorbell Lite\",\"host\":\"$CAM\",\"password\":\"stale-code\"}]' > /tmp/b/old/db/cameras.json
    echo '[{\"name\":\"Garage\",\"type\":\"UVC G4 Bullet\",\"host\":\"10.9.9.9\",\"password\":\"x\"},
           {\"name\":\"Branka\",\"type\":\"UVC G6O Doorbell Lite\",\"host\":\"$CAM\",\"password\":\"$CAM_PW\"}]' > /tmp/b/new/db/cameras.json
    cd /tmp/b/old && zip -q /srv/unifi-protect/backups/old.zip db/cameras.json
    cd /tmp/b/new && zip -q /srv/unifi-protect/backups/new.zip db/cameras.json
    touch -d '2026-01-01 03:00:00' /srv/unifi-protect/backups/old.zip"

  start_addon -e CAMERA_IP= -e CAMERA_SSH_PASS= -e ROTATION=90 \
    -e CONSOLE_HOST="$CONSOLE" -e CONSOLE_SSH_USER=root -e CONSOLE_SSH_PASS="$CONSOLE_PW"
  wait_for "landscape via wizard" 90 landscape 0
  log_has "found: Branka (UVC G6O Doorbell Lite) at $CAM"
  [ "$(console 'jq -c . /srv/unifi-protect/config-overrides.json')" = '{"existing":1,"enableSsh":true}' ]
  [ "$(console 'cat /tmp/systemctl.log')" = "restart unifi-protect" ]
  refute log_has "$CAM_PW"

  # Second start: SSH already enabled, Protect is not restarted again.
  start_addon -e CAMERA_IP= -e CAMERA_SSH_PASS= -e ROTATION=90 \
    -e CONSOLE_HOST="$CONSOLE" -e CONSOLE_SSH_USER=root -e CONSOLE_SSH_PASS="$CONSOLE_PW"
  wait_for "second wizard run" 60 log_has "ALREADY_ENABLED /srv/unifi-protect/config-overrides.json"
  [ "$(console 'wc -l < /tmp/systemctl.log' | tr -d ' ')" = "1" ]
}
