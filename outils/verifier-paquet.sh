#!/usr/bin/env bash
#
# Inspection d'un paquet SaamBiz compilé : ce qu'il contient RÉELLEMENT.
#
# Une configuration de compilation dit ce qu'elle a l'intention de produire.
# Seule l'inspection du paquet dit ce qui part chez l'utilisateur. Ce script
# n'interroge aucun fichier de configuration : il dézippe, il lit, il compte.
#
# USAGE
#   outils/verifier-paquet.sh                      # dernier AAB construit
#   outils/verifier-paquet.sh chemin/vers/app.aab
#   outils/verifier-paquet.sh chemin/vers/app.apk
#
# Sortie 0 : aucun défaut bloquant. Sortie 1 : au moins un défaut bloquant.
#
set -uo pipefail

PROJET="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PAQUET="${1:-$PROJET/build/app/outputs/bundle/release/app-release.aab}"

if [ ! -f "$PAQUET" ]; then
  echo "✖ Paquet introuvable : $PAQUET" >&2
  exit 2
fi

TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
unzip -q -o "$PAQUET" -d "$TRAVAIL/extrait"

# Un AAB range tout sous base/ ; un APK à la racine. On s'aligne.
if [ -d "$TRAVAIL/extrait/base" ]; then RACINE="$TRAVAIL/extrait/base"; FORMAT="AAB"; else RACINE="$TRAVAIL/extrait"; FORMAT="APK"; fi

echo "═══════════════════════════════════════════════════════════════"
echo " Inspection : $(basename "$PAQUET")  ($FORMAT, $(du -h "$PAQUET" | cut -f1))"
echo " SHA-256    : $(shasum -a 256 "$PAQUET" | cut -d' ' -f1)"
echo "═══════════════════════════════════════════════════════════════"

DEFAUTS=0
ok()      { printf "  \033[32m✔\033[0m %s\n" "$1"; }
echec()   { printf "  \033[31m✖ %s\033[0m\n" "$1"; DEFAUTS=$((DEFAUTS+1)); }
attention(){ printf "  \033[33m⚠\033[0m %s\n" "$1"; }

LIBAPP="$RACINE/lib/arm64-v8a/libapp.so"

# ─── 1. Obfuscation du code Dart ─────────────────────────────────────────────
#
# Le test qui compte. Sans --obfuscate, le binaire contient un chemin source
# `package:saambiz/...` par bibliothèque Dart compilée : la carte complète de
# l'architecture de l'application, lisible par un simple `strings`.
echo
echo "1. Obfuscation du code Dart"
#
# Une bibliothèque Dart échappe légitimement à l'obfuscation : celle qui
# contient un `@pragma('vm:entry-point')`. Son nom doit rester résoluble depuis
# le code natif, sinon le point d'entrée est introuvable à l'exécution — c'est
# le cas du gestionnaire de messages FCM reçus application fermée.
#
# La liste est déduite de `lib/`, et non écrite en dur : un fichier renommé ou
# un nouveau point d'entrée ne doit pas faire échouer la vérification à tort,
# ni l'affaiblir en silence. Sans accès à `lib/` (inspection d'un paquet seul),
# on retombe sur le chemin connu.
if [ -d "$PROJET/lib" ]; then
  ATTENDUS="$(grep -rl "vm:entry-point" "$PROJET/lib" --include='*.dart' 2>/dev/null \
    | sed "s|^$PROJET/lib/|^package:saambiz/|; s|\.dart$|\\.dart$|" | paste -sd'|' -)"
fi
[ -z "${ATTENDUS:-}" ] && ATTENDUS='^package:saambiz/core/services/fcm_service\.dart$'
if [ -f "$LIBAPP" ]; then
  RESTANTS=$(strings -a "$LIBAPP" | grep '^package:saambiz/' | sort -u | grep -vE "$ATTENDUS" || true)
  NB=$([ -z "$RESTANTS" ] && echo 0 || echo "$RESTANTS" | wc -l | tr -d ' ')
  TOTAL=$(strings -a "$LIBAPP" | grep -c '^package:saambiz/' || true)
  if [ "$NB" -eq 0 ]; then
    ok "code Dart obfusqué ($TOTAL chemin(s) source, tous attendus : point d'entrée VM)"
  else
    echec "$NB chemin(s) source 'package:saambiz/...' non attendus — paquet NON obfusqué"
    echo "$RESTANTS" | head -5 | sed 's/^/      /'
    echo "      → reconstruire avec : outils/construire-release.sh"
  fi
  # Contre-épreuve : les noms de classes doivent avoir disparu. Un binaire
  # obfusqué dont les Bloc et dépôts restent nommés signale une obfuscation
  # partielle, que le seul comptage des chemins ne verrait pas.
  NOMMEES=0
  for c in BoutiqueBloc AuthRepository TokenService AuthInterceptor; do
    [ "$(strings -a "$LIBAPP" | grep -c "$c" || true)" -gt 0 ] && { echec "la classe $c apparaît en clair dans libapp.so"; NOMMEES=$((NOMMEES+1)); }
  done
  [ "$NOMMEES" -eq 0 ] && ok "aucun nom de classe Dart sensible en clair (contre-épreuve sur 4 classes)"
else
  attention "libapp.so arm64 introuvable, obfuscation non vérifiable"
fi

# ─── 2. Symboles de débogage dans les bibliothèques natives ──────────────────
echo
echo "2. Symboles de débogage des bibliothèques natives"
NON_STRIPPEES=0
for so in "$RACINE"/lib/arm64-v8a/*.so; do
  [ -f "$so" ] || continue
  if file -b "$so" | grep -q 'not stripped'; then
    echec "$(basename "$so") contient encore sa table de symboles"
    NON_STRIPPEES=$((NON_STRIPPEES+1))
  fi
done
[ "$NON_STRIPPEES" -eq 0 ] && ok "toutes les .so livrées sont strippées"

# ─── 3. Secrets embarqués ────────────────────────────────────────────────────
#
# L'obfuscation ne protège AUCUN secret : une clé compilée dans le binaire
# reste une suite d'octets lisible. Tout ce qui est trouvé ici doit partir
# côté serveur, pas être mieux caché.
echo
echo "3. Secrets embarqués (binaires et assets)"
# `private_key` nu est écarté : le moteur Flutter embarque BoringSSL, dont les
# messages d'erreur (INVALID_PRIVATE_KEY, MISSING_PRIVATE_KEY, ...) donnaient
# 18 fausses alertes par architecture. On ne cherche donc qu'un en-tête PEM
# réel, et une clé suivie d'une VALEUR.
MOTIFS='(api[_-]?key[\"'"'"']?[=:][[:space:]]*[A-Za-z0-9_-]{12,}|client[_-]?secret[\"'"'"']?[=:]|sk_live_|pk_live_|ya29\.|AIza[0-9A-Za-z_-]{30,}|Bearer [A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----)'
TROUVES=0
for f in "$RACINE"/lib/*/*.so; do
  [ -f "$f" ] || continue
  # libflutter.so est le moteur Flutter, identique pour toute application
  # Flutter : il ne contient aucun code SaamBiz, donc aucun secret du projet.
  case "$(basename "$f")" in libflutter.so) continue ;; esac
  N=$(strings -a "$f" | grep -ciE "$MOTIFS" || true)
  [ "$N" -gt 0 ] && { echec "$N motif(s) de secret dans $(basename "$(dirname "$f")")/$(basename "$f")"; TROUVES=$((TROUVES+N)); }
done
if [ -d "$RACINE/assets" ]; then
  N=$(grep -rilE "$MOTIFS" "$RACINE/assets" 2>/dev/null | wc -l | tr -d ' ')
  [ "$N" -gt 0 ] && { echec "$N asset(s) contenant un motif de secret :"; grep -rilE "$MOTIFS" "$RACINE/assets" 2>/dev/null | sed "s|$RACINE/|      |"; TROUVES=$((TROUVES+N)); }
fi
[ "$TROUVES" -eq 0 ] && ok "aucun motif de clé, jeton ou secret"

# ─── 4. Fichiers de configuration partis par mégarde ─────────────────────────
echo
echo "4. Fichiers de configuration embarqués"
CONFIGS=$(find "$RACINE/assets" -maxdepth 3 \( -name '.env*' -o -name '*.pem' -o -name '*.p12' -o -name '*.keystore' -o -name '*.jks' \) 2>/dev/null)
if [ -z "$CONFIGS" ]; then
  ok "aucun .env ni fichier de clés dans les assets"
else
  echo "$CONFIGS" | while read -r c; do
    [ -z "$c" ] && continue
    attention "$(echo "$c" | sed "s|$RACINE/||") est embarqué en clair :"
    grep -vE '^\s*#' "$c" 2>/dev/null | grep -vE '^\s*$' | sed 's/^/      /' | head -8
  done
  attention "ces fichiers sont lisibles par 'unzip' — rien de sensible ne doit y figurer"
fi

# ─── 5. URLs et adresses exposées ────────────────────────────────────────────
echo
echo "5. Adresses exposées dans le binaire Dart"
if [ -f "$LIBAPP" ]; then
  strings -a "$LIBAPP" | grep -oE 'https?://[a-zA-Z0-9._/:-]+' | sort -u \
    | grep -vE '^https?://(www\.)?(flutter|dart|github|google|apache|opensource|w3|schemas|developer|fonts|pub)\.' \
    | head -15 | sed 's/^/      /'
  LOCALES=$(strings -a "$LIBAPP" | grep -cE 'https?://(localhost|127\.0\.0\.1|10\.0\.2\.2|192\.168\.|10\.[0-9]+\.)' || true)
  if [ "$LOCALES" -gt 0 ]; then
    echec "$LOCALES adresse(s) locale(s) ou d'émulateur compilée(s) dans le binaire"
  else
    ok "aucune adresse locale ou d'émulateur dans le binaire"
  fi
fi

# ─── 6. Manifeste : configuration de débogage ────────────────────────────────
#
# On lit le manifeste DU PAQUET, pas un manifeste intermédiaire d'AGP qui
# traîne dans build/ et peut décrire un tout autre build. Un AAB range son
# manifeste en protobuf, où les booléens sont compilés : `strings` montre le
# nom « allowBackup » et jamais sa valeur. D'où le décodeur Python.
echo
echo "6. Manifeste empaqueté (lu dans le paquet)"
ATTRS="$TRAVAIL/attributs.txt"
: > "$ATTRS"
SOURCE_MANIF=""

LECTEUR="$(dirname "$0")/lire-manifeste.py"

# Un AAB range son manifeste sous base/manifest/ en protobuf ; un APK le met à
# sa racine en XML binaire. Les deux sont déjà extraits par l'unzip du début,
# et lire-manifeste.py reconnaît le format tout seul.
if [ "$FORMAT" = "AAB" ]; then
  SOURCE="$RACINE/manifest/AndroidManifest.xml"; ETIQUETTE="protobuf de l'AAB"
else
  SOURCE="$RACINE/AndroidManifest.xml";          ETIQUETTE="XML binaire de l'APK"
fi

if [ -f "$SOURCE" ] && python3 -I "$LECTEUR" "$SOURCE" > "$ATTRS" 2>/dev/null && [ -s "$ATTRS" ]; then
  SOURCE_MANIF="$ETIQUETTE"
fi

if [ ! -s "$ATTRS" ]; then
  attention "manifeste du paquet illisible — POINT NON VÉRIFIÉ"
  attention "  attendu : $SOURCE"
else
  ok "manifeste lu depuis : $SOURCE_MANIF"
  valeur() { awk -F'\t' -v a="android:$1" '$1=="application" && $2==a {print $3; exit}' "$ATTRS"; }

  DBG="$(valeur debuggable)"
  if [ "$DBG" = "true" ]; then echec "android:debuggable=\"true\" — un débogueur peut s'attacher à l'application"
  elif [ -z "$DBG" ]; then ok "android:debuggable absent (donc faux)"
  else ok "android:debuggable=\"$DBG\""; fi

  for attr in allowBackup usesCleartextTraffic; do
    V="$(valeur "$attr")"
    if [ "$V" = "false" ]; then ok "android:$attr=\"false\""
    elif [ -z "$V" ]; then attention "android:$attr non défini — Android applique son défaut (vrai)"
    else echec "android:$attr=\"$V\""; fi
  done

  V="$(valeur extractNativeLibs)"; [ -n "$V" ] && ok "android:extractNativeLibs=\"$V\""
  V="$(valeur testOnly)"; [ "$V" = "true" ] && echec "android:testOnly=\"true\" — paquet non publiable"

  if [ -n "$(valeur networkSecurityConfig)" ]; then
    attention "un network_security_config est déclaré : $(valeur networkSecurityConfig)"
    attention "  vérifier qu'il n'autorise aucun trafic en clair"
  else
    ok "aucun network_security_config"
  fi

  # Les composants exportés sont la surface d'attaque locale : toute autre
  # application installée peut les solliciter. On compte, pour que la dérive
  # se voie d'un build à l'autre.
  EXP=$(awk -F'\t' '$2=="android:exported" && $3=="true"' "$ATTRS" | wc -l | tr -d ' ')
  ok "$EXP composant(s) exporté(s) — à relire si ce nombre augmente"
fi

# ─── 7. Icône de notification : survit-elle à shrinkResources ? ──────────────
#
# Le README de flutter_local_notifications avertit : shrinkResources supprime
# les ressources qu'il croit inutilisées, et une icône de notification
# référencée seulement depuis le manifeste peut disparaître. L'échec est
# silencieux — la notification ne s'affiche jamais, chez l'utilisateur.
echo
echo "7. Ressources de notification"
N=$(find "$RACINE/res" -iname '*ic_launcher_foreground*' 2>/dev/null | wc -l | tr -d ' ')
if [ "$N" -gt 0 ]; then ok "icône de notification présente ($N densité(s))"
else echec "ic_launcher_foreground absent du paquet — notifications sans icône"; fi

echo
echo "═══════════════════════════════════════════════════════════════"
if [ "$DEFAUTS" -eq 0 ]; then
  echo " Aucun défaut bloquant."
  echo "═══════════════════════════════════════════════════════════════"
  exit 0
else
  echo " $DEFAUTS défaut(s) bloquant(s). Ce paquet ne doit pas être publié."
  echo "═══════════════════════════════════════════════════════════════"
  exit 1
fi
