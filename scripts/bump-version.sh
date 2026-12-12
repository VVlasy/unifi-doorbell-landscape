#!/usr/bin/env bash
# bump-version.sh ADDON_DIR NOTE
#
# Raises the patch version in ADDON_DIR/config.yaml (X.Y.Z -> X.Y.Z+1) and
# adds a "## X.Y.Z+1" section with NOTE at the top of ADDON_DIR/CHANGELOG.md.
# Prints the new version. Used by .github/workflows/release.yaml; the Home
# Assistant Supervisor only offers an update when config.yaml's version
# changes, so every automated release goes through here.
set -euo pipefail

dir="${1:?usage: bump-version.sh ADDON_DIR NOTE}"
note="${2:?usage: bump-version.sh ADDON_DIR NOTE}"
config="${dir}/config.yaml"
changelog="${dir}/CHANGELOG.md"

current="$(sed -nE 's/^version:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' "$config")"
if [ "$(printf '%s\n' "$current" | grep -c .)" != "1" ]; then
  echo "bump-version: expected exactly one top-level 'version:' in $config" >&2
  exit 1
fi
if ! [[ "$current" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "bump-version: version '$current' is not MAJOR.MINOR.PATCH" >&2
  exit 1
fi
new="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"

# Keep each file's line endings (CHANGELOG.md is CRLF in this repo).
eol_of() { if head -n1 "$1" | grep -q $'\r$'; then printf '\r'; fi; }

# Values travel through ENVIRON, so '&', '/' or backslashes in NOTE are
# written literally (no sed/awk escape processing).
NEW="$new" EOL="$(eol_of "$config")" awk '
  !done && /^version:/ { print "version: " ENVIRON["NEW"] ENVIRON["EOL"]; done = 1; next }
  { print }
' "$config" > "${config}.tmp"
mv "${config}.tmp" "$config"

NEW="$new" NOTE="$note" EOL="$(eol_of "$changelog")" awk '
  function entry(  e) {
    e = ENVIRON["EOL"]
    print "## " ENVIRON["NEW"] e; print e; print "- " ENVIRON["NOTE"] e; print e
  }
  !done && /^## / { entry(); done = 1 }
  { print }
  END { if (!done) entry() }
' "$changelog" > "${changelog}.tmp"
mv "${changelog}.tmp" "$changelog"

echo "$new"
