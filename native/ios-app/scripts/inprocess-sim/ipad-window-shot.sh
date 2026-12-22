#!/bin/bash
# Deterministic regression harness against this checkout or an older native source directory.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
NATIVE="${2:-$HERE/../../Poki/Native}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -isysroot "$SDK" \
  -fobjc-arc -fmodules -Wall -Werror -Wno-deprecated-declarations -I "$NATIVE" \
  "$HERE/ipad-window-shot.m" "$NATIVE/InProcess.m" "$NATIVE/RecoveredNative.m" \
  -framework UIKit -o "$WORK/ipad-window-shot"
SIMCTL_CHILD_SIMULATOR_MODEL_IDENTIFIER=iPad13,5 xcrun simctl spawn "${1:?supply a booted iPad simulator UDID}" "$WORK/ipad-window-shot" "${POKI_CHECK_OUT:-$WORK}"
