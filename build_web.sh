#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

fvm flutter build web --pwa-strategy=none
"$SCRIPT_DIR/cache_bust/cache_bust.sh"
