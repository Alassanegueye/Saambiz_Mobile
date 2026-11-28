#!/usr/bin/env bash
#
# Inspection d'un paquet iOS SaamBiz : .ipa, ou .app décompressé.
#
# Mêmes principes que verifier-paquet.sh côté Android : on ouvre le paquet et
# on regarde, au lieu de faire confiance aux réglages du projet Xcode.
#
# USAGE
#   outils/inspecter-ipa.sh build/ios/ipa/saambiz.ipa
#   outils/inspecter-ipa.sh build/ios/iphoneos/Runner.app
#
set -uo pipefail

CIBLE="${1:-}"
if [ -z "$CIBLE" ] || [ ! -e "$CIBLE" ]; then
  echo "Usage : $0 <paquet.ipa|Runner.app>" >&2
  exit 2
fi

TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT

if [ -d "$CIBLE" ]; then
  APP="$CIBLE"
  FORMAT=".app"
else
  unzip -q -o "$CIBLE" -d "$TRAVAIL/extrait"
  APP="$(find "$TRAVAIL/extrait/Payload" -maxdepth 1 -name '*.app' | head -1)"
  FORMAT="IPA"
  [ -z "$APP" ] && { echo "✖ Aucun .app dans Payload/" >&2; exit 2; }
fi

echo "═══════════════════════════════════════════════════════════════"
echo " Inspection : $(basename "$CIBLE")  ($FORMAT)"
[ -f "$CIBLE" ] && echo " SHA-256    : $(shasum -a 256 "$CIBLE" | cut -d' ' -f1)"
echo "═══════════════════════════════════════════════════════════════"

DEFAUTS=0
ok()       { printf "  \033[32m✔\033[0m %s\n" "$1"; }
echec()    { printf "  \033[31m✖ %s\033[0m\n" "$1"; DEFAUTS=$((DEFAUTS+1)); }
attention(){ printf "  \033[33m⚠\033[0m %s\n" "$1"; }

PLIST="$APP/Info.plist"
# Le code Dart compilé vit dans App.framework, pas dans le binaire Runner.
LIBAPP="$APP/Frameworks/App.framework/App"
ASSETS="$APP/Frameworks/App.framework/flutter_assets"

# ─── 1. Obfuscation du code Dart ─────────────────────────────────────────────
echo
echo "1. Obfuscation du code Dart (App.framework)"
ATTENDUS='^package:saambiz/core/services/fcm_service\.dart$'
if [ -f "$LIBAPP" ]; then
  RESTANTS=$(strings -a "$LIBAPP" | grep '^package:saambiz/' | sort -u | grep -vE "$ATTENDUS" || true)
  TOTAL=$(strings -a "$LIBAPP" | grep -c '^package:saambiz/' || true)
  if [ -z "$RESTANTS" ]; then
    ok "code Dart obfusqué ($TOTAL chemin(s) source, tous attendus : point d'entrée VM)"
  else
    echec "$(echo "$RESTANTS" | wc -l | tr -d ' ') chemin(s) source non attendus — paquet NON obfusqué"
    echo "$RESTANTS" | head -5 | sed 's/^/      /'
  fi
  for c in BoutiqueBloc AuthRepository TokenService AuthInterceptor; do
    [ "$(strings -a "$LIBAPP" | grep -c "$c" || true)" -gt 0 ] && echec "la classe $c apparaît en clair dans App"
  done
else
  attention "App.framework/App introuvable — obfuscation non vérifiable"
fi

# ─── 2. Symboles de débogage ─────────────────────────────────────────────────
#
# Le dSYM doit être à côté du paquet, pas dedans. Un binaire livré avec sa
# table de symboles annule l'obfuscation.
echo
echo "2. Symboles de débogage"
# Un paquet signé vient d'une archive (`flutter build ipa`), où Xcode applique
# DEPLOYMENT_POSTPROCESSING et donc STRIP_INSTALLED_PRODUCT. Un
# `flutter build ios --no-codesign` ne passe pas par là : son binaire Runner
# garde ses symboles, et le signaler comme un défaut serait faux — le défaut
# n'existe que si l'ARCHIVE les garde. On distingue donc les deux cas.
SIGNE=0
codesign -d "$APP" >/dev/null 2>&1 && SIGNE=1

EXE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$PLIST" 2>/dev/null)"
for bin in "$APP/$EXE" "$LIBAPP"; do
  [ -f "$bin" ] || continue
  N=$(nm -a "$bin" 2>/dev/null | grep -c ' SO ' || true)
  NOM="$(basename "$bin")"
  if [ "$N" -eq 0 ]; then
    ok "$NOM sans entrée de débogage"
  elif [ "$NOM" = "$EXE" ] && [ "$SIGNE" -eq 0 ]; then
    attention "$NOM porte $N entrée(s) de débogage, mais le paquet n'est pas signé"
    attention "  un build --no-codesign ne subit pas le strip d'archive : NON CONCLUANT"
    attention "  à revérifier sur l'IPA produit par 'flutter build ipa'"
  else
    echec "$NOM contient $N entrée(s) de débogage (STABS) dans un paquet d'archive"
  fi
done
# Le code Dart vit dans App.framework/App : c'est lui qui porte la logique
# métier, et c'est donc son état qui compte le plus. Le binaire Runner ne
# contient que le démarrage (AppDelegate) et les pods Objective-C, dont les
# noms de classes et de sélecteurs sont de toute façon exigés par le runtime
# ObjC et ne peuvent pas être retirés.
if find "$APP" -name '*.dSYM' | grep -q .; then
  echec "un dossier .dSYM est embarqué DANS le paquet"
else
  ok "aucun .dSYM embarqué dans le paquet"
fi

# ─── 3. Débogage activé ? ────────────────────────────────────────────────────
#
# `get-task-allow` est l'équivalent iOS de `android:debuggable` : vrai, il
# autorise un débogueur à s'attacher au processus, donc à lire la mémoire de
# l'application sur un appareil. Il doit être faux dans une build de
# distribution (il est vrai dans les builds de développement).
echo
echo "3. Entitlements (débogage)"
ENT=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert xml1 -o - - 2>/dev/null)
if [ -z "$ENT" ]; then
  attention "paquet non signé (build --no-codesign) : get-task-allow non vérifiable ici"
  attention "  à revérifier sur l'IPA signé destiné à l'App Store"
else
  if echo "$ENT" | grep -A1 'get-task-allow' | grep -q '<true/>'; then
    echec "get-task-allow = true — un débogueur peut s'attacher à l'application"
  else
    ok "get-task-allow absent ou faux"
  fi
fi

# ─── 4. App Transport Security ───────────────────────────────────────────────
echo
echo "4. App Transport Security (Info.plist)"
if [ -f "$PLIST" ]; then
  ATS=$(/usr/libexec/PlistBuddy -c 'Print :NSAppTransportSecurity' "$PLIST" 2>/dev/null || true)
  if [ -z "$ATS" ]; then
    ok "aucune clé NSAppTransportSecurity — ATS appliqué par défaut, HTTP refusé"
  else
    echo "$ATS" | sed 's/^/      /'
    echo "$ATS" | grep -q 'NSAllowsArbitraryLoads' && echec "NSAllowsArbitraryLoads présent — HTTP en clair autorisé"
    echo "$ATS" | grep -q 'NSExceptionAllowsInsecureHTTPLoads' && attention "une exception autorise le HTTP sur un domaine"
  fi
else
  attention "Info.plist introuvable"
fi

# ─── 5. Fichiers de configuration embarqués ──────────────────────────────────
echo
echo "5. Fichiers de configuration embarqués"
CONFIGS=$(find "$ASSETS" -maxdepth 2 \( -name '.env*' -o -name '*.pem' -o -name '*.p12' \) 2>/dev/null)
if [ -z "$CONFIGS" ]; then
  ok "aucun .env ni fichier de clés dans flutter_assets"
else
  echo "$CONFIGS" | while read -r c; do
    [ -z "$c" ] && continue
    attention "$(basename "$c") est embarqué en clair dans l'IPA :"
    grep -vE '^\s*#' "$c" 2>/dev/null | grep -vE '^\s*$' | sed 's/^/      /' | head -8
  done
fi
# GoogleService-Info.plist est attendu (Firebase en a besoin) ; on montre ce
# qu'il expose, qui est public par nature mais doit être restreint côté console.
if [ -f "$APP/GoogleService-Info.plist" ]; then
  attention "GoogleService-Info.plist embarqué (normal) — clé API lisible, à restreindre côté Google Cloud"
fi

# ─── 6. Secrets dans le binaire ──────────────────────────────────────────────
echo
echo "6. Secrets embarqués"
MOTIFS='(api[_-]?key["'"'"']?[=:][[:space:]]*[A-Za-z0-9_-]{12,}|client[_-]?secret["'"'"']?[=:]|sk_live_|pk_live_|ya29\.|Bearer [A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----)'
TROUVES=0
if [ -f "$LIBAPP" ]; then
  N=$(strings -a "$LIBAPP" | grep -ciE "$MOTIFS" || true)
  [ "$N" -gt 0 ] && { echec "$N motif(s) de secret dans App.framework/App"; TROUVES=$((TROUVES+N)); }
fi
[ "$TROUVES" -eq 0 ] && ok "aucun motif de clé, jeton ou secret dans le code Dart"

# ─── 7. Adresses exposées ────────────────────────────────────────────────────
echo
echo "7. Adresses exposées"
if [ -f "$LIBAPP" ]; then
  LOCALES=$(strings -a "$LIBAPP" | grep -cE 'https?://(localhost|127\.0\.0\.1|10\.0\.2\.2|192\.168\.)' || true)
  if [ "$LOCALES" -gt 0 ]; then echec "$LOCALES adresse(s) locale(s) compilée(s) dans le binaire"
  else ok "aucune adresse locale compilée"; fi
fi

echo
echo "═══════════════════════════════════════════════════════════════"
if [ "$DEFAUTS" -eq 0 ]; then
  echo " Aucun défaut bloquant."
  exit 0
else
  echo " $DEFAUTS défaut(s) bloquant(s). Ce paquet ne doit pas être publié."
  exit 1
fi
