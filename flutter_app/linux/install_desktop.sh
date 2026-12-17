#!/usr/bin/env bash
# Installe ARCHiVES pour l'utilisateur courant (aucun droit root) :
#   ./linux/install_desktop.sh [--copy] [--default]
#
#   --copy     copie le binaire dans ~/.local/bin (sinon simple lien symbolique)
#   --default  fait d'ARCHiVES le gestionnaire par défaut des archives
#
# Le binaire est cherché dans build/linux/*/release/bundle, puis à côté du script.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(dirname "$HERE")"
BIN_NAME="ARCHiVES"
APP_ID="fr.stephan.archives_desktop"

COPY=0; DEFAULT=0
for arg in "$@"; do
  case "$arg" in
    --copy) COPY=1 ;;
    --default) DEFAULT=1 ;;
    *) echo "Option inconnue : $arg" >&2; exit 2 ;;
  esac
done

# 1) Binaire
SRC=""
for candidate in "$APP_DIR"/build/linux/*/release/bundle/"$BIN_NAME" "$HERE/$BIN_NAME"; do
  [ -x "$candidate" ] && SRC="$candidate" && break
done
if [ -z "$SRC" ]; then
  echo "✗ $BIN_NAME introuvable. Compiler d'abord : flutter build linux --release" >&2
  exit 1
fi

mkdir -p "$HOME/.local/bin"
if [ "$COPY" = 1 ]; then
  # Un bundle Flutter a besoin de data/ et lib/ à côté du binaire.
  TARGET="$HOME/.local/bin/archives_desktop_bundle"
  rm -rf "$TARGET"; mkdir -p "$TARGET"
  cp -a "$(dirname "$SRC")/." "$TARGET/"
  ln -sf "$TARGET/$BIN_NAME" "$HOME/.local/bin/$BIN_NAME"
else
  ln -sf "$SRC" "$HOME/.local/bin/$BIN_NAME"
fi

# 2) 7zz à côté du binaire (mots de passe, RAR, 7z) : ./tool/fetch_7zz.sh linux
BUNDLE_DIR="$(dirname "$SRC")"
case "$(uname -m)" in
  x86_64|amd64) ARCH_DIR="linux-x64" ;;
  aarch64|arm64) ARCH_DIR="linux-arm64" ;;
  *) ARCH_DIR="" ;;
esac
for cand in ${ARCH_DIR:+"$APP_DIR/third_party/$ARCH_DIR/7zz"} "$APP_DIR/third_party/linux-x64/7zz"; do
  if [ -x "$cand" ]; then
    cp "$cand" "$BUNDLE_DIR/7zz" && chmod 755 "$BUNDLE_DIR/7zz"
    echo "  7zz embarqué à côté du binaire"
    break
  fi
done

# 2 bis) Icône (le PNG maître 1024px sert pour toutes les tailles courantes)
ICON_SRC="$APP_DIR/assets/icon/app_icon.png"
if [ -f "$ICON_SRC" ]; then
  for size in 128 256 512; do
    dir="$HOME/.local/share/icons/hicolor/${size}x${size}/apps"
    mkdir -p "$dir"
    cp "$ICON_SRC" "$dir/$APP_ID.png"
  done
fi

# 3) Entrée de bureau → associations + « Ouvrir avec »
mkdir -p "$HOME/.local/share/applications"
install -m 644 "$HERE/$APP_ID.desktop" "$HOME/.local/share/applications/$APP_ID.desktop"

# 3 bis) Menu contextuel de Dolphin (KDE)
if [ -f "$HERE/kio/archives_servicemenu.desktop" ]; then
  mkdir -p "$HOME/.local/share/kio/servicemenus"
  install -m 644 "$HERE/kio/archives_servicemenu.desktop" "$HOME/.local/share/kio/servicemenus/archives_servicemenu.desktop"
fi

command -v update-desktop-database >/dev/null && update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true

# 4) Gestionnaire par défaut (optionnel)
if [ "$DEFAULT" = 1 ] && command -v xdg-mime >/dev/null; then
  for mime in application/zip application/x-7z-compressed application/vnd.rar \
              application/x-tar application/gzip application/x-bzip2 application/x-xz; do
    xdg-mime default "$APP_ID.desktop" "$mime" 2>/dev/null || true
  done
fi

echo "✓ ARCHiVES installé"
echo "  binaire   : $HOME/.local/bin/$BIN_NAME"
echo "  entrée    : $HOME/.local/share/applications/$APP_ID.desktop"
echo "  double-clic et « Ouvrir avec » sont pris en charge ; le menu contextuel"
echo "  suit le gestionnaire de fichiers (Nautilus, Dolphin…)."
