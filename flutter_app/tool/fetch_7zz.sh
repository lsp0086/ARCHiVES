#!/usr/bin/env bash
# Télécharge 7-Zip officiel (https://github.com/ip7z/7zip) pour l'embarquer.
#
#   ./tool/fetch_7zz.sh                # plateforme courante
#   ./tool/fetch_7zz.sh macos linux    # plusieurs cibles
#   ./tool/fetch_7zz.sh all            # macOS + Linux x64/arm64 + Windows
#   SEVENZIP_VERSION=26.06 ./tool/fetch_7zz.sh
#
# Résultat :
#   third_party/7zz                 macOS universal (arm64 + x86_64, assemblé avec lipo)
#   third_party/linux-x64/7zz       Linux x86_64
#   third_party/linux-arm64/7zz     Linux arm64
#   third_party/windows/7za.exe     Windows (paquet « extra », 7za autonome)
#
# GitHub est souvent lent : les miroirs sont essayés dans l'ordre, le premier qui
# répond correctement gagne. Licence : 7-Zip est LGPL (+ restriction unRAR),
# voir third_party/7zz-License.txt.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/third_party"
VER="${SEVENZIP_VERSION:-26.06}"
TAG="${VER//./}" # 26.06 -> 2606
BASE="https://github.com/ip7z/7zip/releases/download/$VER"

MIRRORS=(
  ""
  "https://gh-proxy.com/"
  "https://ghproxy.net/"
  "https://ghfast.top/"
)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fetch() { # fetch <fichier> -> chemin local
  local name="$1" out="$TMP/$1"
  [ -s "$out" ] && { echo "$out"; return 0; }
  for m in "${MIRRORS[@]}"; do
    local url="${m}${BASE}/${name}"
    if curl -fsSL --connect-timeout 15 --max-time 600 --retry 1 -o "$out.part" "$url"; then
      mv "$out.part" "$out"
      echo "$out"
      return 0
    fi
    rm -f "$out.part"
    echo "  … échec via ${m:-github}" >&2
  done
  echo "✗ impossible de télécharger $name" >&2
  return 1
}

untar() { # untar <fichier> <dest>
  mkdir -p "$2"
  tar -xJf "$1" -C "$2"
}

need() { command -v "$1" >/dev/null || { echo "✗ $1 requis" >&2; exit 1; }; }

do_macos() {
  need lipo
  echo "→ macOS (universal)"
  local arm x64
  arm="$(fetch "7z${TAG}-mac.tar.xz")"
  x64="$(fetch "7z${TAG}-mac-x64.tar.xz")"
  rm -rf "$TMP/mac-arm" "$TMP/mac-x64"
  untar "$arm" "$TMP/mac-arm"
  untar "$x64" "$TMP/mac-x64"
  mkdir -p "$OUT"
  lipo -create "$TMP/mac-arm/7zz" "$TMP/mac-x64/7zz" -output "$OUT/7zz"
  chmod 755 "$OUT/7zz"
  cp "$TMP/mac-arm/License.txt" "$OUT/7zz-License.txt"
  echo "  ✓ third_party/7zz ($(du -h "$OUT/7zz" | cut -f1 | tr -d ' '), $(lipo -archs "$OUT/7zz"))"
}

do_linux() {
  echo "→ Linux x64 + arm64"
  mkdir -p "$OUT/linux-x64" "$OUT/linux-arm64"
  untar "$(fetch "7z${TAG}-linux-x64.tar.xz")" "$TMP/lx64"
  cp "$TMP/lx64/7zz" "$OUT/linux-x64/7zz"
  untar "$(fetch "7z${TAG}-linux-arm64.tar.xz")" "$TMP/larm"
  cp "$TMP/larm/7zz" "$OUT/linux-arm64/7zz"
  chmod 755 "$OUT/linux-x64/7zz" "$OUT/linux-arm64/7zz"
  cp "$TMP/lx64/License.txt" "$OUT/7zz-License.txt"
  echo "  ✓ third_party/linux-x64/7zz, third_party/linux-arm64/7zz"
}

do_windows() {
  echo "→ Windows (7za autonome)"
  local extra
  extra="$(fetch "7z${TAG}-extra.7z")"
  mkdir -p "$OUT/windows"
  # 7za.exe est dans x64/. On l'extrait avec un 7zz déjà présent, sinon tar (libarchive).
  if [ -x "$OUT/7zz" ]; then
    "$OUT/7zz" x -y -o"$TMP/extra" "$extra" x64/7za.exe >/dev/null
  elif command -v 7zz >/dev/null; then
    7zz x -y -o"$TMP/extra" "$extra" x64/7za.exe >/dev/null
  elif tar -xf "$extra" -C "$TMP/extra" x64/7za.exe 2>/dev/null; then
    :
  else
    echo "✗ extraction de $extra impossible (lancer ./tool/fetch_7zz.sh macos d'abord, ou 7zz installé)" >&2
    return 1
  fi
  cp "$TMP/extra/x64/7za.exe" "$OUT/windows/7za.exe"
  echo "  ✓ third_party/windows/7za.exe"
}

targets=("$@")
[ ${#targets[@]} -eq 0 ] && targets=("$(uname -s | tr '[:upper:]' '[:lower:]')")
[ "${targets[0]}" = "darwin" ] && targets=("macos")

for t in "${targets[@]}"; do
  case "$t" in
    macos) do_macos ;;
    linux) do_linux ;;
    windows) do_windows ;;
    all) do_macos; do_linux; do_windows ;;
    *) echo "Cible inconnue : $t (macos|linux|windows|all)" >&2; exit 2 ;;
  esac
done

echo "✓ terminé — build_macos.command embarque automatiquement third_party/7zz"
