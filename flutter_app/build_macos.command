#!/bin/bash
# ARCHiVES (Flutter) — build macOS.
# 1. nettoie build/ et flutter_build/   2. compile (release)   3. assemble et copie dans dist/   4. nettoie de nouveau.
# Usage : ./build_macos.command        (double-clic dans le Finder, ou depuis un terminal)
# Variables : FLUTTER_BIN (chemin de flutter), ARCHIVES_7ZZ (binaire 7zz à embarquer), KEEP_BUILD=1 (ne pas nettoyer à la fin)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

APP_NAME="ARCHiVES"
BUILD_DIR="$ROOT/build"
STAGE_DIR="$ROOT/flutter_build"
DIST_DIR="$ROOT/dist"

find_flutter() {
  if [ -n "${FLUTTER_BIN:-}" ] && [ -x "$FLUTTER_BIN" ]; then echo "$FLUTTER_BIN"; return 0; fi
  if command -v flutter >/dev/null 2>&1; then command -v flutter; return 0; fi
  for c in \
    "$ROOT/../../flutter_3.38.6/bin/flutter" \
    "$HOME/liuyang/flutter_3.38.6/bin/flutter" \
    "$HOME/flutter/bin/flutter" \
    "$HOME/development/flutter/bin/flutter" \
    /opt/homebrew/bin/flutter \
    /usr/local/bin/flutter; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}

cleanup() {
  echo "→ Nettoyage : build, flutter_build"
  rm -rf "$BUILD_DIR" "$STAGE_DIR"
}

FLUTTER="$(find_flutter)" || { echo "❌ flutter introuvable (définir FLUTTER_BIN)" >&2; exit 1; }
echo "→ Flutter : $FLUTTER"

# Le démon Flutter d'un IDE (VS Code, Trae…) garde le verrou du cache : sans ceci, la commande attend indéfiniment.
export FLUTTER_ALREADY_LOCKED="${FLUTTER_ALREADY_LOCKED:-true}"

# CocoaPods : si le `pod` du PATH est cassé (ancien shim Ruby 2.6), préférer celui qui fonctionne (Homebrew).
if ! pod --version >/dev/null 2>&1; then
  for dir in /opt/homebrew/bin /usr/local/bin; do
    if [ -x "$dir/pod" ] && "$dir/pod" --version >/dev/null 2>&1; then
      export PATH="$dir:$PATH"
      echo "→ CocoaPods : $dir/pod"
      break
    fi
  done
fi

# 1. nettoyage avant build
cleanup

# 1b. icônes depuis assets/icon/app_icon.svg (desktop_icon_kit : macOS + Windows .ico + Linux embarqué)
generate_icons() {
  local svg="$ROOT/assets/icon/app_icon.svg"
  # cairosvg vit souvent dans le python de Homebrew (python3.10 ici), rarement dans celui du PATH.
  export PATH="/opt/homebrew/bin:$PATH"
  local dart="$ROOT/../flutter_3.38.6/bin/cache/dart-sdk/bin/dart"
  [ -f "$svg" ] || return 0
  [ -x "$dart" ] || dart="$(dirname "$FLUTTER")/cache/dart-sdk/bin/dart"
  [ -x "$dart" ] || { echo "  ⚠︎ dart introuvable : icônes non régénérées"; return 0; }
  local kit=""
  # L'icône maître est plus récente que le SVG : inutile de tout rerendre (~1,5 s).
  local master="$ROOT/assets/icon/app_icon.png"
  if [ -f "$master" ] && [ "$master" -nt "$svg" ] && [ -f "$ROOT/windows/runner/resources/app_icon.ico" ] \
     && [ -f "$ROOT/linux/runner/resources/app_icon.h" ]; then
    return 0
  fi
  # `dart run` peut rester bloqué par le serveur d'analyse d'un IDE : on lance le script du paquet directement.
  for d in "$HOME"/.pub-cache/hosted/*/desktop_icon_kit-*/bin; do
    [ -f "$d/gen_icons.dart" ] && { kit="$d"; break; }
  done
  [ -n "$kit" ] || { echo "  ⚠︎ desktop_icon_kit absent du cache pub : icônes non régénérées"; return 0; }
  echo "→ Icônes depuis assets/icon/app_icon.svg"
  "$dart" "$kit/gen_icons.dart" --svg "$svg" || echo "  ⚠︎ génération des icônes échouée (python3 + cairosvg requis)"
  "$dart" "$kit/embed_linux_icon.dart" >/dev/null 2>&1 || true
}
generate_icons

# 2. build
echo "→ Compilation macOS (release)"
# Résolution rapide (hors ligne si possible, miroir CFUG d'abord) — voir tool/pub_get_fast.sh
# shellcheck source=tool/pub_get_fast.sh
source "$ROOT/tool/pub_get_fast.sh"
fast_pub_get
# --no-pub : la résolution vient d'être faite, inutile de la refaire dans le build.
"$FLUTTER" build macos --release --no-pub

PRODUCTS="$BUILD_DIR/macos/Build/Products/Release"
APP="$(ls -d "$PRODUCTS"/*.app 2>/dev/null | head -1 || true)"
[ -n "$APP" ] && [ -d "$APP" ] || { echo "❌ aucune application dans $PRODUCTS" >&2; exit 1; }

# 3. assemblage dans flutter_build, puis copie dans dist
echo "→ Assemblage : flutter_build/$APP_NAME.app"
mkdir -p "$STAGE_DIR"
ditto "$APP" "$STAGE_DIR/$APP_NAME.app"
STAGED="$STAGE_DIR/$APP_NAME.app"

# Nom affiché dans la barre de menus et le Finder
PLIST="$STAGED/Contents/Info.plist"
if [ -f "$PLIST" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :CFBundleName string $APP_NAME" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APP_NAME" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $APP_NAME" "$PLIST" 2>/dev/null || true
fi

# Titres des Services du Finder (clic droit › Services) : 8 langues dans le bundle.
# Ces fichiers ne font pas partie de la cible Xcode (pas de .lproj compilé), on les
# copie ici — même approche que build_app.sh côté Swift.
SERVICES_SRC="$ROOT/macos/Runner/Services"
if [ -d "$SERVICES_SRC" ]; then
  for d in "$SERVICES_SRC"/*.lproj; do
    [ -d "$d" ] || continue
    mkdir -p "$STAGED/Contents/Resources/$(basename "$d")"
    cp "$d/InfoPlist.strings" "$STAGED/Contents/Resources/$(basename "$d")/InfoPlist.strings"
  done
  echo "  Services localisés : $(ls -d "$SERVICES_SRC"/*.lproj | wc -l | tr -d ' ') langues"
fi

# 7zz embarqué (mots de passe, RAR, 7z) : sinon le moteur Dart prend le relais
# (zip, tar, gz, bz2, xz, zst, mais sans mot de passe ni RAR).
# Priorité : ARCHIVES_7ZZ, puis third_party/7zz (universal, voir tool/fetch_7zz.sh),
# puis une installation locale.
SEVENZ="${ARCHIVES_7ZZ:-}"
if [ -z "$SEVENZ" ]; then
  for c in "$ROOT/third_party/macos/7zz" "$ROOT/third_party/7zz" /opt/homebrew/bin/7zz /usr/local/bin/7zz; do
    [ -x "$c" ] && { SEVENZ="$c"; break; }
  done
fi
if [ -n "$SEVENZ" ] && [ -x "$SEVENZ" ]; then
  mkdir -p "$STAGED/Contents/Resources"
  cp "$SEVENZ" "$STAGED/Contents/Resources/7zz"
  chmod 755 "$STAGED/Contents/Resources/7zz"
  [ -f "$ROOT/third_party/7zz-License.txt" ] && cp "$ROOT/third_party/7zz-License.txt" "$STAGED/Contents/Resources/7zz-License.txt"
  # Un binaire imbriqué doit être signé séparément, sinon le lancement échoue.
  codesign --force --sign - "$STAGED/Contents/Resources/7zz" >/dev/null 2>&1 || true
  if "$STAGED/Contents/Resources/7zz" i >/dev/null 2>&1; then
    echo "  7zz embarqué : $SEVENZ ($(du -h "$STAGED/Contents/Resources/7zz" | cut -f1 | tr -d ' '), $(lipo -archs "$STAGED/Contents/Resources/7zz" 2>/dev/null || echo '?'))"
  else
    echo "  ⚠︎ 7zz copié mais ne s'exécute pas : $SEVENZ"
  fi
else
  echo "  ⚠︎ 7zz introuvable : l'application utilisera uniquement le moteur Dart (zip, tar, gz, bz2, xz, zst, sans mot de passe)"
  echo "    → ./tool/fetch_7zz.sh (télécharge le binaire officiel universal)"
fi

# Extension Finder Sync : c'est elle qui pose « 用 ARCHiVES 解压 » dans le clic
# droit du Finder, au même niveau que RClick / WPS (les NSServices de Info.plist
# n'apparaissent plus dans le menu contextuel des macOS récents).
FS_SRC="$ROOT/macos/FinderSync/FinderSync.swift"
if [ -f "$FS_SRC" ]; then
  APPEX="$STAGED/Contents/PlugIns/FinderExt.appex"
  rm -rf "$APPEX"
  mkdir -p "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"
  FS_TMP="$(mktemp -d)"
  FS_OK=""
  for arch in arm64 x86_64; do
    if /usr/bin/swiftc -O -target "$arch-apple-macos11" -framework Cocoa -framework FinderSync -module-name FinderExt \
        -Xlinker -e -Xlinker _NSExtensionMain -o "$FS_TMP/$arch" "$FS_SRC" 2>>/tmp/archives-ext.log; then
      FS_OK="$FS_OK $arch"
    fi
  done
  if [ -n "$FS_OK" ]; then
    # shellcheck disable=SC2086
    /usr/bin/lipo -create -output "$APPEX/Contents/MacOS/FinderExt" $(for a in $FS_OK; do echo "$FS_TMP/$a"; done)
    cp "$ROOT/macos/FinderSync/Info.plist" "$APPEX/Contents/Info.plist"
    printf 'XPC!????' > "$APPEX/Contents/PkgInfo"
    # Une extension est en bac à sable : sans l'empreinte, Finder refuse de la charger.
    codesign --force --sign - --identifier "fr.stephan.archivesDesktop.FinderExt" \
      --entitlements "$ROOT/macos/FinderSync/FinderExt.entitlements" "$APPEX" >/dev/null 2>&1 \
      || echo "  ⚠︎ signature de l'extension Finder impossible"
    echo "  extension Finder : $(lipo -archs "$APPEX/Contents/MacOS/FinderExt" 2>/dev/null || echo '?')"
  else
    echo "  ⚠︎ compilation de l'extension Finder échouée (voir /tmp/archives-ext.log)"
  fi
  rm -rf "$FS_TMP"
fi

# l'assemblage a modifié le paquet : signature ad hoc.
# Pas de --deep ici : il re-signerait l'extension sans ses entitlements et Finder
# refuserait de la charger. L'extension est déjà signée juste au-dessus.
codesign --force --sign - "$STAGED" >/dev/null 2>&1 || echo "  ⚠︎ signature ad hoc impossible"
if [ -d "$STAGED/Contents/PlugIns/FinderExt.appex" ]; then
  if codesign -d --entitlements - "$STAGED/Contents/PlugIns/FinderExt.appex" 2>/dev/null | grep -q "app-sandbox"; then
    echo "  extension Finder signée avec bac à sable"
  else
    echo "  ⚠︎ entitlements de l'extension perdus : relancez la signature de l'appex"
  fi
fi

echo "→ Copie dans dist"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"
ditto "$STAGED" "$DIST_DIR/$APP_NAME.app"

# Enregistrement auprès de LaunchServices / pbs : sans ça, « Ouvrir avec » et les
# Services du clic droit peuvent ignorer la nouvelle version du bundle.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[ -x "$LSREGISTER" ] && "$LSREGISTER" -f "$DIST_DIR/$APP_NAME.app" >/dev/null 2>&1 || true
[ -x /System/Library/CoreServices/pbs ] && /System/Library/CoreServices/pbs -update >/dev/null 2>&1 || true

# Déclaration de l'extension Finder Sync auprès de pluginkit : sans ça, le menu
# du clic droit ne la voit pas, même si elle est présente dans le paquet.
if [ -d "$DIST_DIR/$APP_NAME.app/Contents/PlugIns/FinderExt.appex" ]; then
  /usr/bin/pluginkit -a "$DIST_DIR/$APP_NAME.app/Contents/PlugIns/FinderExt.appex" >/dev/null 2>&1 || true
  /usr/bin/pluginkit -e use -i fr.stephan.archivesDesktop.FinderExt >/dev/null 2>&1 || true
  echo "  extension Finder déclarée : $(/usr/bin/pluginkit -m -i fr.stephan.archivesDesktop.FinderExt 2>/dev/null | tr -d '\n' || echo '?')"
fi

# 4. nettoyage après build
if [ -n "${KEEP_BUILD:-}" ]; then
  echo "→ KEEP_BUILD=1 : build et flutter_build conservés"
else
  cleanup
fi

echo "✓ $DIST_DIR/$APP_NAME.app"
