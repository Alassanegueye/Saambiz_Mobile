#!/usr/bin/env bash
#
# Construction d'une version de production SaamBiz, obfusquée et vérifiée.
#
# POURQUOI CE SCRIPT EXISTE
#
# La commande de construction tenait dans le README, à recopier à la main.
# L'App Bundle du build 12 a été produit sans `--obfuscate` : aucune erreur,
# aucun avertissement, un paquet qui s'installe et fonctionne normalement — et
# 284 chemins source `package:saambiz/...` lisibles dans le binaire livré, avec
# les noms de classes et de méthodes. Un oubli de drapeau ne se voit pas.
#
# Ce script rend l'oubli impossible : les drapeaux ne sont plus saisis, et le
# paquet produit est INSPECTÉ avant d'être déclaré bon. S'il reste des chemins
# source dans le binaire, le script échoue.
#
# L'obfuscation ne rend pas le code indécompilable : elle supprime la carte qui
# permet de s'y retrouver, et fait passer l'analyse de minutes à heures. Un
# secret embarqué dans le paquet reste extractible, obfusqué ou non. Rien de
# sensible ne doit donc être compilé dans l'application.
#
# USAGE
#   outils/construire-release.sh aab      # App Bundle pour Google Play
#   outils/construire-release.sh apk      # APK pour essai sur téléphone
#   outils/construire-release.sh ios      # archive iOS (nécessite Xcode)
#
set -euo pipefail

# ─── Où vont les symboles de désobfuscation ──────────────────────────────────
#
# HORS du dépôt, et hors de `build/` : les trois jeux de symboles trouvés dans
# `build/symboles-android*` étaient à un `flutter clean` de disparaître.
#
# Un jeu de symboles ne vaut QUE pour le build exact qui l'a produit. Deux
# constructions de la même version n'ont pas les mêmes symboles. D'où un
# dossier par build, nommé par version, horodaté, avec le commit git : c'est ce
# qui permet, six mois plus tard, de retrouver les symboles d'une trace de
# plantage remontée par la console Firebase.
RACINE_SYMBOLES="${SAAMBIZ_SYMBOLES:-$HOME/SaamBiz-symboles}"

PROJET="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJET"

CIBLE="${1:-}"
case "$CIBLE" in
  aab|apk|ios) ;;
  *) echo "Usage : $0 {aab|apk|ios}" >&2; exit 2 ;;
esac

# ─── Configuration de production ─────────────────────────────────────────────
#
# Tout passe par --dart-define, jamais par le `.env` (qui part en clair dans le
# paquet comme asset). `ENVIRONNEMENT=prod` active Env.verifier(), qui refuse
# de démarrer si l'adresse de l'API est en HTTP simple ou pointe sur une
# adresse locale.
API_BASE_URL="${SAAMBIZ_API_BASE_URL:-https://api.saambiz.com/saambiz/v1}"

DEFINES=(
  "--dart-define=ENVIRONNEMENT=prod"
  "--dart-define=API_BASE_URL=$API_BASE_URL"
)
# Variables facultatives : ajoutées seulement si l'environnement les fournit,
# pour ne pas compiler une chaîne vide là où le code attend « non fournie ».
[ -n "${SAAMBIZ_URL_CONFIG_APP:-}" ]        && DEFINES+=("--dart-define=URL_CONFIG_APP=$SAAMBIZ_URL_CONFIG_APP")
[ -n "${SAAMBIZ_EMPREINTES_CERTIFICAT:-}" ] && DEFINES+=("--dart-define=EMPREINTES_CERTIFICAT=$SAAMBIZ_EMPREINTES_CERTIFICAT")
[ -n "${SAAMBIZ_GOOGLE_IOS_CLIENT_ID:-}" ]  && DEFINES+=("--dart-define=GOOGLE_IOS_CLIENT_ID=$SAAMBIZ_GOOGLE_IOS_CLIENT_ID")
[ -n "${SAAMBIZ_GOOGLE_SERVER_CLIENT_ID:-}" ] && DEFINES+=("--dart-define=GOOGLE_SERVER_CLIENT_ID=$SAAMBIZ_GOOGLE_SERVER_CLIENT_ID")

# ─── Identification du build ─────────────────────────────────────────────────
VERSION="$(grep -m1 '^version:' pubspec.yaml | awk '{print $2}')"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo 'hors-git')"
PROPRE="$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
HORODATAGE="$(date '+%Y%m%d-%H%M%S')"
# Un APK et un App Bundle de la même construction produisent les mêmes
# symboles Dart : on les range sous « android », et non sous « aab » et « apk »
# séparément, pour que relire-plantage.sh n'ait qu'un endroit à regarder.
case "$CIBLE" in aab|apk) PLATEFORME=android ;; ios) PLATEFORME=ios ;; esac
DOSSIER_SYMBOLES="$RACINE_SYMBOLES/$PLATEFORME/${VERSION}_${HORODATAGE}_${COMMIT}"

echo "┌───────────────────────────────────────────────────────────────"
echo "│ SaamBiz — construction de production"
echo "│ cible      : $CIBLE"
echo "│ version    : $VERSION"
echo "│ commit     : $COMMIT$([ "$PROPRE" != "0" ] && echo "  (⚠ $PROPRE fichier(s) non committé(s))")"
echo "│ API        : $API_BASE_URL"
echo "│ symboles   : $DOSSIER_SYMBOLES"
echo "└───────────────────────────────────────────────────────────────"

# Un build de production à partir d'un arbre de travail modifié ne sera pas
# reproductible : les symboles archivés porteront un commit qui ne décrit pas
# le code compilé. On avertit sans bloquer — à l'équipe de décider.
if [ "$PROPRE" != "0" ]; then
  echo "⚠  L'arbre de travail n'est pas propre. Les symboles seront archivés"
  echo "   sous le commit $COMMIT, qui ne correspond PAS exactement au code"
  echo "   compilé. Committez avant un build destiné à la publication."
  echo
fi

if [ "$CIBLE" != "ios" ] && [ ! -f android/key.properties ]; then
  echo "✖ android/key.properties est absent : la release serait signée avec la" >&2
  echo "  clé de DÉBOGAGE, et Google Play la refuserait au téléversement." >&2
  echo "  Voir android/key.properties.example." >&2
  exit 1
fi

mkdir -p "$DOSSIER_SYMBOLES"

# ─── Construction ────────────────────────────────────────────────────────────
#
# --obfuscate remplace les noms de classes, méthodes et champs Dart par des
# identifiants courts. --split-debug-info extrait en plus les informations de
# débogage du binaire : sans lui, --obfuscate seul ne retire pas les chemins
# source. Les deux vont ensemble, et Flutter l'exige (--obfuscate sans
# --split-debug-info est refusé).
DRAPEAUX=(--release "${DEFINES[@]}" --obfuscate --split-debug-info="$DOSSIER_SYMBOLES")

# Flutter affiche ici, trois fois, « The generated ELF library contains
# unobfuscated DWARF debugging information. To avoid this, use --strip ».
# L'avertissement vient de gen_snapshot, qui produit un libapp.so intermédiaire
# portant encore son DWARF ; la chaîne de compilation le strippe ensuite. Les
# bibliothèques RÉELLEMENT empaquetées sont strippées — vérifié sur le paquet
# produit par ce script, pour les quatre .so de chaque architecture. N'ajoutez
# pas de drapeau pour faire taire ce message : `verifier-paquet.sh` contrôle le
# résultat, qui est ce qui compte.
case "$CIBLE" in
  aab) flutter build appbundle "${DRAPEAUX[@]}" ;;
  apk) flutter build apk       "${DRAPEAUX[@]}" ;;
  ios) flutter build ipa       "${DRAPEAUX[@]}" ;;
esac

# ─── Manifeste d'archivage ───────────────────────────────────────────────────
#
# Sans ce fichier, un dossier de symboles est une pile d'octets anonymes. Avec
# lui, on sait à quel binaire il correspond : l'empreinte SHA-256 du paquet
# produit est la clé qui relie une version publiée à ses symboles.
{
  echo "# Symboles de désobfuscation SaamBiz"
  echo "cible        : $CIBLE"
  echo "plateforme   : $PLATEFORME"
  echo "version      : $VERSION"
  echo "commit       : $COMMIT"
  echo "arbre propre : $([ "$PROPRE" = "0" ] && echo oui || echo "NON ($PROPRE fichiers modifiés)")"
  echo "construit le : $(date '+%Y-%m-%d %H:%M:%S %z')"
  echo "machine      : $(uname -srm)"
  echo "flutter      : $(flutter --version 2>/dev/null | head -1)"
  echo "API_BASE_URL : $API_BASE_URL"
  echo
  echo "# Pour relire une trace de plantage obfusquée de CE build :"
  echo "#   flutter symbolize -i <trace.txt> -d $DOSSIER_SYMBOLES/app.android-arm64.symbols"
} > "$DOSSIER_SYMBOLES/MANIFESTE.txt"

# ─── Vérification du paquet produit ─────────────────────────────────────────
#
# L'étape qui donne sa valeur au reste. On n'affirme pas que le paquet est
# obfusqué parce que le drapeau était là : on ouvre le paquet et on regarde.
# C'est ce contrôle qui aurait arrêté le build 12.
echo
case "$CIBLE" in
  aab) PAQUET="build/app/outputs/bundle/release/app-release.aab" ;;
  apk) PAQUET="build/app/outputs/flutter-apk/app-release.apk" ;;
  ios) PAQUET="" ;;
esac

if [ -n "$PAQUET" ] && [ -f "$PAQUET" ]; then
  if ! "$PROJET/outils/verifier-paquet.sh" "$PAQUET"; then
    echo
    echo "✖ Le paquet présente des défauts bloquants (voir ci-dessus)." >&2
    echo "  Les symboles restent archivés dans $DOSSIER_SYMBOLES" >&2
    exit 1
  fi
  # L'empreinte du paquet est la clé qui relie une version publiée à ses
  # symboles : c'est elle qu'on retrouve six mois plus tard.
  echo "sha256 paquet: $(shasum -a 256 "$PAQUET" | cut -d' ' -f1)" >> "$DOSSIER_SYMBOLES/MANIFESTE.txt"
  echo "paquet       : $PAQUET" >> "$DOSSIER_SYMBOLES/MANIFESTE.txt"
elif [ "$CIBLE" = "ios" ]; then
  echo "ℹ L'inspection automatique ne couvre pas l'IPA. À faire à la main :"
  echo "    outils/inspecter-ipa.sh build/ios/ipa/*.ipa"
fi

echo
echo "┌───────────────────────────────────────────────────────────────"
echo "│ Construction terminée."
echo "│ Symboles archivés : $DOSSIER_SYMBOLES"
echo "│"
echo "│ CES SYMBOLES SONT LE SEUL MOYEN DE RELIRE LES PLANTAGES DE CE"
echo "│ BUILD. Ils ne valent que pour lui : une reconstruction de la"
echo "│ même version produit des symboles différents. Ne les effacez"
echo "│ pas, et sauvegardez le dossier $RACINE_SYMBOLES."
echo "└───────────────────────────────────────────────────────────────"
