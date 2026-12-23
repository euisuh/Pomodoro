#!/usr/bin/env bash
set -euo pipefail

git() {
  case "$2" in
    refs/tags/v1.0.0:pubspec.yaml) echo 'version: 1.0.0+10' ;;
    refs/tags/v1.0.1:pubspec.yaml) echo 'version: 1.0.1+11' ;;
    refs/tags/legacy:pubspec.yaml) echo "version: ${LEGACY_VERSION:-0.9.0}" ;;
    *) return 1 ;;
  esac
}

gh() {
  if [[ -n "${RELEASES_JSON:-}" ]]; then
    jq -r "$5" <<< "$RELEASES_JSON"
  else
    printf '%s\n' "$PUBLISHED_TAGS"
  fi
}

export -f git gh
export GITHUB_REPOSITORY=test/pomodoro
export PUBLISHED_TAGS='legacy'
check="$(dirname "$0")/check-android-version.sh"
[[ "$(bash "$check" v1.0.0)" == 10 ]]
export PUBLISHED_TAGS=$'legacy\nv1.0.1'
if bash "$check" v1.0.0; then
  echo 'An older release must fail after a newer version is published' >&2
  exit 1
fi

for invalid in v1.0.2 legacy-copy; do
  export PUBLISHED_TAGS="$invalid"
  if bash "$check" v1.0.0; then
    echo "An unreadable published tag must fail: $invalid" >&2
    exit 1
  fi
done

export PUBLISHED_TAGS=legacy LEGACY_VERSION=0.9.0+12
if bash "$check" v1.0.0; then
  echo 'A legacy tag with a different manifest must fail' >&2
  exit 1
fi


unset LEGACY_VERSION
export RELEASES_JSON='[
  {"tag_name":"legacy","draft":false,"assets":[{"name":"original.apk"}]},
  {"tag_name":"v1.0.2","draft":true,"assets":[{"name":"draft.apk"}]},
  {"tag_name":"web-only","draft":false,"assets":[{"name":"pomodoro-web.zip"}]}
]'
[[ "$(bash "$check" v1.0.0)" == 10 ]]
export RELEASES_JSON='[
  {"tag_name":"v1.0.1","draft":false,"assets":[{"name":"web.zip"},{"name":"renamed-android.APK"}]}
]'
if bash "$check" v1.0.0; then
  echo 'A renamed APK must count toward Android version ordering' >&2
  exit 1
fi
