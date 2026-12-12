#!/usr/bin/env bats
# Consistency of the add-on definition: config.yaml, model folders,
# translations, CHANGELOG, Dockerfile and the shipped LD_PRELOAD shims.

load helpers

config() { yaml_json "${ADDON_DIR}/config.yaml"; }

model_dirs() { find "${ROTATION_SRC}/models" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort; }

@test "the model dropdown lists exactly 'auto' plus every models/ folder" {
  schema="$(config | jq -r .schema.model | sed -E 's/^list\((.*)\)$/\1/' | tr '|' '\n' | sort)"
  expected="$( (echo auto; model_dirs) | sort)"
  [ "$schema" = "$expected" ]
}

@test "every model folder has a shim and a complete model.env" {
  for id in $(model_dirs); do
    d="${ROTATION_SRC}/models/$id"
    [ -s "$d/rot90.so" ] || { echo "$id: rot90.so missing"; false; }
    # shellcheck disable=SC1091
    ( . "$d/model.env"
      [ -n "${MODEL_NAME:-}" ] && [ -n "${MODEL_MATCH:-}" ] && [ -n "${REQUIRED_SYMBOLS:-}" ] ) \
      || { echo "$id: model.env must set MODEL_NAME, MODEL_MATCH, REQUIRED_SYMBOLS"; false; }
  done
}

@test "shipped shims are 32-bit ARM shared objects exporting every REQUIRED_SYMBOLS hook" {
  for id in $(model_dirs); do
    so="${ROTATION_SRC}/models/$id/rot90.so"
    hdr="$(readelf -h "$so")"
    [[ "$hdr" == *"ELF32"* ]] && [[ "$hdr" == *"DYN (Shared object file)"* ]] && [[ "$hdr" == *"Machine:"*"ARM"* ]] \
      || { echo "$id: rot90.so is not an ARM32 shared object"; echo "$hdr"; false; }
    syms="$(readelf --dyn-syms -W "$so" | awk '$5=="GLOBAL" && $7!="UND" {print $8}')"
    REQUIRED_SYMBOLS="$( . "${ROTATION_SRC}/models/$id/model.env"; echo "$REQUIRED_SYMBOLS")"
    for s in $REQUIRED_SYMBOLS; do
      grep -qx "$s" <<<"$syms" || { echo "$id: rot90.so does not export $s"; false; }
    done
  done
}

@test "the hook names in model.env match the functions defined in rot90.c" {
  for id in $(model_dirs); do
    c="${ROTATION_SRC}/models/$id/rot90.c"
    [ -f "$c" ] || continue
    REQUIRED_SYMBOLS="$( . "${ROTATION_SRC}/models/$id/model.env"; echo "$REQUIRED_SYMBOLS")"
    for s in $REQUIRED_SYMBOLS; do
      grep -qE "^int ${s}\(" "$c" || { echo "$id: $s not defined in rot90.c"; false; }
    done
  done
}

@test "every option has a schema entry" {
  extra="$(config | jq -r '(.options | keys) - (.schema | keys) | .[]')"
  [ -z "$extra" ] || { echo "options without schema: $extra"; false; }
}

@test "every schema option has a name and description in translations/en.yaml" {
  tr_json="$(yaml_json "${ADDON_DIR}/translations/en.yaml")"
  for k in $(config | jq -r '.schema | keys[]'); do
    jq -e --arg k "$k" '.configuration[$k].name and .configuration[$k].description' <<<"$tr_json" >/dev/null \
      || { echo "translation missing for '$k'"; false; }
  done
}

@test "the console password is optional, so the wizard can delete it after use" {
  [ "$(config | jq -r '.schema.console_ssh_password')" = "password?" ]
  [ "$(config | jq -r '.options | has("console_ssh_password")')" = "false" ]
}

@test "CHANGELOG.md starts with the section for the current version" {
  version="$(config | jq -r .version)"
  first="$(tr -d '\r' < "${ADDON_DIR}/CHANGELOG.md" | grep -m1 '^## ')"
  [ "$first" = "## $version" ]
}

@test "the Dockerfile makes every rotation script executable (git stores them as 0644)" {
  for f in "${ROTATION_SRC}"/*.sh; do
    grep -q "/opt/rotation/$(basename "$f")" "${ADDON_DIR}/Dockerfile" \
      || { echo "$(basename "$f") is not chmod'ed in the Dockerfile"; false; }
  done
  grep -q 'chmod a+x /run.sh' "${ADDON_DIR}/Dockerfile"
}
