#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
PDCA_HARMONY_OUT="$dir" node tests/archive.cjs
(
  cd apps/android
  PDCA_BRIDGE="$dir" "${GRADLE_BIN:-./gradlew}" :app:testDebugUnitTest "$@"
)
PDCA_ANDROID_IN="$dir" node tests/archive.cjs
