#!/usr/bin/env bash
set -euo pipefail

version_code() {
  local tag="$1" version
  version=$(git show "refs/tags/$tag:pubspec.yaml" 2>/dev/null | sed -n 's/^version: //p') || return 1
  if [[ "$version" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([1-9][0-9]{0,9})$ &&
        "v${BASH_REMATCH[1]}" == "$tag" ]] &&
      (( BASH_REMATCH[2] <= 2100000000 )); then
    echo "${BASH_REMATCH[2]}"
  else
    echo "$tag must match pubspec.yaml version MAJOR.MINOR.PATCH+CODE" >&2
    return 1
  fi
}

code=$(version_code "$1")
published=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" \
  --jq '.[] | select(.draft == false and any(.assets[]; .name | ascii_downcase | endswith(".apk"))) | .tag_name')
while IFS= read -r previous; do
  [[ -n "$previous" ]] || continue
  # The legacy exception requires both its exact tag and unversioned manifest.
  if [[ "$previous" == legacy ]] &&
    legacy_version=$(git show refs/tags/legacy:pubspec.yaml 2>/dev/null | sed -n 's/^version: //p') &&
    [[ "$legacy_version" == 0.9.0 ]]; then
    continue
  fi
  if ! previous_code=$(version_code "$previous"); then
    echo "::error::Cannot verify version code for published release: $previous" >&2
    exit 1
  fi
  if (( code <= previous_code )); then
    echo "Android version code $code must exceed $previous_code from $previous" >&2
    exit 1
  fi
done <<< "$published"
printf "%s\n" "$code"
