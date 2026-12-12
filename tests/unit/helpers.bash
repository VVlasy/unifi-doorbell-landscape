# Shared helpers for the unit tests (bats).
bats_require_minimum_version 1.5.0
REPO_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/../.." && pwd)"
ADDON_DIR="${REPO_ROOT}/unifi_doorbell_landscape"
ROTATION_SRC="${ADDON_DIR}/rotation"
STUBS="${REPO_ROOT}/tests/unit/stubs"

# yaml_json FILE -> the YAML file as JSON on stdout (query it with jq).
yaml_json() {
  python3 -c 'import json, sys, yaml; print(json.dumps(yaml.safe_load(open(sys.argv[1]))))' "$1"
}

# refute CMD... - fail if CMD succeeds. (A bare `! cmd` never fails a bats
# test: bash's errexit ignores negated commands.)
refute() {
  if "$@"; then echo "expected to fail: $*"; return 1; fi
}
