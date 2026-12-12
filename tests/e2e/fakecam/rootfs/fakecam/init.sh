#!/bin/sh
# PID 1 of the fake doorbell: SSH server for user ubnt (uid 0, password from
# $CAMERA_PASSWORD), board info from $FAKECAM_BOARD, and a supervisor that
# respawns ubnt_streamer / ubnt_ispserver like the camera firmware does.
set -eu
: "${CAMERA_PASSWORD:?}"
: "${FAKECAM_BOARD:=UVC G6O}"
: "${FAKECAM_FIRMWARE:=stock}"

printf 'board.name=%s\nboard.sysid=0xa5f1\nboard.shortname=fakecam\n' "$FAKECAM_BOARD" > /etc/board.info
echo "v4.99.0-fakecam" > /usr/lib/version

if [ "$FAKECAM_FIRMWARE" = "renamed" ]; then
  cp /fakecam/ubnt_streamer_renamed /bin/ubnt_streamer
else
  cp /fakecam/ubnt_streamer_stock /bin/ubnt_streamer
fi

mkdir -p /etc/persistent
cp /fakecam/ubnt_isp.conf /etc/persistent/ubnt_isp.conf
echo "ubnt:${CAMERA_PASSWORD}" | chpasswd >/dev/null 2>&1

# set +e: a daemon killed by SIGTERM exits non-zero; the loop must survive it.
( set +e; while :; do /bin/ubnt_streamer; sleep 0.3; done ) &
( set +e; while :; do /bin/ubnt_ispserver; sleep 0.3; done ) &

mkdir -p /etc/dropbear
exec dropbear -F -E -R -p 22
