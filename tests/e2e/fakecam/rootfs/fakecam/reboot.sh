#!/bin/sh
# Simulates a camera reboot as far as the hook is concerned: the bind mount
# disappears, cfgmtd wipes unknown files from /etc/persistent and the ISP
# config is back at stock values; both daemons restart.
while grep -q ' /bin/ubnt_streamer ' /proc/mounts; do umount /bin/ubnt_streamer; done
for f in /etc/persistent/* /etc/persistent/.[!.]*; do
  [ -e "$f" ] || continue
  [ "$(basename "$f")" = "ubnt_isp.conf" ] || rm -rf "$f"
done
cp /fakecam/ubnt_isp.conf /etc/persistent/ubnt_isp.conf
rm -f /tmp/ubnt_streamer.state
kill $(pidof ubnt_streamer) $(pidof ubnt_ispserver) 2>/dev/null || true
echo REBOOTED
