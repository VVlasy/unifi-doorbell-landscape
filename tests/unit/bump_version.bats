#!/usr/bin/env bats
# scripts/bump-version.sh: the release workflow's version bump.

load helpers

setup() {
  WORK="${BATS_TEST_TMPDIR}/addon"
  mkdir -p "$WORK"
  cp "${ADDON_DIR}/config.yaml" "${ADDON_DIR}/CHANGELOG.md" "$WORK/"
  BUMP="${REPO_ROOT}/scripts/bump-version.sh"
}

@test "raises the patch version of the real config.yaml and changes nothing else" {
  old="$(yaml_json "$WORK/config.yaml" | jq -r .version)"
  run "$BUMP" "$WORK" "Dependency updates."
  [ "$status" -eq 0 ]
  IFS=. read -r ma mi pa <<<"$old"
  [ "$output" = "${ma}.${mi}.$((pa + 1))" ]
  [ "$(yaml_json "$WORK/config.yaml" | jq -r .version)" = "$output" ]
  # Everything but the version line is byte-identical.
  diff <(grep -v '^version:' "${ADDON_DIR}/config.yaml") <(grep -v '^version:' "$WORK/config.yaml")
}

@test "adds the new section above the previous release in CHANGELOG.md" {
  old="$(yaml_json "$WORK/config.yaml" | jq -r .version)"
  run "$BUMP" "$WORK" "Dependency updates."
  new="$output"
  run bash -c "tr -d '\r' < '$WORK/CHANGELOG.md' | grep '^## '"
  [ "${lines[0]}" = "## $new" ]
  [ "${lines[1]}" = "## $old" ]
  tr -d '\r' < "$WORK/CHANGELOG.md" | grep -qx -- "- Dependency updates."
  [ "$(head -1 "$WORK/CHANGELOG.md" | tr -d '\r')" = "# Changelog" ]
  # The previous content is kept intact below the new entry (awk may add a
  # missing final newline, hence sed '$a\').
  diff <(tr -d '\r' < "$WORK/CHANGELOG.md" | grep -v -e "^## $new\$" -e '^- Dependency updates\.$' | cat -s | sed '$a\') \
       <(tr -d '\r' < "${ADDON_DIR}/CHANGELOG.md" | cat -s | sed '$a\')
}

@test "keeps the file's line endings (CRLF and LF)" {
  printf '# Changelog\r\n\r\n## 1.0.0\r\n\r\n- old\r\n' > "$WORK/CHANGELOG.md"
  printf 'version: 1.0.0\nname: x\n' > "$WORK/config.yaml"
  run "$BUMP" "$WORK" "n"
  [ "$status" -eq 0 ]
  # every CHANGELOG line still ends in CR, config.yaml has none
  [ "$(grep -vc $'\r$' "$WORK/CHANGELOG.md")" = "0" ]
  refute grep -q $'\r' "$WORK/config.yaml"
  grep -qx $'## 1.0.1\r' "$WORK/CHANGELOG.md"
}

@test "rolls over multi-digit patch numbers" {
  printf 'version: 2.0.9\nname: x\n' > "$WORK/config.yaml"
  printf '# Changelog\n\n## 2.0.9\n\n- old\n' > "$WORK/CHANGELOG.md"
  run "$BUMP" "$WORK" "n"
  [ "$output" = "2.0.10" ]
  grep -qx 'version: 2.0.10' "$WORK/config.yaml"
}

@test "accepts a quoted version" {
  printf 'version: "1.2.3"\nname: x\n' > "$WORK/config.yaml"
  run "$BUMP" "$WORK" "n"
  [ "$status" -eq 0 ]
  [ "$output" = "1.2.4" ]
}

@test "notes with sed/awk metacharacters are written literally" {
  note='Bump base from 3.23-2026.05.0 to 3.23-2026.06.1 & co \1 /x/ $(id)'
  run "$BUMP" "$WORK" "$note"
  [ "$status" -eq 0 ]
  tr -d '\r' < "$WORK/CHANGELOG.md" | grep -qxF -- "- $note"
}

@test "refuses a non-semver version and leaves the files untouched" {
  printf 'version: 1.4\nname: x\n' > "$WORK/config.yaml"
  cp "$WORK/CHANGELOG.md" "$WORK/CHANGELOG.before"
  run "$BUMP" "$WORK" "n"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not MAJOR.MINOR.PATCH"* ]]
  grep -qx 'version: 1.4' "$WORK/config.yaml"
  cmp "$WORK/CHANGELOG.md" "$WORK/CHANGELOG.before"
}

@test "refuses when there is no version line" {
  printf 'name: x\n' > "$WORK/config.yaml"
  run "$BUMP" "$WORK" "n"
  [ "$status" -eq 1 ]
}

@test "requires a note" {
  run "$BUMP" "$WORK"
  [ "$status" -ne 0 ]
  cmp "$WORK/config.yaml" "${ADDON_DIR}/config.yaml"
}
