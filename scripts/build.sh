#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
require_macos

# Only this generated output is replaced; never package an old bundle with stale resources.
python3 - "$APP_PATH" <<'PY'
from pathlib import Path
import shutil,sys
app = Path(sys.argv[1])
if app.is_symlink():
    raise SystemExit('Refusing to build through a symlink')
if app.exists():
    shutil.rmtree(app)
(app / 'Contents/MacOS').mkdir(parents=True)
(app / 'Contents/Resources').mkdir()
PY
swiftc "${SWIFT_FLAGS[@]}" -O -parse-as-library -module-name LocalRouteLauncher \
  "${APP_SOURCES[@]}" -framework SwiftUI -framework AppKit \
  -o "$APP_PATH/Contents/MacOS/LocalRouteLauncher"
python3 - "$APP_PATH" "$PROJECT_VERSION" <<'PY'
from pathlib import Path
import plistlib,sys
app, version = Path(sys.argv[1]), sys.argv[2]
info = plistlib.loads(Path('Resources/Info.plist').read_bytes())
info.update(CFBundleShortVersionString=version, CFBundleVersion=version)
(app / 'Contents/Info.plist').write_bytes(plistlib.dumps(info, sort_keys=False))
PY
cp Resources/gost-deploy.sh Resources/Credits.html LICENSE THIRD_PARTY_NOTICES.md "$APP_PATH/Contents/Resources/"
ICON_FILE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$APP_PATH/Contents/Info.plist")"
if [[ -n "${PREBUILT_ICON_PATH:-}" ]]; then
  # CI renders this architecture-independent artwork once on its GPU-capable
  # Apple Silicon job, then shares that same artifact with both native builds.
  test -f "$PREBUILT_ICON_PATH"
  cp "$PREBUILT_ICON_PATH" "$APP_PATH/Contents/Resources/$ICON_FILE"
else
  bash scripts/build-icon.sh "$APP_PATH/Contents/Resources/$ICON_FILE"
fi
strip -S "$APP_PATH/Contents/MacOS/LocalRouteLauncher"
codesign --force --sign - --timestamp=none "$APP_PATH"
codesign --verify --deep --strict "$APP_PATH"
python3 scripts/privacy-check.py --bundle "$APP_PATH"
test "$(lipo -archs "$APP_PATH/Contents/MacOS/LocalRouteLauncher")" = "$MACOS_ARCH"
echo "Built Local Route Launcher $PROJECT_VERSION ($MACOS_ARCH)."
