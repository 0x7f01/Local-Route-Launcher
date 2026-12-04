#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
require_macos
APP_UNDER_TEST="${1:-$APP_PATH}"
if [[ $# -eq 0 ]]; then
  bash scripts/build.sh
fi
FIXTURE_DIR="$(mktemp -d "$BUILD_DIR/app-launch.XXXXXX")"
trap 'rm -rf "$FIXTURE_DIR"' EXIT
TEST_APP="$FIXTURE_DIR/Local Route Launcher.app"
ditto "$APP_UNDER_TEST" "$TEST_APP"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.route.launch-test.$(uuidgen)" "$TEST_APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$TEST_APP"
swiftc "${SWIFT_FLAGS[@]}" -parse-as-library Tests/AppLaunchTests.swift \
  -framework AppKit -framework ApplicationServices -o "$BUILD_DIR/app-launch-tests"
"$BUILD_DIR/app-launch-tests" "$TEST_APP"
swiftc "${SWIFT_FLAGS[@]}" -D RENDER_PREVIEWS -parse-as-library \
  "${APP_SOURCES[@]}" Tests/DockLifecycleTests.swift \
  -framework SwiftUI -framework AppKit -o "$BUILD_DIR/dock-lifecycle-tests"
"$BUILD_DIR/dock-lifecycle-tests"
swiftc "${SWIFT_FLAGS[@]}" -parse-as-library Sources/BrandMark.swift Tests/MenuBarIconTests.swift \
  -framework SwiftUI -framework AppKit -o "$BUILD_DIR/menu-icon-tests"
"$BUILD_DIR/menu-icon-tests"
