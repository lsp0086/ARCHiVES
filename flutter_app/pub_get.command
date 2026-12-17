#!/bin/bash
# ARCHiVES (Flutter) — synchronise les dépendances, le plus vite possible.
# Double-clic dans le Finder ou : ./pub_get.command
#
#   ./pub_get.command               miroir CFUG d'abord (rapide en Chine), hors ligne si possible
#   PUB_OFFICIAL=1 ./pub_get.command    pub.dev d'abord (VPN)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

find_flutter() {
  if [ -n "${FLUTTER_BIN:-}" ] && [ -x "$FLUTTER_BIN" ]; then echo "$FLUTTER_BIN"; return 0; fi
  if command -v flutter >/dev/null 2>&1; then command -v flutter; return 0; fi
  for c in \
    "$ROOT/../flutter_3.38.6/bin/flutter" \
    "$HOME/liuyang/flutter_3.38.6/bin/flutter" \
    "$HOME/flutter/bin/flutter" \
    "$HOME/development/flutter/bin/flutter" \
    /opt/homebrew/bin/flutter \
    /usr/local/bin/flutter; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}

FLUTTER="$(find_flutter)" || { echo "❌ flutter introuvable (définir FLUTTER_BIN)" >&2; exit 1; }
export FLUTTER
export FLUTTER_ALREADY_LOCKED="${FLUTTER_ALREADY_LOCKED:-true}"

# shellcheck source=tool/pub_get_fast.sh
source "$ROOT/tool/pub_get_fast.sh"
fast_pub_get
