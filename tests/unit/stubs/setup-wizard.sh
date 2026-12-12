#!/usr/bin/env bash
# Replaces setup-wizard.sh in run.sh tests. Logs go to stderr like the real
# wizard; stdout is whatever the test put in $WIZARD_STDOUT.
echo "[stub-wizard] CONSOLE_HOST=${CONSOLE_HOST} CONSOLE_SSH_USER=${CONSOLE_SSH_USER}" >&2
echo "called" > "$WIZARD_CALLED"
printf '%s' "${WIZARD_STDOUT:-}"
exit "${WIZARD_EXIT:-0}"
