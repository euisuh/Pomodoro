#!/usr/bin/env bash
set -euo pipefail

git() {
  case "$2" in
    refs/tags/v1.0.0:pubspec.yaml) echo 'version: 1.0.0+10' ;;
    refs/tags/v1.0.1:pubspec.yaml) echo 'version: 1.0.1+11' ;;
    refs/tags/legacy:pubspec.yaml) echo 'version: 0.9.0' ;;
    *) return 1 ;;
  esac
}

gh() {
  printf '%s\n' "$PUBLISHED_TAGS"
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
