#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="Ridgeway"
EXECUTABLE_NAME="SoftEtherMac"
APP="$ROOT/dist/$APP_NAME.app"
CONFIG="${CONFIG:-release}"

# SwiftUI property-wrapper macros (SwiftUIMacros) ship with Xcode. The Command Line
# Tools installation on this machine does not include that plugin, but the macOS 26.5
# SDK still declares @State as a property wrapper, so prefer it when Xcode is absent.
if [[ -n "${SDKROOT:-}" ]]; then
  SDK="$SDKROOT"
elif [[ -d /Applications/Xcode.app || "$(xcode-select -p 2>/dev/null || true)" == *Xcode.app* ]]; then
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
elif [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then
  SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
else
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
  echo "warning: full Xcode was not found; building against $SDK may fail because SwiftUIMacros is unavailable." >&2
fi

export SDKROOT="$SDK"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ROOT/.build-cache/module}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-$ROOT/.build-cache/module}"
export TMPDIR="${SOFTETHER_TMPDIR:-$ROOT/.build-cache/tmp}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$TMPDIR"

echo "==> Building $APP_NAME ($CONFIG) with SDK $SDK"
swift build -c "$CONFIG" --disable-sandbox
BIN_DIR="$(swift build -c "$CONFIG" --disable-sandbox --show-bin-path)"
BIN="$BIN_DIR/$EXECUTABLE_NAME"

if [[ ! -x "$BIN" ]]; then
  echo "error: executable not found at $BIN" >&2
  exit 1
fi

echo "==> Assembling app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXECUTABLE_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/../LICENSE" "$APP/Contents/Resources/LICENSE"
cp "$ROOT/../NOTICE" "$APP/Contents/Resources/NOTICE"
if [[ -d "$ROOT/Resources/backend" ]]; then
  mkdir -p "$APP/Contents/Resources/backend"
  cp -R "$ROOT/Resources/backend/." "$APP/Contents/Resources/backend/"
  chmod +x "$APP/Contents/Resources/backend/secon" 2>/dev/null || true
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ "${CODESIGN:-1}" == "1" ]]; then
  echo "==> Ad-hoc signing"
  /usr/bin/codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || {
    echo "warning: ad-hoc codesign failed; the app may still run locally." >&2
  }
fi

touch "$APP"
echo "==> Built $APP"
echo "    open \"$APP\""
