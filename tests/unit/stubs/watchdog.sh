#!/usr/bin/env bash
# Replaces camera-rotation-watchdog.sh in run.sh tests: records the
# environment run.sh hands over, then exits.
{
  for v in ROTATION_FIX_ENABLED CAMERA_IP CAMERA_SSH_PASS CAMERA_MODEL ROTATION \
           ROTATION_CHECK_INTERVAL HALLWAY_VALUE ISP_FLIP ISP_MIRROR \
           CONSOLE_HOST CONSOLE_SSH_USER CONSOLE_SSH_PASS; do
    echo "$v=${!v-<unset>}"
  done
} > "$WATCHDOG_ENV"
echo "[stub-watchdog] started"
