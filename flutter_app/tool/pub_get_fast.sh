#!/bin/bash
# ARCHiVES (Flutter) — résolution des dépendances la plus rapide possible.
# Source ce fichier puis appelle `fast_pub_get` (la variable ROOT doit être définie).
#
# Stratégie, du moins coûteux au plus coûteux :
#   1. package_config.json à jour  → rien à faire (0 s) ;
#   2. `dart pub get --offline`    → zéro réseau, ~0,2 s quand le cache est complet ;
#   3. `dart pub get` miroir CFUG  → ~0,3 s (6 à 8× plus rapide que `flutter pub get`) ;
#   4. `dart pub get` pub.dev      → si le miroir ne répond pas (VPN) ;
#   5. `flutter pub get`           → dernier recours (le wrapper Flutter revérifie le SDK).
#
# Variables : PUB_OFFICIAL=1 (préférer pub.dev), PUB_HOSTED_URL (respectée si déjà définie).

PUB_MIRROR_URL="https://pub.flutter-io.cn"
PUB_OFFICIAL_URL="https://pub.dev"
PUB_MIRROR_STORAGE="https://storage.flutter-io.cn"
PUB_OFFICIAL_STORAGE="https://storage.googleapis.com"

# Chemin du binaire dart fourni par le SDK Flutter.
pub_dart_bin() {
  if [ -n "${DART_BIN:-}" ] && [ -x "$DART_BIN" ]; then echo "$DART_BIN"; return 0; fi
  if [ -n "${FLUTTER:-}" ]; then
    local d
    d="$(dirname "$FLUTTER")/cache/dart-sdk/bin/dart"
    [ -x "$d" ] && { echo "$d"; return 0; }
  fi
  if [ -n "${FLUTTER_ROOT:-}" ] && [ -x "$FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart" ]; then
    echo "$FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart"; return 0
  fi
  command -v dart 2>/dev/null && return 0
  return 1
}

# Un essai : ($1 = mode "offline"|"online", $2 = host pub, $3 = host storage)
_pub_try() {
  local mode="$1" host="$2" storage="$3" dart bin
  dart="$(pub_dart_bin)" || return 1
  local -a args=(pub get)
  [ "$mode" = "offline" ] && args+=(--offline)
  PUB_HOSTED_URL="$host" FLUTTER_STORAGE_BASE_URL="$storage" \
    "$dart" "${args[@]}" >/tmp/arch_pub_get.log 2>&1
}

fast_pub_get() {
  local root="${ROOT:?ROOT non défini}"
  local cfg="$root/.dart_tool/package_config.json"
  local pubspec="$root/pubspec.yaml" lock="$root/pubspec.lock"
  local stamp="$root/.dart_tool/arch_pub.stamp"

  # 1. Empreinte identique à la dernière résolution réussie : rien à faire (0 s).
  #    (pub get ne réécrit pas package_config.json quand rien ne change, donc la
  #    date de modification n'est pas un indicateur fiable — on compare un hachage.)
  local sig
  sig="$( { shasum -a 256 "$pubspec" 2>/dev/null; [ -f "$lock" ] && shasum -a 256 "$lock" 2>/dev/null; } | shasum -a 256 | cut -d' ' -f1)"
  if [ -f "$cfg" ] && [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$sig" ]; then
    echo "→ Dépendances à jour (résolution ignorée)"
    return 0
  fi

  local host1="$PUB_MIRROR_URL" storage1="$PUB_MIRROR_STORAGE"
  local host2="$PUB_OFFICIAL_URL" storage2="$PUB_OFFICIAL_STORAGE"
  if [ "${PUB_OFFICIAL:-}" = "1" ]; then
    host1="$PUB_OFFICIAL_URL"; storage1="$PUB_OFFICIAL_STORAGE"
    host2="$PUB_MIRROR_URL";   storage2="$PUB_MIRROR_STORAGE"
  fi
  # Un PUB_HOSTED_URL explicite reste prioritaire sur le miroir par défaut.
  if [ -n "${PUB_HOSTED_URL_OVERRIDE:-}" ]; then
    host1="$PUB_HOSTED_URL_OVERRIDE"; storage1="${FLUTTER_STORAGE_BASE_URL_OVERRIDE:-$storage1}"
  fi

  local t0 t1 label
  t0=$(date +%s)

  # Les plugins natifs ont besoin de .flutter-plugins-dependencies, que seul
  # `flutter pub get` régénère : si le manifeste des plugins est périmé, on passe
  # directement par le wrapper (rare, uniquement quand pubspec.yaml change).
  local plugins="$root/.flutter-plugins-dependencies"
  if [ ! -f "$plugins" ] || [ "$pubspec" -nt "$plugins" ]; then
    if [ -n "${FLUTTER:-}" ] && FLUTTER_ALREADY_LOCKED=true PUB_HOSTED_URL="$host1" FLUTTER_STORAGE_BASE_URL="$storage1" \
        "$FLUTTER" pub get >/tmp/arch_pub_get.log 2>&1; then
      echo "$sig" > "$stamp"
      t1=$(date +%s)
      echo "→ Dépendances résolues via flutter pub get ($((t1 - t0)) s)"
      return 0
    fi
  fi

  # 2. Hors ligne : le cache pub contient déjà tout.
  if _pub_try offline "$host1" "$storage1"; then
    t1=$(date +%s)
    echo "$sig" > "$stamp"
    echo "→ Dépendances résolues hors ligne ($((t1 - t0)) s)"
    return 0
  fi

  # 3. En ligne, miroir d'abord.
  label="miroir"
  if _pub_try online "$host1" "$storage1"; then
    t1=$(date +%s)
    echo "$sig" > "$stamp"
    echo "→ Dépendances résolues via $label ($((t1 - t0)) s)"
    return 0
  fi

  # 4. En ligne, l'autre source.
  label="pub.dev"
  if _pub_try online "$host2" "$storage2"; then
    t1=$(date +%s)
    echo "$sig" > "$stamp"
    echo "→ Dépendances résolues via $label ($((t1 - t0)) s)"
    return 0
  fi

  # 5. Dernier recours : le wrapper Flutter.
  if [ -n "${FLUTTER:-}" ]; then
    echo "→ Repli sur « flutter pub get »"
    FLUTTER_ALREADY_LOCKED=true PUB_HOSTED_URL="$host1" FLUTTER_STORAGE_BASE_URL="$storage1" \
      "$FLUTTER" pub get >/tmp/arch_pub_get.log 2>&1 && {
      echo "$sig" > "$stamp"; t1=$(date +%s)
      echo "→ Dépendances résolues via flutter pub get ($((t1 - t0)) s)"; return 0; }
  fi

  echo "❌ Résolution des dépendances impossible. Dernières lignes :" >&2
  tail -5 /tmp/arch_pub_get.log >&2 2>/dev/null || true
  return 1
}
