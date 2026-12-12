# Minimal stand-in for the bashio library that run.sh uses in Home Assistant
# mode. Options come from $OPTIONS_FILE (same JSON the Supervisor writes);
# every bashio::addon.option call is appended to $BASHIO_CALLS so tests can
# check what would have been persisted through the Supervisor API.
bashio::config() {
  # Real bashio prints "null" for a missing/null key; run.sh relies on that.
  jq -r --arg k "$1" 'if has($k) and .[$k] != null then .[$k] else "null" end' "$OPTIONS_FILE"
}
bashio::addon.option() {
  if [ "$#" -eq 1 ]; then echo "delete $1" >> "$BASHIO_CALLS"
  else echo "set $1=$2" >> "$BASHIO_CALLS"; fi
  [ -z "${BASHIO_OPTION_FAIL:-}" ]
}
bashio::log.info()    { echo "[info] $*"; }
bashio::log.warning() { echo "[warning] $*"; }
