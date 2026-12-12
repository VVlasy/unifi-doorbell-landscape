#!/bin/sh
# PID 1 of the fake UniFi console: SSH for root with $CONSOLE_PASSWORD.
# Protect backups are placed by the tests (docker exec).
set -eu
: "${CONSOLE_PASSWORD:?}"
echo "root:${CONSOLE_PASSWORD}" | chpasswd >/dev/null 2>&1
mkdir -p /srv/unifi-protect/backups /etc/dropbear
exec dropbear -F -E -R -p 22
