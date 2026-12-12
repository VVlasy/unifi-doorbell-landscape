# Helpers for the end-to-end tests: the real add-on image talks SSH to a fake
# doorbell (and, for the wizard, a fake UniFi console) on a private Docker
# network.
bats_require_minimum_version 1.5.0
REPO_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"
MODEL=uvc_g6o_doorbell_lite
CAM_PW="Rec0very-Code-e2e"
CONSOLE_PW="console-pw-e2e"
INTERVAL=2

names() {
  CAM="udl-cam-${BATS_TEST_NUMBER}-$$"
  ADDON="udl-addon-${BATS_TEST_NUMBER}-$$"
  CONSOLE="udl-console-${BATS_TEST_NUMBER}-$$"
}

start_cam() {  # [docker run args...]
  docker run -d --name "$CAM" --network "$E2E_NET" --privileged \
    -e CAMERA_PASSWORD="$CAM_PW" "$@" "$E2E_FAKECAM_IMAGE" >/dev/null
  wait_for "camera SSH up" 30 cam 'netstat -ltn | grep -q ":22 "'
  wait_for "stock streamer running" 30 cam 'grep -q "enc=1 ipc=1" /tmp/ubnt_streamer.state'
}

start_console() {
  docker run -d --name "$CONSOLE" --network "$E2E_NET" \
    -e CONSOLE_PASSWORD="$CONSOLE_PW" "$E2E_FAKECONSOLE_IMAGE" >/dev/null
  wait_for "console SSH up" 30 console 'netstat -ltn | grep -q ":22 "'
}

# start_addon [-e VAR=value ...] - the add-on image in standalone mode, with
# the model's shim rebuilt for this CPU in place of the ARM build.
start_addon() {
  docker rm -f "$ADDON" >/dev/null 2>&1 || true
  docker run -d --name "$ADDON" --network "$E2E_NET" \
    -v "${E2E_SHIM}:/opt/rotation/models/${MODEL}/rot90.so:ro" \
    -e CAMERA_IP="$CAM" -e CAMERA_SSH_PASS="$CAM_PW" \
    -e ROTATION_CHECK_INTERVAL="$INTERVAL" "$@" "$E2E_ADDON_IMAGE" >/dev/null
}

cam()     { docker exec "$CAM" sh -c "$*"; }
console() { docker exec "$CONSOLE" sh -c "$*"; }
addon_log() { docker logs "$ADDON" 2>&1; }

# wait_for DESCRIPTION SECONDS COMMAND... - poll every 0.5 s
wait_for() {
  local desc="$1" secs="$2"; shift 2
  local end=$((SECONDS + secs))
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$end" ]; then
      echo "timed out after ${secs}s waiting for: $desc"
      return 1
    fi
    sleep 0.5
  done
}

log_has() { addon_log | grep -qF -- "$1"; }
count_lines() { cam "cat $1 2>/dev/null | wc -l" | tr -d ' '; }

landscape() {  # streamer really sees hallwayMode = $1 through the shim
  cam "grep -qx 'enc=$1 ipc=$1' /tmp/ubnt_streamer.state"
}

isp_is() {  # flip mirror
  cam "grep -q '\"flip\": $1' /etc/persistent/ubnt_isp.conf && grep -q '\"mirror\": $2' /etc/persistent/ubnt_isp.conf"
}

dump_on_failure() {
  echo "----- add-on log -----"; addon_log 2>/dev/null | tail -60 || true
  echo "----- camera state -----"
  cam 'cat /tmp/ubnt_streamer.state; ls -la /etc/persistent /etc/persistent/realbin; grep ubnt_streamer /proc/mounts' 2>/dev/null || true
}

# refute CMD... - fail if CMD succeeds. (A bare `! cmd` never fails a bats
# test: bash's errexit ignores negated commands.)
refute() {
  if "$@"; then echo "expected to fail: $*"; return 1; fi
}
