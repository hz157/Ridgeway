#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ROOT/.build-cache/module}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-$ROOT/.build-cache/module}"
export TMPDIR="${SOFTETHER_TMPDIR:-$ROOT/.build-cache/tmp}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$TMPDIR"

# The executable target imports SwiftUI. When only Command Line Tools are installed,
# use the SDK whose State property wrapper does not require the (missing) Xcode macro
# plugin. Full Xcode builds can use the default SDK.
if [[ -z "${SDKROOT:-}" ]]; then
  if [[ -d /Applications/Xcode.app || "$(xcode-select -p 2>/dev/null || true)" == *Xcode.app* ]]; then
    export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
  elif [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  fi
fi

PLUGIN_PATH="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [[ -d "$PLUGIN_PATH" ]]; then
  swift test --disable-sandbox \
    -Xswiftc -plugin-path -Xswiftc "$PLUGIN_PATH"
else
  swift test --disable-sandbox
fi
