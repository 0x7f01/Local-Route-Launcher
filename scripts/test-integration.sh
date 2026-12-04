#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
require_macos
FIXTURE_ROOT="$(mktemp -d "$PWD/build/fixture.XXXXXX")"
STATE="$(mktemp -d "${TMPDIR:-/tmp}/local-route-fixture-state.XXXXXX")"
trap 'rm -rf "$FIXTURE_ROOT" "$STATE"' EXIT
FIXTURE="$FIXTURE_ROOT/ChatGPT Fixture.app"
KIRO="$FIXTURE_ROOT/KiroCrew Fixture.app"
mkdir -p "$FIXTURE/Contents/MacOS" "$KIRO/Contents/MacOS"
swiftc "${SWIFT_FLAGS[@]}" Tests/LaunchFixture.swift Tests/KiroCrewFixture.swift \
  -o "$FIXTURE/Contents/MacOS/LaunchFixture"
cp "$FIXTURE/Contents/MacOS/LaunchFixture" "$KIRO/Contents/MacOS/LaunchFixture"
python3 - "$FIXTURE" "$KIRO" "$STATE" <<'PY'
import pathlib, plistlib, sys
for bundle, name, identifier in [(sys.argv[1], 'ChatGPT', 'local.chatgpt-proxy-launcher.fixture'),
                                 (sys.argv[2], 'KiroCrew', 'local.kirocrew-route-launcher.fixture')]:
    with (pathlib.Path(bundle) / 'Contents/Info.plist').open('wb') as stream:
        plistlib.dump({'CFBundleIdentifier':identifier, 'CFBundleName':name,
            'CFBundleExecutable':'LaunchFixture', 'CFBundlePackageType':'APPL',
            'FixtureDirectory':sys.argv[3],
            'CFBundleShortVersionString':'0.0.0-test','ChromiumBaseVersion':'test-fixture'}, stream)
PY
BACKEND="$KIRO/Contents/Resources/backend-dist"
KAS="$BACKEND/kas/0.66.117-node22.23.4"
GATEWAY_ARCH="$MACOS_ARCH"
if [[ "$GATEWAY_ARCH" == x86_64 ]]; then GATEWAY_ARCH=x64; fi
GATEWAY="$BACKEND/kirocrew-backend-$GATEWAY_ARCH/bin/python3.12"
NODE="$KAS/node/node-v22.23.4-darwin-arm64/bin/node"
KAS_SCRIPT="$KAS/bundle/node_modules/@kiro/agent/dist/server/acp-server.js"
mkdir -p "$(dirname "$GATEWAY")" "$(dirname "$NODE")" "$(dirname "$KAS_SCRIPT")"
cp "$KIRO/Contents/MacOS/LaunchFixture" "$GATEWAY"
cp "$KIRO/Contents/MacOS/LaunchFixture" "$NODE"
touch "$KAS_SCRIPT"
codesign --force --sign - --timestamp=none "$FIXTURE"
codesign --force --sign - --timestamp=none "$KIRO"
swiftc "${SWIFT_FLAGS[@]}" -D TEST_FIXTURE -parse-as-library \
  Sources/Localization.swift Sources/AdditionalTranslations.swift Sources/ProxyCore.swift Sources/ReleaseUpdate.swift Sources/RemoteProxy.swift Sources/LauncherModel.swift \
  Tests/LaunchIntegration.swift Tests/KiroCrewFixture.swift -framework SwiftUI -framework AppKit -o "$BUILD_DIR/launch-integration"
"$BUILD_DIR/launch-integration" "$FIXTURE" "$KIRO"
