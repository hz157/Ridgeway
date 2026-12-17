#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/dist/Ridgeway.app"

if [[ ! -d "$APP" ]]; then
  "$ROOT/scripts/build-app.sh"
fi

open "$APP" --args --demo
