#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/dist/Ridgeway.app"
EXEC="$APP/Contents/MacOS/SoftEtherMac"
OUT="$ROOT/docs/images"

if [[ ! -x "$EXEC" ]]; then
  "$ROOT/scripts/build-app.sh"
fi

mkdir -p "$OUT"

capture() {
  local locale="$1"
  local name="$2"
  shift 2
  local dir="$OUT/$locale"
  local path="$dir/$name.png"
  mkdir -p "$dir"
  rm -f "$path"
  "$EXEC" \
    --demo \
    --demo-language="$locale" \
    --demo-appearance=light \
    --snapshot \
    --snapshot-delay=2.5 \
    --snapshot-path="$path" \
    "$@"
  if [[ ! -s "$path" ]]; then
    echo "error: snapshot missing: $path" >&2
    exit 1
  fi
  echo "Captured $path"
}

for locale in en zh-Hans; do
  capture "$locale" main
  capture "$locale" editor --demo-editor
  capture "$locale" password --demo-password
  capture "$locale" export --demo-export
  capture "$locale" settings --demo-settings
  capture "$locale" welcome --demo-welcome
done
