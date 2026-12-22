#!/bin/bash
# Install four actual disposable fixture apps and the in-process probe on an
# already booted, dedicated iPad simulator. Arrange overlapping windows using
# iPadOS Windowed Apps, then use 'run' to activate and capture each.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
NATIVE="${POKI_NATIVE_DIR:-$HERE/../../Poki/Native}"
UDID="${1:?supply a dedicated iPad simulator UDID}"
MODE="${2:-prepare}"
OUT="${POKI_CHECK_OUT:-$(mktemp -d)}"
mkdir -p "$OUT"
X="$(xcode-select -p)/Platforms/iPhoneSimulator.platform/Developer"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
case "$MODE" in
prepare|prepare-probe)
    WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
    PROBE="$WORK/InProcessCheck.app"; mkdir -p "$PROBE"
    xcrun --sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -isysroot "$SDK" -fobjc-arc -fmodules \
        -Wall -Werror -Wno-deprecated-declarations -I "$NATIVE" \
        "$HERE/main.m" "$NATIVE/InProcess.m" "$NATIVE/RecoveredNative.m" -framework UIKit -o "$PROBE/InProcessCheck"
    cp "$HERE/Info.plist" "$PROBE/Info.plist"
    /usr/libexec/PlistBuddy -c 'Add :UISupportedInterfaceOrientations array' "$PROBE/Info.plist"
    for o in Portrait LandscapeLeft LandscapeRight PortraitUpsideDown; do /usr/libexec/PlistBuddy -c "Add :UISupportedInterfaceOrientations: string UIInterfaceOrientation$o" "$PROBE/Info.plist"; done
    codesign -s - --force "$PROBE" >/dev/null 2>&1
    xcrun simctl install "$UDID" "$PROBE"
    [ "$MODE" != prepare-probe ] || exit 0
    xcrun --sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -isysroot "$SDK" -fobjc-arc -fmodules \
        -Wall -Werror -Wno-deprecated-declarations "$HERE/ipad-window-fixture.m" -framework UIKit -o "$WORK/Fixture"
    for marker in alpha bravo charlie delta; do
        APP="$WORK/$marker.app"; mkdir -p "$APP"
        cp "$WORK/Fixture" "$APP/Fixture"; cp "$PROBE/Info.plist" "$APP/Info.plist"
        /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.poki.window.$marker" "$APP/Info.plist"
        /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable Fixture" "$APP/Info.plist"
        /usr/libexec/PlistBuddy -c "Set :CFBundleName $marker" "$APP/Info.plist"
        /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $marker" "$APP/Info.plist"
        codesign -s - --force "$APP" >/dev/null 2>&1
        xcrun simctl install "$UDID" "$APP"
    done
    echo 'Installed probe and four fixture apps. Set Windowed Apps; arrange all four to overlap before running.'
    ;;
run)
    xcrun simctl io "$UDID" screenshot "$OUT/desktop-before.png"
    export SIMCTL_CHILD_POKI_SIMULATOR_DEVELOPER_DIR="$X"
    export SIMCTL_CHILD_DYLD_FRAMEWORK_PATH="$X/Library/Frameworks:$X/Library/PrivateFrameworks"
    export SIMCTL_CHILD_DYLD_LIBRARY_PATH="$X/usr/lib"
    DOCS="$(xcrun simctl get_app_container "$UDID" local.poki.inprocess-check data)/Documents"
    xcrun simctl terminate "$UDID" local.poki.inprocess-check >/dev/null 2>&1 || true
    rm -f "$DOCS/windows.json" "$DOCS/windows-progress.json"
    xcrun simctl launch "$UDID" local.poki.inprocess-check -mode ipad-windows -tag windows -delay 2 ${POKI_MARKER:+-marker "$POKI_MARKER"}
    for _ in $(seq 180); do [ -s "$DOCS/windows.json" ] && break; sleep 1; done
    cp "$DOCS"/windows*.json "$OUT/" 2>/dev/null || true
    for marker in ALPHA BRAVO CHARLIE DELTA; do [ ! -f "$DOCS/$marker.jpg" ] || cp "$DOCS/$marker.jpg" "$OUT/"; done
    xcrun simctl io "$UDID" screenshot "$OUT/desktop-after.png" || true
    [ -s "$OUT/windows.json" ] || { echo "probe did not finish; inspect $OUT/windows-progress.json"; exit 1; }
    python3 - "$OUT/windows.json" "${POKI_MARKER:-}" <<'PY2'
import json,sys
r=json.load(open(sys.argv[1]))
print(json.dumps(r,indent=2,ensure_ascii=False))
assert r['prepare']['ok'], 'no session'
assert len(r['windows'])==(1 if sys.argv[2] else 4), 'missing targets'
for w in r['windows']:
    assert not w['activation'] and not w['shotCode'] and not w['treeCode'], w
    assert w['front']['bundleId']=='local.poki.window.'+w['target'].lower(), w
    assert w['viewport'] not in ('{{inf, inf}, {0, 0}}',w['display']) and w['width']>0 and w['height']>0, w
    assert 'WINDOW '+w['target'] in w['labels'] and w['touchVerified'] and w['hitVerified'],w
print(f"Verified {len(r['windows'])} real window target(s), non-full-screen crops, tree markers, hit and click readback.")
PY2
    ;;
*) echo "Unknown mode: $MODE"; exit 2;;
esac
