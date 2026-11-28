#!/usr/bin/env bash
#
# Relire une trace de plantage obfusquée remontée par Crashlytics.
#
# POURQUOI CET OUTIL
#
# `app_logger.dart` envoie les erreurs Dart à Crashlytics via recordError().
# Avec --obfuscate, la pile d'appels arrive dans la console sous forme de noms
# courts et d'adresses : illisible. Crashlytics ne sait pas la traduire — il
# connaît le mapping R8 (code Java/Kotlin), pas les symboles Dart.
#
# La traduction se fait ici, à la main, avec le jeu de symboles du build EXACT
# qui a produit la trace. Les symboles d'une autre construction, même de la
# même version, donnent un résultat faux ou rien du tout.
#
# USAGE
#   1. Dans la console Firebase, ouvrir le plantage, copier la pile d'appels
#      dans un fichier, par exemple /tmp/trace.txt
#   2. Repérer la version de l'application indiquée par Crashlytics
#   3. outils/relire-plantage.sh /tmp/trace.txt 1.0.0+12
#
#   Sans numéro de version, le script liste les jeux de symboles disponibles.
#
set -euo pipefail

RACINE_SYMBOLES="${SAAMBIZ_SYMBOLES:-$HOME/SaamBiz-symboles}"
TRACE="${1:-}"
VERSION="${2:-}"
ARCH="${3:-arm64}"

lister() {
  echo "Jeux de symboles disponibles dans $RACINE_SYMBOLES :"
  echo
  for d in "$RACINE_SYMBOLES"/*/*/; do
    [ -d "$d" ] || continue
    printf "  %s\n" "${d#$RACINE_SYMBOLES/}"
    [ -f "$d/MANIFESTE.txt" ] && sed -n '2,8p' "$d/MANIFESTE.txt" | sed 's/^/      /'
    echo
  done
}

if [ -z "$TRACE" ]; then
  echo "Usage : $0 <fichier-trace> [version] [arch]" >&2
  echo >&2
  lister >&2
  exit 2
fi

if [ ! -f "$TRACE" ]; then
  echo "✖ Fichier de trace introuvable : $TRACE" >&2
  exit 2
fi

if [ -z "$VERSION" ]; then
  echo "✖ Précisez la version de l'application, telle qu'affichée par Crashlytics." >&2
  echo "  Les symboles d'un autre build ne traduisent PAS cette trace." >&2
  echo >&2
  lister >&2
  exit 2
fi

# On accepte « 1.0.0+12 » et retrouve le dossier horodaté correspondant. S'il
# y en a plusieurs (plusieurs constructions de la même version), on les liste
# plutôt que d'en choisir un au hasard : un mauvais choix donne une pile
# plausible et fausse, ce qui est pire qu'une pile illisible.
# `mapfile` n'existe pas dans le bash 3.2 livré par macOS (il est arrivé en
# bash 4) : le script échouait avec « mapfile: command not found » dès la
# première utilisation réelle. Boucle portable à la place.
CANDIDATS=()
while IFS= read -r d; do
  [ -n "$d" ] && CANDIDATS+=("$d")
done < <(find "$RACINE_SYMBOLES" -maxdepth 2 -type d -name "${VERSION}_*" 2>/dev/null | sort)

if [ "${#CANDIDATS[@]}" -eq 0 ]; then
  echo "✖ Aucun jeu de symboles pour la version $VERSION." >&2
  echo "  Cette trace restera illisible : les symboles n'ont pas été archivés" >&2
  echo "  au moment du build, ou le dossier a été effacé." >&2
  echo >&2
  lister >&2
  exit 1
fi

if [ "${#CANDIDATS[@]}" -gt 1 ]; then
  echo "⚠ Plusieurs constructions de la version $VERSION ont été archivées."
  echo "  Comparez l'empreinte du paquet publié avec celle des MANIFESTE.txt :"
  echo
  for c in "${CANDIDATS[@]}"; do
    echo "  $c"
    grep -E 'construit le|sha256 paquet|commit' "$c/MANIFESTE.txt" 2>/dev/null | sed 's/^/      /'
    echo
  done
  echo "  Relancez en passant le chemin complet du bon dossier :"
  echo "    flutter symbolize -i $TRACE -d <dossier>/app.android-$ARCH.symbols"
  exit 1
fi

DOSSIER="${CANDIDATS[0]}"
SYMBOLES="$DOSSIER/app.android-$ARCH.symbols"

if [ ! -f "$SYMBOLES" ]; then
  echo "✖ $SYMBOLES absent. Fichiers présents :" >&2
  ls -1 "$DOSSIER" | sed 's/^/      /' >&2
  echo "  Précisez l'architecture en 3e argument (arm64, arm, x64)." >&2
  exit 1
fi

echo "Symboles : $SYMBOLES"
[ -f "$DOSSIER/MANIFESTE.txt" ] && grep -E 'commit|construit le' "$DOSSIER/MANIFESTE.txt" | sed 's/^/           /'
echo "───────────────────────────────────────────────────────────────"
flutter symbolize -i "$TRACE" -d "$SYMBOLES"
